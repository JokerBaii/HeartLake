// 个性化推荐页面
//
// 基于协同过滤和情绪匹配的个性化石头推荐（无卡片开放水域流）。

import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../../utils/app_error.dart';
import '../../domain/entities/stone.dart';
import '../../data/datasources/ai_recommendation_service.dart';
import '../../di/service_locator.dart';
import '../../utils/mood_colors.dart';
import '../../utils/app_theme.dart';
import '../widgets/lake_top_dock.dart';
import '../widgets/water_background.dart';
import 'stone_detail_screen.dart';
import '../providers/theme_provider.dart';

/// 个性化推荐页面
///
/// 基于 AI 推荐引擎为用户量身定制的石头推荐列表，
/// 融合协同过滤、内容推荐和情绪轨迹 DTW 匹配算法。
/// 点击石头会上报交互事件，用于推荐模型的在线学习。
class PersonalizedScreen extends StatefulWidget {
  const PersonalizedScreen({super.key});

  @override
  State<PersonalizedScreen> createState() => _PersonalizedScreenState();
}

/// 个性化推荐页面状态管理
///
/// 使用两个 AnimationController：
/// - _driftController: 驱动轻柔水波微浮动效果（循环播放）
/// - _fadeController: 数据加载完成后的淡入过渡
class _PersonalizedScreenState extends State<PersonalizedScreen>
    with TickerProviderStateMixin {
  final AIRecommendationService _service = sl<AIRecommendationService>();
  late AnimationController _driftController;
  late AnimationController _fadeController;
  List<Stone> _personalizedStones = [];
  List<Stone> _advancedStones = [];
  bool _loading = true;
  String? _personalizedErrorMessage;
  String? _advancedErrorMessage;

  @override
  void initState() {
    super.initState();
    _driftController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 8),
    )..repeat();
    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _loadRecommendations();
  }

  @override
  void dispose() {
    _driftController.dispose();
    _fadeController.dispose();
    super.dispose();
  }

  void _showMessage(String message) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _resolveErrorMessage(Object error, String fallback) {
    final message = error.toString().trim();
    if (message.isEmpty) return fallback;
    if (message.startsWith('Bad state: ')) {
      return message.substring('Bad state: '.length).trim();
    }
    if (message.startsWith('Exception: ')) {
      return message.substring('Exception: '.length).trim();
    }
    return message;
  }

  Future<_RecommendationSectionLoadResult> _loadSection(
    Future<List<Map<String, dynamic>>> Function() request,
    String context,
    String fallbackMessage,
  ) async {
    try {
      final payload = await request();
      return _RecommendationSectionLoadResult.success(_parseStones(payload));
    } catch (error, stackTrace) {
      reportAppError(error, stackTrace, context);
      return _RecommendationSectionLoadResult.failure(
        _resolveErrorMessage(error, fallbackMessage),
      );
    }
  }

  /// 并行请求个性化推荐和深层共鸣推荐
  Future<void> _loadRecommendations({bool showFeedback = false}) async {
    final hadVisibleData =
        _personalizedStones.isNotEmpty || _advancedStones.isNotEmpty;
    if (!hadVisibleData && mounted) {
      setState(() => _loading = true);
    }

    final results = await Future.wait<_RecommendationSectionLoadResult>([
      _loadSection(
        () => _service.getPersonalizedRecommendations(limit: 10),
        'PersonalizedScreen._loadRecommendations.personalized',
        '加载心灵共振失败',
      ),
      _loadSection(
        () => _service.getAdvancedRecommendations(limit: 10),
        'PersonalizedScreen._loadRecommendations.advanced',
        '加载深层共鸣失败',
      ),
    ]);

    if (!mounted) return;

    final personalized = results[0];
    final advanced = results[1];
    final hasFreshData = personalized.items != null || advanced.items != null;

    setState(() {
      _personalizedStones = personalized.items ?? _personalizedStones;
      _advancedStones = advanced.items ?? _advancedStones;
      _personalizedErrorMessage = personalized.errorMessage;
      _advancedErrorMessage = advanced.errorMessage;
      _loading = false;
    });

    if (hasFreshData) {
      _fadeController.forward(from: 0);
    }

    if (!showFeedback) return;

    final failureCount =
        results.where((item) => item.errorMessage != null).length;
    if (failureCount == 2) {
      _showMessage('推荐刷新失败，请稍后再试');
      return;
    }
    if (failureCount == 1) {
      _showMessage('部分推荐加载失败');
    }
  }

  /// 将后端 JSON 列表解析为 Stone 实体，最多取 10 条
  List<Stone> _parseStones(List<Map<String, dynamic>> list) {
    return list.take(10).map((e) => Stone.fromJson(e)).toList();
  }

  Color _accentColor(bool isDark) =>
      isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;

  Widget _buildWaterDivider(bool isDark, {double verticalMargin = 14}) {
    final lineColor = isDark
        ? const Color(0xFFBFDBFE).withValues(alpha: 0.14)
        : AppTheme.primaryColor.withValues(alpha: 0.14);
    return Container(
      height: 1,
      margin: EdgeInsets.symmetric(vertical: verticalMargin),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [Colors.transparent, lineColor, Colors.transparent],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final topPad = MediaQuery.of(context).padding.top + kLakeTopDockHeight + 12;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: LakeTopDock(
        title: '为你而来',
        showBack: true,
        actions: [
          LakeDockActionButton(
            icon: Icons.refresh_rounded,
            tooltip: '刷新推荐',
            onPressed: () {
              _loadRecommendations(showFeedback: true);
            },
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned.fill(
            child: WaterBackground(showHorizon: true, scene: LakeBackdropStyle.qiushui),
          ),
          if (_loading)
            _buildLoadingState(isDark)
          else
            FadeTransition(
              opacity: _fadeController,
              child: _buildContent(isDark, topPad),
            ),
        ],
      ),
    );
  }

  /// 加载中的柔和呼吸光晕占位（无同心描边环）
  Widget _buildLoadingState(bool isDark) {
    final accent = _accentColor(isDark);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedBuilder(
            animation: _driftController,
            builder: (_, __) {
              final scale =
                  1.0 + math.sin(_driftController.value * math.pi * 2) * 0.08;
              return Transform.scale(
                scale: scale,
                child: Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        accent.withValues(alpha: isDark ? 0.32 : 0.24),
                        accent.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                  child: Icon(
                    Icons.auto_awesome_rounded,
                    color: accent,
                    size: 26,
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 16),
          Text(
            '正在寻找共鸣...',
            style: TextStyle(
              color: subtitleColor,
              fontSize: 13.5,
              letterSpacing: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  /// 推荐内容主体：心灵共振 + 深层共鸣两个开放水域分区
  Widget _buildContent(bool isDark, double topPad) {
    final accent = _accentColor(isDark);
    final bottomPad = MediaQuery.of(context).padding.bottom + 32;
    final warningMessages = [
      _personalizedErrorMessage,
      _advancedErrorMessage,
    ].whereType<String>().toList();

    return RefreshIndicator(
      onRefresh: () => _loadRecommendations(showFeedback: true),
      edgeOffset: topPad,
      color: accent,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: EdgeInsets.fromLTRB(18, topPad, 18, bottomPad),
        children: [
          if (warningMessages.isNotEmpty) ...[
            _buildWarningBanner(
              isDark: isDark,
              title: warningMessages.length == 2 ? '推荐加载失败' : '部分推荐加载失败',
              message: warningMessages.join('；'),
            ),
            const SizedBox(height: 18),
          ],
          if (_personalizedStones.isNotEmpty) ...[
            _buildSectionTitle(
              title: '心灵共振',
              icon: Icons.water_drop_rounded,
              count: _personalizedStones.length,
              isDark: isDark,
            ),
            const SizedBox(height: 8),
            ..._personalizedStones.asMap().entries.map(
                  (e) => _buildDriftingStoneRow(
                    stone: e.value,
                    index: e.key,
                    isDark: isDark,
                    showBottomDivider: e.key < _personalizedStones.length - 1,
                  ),
                ),
          ],
          if (_personalizedStones.isNotEmpty && _advancedStones.isNotEmpty)
            _buildWaterDivider(isDark, verticalMargin: 22),
          if (_advancedStones.isNotEmpty) ...[
            _buildSectionTitle(
              title: '深层共鸣',
              icon: Icons.auto_awesome_rounded,
              count: _advancedStones.length,
              isDark: isDark,
            ),
            const SizedBox(height: 8),
            ..._advancedStones.asMap().entries.map(
                  (e) => _buildDriftingStoneRow(
                    stone: e.value,
                    index: e.key + 100,
                    isDark: isDark,
                    showBottomDivider: e.key < _advancedStones.length - 1,
                  ),
                ),
          ],
          if (_personalizedStones.isEmpty && _advancedStones.isEmpty)
            _buildEmptyState(isDark),
        ],
      ),
    );
  }

  Widget _buildWarningBanner({
    required bool isDark,
    required String title,
    required String message,
  }) {
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppTheme.warningColor.withValues(alpha: isDark ? 0.16 : 0.10),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppTheme.warningColor.withValues(alpha: isDark ? 0.34 : 0.26),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.warning_amber_rounded,
            size: 19,
            color: AppTheme.warningColor,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: titleColor,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  message,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.45,
                    color: subtitleColor,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle({
    required String title,
    required IconData icon,
    required int count,
    required bool isDark,
  }) {
    final accent = _accentColor(isDark);
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Row(
        children: [
          Icon(icon, size: 17, color: accent),
          const SizedBox(width: 8),
          Text(
            title,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: titleColor,
              letterSpacing: 0.6,
            ),
          ),
          const Spacer(),
          Text(
            '$count 颗心声',
            style: TextStyle(
              fontSize: 12,
              color: subtitleColor,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  String _algorithmLabel(Stone stone) {
    switch (stone.recommendationAlgorithm) {
      case 'emotion_temporal_resonance':
        return '四维共鸣';
      case 'emotion_resonance_hybrid':
        return '混合共鸣';
      case 'user_cf':
        return '同频旅人';
      case 'item_cf':
        return '相似心声';
      case 'content_emotion':
      case 'content_based':
        return '情绪匹配';
      case 'exploration':
      case 'ucb_explore':
        return '探索发现';
      case 'graph_walk':
        return '关系扩散';
      case 'multi_armed_bandit_mmr':
        return '多路融合';
      default:
        return '为你而来';
    }
  }

  String? _scoreBreakdown(Stone stone) {
    final parts = <String>[];
    if (stone.semanticScore != null) {
      parts.add('语义 ${(stone.semanticScore! * 100).round()}');
    }
    if (stone.trajectoryScore != null) {
      parts.add('轨迹 ${(stone.trajectoryScore! * 100).round()}');
    }
    if (stone.temporalScore != null) {
      parts.add('时序 ${(stone.temporalScore! * 100).round()}');
    }
    if (stone.diversityScore != null) {
      parts.add('多样 ${(stone.diversityScore! * 100).round()}');
    }
    if (parts.isEmpty) return null;
    return parts.join(' · ');
  }

  String _formatRecommendationScore(double score) {
    final normalized = score > 1 ? score : score * 100;
    return '${normalized.round()}分';
  }

  /// 带轻柔微浮动动画的开放水域石头行（无 Card），点击时上报交互事件
  Widget _buildDriftingStoneRow({
    required Stone stone,
    required int index,
    required bool isDark,
    required bool showBottomDivider,
  }) {
    final brightness = isDark ? Brightness.dark : Brightness.light;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final mood = stone.moodType != null
        ? MoodColors.fromString(stone.moodType)
        : MoodType.neutral;
    final config = MoodColors.getConfig(mood);
    final moodAccent = config.adaptiveAccentColor(brightness);
    final breakdown = _scoreBreakdown(stone);

    return AnimatedBuilder(
      animation: _driftController,
      builder: (_, child) {
        final phase = index * 0.35;
        final dx = math.sin(_driftController.value * math.pi * 2 + phase) * 2.2;
        final dy =
            math.cos(_driftController.value * math.pi * 2 + phase * 0.7) * 1.4;
        return Transform.translate(
          offset: Offset(dx, dy),
          child: child,
        );
      },
      child: Column(
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () {
                _service.trackInteraction(
                  stoneId: stone.stoneId,
                  interactionType: 'click',
                );
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => StoneDetailScreen(stone: stone),
                  ),
                );
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 情绪柔光点
                    Container(
                      width: 42,
                      height: 42,
                      margin: const EdgeInsets.only(top: 2),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            config.primary
                                .withValues(alpha: isDark ? 0.34 : 0.24),
                            config.primary.withValues(alpha: 0.04),
                          ],
                        ),
                      ),
                      child: Center(
                        child: Icon(
                          config.icon,
                          size: 19,
                          color: moodAccent,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    // 正文与推荐依据
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              _InfoChip(label: _algorithmLabel(stone)),
                              if (stone.recommendationScore != null)
                                _InfoChip(
                                  label: _formatRecommendationScore(
                                    stone.recommendationScore!,
                                  ),
                                  highlighted: true,
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            stone.content.length > 50
                                ? '${stone.content.substring(0, 50)}...'
                                : stone.content,
                            style: TextStyle(
                              fontSize: 14.5,
                              color: titleColor,
                              height: 1.55,
                            ),
                          ),
                          if ((stone.recommendationReason ?? '').isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              stone.recommendationReason!,
                              style: TextStyle(
                                fontSize: 12,
                                color: moodAccent,
                                height: 1.4,
                                fontWeight: FontWeight.w500,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                          if (breakdown != null) ...[
                            const SizedBox(height: 5),
                            Text(
                              breakdown,
                              style: TextStyle(
                                fontSize: 11,
                                color: subtitleColor.withValues(alpha: 0.85),
                              ),
                            ),
                          ],
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Icon(
                                Icons.water_drop_rounded,
                                size: 13,
                                color: subtitleColor,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '${stone.rippleCount}涟漪',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: subtitleColor,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Icon(
                                Icons.sailing_rounded,
                                size: 13,
                                color: subtitleColor,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '${stone.boatCount}纸船',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: subtitleColor,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Padding(
                      padding: const EdgeInsets.only(top: 14),
                      child: Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: subtitleColor.withValues(alpha: 0.7),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (showBottomDivider) _buildWaterDivider(isDark, verticalMargin: 2),
        ],
      ),
    );
  }

  /// 推荐列表为空时的开放水域引导提示
  Widget _buildEmptyState(bool isDark) {
    final accent = _accentColor(isDark);
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final hasError =
        _personalizedErrorMessage != null || _advancedErrorMessage != null;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 72, horizontal: 20),
      child: Column(
        children: [
          Icon(
            Icons.explore_outlined,
            size: 46,
            color: accent.withValues(alpha: 0.75),
          ),
          const SizedBox(height: 16),
          Text(
            hasError ? '推荐加载失败' : '投出更多石头，收获更多共鸣',
            style: TextStyle(
              color: titleColor,
              fontSize: 15,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.6,
            ),
          ),
          if (hasError) ...[
            const SizedBox(height: 10),
            Text(
              [
                _personalizedErrorMessage,
                _advancedErrorMessage,
              ].whereType<String>().join('；'),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: subtitleColor,
                fontSize: 12.5,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () => _loadRecommendations(showFeedback: true),
              child: const Text('重新加载'),
            ),
          ],
        ],
      ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  final String label;
  final bool highlighted;

  const _InfoChip({
    required this.label,
    this.highlighted = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
      decoration: BoxDecoration(
        color: highlighted
            ? accent.withValues(alpha: isDark ? 0.18 : 0.12)
            : (isDark
                ? const Color(0xFF16253D).withValues(alpha: 0.56)
                : Colors.white.withValues(alpha: 0.44)),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: highlighted
              ? accent.withValues(alpha: isDark ? 0.34 : 0.24)
              : (isDark
                  ? const Color(0xFFBFDBFE).withValues(alpha: 0.14)
                  : Colors.white.withValues(alpha: 0.72)),
          width: 0.8,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          color: highlighted ? accent : subtitleColor,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}

class _RecommendationSectionLoadResult {
  final List<Stone>? items;
  final String? errorMessage;

  const _RecommendationSectionLoadResult._({
    this.items,
    this.errorMessage,
  });

  factory _RecommendationSectionLoadResult.success(List<Stone> items) {
    return _RecommendationSectionLoadResult._(items: items);
  }

  factory _RecommendationSectionLoadResult.failure(String message) {
    return _RecommendationSectionLoadResult._(errorMessage: message);
  }
}
