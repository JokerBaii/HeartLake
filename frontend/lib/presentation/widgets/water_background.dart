// 宋画二十四境 · 深邃宣纸静湖背景（Zero-Jank Ink-Wash Atmosphere）
//
// 支持 24 套宋韵水墨画卷与白天/黑夜 10 套主题联动：
// - 默认「随境流转」：随当前白天/黑夜主题及页面自动映照不同画卷；
// - 也可在「主题与画卷」中固定任意昼境或夜境；
// - 单 RepaintBoundary 零持续重绘开销。

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/theme_provider.dart';

class WaterBackground extends StatelessWidget {
  final bool? forceDark;
  final bool isActive;
  final bool showHorizon;
  final double horizonRatio;
  final Color? moodTint;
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

  ({
    LakeBackdropStyle backdrop,
    DayThemePreset dayTheme,
    NightThemePreset nightTheme,
  }) _resolveThemeState(BuildContext context) {
    try {
      return context.select<
          ThemeProvider,
          ({
            LakeBackdropStyle backdrop,
            DayThemePreset dayTheme,
            NightThemePreset nightTheme,
          })>(
        (p) => (
          backdrop: p.backdropStyle,
          dayTheme: p.dayTheme,
          nightTheme: p.nightTheme,
        ),
      );
    } catch (_) {
      return (
        backdrop: LakeBackdropStyle.auto,
        dayTheme: DayThemePreset.qinglan,
        nightTheme: NightThemePreset.yueying,
      );
    }
  }

  LakeBackdropStyle _resolveEffectiveScene(
    LakeBackdropStyle userPref,
    DayThemePreset dayTheme,
    NightThemePreset nightTheme,
    bool isDark,
  ) {
    if (userPref != LakeBackdropStyle.auto) {
      return userPref;
    }
    final target =
        scene == LakeBackdropStyle.auto ? dayTheme.defaultBackdrop : scene;
    if (!isDark) {
      // 主湖面随当前白天主题预设映照，其余页面保留各自专属宋画
      if (scene == LakeBackdropStyle.qinglan) {
        return dayTheme.defaultBackdrop;
      }
      return target;
    }
    if (target.isNocturnal) return target;
    // 深色模式下按主题与页面映射到 7 种夜境画卷
    if (scene == LakeBackdropStyle.qinglan) {
      return nightTheme.defaultBackdrop;
    }
    switch (target) {
      case LakeBackdropStyle.muxia:
      case LakeBackdropStyle.canyang:
      case LakeBackdropStyle.yunhe:
        return LakeBackdropStyle.tingyue;
      case LakeBackdropStyle.songyan:
      case LakeBackdropStyle.liushui:
      case LakeBackdropStyle.hefeng:
        return LakeBackdropStyle.xinghe;
      case LakeBackdropStyle.zhuying:
      case LakeBackdropStyle.hantan:
      case LakeBackdropStyle.yuxie:
        return LakeBackdropStyle.zhuyue;
      case LakeBackdropStyle.daishan:
      case LakeBackdropStyle.lanqiao:
        return LakeBackdropStyle.ziwei;
      case LakeBackdropStyle.fenglin:
      case LakeBackdropStyle.qiushui:
        return LakeBackdropStyle.hanjiang;
      case LakeBackdropStyle.songfeng:
      case LakeBackdropStyle.xuefeng:
        return LakeBackdropStyle.yeyu;
      default:
        return nightTheme.defaultBackdrop;
    }
  }

  ({Color top, Color mid, Color bottom}) _paletteFor(
    LakeBackdropStyle style,
    bool isDark,
  ) {
    if (isDark || style.isNocturnal) {
      switch (style) {
        case LakeBackdropStyle.xinghe:
        case LakeBackdropStyle.yeyu:
        case LakeBackdropStyle.zhuyue:
          return (
            top: const Color(0xFF07152B),
            mid: const Color(0xFF0E2342),
            bottom: const Color(0xFF051021),
          );
        case LakeBackdropStyle.ziwei:
          return (
            top: const Color(0xFF0D1430),
            mid: const Color(0xFF18224A),
            bottom: const Color(0xFF080D21),
          );
        case LakeBackdropStyle.hanjiang:
        case LakeBackdropStyle.tingyue:
          return (
            top: const Color(0xFF081429),
            mid: const Color(0xFF112442),
            bottom: const Color(0xFF060E1F),
          );
        default:
          return (
            top: const Color(0xFF071326),
            mid: const Color(0xFF0E203B),
            bottom: const Color(0xFF050E1D),
          );
      }
    }

    switch (style) {
      case LakeBackdropStyle.songyan:
      case LakeBackdropStyle.liushui:
      case LakeBackdropStyle.hantan:
      case LakeBackdropStyle.yuxie:
      case LakeBackdropStyle.hefeng:
        return (
          top: const Color(0xFF9AB8C2),
          mid: const Color(0xFFB0C9D2),
          bottom: const Color(0xFF90B2BE),
        );
      case LakeBackdropStyle.muxia:
      case LakeBackdropStyle.canyang:
      case LakeBackdropStyle.qiushui:
      case LakeBackdropStyle.fenglin:
        return (
          top: const Color(0xFFA8B0C2),
          mid: const Color(0xFFC2BFB8),
          bottom: const Color(0xFF9AA5BA),
        );
      case LakeBackdropStyle.daishan:
      case LakeBackdropStyle.lanqiao:
        return (
          top: const Color(0xFF97A4C4),
          mid: const Color(0xFFB0B9D2),
          bottom: const Color(0xFF8C9BBE),
        );
      default:
        return (
          top: const Color(0xFF9DB8D2),
          mid: const Color(0xFFB3C9DE),
          bottom: const Color(0xFF94B0CE),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark =
        forceDark ?? Theme.of(context).brightness == Brightness.dark;
    final state = _resolveThemeState(context);
    final effectiveScene = _resolveEffectiveScene(
      state.backdrop,
      state.dayTheme,
      state.nightTheme,
      isDark,
    );
    final palette = _paletteFor(effectiveScene, isDark);

    Color blendTint(Color c, double amount) {
      if (moodTint == null) return c;
      return Color.lerp(c, moodTint!, amount) ?? c;
    }

    final assetPath = effectiveScene.assetPath;
    final darkTintNeeded = isDark && !effectiveScene.isNocturnal;
    final imageOpacity = isDark
        ? (showHorizon ? 0.94 : 0.68)
        : (showHorizon ? 0.96 : 0.72);
    final alignmentY = ((horizonRatio - 0.25) * 0.5).clamp(-0.10, 0.10);

    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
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
          Positioned.fill(
            child: IgnorePointer(
              child: Opacity(
                opacity: imageOpacity,
                child: ColorFiltered(
                  colorFilter: darkTintNeeded
                      ? ColorFilter.mode(
                          palette.mid.withValues(alpha: 0.68),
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
                            palette.top.withValues(alpha: 0.10),
                            palette.mid.withValues(alpha: 0.16),
                            palette.mid.withValues(alpha: 0.30),
                            palette.bottom.withValues(alpha: 0.44),
                          ]
                        : [
                            palette.top.withValues(alpha: 0.02),
                            palette.mid.withValues(alpha: 0.06),
                            palette.mid.withValues(alpha: 0.16),
                            palette.bottom.withValues(alpha: 0.24),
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
