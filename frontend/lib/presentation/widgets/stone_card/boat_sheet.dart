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
        _message('纸船已成功漂出~', AppTheme.successColor);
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
    final colorScheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final accent = widget.moodConfig.adaptiveAccentColor(brightness);

    return Container(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(
          top: BorderSide(color: AppTheme.adaptiveBorderColor(context)),
        ),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: widget.moodConfig.adaptiveTintColor(brightness),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.sailing_outlined, color: accent, size: 18),
                ),
                const SizedBox(width: 10),
                Text(
                  '放一只纸船',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: colorScheme.onSurface,
                      ),
                ),
                const Spacer(),
                if (!loading && boats.isNotEmpty)
                  Text(
                    '${boats.length} 条回应',
                    style: TextStyle(
                      fontSize: 12,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            if (loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
              )
            else if (errorMessage != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  errorMessage!,
                  style: TextStyle(color: colorScheme.error),
                ),
              )
            else if (boats.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  '还没有纸船，做第一个温柔回应的人吧～',
                  style: TextStyle(
                    color: colorScheme.onSurfaceVariant,
                    fontSize: 13.5,
                  ),
                ),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 220),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: boats.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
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
                  borderRadius: BorderRadius.circular(14),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(
                    color: colorScheme.primary,
                    width: 1.6,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: sendingBoat ? null : _send,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: sendingBoat
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            colorScheme.onPrimary,
                          ),
                        ),
                      )
                    : const Text('放出纸船', style: TextStyle(fontSize: 15)),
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
    final colorScheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final accent = moodConfig.adaptiveAccentColor(brightness);
    final author = boat['author'] ?? {};
    final isTemp = boat['_isTemp'] == true;
    final isAiReply = boat['is_ai_reply'] == true;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: moodConfig.primary.withValues(alpha: 0.22),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 11,
                backgroundColor: moodConfig.adaptiveTintColor(brightness),
                child: Icon(
                  isTemp
                      ? Icons.hourglass_empty
                      : isAiReply
                          ? Icons.auto_awesome
                          : Icons.person_outline,
                  size: 12,
                  color: accent,
                ),
              ),
              const SizedBox(width: 7),
              Text(
                isAiReply
                    ? '湖神'
                    : author['nickname']?.toString() ??
                        boat['sender_name']?.toString() ??
                        '匿名旅人',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: colorScheme.onSurface,
                  fontSize: 13,
                ),
              ),
              if (isAiReply && !isTemp) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: moodConfig.adaptiveTintColor(brightness),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    'AI回复',
                    style: TextStyle(
                      fontSize: 10,
                      color: accent,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
              if (isTemp) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: moodConfig.adaptiveTintColor(brightness),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '发送中...',
                    style: TextStyle(fontSize: 10, color: accent),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Text(
            boat['content']?.toString() ?? '',
            style: TextStyle(
              color: colorScheme.onSurfaceVariant,
              height: 1.5,
              fontSize: 13.5,
            ),
          ),
        ],
      ),
    );
  }
}
