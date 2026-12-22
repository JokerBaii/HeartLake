// 通知状态管理
//
// 管理未读计数、通知列表分页加载，并通过 WebSocket 监听
// 统一的 `new_notification` 事件更新角标。
// 依赖 [NotificationDataSource] 完成后端交互，依赖 [WebSocketClient] 接收推送。

import 'dart:async';

import 'package:flutter/foundation.dart';
import '../../utils/app_error.dart';
import '../../data/datasources/notification_service.dart';
import '../../data/datasources/social_payload_normalizer.dart';
import '../../data/datasources/websocket_manager.dart';
import '../../di/service_locator.dart';
import '../../utils/payload_contract.dart';

/// 通知中心状态管理器
///
/// 维护未读计数和通知列表两部分状态。
/// 通过 WebSocket 监听统一的 `new_notification` 事件实时递增未读数。
/// 未读计数有节流保护，[refreshInterval] 秒内不会重复请求后端。
class NotificationProvider with ChangeNotifier {
  final NotificationDataSource _notificationService;
  final WebSocketClient _wsManager;
  int _unreadCount = 0;
  bool _isLoading = false;

  /// 上次拉取未读数的时间，用于节流
  DateTime? _lastUpdate;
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

  /// 未读数拉取的最小间隔（秒），防止频繁请求
  static const int refreshInterval = 30;

  int get unreadCount => _unreadCount;
  bool get isLoading => _isLoading;
  bool get hasUnread => _unreadCount > 0;
  List<Map<String, dynamic>> get notifications =>
      List.unmodifiable(_notifications);
  bool get isLoadingNotifications => _isLoadingNotifications;
  bool get hasMore => _hasMore;
  String? get errorMessage => _errorMessage;

  NotificationProvider({
    NotificationDataSource? notificationService,
    WebSocketClient? wsManager,
  })  : _notificationService = notificationService ?? sl<NotificationService>(),
        _wsManager = wsManager ?? WebSocketManager() {
    _setupWebSocketListener();
  }

  /// 注册 WebSocket 事件监听器
  void _setupWebSocketListener() {
    if (_wsListenerRegistered) return;
    _onNewNotification = (data) {
      final mergedPayload = _normalizeRealtimeNotificationPayload(data);
      final notificationId = _notificationIdOf(mergedPayload);
      final authoritativeUnread = mergedPayload['unread_count'] as int?;

      if (notificationId != null &&
          _upsertNotification(mergedPayload, insertAtHead: true)) {
        _unreadCount = authoritativeUnread ?? (_unreadCount + 1);
      } else if (authoritativeUnread != null) {
        _unreadCount = authoritativeUnread;
      } else {
        unawaited(forceRefreshUnreadCount());
      }
      _errorMessage = null;
      notifyListeners();
    };
    _wsManager.on('new_notification', _onNewNotification);
    _wsListenerRegistered = true;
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
    final wasUnread = existingIndex != null &&
        _notifications[existingIndex]['is_read'] != true;
    final shouldCountUnread = normalized['is_read'] != true;
    if (existingIndex != null) {
      _notifications[existingIndex] = {
        ..._notifications[existingIndex],
        ...normalized,
      };
    } else if (insertAtHead) {
      _notifications.insert(0, normalized);
    } else {
      _notifications.add(normalized);
    }

    if (rebuildIndex) {
      _rebuildNotificationIndex();
    }
    return shouldCountUnread && !wasUnread;
  }

  bool _markNotificationReadLocal(String notificationId) {
    final index = _notificationIndexById[notificationId];
    if (index == null) return false;
    if (_notifications[index]['is_read'] == true) return false;
    _notifications[index] = {
      ..._notifications[index],
      'is_read': true,
    };
    return true;
  }

  /// 释放资源，移除 WebSocket 监听器
  @override
  void dispose() {
    // 精确移除监听器，防止内存泄漏
    if (_wsListenerRegistered) {
      _wsManager.off('new_notification', _onNewNotification);
    }
    super.dispose();
  }

  /// 加载未读通知数量（有节流保护，[refreshInterval] 秒内不重复请求）
  Future<void> loadUnreadCount() async {
    if (_lastUpdate != null &&
        DateTime.now().difference(_lastUpdate!).inSeconds < refreshInterval) {
      return;
    }

    _isLoading = true;
    notifyListeners();

    try {
      final result = await _notificationService.getUnreadCount();
      if (result['success'] == true) {
        _unreadCount = result['unread_count'] ?? 0;
        _lastUpdate = DateTime.now();
        _errorMessage = null;
      } else {
        final message = result['message']?.toString() ?? '加载未读数量失败';
        reportAppError(
          StateError(message),
          StackTrace.current,
          'NotificationProvider.loadUnreadCount',
        );
        _errorMessage = message;
      }
    } catch (error, stackTrace) {
      reportAppError(
        error,
        stackTrace,
        'NotificationProvider.loadUnreadCount',
      );
      _errorMessage = '加载未读数量失败，请稍后重试';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// 标记单个通知为已读，同时同步本地列表状态
  ///
  /// 先乐观递减本地未读数，再以服务端返回的实际未读数为准。
  Future<void> markAsRead(String notificationId) async {
    try {
      final result = await _notificationService.markAsRead(notificationId);
      if (result['success'] == true) {
        _markNotificationReadLocal(notificationId);
        if (result['unread_count'] != null) {
          _unreadCount = result['unread_count'] as int;
        } else {
          await forceRefreshUnreadCount();
        }
        _errorMessage = null;
        notifyListeners();
      } else {
        final message = result['message']?.toString() ?? '标记通知已读失败';
        reportAppError(
          StateError(message),
          StackTrace.current,
          'NotificationProvider.markAsRead',
        );
        _errorMessage = message;
        notifyListeners();
      }
    } catch (error, stackTrace) {
      reportAppError(
        error,
        stackTrace,
        'NotificationProvider.markAsRead',
      );
      _errorMessage = '标记通知已读失败，请稍后重试';
      notifyListeners();
    }
  }

  /// 标记所有通知为已读，批量更新本地列表状态
  Future<void> markAllAsRead() async {
    try {
      final result = await _notificationService.markAllAsRead();
      if (result['success'] == true) {
        _unreadCount = 0;
        // 同步列表中所有通知的已读状态
        for (int i = 0; i < _notifications.length; i++) {
          if (_notifications[i]['is_read'] != true) {
            _notifications[i] = {..._notifications[i], 'is_read': true};
          }
        }
        _errorMessage = null;
        notifyListeners();
      } else {
        final message = result['message']?.toString() ?? '标记所有通知已读失败';
        reportAppError(
          StateError(message),
          StackTrace.current,
          'NotificationProvider.markAllAsRead',
        );
        _errorMessage = message;
        notifyListeners();
      }
    } catch (error, stackTrace) {
      reportAppError(
        error,
        stackTrace,
        'NotificationProvider.markAllAsRead',
      );
      _errorMessage = '标记所有通知已读失败，请稍后重试';
      notifyListeners();
    }
  }

  /// 未读数 +1（WebSocket 推送时调用）
  void incrementUnread() {
    _unreadCount++;
    notifyListeners();
  }

  /// 未读数 -1
  void decrementUnread() {
    if (_unreadCount > 0) {
      _unreadCount--;
      notifyListeners();
    }
  }

  /// 直接设置未读数（服务端返回精确值时使用）
  void setUnreadCount(int count) {
    if (_unreadCount != count) {
      _unreadCount = count;
      notifyListeners();
    }
  }

  /// 强制刷新未读数（忽略节流间隔）
  Future<void> forceRefreshUnreadCount() async {
    _lastUpdate = null;
    await loadUnreadCount();
  }

  /// 加载通知列表（支持分页和下拉刷新）
  ///
  /// [refresh] 为 true 时重置分页状态从第一页开始加载。
  Future<void> loadNotifications({bool refresh = false}) async {
    if (_isLoadingNotifications) return;
    final page = refresh ? 1 : _currentPage;
    if (!refresh && !_hasMore) return;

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
      if (result['success'] == true) {
        final items = result['notifications'] as List? ?? const [];
        final newItems = items
            .whereType<Map>()
            .map((item) =>
                Map<String, dynamic>.from(item.cast<String, dynamic>()))
            .toList();
        if (refresh) {
          _notifications = [];
          _notificationIndexById.clear();
          _hasMore = true;
        }
        var merged = false;
        for (final item in newItems) {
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
        // 同步未读数
        if (result['unread_count'] != null) {
          _unreadCount = result['unread_count'] as int;
        }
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
      reportAppError(
        error,
        stackTrace,
        'NotificationProvider.loadNotifications',
      );
      _errorMessage = '加载通知列表失败，请稍后重试';
    } finally {
      _isLoadingNotifications = false;
      notifyListeners();
    }
  }

  /// 清空所有通知状态（退出登录时调用）
  void clear() {
    _unreadCount = 0;
    _lastUpdate = null;
    _notifications = [];
    _notificationIndexById.clear();
    _currentPage = 1;
    _hasMore = true;
    _isLoadingNotifications = false;
    _errorMessage = null;
    notifyListeners();
  }
}
