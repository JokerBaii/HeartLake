// 心湖悬浮液态玻璃顶栏（Liquid Glass Floating Top Dock）
//
// 遵循 Apple HIG Liquid Glass 层次规范：
// - 仅用于悬浮导航功能层，不污染内容层卡片；
// - 多层光学质感：背景模糊 + 顶部高光折射边 + 玻璃外描边 + 柔和悬浮阴影；
// - 顶部自带柔和边缘渐变过渡（Scroll Edge Effect），让滚动内容柔和隐入顶栏下方；
// - 内置 44x44 触控热区的玻璃质感圆形按钮 [LakeDockActionButton]。

import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../utils/app_theme.dart';

/// 悬浮液态玻璃顶栏标准内容高度（不含系统状态栏安全区）
const double kLakeTopDockHeight = 68.0;

/// 心湖悬浮液态玻璃顶栏
class LakeTopDock extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final Widget? titleWidget;
  final Widget? leading;
  final List<Widget> actions;
  final PreferredSizeWidget? bottom;

  /// 可选滚动收拢进度（0.0 = 完整展开，1.0 = 整个玻璃 Dock 从两侧向正中收缩并消失）
  final ValueListenable<double>? collapseProgress;

  /// 二级页面自动显示左侧玻璃返回按钮
  final bool showBack;

  const LakeTopDock({
    super.key,
    required this.title,
    this.titleWidget,
    this.leading,
    this.actions = const [],
    this.bottom,
    this.collapseProgress,
    this.showBack = false,
  });

  @override
  Size get preferredSize => Size.fromHeight(
        kLakeTopDockHeight + (bottom?.preferredSize.height ?? 0),
      );

  @override
  Widget build(BuildContext context) {
    final progress = collapseProgress;
    if (progress == null) {
      return _buildDock(context, 0.0);
    }
    return ValueListenableBuilder<double>(
      valueListenable: progress,
      builder: (context, value, _) => _buildDock(context, value.clamp(0.0, 1.0)),
    );
  }

  Widget _buildDock(BuildContext context, double rawProgress) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final highContrast = MediaQuery.highContrastOf(context);
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final topPad = MediaQuery.of(context).padding.top;
    final eased = Curves.easeInOutCubic.transform(rawProgress);
    final dockOpacity =
        rawProgress <= 0.0 ? 1.0 : (1.0 - ((rawProgress - 0.12) / 0.88).clamp(0.0, 1.0));
    final contentOpacity = (1.0 - rawProgress * 1.45).clamp(0.0, 1.0);
    final veilOpacity = (1.0 - eased).clamp(0.0, 1.0);
    final capsuleHeight = lerpDouble(52.0, 28.0, eased)!;
    final verticalShift = -eased * 12.0;

    return IgnorePointer(
      ignoring: rawProgress > 0.72,
      child: Stack(
        children: [
          // 柔和顶部边缘过渡幕（随整个顶栏收拢同步消隐）
          if (veilOpacity > 0.01)
            Positioned.fill(
              child: IgnorePointer(
                child: Opacity(
                  opacity: veilOpacity,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: isDark
                            ? [
                                const Color(0xFF0A1324)
                                    .withValues(alpha: 0.70),
                                const Color(0xFF0A1324)
                                    .withValues(alpha: 0.20),
                                Colors.transparent,
                              ]
                            : [
                                const Color(0xFFEAF1F7)
                                    .withValues(alpha: 0.72),
                                const Color(0xFFEEF4F9)
                                    .withValues(alpha: 0.24),
                                Colors.transparent,
                              ],
                        stops: const [0.0, 0.62, 1.0],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          // 悬浮液态玻璃胶囊主体（随上滑从左右两侧对称向中心收拢并最终消失）
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(height: topPad + 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final fullWidth = constraints.maxWidth;
                    final minWidth = fullWidth < 48.0 ? fullWidth : 44.0;
                    final capsuleWidth =
                        lerpDouble(fullWidth, minWidth, eased)!;

                    if (dockOpacity <= 0.01) {
                      return const SizedBox(height: 52);
                    }

                    return SizedBox(
                      height: 52,
                      width: fullWidth,
                      child: Align(
                        alignment: Alignment.center,
                        child: Transform.translate(
                          offset: Offset(0, verticalShift),
                          child: Opacity(
                            opacity: dockOpacity,
                            child: Container(
                              width: capsuleWidth,
                              height: capsuleHeight,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(26),
                                boxShadow: isDark
                                    ? [
                                        BoxShadow(
                                          color: Colors.black
                                              .withValues(alpha: 0.44),
                                          blurRadius: 22,
                                          offset: const Offset(0, 8),
                                        ),
                                        BoxShadow(
                                          color: const Color(0xFF60A5FA)
                                              .withValues(alpha: 0.08),
                                          blurRadius: 12,
                                          offset: const Offset(0, 1),
                                        ),
                                      ]
                                    : [
                                        BoxShadow(
                                          color: const Color(0xFF1B52A8)
                                              .withValues(alpha: 0.10),
                                          blurRadius: 20,
                                          offset: const Offset(0, 6),
                                        ),
                                        BoxShadow(
                                          color: const Color(0xFF0F294A)
                                              .withValues(alpha: 0.04),
                                          blurRadius: 3,
                                          offset: const Offset(0, 1),
                                        ),
                                      ],
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(26),
                                child: BackdropFilter(
                                  filter: ImageFilter.blur(
                                    sigmaX: highContrast ? 0 : 14,
                                    sigmaY: highContrast ? 0 : 14,
                                  ),
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      // Apple HIG Liquid Glass：半透折射毛玻璃层，透现下方宋画云山
                                      DecoratedBox(
                                        decoration: BoxDecoration(
                                          borderRadius:
                                              BorderRadius.circular(26),
                                          gradient: LinearGradient(
                                            begin: Alignment.topCenter,
                                            end: Alignment.bottomCenter,
                                            colors: highContrast
                                                ? (isDark
                                                    ? const [
                                                        Color(0xFF152236),
                                                        Color(0xFF101B2C),
                                                      ]
                                                    : const [
                                                        Color(0xFFFFFFFF),
                                                        Color(0xFFF3F7FB),
                                                      ])
                                                : (isDark
                                                    ? [
                                                        const Color(0xFF15263F)
                                                            .withValues(
                                                                alpha: 0.66),
                                                        const Color(0xFF0E1B30)
                                                            .withValues(
                                                                alpha: 0.58),
                                                      ]
                                                    : [
                                                        const Color(0xFFFAFBFD)
                                                            .withValues(
                                                                alpha: 0.62),
                                                        const Color(0xFFEAF2F9)
                                                            .withValues(
                                                                alpha: 0.50),
                                                      ]),
                                          ),
                                          border: Border.all(
                                            color: isDark
                                                ? const Color(0xFFC8DCF4)
                                                    .withValues(alpha: 0.20)
                                                : Colors.white
                                                    .withValues(alpha: 0.72),
                                            width: 0.95,
                                          ),
                                        ),
                                      ),
                                      // 顶部细镜面高光折射弧线
                                      Positioned(
                                        top: 1,
                                        left: 16,
                                        right: 16,
                                        height: 1.4,
                                        child: IgnorePointer(
                                          child: DecoratedBox(
                                            decoration: BoxDecoration(
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                              gradient: LinearGradient(
                                                colors: [
                                                  Colors.white
                                                      .withValues(alpha: 0.0),
                                                  Colors.white.withValues(
                                                      alpha:
                                                          isDark ? 0.28 : 0.96),
                                                  Colors.white
                                                      .withValues(alpha: 0.0),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      // 底部极细内反射微光
                                      Positioned(
                                        bottom: 1,
                                        left: 20,
                                        right: 20,
                                        height: 1,
                                        child: IgnorePointer(
                                          child: DecoratedBox(
                                            decoration: BoxDecoration(
                                              gradient: LinearGradient(
                                                colors: [
                                                  Colors.transparent,
                                                  (isDark
                                                          ? const Color(
                                                              0xFF60A5FA)
                                                          : const Color(
                                                              0xFF2563C4))
                                                      .withValues(
                                                          alpha: isDark
                                                              ? 0.16
                                                              : 0.12),
                                                  Colors.transparent,
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      // 顶栏内容（以满宽布局并由收缩胶囊自然向中裁切渐隐，避免溢出抖动）
                                      Opacity(
                                        opacity: contentOpacity,
                                        child: OverflowBox(
                                          alignment: Alignment.center,
                                          minWidth: fullWidth,
                                          maxWidth: fullWidth,
                                          minHeight: 52,
                                          maxHeight: 52,
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 6),
                                            child: Stack(
                                              alignment: Alignment.center,
                                              children: [
                                                Align(
                                                  alignment:
                                                      Alignment.centerLeft,
                                                  child: leading ??
                                                      (showBack
                                                          ? LakeDockActionButton(
                                                              tooltip: '返回',
                                                              icon: Icons
                                                                  .arrow_back_ios_new_rounded,
                                                              onPressed: () =>
                                                                  Navigator.maybePop(
                                                                      context),
                                                            )
                                                          : const SizedBox
                                                              .shrink()),
                                                ),
                                                Padding(
                                                  padding: EdgeInsets.symmetric(
                                                    horizontal:
                                                        actions.length >= 2
                                                            ? 90
                                                            : 56,
                                                  ),
                                                  child: titleWidget ??
                                                      Text(
                                                        title,
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: TextStyle(
                                                          fontSize: 17,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          color: titleColor,
                                                          letterSpacing: 1.4,
                                                        ),
                                                      ),
                                                ),
                                                Align(
                                                  alignment:
                                                      Alignment.centerRight,
                                                  child: Row(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: actions,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              if (bottom != null) bottom!,
            ],
          ),
        ],
      ),
    );
  }
}

/// 嵌入液态玻璃顶栏的精致圆形玻璃按钮（44×44 触控热区）
class LakeDockActionButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final Color? iconColor;
  final int badgeCount;
  final Color? indicatorDotColor;

  const LakeDockActionButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.iconColor,
    this.badgeCount = 0,
    this.indicatorDotColor,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final resolvedIconColor =
        iconColor ?? AppTheme.adaptiveTitleColor(context);

    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onPressed,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 44,
            height: 44,
            child: Center(
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: isDark
                            ? [
                                Colors.white.withValues(alpha: 0.13),
                                Colors.white.withValues(alpha: 0.05),
                              ]
                            : [
                                Colors.white.withValues(alpha: 0.62),
                                const Color(0xFFE5F0FE)
                                    .withValues(alpha: 0.36),
                              ],
                      ),
                      border: Border.all(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.14)
                            : Colors.white.withValues(alpha: 0.80),
                        width: 0.9,
                      ),
                      boxShadow: isDark
                          ? null
                          : [
                              BoxShadow(
                                color: const Color(0xFF1B52A8)
                                    .withValues(alpha: 0.08),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ],
                    ),
                    child: Icon(
                      icon,
                      size: 19,
                      color: resolvedIconColor,
                    ),
                  ),
                  if (indicatorDotColor != null && badgeCount == 0)
                    Positioned(
                      right: 1,
                      top: 1,
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: indicatorDotColor,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color:
                                isDark ? const Color(0xFF152338) : Colors.white,
                            width: 1.3,
                          ),
                        ),
                      ),
                    ),
                  if (badgeCount > 0)
                    Positioned(
                      right: -1,
                      top: -2,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 4.5, vertical: 1.5),
                        constraints: const BoxConstraints(
                            minWidth: 16, minHeight: 16),
                        decoration: BoxDecoration(
                          color: AppTheme.errorColor,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color:
                                isDark ? const Color(0xFF152338) : Colors.white,
                            width: 1.4,
                          ),
                        ),
                        child: Text(
                          badgeCount > 99 ? '99+' : '$badgeCount',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                            height: 1.1,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
