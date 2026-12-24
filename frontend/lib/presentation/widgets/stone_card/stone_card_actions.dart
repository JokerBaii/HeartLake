// StoneCard操作按钮组件（轻盈胶囊布局 + 石头分量水滴点）

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../utils/mood_colors.dart';

/// StoneCard 操作按钮组件
class StoneCardActions extends StatelessWidget {
  final MoodColorConfig moodConfig;
  final String? stoneType;
  final int rippleCount;
  final int boatCount;
  final bool hasRippled;
  final VoidCallback onRipple;
  final VoidCallback onBoat;

  const StoneCardActions({
    super.key,
    required this.moodConfig,
    this.stoneType,
    required this.rippleCount,
    required this.boatCount,
    required this.hasRippled,
    required this.onRipple,
    required this.onBoat,
  });

  int get _weightDots {
    switch (stoneType) {
      case 'light':
        return 1;
      case 'heavy':
        return 3;
      default:
        return 2;
    }
  }

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final accent = moodConfig.adaptiveAccentColor(brightness);

    return Row(
      children: [
        _ActionButton(
          moodConfig: moodConfig,
          icon: Icons.water_drop_outlined,
          count: rippleCount,
          label: '涟漪',
          onTap: onRipple,
          isActive: hasRippled,
        ),
        const SizedBox(width: 8),
        _ActionButton(
          moodConfig: moodConfig,
          icon: Icons.sailing_outlined,
          count: boatCount,
          label: '纸船',
          onTap: onBoat,
        ),
        const Spacer(),
        // 右侧石头分量微点（1/2/3 颗鹅卵石圆点，低噪音传达轻/中/重石）
        Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(3, (i) {
            final active = i < _weightDots;
            return Container(
              width: active ? 6 : 5,
              height: active ? 6 : 5,
              margin: const EdgeInsets.only(left: 4),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: active
                    ? accent.withValues(alpha: 0.72)
                    : Theme.of(context)
                        .colorScheme
                        .onSurfaceVariant
                        .withValues(alpha: 0.18),
              ),
            );
          }),
        ),
      ],
    );
  }
}

class _ActionButton extends StatefulWidget {
  final MoodColorConfig moodConfig;
  final IconData icon;
  final int count;
  final String label;
  final VoidCallback onTap;
  final bool isActive;

  const _ActionButton({
    required this.moodConfig,
    required this.icon,
    required this.count,
    required this.label,
    required this.onTap,
    this.isActive = false,
  });

  @override
  State<_ActionButton> createState() => _ActionButtonState();
}

class _ActionButtonState extends State<_ActionButton>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 100),
    );
    _scale = Tween<double>(
      begin: 1.0,
      end: 0.94,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final activeBg = widget.moodConfig.adaptiveTintColor(brightness);
    final activeFg = widget.moodConfig.adaptiveAccentColor(brightness);

    return GestureDetector(
      onTapDown: (_) => _controller.forward(),
      onTapUp: (_) {
        _controller.reverse();
        HapticFeedback.lightImpact();
        widget.onTap();
      },
      onTapCancel: () => _controller.reverse(),
      child: AnimatedBuilder(
        animation: _scale,
        builder: (context, child) =>
            Transform.scale(scale: _scale.value, child: child),
        child: Semantics(
          label: '${widget.label}${widget.count > 0 ? ' ${widget.count}' : ''}',
          button: true,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            constraints: const BoxConstraints(minHeight: 44, minWidth: 68),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: widget.isActive
                  ? activeBg
                  : (brightness == Brightness.dark
                      ? Colors.white.withValues(alpha: 0.06)
                      : Colors.white.withValues(alpha: 0.46)),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: widget.isActive
                    ? activeFg.withValues(alpha: 0.34)
                    : (brightness == Brightness.dark
                        ? Colors.white.withValues(alpha: 0.09)
                        : Colors.white.withValues(alpha: 0.72)),
                width: 0.9,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  widget.icon,
                  size: 17,
                  color: widget.isActive
                      ? activeFg
                      : colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Text(
                  widget.count > 0 ? '${widget.count}' : widget.label,
                  style: TextStyle(
                    color: widget.isActive
                        ? activeFg
                        : colorScheme.onSurfaceVariant,
                    fontWeight:
                        widget.isActive ? FontWeight.w600 : FontWeight.w500,
                    fontSize: 13.5,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
