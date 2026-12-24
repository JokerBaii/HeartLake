// 宋画青蓝水墨 · 多境深邃宣纸静湖背景（Zero-Jank Ink-Wash Atmosphere）
//
// 支持四套同源宋韵水墨画卷（青岚黛山 / 烟波青黛 / 暮岚烟霞 / 霜月墨湖）：
// - 全屏真实呈现深邃矿彩水墨山水与湖波倒影，彻底消除苍白发灰与「看不见背景」的问题；
// - 遵循 Apple HIG 分层原则：内容层采用轻量半透宣纸材质透出画卷，悬浮导航层采用克制 Liquid Glass；
// - 默认「随境流转」：各主页面呈现不同宋韵水墨意境，用户也可在「倒影 -> 湖景画卷」自由切换；
// - 整个画布包裹在单个静态 RepaintBoundary 中，零持续 GPU 重绘开销。

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/theme_provider.dart';

class WaterBackground extends StatelessWidget {
  final bool? forceDark;
  final bool isActive;

  /// 是否充分呈现完整山水画卷（主屏 true，次级阅读页 false 时轻柔柔化）
  final bool showHorizon;

  /// 调整水墨画卷纵轴构图重心（值越小山水越靠上，默认 0.255 居中展现云山湖影）
  final double horizonRatio;

  /// 可选主题情绪微调色（极轻柔染色，不破坏水墨层次）
  final Color? moodTint;

  /// 当前页面的默认画卷风格（当用户选择「随境流转」时生效）
  final LakeBackdropStyle scene;

  const WaterBackground({
    super.key,
    this.forceDark,
    this.isActive = true,
    this.showHorizon = true,
    this.horizonRatio = 0.255,
    this.moodTint,
    this.scene = LakeBackdropStyle.qinglan,
  });

  LakeBackdropStyle _resolveUserPreference(BuildContext context) {
    try {
      return context.select<ThemeProvider, LakeBackdropStyle>(
        (p) => p.backdropStyle,
      );
    } catch (_) {
      return LakeBackdropStyle.auto;
    }
  }

  LakeBackdropStyle _resolveEffectiveScene(
    LakeBackdropStyle userPref,
    bool isDark,
  ) {
    if (userPref != LakeBackdropStyle.auto) {
      return userPref;
    }
    if (isDark && scene == LakeBackdropStyle.qinglan) {
      return LakeBackdropStyle.yueying;
    }
    return scene == LakeBackdropStyle.auto ? LakeBackdropStyle.qinglan : scene;
  }

  ({Color top, Color mid, Color bottom}) _paletteFor(
    LakeBackdropStyle style,
    bool isDark,
  ) {
    if (isDark) {
      switch (style) {
        case LakeBackdropStyle.songyan:
          return (
            top: const Color(0xFF071620),
            mid: const Color(0xFF0A1D29),
            bottom: const Color(0xFF050F17),
          );
        case LakeBackdropStyle.muxia:
          return (
            top: const Color(0xFF0E1326),
            mid: const Color(0xFF141B32),
            bottom: const Color(0xFF090D1C),
          );
        case LakeBackdropStyle.auto:
        case LakeBackdropStyle.qinglan:
        case LakeBackdropStyle.yueying:
          return (
            top: const Color(0xFF07101E),
            mid: const Color(0xFF0B172B),
            bottom: const Color(0xFF050C18),
          );
      }
    }

    switch (style) {
      case LakeBackdropStyle.songyan:
        return (
          top: const Color(0xFF9DBAC6),
          mid: const Color(0xFFB3CBD4),
          bottom: const Color(0xFF94B5C2),
        );
      case LakeBackdropStyle.muxia:
        return (
          top: const Color(0xFF9EADC8),
          mid: const Color(0xFFB9BDCB),
          bottom: const Color(0xFF94A7C4),
        );
      case LakeBackdropStyle.yueying:
        return (
          top: const Color(0xFF7C98B8),
          mid: const Color(0xFF93AEC9),
          bottom: const Color(0xFF7794B4),
        );
      case LakeBackdropStyle.auto:
      case LakeBackdropStyle.qinglan:
        return (
          top: const Color(0xFFA0BAD4),
          mid: const Color(0xFFB5CBE0),
          bottom: const Color(0xFF98B4D0),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark =
        forceDark ?? Theme.of(context).brightness == Brightness.dark;
    final userPref = _resolveUserPreference(context);
    final effectiveScene = _resolveEffectiveScene(userPref, isDark);
    final palette = _paletteFor(effectiveScene, isDark);

    Color blendTint(Color c, double amount) {
      if (moodTint == null) return c;
      return Color.lerp(c, moodTint!, amount) ?? c;
    }

    final assetPath = isDark
        ? (effectiveScene == LakeBackdropStyle.yueying ||
                effectiveScene == LakeBackdropStyle.qinglan
            ? 'assets/images/bg_yueying.jpg'
            : effectiveScene.assetPath)
        : effectiveScene.assetPath;

    final imageOpacity = isDark
        ? (showHorizon ? 0.84 : 0.48)
        : (showHorizon ? 0.96 : 0.62);

    // 居中展现云雾、深山、湖面与纸船倒影，不把远山挤出视口
    final alignmentY = ((horizonRatio - 0.25) * 0.6).clamp(-0.12, 0.12);

    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 1. 深邃沉润的宋韵矿彩底层渐变
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0.0, 0.50, 1.0],
                colors: [
                  blendTint(palette.top, isDark ? 0.08 : 0.06),
                  blendTint(palette.mid, isDark ? 0.05 : 0.04),
                  blendTint(palette.bottom, isDark ? 0.04 : 0.03),
                ],
              ),
            ),
          ),

          // 2. 全屏宋韵宣纸水墨画卷（高清饱满呈现，绝不泛白）
          Positioned.fill(
            child: IgnorePointer(
              child: Opacity(
                opacity: imageOpacity,
                child: ColorFiltered(
                  colorFilter: isDark &&
                          effectiveScene != LakeBackdropStyle.yueying &&
                          effectiveScene != LakeBackdropStyle.qinglan
                      ? ColorFilter.mode(
                          palette.mid.withValues(alpha: 0.64),
                          BlendMode.multiply,
                        )
                      : const ColorFilter.mode(
                          Colors.transparent,
                          BlendMode.dst,
                        ),
                  child: Image.asset(
                    assetPath,
                    fit: BoxFit.cover,
                    alignment: Alignment(0.0, alignmentY),
                    filterQuality: FilterQuality.medium,
                    gaplessPlayback: true,
                    errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                  ),
                ),
              ),
            ),
          ),

          // 3. 极薄润色薄纱（保持远山湖波清晰可见，仅在底部轻微沉稳收色）
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0.0, 0.40, 0.78, 1.0],
                    colors: isDark
                        ? [
                            palette.top
                                .withValues(alpha: showHorizon ? 0.08 : 0.34),
                            palette.mid
                                .withValues(alpha: showHorizon ? 0.14 : 0.44),
                            palette.mid
                                .withValues(alpha: showHorizon ? 0.28 : 0.56),
                            palette.bottom
                                .withValues(alpha: showHorizon ? 0.42 : 0.66),
                          ]
                        : [
                            palette.top
                                .withValues(alpha: showHorizon ? 0.0 : 0.22),
                            palette.mid
                                .withValues(alpha: showHorizon ? 0.04 : 0.28),
                            palette.mid
                                .withValues(alpha: showHorizon ? 0.14 : 0.38),
                            palette.bottom
                                .withValues(alpha: showHorizon ? 0.22 : 0.46),
                          ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
