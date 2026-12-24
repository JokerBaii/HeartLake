// StoneCard头部组件

import 'package:flutter/material.dart';
import '../../../data/datasources/user_service.dart';
import '../../../domain/entities/stone.dart';
import '../../../utils/app_theme.dart';
import '../../../utils/mood_colors.dart';

/// StoneCard 头部组件 - 显示作者信息、情绪徽章和时间状态
class StoneCardHeader extends StatelessWidget {
  final Stone stone;
  final MoodColorConfig moodConfig;
  final VoidCallback onMorePressed;

  const StoneCardHeader({
    super.key,
    required this.stone,
    required this.moodConfig,
    required this.onMorePressed,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _buildAvatar(context),
        const SizedBox(width: 11),
        Expanded(child: _buildAuthorInfo(context)),
        _buildTimeStatus(context),
        const SizedBox(width: 4),
        IconButton(
          icon: Icon(
            Icons.more_horiz_rounded,
            size: 20,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          onPressed: onMorePressed,
          tooltip: '更多操作',
          style: IconButton.styleFrom(
            minimumSize: const Size(44, 44),
            padding: EdgeInsets.zero,
          ),
        ),
      ],
    );
  }

  Widget _buildAvatar(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final resolvedAvatar = (!stone.isAnonymous &&
            stone.authorAvatar != null &&
            stone.authorAvatar!.trim().isNotEmpty)
        ? UserPayloadNormalizer.resolveMediaUrl(stone.authorAvatar)
        : null;

    final fallback = Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            moodConfig.primary.withValues(alpha: 0.78),
            moodConfig.primary,
          ],
        ),
        border: Border.all(
          color: brightness == Brightness.dark
              ? Colors.white.withValues(alpha: 0.16)
              : Colors.white,
          width: 1.8,
        ),
      ),
      child: Icon(moodConfig.icon, color: Colors.white, size: 19),
    );

    if (resolvedAvatar == null || resolvedAvatar.isEmpty) {
      return fallback;
    }

    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: brightness == Brightness.dark
              ? Colors.white.withValues(alpha: 0.22)
              : Colors.white,
          width: 1.8,
        ),
      ),
      child: ClipOval(
        child: Image.network(
          resolvedAvatar,
          width: 38,
          height: 38,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => fallback,
        ),
      ),
    );
  }

  Widget _buildAuthorInfo(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final accent = moodConfig.adaptiveAccentColor(brightness);
    final displayName = stone.isAnonymous
        ? (stone.authorNickname ?? '匿名旅人')
        : (stone.authorNickname ?? '湖畔旅人');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(
                displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: Theme.of(context).colorScheme.onSurface,
                      fontSize: 15,
                    ),
              ),
            ),
            if (stone.moodType != null) ...[
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: moodConfig.adaptiveTintColor(brightness),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  moodConfig.name,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: accent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _buildTimeStatus(BuildContext context) {
    final difference = DateTime.now().difference(stone.createdAt);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    String text;
    Color color =
        isDark ? AppTheme.darkTextSecondary : AppTheme.textTertiary;
    FontWeight fontWeight = FontWeight.w400;

    if (difference.inMinutes < 60) {
      text = '刚刚';
    } else if (difference.inHours >= 23 && difference.inDays == 0) {
      text = '即将沉没';
      color = AppTheme.warningColor;
      fontWeight = FontWeight.w600;
    } else if (difference.inDays > 0) {
      text = '${difference.inDays}天前';
    } else {
      text = '${difference.inHours}小时前';
    }

    return Text(
      text,
      style: TextStyle(color: color, fontSize: 12, fontWeight: fontWeight),
    );
  }
}
