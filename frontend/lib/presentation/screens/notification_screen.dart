// 消息提醒界面（宋韵宣纸水墨 · 分类筛选 · 柔和未读朱砂印）

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../data/datasources/stone_service.dart';
import '../../di/service_locator.dart';
import '../../domain/entities/stone.dart';
import '../../utils/app_error.dart';
import '../../utils/app_theme.dart';
import '../../utils/payload_contract.dart';
import '../providers/notification_provider.dart';
import '../providers/theme_provider.dart';
import '../widgets/lake_top_dock.dart';
import '../widgets/water_background.dart';
import 'friend_chat_screen.dart';
import 'friends_screen.dart';
import 'stone_detail_screen.dart';

/// 消息提醒页面
///
/// 展示收到的涟漪、纸船、好友互动与湖神回响：
/// - 顶部四段宣纸分类切换（全部 / 涟漪 / 纸船 / 好友）
/// - 一键全部已读与逐条点击直达对应详情
/// - 友好中文相对时间展示，告别原始时间戳与开发提示文案
class NotificationScreen extends StatefulWidget {
  const NotificationScreen({super.key});

  @override
  State<NotificationScreen> createState() => _NotificationScreenState();
}

class _NotificationScreenState extends State<NotificationScreen> {
  int _selectedCategory = 0;

  static const _categories = [
    (label: '全部', types: <String>{}),
    (label: '涟漪', types: {'ripple'}),
    (label: '纸船', types: {'boat', 'ai_reply'}),
    (
      label: '好友',
      types: {'friend_request', 'friend_accepted', 'connection', 'message'}
    ),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_loadNotifications());
    });
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _loadNotifications() async {
    await context.read<NotificationProvider>().loadNotifications(refresh: true);
  }

  Future<void> _markAsRead(String notificationId) async {
    await context.read<NotificationProvider>().markAsRead(notificationId);
  }

  Future<void> _markAllAsRead() async {
    HapticFeedback.lightImpact();
    await context.read<NotificationProvider>().markAllAsRead();
    if (mounted) {
      _showMessage('已全部标记为已读');
    }
  }

  String _extractType(Map<String, dynamic> notification) {
    return (notification['type'] ?? notification['notification_type'] ?? '')
        .toString()
        .trim()
        .toLowerCase();
  }

  String _typeLabel(String type) {
    switch (type) {
      case 'ripple':
        return '涟漪';
      case 'boat':
        return '纸船';
      case 'ai_reply':
        return '湖神回响';
      case 'connection':
      case 'friend_request':
      case 'friend_accepted':
        return '湖畔相遇';
      case 'message':
        return '私信';
      default:
        return '心湖提醒';
    }
  }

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

  Color _typeAccent(String type, bool isDark) {
    switch (type) {
      case 'ripple':
        return isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
      case 'boat':
        return isDark ? const Color(0xFFE0B46C) : const Color(0xFFB57B35);
      case 'ai_reply':
        return isDark ? const Color(0xFF9EA0DB) : const Color(0xFF635F9E);
      case 'message':
      case 'friend_request':
      case 'friend_accepted':
      case 'connection':
        return isDark ? const Color(0xFF7EC5A4) : AppTheme.successColor;
      default:
        return isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    }
  }

  String _formatFriendlyTime(dynamic raw) {
    final text = raw?.toString().trim() ?? '';
    if (text.isEmpty) return '';
    final parsed = DateTime.tryParse(text);
    if (parsed == null) return text;
    final local = parsed.toLocal();
    final now = DateTime.now();
    final diff = now.difference(local);
    if (diff.inSeconds < 60) return '刚刚';
    if (diff.inMinutes < 60) return '${diff.inMinutes}分钟前';
    if (diff.inHours < 24 && local.day == now.day) {
      final hh = local.hour.toString().padLeft(2, '0');
      final mm = local.minute.toString().padLeft(2, '0');
      return '今天 $hh:$mm';
    }
    if (diff.inHours < 48) return '昨天';
    if (local.year == now.year) {
      return '${local.month}月${local.day}日';
    }
    return '${local.year}年${local.month}月${local.day}日';
  }

  Future<void> _navigateToContent(Map<String, dynamic> notification) async {
    final type = _extractType(notification);
    final stoneId = notification['stone_id']?.toString();
    final targetId = (stoneId != null &&
            stoneId.isNotEmpty &&
            const {'ripple', 'boat', 'ai_reply'}.contains(type))
        ? stoneId
        : (notification['target_id'] ?? notification['related_id'])?.toString();
    final targetName =
        notification['target_name'] ?? notification['sender_name'] ?? '湖畔旅人';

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
              _showMessage('这颗心石已随波远去');
            }
          } catch (error, stackTrace) {
            reportAppError(
              error,
              stackTrace,
              'NotificationScreen._navigateToContent',
            );
            _showMessage('暂时无法打开这颗心石，请稍后再试');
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
                friendName: targetName.toString(),
              ),
            ),
          );
        }
        break;
    }
  }

  List<Map<String, dynamic>> _filterNotifications(
    List<Map<String, dynamic>> all,
  ) {
    final selectedTypes = _categories[_selectedCategory].types;
    if (selectedTypes.isEmpty) return all;
    return all.where((item) => selectedTypes.contains(_extractType(item))).toList();
  }

  Widget _buildCategoryBar(
    BuildContext context, {
    required bool isDark,
    required Color accent,
    required Color subtitleColor,
  }) {
    final bg = isDark
        ? const Color(0xFF0E1D33).withValues(alpha: 0.58)
        : const Color(0xFFFAFBFD).withValues(alpha: 0.66);
    final border = isDark
        ? const Color(0xFFA8CCF0).withValues(alpha: 0.16)
        : Colors.white.withValues(alpha: 0.58);

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border, width: 0.85),
      ),
      child: Row(
        children: List.generate(_categories.length, (index) {
          final selected = _selectedCategory == index;
          return Expanded(
            child: GestureDetector(
              onTap: () {
                if (_selectedCategory != index) {
                  HapticFeedback.selectionClick();
                  setState(() => _selectedCategory = index);
                }
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected ? accent : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _categories[index].label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: selected
                        ? (isDark ? const Color(0xFF0A1525) : Colors.white)
                        : subtitleColor,
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildEmptyOrErrorState(
    BuildContext context, {
    required bool isDark,
    String? errorMessage,
  }) {
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final cardBg = isDark
        ? const Color(0xFF0E1D33).withValues(alpha: 0.58)
        : const Color(0xFFFAFBFD).withValues(alpha: 0.68);
    final borderColor = isDark
        ? const Color(0xFFA8CCF0).withValues(alpha: 0.16)
        : Colors.white.withValues(alpha: 0.58);

    return Container(
      margin: const EdgeInsets.only(top: 44),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: borderColor, width: 0.85),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: accent.withValues(alpha: isDark ? 0.16 : 0.10),
            ),
            child: Icon(
              errorMessage != null
                  ? Icons.cloud_off_rounded
                  : Icons.notifications_none_rounded,
              size: 26,
              color: errorMessage != null ? AppTheme.warningColor : accent,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            errorMessage != null ? '暂时未能获取消息' : '湖面一片宁静',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: titleColor,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            errorMessage != null
                ? '稍后再试，或下拉刷新看看'
                : (_selectedCategory == 0
                    ? '有新的涟漪、纸船或好友消息时，会轻声提醒你'
                    : '这一分类下暂时还没有新消息'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              height: 1.5,
              color: subtitleColor,
            ),
          ),
          if (errorMessage != null) ...[
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _loadNotifications,
              icon: const Icon(Icons.refresh_rounded, size: 17),
              label: const Text('重新加载'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildNotificationTile(
    BuildContext context, {
    required Map<String, dynamic> notification,
    required bool isDark,
  }) {
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final isRead = notification['is_read'] == true;
    final type = _extractType(notification);
    final itemAccent = _typeAccent(type, isDark);
    final timeText = _formatFriendlyTime(notification['created_at']);

    return Material(
      color: isRead
          ? Colors.transparent
          : itemAccent.withValues(alpha: isDark ? 0.08 : 0.05),
      child: InkWell(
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
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 左侧矿彩圆章图标
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: itemAccent.withValues(
                        alpha: isRead
                            ? (isDark ? 0.10 : 0.08)
                            : (isDark ? 0.20 : 0.14),
                      ),
                    ),
                    child: Icon(
                      _getNotificationIcon(type),
                      size: 19,
                      color: isRead
                          ? itemAccent.withValues(alpha: 0.72)
                          : itemAccent,
                    ),
                  ),
                  if (!isRead)
                    Positioned(
                      top: -1,
                      right: -1,
                      child: Container(
                        width: 9,
                        height: 9,
                        decoration: BoxDecoration(
                          color: AppTheme.sealVermilion,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isDark
                                ? const Color(0xFF132238)
                                : const Color(0xFFFAFBFD),
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: itemAccent.withValues(
                                alpha: isDark ? 0.16 : 0.10),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            _typeLabel(type),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: itemAccent,
                            ),
                          ),
                        ),
                        const Spacer(),
                        if (timeText.isNotEmpty)
                          Text(
                            timeText,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: subtitleColor.withValues(alpha: 0.85),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 7),
                    Text(
                      notification['content']?.toString() ?? '',
                      style: TextStyle(
                        fontSize: 14.5,
                        height: 1.5,
                        fontWeight: isRead ? FontWeight.w400 : FontWeight.w600,
                        color: isRead
                            ? titleColor.withValues(alpha: 0.80)
                            : titleColor,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: subtitleColor.withValues(alpha: 0.55),
                ),
              ),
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
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final mediaPadding = MediaQuery.of(context).padding;
    final topClearance = mediaPadding.top + kLakeTopDockHeight + 14;
    final bottomClearance = mediaPadding.bottom + 28;

    final notificationState = context.watch<NotificationProvider>();
    final allNotifications = notificationState.notifications;
    final filtered = _filterNotifications(allNotifications);
    final unreadCount = notificationState.unreadCount;
    final isLoading = notificationState.isLoadingNotifications;
    final errorMessage = notificationState.errorMessage;

    final sheetBg = isDark
        ? const Color(0xFF0E1D33).withValues(alpha: 0.58)
        : const Color(0xFFFAFBFD).withValues(alpha: 0.68);
    final sheetBorder = isDark
        ? const Color(0xFFA8CCF0).withValues(alpha: 0.16)
        : Colors.white.withValues(alpha: 0.58);
    final dividerColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFF2B5B8A).withValues(alpha: 0.10);

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: LakeTopDock(
        title: '消息提醒',
        showBack: true,
        actions: [
          if (unreadCount > 0)
            LakeDockActionButton(
              icon: Icons.done_all_rounded,
              tooltip: '全部已读',
              iconColor: accent,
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
            child: WaterBackground(
              showHorizon: true,
              horizonRatio: 0.17,
              scene: LakeBackdropStyle.songyan,
            ),
          ),
          RefreshIndicator(
            onRefresh: _loadNotifications,
            edgeOffset: mediaPadding.top + kLakeTopDockHeight,
            color: accent,
            backgroundColor: isDark ? AppTheme.nightSurface : Colors.white,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              padding: EdgeInsets.fromLTRB(
                20,
                topClearance,
                20,
                bottomClearance,
              ),
              children: [
                _buildCategoryBar(
                  context,
                  isDark: isDark,
                  accent: accent,
                  subtitleColor: subtitleColor,
                ),
                const SizedBox(height: 14),
                if (unreadCount > 0)
                  Padding(
                    padding: const EdgeInsets.only(left: 4, bottom: 10),
                    child: Row(
                      children: [
                        Container(
                          width: 6.5,
                          height: 6.5,
                          decoration: const BoxDecoration(
                            color: AppTheme.sealVermilion,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 7),
                        Text(
                          '有 $unreadCount 条未读回响',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.adaptiveTitleColor(context)
                                .withValues(alpha: 0.84),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (isLoading && allNotifications.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 100),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: accent,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            '正在轻拾湖面回响…',
                            style: TextStyle(
                              fontSize: 13,
                              color: subtitleColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else if (filtered.isEmpty)
                  _buildEmptyOrErrorState(
                    context,
                    isDark: isDark,
                    errorMessage: allNotifications.isEmpty ? errorMessage : null,
                  )
                else
                  Container(
                    decoration: BoxDecoration(
                      color: sheetBg,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: sheetBorder, width: 0.85),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        for (var i = 0; i < filtered.length; i++) ...[
                          _buildNotificationTile(
                            context,
                            notification: filtered[i],
                            isDark: isDark,
                          ),
                          if (i < filtered.length - 1)
                            Divider(
                              height: 1,
                              thickness: 0.6,
                              indent: 69,
                              endIndent: 16,
                              color: dividerColor,
                            ),
                        ],
                      ],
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
