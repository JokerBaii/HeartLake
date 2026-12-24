// 个人资料界面
//
// 展示用户信息、统计数据和个人中心功能入口。

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
import 'login_devices_screen.dart';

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
  bool _deviceBound = false;
  bool _bindingDevice = false;
  bool _publicIdentityDefault = true;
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
    _loadIdentityAndDeviceState();
    _setupWebSocketListeners();
  }

  Future<void> _loadIdentityAndDeviceState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final defaultAnonymous = prefs.getBool('publish_default_anonymous') ?? false;
      final bound = await StorageUtil.isHardwareBound();
      if (mounted) {
        setState(() {
          _publicIdentityDefault = !defaultAnonymous;
          _deviceBound = bound;
        });
      }
      // 未绑定且支持硬件标识时，静默尝试绑定（不覆盖他人账号）
      if (!bound) {
        final hw = await StorageUtil.hardwareDeviceBinding();
        if (hw != null) {
          final res = await _accountService.bindCurrentDevice(force: false);
          if (mounted && res['success'] == true) {
            setState(() => _deviceBound = true);
          }
        }
      }
    } catch (_) {}
  }

  Future<void> _togglePublicIdentityDefault(bool value) async {
    setState(() => _publicIdentityDefault = value);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('publish_default_anonymous', !value);
    } catch (_) {}
  }

  Future<void> _bindThisDevice() async {
    if (_bindingDevice) return;
    setState(() => _bindingDevice = true);
    try {
      var res = await _accountService.bindCurrentDevice(force: false);
      if (!mounted) return;
      if (res['success'] != true &&
          (res['status_code'] == 409 ||
              (res['message']?.toString().contains('已绑定其他') ?? false))) {
        final confirm = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('换绑当前设备'),
            content: const Text('这台设备之前绑定过另一个账号，是否改为绑定当前账号？绑定后卸载重装将直接登录当前账号。'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('确认绑定'),
              ),
            ],
          ),
        );
        if (confirm != true || !mounted) return;
        res = await _accountService.bindCurrentDevice(force: true);
      }
      if (!mounted) return;
      if (res['success'] == true) {
        setState(() => _deviceBound = true);
        _showMessage('已绑定本机，卸载重装可直接登录');
      } else {
        _showMessage(res['message']?.toString() ?? '绑定设备失败，请稍后重试');
      }
    } catch (error) {
      if (mounted) {
        _showMessage(_extractErrorMessage(error, '绑定设备失败，请稍后重试'));
      }
    } finally {
      if (mounted) setState(() => _bindingDevice = false);
    }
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
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map) {
        final msg = data['message']?.toString().trim();
        if (msg != null && msg.isNotEmpty) return msg;
      }
      return fallback;
    }
    final raw = error
        .toString()
        .replaceFirst(RegExp(r'^Bad state:\s*'), '')
        .replaceFirst(RegExp(r'^Exception:\s*'), '')
        .trim();
    if (raw.isEmpty ||
        raw.contains('DioException') ||
        raw.contains('SocketException') ||
        raw.contains('HttpException') ||
        raw.contains('FormatException')) {
      return fallback;
    }
    return raw;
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
        reportAppError(
          StateError('vip status payload missing data'),
          StackTrace.current,
          'ProfileScreen._loadVIPStatus',
        );
        if (showFeedback && mounted) {
          _showMessage('灯火信息暂时未能更新，请稍后再试');
        }
        if (mounted) {
          setState(() {
            _vipStatusLoaded = false;
            _vipErrorMessage = null;
          });
        }
        return;
      }

      final payload =
          Map<String, dynamic>.from(rawPayload.cast<String, dynamic>());
      final isVip = payload['is_vip'];
      final daysLeft = _extractVipDaysLeft(payload['days_left']);
      if (isVip is! bool || daysLeft == null) {
        reportAppError(
          StateError('vip status missing fields'),
          StackTrace.current,
          'ProfileScreen._loadVIPStatus',
        );
        if (showFeedback && mounted) {
          _showMessage('灯火信息暂时未能更新，请稍后再试');
        }
        if (mounted) {
          setState(() {
            _vipStatusLoaded = false;
            _vipErrorMessage = null;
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
          StateError('missing auth session for stats'),
          StackTrace.current,
          'ProfileScreen._loadUserStats',
        );
        if (!silent && mounted) {
          _showMessage('请重新登录后查看记录');
        }
        return;
      }

      final result = await _userService.getUserStats(userId);
      if (result['success'] != true) {
        final message = _resolveMessage(result, '暂时未能更新记录');
        reportAppError(
          StateError(message),
          StackTrace.current,
          'ProfileScreen._loadUserStats',
        );
        if (!silent && mounted) {
          _showMessage(message);
        }
        return;
      }

      final payload = result['data'];
      if (payload is! Map) {
        reportAppError(
          StateError('stats payload missing data'),
          StackTrace.current,
          'ProfileScreen._loadUserStats',
        );
        if (!silent && mounted) {
          _showMessage('暂时未能更新记录，请稍后再试');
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
          StateError('account info payload missing data'),
          StackTrace.current,
          'ProfileScreen._loadFullProfile',
        );
        if (showFeedback && mounted) {
          _showMessage('资料暂时未能更新，请稍后再试');
        }
        return;
      }

      final userData =
          Map<String, dynamic>.from(payload.cast<String, dynamic>());
      final resolvedNickname = userData['nickname']?.toString().trim();
      final resolvedUsername = userData['username']?.toString().trim();
      if ((resolvedNickname == null || resolvedNickname.isEmpty) &&
          (resolvedUsername == null || resolvedUsername.isEmpty)) {
        reportAppError(
          StateError('account info missing name'),
          StackTrace.current,
          'ProfileScreen._loadFullProfile',
        );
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

  /// 弹出头像来源选择（相册 / 拍照）并上传更新
  Future<void> _pickAndUploadAvatar() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        final isDark = Theme.of(sheetCtx).brightness == Brightness.dark;
        final titleColor = AppTheme.adaptiveTitleColor(sheetCtx);
        final accent =
            isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
        return Container(
          padding: EdgeInsets.fromLTRB(
            20,
            14,
            20,
            MediaQuery.of(sheetCtx).padding.bottom + 18,
          ),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF101C30) : const Color(0xFFFAFBFD),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: Icon(Icons.photo_library_outlined, color: accent),
                title: Text('从相册选择头像', style: TextStyle(color: titleColor)),
                onTap: () => Navigator.pop(sheetCtx, ImageSource.gallery),
              ),
              ListTile(
                leading: Icon(Icons.photo_camera_outlined, color: accent),
                title: Text('拍照更换头像', style: TextStyle(color: titleColor)),
                onTap: () => Navigator.pop(sheetCtx, ImageSource.camera),
              ),
            ],
          ),
        );
      },
    );
    if (source == null || !mounted) return;

    try {
      final XFile? image = await _picker.pickImage(
        source: source,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 85,
      );

      if (image == null) return;

      if (!mounted) return;
      _showMessage('正在上传头像…');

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
          StateError('avatar upload missing data'),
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
        reportAppError(
          StateError('avatar upload missing url'),
          StackTrace.current,
          'ProfileScreen._pickAndUploadAvatar',
        );
        if (mounted) {
          _showMessage('头像更新失败，请稍后重试');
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
        fit: StackFit.expand,
        children: [
          // 全景开放湖面背景（无卡片倒影空间）
          const Positioned.fill(
            child: WaterBackground(showHorizon: true, horizonRatio: 0.255, scene: LakeBackdropStyle.xiaowu),
          ),

          // 内容区域
          RefreshIndicator(
            onRefresh: _refreshAll,
            color: colorScheme.primary,
            backgroundColor: isDark ? AppTheme.nightSurface : Colors.white,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              padding: EdgeInsets.only(
                top: MediaQuery.of(context).padding.top +
                    kLakeTopDockHeight +
                    14,
                bottom: 112,
                left: 20,
                right: 20,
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
                          .withValues(alpha: isDark ? 0.16 : 0.10),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: AppTheme.warningColor.withValues(alpha: 0.30),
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
                              '暂时未能更新全部资料，下拉可重试',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: titleColor,
                                fontSize: 13.5,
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
                // 开放湖面个人倒影头部
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 18, 8, 20),
                  child: Column(
                    children: [
                      GestureDetector(
                        onTap: _pickAndUploadAvatar,
                        child: Stack(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isDark
                                    ? const Color(0xFF132238)
                                    : const Color(0xFFFAFBFD),
                                border: Border.all(
                                  color: colorScheme.primary
                                      .withValues(alpha: isDark ? 0.45 : 0.32),
                                  width: 1.5,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: (isDark
                                            ? Colors.black
                                            : const Color(0xFF1E3E66))
                                        .withValues(alpha: isDark ? 0.30 : 0.10),
                                    blurRadius: 16,
                                    offset: const Offset(0, 5),
                                  ),
                                ],
                              ),
                              child: CircleAvatar(
                                radius: 40,
                                backgroundColor: colorScheme.primaryContainer,
                                backgroundImage: hasAvatar
                                    ? NetworkImage(_avatarUrl!)
                                    : null,
                                child: !hasAvatar
                                    ? Icon(Icons.person_rounded,
                                        size: 38, color: colorScheme.primary)
                                    : null,
                              ),
                            ),
                            Positioned(
                              right: 2,
                              bottom: 2,
                              child: Container(
                                padding: const EdgeInsets.all(5.5),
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
                                  size: 12.5,
                                  color: colorScheme.onPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF0B172A).withValues(alpha: 0.68)
                              : const Color(0xFFFAFBFD).withValues(alpha: 0.78),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: isDark
                                ? const Color(0xFFA8CCF0)
                                    .withValues(alpha: 0.18)
                                : Colors.white.withValues(alpha: 0.72),
                            width: 0.85,
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            GestureDetector(
                              onTap: _showEditNicknameDialog,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    displayName,
                                    style: TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w700,
                                      color: titleColor,
                                      letterSpacing: 0.3,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Icon(Icons.edit_outlined,
                                      size: 14.5, color: subtitleColor),
                                ],
                              ),
                            ),
                            const SizedBox(height: 4),
                            GestureDetector(
                              onTap: _showEditBioDialog,
                              child: Text(
                                bioText,
                                textAlign: TextAlign.center,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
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
                    ],
                  ),
                ),

                // 半透宣纸质感单行统计条（透出湖山画卷，零 BackdropFilter 开销）
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF0D1B30).withValues(alpha: 0.70)
                        : const Color(0xFFFAFBFD).withValues(alpha: 0.76),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isDark
                          ? const Color(0xFFA8CCF0).withValues(alpha: 0.16)
                          : Colors.white.withValues(alpha: 0.58),
                      width: 0.85,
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
                const SizedBox(height: 22),

                // 分组一：心绪印记
                _buildSectionHeader(context, '心绪印记'),
                _buildGroupedSection(
                  context,
                  isDark,
                  [
                    _buildMenuRow(
                      context,
                      icon: Icons.calendar_month_outlined,
                      iconColor: colorScheme.primary,
                      title: '情绪日历',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const EmotionCalendarScreen()),
                      ),
                    ),
                    _buildMenuRow(
                      context,
                      icon: Icons.show_chart_rounded,
                      iconColor: colorScheme.primary,
                      title: '情绪趋势',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const EmotionTrendsScreen()),
                      ),
                    ),
                    _buildMenuRow(
                      context,
                      icon: Icons.grid_view_rounded,
                      iconColor: colorScheme.primary,
                      title: '情绪热力图',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const EmotionHeatmapScreen()),
                      ),
                    ),
                    _buildMenuRow(
                      context,
                      icon: Icons.water_outlined,
                      iconColor: colorScheme.primary,
                      title: '我的涟漪',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const MyRipplesScreen()),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // 分组二：湖畔守护
                _buildSectionHeader(context, '湖畔守护'),
                _buildGroupedSection(
                  context,
                  isDark,
                  [
                    _buildMenuRow(
                      context,
                      icon: !_vipStatusLoaded
                          ? Icons.help_outline_rounded
                          : (_hasLight
                              ? Icons.lightbulb_rounded
                              : Icons.lightbulb_outline_rounded),
                      iconColor: !_vipStatusLoaded
                          ? AppTheme.warningColor
                          : (_hasLight
                              ? AppTheme.vipGold
                              : colorScheme.primary),
                      title: _hasLight ? '灯已点亮' : '灯火计划',
                      trailingText: (_hasLight && _vipDaysLeft != null)
                          ? '余${_vipDaysLeft!}天'
                          : null,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const VIPScreen()),
                      ),
                    ),
                    _buildMenuRow(
                      context,
                      icon: Icons.volunteer_activism_outlined,
                      iconColor: AppTheme.accentColor,
                      title: '守护者',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const GuardianScreen()),
                      ),
                    ),
                    _buildMenuRow(
                      context,
                      icon: Icons.spa_outlined,
                      iconColor: AppTheme.successColor,
                      title: '安全港湾',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const SafeHarborScreen()),
                      ),
                    ),
                    _buildMenuRow(
                      context,
                      icon: Icons.psychology_outlined,
                      iconColor: colorScheme.primary,
                      title: '心理咨询',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const ConsultationScreen()),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // 分组三：偏好与安全
                _buildSectionHeader(context, '偏好与安全'),
                _buildGroupedSection(
                  context,
                  isDark,
                  [
                    _buildMenuRow(
                      context,
                      icon: Icons.landscape_outlined,
                      iconColor: colorScheme.primary,
                      title: '湖景画卷',
                      trailingText: themeProvider.backdropStyle.label,
                      onTap: () => _showBackdropPicker(context, themeProvider),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 6),
                      child: Row(
                        children: [
                          _buildRowIconBadge(
                            Icons.person_outline_rounded,
                            colorScheme.primary,
                            isDark,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              '投石公开网名与头像',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w500,
                                color: titleColor,
                              ),
                            ),
                          ),
                          Switch.adaptive(
                            value: _publicIdentityDefault,
                            activeTrackColor: colorScheme.primary,
                            onChanged: _togglePublicIdentityDefault,
                          ),
                        ],
                      ),
                    ),
                    _buildMenuRow(
                      context,
                      icon: _deviceBound
                          ? Icons.verified_user_outlined
                          : Icons.phonelink_lock_outlined,
                      iconColor: _deviceBound
                          ? AppTheme.successColor
                          : colorScheme.primary,
                      title: '本机设备绑定',
                      trailingText: _bindingDevice
                          ? '绑定中…'
                          : (_deviceBound ? '已绑定 · 重装直登' : '点击绑定'),
                      onTap: _bindThisDevice,
                    ),
                    _buildMenuRow(
                      context,
                      icon: Icons.devices_outlined,
                      iconColor: colorScheme.primary,
                      title: '登录设备管理',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const LoginDevicesScreen()),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 6),
                      child: Row(
                        children: [
                          _buildRowIconBadge(
                            isDark
                                ? Icons.dark_mode_outlined
                                : Icons.light_mode_outlined,
                            colorScheme.primary,
                            isDark,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              '深色模式',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w500,
                                color: titleColor,
                              ),
                            ),
                          ),
                          Switch.adaptive(
                            value: isDark,
                            activeTrackColor: colorScheme.primary,
                            onChanged: (_) => themeProvider.toggleTheme(),
                          ),
                        ],
                      ),
                    ),
                    _buildMenuRow(
                      context,
                      icon: Icons.notifications_outlined,
                      iconColor: colorScheme.primary,
                      title: '消息通知',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const NotificationScreen()),
                      ),
                    ),
                    _buildMenuRow(
                      context,
                      icon: Icons.shield_outlined,
                      iconColor: colorScheme.primary,
                      title: '隐私与安全',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const PrivacySettingsScreen()),
                      ),
                    ),
                    if (!kIsWeb && Platform.isAndroid) const AppUpdateTile(),
                    _buildMenuRow(
                      context,
                      icon: Icons.help_outline_rounded,
                      iconColor: colorScheme.primary,
                      title: '帮助与反馈',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const HelpScreen()),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // 退出登录（克制独立宣纸条）
                _buildGroupedSection(
                  context,
                  isDark,
                  [
                    InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: _confirmLogout,
                      child: const Padding(
                        padding: EdgeInsets.symmetric(vertical: 14),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.logout_rounded,
                              size: 18,
                              color: AppTheme.sealVermilion,
                            ),
                            SizedBox(width: 8),
                            Text(
                              '退出登录',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.sealVermilion,
                                letterSpacing: 0.6,
                              ),
                            ),
                          ],
                        ),
                      ),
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

  void _showBackdropPicker(
    BuildContext context,
    ThemeProvider themeProvider,
  ) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        final isDark = Theme.of(sheetContext).brightness == Brightness.dark;
        final titleColor = AppTheme.adaptiveTitleColor(sheetContext);
        final subtitleColor = AppTheme.adaptiveSubtitleColor(sheetContext);
        final accent =
            isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
        final sheetBg =
            isDark ? const Color(0xFF101C30) : const Color(0xFFFAFBFD);
        final borderColor = isDark
            ? const Color(0xFF9AC5F0).withValues(alpha: 0.16)
            : const Color(0xFFD5E1ED);
        final current = sheetContext.watch<ThemeProvider>().backdropStyle;
        final maxSheetHeight = MediaQuery.of(sheetContext).size.height * 0.78;
        final galleryStyles = LakeBackdropStyle.values
            .where((s) => s != LakeBackdropStyle.auto)
            .toList();

        return SizedBox(
          width: double.infinity,
          child: Container(
            constraints: BoxConstraints(maxHeight: maxSheetHeight),
            padding: EdgeInsets.fromLTRB(
              20,
              12,
              20,
              MediaQuery.of(sheetContext).padding.bottom + 20,
            ),
            decoration: BoxDecoration(
              color: sheetBg,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(28)),
              border: Border(top: BorderSide(color: borderColor, width: 1)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: subtitleColor.withValues(alpha: 0.28),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Text(
                      '湖景画卷 · 十六境',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: titleColor,
                      ),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: () {
                        themeProvider.setBackdropStyle(LakeBackdropStyle.auto);
                        Navigator.pop(sheetContext);
                      },
                      child: Text(
                        current == LakeBackdropStyle.auto ? '已随境流转' : '随境流转',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: accent,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: GridView.builder(
                    shrinkWrap: true,
                    physics: const BouncingScrollPhysics(),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      childAspectRatio: 1.48,
                    ),
                    itemCount: galleryStyles.length,
                    itemBuilder: (_, index) {
                      final style = galleryStyles[index];
                      final selected = current == style;
                      return GestureDetector(
                        onTap: () {
                          themeProvider.setBackdropStyle(style);
                          Navigator.pop(sheetContext);
                        },
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Image.asset(
                                style.assetPath,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) =>
                                    Container(color: accent),
                              ),
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      Colors.transparent,
                                      Colors.black.withValues(alpha: 0.56),
                                    ],
                                  ),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: selected
                                        ? accent
                                        : Colors.white.withValues(alpha: 0.35),
                                    width: selected ? 2.2 : 0.8,
                                  ),
                                ),
                              ),
                              Positioned(
                                left: 10,
                                right: 10,
                                bottom: 8,
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        style.label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    if (selected)
                                      const Icon(
                                        Icons.check_circle_rounded,
                                        size: 16,
                                        color: Colors.white,
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildSectionHeader(BuildContext context, String label) {
    return AppTheme.sectionLabelPill(
      context,
      label,
      margin: const EdgeInsets.only(bottom: 10),
    );
  }

  Widget _buildGroupedSection(
    BuildContext context,
    bool isDark,
    List<Widget> children,
  ) {
    final borderColor = isDark
        ? const Color(0xFFA8CCF0).withValues(alpha: 0.16)
        : Colors.white.withValues(alpha: 0.58);
    final dividerColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFF2B5B8A).withValues(alpha: 0.10);

    return Container(
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF0D1B30).withValues(alpha: 0.70)
            : const Color(0xFFFAFBFD).withValues(alpha: 0.76),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor, width: 0.85),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            children[i],
            if (i < children.length - 1)
              Divider(
                height: 1,
                thickness: 0.6,
                indent: 58,
                endIndent: 16,
                color: dividerColor,
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildRowIconBadge(IconData icon, Color color, bool isDark) {
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.16 : 0.10),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, size: 17.5, color: color),
    );
  }

  Widget _buildMenuRow(
    BuildContext context, {
    required IconData icon,
    required Color iconColor,
    required String title,
    String? trailingText,
    required VoidCallback onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            _buildRowIconBadge(icon, iconColor, isDark),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: titleColor,
                ),
              ),
            ),
            if (trailingText != null) ...[
              Text(
                trailingText,
                style: TextStyle(
                  fontSize: 12.5,
                  color: subtitleColor,
                ),
              ),
              const SizedBox(width: 4),
            ],
            Icon(
              Icons.chevron_right_rounded,
              size: 19,
              color: subtitleColor.withValues(alpha: 0.72),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmLogout() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('退出登录'),
        content: const Text('确定要退出当前账号吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text(
              '确定',
              style: TextStyle(color: AppTheme.sealVermilion),
            ),
          ),
        ],
      ),
    );

    if (confirm == true && mounted) {
      _removeWebSocketListeners();
      _wsManager.disconnect();
      if (mounted) {
        await Provider.of<UserProvider>(context, listen: false).logout();
      }
      if (mounted) {
        context.go('/auth');
      }
    }
  }

  Widget _buildStatDivider(bool isDark) {
    return Container(
      width: 1,
      height: 28,
      color: (isDark ? Colors.white : AppTheme.primaryColor)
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

