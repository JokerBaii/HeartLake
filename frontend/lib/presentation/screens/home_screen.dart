// 主页框架
//
// 底部导航栏和页面切换容器，管理观湖、发现、投石、好友、个人中心等Tab页。

import 'dart:ui';
import 'package:provider/provider.dart';
import '../providers/theme_provider.dart';
import '../widgets/water_background.dart';
import 'package:flutter/material.dart';
import 'lake_screen.dart';
import 'discover_screen.dart';
import 'publish_screen.dart';
import 'friends_screen.dart';
import 'profile_screen.dart';
import '../widgets/lake_icon_badge.dart';
import '../widgets/lake_symbol.dart';

/// 应用主页框架
///
/// 底部五个 Tab：观湖、共鸣、投石、好友、倒影。
/// 采用懒加载策略：Tab 首次访问时才创建页面实例，
/// 创建后缓存在 [_cachedTabs] 中避免重复构建。
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

/// 应用主页框架的状态管理
///
/// 使用 [IndexedStack] 保持各 Tab 页面状态，配合懒加载避免一次性创建所有页面。
class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  int _preloadVersion = 0;
  Set<LakeBackdropStyle> _preloaded = {};
  final _sinceRefresh = Stopwatch()..start();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final state = context.watch<ThemeProvider>();
    final scenes = {
      for (final scene in const [
        LakeBackdropStyle.qinglan,
        LakeBackdropStyle.zhuying,
        LakeBackdropStyle.muxia,
        LakeBackdropStyle.songyan,
        LakeBackdropStyle.xiaowu,
      ])
        WaterBackground.effectiveScene(scene, state, state.isDarkMode),
    };
    if (scenes.length == _preloaded.length && _preloaded.containsAll(scenes)) {
      return;
    }
    _preloaded = scenes;
    final version = ++_preloadVersion;
    // 先绘制当前标签，再逐张预热其他页面，固定画卷时无需额外解码。
    if (scenes.length > 1) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        for (final scene in scenes) {
          if (!mounted || version != _preloadVersion) return;
          await precacheImage(AssetImage(scene.assetPath), context);
        }
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _selectedIndex == 0) {
      _lakeScreenKey.currentState?.refreshStones();
    }
  }

  int _selectedIndex = 0;

  /// 通过 GlobalKey 持有 LakeScreenState 引用，用于跨 Tab 触发刷新
  final GlobalKey<LakeScreenState> _lakeScreenKey =
      GlobalKey<LakeScreenState>();

  // 记录哪些 Tab 曾经被访问过，首次访问时才创建页面
  final Set<int> _initializedTabs = {0};
  // 缓存已创建的 Tab 页面实例，避免重复构建
  final Map<int, Widget> _cachedTabs = {};

  /// Tab 切换回调，切换到观湖页面时静默刷新石头列表
  void _onTabTapped(int index) {
    if (index == _selectedIndex) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (index == 0 && _sinceRefresh.elapsed >= const Duration(seconds: 15)) {
      _sinceRefresh.reset();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _selectedIndex == 0) {
          _lakeScreenKey.currentState?.refreshStones();
        }
      });
    }

    setState(() {
      _selectedIndex = index;
      _initializedTabs.add(index);
    });
  }

  /// 按需创建并缓存 Tab 页面，使用 putIfAbsent 保证同一 Tab 只创建一次
  Widget _buildTab(int index) {
    return _cachedTabs.putIfAbsent(index, () {
      switch (index) {
        case 0:
          return LakeScreen(key: _lakeScreenKey);
        case 1:
          return const DiscoverScreen();
        case 2:
          return PublishScreen(
            onPublished: () {
              if (!mounted) return;
              setState(() {
                _selectedIndex = 0;
              });
              _lakeScreenKey.currentState?.refreshStones();
            },
          );
        case 3:
          return const FriendsScreen();
        case 4:
          return const ProfileScreen();
        default:
          return const SizedBox.shrink();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      extendBody: true,
      body: IndexedStack(
        index: _selectedIndex,
        children: List.generate(5, (index) {
          if (_initializedTabs.contains(index)) {
            return TickerMode(
                enabled: index == _selectedIndex, child: _buildTab(index));
          }
          return const SizedBox.shrink();
        }),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(14, 0, 14, 10),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            boxShadow: isDark
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.48),
                      blurRadius: 24,
                      offset: const Offset(0, 8),
                    ),
                    BoxShadow(
                      color: const Color(0xFF60A5FA).withValues(alpha: 0.08),
                      blurRadius: 12,
                      offset: const Offset(0, -1),
                    ),
                  ]
                : [
                    BoxShadow(
                      color: const Color(0xFF1B52A8).withValues(alpha: 0.14),
                      blurRadius: 24,
                      offset: const Offset(0, 8),
                    ),
                    BoxShadow(
                      color: const Color(0xFF0F294A).withValues(alpha: 0.05),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ],
          ),
          child: RepaintBoundary(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(28),
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: isDark
                          ? [
                              const Color(0xFF15263F).withValues(alpha: 0.68),
                              const Color(0xFF0E1B30).withValues(alpha: 0.60),
                            ]
                          : [
                              const Color(0xFFFAFBFD).withValues(alpha: 0.64),
                              const Color(0xFFEAF2F9).withValues(alpha: 0.54),
                            ],
                    ),
                    border: Border.all(
                      color: isDark
                          ? const Color(0xFFC8DCF4).withValues(alpha: 0.20)
                          : Colors.white.withValues(alpha: 0.72),
                      width: 0.95,
                    ),
                  ),
                  child: NavigationBarTheme(
                    data: Theme.of(context).navigationBarTheme.copyWith(
                          backgroundColor: Colors.transparent,
                          indicatorColor: Colors.transparent,
                          height: 64,
                        ),
                    child: NavigationBar(
                      selectedIndex: _selectedIndex,
                      onDestinationSelected: _onTabTapped,
                      destinations: [
                        NavigationDestination(
                          icon: LakeSymbol(
                            LakeSymbolKind.lake,
                            size: 26,
                            color: isDark
                                ? const Color(0xFFA8BDD4)
                                : const Color(0xFF4F667E),
                            hierarchical: false,
                          ),
                          selectedIcon: const LakeNavSelectedGlyph(
                            symbol: LakeSymbolKind.lake,
                          ),
                          label: '观湖',
                        ),
                        NavigationDestination(
                          icon: LakeSymbol(
                            LakeSymbolKind.resonance,
                            size: 26,
                            color: isDark
                                ? const Color(0xFFA8BDD4)
                                : const Color(0xFF4F667E),
                            hierarchical: false,
                          ),
                          selectedIcon: const LakeNavSelectedGlyph(
                            symbol: LakeSymbolKind.resonance,
                          ),
                          label: '共鸣',
                        ),
                        NavigationDestination(
                          icon: LakeSymbol(
                            LakeSymbolKind.throwStone,
                            size: 26,
                            color: isDark
                                ? const Color(0xFFA8BDD4)
                                : const Color(0xFF4F667E),
                            hierarchical: false,
                          ),
                          selectedIcon: const LakeNavSelectedGlyph(
                            symbol: LakeSymbolKind.throwStone,
                          ),
                          label: '投石',
                        ),
                        NavigationDestination(
                          icon: LakeSymbol(
                            LakeSymbolKind.friends,
                            size: 26,
                            color: isDark
                                ? const Color(0xFFA8BDD4)
                                : const Color(0xFF4F667E),
                            hierarchical: false,
                          ),
                          selectedIcon: const LakeNavSelectedGlyph(
                            symbol: LakeSymbolKind.friends,
                          ),
                          label: '好友',
                        ),
                        NavigationDestination(
                          icon: LakeSymbol(
                            LakeSymbolKind.reflection,
                            size: 26,
                            color: isDark
                                ? const Color(0xFFA8BDD4)
                                : const Color(0xFF4F667E),
                            hierarchical: false,
                          ),
                          selectedIcon: const LakeNavSelectedGlyph(
                            symbol: LakeSymbolKind.reflection,
                          ),
                          label: '倒影',
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
