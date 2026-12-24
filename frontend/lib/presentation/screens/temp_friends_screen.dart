// 互动联系人界面
//
// 展示通过纸船、评论或私聊认识的临时互动联系人，采用开放水面与液态玻璃顶栏设计。

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../data/datasources/media_service.dart';
import '../../utils/app_error.dart';
import '../../utils/app_theme.dart';
import '../providers/friend_provider.dart';
import '../providers/friend_remarks.dart';
import '../widgets/friend_remark_dialog.dart';
import '../widgets/lake_top_dock.dart';
import '../widgets/water_background.dart';
import 'friend_chat_screen.dart';
import '../providers/theme_provider.dart';

class TempFriendsScreen extends StatefulWidget {
  const TempFriendsScreen({super.key});

  @override
  State<TempFriendsScreen> createState() => _TempFriendsScreenState();
}

class _TempFriendsScreenState extends State<TempFriendsScreen> {
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _loadTempFriends();
      }
    });
  }

  Future<void> _loadTempFriends() async {
    if (mounted) setState(() => _isLoading = true);

    try {
      final result = await context.read<FriendProvider>().fetchTempFriends();
      if (!mounted) return;

      setState(() => _isLoading = false);
      if (result['success'] == true) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result['message']?.toString() ?? '加载失败，请下拉重试'),
        ),
      );
    } catch (error, stackTrace) {
      reportAppError(error, stackTrace, 'TempFriendsScreen._loadTempFriends');
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('加载失败，请稍后重试')),
      );
    }
  }

  Future<void> _deleteTempFriend(String tempFriendId, String friendName) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('移除互动联系人'),
        content: Text('确定要移除 $friendName 吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppTheme.errorColor),
            child: const Text('移除'),
          ),
        ],
      ),
    );

    if (confirm == true && mounted) {
      try {
        final result =
            await context.read<FriendProvider>().deleteTempFriend(tempFriendId);

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                result['success'] == true
                    ? '已移除'
                    : (result['message']?.toString() ?? '操作失败'),
              ),
              backgroundColor: result['success'] == true
                  ? AppTheme.successColor
                  : AppTheme.errorColor,
            ),
          );
        }
      } catch (error, stackTrace) {
        reportAppError(
          error,
          stackTrace,
          'TempFriendsScreen._deleteTempFriend',
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('操作失败，请稍后再试'),
              backgroundColor: AppTheme.errorColor,
            ),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    final tempFriends = context.watch<FriendProvider>().tempFriends;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: LakeTopDock(
        title: '互动联系人',
        showBack: true,
        actions: [
          LakeDockActionButton(
            icon: Icons.info_outline_rounded,
            tooltip: '说明',
            onPressed: () {
              showDialog(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('互动联系人'),
                  content: const Text('通过纸船与涟漪相遇的人会暂留在这里，点击即可私聊。'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('知道了'),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned.fill(
            child: WaterBackground(showHorizon: true, scene: LakeBackdropStyle.yuxie),
          ),
          RefreshIndicator(
            onRefresh: _loadTempFriends,
            color: accent,
            backgroundColor: isDark ? AppTheme.nightSurface : Colors.white,
            child: ListView.builder(
              padding: EdgeInsets.only(
                top: MediaQuery.of(context).padding.top +
                    kLakeTopDockHeight +
                    14,
                bottom: 32,
                left: 16,
                right: 16,
              ),
              physics: const AlwaysScrollableScrollPhysics(),
              itemCount:
                  _isLoading || tempFriends.isEmpty ? 1 : tempFriends.length,
              itemBuilder: (context, index) {
                if (_isLoading) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 100),
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: accent,
                      ),
                    ),
                  );
                }

                if (tempFriends.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 110),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.sailing_outlined,
                            size: 46,
                            color: accent.withValues(alpha: 0.65),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            '还没有互动联系人',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: titleColor,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '通过纸船相遇的旅人会留在这里',
                            style: TextStyle(
                              fontSize: 13.5,
                              color: subtitleColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                final friend = tempFriends[index];
                final isIdentityVisible =
                    friend['is_identity_visible'] == true ||
                        friend['is_anonymous'] == false;
                final peer = friend['friend_id']?.toString() ?? '';
                final rawName =
                    friend['friend_nickname']?.toString().trim() ?? '';
                final name = isIdentityVisible && rawName.isNotEmpty
                    ? rawName
                    : '匿名旅人';
                final rawAvatar = isIdentityVisible
                    ? (friend['avatar_url'] ?? friend['friend_avatar'])
                        ?.toString()
                        .trim()
                    : null;
                final resolvedAvatar =
                    rawAvatar != null && rawAvatar.isNotEmpty
                        ? MediaService.resolveMediaUrl(rawAvatar)
                        : '';
                return Column(
                  children: [
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 8),
                      leading: CircleAvatar(
                        radius: 22,
                        backgroundColor:
                            accent.withValues(alpha: isDark ? 0.20 : 0.12),
                        backgroundImage: resolvedAvatar.isNotEmpty
                            ? NetworkImage(resolvedAvatar)
                            : null,
                        child: resolvedAvatar.isEmpty
                            ? Icon(
                                isIdentityVisible
                                    ? Icons.person_rounded
                                    : Icons.water_drop_outlined,
                                size: 20,
                                color: accent,
                              )
                            : null,
                      ),
                      title: Text(
                        context.watch<FriendRemarks>()[peer] ?? name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                          color: titleColor,
                        ),
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          _getSourceText(friend['source']?.toString()),
                          style: TextStyle(
                            fontSize: 12.5,
                            color: subtitleColor,
                          ),
                        ),
                      ),
                      onLongPress: peer.isEmpty ? null : () => editFriendRemark(context, peer),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => FriendChatScreen(
                            friendId: friend['friend_id'].toString(),
                            friendName: name,
                            friendAvatar:
                                resolvedAvatar.isNotEmpty ? resolvedAvatar : null,
                            isIdentityVisible: isIdentityVisible,
                          ),
                        ),
                      ),
                      trailing: IconButton(
                        tooltip: '移除联系人',
                        icon: Icon(
                          Icons.person_remove_outlined,
                          color: subtitleColor,
                          size: 20,
                        ),
                        onPressed: () => _deleteTempFriend(
                          friend['temp_friend_id'].toString(),
                          name,
                        ),
                      ),
                    ),
                    Container(
                      height: 1,
                      margin: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Colors.transparent,
                            accent.withValues(alpha: isDark ? 0.16 : 0.14),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  String _getSourceText(String? source) {
    switch (source) {
      case 'comment':
        return '评论互动';
      case 'boat':
        return '纸船互动';
      case 'chat':
        return '私聊相识';
      default:
        return '湖畔相遇';
    }
  }
}
