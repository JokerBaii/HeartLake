// 心湖动态流界面
//
// 展示心湖社区的实时动态信息流。

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../utils/app_theme.dart';
import '../providers/stone_provider.dart';
import '../widgets/lake_top_dock.dart';
import '../widgets/stone_card/stone_card.dart';
import '../widgets/water_background.dart';
import '../providers/theme_provider.dart';

/// 心湖动态流页面，按时间线展示最新石头
///
/// 石头列表与实时同步统一交给 [StoneProvider]，页面只负责滚动和展示。
/// 同时展示湖面气象横幅，避免页面层重复持有 service 与 websocket 状态。
class LakeFeedScreen extends StatefulWidget {
  const LakeFeedScreen({super.key});

  @override
  State<LakeFeedScreen> createState() => _LakeFeedScreenState();
}

class _LakeFeedScreenState extends State<LakeFeedScreen> {
  final ScrollController _scrollController = ScrollController();
  late final StoneProvider _stoneProvider;

  int _weatherCount(Map<String, dynamic> weather, String key) {
    final value = weather[key];
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  String _weatherStoneSummary(Map<String, dynamic> weather) {
    final hasRecent = weather.containsKey('recent_stones');
    final recent = hasRecent
        ? _weatherCount(weather, 'recent_stones')
        : _weatherCount(weather, 'total_stones');
    final total = _weatherCount(weather, 'total_stones');
    if (hasRecent && total > 0 && total != recent) {
      return '近24小时 $recent 颗 / 总计 $total 颗';
    }
    return '近24小时 $recent 颗石子';
  }

  @override
  void initState() {
    super.initState();
    _stoneProvider = context.read<StoneProvider>();
    _scrollController.addListener(_onScroll);
    Future.microtask(() async {
      if (!mounted) return;
      await _stoneProvider.activateLakeRealtime();
      await _stoneProvider.ensureLakeFeedLoaded(includeWeather: true);
    });
  }

  /// 并行加载湖面气象和石头列表
  Future<void> _loadData() async {
    await _stoneProvider.refreshFeed(includeWeather: true);
  }

  /// 滚动监听回调，距离底部 200px 时自动加载下一页
  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      if (_stoneProvider.hasMore && !_stoneProvider.isLoadingMore) {
        unawaited(_stoneProvider.loadMore());
      }
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _stoneProvider.deactivateLakeRealtime();
    super.dispose();
  }

  Widget _buildWeatherStrip(
    BuildContext context,
    Map<String, dynamic> weather,
    bool isDark,
  ) {
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final glassFill = isDark
        ? const Color(0xFF16253D).withValues(alpha: 0.56)
        : Colors.white.withValues(alpha: 0.44);
    final glassBorder = isDark
        ? const Color(0xFFBFDBFE).withValues(alpha: 0.14)
        : Colors.white.withValues(alpha: 0.72);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: glassFill,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: glassBorder, width: 1),
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: accent.withValues(alpha: isDark ? 0.18 : 0.12),
                  ),
                  child: Icon(
                    Icons.water_rounded,
                    size: 21,
                    color: accent,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        weather['description']?.toString() ?? '湖面平静',
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                          color: titleColor,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _weatherStoneSummary(weather),
                        style: TextStyle(
                          fontSize: 12.5,
                          color: subtitleColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Container(
            height: 1,
            margin: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Colors.transparent,
                  (isDark ? const Color(0xFF93C5FD) : AppTheme.primaryColor)
                      .withValues(alpha: isDark ? 0.16 : 0.14),
                  Colors.transparent,
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final mediaPadding = MediaQuery.of(context).padding;
    final topClearance = mediaPadding.top + kLakeTopDockHeight + 12;
    final bottomClearance = mediaPadding.bottom + 24;
    final glassFill = isDark
        ? const Color(0xFF16253D).withValues(alpha: 0.56)
        : Colors.white.withValues(alpha: 0.44);
    final glassBorder = isDark
        ? const Color(0xFFBFDBFE).withValues(alpha: 0.14)
        : Colors.white.withValues(alpha: 0.72);

    final stoneProvider = context.watch<StoneProvider>();
    final stones = stoneProvider.stones;
    final weather = stoneProvider.weather;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: LakeTopDock(
        title: '湖面动态',
        showBack: true,
        actions: [
          LakeDockActionButton(
            icon: Icons.refresh_rounded,
            tooltip: '刷新',
            onPressed: _loadData,
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned.fill(
            child: WaterBackground(showHorizon: true, scene: LakeBackdropStyle.daishan),
          ),
          stoneProvider.isLoading && stones.isEmpty
              ? Center(
                  child: Padding(
                    padding: EdgeInsets.only(top: topClearance * 0.5),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: accent,
                        ),
                        const SizedBox(height: 14),
                        Text(
                          '正在倾听湖面动态...',
                          style: TextStyle(
                            fontSize: 13.5,
                            color: subtitleColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadData,
                  edgeOffset: mediaPadding.top + kLakeTopDockHeight,
                  color: accent,
                  backgroundColor: isDark ? AppTheme.nightSurface : Colors.white,
                  child: CustomScrollView(
                    controller: _scrollController,
                    physics: const AlwaysScrollableScrollPhysics(),
                    slivers: [
                      SliverToBoxAdapter(
                        child: SizedBox(height: topClearance),
                      ),

                      // 湖面气象
                      if (weather != null)
                        SliverToBoxAdapter(
                          child: _buildWeatherStrip(context, weather, isDark),
                        ),

                      // 空状态或石头列表
                      if (stones.isEmpty)
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 68,
                                  height: 68,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: glassFill,
                                    border: Border.all(
                                      color: glassBorder,
                                      width: 1,
                                    ),
                                  ),
                                  child: Icon(
                                    Icons.waves_rounded,
                                    size: 32,
                                    color: accent.withValues(alpha: 0.85),
                                  ),
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  '湖面此刻很安静',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    color: titleColor,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  '下拉刷新看看新漂来的心石',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    color: subtitleColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      else
                        SliverPadding(
                          padding: EdgeInsets.fromLTRB(
                            16,
                            0,
                            16,
                            stoneProvider.isLoadingMore ? 8 : bottomClearance,
                          ),
                          sliver: SliverList(
                            delegate: SliverChildBuilderDelegate(
                              (context, index) {
                                if (index >= stones.length) return null;
                                final stone = stones[index];
                                return StoneCard(
                                  stone: stone,
                                  onInteractionCountsChanged:
                                      (rippleCount, boatCount) {
                                    _stoneProvider.applyServerInteractionCounts(
                                      stone.stoneId,
                                      rippleCount: rippleCount,
                                      boatCount: boatCount,
                                    );
                                  },
                                  onDeleted: () {
                                    _stoneProvider.removeStoneLocally(
                                      stone.stoneId,
                                    );
                                  },
                                );
                              },
                              childCount: stones.length,
                            ),
                          ),
                        ),

                      // 加载更多指示器
                      if (stoneProvider.isLoadingMore)
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(
                              16,
                              12,
                              16,
                              bottomClearance,
                            ),
                            child: Center(
                              child: SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: accent,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
        ],
      ),
    );
  }
}
