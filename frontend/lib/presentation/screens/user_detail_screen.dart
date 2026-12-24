// 用户详情界面
//
// 开放水面澄澈湖蓝风格展示其他用户的公开资料与互动统计，提供私聊入口。

import 'package:flutter/material.dart';
import '../../data/datasources/media_service.dart';
import '../../data/datasources/user_service.dart';
import '../../di/service_locator.dart';
import '../../utils/app_theme.dart';
import '../widgets/lake_top_dock.dart';
import '../widgets/water_background.dart';
import 'friend_chat_screen.dart';
import '../providers/theme_provider.dart';

class UserDetailScreen extends StatefulWidget {
  final String userId;
  final String? nickname;

  const UserDetailScreen({super.key, required this.userId, this.nickname});

  @override
  State<UserDetailScreen> createState() => _UserDetailScreenState();
}

class _UserDetailScreenState extends State<UserDetailScreen> {
  final UserService _userService = sl<UserService>();
  Map<String, dynamic>? _user;
  bool _isLoading = true;
  bool _isFriend = false;

  @override
  void initState() {
    super.initState();
    _loadUserProfile();
  }

  Future<void> _loadUserProfile() async {
    try {
      final result = await _userService.getUserInfo(widget.userId);
      if (result['success'] == true && mounted) {
        setState(() {
          _user = result['user'] as Map<String, dynamic>?;
          _isFriend = _user?['is_friend'] == true;
          _isLoading = false;
        });
      } else if (mounted) {
        setState(() => _isLoading = false);
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    final topPad = MediaQuery.of(context).padding.top + kLakeTopDockHeight + 28;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: LakeTopDock(
        title: widget.nickname ?? '旅人资料',
        showBack: true,
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned.fill(
            child: WaterBackground(showHorizon: true, horizonRatio: 0.24, scene: LakeBackdropStyle.yunhe),
          ),
          _isLoading
              ? Center(
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: accent,
                  ),
                )
              : _user == null
                  ? Center(
                      child: Text(
                        '未能找到这位旅人',
                        style: TextStyle(color: subtitleColor, fontSize: 15),
                      ),
                    )
                  : SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(24, topPad, 24, 40),
                      child: Column(
                        children: [
                          _buildAvatar(isDark, accent),
                          const SizedBox(height: 18),
                          Text(
                            _user?['nickname']?.toString() ?? '匿名旅人',
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                              color: titleColor,
                              letterSpacing: 0.6,
                            ),
                          ),
                          if (_user?['bio'] != null &&
                              _user!['bio'].toString().trim().isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text(
                              _user!['bio'].toString(),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 14,
                                height: 1.5,
                                color: subtitleColor,
                              ),
                            ),
                          ],
                          const SizedBox(height: 28),
                          // 无卡片水玻璃统计横带
                          ClipRRect(
                            borderRadius: BorderRadius.circular(24),
                            child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 28, vertical: 18),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(24),
                                  color: isDark
                                      ? const Color(0xFF16253D)
                                          .withValues(alpha: 0.54)
                                      : Colors.white.withValues(alpha: 0.48),
                                  border: Border.all(
                                    color: isDark
                                        ? Colors.white.withValues(alpha: 0.14)
                                        : Colors.white.withValues(alpha: 0.82),
                                  ),
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceEvenly,
                                  children: [
                                    _buildStat(
                                      '心石',
                                      _asInt(_user?['stones_count'] ??
                                          _user?['stone_count']),
                                      titleColor,
                                      subtitleColor,
                                    ),
                                    Container(
                                      width: 1,
                                      height: 28,
                                      color: accent.withValues(alpha: 0.20),
                                    ),
                                    _buildStat(
                                      '涟漪',
                                      _asInt(_user?['ripples_received'] ??
                                          _user?['ripple_count']),
                                      titleColor,
                                      subtitleColor,
                                    ),
                                  ],
                                ),
                              ),
                          ),
                          const SizedBox(height: 32),
                          if (_isFriend)
                            SizedBox(
                              width: double.infinity,
                              height: 50,
                              child: FilledButton.icon(
                                onPressed: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) => FriendChatScreen(
                                      friendId: widget.userId,
                                      friendName: _user?['nickname']?.toString() ??
                                          '好友',
                                      friendAvatar: _user?['avatar_url']
                                          ?.toString(),
                                      isIdentityVisible:
                                          _user?['is_identity_visible'] !=
                                              false,
                                    ),
                                  ),
                                ),
                                icon: const Icon(Icons.chat_bubble_outline_rounded,
                                    size: 19),
                                label: const Text('发起对话'),
                                style: FilledButton.styleFrom(
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                ),
                              ),
                            )
                          else
                            ClipRRect(
                              borderRadius: BorderRadius.circular(24),
                              child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 18, vertical: 13),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(24),
                                    color: accent.withValues(
                                        alpha: isDark ? 0.16 : 0.10),
                                    border: Border.all(
                                      color: accent.withValues(alpha: 0.24),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.water_drop_outlined,
                                          size: 18, color: accent),
                                      const SizedBox(width: 8),
                                      Flexible(
                                        child: Text(
                                          _buildRelationshipHint(),
                                          style: TextStyle(
                                            color: titleColor,
                                            fontSize: 13.5,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ),
                        ],
                      ),
                    ),
        ],
      ),
    );
  }

  Widget _buildAvatar(bool isDark, Color accent) {
    final isVisible = _user?['is_identity_visible'] != false;
    final rawAvatar =
        isVisible ? (_user?['avatar_url']?.toString().trim()) : null;
    final resolvedUrl = rawAvatar != null && rawAvatar.isNotEmpty
        ? MediaService.resolveMediaUrl(rawAvatar)
        : '';
    final hasAvatar = resolvedUrl.isNotEmpty;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: [
            accent.withValues(alpha: 0.8),
            AppTheme.tertiaryColor.withValues(alpha: 0.6),
          ],
        ),
      ),
      child: CircleAvatar(
        radius: 46,
        backgroundColor: isDark
            ? AppTheme.nightSurfaceElevated
            : Colors.white.withValues(alpha: 0.9),
        backgroundImage: hasAvatar ? NetworkImage(resolvedUrl) : null,
        child: !hasAvatar
            ? Icon(
                isVisible
                    ? Icons.person_rounded
                    : Icons.water_drop_outlined,
                size: 38,
                color: accent,
              )
            : null,
      ),
    );
  }

  Widget _buildStat(
    String label,
    int count,
    Color titleColor,
    Color subtitleColor,
  ) {
    return Column(
      children: [
        Text(
          '$count',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: titleColor,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          label,
          style: TextStyle(fontSize: 12.5, color: subtitleColor),
        ),
      ],
    );
  }

  String _buildRelationshipHint() {
    final label = _user?['intimacy_label']?.toString();
    final score = _user?['intimacy_score'];
    if (label != null && label.isNotEmpty && score is num) {
      return '$label · 亲密分 ${score.toStringAsFixed(1)}，继续互动解锁私聊';
    }
    return '通过纸船与涟漪互动即可解锁私聊';
  }

  int _asInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }
}
