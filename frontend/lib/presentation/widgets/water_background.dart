// 宋画十六境 · 深邃宣纸静湖背景（Zero-Jank Ink-Wash Atmosphere）
//
// 支持十六套构图与矿彩各异的宋韵水墨画卷：
// - 默认「随境流转」：每个页面映照各自独立的宋韵水墨画境，尽量零重复；
// - 暗色模式自动切换对应夜境（霜月墨湖 / 月照孤亭 / 碧落星河）或深夜墨蓝调色；
// - 包裹在单个静态 RepaintBoundary 中，零持续 GPU 重绘开销。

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
    final target =
        scene == LakeBackdropStyle.auto ? LakeBackdropStyle.qinglan : scene;
    if (!isDark) return target;
    if (target.isNocturnal) return target;
    // 深色模式下按页面氛围映射到三种不同夜境，避免单调重复
    switch (target) {
      case LakeBackdropStyle.muxia:
      case LakeBackdropStyle.songfeng:
      case LakeBackdropStyle.canyang:
      case LakeBackdropStyle.yunhe:
      case LakeBackdropStyle.yuxie:
        return LakeBackdropStyle.tingyue;
      case LakeBackdropStyle.songyan:
      case LakeBackdropStyle.zhuying:
      case LakeBackdropStyle.liushui:
      case LakeBackdropStyle.hantan:
        return LakeBackdropStyle.xinghe;
      default:
        return LakeBackdropStyle.yueying;
    }
  }

  ({Color top, Color mid, Color bottom}) _paletteFor(
    LakeBackdropStyle style,
    bool isDark,
  ) {
    if (isDark || style.isNocturnal) {
      switch (style) {
        case LakeBackdropStyle.xinghe:
          return (
            top: const Color(0xFF061622),
            mid: const Color(0xFF0A2030),
            bottom: const Color(0xFF040E17),
          );
        case LakeBackdropStyle.tingyue:
          return (
            top: const Color(0xFF0A1426),
            mid: const Color(0xFF101D36),
            bottom: const Color(0xFF060D1B),
          );
        default:
          return (
            top: const Color(0xFF07101E),
            mid: const Color(0xFF0B172B),
            bottom: const Color(0xFF050C18),
          );
      }
    }

    switch (style) {
      case LakeBackdropStyle.songyan:
      case LakeBackdropStyle.liushui:
      case LakeBackdropStyle.hantan:
      case LakeBackdropStyle.yuxie:
        return (
          top: const Color(0xFF9AB8C2),
          mid: const Color(0xFFB0C9D2),
          bottom: const Color(0xFF90B2BE),
        );
      case LakeBackdropStyle.muxia:
      case LakeBackdropStyle.canyang:
      case LakeBackdropStyle.qiushui:
        return (
          top: const Color(0xFF9EADC8),
          mid: const Color(0xFFB9BDCB),
          bottom: const Color(0xFF92A5C2),
        );
      case LakeBackdropStyle.daishan:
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
    final userPref = _resolveUserPreference(context);
    final effectiveScene = _resolveEffectiveScene(userPref, isDark);
    final palette = _paletteFor(effectiveScene, isDark);

    Color blendTint(Color c, double amount) {
      if (moodTint == null) return c;
      return Color.lerp(c, moodTint!, amount) ?? c;
    }

    final assetPath = effectiveScene.assetPath;
    final darkTintNeeded = isDark && !effectiveScene.isNocturnal;
    final imageOpacity = isDark
        ? (showHorizon ? 0.84 : 0.56)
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
