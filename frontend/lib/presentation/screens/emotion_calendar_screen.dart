// 情绪日历页面
//
// 按月展示每日情绪记录的日历视图。

import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../utils/app_error.dart';
import '../../utils/emotion_score.dart';
import '../../data/datasources/user_service.dart';
import '../../data/datasources/websocket_manager.dart';
import '../../di/service_locator.dart';
import '../../utils/app_theme.dart';
import '../../utils/mood_colors.dart';
import '../../utils/payload_contract.dart';
import '../../utils/storage_util.dart';
import '../widgets/lake_top_dock.dart';
import '../widgets/shimmer_loading.dart';
import '../widgets/water_background.dart';
import 'emotion_heatmap_screen.dart';

/// 情绪日历页面
///
/// 以月历形式展示用户每日的情绪记录，核心功能：
/// - 按月切换，每个日期格子根据情绪分数着色（使用 [MoodColors] 映射）
/// - 点击有数据的日期弹出情绪详情 BottomSheet
/// - WebSocket 实时监听 new_stone / stone_deleted 事件，自动刷新当月数据
/// - 顶部开放式月度情绪统计（愉悦/平静/低落天数 + 平均情绪指数）
/// - 本周心情趋势摘要
/// - 底部提供情绪热力图页面入口
class EmotionCalendarScreen extends StatefulWidget {
  const EmotionCalendarScreen({super.key});

  @override
  State<EmotionCalendarScreen> createState() => _EmotionCalendarScreenState();
}

/// 情绪日历页面的状态管理
///
/// 使用 [UserService] 获取月度情绪数据，通过 WebSocket 监听石头增删事件自动刷新。
/// 维护日历网格淡入动画和统计缓存，避免重复计算。
class _EmotionCalendarScreenState extends State<EmotionCalendarScreen>
    with SingleTickerProviderStateMixin {
  final UserService _userService = sl<UserService>();
  final WebSocketManager _wsManager = WebSocketManager();
  DateTime _currentMonth = DateTime.now();
  Map<String, dynamic> _emotionData = {};
  bool _isLoading = true;
  String? _loadErrorMessage;
  late AnimationController _animController;
  Map<String, dynamic>? _cachedStats;
  String? _currentUserId;
  late final void Function(Map<String, dynamic>) _onNewStoneListener;
  late final void Function(Map<String, dynamic>) _onStoneDeletedListener;
  late final void Function(Map<String, dynamic>) _onReconnectedListener;
  Timer? _refreshDebounce;
  int _refreshSeq = 0;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    )..forward();
    _onNewStoneListener = (payload) {
      if (!_isCurrentUserEvent(payload)) {
        return;
      }
      final now = DateTime.now();
      if (now.year == _currentMonth.year && now.month == _currentMonth.month) {
        _scheduleRealtimeRefresh(withFollowUp: true);
      }
    };
    _onStoneDeletedListener = (payload) {
      if (!_isCurrentUserEvent(payload)) return;
      _scheduleRealtimeRefresh();
    };
    _onReconnectedListener = (_) {
      _scheduleRealtimeRefresh(withFollowUp: true);
    };
    _initRealtimeSync();
    _loadEmotionData();
  }

  @override
  void dispose() {
    _wsManager.leaveRoom('lake');
    _wsManager.off('new_stone', _onNewStoneListener);
    _wsManager.off('stone_deleted', _onStoneDeletedListener);
    _wsManager.off('reconnected', _onReconnectedListener);
    _refreshDebounce?.cancel();
    _animController.dispose();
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

  /// 判断 WebSocket 事件是否由当前用户触发
  bool _isCurrentUserEvent(Map<String, dynamic> payload) {
    final currentUserId = _currentUserId;
    if (currentUserId == null || currentUserId.isEmpty) {
      return false;
    }
    return extractPayloadUserId(payload) == currentUserId;
  }

  /// 防抖刷新：300ms 内合并多次事件，[withFollowUp] 为 true 时 2s 后再补刷一次
  void _scheduleRealtimeRefresh({bool withFollowUp = false}) {
    _refreshDebounce?.cancel();
    _refreshDebounce = Timer(const Duration(milliseconds: 300), () {
      _loadEmotionData();
      if (!withFollowUp) return;
      final token = ++_refreshSeq;
      Future.delayed(const Duration(seconds: 2), () {
        if (!mounted || token != _refreshSeq) return;
        _loadEmotionData();
      });
    });
  }

  /// 从后端加载指定月份的情绪数据，成功后触发日历网格淡入动画
  Future<void> _loadEmotionData() async {
    if (mounted) setState(() => _isLoading = true);
    try {
      final year = _currentMonth.year;
      final month = _currentMonth.month;
      final result = await _userService.getEmotionCalendar(year, month);
      if (!mounted) return;
      if (result['success'] == true) {
        final rawDays = (result['data'] as Map<String, dynamic>?)?['days'];
        setState(() {
          _emotionData = _normalizeDays(rawDays);
          _cachedStats = null;
          _isLoading = false;
          _loadErrorMessage = null;
        });
        _animController.forward(from: 0);
      } else if (mounted) {
        final message = result['message']?.toString().trim();
        setState(() {
          _isLoading = false;
          _loadErrorMessage =
              message == null || message.isEmpty ? '情绪日历加载失败' : message;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_loadErrorMessage!)),
        );
      }
    } catch (error, stackTrace) {
      reportAppError(
        error,
        stackTrace,
        'EmotionCalendarScreen._loadEmotionData',
      );
      if (mounted) {
        setState(() {
          _isLoading = false;
          _loadErrorMessage = '情绪日历加载失败，请稍后重试';
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('情绪日历加载失败，请稍后重试')),
        );
      }
    }
    if (mounted) setState(() => _isLoading = false);
  }

  /// 标准化后端返回的日期数据，将 "2024-01-15" 格式的 key 转为纯天数 "15"
  Map<String, dynamic> _normalizeDays(dynamic rawDays) {
    if (rawDays is! Map) {
      throw StateError('Emotion calendar days payload is not a map');
    }
    final normalized = <String, dynamic>{};
    for (final entry in rawDays.entries) {
      final key = entry.key.toString();
      var dayKey = key;
      if (key.contains('-')) {
        final parts = key.split('-');
        if (parts.isNotEmpty) {
          final day = int.tryParse(parts.last);
          if (day != null && day > 0) {
            dayKey = '$day';
          }
        }
      }

      final value = entry.value;
      if (value is Map) {
        final dayData = Map<String, dynamic>.from(value);
        final resolvedMood = _normalizeMood(dayData['mood']) ??
            _pickDominantMood(dayData['moods']);
        final score = normalizedDayScore(dayData);
        final rawScore = daySentimentScore(dayData);
        if (resolvedMood == null && score == null && rawScore == null) {
          continue;
        }
        if (resolvedMood != null) {
          dayData['mood'] = resolvedMood;
        }
        if (score != null) {
          dayData['score'] = score;
        }
        if (rawScore != null) {
          dayData['raw_score'] = rawScore;
        }
        normalized[dayKey] = dayData;
      }
    }
    return normalized;
  }

  String? _normalizeMood(dynamic mood) {
    final text = mood?.toString().trim();
    if (text == null || text.isEmpty) {
      return null;
    }
    return text;
  }

  MoodType? _resolveMoodType(Map<String, dynamic> dayData) =>
      MoodColors.resolve(
        _normalizeMood(dayData['mood']),
        daySentimentScore(dayData),
      );

  /// 从 moods 分布中选出出现次数最多的情绪类型
  String? _pickDominantMood(dynamic moods) {
    if (moods is! Map || moods.isEmpty) return null;
    String? winner;
    int maxCount = -1;
    for (final entry in moods.entries) {
      final count = int.tryParse(entry.value.toString()) ?? 0;
      if (count > maxCount) {
        winner = entry.key.toString();
        maxCount = count;
      }
    }
    return winner;
  }

  Color _accentColor(bool isDark) =>
      isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;

  Color _glassFill(bool isDark) => isDark
      ? const Color(0xFF16253D).withValues(alpha: 0.56)
      : Colors.white.withValues(alpha: 0.44);

  Color _glassBorder(bool isDark) => isDark
      ? const Color(0xFFBFDBFE).withValues(alpha: 0.14)
      : Colors.white.withValues(alpha: 0.72);

  Widget _buildWaterDivider(bool isDark, {double verticalMargin = 16}) {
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

  void _showPrivacyDialog() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = _accentColor(isDark);
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);

    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.shield_outlined,
                color: accent,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Text(
              '差分隐私保护说明',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: titleColor,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildPrivacyExplainRow(
              icon: Icons.insights_rounded,
              title: '差分隐私技术',
              description: '在情绪统计分析中添加数学噪声，确保无法从统计结果反推个人身份。',
              accent: accent,
              titleColor: titleColor,
              subtitleColor: subtitleColor,
            ),
            const SizedBox(height: 12),
            _buildPrivacyExplainRow(
              icon: Icons.phone_android_rounded,
              title: '本地优先处理',
              description: '情绪分析优先在设备端完成，原始记录仅归你本人可见。',
              accent: accent,
              titleColor: titleColor,
              subtitleColor: subtitleColor,
            ),
            const SizedBox(height: 12),
            _buildPrivacyExplainRow(
              icon: Icons.visibility_off_outlined,
              title: '匿名化脱敏',
              description: '聚合趋势数据经过严格脱敏处理，不与个人账户直接关联。',
              accent: accent,
              titleColor: titleColor,
              subtitleColor: subtitleColor,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('我知道了'),
          ),
        ],
      ),
    );
  }

  Widget _buildPrivacyExplainRow({
    required IconData icon,
    required String title,
    required String description,
    required Color accent,
    required Color titleColor,
    required Color subtitleColor,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: accent),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: titleColor,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                description,
                style: TextStyle(
                  fontSize: 12.5,
                  color: subtitleColor,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final topPad = MediaQuery.of(context).padding.top + kLakeTopDockHeight + 12;
    final bottomPad = MediaQuery.of(context).padding.bottom + 28;
    final accent = _accentColor(isDark);

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: LakeTopDock(
        title: '情绪日历',
        showBack: true,
        actions: [
          LakeDockActionButton(
            icon: Icons.shield_outlined,
            tooltip: '差分隐私保护中',
            iconColor: accent,
            onPressed: _showPrivacyDialog,
          ),
        ],
      ),
      body: Stack(
        children: [
          const Positioned.fill(
            child: WaterBackground(showHorizon: false),
          ),
          RefreshIndicator(
            onRefresh: _loadEmotionData,
            edgeOffset: topPad,
            color: accent,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              padding: EdgeInsets.fromLTRB(18, topPad, 18, bottomPad),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(child: _buildMonthSelector(isDark)),
                  if (_loadErrorMessage != null) ...[
                    const SizedBox(height: 14),
                    _buildLoadWarningBanner(isDark),
                  ],
                  const SizedBox(height: 18),
                  _buildEmotionSummary(isDark),
                  _buildWaterDivider(isDark, verticalMargin: 16),
                  _buildCalendarGlassPanel(isDark),
                  _buildWeeklySummary(isDark),
                  const SizedBox(height: 10),
                  _buildLegend(isDark),
                  _buildWaterDivider(isDark, verticalMargin: 18),
                  _buildHeatmapEntryRow(isDark),
                ],
              ),
            ),
          ),
        ],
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
            Icons.warning_amber_rounded,
            color: AppTheme.warningColor,
            size: 19,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _loadErrorMessage!,
              style: TextStyle(
                fontSize: 13,
                color: titleColor,
                height: 1.45,
              ),
            ),
          ),
          TextButton(
            onPressed: _loadEmotionData,
            child: const Text('重试'),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadErrorState() {
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 42, horizontal: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.event_busy_rounded,
            color: AppTheme.errorColor,
            size: 38,
          ),
          const SizedBox(height: 12),
          Text(
            _loadErrorMessage ?? '情绪日历加载失败',
            style: TextStyle(fontSize: 14, color: subtitleColor),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: _loadEmotionData,
            child: const Text('重新加载'),
          ),
        ],
      ),
    );
  }

  /// 构建月份切换器（液态玻璃药丸），不允许超过当前月
  Widget _buildMonthSelector(bool isDark) {
    final accent = _accentColor(isDark);
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final canNext = _canGoNext();

    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          decoration: BoxDecoration(
            color: _glassFill(isDark),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: _glassBorder(isDark), width: 0.9),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: '上个月',
                icon: Icon(Icons.chevron_left_rounded, color: accent),
                onPressed: () {
                  HapticFeedback.selectionClick();
                  setState(() => _currentMonth =
                      DateTime(_currentMonth.year, _currentMonth.month - 1));
                  _loadEmotionData();
                },
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.calendar_month_rounded,
                      size: 16,
                      color: accent,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${_currentMonth.year}年${_currentMonth.month}月',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: titleColor,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: '下个月',
                icon: Icon(
                  Icons.chevron_right_rounded,
                  color: canNext ? accent : subtitleColor.withValues(alpha: 0.3),
                ),
                onPressed: canNext
                    ? () {
                        HapticFeedback.selectionClick();
                        setState(() => _currentMonth = DateTime(
                            _currentMonth.year, _currentMonth.month + 1));
                        _loadEmotionData();
                      }
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 判断是否可以切换到下一个月（不超过当前月）
  bool _canGoNext() {
    final now = DateTime.now();
    return _currentMonth.year < now.year ||
        (_currentMonth.year == now.year && _currentMonth.month < now.month);
  }

  /// 构建开放式月度情绪统计条：愉悦/平静/低落天数 + 平均情绪指数（无卡片）
  Widget _buildEmotionSummary(bool isDark) {
    final stats = _calculateStats();
    final accent = _accentColor(isDark);
    final happyConfig = MoodColors.getConfig(MoodType.happy);
    final calmConfig = MoodColors.getConfig(MoodType.calm);
    final sadConfig = MoodColors.getConfig(MoodType.sad);
    final brightness = isDark ? Brightness.dark : Brightness.light;

    return Row(
      children: [
        Expanded(
          child: _statItem(
            value: '${stats['happy']}',
            label: '愉悦',
            icon: happyConfig.icon,
            iconColor: happyConfig.adaptiveAccentColor(brightness),
          ),
        ),
        _buildVerticalHairline(isDark),
        Expanded(
          child: _statItem(
            value: '${stats['calm']}',
            label: '平静',
            icon: calmConfig.icon,
            iconColor: calmConfig.adaptiveAccentColor(brightness),
          ),
        ),
        _buildVerticalHairline(isDark),
        Expanded(
          child: _statItem(
            value: '${stats['sad']}',
            label: '低落',
            icon: sadConfig.icon,
            iconColor: sadConfig.adaptiveAccentColor(brightness),
          ),
        ),
        _buildVerticalHairline(isDark),
        Expanded(
          child: _statItem(
            value: stats['avg'] is num
                ? '${(stats['avg'] as num).toStringAsFixed(0)}%'
                : '—',
            label: '平均指数',
            icon: Icons.insights_rounded,
            iconColor: accent,
          ),
        ),
      ],
    );
  }

  Widget _buildVerticalHairline(bool isDark) {
    final color = isDark
        ? const Color(0xFFBFDBFE).withValues(alpha: 0.14)
        : AppTheme.primaryColor.withValues(alpha: 0.14);
    return Container(
      width: 1,
      height: 36,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, color, Colors.transparent],
        ),
      ),
    );
  }

  Widget _statItem({
    required String value,
    required String label,
    required IconData icon,
    required Color iconColor,
  }) {
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: iconColor, size: 18),
        const SizedBox(height: 6),
        Text(
          value,
          style: TextStyle(
            color: titleColor,
            fontSize: 20,
            fontWeight: FontWeight.w700,
            height: 1.1,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          label,
          style: TextStyle(
            color: subtitleColor,
            fontSize: 11.5,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  /// 统计当月情绪数据：按分数阈值分类天数并计算平均值，结果缓存到 _cachedStats
  Map<String, dynamic> _calculateStats() {
    if (_cachedStats != null) return _cachedStats!;
    int happy = 0, calm = 0, sad = 0;
    double total = 0;
    int count = 0;
    for (var entry in _emotionData.entries) {
      if (entry.value is! Map<String, dynamic>) continue;
      final score = normalizedDayScore(entry.value);
      if (score == null) continue;
      total += score;
      count++;
      if (score >= 0.7) {
        happy++;
      } else if (score >= 0.4) {
        calm++;
      } else {
        sad++;
      }
    }
    _cachedStats = {
      'happy': happy,
      'calm': calm,
      'sad': sad,
      'avg': count > 0 ? (total / count) * 100 : null,
    };
    return _cachedStats!;
  }

  /// 柔雾玻璃日历容器：仅包裹星期表头与月历网格
  Widget _buildCalendarGlassPanel(bool isDark) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 16, 12, 14),
          decoration: BoxDecoration(
            color: _glassFill(isDark),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: _glassBorder(isDark), width: 0.9),
          ),
          child: Column(
            children: [
              _buildWeekdayHeader(),
              const SizedBox(height: 10),
              if (_isLoading)
                const SizedBox(
                  height: 280,
                  child: Center(
                    child: WarmLoadingIndicator(
                      messages: [
                        '正在加载你的心情轨迹...',
                        '回顾这段时间的情绪变化...',
                        '每一天都值得被记录...',
                      ],
                    ),
                  ),
                )
              else if (_emotionData.isEmpty && _loadErrorMessage != null)
                _buildLoadErrorState()
              else
                _buildCalendarGrid(isDark),
            ],
          ),
        ),
      ),
    );
  }

  /// 构建星期几表头行（日 ~ 六）
  Widget _buildWeekdayHeader() {
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    const weekdays = ['日', '一', '二', '三', '四', '五', '六'];
    return Row(
      children: weekdays
          .map(
            (d) => Expanded(
              child: Center(
                child: Text(
                  d,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: subtitleColor,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ),
          )
          .toList(),
    );
  }

  /// 构建日历网格，每个日期格子根据情绪分数着色，带交错淡入动画
  Widget _buildCalendarGrid(bool isDark) {
    final brightness = isDark ? Brightness.dark : Brightness.light;
    final accent = _accentColor(isDark);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final firstDay = DateTime(_currentMonth.year, _currentMonth.month, 1);
    final lastDay = DateTime(_currentMonth.year, _currentMonth.month + 1, 0);
    final startWeekday = firstDay.weekday % 7;
    final totalDays = lastDay.day;
    final today = DateTime.now();

    return AnimatedBuilder(
      animation: _animController,
      builder: (context, child) => GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 7,
          mainAxisSpacing: 6,
          crossAxisSpacing: 6,
          childAspectRatio: 0.96,
        ),
        itemCount: startWeekday + totalDays,
        itemBuilder: (context, index) {
          if (index < startWeekday) return const SizedBox.shrink();
          final day = index - startWeekday + 1;
          final dateKey = '$day';
          final emotion = _emotionData[dateKey];
          final moodType = emotion is Map<String, dynamic>
              ? _resolveMoodType(emotion)
              : null;
          final isToday = _currentMonth.year == today.year &&
              _currentMonth.month == today.month &&
              day == today.day;
          final hasData = emotion is Map<String, dynamic> && moodType != null;
          final config = MoodColors.getConfig(moodType ?? MoodType.neutral);
          final moodAccent = config.adaptiveAccentColor(brightness);

          final startFraction = ((index - startWeekday) / totalDays * 0.45)
              .clamp(0.0, 0.85);
          final endFraction = (startFraction + 0.50).clamp(0.1, 1.0);

          return FadeTransition(
            opacity: Tween<double>(begin: 0, end: 1).animate(
              CurvedAnimation(
                parent: _animController,
                curve: Interval(
                  startFraction,
                  endFraction,
                  curve: Curves.easeOut,
                ),
              ),
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: hasData
                    ? () {
                        HapticFeedback.lightImpact();
                        _showDayDetail(day, emotion);
                      }
                    : null,
                splashColor:
                    (hasData ? config.primary : accent).withValues(alpha: 0.25),
                highlightColor:
                    (hasData ? config.primary : accent).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                child: Ink(
                  decoration: BoxDecoration(
                    color: hasData
                        ? config.primary.withValues(alpha: isDark ? 0.24 : 0.17)
                        : (isDark
                            ? Colors.white.withValues(alpha: 0.04)
                            : Colors.white.withValues(alpha: 0.34)),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isToday
                          ? accent
                          : (hasData
                              ? config.primary
                                  .withValues(alpha: isDark ? 0.40 : 0.34)
                              : Colors.transparent),
                      width: isToday ? 1.6 : 0.8,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '$day',
                        style: TextStyle(
                          color: hasData
                              ? config.adaptiveTextColor(brightness)
                              : (isToday
                                  ? accent
                                  : subtitleColor.withValues(alpha: 0.72)),
                          fontWeight: isToday || hasData
                              ? FontWeight.w700
                              : FontWeight.w500,
                          fontSize: 13.5,
                        ),
                      ),
                      if (hasData) ...[
                        const SizedBox(height: 2),
                        Icon(
                          config.icon,
                          size: 11,
                          color: moodAccent,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// 弹出指定日期的情绪详情 BottomSheet，展示情绪图标、名称、描述和指数
  void _showDayDetail(int day, Map<String, dynamic> emotion) {
    final score = normalizedDayScore(emotion);
    final moodType = _resolveMoodType(emotion);
    if (moodType == null) {
      return;
    }
    final config = MoodColors.getConfig(moodType);

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        final isDark = Theme.of(sheetContext).brightness == Brightness.dark;
        final brightness = isDark ? Brightness.dark : Brightness.light;
        final titleColor = AppTheme.adaptiveTitleColor(sheetContext);
        final subtitleColor = AppTheme.adaptiveSubtitleColor(sheetContext);
        final moodAccent = config.adaptiveAccentColor(brightness);

        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 26, sigmaY: 26),
            child: Container(
              padding: EdgeInsets.fromLTRB(
                24,
                14,
                24,
                MediaQuery.of(sheetContext).padding.bottom + 24,
              ),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF132238).withValues(alpha: 0.92)
                    : Colors.white.withValues(alpha: 0.90),
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(28)),
                border: Border(
                  top: BorderSide(
                    color: _glassBorder(isDark),
                    width: 1,
                  ),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: subtitleColor.withValues(alpha: 0.28),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 22),
                  Container(
                    width: 68,
                    height: 68,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          config.primary.withValues(alpha: isDark ? 0.34 : 0.24),
                          config.primary.withValues(alpha: 0.04),
                        ],
                      ),
                    ),
                    child: Icon(
                      config.icon,
                      size: 34,
                      color: moodAccent,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    '${_currentMonth.month}月$day日',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: subtitleColor,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    config.name,
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      color: titleColor,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    config.description,
                    style: TextStyle(
                      fontSize: 14,
                      color: subtitleColor,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: config.primary
                          .withValues(alpha: isDark ? 0.20 : 0.12),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: config.primary
                            .withValues(alpha: isDark ? 0.32 : 0.24),
                      ),
                    ),
                    child: Text(
                      score != null
                          ? '情绪指数: ${(score * 100).toInt()}%'
                          : '情绪指数: 未提供',
                      style: TextStyle(
                        color: moodAccent,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// 构建本周心情趋势摘要行（开放水域排版）
  Widget _buildWeeklySummary(bool isDark) {
    final now = DateTime.now();
    final weekStart = now.subtract(Duration(days: now.weekday % 7));
    double weekTotal = 0;
    int weekCount = 0;
    for (int i = 0; i < 7; i++) {
      final day = weekStart.add(Duration(days: i));
      if (day.month == _currentMonth.month) {
        final data = _emotionData['${day.day}'];
        if (data != null) {
          final score = normalizedDayScore(data);
          if (score == null) continue;
          weekTotal += score;
          weekCount++;
        }
      }
    }
    if (weekCount == 0) return const SizedBox.shrink();

    final weekAvg = weekTotal / weekCount;
    final trendIcon = weekAvg >= 0.6
        ? Icons.trending_up_rounded
        : (weekAvg <= 0.4
            ? Icons.trending_down_rounded
            : Icons.trending_flat_rounded);
    final trendText =
        weekAvg >= 0.6 ? '湖光明媚' : (weekAvg <= 0.4 ? '湖水轻抚' : '波澜不惊');
    final accent = _accentColor(isDark);
    final titleColor = AppTheme.adaptiveTitleColor(context);

    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.water_drop_rounded, size: 15, color: accent),
          const SizedBox(width: 6),
          Text(
            '本周心情 · $trendText',
            style: TextStyle(
              fontSize: 13.5,
              color: titleColor,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 6),
          Icon(trendIcon, size: 16, color: accent),
        ],
      ),
    );
  }

  /// 构建情绪颜色图例（愉悦/平静/低落/焦虑）
  Widget _buildLegend(bool isDark) {
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final moods = [
      MoodType.happy,
      MoodType.calm,
      MoodType.sad,
      MoodType.anxious,
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 16,
        runSpacing: 8,
        children: moods.map((m) {
          final config = MoodColors.getConfig(m);
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: config.primary,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(width: 5),
              Text(
                config.name,
                style: TextStyle(
                  fontSize: 12,
                  color: subtitleColor,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          );
        }).toList(),
      ),
    );
  }

  /// 构建情绪热力图开放式入口行，点击跳转到 [EmotionHeatmapScreen]
  Widget _buildHeatmapEntryRow(bool isDark) {
    final accent = _accentColor(isDark);
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const EmotionHeatmapScreen()),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: isDark ? 0.18 : 0.12),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  Icons.grid_view_rounded,
                  color: accent,
                  size: 20,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '查看情绪热力图',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: titleColor,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '热力图已独立页面，便于从年度视角回看情绪节律',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: subtitleColor,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: subtitleColor,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
