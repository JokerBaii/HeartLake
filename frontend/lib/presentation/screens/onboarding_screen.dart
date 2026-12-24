// 新用户引导页面
//
// 介绍心湖核心概念，引导新用户了解投石、涟漪、纸船等功能。

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../utils/storage_util.dart';
import '../widgets/water_background.dart';
import '../../utils/app_theme.dart';
import '../providers/theme_provider.dart';

/// 新用户引导页面
///
/// 首次安装时展示，通过多页滑动介绍心湖的核心概念：
/// 投石、涟漪、纸船、匿名社交等。
/// 完成引导后标记 SharedPreferences，后续启动不再展示。
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _controller = PageController();
  int _currentPage = 0;
  bool _isNavigating = false;
  String? _persistError;

  /// 完成引导流程，写入 SharedPreferences 标记并跳转首页。
  Future<void> _completeOnboarding() async {
    if (_isNavigating) return;
    setState(() {
      _isNavigating = true;
      _persistError = null;
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      final userId = await StorageUtil.getUserId();
      final onboardingSaved = await prefs.setBool('onboarding_done', true);
      if (!onboardingSaved) {
        throw StateError('failed to persist onboarding_done');
      }
      if (userId != null && userId.isNotEmpty) {
        final userOnboardingSaved =
            await prefs.setBool('onboarding_done_user_$userId', true);
        if (!userOnboardingSaved) {
          throw StateError('failed to persist onboarding_done_user_$userId');
        }
      }
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'OnboardingScreen',
          context: ErrorDescription('while persisting onboarding completion'),
        ),
      );
      if (!mounted) return;
      setState(() {
        _isNavigating = false;
        _persistError = '引导状态保存失败，请检查存储后重试';
      });
      return;
    }
    if (!mounted) return;
    context.go('/home');
  }

  VoidCallback? _buildPrimaryAction() {
    if (_isNavigating) return null;
    if (_currentPage == _pages.length - 1) {
      return _completeOnboarding;
    }
    return () => _controller.nextPage(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
  }

  /// 引导页内容数据，每项对应一个滑动页面
  static const _pages = [
    _PageData(
      icon: Icons.lens_blur,
      title: '石头',
      subtitle: '投入心湖的情绪',
      description: '每一颗石头都是你内心的声音\n轻轻投入湖中，让情绪找到归宿',
      color: AppTheme.warmOrange,
    ),
    _PageData(
      icon: Icons.water_drop_outlined,
      title: '涟漪',
      subtitle: '温暖的回应',
      description: '当有人被你的故事触动\n涟漪便会轻轻荡漾开来',
      color: AppTheme.skyBlue,
    ),
    _PageData(
      icon: Icons.sailing_outlined,
      title: '纸船',
      subtitle: '石头下的回应',
      description: '在石头下写一只纸船评论\n让温暖在公开互动中被看见',
      color: AppTheme.gentlePurple,
    ),
    _PageData(
      icon: Icons.lightbulb_outline,
      title: '守护者',
      subtitle: '守护心湖的光',
      description: '在他人需要时点亮一盏灯\n成为黑夜中温暖的陪伴',
      color: AppTheme.accentColor,
    ),
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;

    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned.fill(
            child: WaterBackground(showHorizon: true, horizonRatio: 0.34, scene: LakeBackdropStyle.canyang),
          ),
          SafeArea(
            child: Column(
              children: [
                Align(
                  alignment: Alignment.topRight,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 12, top: 6),
                    child: TextButton(
                      onPressed: _isNavigating ? null : _completeOnboarding,
                      child: Text(
                        '跳过',
                        style: TextStyle(
                          color: subtitleColor,
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: PageView.builder(
                    controller: _controller,
                    onPageChanged: (i) => setState(() => _currentPage = i),
                    itemCount: _pages.length,
                    itemBuilder: (_, i) =>
                        _buildPage(_pages[i], isDark, titleColor, subtitleColor),
                  ),
                ),
                _buildIndicator(isDark, accent),
                Padding(
                  padding: const EdgeInsets.fromLTRB(28, 22, 28, 24),
                  child: SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: FilledButton(
                      onPressed: _buildPrimaryAction(),
                      style: FilledButton.styleFrom(
                        backgroundColor: accent,
                        foregroundColor:
                            isDark ? const Color(0xFF081426) : Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(26),
                        ),
                      ),
                      child: Text(
                        _currentPage == _pages.length - 1 ? '步入心湖' : '继续',
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 1.2,
                        ),
                      ),
                    ),
                  ),
                ),
                if (_persistError != null)
                  Padding(
                    padding:
                        const EdgeInsets.only(left: 24, right: 24, bottom: 20),
                    child: Text(
                      _persistError!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppTheme.errorColor,
                        fontSize: 13,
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

  /// 构建单个引导页内容（克制图标徽章 + 清晰双模式排版）
  Widget _buildPage(
    _PageData data,
    bool isDark,
    Color titleColor,
    Color subtitleColor,
  ) {
    final badgeAccent = isDark
        ? Color.lerp(data.color, Colors.white, 0.25)!
        : data.color;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 34),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(height: 48),
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: data.color.withValues(alpha: isDark ? 0.16 : 0.12),
              shape: BoxShape.circle,
              border: Border.all(
                color: badgeAccent.withValues(alpha: 0.34),
                width: 1,
              ),
            ),
            child: Icon(data.icon, size: 32, color: badgeAccent),
          ),
          const SizedBox(height: 30),
          Text(
            data.title,
            style: TextStyle(
              fontSize: 30,
              fontWeight: FontWeight.w300,
              color: titleColor,
              letterSpacing: 4,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            data.subtitle,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w500,
              color: badgeAccent,
              letterSpacing: 1.0,
            ),
          ),
          const SizedBox(height: 18),
          Text(
            data.description,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14.5,
              color: subtitleColor,
              height: 1.75,
            ),
          ),
        ],
      ),
    );
  }

  /// 底部页面指示器，当前页高亮并拉宽
  Widget _buildIndicator(bool isDark, Color accent) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(
        _pages.length,
        (i) => AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          margin: const EdgeInsets.symmetric(horizontal: 4),
          width: _currentPage == i ? 22 : 7,
          height: 7,
          decoration: BoxDecoration(
            color: _currentPage == i
                ? accent
                : (isDark ? Colors.white : const Color(0xFF2563C4))
                    .withValues(alpha: 0.22),
            borderRadius: BorderRadius.circular(999),
          ),
        ),
      ),
    );
  }
}

/// 单个引导页的数据模型
class _PageData {
  final IconData icon;
  final String title;
  final String subtitle;
  final String description;
  final Color color;
  const _PageData(
      {required this.icon,
      required this.title,
      required this.subtitle,
      required this.description,
      required this.color});
}
