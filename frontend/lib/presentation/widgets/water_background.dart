// 澄澈湖蓝 · 全景开放湖面背景组件（Panoramic Open-Lake Atmosphere）
//
// 去卡片化设计的核心画布：
// - 顶部约 30% 为真实光学天空（Rayleigh 晴空 / 静夜星幕）+ 羽化日/月光晕 + 丁达尔柔光束 + 轻云；
// - 天水交界处绘有远岸薄雾山影、水中倒影与纤细水天线；
// - 下方 70% 为透视碎光粼粼水面平滑过渡至静谧澄澈阅读水底，
//   保证无卡片排版下文字仍具备 WCAG AAA 级高对比清晰度。

import 'dart:math' as math;
import 'package:flutter/material.dart';

/// 心湖全景开放湖面背景
class WaterBackground extends StatefulWidget {
  final bool? forceDark;
  final bool isActive;

  /// 是否展示顶部全景湖岸与日/月光（观湖等主屏开启，次级页面可设为柔和氛围模式）
  final bool showHorizon;

  /// 顶部地平线相对屏幕高度的位置（默认 0.255，恰好落在悬浮顶栏下方开阔处）
  final double horizonRatio;

  /// 可选主题情绪微调色（用于观湖页情绪筛选时轻微染色天空与湖水）
  final Color? moodTint;

  const WaterBackground({
    super.key,
    this.forceDark,
    this.isActive = true,
    this.showHorizon = true,
    this.horizonRatio = 0.255,
    this.moodTint,
  });

  @override
  State<WaterBackground> createState() => _WaterBackgroundState();
}

class _WaterBackgroundState extends State<WaterBackground>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 18),
    );
    if (widget.isActive) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(WaterBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive && !oldWidget.isActive) {
      _controller.repeat();
    } else if (!widget.isActive && oldWidget.isActive) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark =
        widget.forceDark ?? Theme.of(context).brightness == Brightness.dark;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    if (disableAnimations && _controller.isAnimating) {
      _controller.stop();
    } else if (!disableAnimations &&
        widget.isActive &&
        !_controller.isAnimating) {
      _controller.repeat();
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        // 静态光学全景湖景层（独立 RepaintBoundary，不随动画每帧重绘模糊滤镜，流畅省电）
        RepaintBoundary(
          child: CustomPaint(
            painter: _PanoramicLakeStaticPainter(
              isDark: isDark,
              showHorizon: widget.showHorizon,
              horizonRatio: widget.horizonRatio,
              moodTint: widget.moodTint,
            ),
            size: Size.infinite,
          ),
        ),
        // 轻量动态涟漪与水光微动层
        RepaintBoundary(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              return CustomPaint(
                painter: _LakeDynamicShimmerPainter(
                  progress: disableAnimations ? 0.35 : _controller.value,
                  isDark: isDark,
                  showHorizon: widget.showHorizon,
                  horizonRatio: widget.horizonRatio,
                ),
                size: Size.infinite,
              );
            },
          ),
        ),
      ],
    );
  }
}

/// 静态光学全景湖面画笔：分层天空 + 羽化日/月 + 远山薄雾 + 粼粼碎光 + 平滑阅读水底
class _PanoramicLakeStaticPainter extends CustomPainter {
  final bool isDark;
  final bool showHorizon;
  final double horizonRatio;
  final Color? moodTint;

  const _PanoramicLakeStaticPainter({
    required this.isDark,
    required this.showHorizon,
    required this.horizonRatio,
    this.moodTint,
  });

  static const List<List<double>> _stars = [
    [0.07, 0.04, 1.0, 0.68],
    [0.14, 0.11, 0.8, 0.48],
    [0.22, 0.06, 1.3, 0.82],
    [0.31, 0.14, 0.9, 0.56],
    [0.38, 0.05, 1.0, 0.70],
    [0.45, 0.12, 0.8, 0.44],
    [0.64, 0.06, 1.4, 0.86],
    [0.72, 0.13, 0.9, 0.55],
    [0.80, 0.05, 1.1, 0.74],
    [0.87, 0.12, 1.2, 0.64],
    [0.93, 0.18, 0.8, 0.46],
    [0.11, 0.19, 0.8, 0.40],
    [0.77, 0.20, 0.9, 0.52],
    [0.49, 0.07, 0.8, 0.55],
    [0.27, 0.18, 0.7, 0.38],
  ];

  Color _tint(Color base, double factor) {
    if (moodTint == null) return base;
    return Color.lerp(base, moodTint!, factor) ?? base;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final horizonY = h * horizonRatio;
    final orbCenter = Offset(w * 0.56, horizonY * 0.62);

    // 1. 天空层（柔和通透晴空 / 深空夜幕，与下方湖水色彩连贯不割裂）
    final skyRect = Rect.fromLTWH(0, 0, w, horizonY + 12);
    final skyColors = isDark
        ? [
            _tint(const Color(0xFF071022), 0.10),
            _tint(const Color(0xFF0F2142), 0.14),
            _tint(const Color(0xFF1A3460), 0.16),
          ]
        : [
            _tint(const Color(0xFF6DA9F2), 0.10),
            _tint(const Color(0xFFA2CCF9), 0.08),
            Color.lerp(const Color(0xFFDFEEFD), const Color(0xFFFFF6E6), 0.30)!,
          ];
    canvas.drawRect(
      skyRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: skyColors,
          stops: const [0.0, 0.56, 1.0],
        ).createShader(skyRect),
    );

    if (showHorizon) {
      // 2. 日/月大气散射光晕
      canvas.drawRect(
        skyRect,
        Paint()
          ..shader = RadialGradient(
            center: Alignment(
              (orbCenter.dx / w) * 2 - 1,
              (orbCenter.dy / horizonY) * 2 - 1,
            ),
            radius: 1.35,
            colors: isDark
                ? [
                    const Color(0xFFC7E2FF).withValues(alpha: 0.34),
                    const Color(0xFF60A5FA).withValues(alpha: 0.14),
                    Colors.transparent,
                  ]
                : [
                    const Color(0xFFFFF7E2).withValues(alpha: 0.80),
                    const Color(0xFFE0F0FF).withValues(alpha: 0.40),
                    Colors.transparent,
                  ],
            stops: const [0.0, 0.44, 1.0],
          ).createShader(skyRect),
      );

      // 3. 柔和丁达尔日光/月华光束
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(0, 0, w, h * 0.52));
      _drawLightShaft(
        canvas,
        origin: orbCenter,
        angle: 0.55,
        spread: 0.24,
        length: h * 0.42,
        color: (isDark ? const Color(0xFFBAE6FD) : const Color(0xFFFFF9E8))
            .withValues(alpha: isDark ? 0.055 : 0.15),
      );
      _drawLightShaft(
        canvas,
        origin: orbCenter,
        angle: 1.12,
        spread: 0.28,
        length: h * 0.44,
        color: (isDark ? const Color(0xFF93C5FD) : const Color(0xFFFFF4D6))
            .withValues(alpha: isDark ? 0.045 : 0.12),
      );
      _drawLightShaft(
        canvas,
        origin: orbCenter,
        angle: 2.16,
        spread: 0.22,
        length: h * 0.38,
        color: (isDark ? const Color(0xFF93C5FD) : Colors.white)
            .withValues(alpha: isDark ? 0.035 : 0.11),
      );
      canvas.restore();

      // 4. 星幕或柔雾轻云
      if (isDark) {
        for (final s in _stars) {
          canvas.drawCircle(
            Offset(w * s[0], h * s[1]),
            s[2],
            Paint()..color = const Color(0xFFE6F0FF).withValues(alpha: s[3]),
          );
        }
        _drawSoftCloud(
          canvas,
          center: Offset(w * 0.22, horizonY * 0.62),
          rx: 68,
          ry: 11,
          color: const Color(0xFF93C5FD).withValues(alpha: 0.09),
        );
        _drawSoftCloud(
          canvas,
          center: Offset(w * 0.84, horizonY * 0.52),
          rx: 56,
          ry: 9,
          color: const Color(0xFF60A5FA).withValues(alpha: 0.08),
        );
      } else {
        _drawSoftCloud(
          canvas,
          center: Offset(w * 0.20, horizonY * 0.48),
          rx: 76,
          ry: 14,
          color: Colors.white.withValues(alpha: 0.38),
        );
        _drawSoftCloud(
          canvas,
          center: Offset(w * 0.85, horizonY * 0.44),
          rx: 66,
          ry: 12,
          color: Colors.white.withValues(alpha: 0.32),
        );
        _drawSoftCloud(
          canvas,
          center: Offset(w * 0.36, horizonY * 0.78),
          rx: 64,
          ry: 10,
          color: const Color(0xFFFFFBF0).withValues(alpha: 0.36),
        );
      }

      // 5. 多层羽化发光日/月
      canvas.drawCircle(
        orbCenter,
        isDark ? 36 : 52,
        Paint()
          ..color = (isDark ? const Color(0xFF93C5FD) : const Color(0xFFFFF4D6))
              .withValues(alpha: isDark ? 0.22 : 0.44)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 20),
      );
      canvas.drawCircle(
        orbCenter,
        isDark ? 17 : 22,
        Paint()
          ..color = (isDark ? const Color(0xFFE0F2FE) : const Color(0xFFFFFAEB))
              .withValues(alpha: isDark ? 0.36 : 0.76)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
      );
      canvas.drawCircle(
        orbCenter,
        isDark ? 10 : 11.5,
        Paint()
          ..shader = RadialGradient(
            colors: isDark
                ? const [Color(0xFFFFFFFF), Color(0xFFD5E9FF)]
                : const [Color(0xFFFFFFFF), Color(0xFFFFF1CE)],
          ).createShader(Rect.fromCircle(center: orbCenter, radius: 12))
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5),
      );

      // 6. 远岸薄雾湖畔山影（柔和低对比薄雾，不制造硬切感）
      _drawMountainRidge(
        canvas,
        w: w,
        horizonY: horizonY,
        points: const [
          [0.0, 12],
          [0.14, 20],
          [0.29, 10],
          [0.44, 14],
          [0.61, 6],
          [0.77, 17],
          [0.91, 13],
          [1.0, 18],
        ],
        color: isDark
            ? const Color(0xFF15294C).withValues(alpha: 0.68)
            : const Color(0xFF8AB7EC).withValues(alpha: 0.22),
      );
      _drawMountainRidge(
        canvas,
        w: w,
        horizonY: horizonY,
        points: const [
          [0.0, 7],
          [0.19, 12],
          [0.37, 5],
          [0.54, 2],
          [0.73, 10],
          [0.89, 7],
          [1.0, 11],
        ],
        color: isDark
            ? const Color(0xFF0E1D38).withValues(alpha: 0.76)
            : const Color(0xFF7CAEE8).withValues(alpha: 0.20),
      );
    }

    // 7. 湖水本体层（顶部自然承接天际水雾 → 中下方澄澈安静阅读水面，零生硬色阶断层）
    final waterRect = Rect.fromLTWH(0, horizonY, w, h - horizonY);
    final waterColors = isDark
        ? [
            _tint(const Color(0xFF18315A), 0.14),
            _tint(const Color(0xFF10203B), 0.10),
            const Color(0xFF0C172B),
            const Color(0xFF091222),
          ]
        : [
            _tint(const Color(0xFFC3DDFB), 0.08),
            _tint(const Color(0xFFD6E7FC), 0.06),
            const Color(0xFFE7F1FD),
            const Color(0xFFD9E9FC),
          ];
    canvas.drawRect(
      waterRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: waterColors,
          stops: const [0.0, 0.18, 0.46, 1.0],
        ).createShader(waterRect),
    );

    if (showHorizon) {
      canvas.save();
      canvas.clipRect(waterRect);

      // 远山在湖水中的微弱倒影
      _drawMountainReflection(
        canvas,
        w: w,
        horizonY: horizonY,
        points: const [
          [0.0, 12],
          [0.19, 18],
          [0.37, 8],
          [0.54, 3.5],
          [0.73, 15],
          [0.89, 10],
          [1.0, 16],
        ],
        color: isDark
            ? const Color(0xFF091326).withValues(alpha: 0.36)
            : const Color(0xFF6B9FE3).withValues(alpha: 0.12),
      );

      // 8. 湖面柔和垂直光晕倒影带（纯亮光渐隐，避免亮色模式下出现偏暗椭圆晕圈）
      final shimmerHeight = h * 0.145;
      final reflectionRect = Rect.fromCenter(
        center: Offset(orbCenter.dx, horizonY + shimmerHeight * 0.40),
        width: isDark ? 88 : 112,
        height: shimmerHeight * 1.05,
      );
      canvas.drawOval(
        reflectionRect,
        Paint()
          ..shader = RadialGradient(
            colors: isDark
                ? [
                    const Color(0xFFBAE6FD).withValues(alpha: 0.20),
                    const Color(0xFF60A5FA).withValues(alpha: 0.06),
                    Colors.transparent,
                  ]
                : [
                    const Color(0xFFFFFCF0).withValues(alpha: 0.50),
                    Colors.white.withValues(alpha: 0.16),
                    Colors.transparent,
                  ],
          ).createShader(reflectionRect),
      );

      // 9. 上部湖面透视微水纹
      for (int row = 0; row < 7; row++) {
        final t = row / 6.0;
        final y = horizonY + 3 + (t * t) * (shimmerHeight * 0.90);
        final alpha = (isDark ? 0.06 : 0.15) * (1.0 - t * 0.78);
        final path = Path()..moveTo(0, y);
        final amp = 0.55 + t * 1.2;
        for (double x = 0; x <= w; x += 14) {
          final dy =
              math.sin(x / w * math.pi * (4.5 - t * 1.5) + row * 1.3) * amp;
          path.lineTo(x, y + dy);
        }
        canvas.drawPath(
          path,
          Paint()
            ..color = Colors.white.withValues(alpha: alpha)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.7 + t * 0.3,
        );
      }

      // 10. 碎金/碎银波光粼粼（集中在水天线下方自然散开渐隐，不干扰正文阅读区）
      final glintColor =
          isDark ? const Color(0xFFE0F2FE) : const Color(0xFFFFFCF2);
      for (int i = 0; i < 20; i++) {
        final t = i / 19.0;
        final y = horizonY + 2.5 + math.pow(t, 1.38) * (shimmerHeight * 0.88);
        final spread = 7.0 + t * 30.0;
        final drift = math.sin(i * 2.37) * spread * 0.72 +
            math.cos(i * 4.13) * spread * 0.28;
        final halfLen = (3.2 + (1.0 - (drift.abs() / (spread + 1))) * 8.5) *
            (0.65 + t * 0.55);
        final alpha = ((isDark ? 0.52 : 0.84) *
                (1.0 - t * 0.88) *
                (0.55 + 0.45 * (1.0 - drift.abs() / (spread + 2))))
            .clamp(0.04, 0.86);
        final stroke = 0.95 + (1.0 - t) * 0.8;

        if (i % 2 == 0) {
          canvas.drawLine(
            Offset(orbCenter.dx + drift - halfLen * 1.15, y),
            Offset(orbCenter.dx + drift + halfLen * 1.15, y),
            Paint()
              ..color = glintColor.withValues(alpha: alpha * 0.30)
              ..strokeCap = StrokeCap.round
              ..strokeWidth = stroke + 1.8
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.2),
          );
        }
        canvas.drawLine(
          Offset(orbCenter.dx + drift - halfLen, y),
          Offset(orbCenter.dx + drift + halfLen, y),
          Paint()
            ..color = glintColor.withValues(alpha: alpha)
            ..strokeCap = StrokeCap.round
            ..strokeWidth = stroke,
        );
      }
      canvas.restore();

      // 11. 水天交界极柔和薄雾衔接（消除任何横向白条或割裂线）
      final mistBand = Rect.fromLTWH(0, horizonY - 22, w, 46);
      canvas.drawRect(
        mistBand,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: isDark
                ? [
                    Colors.transparent,
                    const Color(0xFF18315A).withValues(alpha: 0.24),
                    Colors.transparent,
                  ]
                : [
                    Colors.transparent,
                    const Color(0xFFD6E8FC).withValues(alpha: 0.34),
                    Colors.transparent,
                  ],
            stops: const [0.0, 0.50, 1.0],
          ).createShader(mistBand),
      );
    }

    // 底部柔和湖水反光
    canvas.drawRect(
      waterRect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.55, 0.92),
          radius: 0.95,
          colors: isDark
              ? [
                  const Color(0xFF2563EB).withValues(alpha: 0.12),
                  Colors.transparent,
                ]
              : [
                  const Color(0xFF7CB7FA).withValues(alpha: 0.24),
                  Colors.transparent,
                ],
        ).createShader(waterRect),
    );
  }

  void _drawLightShaft(
    Canvas canvas, {
    required Offset origin,
    required double angle,
    required double spread,
    required double length,
    required Color color,
  }) {
    final p1 = Offset(
      origin.dx + math.cos(angle - spread * 0.5) * length,
      origin.dy + math.sin(angle - spread * 0.5) * length,
    );
    final p2 = Offset(
      origin.dx + math.cos(angle + spread * 0.5) * length,
      origin.dy + math.sin(angle + spread * 0.5) * length,
    );
    final path = Path()
      ..moveTo(origin.dx, origin.dy)
      ..lineTo(p1.dx, p1.dy)
      ..lineTo(p2.dx, p2.dy)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..shader = RadialGradient(
          center: Alignment.center,
          radius: 1.0,
          colors: [color, color.withValues(alpha: 0.0)],
        ).createShader(Rect.fromCircle(center: origin, radius: length))
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
    );
  }

  void _drawSoftCloud(
    Canvas canvas, {
    required Offset center,
    required double rx,
    required double ry,
    required Color color,
  }) {
    canvas.drawOval(
      Rect.fromCenter(center: center, width: rx * 2, height: ry * 2),
      Paint()
        ..color = color
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
    );
  }

  void _drawMountainRidge(
    Canvas canvas, {
    required double w,
    required double horizonY,
    required List<List<double>> points,
    required Color color,
  }) {
    final path = Path()..moveTo(0, horizonY);
    for (int i = 0; i < points.length; i++) {
      final x = w * points[i][0];
      final y = horizonY - points[i][1];
      if (i == 0) {
        path.lineTo(x, y);
      } else {
        final prevX = w * points[i - 1][0];
        final prevY = horizonY - points[i - 1][1];
        path.quadraticBezierTo(
          (prevX + x) / 2,
          (prevY + y) / 2 - 1.5,
          x,
          y,
        );
      }
    }
    path
      ..lineTo(w, horizonY + 1)
      ..lineTo(0, horizonY + 1)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.0),
    );
  }

  void _drawMountainReflection(
    Canvas canvas, {
    required double w,
    required double horizonY,
    required List<List<double>> points,
    required Color color,
  }) {
    final path = Path()..moveTo(0, horizonY);
    for (int i = 0; i < points.length; i++) {
      final x = w * points[i][0];
      final y = horizonY + points[i][1];
      if (i == 0) {
        path.lineTo(x, y);
      } else {
        final prevX = w * points[i - 1][0];
        final prevY = horizonY + points[i - 1][1];
        path.quadraticBezierTo(
          (prevX + x) / 2,
          (prevY + y) / 2,
          x,
          y,
        );
      }
    }
    path
      ..lineTo(w, horizonY)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
  }

  @override
  bool shouldRepaint(_PanoramicLakeStaticPainter oldDelegate) =>
      oldDelegate.isDark != isDark ||
      oldDelegate.showHorizon != showHorizon ||
      oldDelegate.horizonRatio != horizonRatio ||
      oldDelegate.moodTint != moodTint;
}

/// 轻量动态柔光水影层（柔和羽化光斑缓慢呼吸漂移，杜绝生硬线条圆圈扩散）
class _LakeDynamicShimmerPainter extends CustomPainter {
  final double progress;
  final bool isDark;
  final bool showHorizon;
  final double horizonRatio;

  const _LakeDynamicShimmerPainter({
    required this.progress,
    required this.isDark,
    required this.showHorizon,
    required this.horizonRatio,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final phase = progress * math.pi * 2;
    final breathA = 0.5 + 0.5 * math.sin(phase);
    final breathB = 0.5 + 0.5 * math.cos(phase * 0.8 + 1.1);

    // 1. 湖面深处柔和流动水光云斑（有机柔光，非生硬圆环线条）
    final lowerGlowCenter = Offset(
      w * (0.24 + 0.08 * math.sin(phase)),
      h * (0.76 + 0.03 * math.cos(phase)),
    );
    final lowerRect = Rect.fromCenter(
      center: lowerGlowCenter,
      width: w * 0.88,
      height: h * 0.34,
    );
    canvas.drawOval(
      lowerRect,
      Paint()
        ..shader = RadialGradient(
          colors: isDark
              ? [
                  const Color(0xFF3B82F6)
                      .withValues(alpha: 0.07 + 0.04 * breathA),
                  Colors.transparent,
                ]
              : [
                  Colors.white.withValues(alpha: 0.24 + 0.10 * breathA),
                  const Color(0xFF93C5FD)
                      .withValues(alpha: 0.08 + 0.04 * breathA),
                  Colors.transparent,
                ],
        ).createShader(lowerRect),
    );

    // 2. 右侧中段微弱水雾光带
    final midGlowCenter = Offset(
      w * (0.78 - 0.06 * math.cos(phase)),
      h * (0.50 + 0.03 * math.sin(phase)),
    );
    final midRect = Rect.fromCenter(
      center: midGlowCenter,
      width: w * 0.72,
      height: h * 0.28,
    );
    canvas.drawOval(
      midRect,
      Paint()
        ..shader = RadialGradient(
          colors: isDark
              ? [
                  const Color(0xFF60A5FA)
                      .withValues(alpha: 0.055 + 0.03 * breathB),
                  Colors.transparent,
                ]
              : [
                  const Color(0xFFFFFBF2)
                      .withValues(alpha: 0.18 + 0.08 * breathB),
                  Colors.transparent,
                ],
        ).createShader(midRect),
    );
  }

  @override
  bool shouldRepaint(_LakeDynamicShimmerPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.isDark != isDark ||
      oldDelegate.showHorizon != showHorizon ||
      oldDelegate.horizonRatio != horizonRatio;
}
