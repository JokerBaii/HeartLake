import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/friend_remarks.dart';

Future<void> editFriendRemark(BuildContext context, String peer) async {
  final remarks = context.read<FriendRemarks>();
  final session = remarks.generation;
  final ready = await remarks.ready(session);
  if (!context.mounted || session != remarks.generation) return;
  if (!ready) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('无法读取备注，请稍后重试')),
    );
    return;
  }
  final initial = remarks[peer] ?? '';
  var draft = initial;
  final value = await showDialog<String>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: const Text('好友备注'),
      content: TextFormField(
        initialValue: initial,
        autofocus: true,
        maxLength: FriendRemarks.maxLength,
        textInputAction: TextInputAction.done,
        decoration: const InputDecoration(
          hintText: '输入备注名',
          helperText: '仅本机当前账号可见，留空恢复原名',
          helperMaxLines: 2,
        ),
        onChanged: (text) => draft = text,
        onFieldSubmitted: (text) => Navigator.pop(dialog, text),
      ),
      actions: [
        if (initial.isNotEmpty)
          TextButton(
              onPressed: () => Navigator.pop(dialog, ''),
              child: const Text('清除')),
        TextButton(
            onPressed: () => Navigator.pop(dialog), child: const Text('取消')),
        FilledButton(
            onPressed: () => Navigator.pop(dialog, draft),
            child: const Text('保存')),
      ],
    ),
  );
  if (value == null ||
      value.trim() == initial ||
      session != remarks.generation) {
    return;
  }
  final saved = await remarks.save(peer, value, session);
  if (!saved && context.mounted && session == remarks.generation) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('备注保存失败，请重试')),
    );
  }
}
