// 个人资料界面
//
// 展示用户信息、统计数据和个人中心功能入口。

import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../utils/app_error.dart';
import '../providers/theme_provider.dart';
import '../providers/user_provider.dart';
import '../../data/datasources/account_service.dart';
import '../../data/datasources/user_service.dart';
import '../../data/datasources/vip_service.dart';
import '../../data/datasources/websocket_manager.dart';
import '../../di/service_locator.dart';
import '../../utils/app_theme.dart';
import '../../utils/payload_contract.dart';
import '../../utils/storage_util.dart';
import '../widgets/water_background.dart';
import '../widgets/app_update_tile.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import '../widgets/lake_top_dock.dart';
import 'help_screen.dart';
import 'vip_screen.dart';
import 'privacy_settings_screen.dart';
import 'emotion_calendar_screen.dart';
import 'notification_screen.dart';
import 'guardian_screen.dart';
import 'safe_harbor_screen.dart';
import 'my_stones_screen.dart';
import 'my_boats_screen.dart';
import 'my_ripples_screen.dart';
import 'emotion_trends_screen.dart';
import 'emotion_heatmap_screen.dart';
import 'received_boats_screen.dart';
import 'consultation_screen.dart';

/// 个人中心页面
///
/// 用户的个人信息管理入口，包含：
/// - 头像编辑（支持相册选取和裁剪）
/// - 昵称/签名修改
/// - 我的石头/涟漪/纸船统计与列表入口
/// - 情绪日历、热力图、趋势分析入口
/// - 守护者、安全港、心理咨询入口
/// - 隐私设置、灯火计划、帮助中心
/// - 登出操作
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

/// 个人中心页面状态管理
///
/// 初始化时并行加载用户信息、统计数据、完整资料和灯火状态，
/// 通过 WebSocket 监听石头/纸船/涟漪的增删事件实时刷新统计。
class _ProfileScreenState extends State<ProfileScreen> {
  final UserService _userService = sl<UserService>();
  final AccountService _accountService = sl<AccountService>();
  final WebSocketManager _wsManager = WebSocketManager();
  Map<String, dynamic>? _stats;
  String? _username;
  String? _nickname;
  String? _avatarUrl;
  String? _bio;
  String? _statsErrorMessage;
  String? _profileErrorMessage;
  String? _vipErrorMessage;
  bool _vipStatusLoaded = false;
  bool _hasLight = false; // 灯是否点亮
  int? _vipDaysLeft;
  String? _currentUserId;
  final ImagePicker _picker = ImagePicker();

  static const _statsEvents = [
    'new_stone', 'boat_update', 'ripple_update',
    'stone_deleted', 'boat_deleted', 'ripple_deleted',
  ];

  @override
  void initState() {
    super.initState();
    _loadUserInfo();
    _loadUserStats();
    _loadFullProfile();
    _loadVIPStatus();
    _setupWebSocketListeners();
  }

  final _vipService = sl<VIPService>();

  void _showMessage(String message) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _resolveMessage(
    Map<String, dynamic> result,
    String fallback,
  ) {
    final message = result['message']?.toString().trim();
    if (message != null && message.isNotEmpty) {
      return message;
    }
    return fallback;
  }

  String _extractErrorMessage(Object error, String fallback) {
    final raw = error
        .toString()
        .replaceFirst(RegExp(r'^Bad state:\s*'), '')
        .replaceFirst(RegExp(r'^Exception:\s*'), '');
    final message = raw.trim();
    return message.isEmpty ? fallback : message;
  }

  int? _extractIntField(String key) {
    final rawValue = _stats?[key];
    if (rawValue is int) return rawValue;
    if (rawValue is num) return rawValue.toInt();
    if (rawValue is String) return int.tryParse(rawValue.trim());
    return null;
  }

  String _statText(String key) {
    final value = _extractIntField(key);
    if (value == null) return '—';
    return value.toString();
  }

  int? _extractVipDaysLeft(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim());
    return null;
  }

  bool _shouldRefreshStatsForEvent(
    Map<String, dynamic> payload,
  ) {
    final currentUserId = _currentUserId?.trim();
    if (currentUserId == null || currentUserId.isEmpty) {
      return false;
    }

    final normalized = normalizePayloadContract(payload);
    final stonePayload = normalized['stone'];
    final stone = stonePayload is Map
        ? normalizePayloadContract(stonePayload)
        : const <String, dynamic>{};
    final candidateIds = [
      normalized['stone_owner_id'],
      normalized['stone_user_id'],
      normalized['user_id'],
      normalized['sender_id'],
      normalized['from_user_id'],
      normalized['to_user_id'],
      normalized['target_user_id'],
      normalized['triggered_by'],
      stone['stone_owner_id'],
      stone['stone_user_id'],
      stone['user_id'],
      stone['author_id'],
    ];
    return candidateIds.any((id) => id?.toString().trim() == currentUserId);
  }

  /// 查询灯火（VIP）状态：是否点亮、剩余天数
  Future<void> _loadVIPStatus({bool showFeedback = false}) async {
    try {
      final status = await _vipService.getVIPStatus();
      if (status['success'] != true) {
        final message = _resolveMessage(status, '加载灯火状态失败');
        reportAppError(
          StateError(message),
          StackTrace.current,
          'ProfileScreen._loadVIPStatus',
        );
        if (showFeedback && mounted) {
          _showMessage(message);
        }
        if (mounted) {
          setState(() {
            _vipStatusLoaded = false;
            _vipErrorMessage = message;
          });
        }
        return;
      }

      final rawPayload = status['data'];
      if (rawPayload is! Map) {
        const message = '灯火状态响应缺少 data 对象';
        reportAppError(
          StateError(message),
          StackTrace.current,
          'ProfileScreen._loadVIPStatus',
        );
        if (showFeedback && mounted) {
          _showMessage(message);
        }
        if (mounted) {
          setState(() {
            _vipStatusLoaded = false;
            _vipErrorMessage = message;
          });
        }
        return;
      }

      final payload =
          Map<String, dynamic>.from(rawPayload.cast<String, dynamic>());
      final isVip = payload['is_vip'];
      final daysLeft = _extractVipDaysLeft(payload['days_left']);
      if (isVip is! bool || daysLeft == null) {
        const message = '灯火状态响应缺少 is_vip 或 days_left';
        reportAppError(
          StateError(message),
          StackTrace.current,
          'ProfileScreen._loadVIPStatus',
        );
        if (showFeedback && mounted) {
          _showMessage(message);
        }
        if (mounted) {
          setState(() {
            _vipStatusLoaded = false;
            _vipErrorMessage = message;
          });
        }
        return;
      }
      if (mounted) {
        setState(() {
          _vipStatusLoaded = true;
          _hasLight = isVip;
          _vipDaysLeft = daysLeft;
          _vipErrorMessage = null;
        });
      }
    } catch (error, stackTrace) {
      reportAppError(error, stackTrace, 'ProfileScreen._loadVIPStatus');
      if (mounted) {
        setState(() {
          _vipStatusLoaded = false;
          _vipErrorMessage = '加载灯火状态失败，请稍后重试';
        });
      }
      if (showFeedback && mounted) {
        _showMessage('加载灯火状态失败，请稍后重试');
      }
    }
  }

  /// 并行刷新统计、资料和灯火状态
  Future<void> _refreshAll() async {
    await Future.wait([
      _loadUserStats(),
      _loadFullProfile(showFeedback: true),
      _loadVIPStatus(showFeedback: true),
    ]);
  }

  /// 注册 WebSocket 事件监听器，实时更新统计数据
  ///
  /// 监听事件包括：新石头、纸船增删、涟漪增删、断线重连
  void _setupWebSocketListeners() async {
    final userProvider = Provider.of<UserProvider>(context, listen: false);
    try {
      await _wsManager.connect();
      if (!mounted) return;

      _currentUserId = userProvider.userId ?? await StorageUtil.getUserId();

      if (!mounted) return;
      for (final event in _statsEvents) {
        _wsManager.on(event, _onStatsEvent);
      }
      _wsManager.on('reconnected', _onReconnected);
    } catch (error, stackTrace) {
      reportAppError(
        error,
        stackTrace,
        'ProfileScreen._setupWebSocketListeners',
      );
    }
  }

  void _onStatsEvent(Map<String, dynamic> data) {
    if (mounted && _shouldRefreshStatsForEvent(data)) {
      unawaited(_loadUserStats(silent: true));
    }
  }

  void _onReconnected(Map<String, dynamic> _) {
    if (mounted) unawaited(_refreshAll());
  }

  void _removeWebSocketListeners() {
    for (final event in _statsEvents) {
      _wsManager.off(event, _onStatsEvent);
    }
    _wsManager.off('reconnected', _onReconnected);
  }

  @override
  void dispose() {
    _removeWebSocketListeners();
    super.dispose();
  }

  /// 从本地存储读取用户名和昵称
  Future<void> _loadUserInfo({bool showFeedback = false}) async {
    try {
      final username = await StorageUtil.getUsername();
      final nickname = await StorageUtil.getNickname();
      if (mounted) {
        setState(() {
          _username = username;
          _nickname = nickname;
        });
      }
    } catch (error, stackTrace) {
      reportAppError(error, stackTrace, 'ProfileScreen._loadUserInfo');
      if (showFeedback && mounted) {
        _showMessage('读取本地用户信息失败，请稍后重试');
      }
    }
  }

  /// 加载用户统计数据（投石数、收发纸船数、相伴天数）
  ///
  /// [silent] 为 true 时不显示加载状态，用于后台静默刷新
  Future<void> _loadUserStats({bool silent = false}) async {
    final userProvider = Provider.of<UserProvider>(context, listen: false);
    try {
      final token = await StorageUtil.getToken();
      final userId = userProvider.userId ?? await StorageUtil.getUserId();
      _currentUserId = userId;
      if (token == null || userId == null || userId.isEmpty) {
        reportAppError(
          StateError('缺少有效登录态，无法加载个人统计'),
          StackTrace.current,
          'ProfileScreen._loadUserStats',
        );
        if (!silent && mounted) {
          _showMessage('登录状态异常，请重新进入页面');
        }
        if (mounted) {
          setState(() => _statsErrorMessage = '登录状态异常，无法刷新个人统计');
        }
        return;
      }

      final result = await _userService.getUserStats(userId);
      if (result['success'] != true) {
        final message = _resolveMessage(result, '加载个人统计失败');
        reportAppError(
          StateError(message),
          StackTrace.current,
          'ProfileScreen._loadUserStats',
        );
        if (!silent && mounted) {
          _showMessage(message);
        }
        if (mounted) {
          setState(() => _statsErrorMessage = message);
        }
        return;
      }

      final payload = result['data'];
      if (payload is! Map) {
        reportAppError(
          StateError('个人统计响应缺少 data 对象'),
          StackTrace.current,
          'ProfileScreen._loadUserStats',
        );
        if (!silent && mounted) {
          _showMessage('加载个人统计失败，请稍后重试');
        }
        if (mounted) {
          setState(() => _statsErrorMessage = '加载个人统计失败，请稍后重试');
        }
        return;
      }

      if (mounted) {
        setState(
          () {
            _stats = Map<String, dynamic>.from(payload.cast<String, dynamic>());
            _statsErrorMessage = null;
          },
        );
      }
    } catch (error, stackTrace) {
      reportAppError(error, stackTrace, 'ProfileScreen._loadUserStats');
      if (mounted) {
        setState(() => _statsErrorMessage = '加载个人统计失败，请稍后重试');
      }
      if (!silent && mounted) {
        _showMessage('加载个人统计失败，请稍后重试');
      }
    }
  }

  /// 从后端拉取完整用户资料（头像、签名等），并同步昵称到本地存储
  Future<void> _loadFullProfile({bool showFeedback = false}) async {
    try {
      final result = await _accountService.getAccountInfo();
      final payload = result['data'];
      if (payload is! Map) {
        reportAppError(
          StateError('个人资料响应缺少 data 对象'),
          StackTrace.current,
          'ProfileScreen._loadFullProfile',
        );
        if (showFeedback && mounted) {
          _showMessage('加载个人资料失败，请稍后重试');
        }
        if (mounted) {
          setState(() => _profileErrorMessage = '加载个人资料失败，请稍后重试');
        }
        return;
      }

      final userData =
          Map<String, dynamic>.from(payload.cast<String, dynamic>());
      final resolvedNickname = userData['nickname']?.toString().trim();
      final resolvedUsername = userData['username']?.toString().trim();
      if ((resolvedNickname == null || resolvedNickname.isEmpty) &&
          (resolvedUsername == null || resolvedUsername.isEmpty)) {
        const message = '个人资料响应缺少 username 或 nickname';
        reportAppError(
          StateError(message),
          StackTrace.current,
          'ProfileScreen._loadFullProfile',
        );
        if (showFeedback && mounted) {
          _showMessage(message);
        }
        if (mounted) {
          setState(() => _profileErrorMessage = message);
        }
        return;
      }
      final resolvedAvatarUrl = userData['avatar_url']?.toString().trim();
      final resolvedBio = userData['bio']?.toString();
      if (resolvedNickname != null && resolvedNickname.isNotEmpty) {
        await StorageUtil.saveNickname(resolvedNickname);
      }

      if (!mounted) return;
      setState(() {
        _username =
            resolvedUsername?.isNotEmpty == true ? resolvedUsername : null;
        _avatarUrl = resolvedAvatarUrl != null && resolvedAvatarUrl.isNotEmpty
            ? resolvedAvatarUrl
            : null;
        _bio = resolvedBio;
        _nickname =
            resolvedNickname?.isNotEmpty == true ? resolvedNickname : null;
        _profileErrorMessage = null;
      });
      Provider.of<UserProvider>(context, listen: false).updateUser(
        nickname:
            resolvedNickname?.isNotEmpty == true ? resolvedNickname : null,
        avatarUrl: resolvedAvatarUrl,
        bio: resolvedBio,
      );
    } catch (error, stackTrace) {
      reportAppError(error, stackTrace, 'ProfileScreen._loadFullProfile');
      final message = _extractErrorMessage(error, '加载个人资料失败，请稍后重试');
      if (mounted) {
        setState(() => _profileErrorMessage = message);
      }
      if (showFeedback && mounted) {
        _showMessage(message);
      }
    }
  }

  /// 从相册选取图片并上传为头像，成功后同步到 UserProvider
  Future<void> _pickAndUploadAvatar() async {
    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 85,
      );

      if (image == null) return;

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('正在上传头像...')),
      );

      final file = File(image.path);
      final fileSize = await file.length();
      final result = await _accountService.uploadAvatar(
        file,
        filename: file.path.split('/').last,
        fileSize: fileSize,
      );

      final payload = result['data'];
      if (payload is! Map) {
        reportAppError(
          StateError('头像上传成功但响应缺少 data 对象'),
          StackTrace.current,
          'ProfileScreen._pickAndUploadAvatar',
        );
        if (mounted) {
          _showMessage('头像更新失败，请稍后重试');
        }
        return;
      }

      final data = Map<String, dynamic>.from(payload.cast<String, dynamic>());
      final avatarUrl =
          data['avatar_url']?.toString() ?? data['avatarUrl']?.toString();
      if (avatarUrl == null || avatarUrl.isEmpty) {
        final message = _resolveMessage(result, '头像上传成功但未返回头像地址');
        reportAppError(
          StateError(message),
          StackTrace.current,
          'ProfileScreen._pickAndUploadAvatar',
        );
        if (mounted) {
          _showMessage(message);
        }
        return;
      }

      if (mounted) {
        setState(() {
          _avatarUrl = avatarUrl;
        });
        Provider.of<UserProvider>(context, listen: false)
            .updateUser(avatarUrl: avatarUrl);
        _showMessage('头像更新成功');
      }
    } catch (error, stackTrace) {
      reportAppError(error, stackTrace, 'ProfileScreen._pickAndUploadAvatar');
      final message = _extractErrorMessage(error, '选择或上传图片失败，请稍后重试');
      if (mounted) {
        _showMessage(message);
      }
    }
  }

  /// 弹出个性签名编辑弹窗，保存后同步到后端和 UserProvider
  void _showEditBioDialog() {
    final controller = TextEditingController(text: _bio ?? '');
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('编辑个性签名'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            hintText: '写下你的心情...',
            border: OutlineInputBorder(),
          ),
          maxLines: 3,
          maxLength: 100,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () async {
              final newBio = controller.text.trim();
              Navigator.pop(context);

              if (newBio == _bio) return;

              final messenger = ScaffoldMessenger.of(context);
              final userProvider =
                  Provider.of<UserProvider>(context, listen: false);
              final success = await userProvider.updateProfile(bio: newBio);

              if (mounted) {
                if (success) {
                  setState(() {
                    _bio = userProvider.user?.bio;
                  });
                  messenger.showSnackBar(
                    const SnackBar(content: Text('签名已更新')),
                  );
                } else {
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text(userProvider.errorMessage ?? '更新失败，请稍后重试'),
                    ),
                  );
                }
              }
            },
            child: const Text('保存'),
          ),
        ],
      ),
    ).then((_) => controller.dispose());
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasAvatar = _avatarUrl?.trim().isNotEmpty == true;
    final stonesCount = _statText('stones_count');
    final boatsReceived = _statText('boats_received');
    final boatsSent = _statText('boats_sent');
    final joinDaysValue = _extractIntField('join_days');
    final joinDays = joinDaysValue == null ? '—' : '$joinDaysValue天';
    final displayName = (_nickname?.trim().isNotEmpty == true)
        ? _nickname!
        : (_username?.trim().isNotEmpty == true)
            ? _username!
            : (_profileErrorMessage != null ? '资料未加载' : '未命名旅人');
    final bioText =
        _bio ?? (_profileErrorMessage != null ? '个人资料暂未刷新' : '点击添加个性签名...');

    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final colorScheme = Theme.of(context).colorScheme;
    final themeProvider = context.watch<ThemeProvider>();

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: LakeTopDock(
        title: '倒影',
        actions: [
          LakeDockActionButton(
            tooltip: isDark ? '切换浅色模式' : '切换深色模式',
            icon: isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
            onPressed: () => themeProvider.toggleTheme(),
          ),
          LakeDockActionButton(
            tooltip: '刷新资料',
            icon: Icons.refresh_rounded,
            onPressed: _refreshAll,
          ),
        ],
      ),
      body: Stack(
        children: [
          // 全景开放湖面背景（无卡片倒影空间）
          const Positioned.fill(
            child: WaterBackground(showHorizon: true, horizonRatio: 0.255),
          ),

          // 内容区域
          RefreshIndicator(
            onRefresh: _refreshAll,
            color: colorScheme.primary,
            backgroundColor: isDark ? AppTheme.nightSurface : Colors.white,
            child: ListView(
              padding: EdgeInsets.only(
                top: MediaQuery.of(context).padding.top +
                    kLakeTopDockHeight +
                    14,
                bottom: 104,
                left: 16,
                right: 16,
              ),
              children: [
                if (_statsErrorMessage != null ||
                    _profileErrorMessage != null ||
                    _vipErrorMessage != null)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppTheme.warningColor
                          .withValues(alpha: isDark ? 0.16 : 0.12),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: AppTheme.warningColor.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.warning_amber_rounded,
                                size: 18, color: AppTheme.warningColor),
                            const SizedBox(width: 8),
                            Text(
                              '部分资料未刷新',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: titleColor,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        if (_profileErrorMessage != null)
                          Text(_profileErrorMessage!,
                              style:
                                  TextStyle(color: subtitleColor, fontSize: 13)),
                        if (_statsErrorMessage != null)
                          Text(_statsErrorMessage!,
                              style:
                                  TextStyle(color: subtitleColor, fontSize: 13)),
                        if (_vipErrorMessage != null)
                          Text(_vipErrorMessage!,
                              style:
                                  TextStyle(color: subtitleColor, fontSize: 13)),
                      ],
                    ),
                  ),
                // 开放湖面个人倒影头部（无外框卡片：头像直接悬浮在天水地平线之上）
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 22, 8, 18),
                  child: Column(
                    children: [
                      GestureDetector(
                        onTap: _pickAndUploadAvatar,
                        child: Stack(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isDark
                                    ? const Color(0xFF152540)
                                        .withValues(alpha: 0.85)
                                    : Colors.white.withValues(alpha: 0.85),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFF1D4ED8)
                                        .withValues(alpha: isDark ? 0.35 : 0.20),
                                    blurRadius: 18,
                                    offset: const Offset(0, 6),
                                  ),
                                ],
                              ),
                              child: Container(
                                padding: const EdgeInsets.all(2.5),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: LinearGradient(
                                    colors: [
                                      colorScheme.primary
                                          .withValues(alpha: 0.90),
                                      AppTheme.tertiaryColor,
                                    ],
                                  ),
                                ),
                                child: CircleAvatar(
                                  radius: 40,
                                  backgroundColor: colorScheme.primaryContainer,
                                  backgroundImage: hasAvatar
                                      ? NetworkImage(_avatarUrl!)
                                      : null,
                                  child: !hasAvatar
                                      ? Icon(Icons.person_rounded,
                                          size: 40, color: colorScheme.primary)
                                      : null,
                                ),
                              ),
                            ),
                            Positioned(
                              right: 2,
                              bottom: 2,
                              child: Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: colorScheme.primary,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: isDark
                                        ? AppTheme.nightSurface
                                        : Colors.white,
                                    width: 2,
                                  ),
                                ),
                                child: Icon(
                                  Icons.camera_alt_rounded,
                                  size: 13,
                                  color: colorScheme.onPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      GestureDetector(
                        onTap: _showEditNicknameDialog,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              displayName,
                              style: TextStyle(
                                fontSize: 21,
                                fontWeight: FontWeight.w700,
                                color: titleColor,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Icon(Icons.edit_outlined,
                                size: 16, color: subtitleColor),
                          ],
                        ),
                      ),
                      const SizedBox(height: 5),
                      GestureDetector(
                        onTap: _showEditBioDialog,
                        child: Text(
                          bioText,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13.5,
                            color: subtitleColor,
                            fontStyle: _bio == null
                                ? FontStyle.italic
                                : FontStyle.normal,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // 轻盈单行水玻璃统计条（替代 4 张方块卡片）
                ClipRRect(
                  borderRadius: BorderRadius.circular(22),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.06)
                            : Colors.white.withValues(alpha: 0.46),
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(
                          color: Colors.white
                              .withValues(alpha: isDark ? 0.12 : 0.78),
                          width: 0.9,
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: _buildStatCard(
                              context,
                              '投石',
                              stonesCount,
                              Icons.water_drop_outlined,
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const MyStonesScreen(),
                                ),
                              ),
                            ),
                          ),
                          _buildStatDivider(isDark),
                          Expanded(
                            child: _buildStatCard(
                              context,
                              '收到纸船',
                              boatsReceived,
                              Icons.sailing_outlined,
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const ReceivedBoatsScreen(),
                                ),
                              ),
                            ),
                          ),
                          _buildStatDivider(isDark),
                          Expanded(
                            child: _buildStatCard(
                              context,
                              '发送纸船',
                              boatsSent,
                              Icons.send_outlined,
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const MyBoatsScreen(),
                                ),
                              ),
                            ),
                          ),
                          _buildStatDivider(isDark),
                          Expanded(
                            child: _buildStatCard(
                              context,
                              '相伴',
                              joinDays,
                              Icons.favorite_outline_rounded,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 18),

                // 无卡片开放功能列表
                Column(
                    children: [
                      ListTile(
                        leading: Icon(
                            !_vipStatusLoaded
                                ? Icons.help_outline
                                : _hasLight
                                    ? Icons.lightbulb
                                    : Icons.lightbulb_outline,
                            color: !_vipStatusLoaded
                                ? Colors.orange
                                : _hasLight
                                    ? AppTheme.vipGold
                                    : subtitleColor),
                        title: Text(
                          _vipErrorMessage != null
                              ? '灯火状态未刷新'
                              : (_hasLight ? '灯已点亮' : '灯火'),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_hasLight && _vipDaysLeft != null)
                              Text(
                                '余${_vipDaysLeft!}天',
                                style: TextStyle(
                                    fontSize: 12.5, color: subtitleColor),
                              ),
                            const SizedBox(width: 4),
                            Icon(Icons.chevron_right_rounded,
                                color: subtitleColor),
                          ],
                        ),
                        onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const VIPScreen())),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: Icon(Icons.calendar_month_outlined,
                            color: colorScheme.primary),
                        title: const Text('情绪日历'),
                        trailing: Icon(Icons.chevron_right_rounded,
                            color: subtitleColor),
                        onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const EmotionCalendarScreen())),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: Icon(Icons.show_chart_rounded,
                            color: colorScheme.primary),
                        title: const Text('情绪趋势'),
                        trailing: Icon(Icons.chevron_right_rounded,
                            color: subtitleColor),
                        onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const EmotionTrendsScreen())),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: Icon(Icons.grid_view_rounded,
                            color: colorScheme.primary),
                        title: const Text('情绪热力图'),
                        trailing: Icon(Icons.chevron_right_rounded,
                            color: subtitleColor),
                        onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const EmotionHeatmapScreen())),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: Icon(Icons.water_outlined,
                            color: colorScheme.primary),
                        title: const Text('我的涟漪'),
                        trailing: Icon(Icons.chevron_right_rounded,
                            color: subtitleColor),
                        onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const MyRipplesScreen())),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.lightbulb_outline,
                            color: AppTheme.accentColor),
                        title: const Text('守护者'),
                        trailing: Icon(Icons.chevron_right_rounded,
                            color: subtitleColor),
                        onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const GuardianScreen())),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.spa_outlined,
                            color: AppTheme.successColor),
                        title: const Text('安全港湾'),
                        trailing: Icon(Icons.chevron_right_rounded,
                            color: subtitleColor),
                        onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const SafeHarborScreen())),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: Icon(Icons.psychology_outlined,
                            color: colorScheme.primary),
                        title: const Text('心理咨询'),
                        trailing: Icon(Icons.chevron_right_rounded,
                            color: subtitleColor),
                        onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const ConsultationScreen())),
                      ),
                    ],
                  ),
                const SizedBox(height: 16),

                // 设置（开放列表）
                Padding(
                  padding: const EdgeInsets.only(left: 16, bottom: 4),
                  child: Text(
                    '设置',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: subtitleColor,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
                Column(
                    children: [
                      SwitchListTile(
                        secondary: Icon(
                          isDark
                              ? Icons.dark_mode_outlined
                              : Icons.light_mode_outlined,
                          color: colorScheme.primary,
                        ),
                        title: const Text('深色模式'),
                        value: isDark,
                        onChanged: (_) => themeProvider.toggleTheme(),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: Icon(Icons.notifications_outlined,
                            color: colorScheme.primary),
                        title: const Text('消息通知'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const NotificationScreen())),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.shield_outlined,
                            color: AppTheme.skyBlue),
                        title: const Text('隐私与安全'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const PrivacySettingsScreen())),
                      ),
                      const Divider(height: 1),
                      if (!kIsWeb && Platform.isAndroid) ...[
                        const AppUpdateTile(),
                        const Divider(height: 1),
                      ],
                      ListTile(
                        leading: const Icon(Icons.help_outline,
                            color: AppTheme.skyBlue),
                        title: const Text('帮助与反馈'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const HelpScreen())),
                      ),
                    ],
                  ),
                const SizedBox(height: 12),

                // 账号
                Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.logout,
                            color: AppTheme.errorColor),
                        title: const Text('退出登录',
                            style: TextStyle(color: AppTheme.errorColor)),
                        trailing: const Icon(Icons.chevron_right,
                            color: AppTheme.errorColor),
                        onTap: () async {
                          final confirm = await showDialog<bool>(
                            context: context,
                            builder: (context) => AlertDialog(
                              title: const Text('退出登录'),
                              content: const Text('确定要退出当前账号吗？'),
                              actions: [
                                TextButton(
                                  onPressed: () =>
                                      Navigator.pop(context, false),
                                  child: const Text('取消'),
                                ),
                                TextButton(
                                  onPressed: () => Navigator.pop(context, true),
                                  child: const Text(
                                    '确定',
                                    style:
                                        TextStyle(color: AppTheme.errorColor),
                                  ),
                                ),
                              ],
                            ),
                          );

                          if (confirm == true && context.mounted) {
                            // 先移除 WebSocket 监听器
                            _removeWebSocketListeners();

                            // 断开 WebSocket
                            _wsManager.disconnect();

                            // 清除用户状态与本地凭证
                            if (context.mounted) {
                              await Provider.of<UserProvider>(context,
                                      listen: false)
                                  .logout();
                            }

                            // 跳转到登录页面
                            if (context.mounted) {
                              context.go('/auth');
                            }
                          }
                        },
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatDivider(bool isDark) {
    return Container(
      width: 1,
      height: 28,
      color: (isDark ? Colors.white : const Color(0xFF2563C4))
          .withValues(alpha: isDark ? 0.10 : 0.12),
    );
  }

  /// 构建开放水玻璃统计条中的单项数据
  Widget _buildStatCard(
      BuildContext context, String label, String value, IconData icon,
      {VoidCallback? onTap}) {
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);

    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: titleColor,
              fontWeight: FontWeight.w700,
              fontSize: 18,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: subtitleColor,
              fontSize: 11.5,
            ),
          ),
        ],
      ),
    );

    if (onTap != null) {
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: content,
      );
    }
    return content;
  }

  /// 弹出昵称修改弹窗，保存后同步到后端、本地存储和 UserProvider
  void _showEditNicknameDialog() {
    final controller = TextEditingController(text: _nickname ?? '');

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('修改昵称'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            labelText: '新昵称',
            hintText: '请输入新昵称',
          ),
          maxLength: 20,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () async {
              final newNickname = controller.text.trim();
              final messenger = ScaffoldMessenger.of(context);
              final navigator = Navigator.of(context);

              if (newNickname.isEmpty) {
                messenger.showSnackBar(
                  const SnackBar(content: Text('昵称不能为空')),
                );
                return;
              }

              navigator.pop();

              // 调用更新昵称API
              final userProvider =
                  Provider.of<UserProvider>(context, listen: false);
              final success = await userProvider.updateNickname(newNickname);

              if (!mounted) return;

              if (success) {
                final savedNickname =
                    userProvider.nickname?.trim().isNotEmpty == true
                        ? userProvider.nickname!.trim()
                        : newNickname;
                if (mounted) {
                  setState(() {
                    _nickname = savedNickname;
                  });
                  if (mounted) {
                    messenger.showSnackBar(
                      const SnackBar(content: Text('昵称修改成功')),
                    );
                  }
                }
              } else {
                messenger.showSnackBar(
                  SnackBar(
                    content: Text(userProvider.errorMessage ?? '修改失败，请稍后重试'),
                  ),
                );
              }
            },
            child: const Text('确定'),
          ),
        ],
      ),
    ).then((_) => controller.dispose());
  }
}

