// 情绪趋势可视化页面
//
// 展示用户情绪变化的时序分布与关怀洞察。

import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import '../../utils/app_error.dart';
import '../../data/datasources/ai_recommendation_service.dart';
import '../../data/datasources/edge_ai_service.dart';
import '../../data/datasources/websocket_manager.dart';
import '../../di/service_locator.dart';
import '../../utils/app_theme.dart';
import '../../utils/mood_colors.dart';
import '../../utils/payload_contract.dart';
import '../../utils/storage_util.dart';
import '../widgets/emotion_pulse_widget.dart';
import '../widgets/lake_top_dock.dart';
import '../widgets/water_background.dart';

/// 情绪趋势可视化页面
///
/// 以澄澈湖面风格展示用户近期的情绪变化趋势，数据来源：
/// - 后端 AI 推荐引擎的情绪趋势 API
/// - 端侧 EdgeAI 的本地情绪分析结果
///
/// 通过 WebSocket 实时监听新石头事件，自动刷新最新情绪数据点。
/// 包含情绪脉搏动画组件 [EmotionPulseWidget] 实时反映当前情绪状态。
class EmotionTrendsScreen extends StatefulWidget {
  const EmotionTrendsScreen({super.key});

  @override
  State<EmotionTrendsScreen> createState() => _EmotionTrendsScreenState();
}

/// 情绪趋势可视化页面的状态管理
///
/// 使用 [AIRecommendationService] 和 [EdgeAIService] 获取趋势数据和隐私预算，
/// 通过 WebSocket 监听当前用户的石头增删事件，debounce 后自动刷新。
class _EmotionTrendsScreenState extends State<EmotionTrendsScreen>
    with SingleTickerProviderStateMixin {
  final AIRecommendationService _aiService = sl<AIRecommendationService>();
  final EdgeAIService _edgeService = sl<EdgeAIService>();
  final WebSocketManager _wsManager = WebSocketManager();
  late AnimationController _fadeController;
  Map<String, dynamic> _trends = {};
  Map<String, dynamic>? _privacyInfo;
  bool _loading = true;
  String? _loadErrorMessage;
  String? _currentUserId;
  int _pulseRefreshVersion = 0;
  late final void Function(Map<String, dynamic>) _onNewStoneListener;
  late final void Function(Map<String, dynamic>) _onStoneDeletedListener;
  late final void Function(Map<String, dynamic>) _onReconnectedListener;
  Timer? _refreshDebounce;
  int _refreshSeq = 0;

  void _showLoadFailure(String message) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void initState() {
    super.initState();
    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _onNewStoneListener = (payload) {
      if (!_isCurrentUserEvent(payload)) {
        return;
      }
      _scheduleRealtimeRefresh(withFollowUp: true);
    };
    _onStoneDeletedListener = (payload) {
      if (!_isCurrentUserEvent(payload)) {
        return;
      }
      _scheduleRealtimeRefresh();
    };
    _onReconnectedListener = (_) {
      _scheduleRealtimeRefresh(withFollowUp: true);
    };
    _initRealtimeSync();
    _loadData();
  }

  @override
  void dispose() {
    _wsManager.leaveRoom('lake');
    _wsManager.off('new_stone', _onNewStoneListener);
    _wsManager.off('stone_deleted', _onStoneDeletedListener);
    _wsManager.off('reconnected', _onReconnectedListener);
    _refreshDebounce?.cancel();
    _fadeController.dispose();
    super.dispose();
  }

  /// 初始化 WebSocket 实时同步：获取用户ID、加入 lake 房间、注册事件监听
  Future<void> _initRealtimeSync() async {
    _currentUserId = await StorageUtil.getUserId();
    if (!_wsManager.isConnected) {
      _wsManager.connect();
    }
    _wsManager.joinRoom('lake');
    _wsManager.on('new_stone', _onNewStoneListener);
    _wsManager.on('stone_deleted', _onStoneDeletedListener);
    _wsManager.on('reconnected', _onReconnectedListener);
  }

  /// 判断 WebSocket 事件是否由当前用户触发，用于过滤无关事件
  bool _isCurrentUserEvent(Map<String, dynamic> payload) {
    final currentUserId = _currentUserId;
    if (currentUserId == null || currentUserId.isEmpty) {
      return true;
    }
    return extractPayloadUserId(payload) == currentUserId;
  }

  /// 防抖刷新：300ms 内合并多次事件，[withFollowUp] 为 true 时 2s 后再补刷一次
  void _scheduleRealtimeRefresh({bool withFollowUp = false}) {
    _refreshDebounce?.cancel();
    _refreshDebounce = Timer(const Duration(milliseconds: 300), () {
      _loadData();
      if (!withFollowUp) return;
      final token = ++_refreshSeq;
      Future.delayed(const Duration(seconds: 2), () {
        if (!mounted || token != _refreshSeq) return;
        _loadData();
      });
    });
  }

  /// 并行加载情绪趋势数据和差分隐私预算，加载完成后触发淡入动画
  Future<void> _loadData() async {
    try {
      final results = await Future.wait([
        _aiService.getEmotionTrends(),
        _edgeService.getPrivacyBudget(),
      ]);
      final trendPayload = results[0];
      final privacyPayload = results[1];
      if (mounted) {
        final trendSuccess =
            trendPayload['success'] == true && trendPayload['data'] is Map;
        final privacySuccess =
            privacyPayload['success'] == true && privacyPayload['data'] is Map;
        final failures = <String>[
          if (!trendSuccess) trendPayload['message']?.toString() ?? '情绪趋势加载失败',
          if (!privacySuccess)
            privacyPayload['message']?.toString() ?? '隐私预算加载失败',
        ];
        final nextTrends = trendSuccess
            ? _normalizeTrendPayload(
                Map<String, dynamic>.from(trendPayload['data'] as Map),
              )
            : _trends;
        final nextPrivacyInfo = privacySuccess
            ? Map<String, dynamic>.from(privacyPayload['data'] as Map)
            : _privacyInfo;
        final loadErrorMessage =
            failures.isNotEmpty ? failures.join('；') : null;
        setState(() {
          _trends = nextTrends;
          _privacyInfo = nextPrivacyInfo;
          _loading = false;
          _loadErrorMessage = loadErrorMessage;
          _pulseRefreshVersion++;
        });
        if (trendSuccess || privacySuccess) {
          _fadeController.forward(from: 0);
        }
        if (failures.isNotEmpty) {
          _showLoadFailure(failures.join('；'));
        }
      }
    } catch (error, stackTrace) {
      reportAppError(error, stackTrace, 'EmotionTrendsScreen._loadData');
      if (mounted) {
        setState(() {
          _loading = false;
          _loadErrorMessage = '情绪趋势加载失败，请稍后重试';
          _pulseRefreshVersion++;
        });
        _showLoadFailure('情绪趋势加载失败，请稍后重试');
      }
    }
  }

  Color _accentColor(bool isDark) =>
      isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;

  Color _glassFill(bool isDark) => isDark
      ? const Color(0xFF16253D).withValues(alpha: 0.56)
      : Colors.white.withValues(alpha: 0.44);

  Color _glassBorder(bool isDark) => isDark
      ? const Color(0xFFBFDBFE).withValues(alpha: 0.14)
      : Colors.white.withValues(alpha: 0.72);

  Widget _buildWaterDivider(bool isDark, {double verticalMargin = 20}) {
    final lineColor = isDark
        ? const Color(0xFFBFDBFE).withValues(alpha: 0.14)
        : AppTheme.primaryColor.withValues(alpha: 0.14);
    return Container(
      height: 1,
      margin: EdgeInsets.symmetric(vertical: verticalMargin),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Colors.transparent,
            lineColor,
            Colors.transparent,
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final topPad = MediaQuery.of(context).padding.top + kLakeTopDockHeight + 12;
    final accent = _accentColor(isDark);

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: LakeTopDock(
        title: '情绪趋势',
        showBack: true,
        actions: [
          LakeDockActionButton(
            icon: Icons.refresh_rounded,
            tooltip: '刷新趋势',
            onPressed: _loadData,
          ),
        ],
      ),
      body: Stack(
        children: [
          const Positioned.fill(
            child: WaterBackground(showHorizon: false),
          ),
          if (_loading)
            Center(
              child: CircularProgressIndicator(
                color: accent,
                strokeWidth: 2.2,
              ),
            )
          else
            FadeTransition(
              opacity: _fadeController,
              child: _buildContent(isDark, topPad),
            ),
        ],
      ),
    );
  }

  /// 构建页面主体内容：情绪脉搏 + 隐私徽章 + 分布图 + 开放水域关怀洞察
  Widget _buildContent(bool isDark, double topPad) {
    final accent = _accentColor(isDark);
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final bottomPad = MediaQuery.of(context).padding.bottom + 32;

    if (_loadErrorMessage != null && _trends.isEmpty && _privacyInfo == null) {
      return Center(
        child: Padding(
          padding: EdgeInsets.fromLTRB(28, topPad, 28, bottomPad),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.wifi_off_rounded,
                color: accent,
                size: 36,
              ),
              const SizedBox(height: 14),
              Text(
                _loadErrorMessage!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  color: titleColor,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _loadData,
                child: const Text('重试'),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadData,
      edgeOffset: topPad,
      color: accent,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: EdgeInsets.fromLTRB(20, topPad, 20, bottomPad),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 情绪脉搏（直接浮于开放水域之上）
            Center(
              child: EmotionPulseWidget(
                size: 140,
                refreshVersion: _pulseRefreshVersion,
              ),
            ),
            const SizedBox(height: 14),
            // 隐私预算胶囊
            Center(child: _buildPrivacyBadge(isDark)),
            if (_loadErrorMessage != null) ...[
              const SizedBox(height: 16),
              _buildLoadWarningBanner(isDark),
            ],
            _buildWaterDivider(isDark, verticalMargin: 22),
            // 分布与湖神关怀
            _buildTrendSections(isDark, titleColor, subtitleColor),
          ],
        ),
      ),
    );
  }

  /// 构建差分隐私保护状态胶囊，展示隐私预算消耗百分比和剩余量
  Widget _buildPrivacyBadge(bool isDark) {
    final accent = _accentColor(isDark);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final consumed = (_privacyInfo?['consumed'] as num?)?.toDouble() ?? 0.0;
    final total = (_privacyInfo?['total_budget'] as num?)?.toDouble() ?? 10.0;
    final remaining = (_privacyInfo?['remaining_budget'] as num?)?.toDouble() ??
        (total - consumed);
    final percent =
        total > 0 ? (consumed / total * 100).clamp(0.0, 100.0) : 0.0;

    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: _glassFill(isDark),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: _glassBorder(isDark), width: 0.9),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.shield_outlined, size: 15, color: accent),
              const SizedBox(width: 6),
              Text(
                '差分隐私保护中',
                style: TextStyle(
                  fontSize: 12,
                  color: subtitleColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '已用 ${percent.toStringAsFixed(0)}% · 剩余 ${remaining.toStringAsFixed(1)}',
                style: TextStyle(
                  fontSize: 11.5,
                  color: accent,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLoadWarningBanner(bool isDark) {
    final titleColor = AppTheme.adaptiveTitleColor(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: AppTheme.warningColor.withValues(alpha: isDark ? 0.16 : 0.10),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppTheme.warningColor.withValues(alpha: isDark ? 0.34 : 0.26),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 18,
            color: AppTheme.warningColor,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _loadErrorMessage!,
              style: TextStyle(
                fontSize: 12.5,
                color: titleColor,
                height: 1.45,
              ),
            ),
          ),
          TextButton(
            onPressed: _loadData,
            child: const Text('重试'),
          ),
        ],
      ),
    );
  }

  /// 构建情绪分布图表和开放水域湖神关怀提示
  Widget _buildTrendSections(
    bool isDark,
    Color titleColor,
    Color subtitleColor,
  ) {
    final accent = _accentColor(isDark);
    final brightness = isDark ? Brightness.dark : Brightness.light;
    final distribution = _trends['distribution'] is Map
        ? Map<String, dynamic>.from(_trends['distribution'] as Map)
        : <String, dynamic>{};
    final insights = _trends['insights'] as List? ?? [];
    final periodDays = (_trends['period_days'] as num?)?.toInt();

    if (distribution.isEmpty && insights.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 12),
        child: Column(
          children: [
            Icon(
              Icons.insights_rounded,
              size: 36,
              color: accent.withValues(alpha: 0.7),
            ),
            const SizedBox(height: 12),
            Text(
              '最近还没有足够的情绪样本，继续记录几次心情后这里会自动更新。',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                color: subtitleColor,
                height: 1.55,
              ),
            ),
          ],
        ),
      );
    }

    final sortedEntries = distribution.entries.toList()
      ..sort((a, b) =>
          ((b.value as num?)?.toDouble() ?? 0.0)
              .compareTo((a.value as num?)?.toDouble() ?? 0.0));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (sortedEntries.isNotEmpty) ...[
          Row(
            children: [
              Icon(Icons.insights_rounded, size: 17, color: accent),
              const SizedBox(width: 8),
              Text(
                '情绪分布',
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: titleColor,
                  letterSpacing: 0.5,
                ),
              ),
              const Spacer(),
              if (periodDays != null)
                Text(
                  '近 $periodDays 天',
                  style: TextStyle(
                    fontSize: 12,
                    color: subtitleColor,
                    fontWeight: FontWeight.w500,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          // 柔和半透明玻璃图表画布（仅包裹数据条形图）
          ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
                decoration: BoxDecoration(
                  color: _glassFill(isDark),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: _glassBorder(isDark), width: 0.9),
                ),
                child: Column(
                  children: sortedEntries.map((entry) {
                    final value =
                        ((entry.value as num?)?.toDouble() ?? 0.0).clamp(0.0, 1.0);
                    final moodConfig =
                        MoodColors.getConfig(MoodColors.fromString(entry.key));
                    final barColor = moodConfig.primary;
                    final iconColor = moodConfig.adaptiveAccentColor(brightness);

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Row(
                        children: [
                          Icon(moodConfig.icon, size: 15, color: iconColor),
                          const SizedBox(width: 8),
                          SizedBox(
                            width: 48,
                            child: Text(
                              _moodLabel(entry.key),
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: titleColor,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Container(
                              height: 7,
                              decoration: BoxDecoration(
                                color: isDark
                                    ? Colors.white.withValues(alpha: 0.08)
                                    : accent.withValues(alpha: 0.10),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: FractionallySizedBox(
                                alignment: Alignment.centerLeft,
                                widthFactor: value,
                                child: Container(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        barColor.withValues(alpha: 0.92),
                                        barColor.withValues(alpha: 0.56),
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          SizedBox(
                            width: 36,
                            child: Text(
                              '${(value * 100).toInt()}%',
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: subtitleColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
          ),
        ],
        if (sortedEntries.isNotEmpty && insights.isNotEmpty)
          _buildWaterDivider(isDark, verticalMargin: 22),
        if (insights.isNotEmpty) ...[
          Row(
            children: [
              Icon(Icons.auto_awesome_rounded, size: 17, color: accent),
              const SizedBox(width: 8),
              Text(
                '湖神关怀提示',
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: titleColor,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...insights.asMap().entries.map((entry) {
            final idx = entry.key;
            final insight = entry.value;
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Icon(
                          Icons.water_drop_rounded,
                          size: 14,
                          color: accent.withValues(alpha: 0.85),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          insight.toString(),
                          style: TextStyle(
                            fontSize: 14,
                            height: 1.55,
                            color: titleColor.withValues(alpha: 0.90),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (idx < insights.length - 1)
                  _buildWaterDivider(isDark, verticalMargin: 4),
              ],
            );
          }),
        ],
      ],
    );
  }

  /// 情绪类型英文 key 到中文标签的映射
  String _moodLabel(String mood) {
    const labels = {
      'happy': '开心',
      'joy': '开心',
      'hopeful': '有希望',
      'grateful': '感恩',
      'gratitude': '感恩',
      'sad': '忧伤',
      'sadness': '忧伤',
      'lonely': '孤独',
      'angry': '愤怒',
      'anger': '愤怒',
      'fear': '恐惧',
      'fearful': '恐惧',
      'anxious': '焦虑',
      'confused': '迷茫',
      'surprise': '惊喜',
      'surprised': '惊喜',
      'neutral': '平静',
      'calm': '平静',
    };
    return labels[mood] ?? mood;
  }

  /// 将后端返回的原始趋势数据标准化为 {distribution, insights, period_days, trends} 格式
  ///
  /// 如果原始数据已包含 distribution 和 insights 则直接返回，
  /// 否则从 trends 列表中聚合计算情绪分布和生成洞察文案。
  Map<String, dynamic> _normalizeTrendPayload(Map<String, dynamic> raw) {
    if (raw['distribution'] is Map && raw['insights'] is List) {
      return raw;
    }

    final trends = raw['trends'] is List ? (raw['trends'] as List) : const [];
    final counts = <String, int>{};
    double scoreSum = 0;
    int scoreCount = 0;

    for (final item in trends) {
      if (item is! Map) continue;
      final row = Map<String, dynamic>.from(item);
      final mood = (row['mood'] ?? row['mood_type'] ?? 'neutral').toString();
      final weight =
          ((row['stone_count'] ?? row['count']) as num?)?.toInt() ?? 1;
      counts[mood] = (counts[mood] ?? 0) + weight;

      final score = row['emotion_score'] ?? row['score'];
      if (score is num) {
        scoreSum += score.toDouble() * weight;
        scoreCount += weight;
      }
    }

    final total = counts.values.fold<int>(0, (a, b) => a + b);
    final distribution = <String, double>{};
    if (total > 0) {
      counts.forEach((mood, count) {
        distribution[mood] = count / total;
      });
    }

    final insights = <String>[];
    if (total == 0) {
      insights.add('最近还没有足够的情绪样本，继续记录会生成更准确的趋势分析。');
    } else {
      final dominant =
          counts.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
      insights.add('最近的主导情绪是 ${_moodLabel(dominant)}。');
      if (scoreCount > 0) {
        final avg = scoreSum / scoreCount;
        if (avg >= 0.35) {
          insights.add('整体情绪偏积极，继续保持当前节奏。');
        } else if (avg <= -0.35) {
          insights.add('最近情绪偏低，建议先照顾好作息并多和可信任的人聊聊。');
        } else {
          insights.add('整体情绪较平稳，适合保持规律记录。');
        }
      }
    }

    return {
      'distribution': distribution,
      'insights': insights,
      'period_days': raw['period_days'] ?? 30,
      'trends': trends,
    };
  }
}
