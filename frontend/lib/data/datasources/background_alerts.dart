import 'dart:async';
import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'alert_history.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import '../../utils/app_config.dart';
import '../../utils/storage_util.dart';
import 'websocket_manager.dart';

const _alerts = MethodChannel('heartlake/notifications');

abstract final class BackgroundAlerts {
  static Future<bool> start() async {
    var permission = await FlutterForegroundTask.checkNotificationPermission();
    if (permission != NotificationPermission.granted) {
      permission = await FlutterForegroundTask.requestNotificationPermission();
    }
    if (permission != NotificationPermission.granted) return false;
    if (await FlutterForegroundTask.isRunningService) return true;
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'heartlake_connection',
        channelName: '后台接收状态',
        onlyAlertOnce: true,
      ),
      iosNotificationOptions: const IOSNotificationOptions(),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.repeat(60000),
        allowWakeLock: false,
        stopWithTask: false,
      ),
    );
    final result = await FlutterForegroundTask.startService(
      serviceId: 8124,
      notificationTitle: '心湖 · 后台接收',
      notificationText: '可在消息提醒页关闭',
      callback: startMessageTask,
    );
    return result is ServiceRequestSuccess;
  }

  static Future<bool> stop() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return true;
    try {
      if (await FlutterForegroundTask.isRunningService) {
        final stopped = await FlutterForegroundTask.stopService();
        if (stopped is ServiceRequestFailure) return false;
      }
      await _alerts.invokeMethod<void>('clear');
      return true;
    } on PlatformException catch (error) {
      debugPrint('关闭消息服务失败 ${error.code}');
      return false;
    }
  }
}

@pragma('vm:entry-point')
void startMessageTask() {
  FlutterForegroundTask.setTaskHandler(_MessageTask());
}

class _MessageTask extends TaskHandler {
  final _ws = WebSocketManager.background();
  final _prefs = SharedPreferencesAsync();
  final _http = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 8),
    receiveTimeout: const Duration(seconds: 10),
    followRedirects: false,
  ));
  late AlertHistory _history;
  late String _historyKey;
  bool _needsSync = false;
  bool _syncing = false;
  String? _user;
  String? _token;
  bool _stopped = false;
  bool _checking = false;

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    appConfig.initialize();
    _ws.on('connected', (_) {
      _needsSync = true;
      unawaited(_sync());
    });
    _ws.on('new_notification', _receive);
    await _checkSession();
  }

  Future<void> _notify(String id) async {
    if (_stopped || await FlutterForegroundTask.isAppOnForeground) return;
    if (_user != await StorageUtil.getUserId() || _stopped) return;
    await _alerts.invokeMethod<void>('show', id);
  }

  Future<void> _receive(Map<String, dynamic> event) async {
    final id = (event['notification_id'] ?? event['id'])?.toString() ?? '';
    if (_stopped || !_history.record(id)) return;
    try {
      await _notify(id);
      await _prefs.setStringList(_historyKey, _history.snapshot);
    } on Exception {
      debugPrint('后台消息提醒暂不可用');
    }
  }

  Future<void> _sync() async {
    if (_syncing || _stopped || !_needsSync) return;
    _syncing = true;
    _needsSync = false;
    final token = _token;
    try {
      // 后台只读取通知，不与主引擎并发轮换刷新令牌。
      final response = await _http.get<Map<String, dynamic>>(
        '${appConfig.apiBaseUrl}/notifications',
        queryParameters: {'page': 1, 'page_size': 50},
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
      if (_stopped || _token != token) return;
      final data = response.data?['data'];
      final items = data is Map ? data['notifications'] ?? data['items'] : null;
      if (items is! List) {
        _needsSync = true;
        return;
      }
      final latest =
          _history.reconcile(items.whereType<Map<String, dynamic>>().toList());
      if (latest != null) await _notify(latest);
      await _prefs.setStringList(_historyKey, _history.snapshot);
    } on Exception {
      _needsSync = true;
    } finally {
      _syncing = false;
    }
  }

  Future<void> _checkSession() async {
    if (_checking || _stopped) return;
    _checking = true;
    try {
      final user = await StorageUtil.getUserId();
      final token = await StorageUtil.getToken();
      if (_stopped) return;
      if (user == null || token == null || (_user != null && user != _user)) {
        _ws.disconnect();
        await FlutterForegroundTask.stopService();
        return;
      }
      if (_user == null) {
        final session = await StorageUtil.getSessionId();
        _historyKey = 'heartlake.alerts.$user.${session ?? "local"}';
        _history = AlertHistory(await _prefs.getStringList(_historyKey));
        if (_stopped) return;
      }
      _user = user;
      if (_token != token) _ws.disconnect();
      _token = token;
      if (!_ws.isConnected) {
        await _ws.connect();
      } else if (_needsSync) {
        await _sync();
      }
    } on Exception {
      debugPrint('后台接收将稍后重试');
    } finally {
      _checking = false;
    }
  }

  @override
  void onRepeatEvent(DateTime timestamp) => unawaited(_checkSession());

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {
    _stopped = true;
    _http.close(force: true);
    _ws.dispose();
  }
}
