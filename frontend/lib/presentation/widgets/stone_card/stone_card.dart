// 石头卡片组件

import 'package:flutter/material.dart';
import '../report_dialog.dart';
import '../../../domain/entities/stone.dart';
import 'boat_sheet.dart';
import '../../../utils/app_theme.dart';
import '../../../utils/mood_colors.dart';
import '../../screens/stone_detail_screen.dart';
import 'stone_card_header.dart';
import 'stone_card_content.dart';
import 'stone_card_actions.dart';
import 'stone_card_controller.dart';

/// 石头卡片组件
///
/// 移除了每张卡片独立运行的常驻浮动动画，避免长列表滚动掉帧和视觉晃动；
/// 保留轻量按压缩放反馈、柔和湖面边框与顶部情绪色条，适配明暗双主题。
class StoneCard extends StatefulWidget {
  final Stone stone;
  final void Function(int rippleCount, int boatCount)?
      onInteractionCountsChanged;
  final VoidCallback? onDeleted;

  const StoneCard({
    super.key,
    required this.stone,
    this.onInteractionCountsChanged,
    this.onDeleted,
  });

  @override
  State<StoneCard> createState() => _StoneCardState();
}

class _StoneCardState extends State<StoneCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _pressController;
  late Animation<double> _scaleAnimation;
  late StoneCardController _cardController;

  MoodType get _stoneMood =>
      MoodColors.resolve(widget.stone.moodType, widget.stone.sentimentScore) ??
      MoodType.neutral;

  @override
  void initState() {
    super.initState();
    _bindStone();
    _pressController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 130),
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.985).animate(
      CurvedAnimation(parent: _pressController, curve: Curves.easeOutCubic),
    );
  }

  void _bindStone() {
    _cardController = StoneCardController(
      stone: widget.stone,
      onStateChanged: () {
        if (mounted) setState(() {});
      },
    );
    _cardController.init();
  }

  @override
  void didUpdateWidget(covariant StoneCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.stone.stoneId != widget.stone.stoneId) {
      _cardController.dispose();
      _bindStone();
    } else {
      _cardController.syncFromStone(widget.stone);
    }
  }

  @override
  void dispose() {
    _pressController.dispose();
    _cardController.dispose();
    super.dispose();
  }

  bool _isCurrent(StoneCardController controller) =>
      mounted && controller == _cardController;

  void _notifyCounts(StoneCardController controller) {
    if (!_isCurrent(controller)) return;
    widget.onInteractionCountsChanged?.call(
      controller.localRipplesCount,
      controller.localBoatsCount,
    );
  }

  Future<void> _handleRipple() async {
    final controller = _cardController;
    if (controller.sendingRipple) return;
    try {
      final result = await controller.createRipple();
      if (!mounted || controller != _cardController) return;
      final success = result['success'] == true;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            success ? '你的共鸣已传递' : result['message']?.toString() ?? '涟漪失败',
          ),
          backgroundColor:
              success ? AppTheme.primaryColor : AppTheme.errorColor,
          duration: const Duration(seconds: 1),
        ),
      );
      if (success) _notifyCounts(controller);
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'stone_card',
        ),
      );
      if (mounted && controller == _cardController) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('涟漪失败，请稍后重试')));
      }
    }
  }

  void _showMoreMenu() {
    final controller = _cardController;
    final colorScheme = Theme.of(context).colorScheme;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerLow,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border(
            top: BorderSide(color: AppTheme.adaptiveBorderColor(ctx)),
          ),
        ),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(top: 10, bottom: 8),
                decoration: BoxDecoration(
                  color: colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              if (controller.isAuthor)
                ListTile(
                  leading: Icon(Icons.delete_outline, color: colorScheme.error),
                  title: Text(
                    '沉没石头',
                    style: TextStyle(
                      color: colorScheme.error,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    if (_isCurrent(controller)) _deleteStone(controller);
                  },
                )
              else
                ListTile(
                  leading: const Icon(
                    Icons.flag_outlined,
                    color: AppTheme.warningColor,
                  ),
                  title: const Text('举报内容'),
                  onTap: () {
                    Navigator.pop(ctx);
                    if (!_isCurrent(controller)) return;
                    showDialog<bool>(
                      context: context,
                      builder: (_) => ReportDialog(
                        targetType: 'stone',
                        targetId: controller.stone.stoneId,
                      ),
                    );
                  },
                ),
              ListTile(
                leading: Icon(Icons.close, color: colorScheme.onSurfaceVariant),
                title: const Text('取消'),
                onTap: () => Navigator.pop(ctx),
              ),
              const SizedBox(height: 6),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _deleteStone(StoneCardController controller) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('沉没石头'),
        content: const Text('确定要让这颗石头永远沉入湖底吗？此操作无法撤销。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppTheme.errorColor),
            child: const Text('沉没'),
          ),
        ],
      ),
    );

    if (confirmed == true && _isCurrent(controller)) {
      final result = await controller.deleteStone();
      if (!_isCurrent(controller)) return;
      if (result['success']) {
        widget.onDeleted?.call();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('已轻轻放下'),
              backgroundColor: AppTheme.primaryColor,
            ),
          );
        }
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(result['message'] ?? '删除失败'),
            backgroundColor: AppTheme.errorColor,
          ),
        );
      }
    }
  }

  void _showBoatDialog() {
    final controller = _cardController;
    final moodConfig = MoodColors.getConfig(_stoneMood);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => BoatSheet(
        controller: controller,
        moodConfig: moodConfig,
        onSent: () => _notifyCounts(controller),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final moodConfig = MoodColors.getConfig(_stoneMood);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AnimatedBuilder(
      animation: _pressController,
      builder: (context, child) =>
          Transform.scale(scale: _scaleAnimation.value, child: child),
      child: GestureDetector(
        onTapDown: (_) => _pressController.forward(),
        onTapUp: (_) => _pressController.reverse(),
        onTapCancel: () => _pressController.reverse(),
        child: DecoratedBox(
          // 无卡片框、无实体边框：情绪水晕自然融于湖水，以极细水波分割线区分每一颗漂浮心石
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(-0.82, -0.78),
              radius: 0.92,
              colors: [
                moodConfig.primary.withValues(alpha: isDark ? 0.14 : 0.13),
                moodConfig.primary.withValues(alpha: 0.0),
              ],
            ),
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () async {
                final controller = _cardController;
                final result = await Navigator.push<dynamic>(
                  context,
                  PageRouteBuilder(
                    pageBuilder: (_, __, ___) =>
                        StoneDetailScreen(stone: controller.stone),
                    transitionsBuilder: (_, anim, __, child) => FadeTransition(
                      opacity: CurvedAnimation(
                        parent: anim,
                        curve: Curves.easeOut,
                      ),
                      child: child,
                    ),
                    transitionDuration: const Duration(milliseconds: 240),
                  ),
                );
                if (result is Map &&
                    result['updated'] == true &&
                    _isCurrent(controller)) {
                  _cardController.updateCounts(
                    result['rippleCount'] is int
                        ? result['rippleCount']
                        : _cardController.localRipplesCount,
                    result['boatCount'] is int
                        ? result['boatCount']
                        : _cardController.localBoatsCount,
                  );
                  _notifyCounts(controller);
                }
              },
              borderRadius: BorderRadius.circular(18),
              splashColor: moodConfig.primary.withValues(alpha: 0.08),
              highlightColor: moodConfig.primary.withValues(alpha: 0.04),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 14, 4, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        StoneCardHeader(
                          stone: widget.stone,
                          moodConfig: moodConfig,
                          onMorePressed: _showMoreMenu,
                        ),
                        const SizedBox(height: 10),
                        StoneCardContent(
                          stone: widget.stone,
                          moodConfig: moodConfig,
                        ),
                        const SizedBox(height: 12),
                        StoneCardActions(
                          moodConfig: moodConfig,
                          stoneType: widget.stone.stoneType,
                          rippleCount: _cardController.localRipplesCount,
                          boatCount: _cardController.localBoatsCount,
                          hasRippled: _cardController.hasRippled,
                          onRipple: _handleRipple,
                          onBoat: _showBoatDialog,
                        ),
                      ],
                    ),
                  ),
                  // 居中渐隐水波分割丝线（取代生硬卡片边框）
                  Container(
                    height: 1,
                    margin: const EdgeInsets.symmetric(horizontal: 6),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Colors.transparent,
                          (isDark
                                  ? const Color(0xFF93C5FD)
                                  : const Color(0xFF2563C4))
                              .withValues(alpha: isDark ? 0.16 : 0.15),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
