// 观湖主页面
//
// 心湖核心页面：包含「湖光视窗」情绪氛围画布、心情筛选胶囊和石头流。

import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../domain/entities/stone.dart';
import '../../utils/app_theme.dart';
import '../../utils/mood_colors.dart';
import '../widgets/stone_card/stone_card.dart';
import '../widgets/lake_top_dock.dart';
import '../widgets/water_background.dart';
import '../widgets/animations/ripple_effect.dart';
import '../widgets/animations/staggered_list.dart';
import '../widgets/shimmer_loading.dart';
import '../widgets/status_view.dart';
import 'notification_screen.dart';
import 'lake_god_chat_screen.dart';
import '../providers/notification_provider.dart';
import '../providers/stone_provider.dart';

/// 观湖主页面 - 心湖的核心浏览界面
class LakeScreen extends StatefulWidget {
  const LakeScreen({super.key});

  @override
  State<LakeScreen> createState() => LakeScreenState();
}

/// 观湖页面的状态管理
///
/// State 声明为 public（LakeScreenState）以便 HomeScreen 通过 GlobalKey 调用 [refreshStones]。
class LakeScreenState extends State<LakeScreen> {
  final ScrollController _scrollController = ScrollController();
  final ValueNotifier<double> _scrollProgress = ValueNotifier<double>(0.0);
  late final StoneProvider _stoneProvider;

  /// 当前选中的情绪筛选（null 表示全部）
  MoodType? _selectedMoodFilter;

  /// 情绪筛选条默认收起隐藏，点击顶栏筛选按钮后展开
  bool _showMoodFilter = false;

  static const List<MoodType?> _filterOptions = [
    null,
    MoodType.calm,
    MoodType.happy,
    MoodType.sad,
    MoodType.anxious,
    MoodType.confused,
  ];

  @override
  void initState() {
    super.initState();
    _stoneProvider = context.read<StoneProvider>();
    _scrollController.addListener(_onScroll);
    _loadNotificationCount();
    Future.microtask(() async {
      if (!mounted) return;
      await _stoneProvider.activateLakeRealtime();
      await _stoneProvider.ensureLakeFeedLoaded(includeWeather: false);
    });
  }

  /// 延迟到下一帧加载通知未读数
  void _loadNotificationCount() {
    Future.delayed(Duration.zero, () {
      if (!mounted) return;
      final notificationProvider =
          Provider.of<NotificationProvider>(context, listen: false);
      notificationProvider.loadUnreadCount();
    });
  }

  /// 公共方法，供 HomeScreen 通过 GlobalKey 调用以刷新石头列表
  Future<void> refreshStones() async {
    await _stoneProvider.refreshFeed(includeWeather: false);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _scrollProgress.dispose();
    _stoneProvider.deactivateLakeRealtime();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.hasClients) {
      final p = (_scrollController.position.pixels / 136.0).clamp(0.0, 1.0);
      if ((p - _scrollProgress.value).abs() > 0.004) {
        _scrollProgress.value = p;
      }
      if (_showMoodFilter && _scrollController.position.pixels > 8) {
        setState(() => _showMoodFilter = false);
      }
      if (_scrollController.position.pixels >=
              _scrollController.position.maxScrollExtent - 200 &&
          !_stoneProvider.isLoadingMore &&
          _stoneProvider.hasMore) {
        _stoneProvider.loadMore();
      }
    }
  }

  Future<void> _onRefresh() async {
    await _stoneProvider.refreshFeed(includeWeather: false);
    if (mounted && _stoneProvider.errorMessage == null) {
      HapticFeedback.lightImpact();
    }
  }

  List<Stone> _applyFilter(List<Stone> stones) {
    final filter = _selectedMoodFilter;
    if (filter == null) return stones;
    return stones.where((stone) {
      final resolved =
          MoodColors.resolve(stone.moodType, stone.sentimentScore) ??
              MoodType.neutral;
      return resolved == filter;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeFilterConfig = _selectedMoodFilter == null
        ? null
        : MoodColors.getConfig(_selectedMoodFilter!);

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: LakeTopDock(
        title: '心湖',
        titleWidget: _buildWarmDockTitle(context),
        collapseProgress: _scrollProgress,
        leading: LakeDockActionButton(
          tooltip: '湖神',
          icon: Icons.auto_awesome_outlined,
          iconColor: isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor,
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const LakeGodChatScreen()),
          ),
        ),
        actions: [
          LakeDockActionButton(
            tooltip: _showMoodFilter ? '收起心情筛选' : '按心情筛选',
            icon: Icons.tune_rounded,
            iconColor: _showMoodFilter || activeFilterConfig != null
                ? (activeFilterConfig?.adaptiveAccentColor(
                        Theme.of(context).brightness) ??
                    (isDark
                        ? AppTheme.primaryLightColor
                        : AppTheme.primaryColor))
                : null,
            indicatorDotColor: activeFilterConfig?.primary,
            onPressed: () {
              HapticFeedback.selectionClick();
              setState(() => _showMoodFilter = !_showMoodFilter);
            },
          ),
          Consumer<NotificationProvider>(
            builder: (context, notificationProvider, child) {
              return LakeDockActionButton(
                tooltip: '消息通知',
                icon: Icons.notifications_none_rounded,
                badgeCount: notificationProvider.hasUnread
                    ? notificationProvider.unreadCount
                    : 0,
                onPressed: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const NotificationScreen(),
                    ),
                  );
                  notificationProvider.loadUnreadCount();
                },
              );
            },
          ),
        ],
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: WaterBackground(
              showHorizon: true,
              horizonRatio: 0.145,
              moodTint: activeFilterConfig?.primary,
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: FloatingParticles(
                count: 6,
                color: (isDark ? const Color(0xFF93C5FD) : AppTheme.primaryColor)
                    .withValues(alpha: isDark ? 0.16 : 0.12),
              ),
            ),
          ),
          _buildContent(),
          if (_showMoodFilter)
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: () => setState(() => _showMoodFilter = false),
              ),
            ),
          // 可折叠悬浮水玻璃心情筛选抽屉（默认隐藏，点击顶栏筛选按钮优雅展开）
          Positioned(
            top: MediaQuery.of(context).padding.top + kLakeTopDockHeight + 4,
            left: 14,
            right: 14,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, anim) => FadeTransition(
                opacity: anim,
                child: SizeTransition(
                  sizeFactor: anim,
                  axisAlignment: -1.0,
                  child: child,
                ),
              ),
              child: _showMoodFilter
                  ? _buildMoodFilterOverlay(context)
                  : const SizedBox.shrink(),
            ),
          ),
        ],
      ),
    );
  }

  /// 顶栏中央的暖心寄语（随整个液态玻璃顶栏一起向中心收缩并消隐）
  Widget _buildWarmDockTitle(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hour = DateTime.now().hour;
    final warmMessage = isDark
        ? '星光落湖，安心入眠'
        : (hour >= 5 && hour < 11
            ? '晨光落湖，不必赶路'
            : hour >= 11 && hour < 17
                ? '微风拂湖，放下心事'
                : hour >= 17 && hour < 20
                    ? '晚风正轻，靠岸歇息'
                    : '晴空落湖，慢慢呼吸');

    return Text(
      warmMessage,
      maxLines: 1,
      overflow: TextOverflow.fade,
      softWrap: false,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: 14.5,
        fontWeight: FontWeight.w600,
        color: AppTheme.adaptiveTitleColor(context),
        letterSpacing: 0.9,
      ),
    );
  }

  /// 悬浮玻璃心情筛选抽屉（点击顶栏筛选按钮展开，选中即收起）
  Widget _buildMoodFilterOverlay(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;

    return ClipRRect(
      key: const ValueKey('mood_filter_tray'),
      borderRadius: BorderRadius.circular(20),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: isDark
                  ? [
                      const Color(0xFF1E304F).withValues(alpha: 0.86),
                      const Color(0xFF132036).withValues(alpha: 0.82),
                    ]
                  : [
                      Colors.white.withValues(alpha: 0.82),
                      const Color(0xFFEAF3FF).withValues(alpha: 0.72),
                    ],
            ),
            border: Border.all(
              color: isDark
                  ? const Color(0xFFBFDBFE).withValues(alpha: 0.18)
                  : Colors.white.withValues(alpha: 0.88),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: (isDark ? Colors.black : const Color(0xFF1B52A8))
                    .withValues(alpha: isDark ? 0.34 : 0.12),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: _filterOptions.map((mood) {
              final selected = _selectedMoodFilter == mood;
              final config = mood == null ? null : MoodColors.getConfig(mood);
              final label = config?.name ?? '全部';
              final chipColor = config?.primary ?? colorScheme.primary;
              final onChipColor = chipColor.computeLuminance() > 0.35
                  ? const Color(0xFF0A1525)
                  : Colors.white;

              return GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() {
                    _selectedMoodFilter = mood;
                    _showMoodFilter = false;
                  });
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                  decoration: BoxDecoration(
                    color: selected
                        ? chipColor
                        : (isDark
                            ? Colors.white.withValues(alpha: 0.08)
                            : Colors.white.withValues(alpha: 0.65)),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: selected
                          ? Colors.transparent
                          : (isDark
                              ? Colors.white.withValues(alpha: 0.12)
                              : const Color(0xFFD6E4F7)),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (config != null) ...[
                        Container(
                          width: 6.5,
                          height: 6.5,
                          decoration: BoxDecoration(
                            color: selected
                                ? onChipColor
                                : config.adaptiveAccentColor(
                                    Theme.of(context).brightness),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight:
                              selected ? FontWeight.w600 : FontWeight.w500,
                          color: selected
                              ? onChipColor
                              : AppTheme.adaptiveTitleColor(context),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ),
    );
  }

  /// 顶栏下方克制留白（紧贴顶栏进入心石流，不再留大块空白）
  Widget _buildLakeHorizonHeader(BuildContext context, int totalCount) {
    return const SizedBox(height: 6);
  }

  /// 根据数据状态构建内容区域：skeleton / error / empty / 石头列表
  Widget _buildContent() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;
    final stoneProvider = context.watch<StoneProvider>();
    final allStones = stoneProvider.stones;
    final stones = _applyFilter(allStones);
    final topInset = MediaQuery.of(context).padding.top + kLakeTopDockHeight + 8;

    if (allStones.isEmpty && stoneProvider.isLoading) {
      return Padding(
        padding: EdgeInsets.only(top: topInset),
        child: const StoneSkeletonList(itemCount: 4),
      );
    }

    if (allStones.isEmpty && stoneProvider.errorMessage != null) {
      return StatusView(
        type: StatusType.error,
        errorMessage: stoneProvider.errorMessage,
        onRetry: () => stoneProvider.refreshFeed(includeWeather: false),
      );
    }

    if (allStones.isEmpty) {
      return StatusView(
        type: StatusType.empty,
        onRetry: () => stoneProvider.refreshFeed(includeWeather: false),
      );
    }

    return RefreshIndicator(
      onRefresh: _onRefresh,
      color: colorScheme.primary,
      backgroundColor: isDark ? AppTheme.nightSurface : Colors.white,
      child: ListView.builder(
        controller: _scrollController,
        padding: EdgeInsets.only(
          top: topInset,
          bottom: 104,
          left: 16,
          right: 16,
        ),
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        itemCount: stones.isEmpty
            ? 2
            : stones.length + 1 + (stoneProvider.hasMore ? 1 : 0),
        itemBuilder: (context, index) {
          if (index == 0) {
            return _buildLakeHorizonHeader(context, allStones.length);
          }

          if (stones.isEmpty) {
            return Padding(
              padding: const EdgeInsets.only(top: 32),
              child: Center(
                child: Text(
                  '暂无该心情的石头',
                  style: TextStyle(
                    color: AppTheme.adaptiveSubtitleColor(context),
                    fontSize: 14,
                  ),
                ),
              ),
            );
          }

          final stoneIndex = index - 1;
          if (stoneIndex == stones.length) {
            return stoneProvider.isLoadingMore
                ? Padding(
                    padding: const EdgeInsets.all(18),
                    child: Center(
                      child: SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: colorScheme.primary,
                        ),
                      ),
                    ),
                  )
                : const SizedBox(height: 40);
          }

          final stone = stones[stoneIndex];
          return StaggeredListItem(
            index: stoneIndex.clamp(0, 6),
            child: Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: StoneCard(
                key: ValueKey(stone.stoneId),
                stone: stone,
                onInteractionCountsChanged: (rippleCount, boatCount) {
                  context.read<StoneProvider>().applyServerInteractionCounts(
                        stone.stoneId,
                        rippleCount: rippleCount,
                        boatCount: boatCount,
                      );
                },
                onDeleted: () {
                  context
                      .read<StoneProvider>()
                      .removeStoneLocally(stone.stoneId);
                },
              ),
            ),
          );
        },
      ),
    );
  }
}

