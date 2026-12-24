// 好友列表界面
//
// 展示正式好友和待处理好友请求列表。

import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../utils/app_error.dart';
import '../../utils/app_theme.dart';
import '../../utils/chat_media_codec.dart';
import '../../utils/payload_contract.dart';
import '../providers/friend_provider.dart';
import '../widgets/water_background.dart';
import '../widgets/lake_top_dock.dart';
import 'temp_friends_screen.dart';
import 'friend_chat_screen.dart';
import 'user_detail_screen.dart';

/// 好友列表页面
///
/// 展示当前用户的所有永久好友，支持：
/// - 下拉刷新好友列表
/// - WebSocket 实时监听好友变动（添加/删除）自动刷新
/// - 点击好友进入聊天、查看详情、复制ID、删除好友
/// - 互动联系人入口
/// - 列表项交错淡入动画 + 漂浮小船装饰动画
class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key});

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

/// 好友列表页面的状态管理
///
/// 复用 [FriendProvider] 作为单一状态源，避免页面再维护第二套好友状态。
/// 维护两个动画控制器：列表交错淡入动画和漂浮小船装饰动画。
class _FriendsScreenState extends State<FriendsScreen>
    with SingleTickerProviderStateMixin {
  /// 列表项交错淡入动画控制器
  late AnimationController _listAnimController;

  @override
  void initState() {
    super.initState();
    _listAnimController = AnimationController(
      duration: const Duration(milliseconds: 280),
      vsync: this,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _loadFriends();
      }
    });
  }

  @override
  void dispose() {
    _listAnimController.dispose();
    super.dispose();
  }

  /// 从好友数据中提取用户ID
  String? _extractFriendId(Map<String, dynamic> friend) =>
      extractFriendEntityId(friend);

  /// 加载好友列表，加载完成后触发列表交错淡入动画
  Future<void> _loadFriends() async {
    _listAnimController.reset();
    try {
      final result = await context.read<FriendProvider>().fetchFriends();
      if (!mounted) return;

      if (result['success'] == true) {
        _listAnimController.forward();
        return;
      }

      final message = result['message']?.toString();
      if (message != null && message.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message)),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('加载好友列表失败')),
        );
      }
    } catch (error, stackTrace) {
      reportAppError(error, stackTrace, 'FriendsScreen._loadFriends');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('加载好友列表失败，请稍后重试')),
      );
    }
  }

  /// 构建好友列表主界面，包含水面背景、互动联系人入口和好友列表
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final friendProvider = context.watch<FriendProvider>();
    final friends = friendProvider.friends;
    final isLoading = friendProvider.isLoading;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: const LakeTopDock(title: '好友'),
      body: Stack(
        children: [
          const Positioned.fill(
            child: WaterBackground(showHorizon: true, horizonRatio: 0.19),
          ),
          RefreshIndicator(
            onRefresh: _loadFriends,
            color: colorScheme.primary,
            backgroundColor: isDark ? AppTheme.nightSurface : Colors.white,
            child: ListView(
              padding: EdgeInsets.only(
                top: MediaQuery.of(context).padding.top +
                    kLakeTopDockHeight +
                    22,
                bottom: 104,
                left: 16,
                right: 16,
              ),
              children: [
                // 互动联系人悬浮水玻璃条（无卡片感，与全景湖面融为一体）
                ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                    child: Material(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : Colors.white.withValues(alpha: 0.48),
                      borderRadius: BorderRadius.circular(24),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(24),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => const TempFriendsScreen(),
                            ),
                          );
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 14),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(
                              color: Colors.white
                                  .withValues(alpha: isDark ? 0.16 : 0.78),
                              width: 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: colorScheme.primary
                                      .withValues(alpha: isDark ? 0.20 : 0.12),
                                ),
                                child: Icon(
                                  Icons.sailing_rounded,
                                  color: colorScheme.primary,
                                  size: 21,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '互动联系人',
                                      style: TextStyle(
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.w700,
                                        color: titleColor,
                                        letterSpacing: 0.3,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '纸船与涟漪相遇的旅人',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        color: subtitleColor,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(
                                Icons.chevron_right_rounded,
                                color: subtitleColor,
                                size: 22,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 18),

                // 好友列表
                if (isLoading)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(40),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 24, vertical: 20),
                        decoration: BoxDecoration(
                          color:
                              AppTheme.adaptiveCardColor(context, opacity: 0.90),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                              color: AppTheme.adaptiveBorderColor(context)),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 26,
                              height: 26,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: colorScheme.primary,
                              ),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              '正在寻找温暖的连接...',
                              style: TextStyle(
                                color: subtitleColor,
                                fontSize: 13.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                else if (friends.isEmpty)
                  Container(
                    margin: const EdgeInsets.only(top: 16),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 24, vertical: 34),
                    decoration: BoxDecoration(
                      color: AppTheme.adaptiveCardColor(context, opacity: 0.90),
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                          color: AppTheme.adaptiveBorderColor(context)),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 60,
                          height: 60,
                          decoration: BoxDecoration(
                            color: colorScheme.primaryContainer,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.people_outline_rounded,
                            size: 30,
                            color: colorScheme.primary,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          '暂无好友',
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w600,
                            color: titleColor,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  ...friends.asMap().entries.map((entry) {
                    final index = entry.key;
                    final friend = entry.value;
                    final canChat = friend['can_chat'] == true;
                    final nickname =
                        friend['nickname'] ?? friend['nick_name'] ?? '未知旅人';
                    final initial = nickname.toString().isNotEmpty
                        ? nickname.toString().substring(0, 1)
                        : '?';
                    return AnimatedBuilder(
                      animation: _listAnimController,
                      builder: (context, child) {
                        final delay = (index * 0.08).clamp(0.0, 0.5);
                        final anim =
                            Tween<double>(begin: 0.0, end: 1.0).animate(
                          CurvedAnimation(
                            parent: _listAnimController,
                            curve: Interval(
                                delay, (delay + 0.4).clamp(0.0, 1.0),
                                curve: Curves.easeOut),
                          ),
                        );
                        return Opacity(
                          opacity: anim.value,
                          child: Transform.translate(
                            offset: Offset(0, 14 * (1 - anim.value)),
                            child: child,
                          ),
                        );
                      },
                      child: Column(
                        children: [
                          ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 8),
                            leading: Container(
                              padding: const EdgeInsets.all(2),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: LinearGradient(
                                  colors: [
                                    colorScheme.primary.withValues(alpha: 0.72),
                                    AppTheme.tertiaryColor
                                        .withValues(alpha: 0.55),
                                  ],
                                ),
                              ),
                              child: CircleAvatar(
                                radius: 22,
                                backgroundColor: isDark
                                    ? AppTheme.nightSurfaceElevated
                                    : Colors.white.withValues(alpha: 0.82),
                                child: Text(
                                  initial,
                                  style: TextStyle(
                                    color: colorScheme.primary,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 16,
                                  ),
                                ),
                              ),
                            ),
                          title: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  nickname.toString(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 15.5,
                                    color: titleColor,
                                  ),
                                ),
                              ),
                              if (canChat) ...[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: colorScheme.primary
                                        .withValues(alpha: isDark ? 0.18 : 0.11),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    '可私聊',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: colorScheme.primary,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          subtitle: Builder(
                            builder: (_) {
                              final lastMsgRaw = friend['last_message']?.toString().trim() ??
                                  friend['last_message_content']?.toString().trim() ??
                                  '';
                              if (lastMsgRaw.isNotEmpty) {
                                return Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Text(
                                    ChatMediaCodec.previewText(lastMsgRaw),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: subtitleColor,
                                    ),
                                  ),
                                );
                              }
                              final intimacyLabel =
                                  friend['intimacy_label']?.toString() ??
                                      '温暖连接';
                              final intimacyScore = friend['intimacy_score'];
                              final scoreText = intimacyScore is num
                                  ? intimacyScore.toStringAsFixed(1)
                                  : null;
                              return Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(
                                  scoreText == null
                                      ? intimacyLabel
                                      : '$intimacyLabel · $scoreText',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: subtitleColor,
                                  ),
                                ),
                              );
                            },
                          ),
                          onTap: () {
                            final friendId = _extractFriendId(friend);
                            if (friendId == null) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content: Text('好友标识缺失，暂时无法打开聊天')),
                              );
                              return;
                            }
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => FriendChatScreen(
                                  friendId: friendId,
                                  friendName: nickname.toString(),
                                ),
                              ),
                            );
                          },
                          trailing: PopupMenuButton(
                            icon: Icon(Icons.more_vert, color: subtitleColor),
                            itemBuilder: (context) => [
                              const PopupMenuItem(
                                value: 'copy_id',
                                child: Text('复制用户ID'),
                              ),
                              const PopupMenuItem(
                                value: 'detail',
                                child: Text('查看详情'),
                              ),
                              const PopupMenuItem(
                                value: 'delete',
                                child: Text('删除好友'),
                              ),
                            ],
                            onSelected: (value) {
                              final friendId = _extractFriendId(friend);
                              if (value == 'copy_id') {
                                if (friendId == null || friendId.isEmpty) {
                                  return;
                                }
                                Clipboard.setData(
                                    ClipboardData(text: friendId));
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('用户ID已复制')),
                                );
                              } else if (value == 'detail') {
                                if (friendId == null) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                        content: Text('好友标识缺失，无法查看详情')),
                                  );
                                  return;
                                }
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) => UserDetailScreen(
                                      userId: friendId,
                                      nickname: friend['nickname'],
                                    ),
                                  ),
                                );
                              } else if (value == 'delete') {
                                _confirmDeleteFriend(friendId);
                              }
                            },
                          ),
                          ),
                          Container(
                            height: 1,
                            margin: const EdgeInsets.symmetric(horizontal: 12),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  Colors.transparent,
                                  (isDark
                                          ? const Color(0xFF93C5FD)
                                          : const Color(0xFF2563C4))
                                      .withValues(alpha: isDark ? 0.14 : 0.14),
                                  Colors.transparent,
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 弹出删除好友确认对话框，确认后调用后端删除接口
  void _confirmDeleteFriend(String? friendId) {
    if (friendId == null || friendId.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('好友标识缺失，无法删除')),
      );
      return;
    }
    final resolvedFriendId = friendId;

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('删除好友'),
        content: const Text('确定要删除这位好友吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(dialogContext);
              try {
                final result = await context
                    .read<FriendProvider>()
                    .removeFriend(resolvedFriendId);

                if (mounted) {
                  if (result['success']) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('已轻轻放下')),
                    );
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(result['message'] ?? '删除失败')),
                    );
                  }
                }
              } catch (error, stackTrace) {
                reportAppError(
                  error,
                  stackTrace,
                  'FriendsScreen._confirmDeleteFriend',
                );
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('删除好友失败，请稍后重试')),
                );
              }
            },
            child:
                const Text('确定', style: TextStyle(color: AppTheme.errorColor)),
          ),
        ],
      ),
    );
  }
}
