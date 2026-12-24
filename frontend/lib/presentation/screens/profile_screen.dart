// 个人资料界面
//
// 展示用户信息、统计数据和个人中心功能入口。

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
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
import '../widgets/lake_icon_badge.dart';
import '../widgets/lake_symbol.dart';
import '../widgets/lake_top_dock.dart';
import '../widgets/theme_gallery_sheet.dart';
import 'vip_screen.dart';
import 'guardian_screen.dart';
import 'safe_harbor_screen.dart';
import 'my_stones_screen.dart';
import 'my_boats_screen.dart';
import 'my_ripples_screen.dart';
import 'received_boats_screen.dart';
import 'consultation_screen.dart';
import 'emotion_hub_screen.dart';
import 'settings_screen.dart';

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
    _ensureSilentDeviceBinding();
    _setupWebSocketListeners();
  }

  /// 本机设备绑定默认静默完成，无需在倒影页额外打扰用户
  Future<void> _ensureSilentDeviceBinding() async {
    try {
      final bound = await StorageUtil.isHardwareBound();
      if (!bound) {
        final hw = await StorageUtil.hardwareDeviceBinding();
        if (hw != null) {
          await _accountService.bindCurrentDevice(force: false);
        }
      }
    } catch (_) {}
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
            tooltip: '主题与画卷',
            icon: Icons.palette_rounded,
            symbol: LakeSymbolKind.scroll,
            onPressed: () => ThemeGallerySheet.show(context),
          ),
          LakeDockActionButton(
            tooltip: '设置',
            icon: Icons.settings_rounded,
            symbol: LakeSymbolKind.settings,
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ),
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
                      // 自适应宽度昵称胶囊（紧贴文字宽度，不拉伸变形）
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.sizeOf(context).width - 72,
                        ),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(999),
                            onTap: _showEditNicknameDialog,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xFF0B172A)
                                        .withValues(alpha: 0.70)
                                    : const Color(0xFFFAFBFD)
                                        .withValues(alpha: 0.80),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: isDark
                                      ? const Color(0xFFA8CCF0)
                                          .withValues(alpha: 0.20)
                                      : Colors.white.withValues(alpha: 0.76),
                                  width: 0.85,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Flexible(
                                    child: Text(
                                      displayName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 18.5,
                                        fontWeight: FontWeight.w700,
                                        color: titleColor,
                                        letterSpacing: 0.3,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Icon(
                                    Icons.edit_outlined,
                                    size: 14,
                                    color: subtitleColor,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.sizeOf(context).width - 64,
                        ),
                        child: GestureDetector(
                          onTap: _showEditBioDialog,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 4.5,
                            ),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF0B172A)
                                      .withValues(alpha: 0.56)
                                  : const Color(0xFFFAFBFD)
                                      .withValues(alpha: 0.68),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Text(
                              _bio?.trim().isNotEmpty == true
                                  ? _bio!.trim()
                                  : (_profileErrorMessage != null
                                      ? '个人资料暂未刷新'
                                      : '写一句个性签名…'),
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                                color: subtitleColor,
                              ),
                            ),
                          ),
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

                // 分组一：心绪印记（合并日历/趋势/热力图，保持倒影主页轻盈）
                _buildSectionHeader(context, '心绪印记'),
                _buildGroupedSection(
                  context,
                  isDark,
                  [
                    _buildMenuRow(
                      context,
                      icon: Icons.calendar_month_rounded,
                      iconColor: LakeGlyphColors.indigo,
                      title: '心绪印记',
                      trailingText: '日历 · 趋势 · 热力图',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const EmotionHubScreen()),
                      ),
                    ),
                    _buildMenuRow(
                      context,
                      icon: Icons.water_rounded,
                      iconColor: LakeGlyphColors.celadon,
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
                      icon: Icons.lightbulb_rounded,
                      iconColor: _vipStatusLoaded && _hasLight
                          ? LakeGlyphColors.amber
                          : LakeGlyphColors.indigo,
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
                      icon: Icons.volunteer_activism_rounded,
                      iconColor: LakeGlyphColors.coral,
                      title: '守护者',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const GuardianScreen()),
                      ),
                    ),
                    _buildMenuRow(
                      context,
                      icon: Icons.spa_rounded,
                      iconColor: LakeGlyphColors.jade,
                      title: '安全港湾',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const SafeHarborScreen()),
                      ),
                    ),
                    _buildMenuRow(
                      context,
                      icon: Icons.psychology_rounded,
                      iconColor: LakeGlyphColors.violet,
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

                // 分组三：外观与设置
                _buildSectionHeader(context, '外观与设置'),
                _buildGroupedSection(
                  context,
                  isDark,
                  [
                    _buildMenuRow(
                      context,
                      icon: Icons.palette_rounded,
                      iconColor: LakeGlyphColors.indigo,
                      title: '主题与画卷',
                      trailingText:
                          '${themeProvider.isDarkMode ? "黑夜" : "白天"} · ${themeProvider.currentSceneLabel}',
                      onTap: () => ThemeGallerySheet.show(context),
                    ),
                    _buildMenuRow(
                      context,
                      icon: Icons.settings_rounded,
                      iconColor: LakeGlyphColors.slate,
                      title: '设置',
                      trailingText: '身份 · 隐私 · 账号',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const SettingsScreen()),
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
    return LakeIconBadge(
      icon: icon,
      color: color,
      size: 34,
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

