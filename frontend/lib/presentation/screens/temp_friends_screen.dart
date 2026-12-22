import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../utils/app_error.dart';
import '../../utils/app_theme.dart';
import '../providers/friend_provider.dart';
import '../widgets/water_background.dart';
import 'friend_chat_screen.dart';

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
      if (result['success'] == true) {
        return;
      }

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

  /// 确认后移除互动联系人关系
  Future<void> _deleteTempFriend(String tempFriendId, String friendName) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('移除互动联系人'),
        content: Text('确定要移除互动联系人 $friendName 吗？'),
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
              content: Text(result['success'] ? '移除成功' : result['message']),
              backgroundColor: result['success']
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
                backgroundColor: AppTheme.errorColor),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tempFriends = context.watch<FriendProvider>().tempFriends;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: const Text('互动联系人',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        centerTitle: true,
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.info_outline),
            onPressed: () {
              showDialog(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('关于互动联系人'),
                  content: const Text(
                    '通过纸船认识的人会保留在这里。点头像聊天，点右侧按钮移除。',
                  ),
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
        children: [
          // 动态水面背景
          const Positioned.fill(child: WaterBackground()),

          // 内容区域
          RefreshIndicator(
            onRefresh: _loadTempFriends,
            color: isDark ? AppTheme.primaryLightColor : Colors.blue[900],
            backgroundColor: isDark ? AppTheme.nightSurface : Colors.white,
            child: ListView.builder(
              padding: EdgeInsets.only(
                top: MediaQuery.of(context).padding.top + kToolbarHeight + 16,
                bottom: 20,
                left: 16,
                right: 16,
              ),
              physics: const AlwaysScrollableScrollPhysics(),
              itemCount:
                  _isLoading || tempFriends.isEmpty ? 1 : tempFriends.length,
              itemBuilder: (context, index) {
                // 加载中状态
                if (_isLoading) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(40),
                      child: CircularProgressIndicator(color: Colors.white),
                    ),
                  );
                }

                // 空状态
                if (tempFriends.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const SizedBox(height: 40),
                        Icon(
                          Icons.people_outline,
                          size: 80,
                          color: Colors.white.withValues(alpha: 0.5),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          '还没有互动联系人',
                          style: TextStyle(
                            fontSize: 16,
                            color: Colors.white.withValues(alpha: 0.9),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '通过纸船认识的人会出现在这里',
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.white.withValues(alpha: 0.7),
                          ),
                        ),
                      ],
                    ),
                  );
                }

                final friend = tempFriends[index];
                final name = friend['friend_nickname']?.toString() ?? '匿名用户';
                return Card(
                    child: ListTile(
                  leading:
                      const CircleAvatar(child: Icon(Icons.person_outline)),
                  title:
                      Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(_getSourceText(friend['source'])),
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => FriendChatScreen(
                              friendId: friend['friend_id'],
                              friendName: name))),
                  trailing: IconButton(
                      tooltip: '移除联系人',
                      icon: const Icon(Icons.person_remove_outlined),
                      onPressed: () =>
                          _deleteTempFriend(friend['temp_friend_id'], name)),
                ));
              },
            ),
          ),
        ],
      ),
    );
  }

  /// 将互动来源标识转为中文显示文本
  String _getSourceText(String? source) {
    switch (source) {
      case 'comment':
        return '评论互动';
      case 'boat':
        return '纸船互动';
      case 'chat':
        return '聊天';
      default:
        return '未知';
    }
  }
}
