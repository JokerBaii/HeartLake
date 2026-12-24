import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:heart_lake/data/datasources/notification_service.dart';
import 'package:heart_lake/data/datasources/social_payload_normalizer.dart';
import 'package:heart_lake/data/datasources/websocket_manager.dart';
import 'package:heart_lake/presentation/providers/notification_provider.dart';
import 'package:heart_lake/utils/active_chat.dart';
import 'package:heart_lake/utils/message_time.dart';

class _Socket implements WebSocketClient {
  void Function(Map<String, dynamic>)? receive;
  @override
  void on(String eventType, void Function(Map<String, dynamic>) listener) {
    if (eventType == 'new_notification') receive = listener;
  }

  @override
  void off(String eventType, [void Function(Map<String, dynamic>)? listener]) {
    if (receive == listener) receive = null;
  }
}

class _Api implements NotificationDataSource {
  final page = Completer<Map<String, dynamic>>();
  @override
  Future<Map<String, dynamic>> getNotifications(
          {int page = 1, int pageSize = 20}) =>
      this.page.future;
}

void main() {
  test('时间兼容秒、毫秒和带时区日期，拒绝零值与异常数据', () {
    final date = DateTime.utc(2025, 1, 1);
    for (final raw in [1735689600, '1735689600000', '2025-01-01 08:00:00+08']) {
      expect(parseMessageTime(raw)?.toUtc(), date);
    }
    for (final raw in [
      null,
      0,
      '1970-01-01 08:00:00+08',
      'bad',
      double.nan,
      1e99
    ]) {
      expect(parseMessageTime(raw), isNull);
    }
    final item = normalizeNotificationPayload(
        {'created_at': 0, 'timestamp': 1735689600});
    expect(parseMessageTime(item['created_at'])?.toUtc(), date);
  });
  test('刷新期间新到的私信保留，重放不重复弹窗', () async {
    final socket = _Socket();
    final api = _Api();
    final alerts = <String>[];
    final provider = NotificationProvider(
        notificationService: api, wsManager: socket, onArrival: alerts.add);
    final loading = provider.loadNotifications(refresh: true);
    final event = {
      'type': 'new_notification',
      'notification_type': 'message',
      'notification_id': 'notif_a',
      'unread_count': '1',
      'timestamp': 1735689600
    };
    socket.receive!(event);
    socket.receive!(event);
    api.page
        .complete({'success': true, 'notifications': [], 'unread_count': 0});
    await loading;
    expect(provider.notifications.single['type'], 'message');
    socket.receive!(event);
    expect(alerts, ['notif_a']);
    provider.dispose();
    expect(socket.receive, isNull);
  });
  test('切换账号后旧响应不进入通知中心', () async {
    final api = _Api();
    final provider =
        NotificationProvider(notificationService: api, wsManager: _Socket());
    final loading = provider.loadNotifications(refresh: true);
    provider.clear();
    api.page.complete({
      'success': true,
      'notifications': [
        {'id': 'old'}
      ],
      'unread_count': 1
    });
    await loading;
    expect(provider.notifications, isEmpty);
    provider.dispose();
  });
  test('私信看过即消失：正在聊天不提醒不留痕，进入聊天清除，左滑可清除', () async {
    final socket = _Socket();
    final alerts = <String>[];
    final provider = NotificationProvider(
        notificationService: _Api(), wsManager: socket, onArrival: alerts.add);
    Map<String, dynamic> msg(String id, String peer) => {
          'type': 'new_notification',
          'notification_type': 'message',
          'notification_id': id,
          'target_id': peer,
          'timestamp': 1735689600,
        };
    ActiveChat.friendId = 'u1';
    socket.receive!(msg('n1', 'u1'));
    expect(alerts, isEmpty);
    expect(provider.notifications, isEmpty);
    socket.receive!(msg('n2', 'u2'));
    expect(alerts, ['n2']);
    expect(provider.notifications.length, 1);
    ActiveChat.friendId = null;
    socket.receive!(msg('n3', 'u1'));
    expect(provider.notifications.length, 2);
    provider.dismissMessagesFrom('u1');
    expect(provider.notifications.single['target_id'], 'u2');
    provider.dismiss('n2');
    expect(provider.notifications, isEmpty);
    provider.dispose();
  });
}
