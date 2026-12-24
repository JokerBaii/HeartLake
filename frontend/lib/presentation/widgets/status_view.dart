// 状态视图组件（自适应明暗模式，柔和治愈视觉）

import 'package:flutter/material.dart';
import '../../utils/app_theme.dart';

enum StatusType {
  loading,
  empty,
  error,
}

class StatusView extends StatelessWidget {
  final StatusType type;
  final VoidCallback? onRetry;
  final String? errorMessage;
  final String? loadingMessage;

  const StatusView({
    super.key,
    required this.type,
    this.onRetry,
    this.errorMessage,
    this.loadingMessage,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);

    if (type == StatusType.loading) {
      return Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
          decoration: BoxDecoration(
            color: AppTheme.adaptiveCardColor(context, opacity: 0.90),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: AppTheme.adaptiveBorderColor(context)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 30,
                height: 30,
                child: CircularProgressIndicator(
                  strokeWidth: 2.8,
                  valueColor: AlwaysStoppedAnimation<Color>(colorScheme.primary),
                ),
              ),
              if (loadingMessage != null) ...[
                const SizedBox(height: 16),
                Text(
                  loadingMessage!,
                  style: TextStyle(
                    color: subtitleColor,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    if (type == StatusType.empty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 30),
            decoration: BoxDecoration(
              color: AppTheme.adaptiveCardColor(context, opacity: 0.90),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: AppTheme.adaptiveBorderColor(context)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: colorScheme.primaryContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.sailing_outlined,
                    size: 32,
                    color: colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  '湖面很静，投下第一颗石头吧',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: titleColor,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (onRetry != null) ...[
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('刷新'),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    if (type == StatusType.error) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 30),
            decoration: BoxDecoration(
              color: AppTheme.adaptiveCardColor(context, opacity: 0.92),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: AppTheme.adaptiveBorderColor(context)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: colorScheme.error.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.cloud_off_rounded,
                    size: 32,
                    color: colorScheme.error,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  '信号被云层暂时挡住了',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: titleColor,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (errorMessage != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    errorMessage!,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: subtitleColor,
                      fontSize: 13,
                      height: 1.45,
                    ),
                  ),
                ],
                if (onRetry != null) ...[
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('重新连接'),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    return const SizedBox.shrink();
  }
}
