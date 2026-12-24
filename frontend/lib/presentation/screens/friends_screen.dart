// 好友列表界面（宋画宣纸青蓝风 + 好友/互动相遇自然双段切换）
//
// 取消原先突兀的“互动联系人”独立横条，改为顶部轻盈的双段宣纸胶囊切换，
// 零 BackdropFilter 滚动开销，保持顺滑体验。

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../data/datasources/media_service.dart';
import '../../utils/app_error.dart';
import '../../utils/app_theme.dart';
import '../../utils/chat_media_codec.dart';
import '../../utils/payload_contract.dart';
import '../providers/friend_provider.dart';
import '../providers/theme_provider.dart';
import '../providers/friend_remarks.dart';
import '../widgets/friend_remark_dialog.dart';
import '../widgets/lake_top_dock.dart';
import '../widgets/water_background.dart';
import 'friend_chat_screen.dart';
import 'user_detail_screen.dart';

class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key});

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> {
  /// 0 = 好友，1 = 互动相遇（原互动联系人）
  int _activeSegment = 0;
  bool _loadingTemp = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _refreshAll();
      }
    });
  }

  String? _extractFriendId(Map<String, dynamic> friend) =>
      extractFriendEntityId(friend);

  Future<void> _refreshAll() async {
    await Future.wait([
      _loadFriends(),
      _loadTempFriends(),
    ]);
  }

  Future<void> _loadFriends() async {
    try {
      final result = await context.read<FriendProvider>().fetchFriends();
      if (!mounted) return;
      if (result['success'] == true) return;
      final message = result['message']?.toString();
      if (message != null && message.isNotEmpty) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
      }
    } catch (error, stackTrace) {
      reportAppError(error, stackTrace, 'FriendsScreen._loadFriends');
    }
  }

  Future<void> _loadTempFriends() async {
    if (mounted) setState(() => _loadingTemp = true);
    try {
      await context.read<FriendProvider>().fetchTempFriends();
    } catch (error, stackTrace) {
      reportAppError(error, stackTrace, 'FriendsScreen._loadTempFriends');
    } finally {
      if (mounted) setState(() => _loadingTemp = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final friendProvider = context.watch<FriendProvider>();
    final friends = friendProvider.friends;
    final tempFriends = friendProvider.tempFriends;
    final isLoading =
        _activeSegment == 0 ? friendProvider.isLoading : _loadingTemp;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: const LakeTopDock(title: '好友'),
      body: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned.fill(
            child: WaterBackground(
              showHorizon: true,
              horizonRatio: 0.19,
              scene: LakeBackdropStyle.songyan,
            ),
          ),
          RefreshIndicator(
            onRefresh: _refreshAll,
            color: accent,
            backgroundColor: isDark ? AppTheme.nightSurface : Colors.white,
            child: ListView(
              padding: EdgeInsets.only(
                top: MediaQuery.of(context).padding.top +
                    kLakeTopDockHeight +
                    16,
                bottom: 108,
                left: 20,
                right: 20,
              ),
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              children: [
                // 轻盈双段切换：自然融合好友与互动相遇，不再出现突兀的独立板块
                _buildSegmentControl(
                  isDark: isDark,
                  accent: accent,
                  titleColor: titleColor,
                  subtitleColor: subtitleColor,
                  friendCount: friends.length,
                  tempCount: tempFriends.length,
                ),
                const SizedBox(height: 18),

                if (isLoading)
                  Padding(
                    padding: const EdgeInsets.only(top: 84),
                    child: Center(
                      child: SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: accent,
                        ),
                      ),
                    ),
                  )
                else if (_activeSegment == 0)
                  _buildFriendsList(
                    friends: friends,
                    isDark: isDark,
                    accent: accent,
                    titleColor: titleColor,
                    subtitleColor: subtitleColor,
                  )
                else
                  _buildTempFriendsList(
                    tempFriends: tempFriends,
                    isDark: isDark,
                    accent: accent,
                    titleColor: titleColor,
                    subtitleColor: subtitleColor,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSegmentControl({
    required bool isDark,
    required Color accent,
    required Color titleColor,
    required Color subtitleColor,
    required int friendCount,
    required int tempCount,
  }) {
    Widget tab(int index, String label, int count) {
      final selected = _activeSegment == index;
      return Expanded(
        child: GestureDetector(
          onTap: () {
            if (_activeSegment != index) {
              setState(() => _activeSegment = index);
            }
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected
                  ? (isDark
                      ? const Color(0xFF213654)
                      : const Color(0xFFFAFBFD))
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(14),
              boxShadow: selected && !isDark
                  ? [
                      BoxShadow(
                        color: const Color(0xFF1B3B63).withValues(alpha: 0.08),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: selected ? titleColor : subtitleColor,
                  ),
                ),
                if (count > 0) ...[
                  const SizedBox(width: 5),
                  Text(
                    '$count',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: selected
                          ? accent
                          : subtitleColor.withValues(alpha: 0.72),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF132238).withValues(alpha: 0.78)
            : const Color(0xFFE3ECF5).withValues(alpha: 0.82),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark
              ? const Color(0xFFC8DCF4).withValues(alpha: 0.12)
              : Colors.white.withValues(alpha: 0.85),
          width: 0.8,
        ),
      ),
      child: Row(
        children: [
          tab(0, '好友', friendCount),
          tab(1, '互动相遇', tempCount),
        ],
      ),
    );
  }

  Widget _buildAvatar({
    required String? avatarUrl,
    required String nickname,
    required bool isDark,
    required Color accent,
    bool maskedAnonymous = false,
  }) {
    final resolved = !maskedAnonymous &&
            avatarUrl != null &&
            avatarUrl.trim().isNotEmpty
        ? MediaService.resolveMediaUrl(avatarUrl)
        : '';

    Widget fallbackPortrait() {
      return Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: maskedAnonymous
                ? (isDark
                    ? [
                        const Color(0xFF1A304C),
                        const Color(0xFF112036),
                      ]
                    : [
                        const Color(0xFFE4EEF8),
                        const Color(0xFFCDE0F2),
                      ])
                : [
                    accent.withValues(alpha: isDark ? 0.34 : 0.22),
                    accent.withValues(alpha: isDark ? 0.16 : 0.08),
                  ],
          ),
        ),
        child: Center(
          child: Icon(
            maskedAnonymous
                ? Icons.water_drop_outlined
                : Icons.person_rounded,
            size: maskedAnonymous ? 21 : 23,
            color: maskedAnonymous
                ? accent.withValues(alpha: 0.80)
                : accent,
          ),
        ),
      );
    }

    return Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: accent.withValues(alpha: isDark ? 0.18 : 0.11),
        border: Border.all(
          color: isDark
              ? const Color(0xFFC8DCF4).withValues(alpha: 0.20)
              : Colors.white.withValues(alpha: 0.94),
          width: 1.2,
        ),
      ),
      child: ClipOval(
        child: resolved.isNotEmpty
            ? Image.network(
                resolved,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => fallbackPortrait(),
              )
            : fallbackPortrait(),
      ),
    );
  }

  Widget _buildFriendsList({
    required List<Map<String, dynamic>> friends,
    required bool isDark,
    required Color accent,
    required Color titleColor,
    required Color subtitleColor,
  }) {
    if (friends.isEmpty) {
      return _buildEmptyState(
        icon: Icons.sailing_outlined,
        title: '暂无好友',
        subtitle: '纸船与私聊会在这里沉淀',
        accent: accent,
        titleColor: titleColor,
        subtitleColor: subtitleColor,
      );
    }

    final remarks = context.watch<FriendRemarks>();
    return Container(
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF0D1B30).withValues(alpha: 0.70)
            : const Color(0xFFFAFBFD).withValues(alpha: 0.76),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: isDark
              ? const Color(0xFFA8CCF0).withValues(alpha: 0.18)
              : Colors.white.withValues(alpha: 0.68),
          width: 0.85,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: friends.asMap().entries.map((entry) {
          final isLast = entry.key == friends.length - 1;
          final friend = entry.value;
          final remark = remarks[_extractFriendId(friend)];
          final canChat = friend['can_chat'] == true;
          final nickname =
              (friend['nickname'] ?? friend['nick_name'] ?? '未知旅人').toString();
          final avatarUrl = friend['avatar_url']?.toString();
          final lastMsgRaw = friend['last_message']?.toString().trim() ??
              friend['last_message_content']?.toString().trim() ??
              '';
          final intimacyLabel = friend['intimacy_label']?.toString() ?? '温暖连接';
          final intimacyScore = friend['intimacy_score'];
          final subtitleText = lastMsgRaw.isNotEmpty
              ? ChatMediaCodec.previewText(lastMsgRaw)
              : (intimacyScore is num
                  ? '$intimacyLabel · ${intimacyScore.toStringAsFixed(1)}'
                  : intimacyLabel);

          return Column(
            children: [
              ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              leading: _buildAvatar(
                avatarUrl: avatarUrl,
                nickname: nickname,
                isDark: isDark,
                accent: accent,
              ),
              title: Row(
                children: [
                  Flexible(
                    child: Text(
                      remark ?? nickname,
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
                          horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: isDark ? 0.18 : 0.10),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '私聊',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: accent,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(
                  subtitleText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, color: subtitleColor),
                ),
              ),
              onTap: () {
                final friendId = _extractFriendId(friend);
                if (friendId == null) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('好友标识缺失，暂时无法打开聊天')),
                  );
                  return;
                }
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => FriendChatScreen(
                      friendId: friendId,
                      friendName: nickname,
                      friendAvatar: avatarUrl,
                    ),
                  ),
                );
              },
              trailing: PopupMenuButton(
                icon: Icon(Icons.more_horiz_rounded, color: subtitleColor),
                itemBuilder: (context) => const [
                  PopupMenuItem(value: 'remark', child: Text('好友备注')),
                  PopupMenuItem(value: 'detail', child: Text('查看资料')),
                  PopupMenuItem(value: 'copy_id', child: Text('复制用户ID')),
                  PopupMenuItem(value: 'delete', child: Text('删除好友')),
                ],
                onSelected: (value) {
                  final friendId = _extractFriendId(friend);
                  if (value == 'remark' && friendId != null) {
                    editFriendRemark(context, friendId);
                  } else if (value == 'copy_id' &&
                      friendId != null &&
                      friendId.isNotEmpty) {
                    Clipboard.setData(ClipboardData(text: friendId));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('用户ID已复制')),
                    );
                  } else if (value == 'detail' && friendId != null) {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => UserDetailScreen(
                          userId: friendId,
                          nickname: nickname,
                        ),
                      ),
                    );
                  } else if (value == 'delete') {
                    _confirmDeleteFriend(friendId);
                  }
                },
              ),
            ),
            if (!isLast) _buildHairline(isDark, accent),
          ],
        );
      }).toList(),
      ),
    );
  }

  Widget _buildTempFriendsList({
    required List<Map<String, dynamic>> tempFriends,
    required bool isDark,
    required Color accent,
    required Color titleColor,
    required Color subtitleColor,
  }) {
    if (tempFriends.isEmpty) {
      return _buildEmptyState(
        icon: Icons.water_drop_outlined,
        title: '暂无互动相遇',
        subtitle: '纸船与评论结识的人会暂留于此',
        accent: accent,
        titleColor: titleColor,
        subtitleColor: subtitleColor,
      );
    }

    final remarks = context.watch<FriendRemarks>();
    return Container(
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF0D1B30).withValues(alpha: 0.70)
            : const Color(0xFFFAFBFD).withValues(alpha: 0.76),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: isDark
              ? const Color(0xFFA8CCF0).withValues(alpha: 0.18)
              : Colors.white.withValues(alpha: 0.68),
          width: 0.85,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: tempFriends.asMap().entries.map((entry) {
          final isLast = entry.key == tempFriends.length - 1;
          final friend = entry.value;
          final isIdentityVisible = friend['is_identity_visible'] == true ||
              friend['is_anonymous'] == false;
          final rawName = friend['friend_nickname']?.toString().trim() ?? '';
          final name = isIdentityVisible && rawName.isNotEmpty
              ? rawName
              : '匿名旅人';
          final avatarUrl = isIdentityVisible
              ? (friend['avatar_url'] ?? friend['friend_avatar'])?.toString()
              : null;
          final friendId = friend['friend_id']?.toString() ?? '';
          final tempId = friend['temp_friend_id']?.toString() ?? '';
          return Column(
            children: [
              ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                leading: _buildAvatar(
                  avatarUrl: avatarUrl,
                  nickname: name,
                  isDark: isDark,
                  accent: accent,
                  maskedAnonymous: !isIdentityVisible,
                ),
                title: Row(
                  children: [
                    Flexible(
                      child: Text(
                        remarks[friendId] ?? name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                          color: titleColor,
                        ),
                      ),
                    ),
                    if (!isIdentityVisible) ...[
                      const SizedBox(width: 7),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: subtitleColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '匿名相遇',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: subtitleColor,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(
                    _sourceLabel(friend['source']?.toString()),
                    style: TextStyle(fontSize: 12.5, color: subtitleColor),
                  ),
                ),
                onLongPress: friendId.isEmpty ? null : () => editFriendRemark(context, friendId),
                onTap: friendId.isEmpty
                    ? null
                    : () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => FriendChatScreen(
                              friendId: friendId,
                              friendName: name,
                              friendAvatar: avatarUrl,
                              isIdentityVisible: isIdentityVisible,
                            ),
                          ),
                        ),
                trailing: IconButton(
                  tooltip: '移除',
                  icon: Icon(
                    Icons.person_remove_outlined,
                    size: 20,
                    color: subtitleColor,
                  ),
                  onPressed: tempId.isEmpty
                      ? null
                      : () => _confirmRemoveTempFriend(tempId, name),
                ),
              ),
              if (!isLast) _buildHairline(isDark, accent),
            ],
          );
        }).toList(),
      ),
    );
  }

  String _sourceLabel(String? source) {
    switch (source) {
      case 'comment':
        return '因评论相识';
      case 'boat':
        return '因纸船相遇';
      case 'chat':
        return '私聊相识';
      default:
        return '湖畔相遇';
    }
  }

  Widget _buildHairline(bool isDark, Color accent) {
    return Container(
      height: 1,
      margin: const EdgeInsets.only(left: 58, right: 6),
      color: (isDark ? const Color(0xFFC8DCF4) : accent)
          .withValues(alpha: isDark ? 0.10 : 0.10),
    );
  }

  Widget _buildEmptyState({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color accent,
    required Color titleColor,
    required Color subtitleColor,
  }) {
    return Padding(
      padding: const EdgeInsets.only(top: 96),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 40, color: accent.withValues(alpha: 0.62)),
          const SizedBox(height: 14),
          Text(
            title,
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w600,
              color: titleColor,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: TextStyle(fontSize: 13, color: subtitleColor),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmRemoveTempFriend(
      String tempFriendId, String name) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('移除互动相遇'),
        content: Text('确定要移除 $name 吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppTheme.errorColor),
            child: const Text('移除'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      final res =
          await context.read<FriendProvider>().deleteTempFriend(tempFriendId);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              res['success'] == true
                  ? '已移除'
                  : (res['message']?.toString() ?? '操作失败'),
            ),
          ),
        );
      }
    }
  }

  void _confirmDeleteFriend(String? friendId) {
    if (friendId == null || friendId.trim().isEmpty) return;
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
                    .removeFriend(friendId);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(result['success'] == true
                          ? '已轻轻放下'
                          : (result['message']?.toString() ?? '删除失败')),
                    ),
                  );
                }
              } catch (error, stackTrace) {
                reportAppError(
                    error, stackTrace, 'FriendsScreen._confirmDeleteFriend');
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
