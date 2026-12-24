// 通知列表界面
//
// 展示系统通知和互动消息，支持分页加载和已读标记。

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../utils/app_error.dart';
import '../../data/datasources/stone_service.dart';
import '../../di/service_locator.dart';
import '../../domain/entities/stone.dart';
import '../../utils/app_theme.dart';
import '../../utils/payload_contract.dart';
import '../providers/notification_provider.dart';
import '../widgets/lake_top_dock.dart';
import '../widgets/water_background.dart';
import 'stone_detail_screen.dart';
import 'friend_chat_screen.dart';
import 'friends_screen.dart';

/// 通知列表页面
///
/// 展示用户收到的所有通知（涟漪、纸船、好友请求、系统消息等），
/// 支持按类型分组、标记已读、点击跳转到对应详情页。
class NotificationScreen extends StatefulWidget {
  const NotificationScreen({super.key});

  @override
  State<NotificationScreen> createState() => _NotificationScreenState();
}

class _NotificationScreenState extends State<NotificationScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_loadNotifications());
    });
  }

  void _showProviderError() {
    if (!mounted) return;
    final message = context.read<NotificationProvider>().errorMessage;
    if (message == null || message.isEmpty) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  /// 从 Provider 拉取通知列表
  Future<void> _loadNotifications() async {
    await context.read<NotificationProvider>().loadNotifications(refresh: true);
    _showProviderError();
  }

  /// 将指定通知标记为已读，并更新本地未读计数
  Future<void> _markAsRead(String notificationId) async {
    await context.read<NotificationProvider>().markAsRead(notificationId);
    _showProviderError();
  }

  /// 一键将所有通知标记为已读
  Future<void> _markAllAsRead() async {
    await context.read<NotificationProvider>().markAllAsRead();
    _showProviderError();
  }

  /// 根据通知类型跳转到对应的详情页面（石头详情、好友列表、聊天等）
  Future<void> _navigateToContent(Map<String, dynamic> notification) async {
    final type =
        (notification['type'] ?? notification['notification_type'] ?? '')
            .toString();
    final stoneId = notification['stone_id']?.toString();
    final targetId = (stoneId != null &&
            stoneId.isNotEmpty &&
            const {'ripple', 'boat', 'ai_reply'}.contains(type))
        ? stoneId
        : (notification['target_id'] ?? notification['related_id'])?.toString();
    final targetName =
        notification['target_name'] ?? notification['sender_name'] ?? '用户';

    switch (type) {
      case 'ripple':
      case 'boat':
      case 'ai_reply':
        if (targetId != null) {
          try {
            final result = await sl<StoneService>().getStoneDetail(targetId);
            if (result['success'] == true &&
                result['stone'] != null &&
                mounted) {
              final stone = Stone.fromJson(result['stone']);
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => StoneDetailScreen(stone: stone),
                ),
              );
            } else if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('相关石头已不可用')),
              );
            }
          } catch (error, stackTrace) {
            reportAppError(
              error,
              stackTrace,
              'NotificationScreen._navigateToContent',
            );
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('相关石头数据损坏，暂时无法打开')),
              );
            }
          }
        }
        break;
      case 'friend_request':
      case 'friend_accepted':
      case 'connection':
        Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => const FriendsScreen()),
        );
        break;
      case 'message':
        if (targetId != null) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => FriendChatScreen(
                friendId: targetId,
                friendName: targetName,
              ),
            ),
          );
        }
        break;
    }
  }

  /// 通知类型 -> 矢量图标映射（统一圆角线性图标）
  IconData _getNotificationIcon(String type) {
    switch (type) {
      case 'ripple':
        return Icons.water_drop_rounded;
      case 'boat':
        return Icons.sailing_outlined;
      case 'ai_reply':
        return Icons.auto_awesome_rounded;
      case 'connection':
        return Icons.link_rounded;
      case 'friend_request':
        return Icons.person_add_alt_1_rounded;
      case 'friend_accepted':
        return Icons.how_to_reg_rounded;
      case 'message':
        return Icons.chat_bubble_outline_rounded;
      default:
        return Icons.notifications_none_rounded;
    }
  }

  Widget _buildWaterDivider(bool isDark) {
    return Container(
      height: 1,
      margin: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Colors.transparent,
            (isDark ? const Color(0xFF93C5FD) : AppTheme.primaryColor)
                .withValues(alpha: isDark ? 0.16 : 0.14),
            Colors.transparent,
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyOrErrorState(
    BuildContext context, {
    required bool isDark,
    required double topPadding,
    required double bottomPadding,
    String? errorMessage,
  }) {
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final glassFill = isDark
        ? const Color(0xFF16253D).withValues(alpha: 0.56)
        : Colors.white.withValues(alpha: 0.44);
    final glassBorder = isDark
        ? const Color(0xFFBFDBFE).withValues(alpha: 0.14)
        : Colors.white.withValues(alpha: 0.72);

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(24, topPadding, 24, bottomPadding),
      children: [
        SizedBox(
          height: MediaQuery.of(context).size.height * 0.62,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: glassFill,
                    border: Border.all(color: glassBorder, width: 1),
                  ),
                  child: Icon(
                    errorMessage != null
                        ? Icons.cloud_off_rounded
                        : Icons.notifications_none_rounded,
                    size: 32,
                    color: errorMessage != null
                        ? AppTheme.warningColor
                        : accent.withValues(alpha: 0.85),
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  errorMessage ?? '暂无通知',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: titleColor,
                  ),
                ),
                if (errorMessage == null) ...[
                  const SizedBox(height: 6),
                  Text(
                    '此刻心湖很安静',
                    style: TextStyle(
                      fontSize: 13.5,
                      color: subtitleColor,
                    ),
                  ),
                ] else ...[
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _loadNotifications,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('重试'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildNotificationRow(
    BuildContext context, {
    required Map<String, dynamic> notification,
    required bool isDark,
  }) {
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final isRead = notification['is_read'] == true;
    final type =
        (notification['type'] ?? notification['notification_type'] ?? '')
            .toString();

    final glassFill = isDark
        ? const Color(0xFF16253D).withValues(alpha: isRead ? 0.42 : 0.62)
        : Colors.white.withValues(alpha: isRead ? 0.34 : 0.56);
    final glassBorder = isDark
        ? const Color(0xFFBFDBFE).withValues(alpha: isRead ? 0.10 : 0.22)
        : Colors.white.withValues(alpha: isRead ? 0.56 : 0.82);

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: isRead
            ? null
            : RadialGradient(
                center: const Alignment(-0.85, 0.0),
                radius: 0.95,
                colors: [
                  accent.withValues(alpha: isDark ? 0.14 : 0.10),
                  accent.withValues(alpha: 0.0),
                ],
              ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          splashColor: accent.withValues(alpha: 0.08),
          highlightColor: accent.withValues(alpha: 0.04),
          onTap: () async {
            if (!isRead) {
              final notifId = extractNotificationEntityId(notification);
              if (notifId != null) {
                await _markAsRead(notifId);
              }
            }
            if (mounted) {
              await _navigateToContent(notification);
            }
          },
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 14, 6, 14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: glassFill,
                        border: Border.all(color: glassBorder, width: 1),
                      ),
                      child: Icon(
                        _getNotificationIcon(type),
                        size: 19,
                        color: isRead ? subtitleColor : accent,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            notification['content']?.toString() ?? '',
                            style: TextStyle(
                              fontSize: 14.5,
                              height: 1.48,
                              fontWeight:
                                  isRead ? FontWeight.w400 : FontWeight.w600,
                              color: isRead
                                  ? titleColor.withValues(alpha: 0.84)
                                  : titleColor,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            notification['created_at']?.toString() ?? '',
                            style: TextStyle(
                              fontSize: 12,
                              color: subtitleColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (!isRead)
                      Container(
                        width: 8,
                        height: 8,
                        margin: const EdgeInsets.only(left: 10, top: 6),
                        decoration: BoxDecoration(
                          color: accent,
                          shape: BoxShape.circle,
                        ),
                      ),
                  ],
                ),
              ),
              _buildWaterDivider(isDark),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final mediaPadding = MediaQuery.of(context).padding;
    final topClearance = mediaPadding.top + kLakeTopDockHeight + 12;
    final bottomClearance = mediaPadding.bottom + 24;

    final notificationState = context.watch<NotificationProvider>();
    final notifications = notificationState.notifications;
    final unreadCount = notificationState.unreadCount;
    final isLoading = notificationState.isLoadingNotifications;
    final errorMessage = notificationState.errorMessage;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: LakeTopDock(
        title: '通知',
        showBack: true,
        titleWidget: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '通知',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: titleColor,
                letterSpacing: 1.4,
              ),
            ),
            if (unreadCount > 0) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: AppTheme.errorColor,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  unreadCount > 99 ? '99+' : unreadCount.toString(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ],
        ),
        actions: [
          if (unreadCount > 0)
            LakeDockActionButton(
              icon: Icons.done_all_rounded,
              tooltip: '全部已读',
              onPressed: _markAllAsRead,
            ),
          LakeDockActionButton(
            icon: Icons.refresh_rounded,
            tooltip: '刷新',
            onPressed: _loadNotifications,
          ),
        ],
      ),
      body: Stack(
        children: [
          const Positioned.fill(
            child: WaterBackground(showHorizon: false),
          ),
          RefreshIndicator(
            onRefresh: _loadNotifications,
            edgeOffset: mediaPadding.top + kLakeTopDockHeight,
            color: accent,
            backgroundColor: isDark ? AppTheme.nightSurface : Colors.white,
            child: isLoading && notifications.isEmpty
                ? Center(
                    child: Padding(
                      padding: EdgeInsets.only(top: topClearance * 0.5),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircularProgressIndicator(
                            strokeWidth: 2.4,
                            color: accent,
                          ),
                          const SizedBox(height: 14),
                          Text(
                            '正在收集湖面的回响...',
                            style: TextStyle(
                              fontSize: 13.5,
                              color: subtitleColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : notifications.isEmpty
                    ? _buildEmptyOrErrorState(
                        context,
                        isDark: isDark,
                        topPadding: topClearance,
                        bottomPadding: bottomClearance,
                        errorMessage: errorMessage,
                      )
                    : ListView.builder(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: EdgeInsets.fromLTRB(
                          16,
                          topClearance,
                          16,
                          bottomClearance,
                        ),
                        itemCount: notifications.length +
                            (errorMessage != null ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (errorMessage != null && index == 0) {
                            return Container(
                              margin: const EdgeInsets.only(bottom: 12),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 11,
                              ),
                              decoration: BoxDecoration(
                                color: AppTheme.warningColor.withValues(
                                  alpha: isDark ? 0.18 : 0.12,
                                ),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: AppTheme.warningColor
                                      .withValues(alpha: 0.32),
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.warning_amber_rounded,
                                    color: AppTheme.warningColor,
                                    size: 19,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      '$errorMessage 当前展示的是最近一次成功加载的通知。',
                                      style: TextStyle(
                                        color: titleColor,
                                        fontSize: 13,
                                        height: 1.45,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }
                          final notification = notifications[
                              errorMessage != null ? index - 1 : index];
                          return _buildNotificationRow(
                            context,
                            notification: notification,
                            isDark: isDark,
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
