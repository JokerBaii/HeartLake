// 3D深潜空间 - 垂直分层渲染（优化版：无滚动全量重建、无模糊可读性损伤）

import 'package:flutter/material.dart';
import '../../domain/entities/stone.dart';

/// 深度层级
enum DepthLayer { shallow, middle, deep }

/// 根据石头情感分数获取深度层级
DepthLayer getDepthLayer(Stone stone) {
  final score = stone.sentimentScore ?? 0.0;
  if (score > 0.2) return DepthLayer.shallow;
  if (score > -0.2) return DepthLayer.middle;
  return DepthLayer.deep;
}

/// 3D深潜空间容器
class DeepDiveSpace extends StatefulWidget {
  final List<Stone> stones;
  final Widget Function(Stone stone, DepthLayer layer) itemBuilder;

  const DeepDiveSpace({
    super.key,
    required this.stones,
    required this.itemBuilder,
  });

  @override
  State<DeepDiveSpace> createState() => _DeepDiveSpaceState();
}

class _DeepDiveSpaceState extends State<DeepDiveSpace> {
  final ScrollController _controller = ScrollController();
  final ValueNotifier<double> _scrollProgress = ValueNotifier<double>(0.0);

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onScroll);
  }

  @override
  void dispose() {
    _controller.removeListener(_onScroll);
    _controller.dispose();
    _scrollProgress.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_controller.hasClients) return;
    final max = _controller.position.maxScrollExtent;
    if (max > 0) {
      _scrollProgress.value = (_controller.offset / max).clamp(0.0, 1.0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final shallow = <Stone>[];
    final middle = <Stone>[];
    final deep = <Stone>[];

    for (final s in widget.stones) {
      switch (getDepthLayer(s)) {
        case DepthLayer.shallow:
          shallow.add(s);
        case DepthLayer.middle:
          middle.add(s);
        case DepthLayer.deep:
          deep.add(s);
      }
    }

    final all = [...shallow, ...middle, ...deep];

    return Stack(
      children: [
        // 仅重绘雾层，不触发列表重建
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: ValueListenableBuilder<double>(
                valueListenable: _scrollProgress,
                builder: (_, progress, __) => CustomPaint(
                  painter: _DeepSeaFogPainter(
                    progress: progress,
                    isDark: isDark,
                  ),
                ),
              ),
            ),
          ),
        ),
        ListView.separated(
          controller: _controller,
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          itemCount: all.length,
          separatorBuilder: (_, __) => const SizedBox(height: 14),
          itemBuilder: (ctx, i) {
            final stone = all[i];
            final layer = getDepthLayer(stone);
            return widget.itemBuilder(stone, layer);
          },
        ),
      ],
    );
  }
}

class _DeepSeaFogPainter extends CustomPainter {
  final double progress;
  final bool isDark;

  _DeepSeaFogPainter({required this.progress, required this.isDark});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final tint = isDark ? const Color(0xFF090E18) : const Color(0xFF4A8AE0);
    final paint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.transparent,
          tint.withValues(alpha: (isDark ? 0.14 : 0.06) + progress * 0.06),
        ],
      ).createShader(rect);
    canvas.drawRect(rect, paint);
  }

  @override
  bool shouldRepaint(_DeepSeaFogPainter old) =>
      old.progress != progress || old.isDark != isDark;
}
