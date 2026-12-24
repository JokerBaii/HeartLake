import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../utils/active_chat.dart';
import '../../utils/app_error.dart';
import '../../data/datasources/notification_service.dart';
import '../../data/datasources/social_payload_normalizer.dart';
import '../../data/datasources/websocket_manager.dart';
import '../../di/service_locator.dart';
import '../../utils/payload_contract.dart';

class NotificationProvider with ChangeNotifier {
  final NotificationDataSource _notificationService;
  final WebSocketClient _wsManager;
  final ValueChanged<String>? onArrival;
  int _revision = 0;
  int _session = 0;
  bool _wsListenerRegistered = false;

  // 通知列表管理
  List<Map<String, dynamic>> _notifications = [];
  final Map<String, int> _notificationIndexById = {};
  bool _isLoadingNotifications = false;
  bool _hasMore = true;
  int _currentPage = 1;
  String? _errorMessage;
  static const int _pageSize = 20;

  // WebSocket 监听器引用，dispose 时精确移除防止内存泄漏
  late final void Function(Map<String, dynamic>) _onNewNotification;

  // 已看过/已清除的提醒，本机持久化，刷新后不再出现
  static const _dismissedKey = 'dismissed_notification_ids';
  final Set<String> _dismissed = <String>{};

  List<Map<String, dynamic>> get notifications => List.unmodifiable(
        _notifications.where((n) {
          final id = _notificationIdOf(n);
          return id == null || !_dismissed.contains(id);
        }),
      );

  String? _messagePeer(Map<String, dynamic> n) {
    final type = (n['type'] ?? n['notification_type'] ?? '').toString();
    if (type != 'message') return null;
    final peer = n['target_id'] ?? n['related_id'] ?? n['sender_id'];
    final text = peer?.toString();
    return (text == null || text.isEmpty) ? null : text;
  }

  Future<void> _loadDismissed() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _dismissed.addAll(prefs.getStringList(_dismissedKey) ?? const []);
      notifyListeners();
    } catch (_) {
      // 本地存储不可用时仅本次会话生效
    }
  }

  Future<void> _persistDismissed() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = _dismissed.toList();
      final trimmed =
          list.length > 500 ? list.sublist(list.length - 500) : list;
      await prefs.setStringList(_dismissedKey, trimmed);
    } catch (_) {}
  }

  /// 清除单条提醒（看过即消失）
  void dismiss(String id) {
    if (_dismissed.add(id)) {
      notifyListeners();
      unawaited(_persistDismissed());
    }
  }

  /// 打开与某位好友的聊天后，清除来自 TA 的私信提醒
  void dismissMessagesFrom(String friendId) {
    var changed = false;
    for (final n in _notifications) {
      final id = _notificationIdOf(n);
      if (id != null && _messagePeer(n) == friendId && _dismissed.add(id)) {
        changed = true;
      }
    }
    if (changed) {
      notifyListeners();
      unawaited(_persistDismissed());
    }
  }
  bool get isLoadingNotifications => _isLoadingNotifications;
  bool get hasMore => _hasMore;
  String? get errorMessage => _errorMessage;

  NotificationProvider({
    this.onArrival,
    NotificationDataSource? notificationService,
    WebSocketClient? wsManager,
  })  : _notificationService = notificationService ?? sl<NotificationService>(),
        _wsManager = wsManager ?? WebSocketManager() {
    _setupWebSocketListener();
    unawaited(_loadDismissed());
  }

  /// 注册 WebSocket 事件监听器
  void _setupWebSocketListener() {
    if (_wsListenerRegistered) return;
    _onNewNotification = (data) {
      final mergedPayload = _normalizeRealtimeNotificationPayload(data);
      final notificationId = _notificationIdOf(mergedPayload);
      if (notificationId != null &&
          _notificationIndexById.containsKey(notificationId)) {
        return;
      }
      _revision++;
      final fresh = notificationId != null &&
          _upsertNotification(mergedPayload, insertAtHead: true);
      if (fresh) {
        // 正在和发信人聊天：消息已实时显示在对话里，无需提醒也不留痕
        final peer = _messagePeer(mergedPayload);
        if (peer != null && peer == ActiveChat.friendId) {
          _dismissed.add(notificationId);
          unawaited(_persistDismissed());
        } else {
          onArrival?.call(notificationId);
        }
      }
      _errorMessage = null;
      notifyListeners();
    };
    _wsManager.on('new_notification', _onNewNotification);
    _wsManager.on('reconnected', _onReconnect);
    _wsListenerRegistered = true;
  }

  void _onReconnect(Map<String, dynamic> _) {
    if (_currentPage > 1 || _notifications.isNotEmpty) {
      unawaited(loadNotifications(refresh: true));
    }
  }

  Map<String, dynamic> _normalizeRealtimeNotificationPayload(
    Map<String, dynamic> payload,
  ) {
    return normalizeNotificationPayload(payload);
  }

  void _rebuildNotificationIndex() {
    _notificationIndexById.clear();
    for (var i = 0; i < _notifications.length; i++) {
      final notificationId = _notificationIdOf(_notifications[i]);
      if (notificationId != null) {
        _notificationIndexById[notificationId] = i;
      }
    }
  }

  String? _notificationIdOf(Map<String, dynamic> notification) {
    return extractNotificationEntityId(notification);
  }

  bool _upsertNotification(
    Map<String, dynamic> notification, {
    bool insertAtHead = false,
    bool rebuildIndex = true,
  }) {
    final normalized = normalizeNotificationPayload(notification);
    final notificationId = _notificationIdOf(normalized);
    if (notificationId != null) {
      normalized['notification_id'] = notificationId;
      normalized['id'] = notificationId;
    }

    final existingIndex =
        notificationId == null ? null : _notificationIndexById[notificationId];
    if (existingIndex != null) {
      _notifications[existingIndex] = {
        ..._notifications[existingIndex],
        ...normalized,
      };
    } else if (insertAtHead) {
      _notifications.insert(0, normalized);
    } else {
      if (notificationId != null) {
        _notificationIndexById[notificationId] = _notifications.length;
      }
      _notifications.add(normalized);
    }

    if (rebuildIndex) {
      _rebuildNotificationIndex();
    }
    return existingIndex == null;
  }

  /// 释放资源，移除 WebSocket 监听器
  @override
  void dispose() {
    _session++;
    // 精确移除监听器，防止内存泄漏
    if (_wsListenerRegistered) {
      _wsManager.off('new_notification', _onNewNotification);
      _wsManager.off('reconnected', _onReconnect);
    }
    super.dispose();
  }

  Future<void> loadNotifications({bool refresh = false}) async {
    if (_isLoadingNotifications) return;
    final page = refresh ? 1 : _currentPage;
    if (!refresh && !_hasMore) return;

    final session = _session;
    final revision = _revision;
    final existingIds = _notificationIndexById.keys.toSet();
    _isLoadingNotifications = true;
    if (refresh) {
      _errorMessage = null;
    }
    notifyListeners();

    try {
      final result = await _notificationService.getNotifications(
        page: page,
        pageSize: _pageSize,
      );
      if (session != _session) return;
      if (result['success'] == true) {
        final items = result['notifications'] as List? ?? const [];
        final newItems = items
            .whereType<Map>()
            .map((item) =>
                Map<String, dynamic>.from(item.cast<String, dynamic>()))
            .toList();
        if (refresh) {
          _notifications = _notifications
              .where((item) => !existingIds.contains(_notificationIdOf(item)))
              .toList();
          _rebuildNotificationIndex();
          _hasMore = true;
        }
        var merged = false;
        for (final item in newItems) {
          if (revision != _revision &&
              _notificationIndexById.containsKey(_notificationIdOf(item))) {
            continue;
          }
          merged = _upsertNotification(item, rebuildIndex: false) || merged;
        }
        if (refresh || merged || newItems.isNotEmpty) {
          _rebuildNotificationIndex();
        }
        final explicitHasMore = result['has_more'] ?? result['hasMore'];
        if (explicitHasMore is bool) {
          _hasMore = explicitHasMore;
        } else {
          _hasMore = newItems.length >= _pageSize;
        }
        _currentPage = page + 1;
        _errorMessage = null;
      } else {
        final message = result['message']?.toString() ?? '加载通知列表失败';
        reportAppError(
          StateError(message),
          StackTrace.current,
          'NotificationProvider.loadNotifications',
        );
        _errorMessage = message;
      }
    } catch (error, stackTrace) {
      if (session != _session) return;
      reportAppError(
        error,
        stackTrace,
        'NotificationProvider.loadNotifications',
      );
      _errorMessage = '加载通知列表失败，请稍后重试';
    } finally {
      if (session == _session) {
        _isLoadingNotifications = false;
        notifyListeners();
      }
    }
  }

  /// 清空所有通知状态（退出登录时调用）
  void clear() {
    _session++;
    _notifications = [];
    _notificationIndexById.clear();
    _currentPage = 1;
    _hasMore = true;
    _isLoadingNotifications = false;
    _errorMessage = null;
    notifyListeners();
  }
}
