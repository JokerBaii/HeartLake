// 氛围背景组件

library;
import 'package:flutter/material.dart';
import 'dart:math' as math;

class AtmosphericBackground extends StatefulWidget {
  final Widget child;
  final bool enableParticles;
  final bool enableTimeBasedGradient;
  final int particleCount;

  const AtmosphericBackground({
    super.key,
    required this.child,
    this.enableParticles = false,
    this.enableTimeBasedGradient = true,
    this.particleCount = 20,
  });

  @override
  State<AtmosphericBackground> createState() => _AtmosphericBackgroundState();
}

class _AtmosphericBackgroundState extends State<AtmosphericBackground>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late List<Particle> _particles;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(seconds: 30),
      vsync: this,
    )..repeat();

    _particles = List.generate(
      widget.particleCount,
      (index) => Particle.random(),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  LinearGradient _getTimeBasedGradient(bool isDark) {
    if (isDark) {
      return const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color(0xFF071022),
          Color(0xFF0E1C36),
          Color(0xFF0A1428),
        ],
      );
    }
    return const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        Color(0xFFC8E0FC),
        Color(0xFFE3EFFD),
        Color(0xFFD9E9FC),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      children: [
        // 统一澄澈湖蓝渐变背景（告别旧版紫粉/土黄割裂色）
        Positioned.fill(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 600),
            decoration: BoxDecoration(
              gradient: _getTimeBasedGradient(isDark),
            ),
          ),
        ),

        // 粒子效果
        if (widget.enableParticles)
          Positioned.fill(
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, child) {
                return CustomPaint(
                  painter: ParticlePainter(
                    particles: _particles,
                    animation: _controller.value,
                  ),
                );
              },
            ),
          ),

        // 内容
        widget.child,
      ],
    );
  }
}

class Particle {
  final double x;
  final double y;
  final double size;
  final double speed;
  final Color color;
  final double opacity;

  Particle({
    required this.x,
    required this.y,
    required this.size,
    required this.speed,
    required this.color,
    required this.opacity,
  });

  factory Particle.random() {
    final random = math.Random();
    return Particle(
      x: random.nextDouble(),
      y: random.nextDouble(),
      size: random.nextDouble() * 4 + 2,
      speed: random.nextDouble() * 0.5 + 0.1,
      color: Colors.white,
      opacity: random.nextDouble() * 0.3 + 0.1,
    );
  }
}

class ParticlePainter extends CustomPainter {
  final List<Particle> particles;
  final double animation;

  ParticlePainter({
    required this.particles,
    required this.animation,
  });

  @override
  void paint(Canvas canvas, Size size) {
    for (final particle in particles) {
      final paint = Paint()
        ..color = particle.color.withValues(alpha: particle.opacity)
        ..style = PaintingStyle.fill;

      // 计算粒子位置（循环移动）
      final y = ((particle.y + animation * particle.speed) % 1.0) * size.height;
      final x = particle.x * size.width;

      canvas.drawCircle(
        Offset(x, y),
        particle.size,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(ParticlePainter oldDelegate) {
    return oldDelegate.animation != animation;
  }
}

class FrostedGlassCard extends StatelessWidget {
  final Widget child;
  final double blur;
  final double opacity;
  final BorderRadius? borderRadius;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;

  const FrostedGlassCard({
    super.key,
    required this.child,
    this.blur = 10.0,
    this.opacity = 0.3,
    this.borderRadius,
    this.padding,
    this.margin,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: borderRadius ?? BorderRadius.circular(16),
        color: Colors.white.withValues(alpha: opacity),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: borderRadius ?? BorderRadius.circular(16),
        child: Container(
          padding: padding ?? const EdgeInsets.all(16),
          child: child,
        ),
      ),
    );
  }
}

class GlowEffect extends StatelessWidget {
  final Widget child;
  final Color glowColor;
  final double glowRadius;
  final double glowOpacity;

  const GlowEffect({
    super.key,
    required this.child,
    required this.glowColor,
    this.glowRadius = 20.0,
    this.glowOpacity = 0.5,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        boxShadow: [
          BoxShadow(
            color: glowColor.withValues(alpha: glowOpacity),
            blurRadius: glowRadius,
            spreadRadius: glowRadius / 2,
          ),
        ],
      ),
      child: child,
    );
  }
}

class GradientMask extends StatelessWidget {
  final Widget child;
  final Gradient gradient;
  final BlendMode blendMode;

  const GradientMask({
    super.key,
    required this.child,
    required this.gradient,
    this.blendMode = BlendMode.srcIn,
  });

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      shaderCallback: (bounds) => gradient.createShader(bounds),
      blendMode: blendMode,
      child: child,
    );
  }
}

enum LakeScene { surface, reflection, underwater }

class SceneTransitionBackground extends StatefulWidget {
  final Widget child;
  final LakeScene scene;
  final Duration transitionDuration;

  const SceneTransitionBackground({
    super.key,
    required this.child,
    this.scene = LakeScene.surface,
    this.transitionDuration = const Duration(milliseconds: 800),
  });

  @override
  State<SceneTransitionBackground> createState() => _SceneTransitionBackgroundState();
}

class _SceneTransitionBackgroundState extends State<SceneTransitionBackground>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(seconds: 4),
      vsync: this,
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  List<Color> _getSceneColors(bool isDark) {
    if (isDark) {
      switch (widget.scene) {
        case LakeScene.surface:
          return const [
            Color(0xFF0C111B),
            Color(0xFF101828),
            Color(0xFF142035),
          ];
        case LakeScene.reflection:
          return const [
            Color(0xFF0C111B),
            Color(0xFF0F1725),
            Color(0xFF131E31),
          ];
        case LakeScene.underwater:
          return const [
            Color(0xFF090D16),
            Color(0xFF0C121E),
            Color(0xFF101929),
          ];
      }
    }
    switch (widget.scene) {
      case LakeScene.surface:
        return const [Color(0xFFCDE3FD), Color(0xFFE6F0FD), Color(0xFFD2E5FB)];
      case LakeScene.reflection:
        return const [Color(0xFFD0E5FD), Color(0xFFE9F2FD), Color(0xFFD0E3FB)];
      case LakeScene.underwater:
        return const [Color(0xFFDAEAFB), Color(0xFFCEE2FA), Color(0xFFBFD9F8)];
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      children: [
        AnimatedContainer(
          duration: widget.transitionDuration,
          curve: Curves.easeInOut,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: _getSceneColors(isDark),
            ),
          ),
        ),
        if (widget.scene != LakeScene.underwater)
          Positioned.fill(
            child: RepaintBoundary(
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, _) => CustomPaint(
                  painter: _RipplePainter(
                    _controller.value,
                    widget.scene,
                    isDark: isDark,
                  ),
                ),
              ),
            ),
          ),
        AnimatedOpacity(
          duration: widget.transitionDuration,
          opacity: widget.scene == LakeScene.underwater ? (isDark ? 0.35 : 0.12) : 0.0,
          child: Container(color: const Color(0xFF0A1929)),
        ),
        widget.child,
      ],
    );
  }
}

class _RipplePainter extends CustomPainter {
  final double animation;
  final LakeScene scene;
  final bool isDark;

  _RipplePainter(this.animation, this.scene, {this.isDark = false});

  @override
  void paint(Canvas canvas, Size size) {
    // 柔和漫射水雾光带，替代生硬的椭圆线条扩散
    final glowColor =
        isDark ? const Color(0xFF60A5FA) : const Color(0xFFFFFFFF);
    final centerY =
        scene == LakeScene.reflection ? size.height * 0.24 : size.height * 0.56;
    final shift = math.sin(animation * math.pi * 2) * 18;
    final rect = Rect.fromCenter(
      center: Offset(size.width * 0.5 + shift, centerY),
      width: size.width * 0.9,
      height: size.height * 0.28,
    );
    canvas.drawOval(
      rect,
      Paint()
        ..shader = RadialGradient(
          colors: [
            glowColor.withValues(alpha: isDark ? 0.08 : 0.26),
            Colors.transparent,
          ],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_RipplePainter old) =>
      old.animation != animation || old.scene != scene || old.isDark != isDark;
}

class WaveBackground extends StatefulWidget {
  final Widget child;
  final Color waveColor;
  final double waveHeight;
  final Duration duration;

  const WaveBackground({
    super.key,
    required this.child,
    this.waveColor = const Color(0xFF64B5F6),
    this.waveHeight = 100.0,
    this.duration = const Duration(seconds: 3),
  });

  @override
  State<WaveBackground> createState() => _WaveBackgroundState();
}

class _WaveBackgroundState extends State<WaveBackground>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: widget.duration,
      vsync: this,
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, child) {
              return CustomPaint(
                painter: WavePainter(
                  animation: _controller.value,
                  color: widget.waveColor,
                  waveHeight: widget.waveHeight,
                ),
              );
            },
          ),
        ),
        widget.child,
      ],
    );
  }
}

class WavePainter extends CustomPainter {
  final double animation;
  final Color color;
  final double waveHeight;

  WavePainter({
    required this.animation,
    required this.color,
    required this.waveHeight,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: 0.3)
      ..style = PaintingStyle.fill;

    final path = Path();
    path.moveTo(0, size.height);

    // 绘制波浪
    for (double i = 0; i <= size.width; i++) {
      final y = size.height -
          waveHeight +
          math.sin((i / size.width * 2 * math.pi) + (animation * 2 * math.pi)) *
              waveHeight *
              0.5;
      path.lineTo(i, y);
    }

    path.lineTo(size.width, size.height);
    path.close();

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(WavePainter oldDelegate) {
    return oldDelegate.animation != animation;
  }
}