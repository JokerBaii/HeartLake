import 'package:flutter/material.dart';

import '../../../data/datasources/social_payload_normalizer.dart';
import '../../../data/datasources/websocket_manager.dart';
import '../../../utils/app_theme.dart';
import '../../../utils/mood_colors.dart';
import '../../../utils/payload_contract.dart';
import 'stone_card_controller.dart';

class BoatSheet extends StatefulWidget {
  final StoneCardController controller;
  final MoodColorConfig moodConfig;
  final VoidCallback onSent;

  const BoatSheet({
    super.key,
    required this.controller,
    required this.moodConfig,
    required this.onSent,
  });

  @override
  State<BoatSheet> createState() => _BoatSheetState();
}

class _BoatSheetState extends State<BoatSheet> {
  final boatController = TextEditingController();
  final _socket = WebSocketManager();
  bool loading = true;
  bool sendingBoat = false;
  String? errorMessage;
  List<Map<String, dynamic>> boats = [];
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _socket.on('boat_update', _onBoatChanged);
    _socket.on('boat_deleted', _onBoatChanged);
    _load();
  }

  @override
  void dispose() {
    _socket.off('boat_update', _onBoatChanged);
    _socket.off('boat_deleted', _onBoatChanged);
    boatController.dispose();
    super.dispose();
  }

  void _onBoatChanged(Map<String, dynamic> data) {
    if (extractStoneEntityId(data) == widget.controller.stone.stoneId) _load();
  }

  Future<void> _load() async {
    // 实时事件和发送成功都可能刷新列表，只接受最近一次请求。
    final request = ++_requestId;
    try {
      final result = await widget.controller.getBoats();
      if (!mounted || request != _requestId) return;
      if (result['success'] == true) {
        boats = extractNormalizedList(
          result,
          itemNormalizer: normalizeBoatPayload,
          listKeys: const ['boats'],
        );
        errorMessage = null;
      } else {
        errorMessage = result['message']?.toString() ?? '加载失败';
      }
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'boat_sheet',
        ),
      );
      if (!mounted || request != _requestId) return;
      errorMessage = '纸船加载失败，请稍后重试';
    }
    setState(() => loading = false);
  }

  void _message(String text, Color color) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(text), backgroundColor: color));
  }

  Future<void> _send() async {
    if (sendingBoat) return;
    final content = boatController.text.trim();
    if (content.isEmpty) {
      _message('纸船上需要写点什么哦', AppTheme.warningColor);
      return;
    }
    setState(() => sendingBoat = true);
    final onSent = widget.onSent;
    try {
      final result = await widget.controller.createBoat(content);
      if (result['success'] == true) {
        onSent();
        if (!mounted) return;
        boatController.clear();
        _message('纸船已成功漂出~ ⛵', AppTheme.successColor);
        await _load();
      } else if (mounted) {
        _message(
          result['message']?.toString() ?? '纸船发送失败',
          AppTheme.errorColor,
        );
      }
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'boat_sheet',
        ),
      );
      if (mounted) _message('纸船发送失败，请稍后重试', AppTheme.errorColor);
    } finally {
      if (mounted) setState(() => sendingBoat = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.sailing_outlined, color: AppTheme.borderCyan),
                const SizedBox(width: 8),
                Text(
                  '放一只纸船',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (errorMessage != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  errorMessage!,
                  style: const TextStyle(color: AppTheme.errorColor),
                ),
              )
            else if (boats.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('还没有纸船，做第一个回应的人吧～'),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 220),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: boats.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (_, index) => _BoatTile(
                    boat: boats[index],
                    moodConfig: widget.moodConfig,
                  ),
                ),
              ),
            const SizedBox(height: 16),
            TextField(
              controller: boatController,
              enabled: !sendingBoat,
              maxLines: 3,
              maxLength: 200,
              decoration: InputDecoration(
                hintText: '写下你想对TA说的话...',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(
                    color: AppTheme.borderCyan,
                    width: 2,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: sendingBoat ? null : _send,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.borderCyan,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: sendingBoat
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            Colors.white,
                          ),
                        ),
                      )
                    : const Text('放出纸船', style: TextStyle(fontSize: 16)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BoatTile extends StatelessWidget {
  final Map<String, dynamic> boat;
  final MoodColorConfig moodConfig;

  const _BoatTile({required this.boat, required this.moodConfig});

  @override
  Widget build(BuildContext context) {
    final author = boat['author'] ?? {};
    final isTemp = boat['_isTemp'] == true;
    final isAiReply = boat['is_ai_reply'] == true;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: moodConfig.primary.withValues(alpha: 0.3),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: moodConfig.primary.withValues(alpha: 0.1),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(1),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [
                      moodConfig.primary.withValues(alpha: 0.6),
                      moodConfig.rippleColor.withValues(alpha: 0.4),
                    ],
                  ),
                ),
                child: CircleAvatar(
                  radius: 10,
                  backgroundColor: Colors.white,
                  child: Icon(
                    isTemp
                        ? Icons.hourglass_empty
                        : isAiReply
                            ? Icons.auto_awesome
                            : Icons.person,
                    size: 10,
                    color: moodConfig.primary,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                isAiReply
                    ? '湖神'
                    : author['nickname']?.toString() ??
                        boat['sender_name']?.toString() ??
                        '匿名旅人',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: moodConfig.textColor,
                  fontSize: 13,
                ),
              ),
              if (isAiReply && !isTemp) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: moodConfig.primary.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    'AI回复',
                    style: TextStyle(fontSize: 9, color: moodConfig.primary),
                  ),
                ),
              ],
              if (isTemp) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: moodConfig.primary.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '发送中...',
                    style: TextStyle(fontSize: 9, color: moodConfig.primary),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: moodConfig.primary.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.format_quote,
                  size: 12,
                  color: moodConfig.primary.withValues(alpha: 0.4),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    boat['content']?.toString() ?? '',
                    style: const TextStyle(
                      color: AppTheme.textSecondary,
                      height: 1.4,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
