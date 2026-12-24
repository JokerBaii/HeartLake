// 心湖艺术动态封面画布（Artistic Lake Cover）
//
// 以定制「宋代青蓝水墨（日）」与「静夜月湖（夜）」画作为基底，
// 叠加 60fps 影院级多层微动效：
// - 景深微呼吸缓推运镜（Ken Burns Parallax）
// - 山麓流云薄雾丝带缓慢横移
// - 日/月倒影轴水面柔光潋滟（无任何生硬圆圈线框）
// - 远天墨影飞鸟（日）/ 繁星微烁与纸船微光（夜）
// - 柔焦微尘与流萤缓升

import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../utils/app_theme.dart';
import 'water_background.dart';

class ArtisticLakeCover extends StatefulWidget {
  /// 可选固定动画相位（0.0 ~ 1.0），用于离线导出无缝循环视频帧或精准截图；
  /// 传 null 时在客户端以 60fps 持续呼吸动画运行。
  final double? fixedPhase;

  const ArtisticLakeCover({
    super.key,
    this.fixedPhase,
  });

  @override
  State<ArtisticLakeCover> createState() => _ArtisticLakeCoverState();
}

class _ArtisticLakeCoverState extends State<ArtisticLakeCover>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 16),
    );
    if (widget.fixedPhase == null) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant ArtisticLakeCover oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.fixedPhase != null && _controller.isAnimating) {
      _controller.stop();
    } else if (widget.fixedPhase == null && !_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final disableAnim = MediaQuery.disableAnimationsOf(context);
    final assetPath = isDark
        ? 'assets/images/cover_art_night.jpg'
        : 'assets/images/cover_art_day.jpg';

    if (widget.fixedPhase != null) {
      return _buildScene(
        isDark: isDark,
        assetPath: assetPath,
        phase: widget.fixedPhase! % 1.0,
      );
    }

    if (disableAnim) {
      return _buildScene(
        isDark: isDark,
        assetPath: assetPath,
        phase: 0.18,
      );
    }

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => _buildScene(
        isDark: isDark,
        assetPath: assetPath,
        phase: _controller.value,
      ),
    );
  }

  Widget _buildScene({
    required bool isDark,
    required String assetPath,
    required double phase,
  }) {
    final angle = phase * 2 * math.pi;
    // 无缝循环的微呼吸运镜（起点与终点完全重合，导出视频无缝衔接）
    final scale = 1.045 + 0.028 * (0.5 - 0.5 * math.cos(angle));
    final dx = math.sin(angle) * 5.5;
    final dy = math.sin(angle * 2) * 2.5;

    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 1. 定制水墨/月湖艺术底画 + 影院微呼吸运镜
          ClipRect(
            child: Transform.translate(
              offset: Offset(dx, dy),
              child: Transform.scale(
                scale: scale,
                alignment: const Alignment(0.0, -0.08),
                child: Image.asset(
                  assetPath,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  filterQuality: FilterQuality.high,
                  errorBuilder: (_, __, ___) => const WaterBackground(),
                ),
              ),
            ),
          ),

          // 2. 影院动态大气层：流云薄雾 + 湖面柔光波纹 + 墨影飞鸟/星烁 + 微尘流萤
          CustomPaint(
            painter: _ArtisticAtmospherePainter(
              phase: phase,
              isDark: isDark,
            ),
            size: Size.infinite,
          ),

          // 3. 底部克制阅读柔幕（保证下部字标与液态玻璃按钮对比度 >= WCAG AA）
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0.0, 0.56, 0.78, 1.0],
                    colors: isDark
                        ? [
                            const Color(0xFF060E1E).withValues(alpha: 0.16),
                            Colors.transparent,
                            const Color(0xFF060E1E).withValues(alpha: 0.34),
                            const Color(0xFF050B18).withValues(alpha: 0.68),
                          ]
                        : [
                            const Color(0xFFEAF2FA).withValues(alpha: 0.06),
                            Colors.transparent,
                            const Color(0xFFEBF3FB).withValues(alpha: 0.24),
                            const Color(0xFFDCEAF8).withValues(alpha: 0.56),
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

/// 东方诗意字标（含细腻朱砂/青蓝小印章，留白克制，无任何俗套图标）
class ArtisticCoverEditorialTitle extends StatelessWidget {
  final String subtitle;

  const ArtisticCoverEditorialTitle({
    super.key,
    this.subtitle = '一纸轻舟，静听水声',
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final titleColor =
        isDark ? const Color(0xFFF3F8FF) : const Color(0xFF132238);
    final subtitleColor =
        isDark ? const Color(0xFFBED4EE) : const Color(0xFF3E5573);
    final sealColor =
        isDark ? const Color(0xFFD9725B) : const Color(0xFFB5493A);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const SizedBox(width: 24),
            Text(
              '心 湖',
              style: TextStyle(
                fontSize: 40,
                fontWeight: FontWeight.w300,
                color: titleColor,
                letterSpacing: 16,
                height: 1.12,
                shadows: isDark
                    ? [
                        Shadow(
                          color:
                              const Color(0xFF040A16).withValues(alpha: 0.55),
                          blurRadius: 18,
                        ),
                      ]
                    : [
                        Shadow(
                          color: Colors.white.withValues(alpha: 0.92),
                          blurRadius: 18,
                        ),
                      ],
              ),
            ),
            const SizedBox(width: 2),
            // 东方微印章：克制的朱砂方印「湖」
            Transform.translate(
              offset: const Offset(0, -10),
              child: Container(
                width: 19,
                height: 19,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: sealColor.withValues(alpha: isDark ? 0.16 : 0.10),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: sealColor.withValues(alpha: isDark ? 0.78 : 0.72),
                    width: 1.0,
                  ),
                ),
                child: Text(
                  '湖',
                  style: TextStyle(
                    fontSize: 10,
                    height: 1.05,
                    fontWeight: FontWeight.w600,
                    color: sealColor.withValues(alpha: isDark ? 0.94 : 0.88),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          width: 44,
          height: 1,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                Colors.transparent,
                (isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor)
                    .withValues(alpha: isDark ? 0.55 : 0.42),
                Colors.transparent,
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          subtitle,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w400,
            color: subtitleColor,
            letterSpacing: 3.6,
          ),
        ),
      ],
    );
  }
}

class _ArtisticAtmospherePainter extends CustomPainter {
  final double phase;
  final bool isDark;

  const _ArtisticAtmospherePainter({
    required this.phase,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final t = phase * 2 * math.pi;

    _drawSolarLunarGlow(canvas, size, t);
    _drawDriftingValleyMist(canvas, size, phase);
    _drawWaterLightShimmers(canvas, size, t);
    if (isDark) {
      _drawNightStarsAndLantern(canvas, size, t);
    } else {
      _drawDistantInkBirds(canvas, size, phase);
    }
    _drawFloatingLightMotes(canvas, size, phase, t);
  }

  /// 日轮 / 银月的柔光轻呼吸
  void _drawSolarLunarGlow(Canvas canvas, Size size, double t) {
    final cx = size.width * 0.648;
    final cy = size.height * 0.343;
    final breath = 0.5 + 0.5 * math.sin(t);
    final radius = size.width * (isDark ? 0.34 : 0.38) * (0.94 + 0.08 * breath);

    final paint = Paint()
      ..shader = RadialGradient(
        colors: isDark
            ? [
                const Color(0xFFBFDFFF).withValues(alpha: 0.16 + 0.07 * breath),
                const Color(0xFF60A5FA).withValues(alpha: 0.06 + 0.03 * breath),
                Colors.transparent,
              ]
            : [
                const Color(0xFFFFF6E3).withValues(alpha: 0.24 + 0.10 * breath),
                const Color(0xFFFFEBC7).withValues(alpha: 0.08 + 0.04 * breath),
                Colors.transparent,
              ],
        stops: const [0.0, 0.45, 1.0],
      ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: radius));

    canvas.drawCircle(Offset(cx, cy), radius, paint);
  }

  /// 山脚流云薄雾丝带（3 层错速水平缓慢飘移，无缝循环）
  void _drawDriftingValleyMist(Canvas canvas, Size size, double phase) {
    final specs = [
      (
        yRatio: 0.465,
        widthRatio: 0.72,
        height: 34.0,
        speed: 1.0,
        offset: 0.10,
        alpha: isDark ? 0.08 : 0.22
      ),
      (
        yRatio: 0.492,
        widthRatio: 0.86,
        height: 28.0,
        speed: 1.0,
        offset: 0.58,
        alpha: isDark ? 0.06 : 0.18
      ),
      (
        yRatio: 0.440,
        widthRatio: 0.60,
        height: 24.0,
        speed: 2.0,
        offset: 0.32,
        alpha: isDark ? 0.05 : 0.14
      ),
    ];

    final mistColor =
        isDark ? const Color(0xFF9EC5F8) : const Color(0xFFFFFFFF);

    for (final s in specs) {
      final progress = (phase * s.speed + s.offset) % 1.0;
      final w = size.width * s.widthRatio;
      final travel = size.width + w;
      final cx = -w * 0.5 + progress * travel;
      final cy = size.height * s.yRatio;
      final rect =
          Rect.fromCenter(center: Offset(cx, cy), width: w, height: s.height);

      final fade = math.sin(progress * math.pi).clamp(0.0, 1.0);
      final paint = Paint()
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18)
        ..color = mistColor.withValues(alpha: s.alpha * (0.45 + 0.55 * fade));

      canvas.drawOval(rect, paint);
    }
  }

  /// 水面柔光潋滟（仅细微水平水光，绝无圆圈线框）
  void _drawWaterLightShimmers(Canvas canvas, Size size, double t) {
    final axisX = size.width * 0.648;
    final startY = size.height * 0.512;
    final spanY = size.height * 0.255;

    for (var i = 0; i < 20; i++) {
      final frac = i / 19.0;
      final y = startY + frac * spanY;
      final sway = math.sin(t * 2 + i * 0.85) * (6.0 + frac * 11.0);
      final spread = math.sin(i * 2.13) * (10.0 + frac * 34.0);
      final lineLen =
          (26.0 + (1.0 - frac) * 44.0) * (0.75 + 0.25 * math.cos(t + i * 1.1));
      final cx = axisX + spread + sway;

      final pulse = 0.42 + 0.58 * (0.5 + 0.5 * math.sin(t * 2 + i * 1.37));
      final edgeAttenuation = (1.0 - frac * 0.68).clamp(0.15, 1.0);
      final alpha = (isDark ? 0.24 : 0.34) * pulse * edgeAttenuation;

      final rect = Rect.fromCenter(
        center: Offset(cx, y),
        width: lineLen,
        height: 1.4 + (1.0 - frac) * 0.8,
      );

      final color = isDark ? const Color(0xFFD6E9FF) : const Color(0xFFFFFBF0);
      final paint = Paint()
        ..shader = LinearGradient(
          colors: [
            color.withValues(alpha: 0.0),
            color.withValues(alpha: alpha),
            color.withValues(alpha: 0.0),
          ],
        ).createShader(rect);

      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(2)),
        paint,
      );
    }

    // 纸船下方极轻柔的水平微光倒影轻晃
    final boatX = size.width * 0.724;
    final boatY = size.height * 0.562;
    for (var j = 0; j < 4; j++) {
      final frac = j / 3.0;
      final sway = math.sin(t * 2 + j * 1.2) * 3.0;
      final w = (22.0 - j * 3.5);
      final rect = Rect.fromCenter(
        center: Offset(boatX + sway, boatY + j * 5.2),
        width: w,
        height: 1.3,
      );
      final c = isDark ? const Color(0xFFF6D399) : Colors.white;
      final paint = Paint()
        ..shader = LinearGradient(
          colors: [
            c.withValues(alpha: 0.0),
            c.withValues(alpha: (isDark ? 0.34 : 0.42) * (1.0 - frac * 0.45)),
            c.withValues(alpha: 0.0),
          ],
        ).createShader(rect);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(2)),
        paint,
      );
    }
  }

  /// 昼间远天墨影水鸟（宋画意境，轻翼缓飞）
  void _drawDistantInkBirds(Canvas canvas, Size size, double phase) {
    final birds = [
      (startX: 0.14, y: 0.255, scale: 1.0, phaseOff: 0.0),
      (startX: 0.19, y: 0.272, scale: 0.78, phaseOff: 0.35),
      (startX: 0.23, y: 0.246, scale: 0.65, phaseOff: 0.68),
    ];

    final strokePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.15;

    for (final b in birds) {
      // 从左向右极缓慢滑翔并柔和淡入淡出
      final progress = (phase + b.phaseOff * 0.15) % 1.0;
      final x = size.width * (b.startX + progress * 0.42);
      final y = size.height * b.y - math.sin(progress * math.pi) * 14.0;
      final fade = math.sin(progress * math.pi).clamp(0.0, 1.0);
      final flap =
          math.sin((phase * 6 + b.phaseOff) * 2 * math.pi) * 2.6 * b.scale;
      final span = 7.5 * b.scale;

      strokePaint.color =
          const Color(0xFF3E5978).withValues(alpha: 0.34 * fade);

      final path = Path()
        ..moveTo(x - span, y - flap)
        ..quadraticBezierTo(x - span * 0.42, y - 3.0 * b.scale, x, y)
        ..quadraticBezierTo(
            x + span * 0.42, y - 3.0 * b.scale, x + span, y - flap);

      canvas.drawPath(path, strokePaint);
    }
  }

  /// 夜间星辉微烁 + 纸船暖灯轻颤
  void _drawNightStarsAndLantern(Canvas canvas, Size size, double t) {
    const stars = [
      (0.16, 0.11, 1.3, 0.0),
      (0.28, 0.17, 1.1, 1.1),
      (0.42, 0.09, 1.4, 2.2),
      (0.56, 0.14, 1.2, 3.0),
      (0.79, 0.12, 1.4, 4.1),
      (0.86, 0.20, 1.1, 5.2),
      (0.35, 0.24, 1.0, 1.7),
      (0.68, 0.08, 1.2, 2.7),
    ];

    for (final s in stars) {
      final twinkle = 0.25 + 0.75 * (0.5 + 0.5 * math.sin(t * 2 + s.$4));
      final center = Offset(size.width * s.$1, size.height * s.$2);
      final paint = Paint()
        ..color = const Color(0xFFE5F1FF).withValues(alpha: 0.65 * twinkle)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.2);
      canvas.drawCircle(center, s.$3, paint);
    }

    // 纸船微暖灯火呼吸
    final boatCenter = Offset(size.width * 0.724, size.height * 0.542);
    final flicker = 0.5 + 0.5 * math.sin(t * 3 + 0.7);
    final glowRadius = 22.0 + 6.0 * flicker;
    final lanternPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xFFFFE1A8).withValues(alpha: 0.34 + 0.12 * flicker),
          const Color(0xFFF6C270).withValues(alpha: 0.10 + 0.05 * flicker),
          Colors.transparent,
        ],
      ).createShader(Rect.fromCircle(center: boatCenter, radius: glowRadius));
    canvas.drawCircle(boatCenter, glowRadius, lanternPaint);
  }

  /// 缓升柔焦微尘光点（晨光微尘 / 夜湖流萤）
  void _drawFloatingLightMotes(
    Canvas canvas,
    Size size,
    double phase,
    double t,
  ) {
    for (var i = 0; i < 14; i++) {
      final seed = i * 0.6180339;
      final baseX = (seed * 1.73) % 0.88 + 0.06;
      final life = (phase + (seed % 1.0)) % 1.0;
      final y = size.height * (0.82 - life * 0.52);
      final x = size.width * baseX + math.sin(t + i * 1.9) * 14.0;
      final alphaWave = math.sin(life * math.pi).clamp(0.0, 1.0);
      final radius = 1.4 + (i % 3) * 0.75;

      final color = isDark
          ? (i % 3 == 0 ? const Color(0xFFF7D59C) : const Color(0xFFB3D5FF))
          : const Color(0xFFFFF8E8);

      final paint = Paint()
        ..color = color.withValues(alpha: (isDark ? 0.42 : 0.48) * alphaWave)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, radius * 1.4);

      canvas.drawCircle(Offset(x, y), radius, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _ArtisticAtmospherePainter oldDelegate) =>
      oldDelegate.phase != phase || oldDelegate.isDark != isDark;
}
