// StoneCard内容组件

import 'package:flutter/material.dart';
import '../../../domain/entities/stone.dart';
import '../../../utils/mood_colors.dart';

/// StoneCard 内容组件 - 正文直接呼吸在卡片表面，去除嵌套套娃底框
class StoneCardContent extends StatelessWidget {
  final Stone stone;
  final MoodColorConfig moodConfig;

  const StoneCardContent({
    super.key,
    required this.stone,
    required this.moodConfig,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildContent(context),
        if (stone.tags.isNotEmpty) ...[
          const SizedBox(height: 12),
          _buildTags(context),
        ],
      ],
    );
  }

  Widget _buildContent(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Text(
        stone.content,
        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
              color: Theme.of(context).colorScheme.onSurface,
              height: 1.65,
              letterSpacing: 0.15,
              fontSize: 16,
            ),
        maxLines: 6,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  Widget _buildTags(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;
    final accent = moodConfig.adaptiveAccentColor(brightness);
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: stone.tags.map((tag) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: isDark
                ? Colors.white.withValues(alpha: 0.06)
                : moodConfig.adaptiveTintColor(brightness),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            '# $tag',
            style: TextStyle(
              fontSize: 11.5,
              color: isDark
                  ? accent.withValues(alpha: 0.92)
                  : accent,
              fontWeight: FontWeight.w500,
            ),
          ),
        );
      }).toList(),
    );
  }
}
