// 石头卡片组件

import 'dart:math' as math;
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

class _StoneCardState extends State<StoneCard> with TickerProviderStateMixin {
  late AnimationController _floatController;
  late AnimationController _pressController;
  late Animation<double> _floatAnimation;
  late Animation<double> _scaleAnimation;
  late StoneCardController _cardController;
  final int _initDelay = math.Random().nextInt(1000);

  MoodType get _stoneMood =>
      MoodColors.resolve(widget.stone.moodType, widget.stone.sentimentScore) ??
      MoodType.neutral;

  @override
  void initState() {
    super.initState();
    _bindStone();
    _floatController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 5),
    );
    _floatAnimation = Tween<double>(begin: -4.0, end: 4.0).animate(
      CurvedAnimation(parent: _floatController, curve: Curves.easeInOutSine),
    );

    _pressController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 150),
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.97).animate(
      CurvedAnimation(parent: _pressController, curve: Curves.easeOutCubic),
    );

    Future.delayed(Duration(milliseconds: _initDelay), () {
      if (mounted) _floatController.repeat(reverse: true);
    });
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
    _floatController.dispose();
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
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (controller.isAuthor)
                ListTile(
                  leading: const Icon(Icons.delete_outline, color: Colors.red),
                  title: const Text(
                    '沉没石头',
                    style: TextStyle(color: Colors.red),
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
                    color: Colors.orange,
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
                leading: const Icon(Icons.close),
                title: const Text('取消'),
                onTap: () => Navigator.pop(ctx),
              ),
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
            style: TextButton.styleFrom(foregroundColor: Colors.red),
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
              backgroundColor: AppTheme.skyBlue,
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

    return AnimatedBuilder(
      animation: Listenable.merge([_floatController, _pressController]),
      builder: (context, child) => Transform.translate(
        offset: Offset(0, _floatAnimation.value),
        child: Transform.scale(scale: _scaleAnimation.value, child: child),
      ),
      child: GestureDetector(
        onTapDown: (_) => _pressController.forward(),
        onTapUp: (_) => _pressController.reverse(),
        onTapCancel: () => _pressController.reverse(),
        child: Card(
          elevation: 1,
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: moodConfig.primary.withValues(alpha: 0.35),
              width: 3.0,
            ),
          ),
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
                  transitionDuration: const Duration(milliseconds: 300),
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
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  StoneCardHeader(
                    stone: widget.stone,
                    moodConfig: moodConfig,
                    onMorePressed: _showMoreMenu,
                  ),
                  const SizedBox(height: 16),
                  StoneCardContent(stone: widget.stone, moodConfig: moodConfig),
                  const SizedBox(height: 16),
                  StoneCardActions(
                    moodConfig: moodConfig,
                    rippleCount: _cardController.localRipplesCount,
                    boatCount: _cardController.localBoatsCount,
                    hasRippled: _cardController.hasRippled,
                    onRipple: _handleRipple,
                    onBoat: _showBoatDialog,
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
