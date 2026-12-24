// 好友富媒体聊天界面
//
// 支持文本、图片（相册/拍摄 + 放大预览）、视频（相册/拍摄 + 播放）、语音消息录制与发送，
// 采用澄澈湖蓝开放水面与 Apple HIG Liquid Glass 悬浮顶栏及底部液态玻璃输入坞。

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../utils/message_time.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../data/datasources/voice_service.dart';
import '../../data/datasources/user_service.dart';
import '../../utils/app_config.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../data/datasources/friend_service.dart';
import '../../data/datasources/media_service.dart';
import '../../data/datasources/social_payload_normalizer.dart';
import '../../data/datasources/websocket_manager.dart';
import '../../di/service_locator.dart';
import '../../utils/app_error.dart';
import '../../utils/active_chat.dart';
import '../providers/notification_provider.dart';
import '../../utils/app_theme.dart';
import '../../utils/chat_media_codec.dart';
import '../../utils/input_validator.dart';
import '../../utils/storage_util.dart';
import '../providers/user_provider.dart';
import '../widgets/lake_icon_badge.dart';
import '../widgets/lake_symbol.dart';
import '../providers/friend_remarks.dart';
import '../widgets/friend_remark_dialog.dart';
import '../widgets/lake_top_dock.dart';
import '../widgets/water_background.dart';
import 'user_detail_screen.dart';
import '../providers/theme_provider.dart';

class FriendChatScreen extends StatefulWidget {
  final String friendId;
  final String? friendName;
  final String? friendAvatar;
  final bool isIdentityVisible;

  /// 可选预置消息（用于测试或离线演示）
  final List<Map<String, dynamic>>? initialMessages;

  /// 可选初始展开媒体抽屉（默认收起）
  final bool initialShowMediaTray;

  const FriendChatScreen({
    super.key,
    required this.friendId,
    this.friendName,
    this.friendAvatar,
    this.isIdentityVisible = true,
    this.initialMessages,
    this.initialShowMediaTray = false,
  });

  @override
  State<FriendChatScreen> createState() => _FriendChatScreenState();
}

class _FriendChatScreenState extends State<FriendChatScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final FriendService _friendService = sl<FriendService>();
  final MediaService _mediaService = sl<MediaService>();
  final UserService _userService = sl<UserService>();
  final WebSocketManager _wsManager = WebSocketManager();
  final ImagePicker _imagePicker = ImagePicker();
  final TextEditingController _controller = TextEditingController();
  final FocusNode _inputFocusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();

  static const MethodChannel _mediaChannel = MethodChannel('heartlake/media');

  String? _peerAvatarUrl;
  String? _peerName;
  bool _peerIdentityVisible = true;
  String? _myAvatarUrl;
  String? _myName;
  double _lastKeyboardInset = 0;

  final List<Map<String, dynamic>> _messages = [];
  int _historyPage = 1;
  bool _moreHistory = false;
  bool _loadingHistory = false;
  bool _isLoading = true;
  bool _isSending = false;
  bool _isUploading = false;
  double _uploadProgress = 0.0;
  String _uploadingLabel = '';
  bool _showMediaTray = false;
  bool _voiceMode = false;
  bool _isRecordingVoice = false;
  int _recordSeconds = 0;
  Timer? _recordTimer;

  String? _playingVoiceId;
  final _voice = VoiceService();
  bool _voiceBusy = false;
  VoiceClip? _draft;
  int _voiceSession = 0;
  int _playSession = 0;

  bool get _androidVoice =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  String? _currentUserId;
  String? _loadError;
  String? _friendIdError;
  late final AnimationController _waveController;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ActiveChat.friendId = widget.friendId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        context
            .read<NotificationProvider>()
            .dismissMessagesFrom(widget.friendId);
      } catch (_) {
        // 无通知上下文（预览/测试）时忽略
      }
    });
    _peerIdentityVisible = widget.isIdentityVisible;
    _peerAvatarUrl = widget.isIdentityVisible &&
            widget.friendAvatar != null &&
            widget.friendAvatar!.trim().isNotEmpty
        ? MediaService.resolveMediaUrl(widget.friendAvatar!)
        : null;
    _peerName = widget.isIdentityVisible ? widget.friendName : '匿名旅人';
    _showMediaTray = widget.initialShowMediaTray;
    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );

    if (widget.initialMessages != null) {
      _messages.addAll(widget.initialMessages!);
      _isLoading = false;
    } else {
      _init();
      _wsManager.on('new_friend_message', _onNewMessage);
    }
  }

  Future<void> _init() async {
    await _initCurrentUser();
    if (!mounted) return;
    _friendIdError = _validateFriendId(widget.friendId);
    if (_friendIdError != null) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = _friendIdError;
      });
      return;
    }
    unawaited(_loadPeerProfile());
    await _loadMessages();
  }

  Future<void> _loadPeerProfile() async {
    try {
      final result = await _userService.getUserInfo(widget.friendId);
      if (!mounted || result['success'] != true) return;
      final user = result['user'];
      if (user is Map) {
        final visible = user['is_identity_visible'] != false;
        final avatar = user['avatar_url']?.toString().trim();
        final nick = user['nickname']?.toString().trim();
        setState(() {
          _peerIdentityVisible = visible;
          if (!visible) {
            _peerAvatarUrl = null;
            _peerName = '匿名旅人';
          } else {
            if (avatar != null && avatar.isNotEmpty) {
              _peerAvatarUrl = MediaService.resolveMediaUrl(avatar);
            }
            if (nick != null && nick.isNotEmpty) {
              _peerName = nick;
            }
          }
        });
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    if (ActiveChat.friendId == widget.friendId) ActiveChat.friendId = null;
    if (widget.initialMessages == null) {
      _wsManager.off('new_friend_message', _onNewMessage);
    }
    _recordTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _voiceSession++;
    _playSession++;
    if (_androidVoice) unawaited(_releaseVoice());
    _waveController.dispose();
    _controller.dispose();
    _inputFocusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  String? _validateFriendId(String value) {
    try {
      InputValidator.validateUUID(value, '好友ID');
      return null;
    } on ValidationException catch (error, stackTrace) {
      reportAppError(error, stackTrace, 'FriendChatScreen._validateFriendId');
      return error.message;
    }
  }

  Map<String, dynamic> _normalizeChatMessage(
    Map raw, {
    bool? isMine,
  }) {
    final message = normalizeMessagePayload(raw);
    message['is_mine'] =
        isMine ?? message['sender_id']?.toString() == _currentUserId;
    return message;
  }

  Future<void> _initCurrentUser() async {
    _currentUserId = await StorageUtil.getUserId();
    _myName = await StorageUtil.getNickname();
    if (mounted) {
      try {
        final user = context.read<UserProvider>().user;
        final avatar = user?.avatarUrl?.trim();
        if (avatar != null && avatar.isNotEmpty) {
          _myAvatarUrl = MediaService.resolveMediaUrl(avatar);
        }
        if ((_myName == null || _myName!.isEmpty) &&
            user?.nickname.isNotEmpty == true) {
          _myName = user!.nickname;
        }
      } catch (_) {}
    }
  }

  String? _pendingContent;
  String? _pendingId;

  void _addMessage(Map<String, dynamic> message) {
    final id = message['message_id'];
    if (id != null && _messages.any((m) => m['message_id'] == id)) return;
    _messages.add(message);
  }

  void _onNewMessage(Map<String, dynamic> data) {
    final message = _normalizeChatMessage(data, isMine: false);
    final senderId = message['sender_id']?.toString();
    if (senderId != widget.friendId) return;
    if (!mounted) return;
    setState(() {
      _addMessage(message);
    });
    _scrollToBottom();
  }

  Future<void> _loadOlder() async {
    if (_loadingHistory || !_moreHistory) return;
    setState(() => _loadingHistory = true);
    try {
      final result = await _friendService.getMessages(widget.friendId,
          page: _historyPage + 1);
      if (!mounted) return;
      if (result['success'] != true) {
        _showSnack('加载历史消息失败，请重试', isError: true);
        return;
      }
      final items =
          (result['messages'] as List? ?? const []).whereType<Map>().toList();
      final ids = _messages.map((m) => m['message_id']).toSet();
      final older = items
          .map((m) => _normalizeChatMessage(m))
          .where((m) => ids.add(m['message_id']))
          .toList();
      setState(() {
        _historyPage++;
        _moreHistory = result['has_more'] ?? (items.length == 50);
        _messages.insertAll(0, older);
      });
    } catch (error, stackTrace) {
      reportAppError(error, stackTrace, 'FriendChatScreen._loadOlder');
      _showSnack('加载历史消息失败，请重试', isError: true);
    } finally {
      if (mounted) setState(() => _loadingHistory = false);
    }
  }

  Future<void> _loadMessages() async {
    if (_friendIdError != null) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _loadError = _friendIdError;
        });
      }
      return;
    }
    try {
      final result = await _friendService.getMessages(widget.friendId);
      if (!mounted) return;
      if (result['success'] != true) {
        setState(() {
          _isLoading = false;
          if (_messages.isEmpty) {
            _loadError = result['message']?.toString() ?? '加载消息失败';
          }
        });
        return;
      }

      final messages = (result['messages'] as List? ?? const [])
          .whereType<Map>()
          .map((msg) => _normalizeChatMessage(msg))
          .toList();
      setState(() {
        _moreHistory = result['has_more'] ?? (messages.length == 50);
        final live = _messages.toList();
        _messages
          ..clear()
          ..addAll(messages);
        for (final message in live) {
          _addMessage(message);
        }
        _isLoading = false;
        _loadError = null;
      });
      _scrollToBottom();
    } catch (error, stackTrace) {
      reportAppError(error, stackTrace, 'FriendChatScreen._loadMessages');
      if (mounted) {
        setState(() {
          _isLoading = false;
          if (_messages.isEmpty) {
            _loadError = '加载消息失败，请重试';
          }
        });
      }
    }
  }

  @override
  void didChangeMetrics() {
    super.didChangeMetrics();
    if (!mounted) return;
    final view = WidgetsBinding.instance.platformDispatcher.views.firstOrNull;
    final bottomInset =
        view == null ? 0.0 : view.viewInsets.bottom / view.devicePixelRatio;
    if (bottomInset > _lastKeyboardInset + 8) {
      _scrollToBottom();
    }
    _lastKeyboardInset = bottomInset;
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scrollController.hasClients && _scrollController.offset > 0) {
        _scrollController.animateTo(
          0.0,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  void _showSnack(String text, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(text),
        backgroundColor: isError ? AppTheme.errorColor : null,
      ),
    );
  }

  Future<void> _sendTextMessage() async {
    final content = _controller.text.trim();
    if (content.isEmpty || _isSending) return;
    if (_friendIdError != null) {
      _showSnack(_friendIdError!, isError: true);
      return;
    }

    setState(() => _isSending = true);

    try {
      if (_pendingContent != content) {
        _pendingContent = content;
        _pendingId = const Uuid().v4();
      }
      final result = await _friendService.sendMessage(
        widget.friendId,
        content,
        clientMessageId: _pendingId,
      );
      if (!mounted) return;
      if (result['success'] != true || result['data'] is! Map) {
        setState(() => _isSending = false);
        _showSnack(result['message']?.toString() ?? '发送失败', isError: true);
        return;
      }

      final payload =
          _normalizeChatMessage(result['data'] as Map, isMine: true);
      setState(() {
        _isSending = false;
        _addMessage(payload);
      });
      _pendingId = null;
      _pendingContent = null;
      if (_controller.text.trim() == content) _controller.clear();
      _scrollToBottom();
    } catch (error, stackTrace) {
      reportAppError(error, stackTrace, 'FriendChatScreen._sendTextMessage');
      if (mounted) {
        setState(() => _isSending = false);
        _showSnack(
          error.toString().replaceFirst(RegExp(r'^Exception:\s*'), ''),
          isError: true,
        );
      }
    }
  }

  Future<void> _pickAndSendImage(ImageSource source) async {
    if (_isUploading || _isSending || _isRecordingVoice || _voiceBusy) return;
    setState(() => _showMediaTray = false);
    try {
      final picked = await _imagePicker.pickImage(
        source: source,
        maxWidth: 1920,
        maxHeight: 1920,
        imageQuality: 85,
      );
      if (picked == null || !mounted) return;

      int? naturalWidth;
      int? naturalHeight;
      try {
        final bytes = await picked.readAsBytes();
        final decoded = await decodeImageFromList(bytes);
        if (decoded.width > 0 && decoded.height > 0) {
          naturalWidth = decoded.width;
          naturalHeight = decoded.height;
        }
        decoded.dispose();
      } catch (_) {}

      final fileName = _ensureExtension(picked.name, 'jpg');
      await _uploadAndSendMedia(
        mediaType: ChatMediaType.image,
        label: '正在上传图片',
        fileName: fileName,
        allowedExtensions: MediaService.imageExtensions,
        maxMB: 5,
        pickedFile: picked,
        width: naturalWidth,
        height: naturalHeight,
      );
    } catch (e) {
      _showSnack('无法选择图片，请检查相册或相机权限', isError: true);
    }
  }

  Future<void> _pickAndSendVideo(ImageSource source) async {
    if (_isUploading || _isSending || _isRecordingVoice || _voiceBusy) return;
    setState(() => _showMediaTray = false);
    try {
      final picked = await _imagePicker.pickVideo(
        source: source,
        maxDuration: const Duration(minutes: 2),
      );
      if (picked == null || !mounted) return;

      final fileName = _ensureExtension(picked.name, 'mp4');
      await _uploadAndSendMedia(
        mediaType: ChatMediaType.video,
        label: '正在上传视频',
        fileName: fileName,
        allowedExtensions: MediaService.videoExtensions,
        maxMB: 50,
        pickedFile: picked,
      );
    } catch (e) {
      _showSnack('无法选择视频，请检查相册或相机权限', isError: true);
    }
  }

  Future<void> _uploadAndSendMedia({
    required ChatMediaType mediaType,
    required String label,
    required String fileName,
    required List<String> allowedExtensions,
    required int maxMB,
    XFile? pickedFile,
    Uint8List? rawBytes,
    int durationSeconds = 0,
    int? width,
    int? height,
  }) async {
    if (_friendIdError != null) {
      _showSnack(_friendIdError!, isError: true);
      return;
    }

    setState(() {
      _isUploading = true;
      _uploadProgress = 0.05;
      _uploadingLabel = label;
    });

    try {
      void onProgress(int sent, int total) {
        if (!mounted || total <= 0) return;
        setState(() {
          _uploadProgress = (sent / total).clamp(0.05, 0.98);
        });
      }

      Map<String, dynamic> uploadResult;
      if (rawBytes != null) {
        uploadResult = await _mediaService.uploadBytes(
          bytes: rawBytes,
          fileName: fileName,
          allowedExtensions: allowedExtensions,
          maxMB: maxMB,
          onProgress: onProgress,
        );
      } else if (pickedFile != null) {
        if (kIsWeb) {
          final bytes = await pickedFile.readAsBytes();
          uploadResult = await _mediaService.uploadBytes(
            bytes: bytes,
            fileName: fileName,
            allowedExtensions: allowedExtensions,
            maxMB: maxMB,
            onProgress: onProgress,
          );
        } else {
          uploadResult = await _mediaService.uploadFilePath(
            filePath: pickedFile.path,
            fileName: fileName,
            allowedExtensions: allowedExtensions,
            maxMB: maxMB,
            onProgress: onProgress,
          );
        }
      } else {
        setState(() => _isUploading = false);
        return;
      }

      if (!mounted) return;
      if (uploadResult['success'] != true) {
        setState(() => _isUploading = false);
        _showSnack(
          uploadResult['message']?.toString() ?? '媒体上传失败',
          isError: true,
        );
        return;
      }

      final url = uploadResult['url']?.toString() ?? '';
      final sendResult = await _friendService.sendMediaMessage(
        friendId: widget.friendId,
        mediaType: mediaType,
        mediaUrl: url,
        mediaId: uploadResult['data']?['media_id']?.toString(),
        fileName: fileName,
        durationSeconds: durationSeconds,
        width: width,
        height: height,
      );

      if (!mounted) return;
      if (sendResult['success'] != true || sendResult['data'] is! Map) {
        setState(() => _isUploading = false);
        _showSnack(
          sendResult['message']?.toString() ?? '消息发送失败',
          isError: true,
        );
        return;
      }

      final payload =
          _normalizeChatMessage(sendResult['data'] as Map, isMine: true);
      setState(() {
        _isUploading = false;
        _uploadProgress = 0.0;
        _addMessage(payload);
      });
      _scrollToBottom();
    } catch (error, stackTrace) {
      reportAppError(error, stackTrace, 'FriendChatScreen._uploadAndSendMedia');
      if (mounted) {
        setState(() => _isUploading = false);
        _showSnack('媒体发送失败，请重试', isError: true);
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && mounted && _androidVoice) {
      _cancelVoiceRecording();
    }
  }

  Future<void> _releaseVoice() async {
    try {
      await _voice.cancel();
    } catch (error, stack) {
      reportAppError(error, stack, 'FriendChatScreen.releaseVoice');
    }
  }

  Future<void> _startVoiceRecording() async {
    if (_isUploading || _isSending || _isRecordingVoice || _voiceBusy) return;
    if (!_androidVoice) {
      _showSnack('当前平台暂不支持录音', isError: true);
      return;
    }
    final session = ++_voiceSession;
    _playSession++;
    _waveController.stop();
    setState(() {
      _playingVoiceId = null;
      _voiceBusy = true;
      _voiceMode = true;
      _showMediaTray = false;
    });
    try {
      await _voice.start();
      if (!mounted || session != _voiceSession) return;
      setState(() {
        _isRecordingVoice = true;
        _recordSeconds = 0;
      });
      _recordTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted || session != _voiceSession) {
          timer.cancel();
          return;
        }
        setState(() => _recordSeconds = timer.tick.clamp(0, 60));
        if (timer.tick >= 60) {
          unawaited(_finishAndSendVoiceRecording(hold: true));
        }
      });
    } on PlatformException catch (e) {
      if (mounted && session == _voiceSession && e.code != 'CANCELLED') {
        _showSnack(e.message ?? '无法开始录音', isError: true);
      }
    } finally {
      if (mounted && session == _voiceSession) {
        setState(() => _voiceBusy = false);
      }
    }
  }

  void _cancelVoiceRecording() {
    _voiceSession++;
    _playSession++;
    _recordTimer?.cancel();
    _waveController.stop();
    setState(() {
      _playingVoiceId = null;
      _isRecordingVoice = false;
      _voiceBusy = false;
      _recordSeconds = 0;
      _draft = null;
    });
    unawaited(_releaseVoice());
  }

  Future<void> _finishAndSendVoiceRecording({bool hold = false}) async {
    if (!_isRecordingVoice || _voiceBusy || _isUploading) return;
    final session = _voiceSession;
    _recordTimer?.cancel();
    setState(() => _voiceBusy = true);
    try {
      final clip = _draft ?? await _voice.finish();
      if (!mounted || session != _voiceSession) return;
      if (hold) {
        setState(() => _draft = clip);
        return;
      }
      setState(() {
        _draft = null;
        _isRecordingVoice = false;
        _recordSeconds = 0;
      });
      await _uploadAndSendMedia(
        mediaType: ChatMediaType.voice,
        label: '正在发送语音',
        fileName: 'voice_${DateTime.now().millisecondsSinceEpoch}.m4a',
        allowedExtensions: MediaService.audioExtensions,
        maxMB: 20,
        rawBytes: clip.bytes,
        durationSeconds: clip.seconds,
      );
    } catch (e) {
      if (mounted && session == _voiceSession) {
        _cancelVoiceRecording();
        _showSnack(e is PlatformException ? e.message ?? '录音失败' : '录音无效，请重试',
            isError: true);
      }
    } finally {
      if (mounted && session == _voiceSession) {
        setState(() => _voiceBusy = false);
      }
    }
  }

  Future<void> _toggleVoicePlayback(
      String messageKey, ChatMediaPayload media) async {
    if (_isRecordingVoice || _voiceBusy) return;
    final url = MediaService.resolveMediaUrl(media.url ?? '');
    if (!_androidVoice) return _openExternalMedia(url, '语音');
    final session = ++_playSession;
    try {
      if (_playingVoiceId == messageKey) {
        await _voice.stop();
        return;
      }
      setState(() => _playingVoiceId = messageKey);
      _waveController.repeat(reverse: true);
      await _voice.play(url, appConfig.apiBaseUrl);
    } catch (error, stack) {
      reportAppError(error, stack, 'FriendChatScreen.playVoice');
      if (mounted && session == _playSession) {
        _showSnack('语音播放失败，请检查网络', isError: true);
      }
    } finally {
      if (mounted && session == _playSession) {
        _waveController.stop();
        setState(() => _playingVoiceId = null);
      }
    }
  }

  Future<void> _playVideoInApp(String url, String? fileName) async {
    final uri = Uri.tryParse(url);
    if (uri == null || (!uri.isScheme('http') && !uri.isScheme('https'))) {
      _showSnack('视频地址无效', isError: true);
      return;
    }
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        await _mediaChannel.invokeMethod('playVideo', {
          'url': url,
          'title': (fileName != null && fileName.trim().isNotEmpty)
              ? fileName.trim()
              : '视频播放',
        });
        return;
      } catch (error, stack) {
        reportAppError(error, stack, 'FriendChatScreen._playVideoInApp');
      }
    }
    await _openExternalMedia(url, '视频');
  }

  Future<void> _openExternalMedia(String url, String fallbackLabel) async {
    final uri = Uri.tryParse(url);
    if (uri == null || (!uri.isScheme('http') && !uri.isScheme('https'))) {
      _showSnack('$fallbackLabel地址无效', isError: true);
      return;
    }
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      _showSnack('暂时无法打开该$fallbackLabel', isError: true);
    }
  }

  void _openImageLightbox(String url, String? fileName) {
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: false,
        barrierColor: Colors.black.withValues(alpha: 0.90),
        pageBuilder: (context, _, __) {
          return Scaffold(
            backgroundColor: Colors.transparent,
            body: Stack(
              fit: StackFit.expand,
              children: [
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Center(
                    child: InteractiveViewer(
                      minScale: 0.8,
                      maxScale: 4.0,
                      child: Image.network(
                        url,
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => const Icon(
                          Icons.broken_image_outlined,
                          color: Colors.white70,
                          size: 56,
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: MediaQuery.of(context).padding.top + 12,
                  right: 16,
                  child: LakeDockActionButton(
                    icon: Icons.close_rounded,
                    tooltip: '关闭预览',
                    iconColor: Colors.white,
                    onPressed: () => Navigator.pop(context),
                  ),
                ),
                if (fileName != null && fileName.isNotEmpty)
                  Positioned(
                    left: 20,
                    right: 20,
                    bottom: MediaQuery.of(context).padding.bottom + 20,
                    child: Text(
                      fileName,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.78),
                        fontSize: 13,
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  String _ensureExtension(String rawName, String defaultExt) {
    final trimmed = rawName.trim();
    if (trimmed.isEmpty) {
      return 'media_${DateTime.now().millisecondsSinceEpoch}.$defaultExt';
    }
    if (trimmed.contains('.')) return trimmed;
    return '$trimmed.$defaultExt';
  }

  String _formatTime(dynamic raw) {
    if (raw == null) return '';
    final dt = parseMessageTime(raw);
    if (dt == null) return '';
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final topPad = MediaQuery.of(context).padding.top + kLakeTopDockHeight + 8;

    return Scaffold(
      extendBodyBehindAppBar: true,
      resizeToAvoidBottomInset: true,
      appBar: LakeTopDock(
        title: context.watch<FriendRemarks>()[widget.friendId] ??
            (_peerIdentityVisible
                ? (_peerName ?? widget.friendName ?? '湖畔私聊')
                : '匿名旅人'),
        showBack: true,
        actions: [
          LakeDockActionButton(
            icon: Icons.edit_outlined,
            tooltip: '好友备注',
            onPressed: () => editFriendRemark(context, widget.friendId),
          ),
          if (_peerIdentityVisible)
            LakeDockActionButton(
              icon: Icons.person_rounded,
              symbol: LakeSymbolKind.friends,
              tooltip: '查看资料',
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => UserDetailScreen(
                      userId: widget.friendId,
                      nickname: _peerName ?? widget.friendName,
                    ),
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
            child: WaterBackground(
                showHorizon: true, scene: LakeBackdropStyle.hantan),
          ),
          Column(
            children: [
              Expanded(
                child: _isLoading
                    ? Center(
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: isDark
                              ? AppTheme.primaryLightColor
                              : AppTheme.primaryColor,
                        ),
                      )
                    : _loadError != null
                        ? Center(
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 28),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.water_drop_outlined,
                                    size: 36,
                                    color: subtitleColor,
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    _loadError!,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: titleColor,
                                      fontSize: 14.5,
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  FilledButton(
                                    onPressed: _loadMessages,
                                    child: const Text('重新加载'),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : _messages.isEmpty
                            ? Center(
                                child: Padding(
                                  padding: EdgeInsets.only(top: topPad * 0.4),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.sailing_outlined,
                                        size: 38,
                                        color: (isDark
                                                ? AppTheme.primaryLightColor
                                                : AppTheme.primaryColor)
                                            .withValues(alpha: 0.72),
                                      ),
                                      const SizedBox(height: 12),
                                      Text(
                                        '发一句问候，或分享一张照片、一段语音',
                                        style: TextStyle(
                                          color: subtitleColor,
                                          fontSize: 14,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            : GestureDetector(
                                onTap: () {
                                  FocusScope.of(context).unfocus();
                                  if (_showMediaTray) {
                                    setState(() => _showMediaTray = false);
                                  }
                                },
                                child: Align(
                                  alignment: Alignment.topCenter,
                                  child: ListView.builder(
                                    controller: _scrollController,
                                    reverse: true,
                                    shrinkWrap: true,
                                    physics: const BouncingScrollPhysics(
                                      parent: AlwaysScrollableScrollPhysics(),
                                    ),
                                    padding: EdgeInsets.only(
                                      top: topPad,
                                      bottom: 14,
                                      left: 16,
                                      right: 16,
                                    ),
                                    itemCount: _messages.length +
                                        (_moreHistory ? 1 : 0),
                                    itemBuilder: (context, index) {
                                      if (index == _messages.length) {
                                        return Center(
                                            child: TextButton(
                                                onPressed: _loadingHistory
                                                    ? null
                                                    : _loadOlder,
                                                child: Text(_loadingHistory
                                                    ? '加载中…'
                                                    : '加载更早的消息')));
                                      }
                                      final realIndex =
                                          _messages.length - 1 - index;
                                      return _buildMessageRow(
                                        _messages[realIndex],
                                        realIndex,
                                      );
                                    },
                                  ),
                                ),
                              ),
              ),
              if (_isUploading) _buildUploadBanner(isDark, titleColor),
              _buildFloatingComposer(isDark, titleColor, subtitleColor),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildUploadBanner(bool isDark, Color titleColor) {
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    final pct = (_uploadProgress * 100).round();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: isDark
              ? const Color(0xFF15253B).withValues(alpha: 0.94)
              : const Color(0xFFFAFBFD).withValues(alpha: 0.76),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark
                ? const Color(0xFFC8DCF4).withValues(alpha: 0.14)
                : AppTheme.lightBorder,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: accent,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '$_uploadingLabel · $pct%',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: titleColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: _uploadProgress,
                minHeight: 3,
                backgroundColor: accent.withValues(alpha: 0.16),
                valueColor: AlwaysStoppedAnimation<Color>(accent),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChatAvatar({
    required bool isMe,
    required bool isDark,
  }) {
    final maskedPeer = !isMe && !_peerIdentityVisible;
    final rawUrl = isMe ? _myAvatarUrl : (maskedPeer ? null : _peerAvatarUrl);
    final hasUrl = rawUrl != null && rawUrl.trim().isNotEmpty;
    final accent = Theme.of(context).colorScheme.primary;

    Widget fallbackPortrait() {
      return Center(
        child: Icon(
          maskedPeer ? Icons.water_drop_outlined : Icons.person_rounded,
          size: maskedPeer ? 17 : 19,
          color: accent,
        ),
      );
    }

    final avatar = Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: isDark
            ? const Color(0xFF1A2D46).withValues(alpha: 0.92)
            : const Color(0xFFFAFBFD).withValues(alpha: 0.92),
        border: Border.all(
          color: isDark
              ? const Color(0xFFC8DCF4).withValues(alpha: 0.28)
              : Colors.white.withValues(alpha: 0.96),
          width: 1.3,
        ),
      ),
      child: ClipOval(
        child: hasUrl
            ? Image.network(
                rawUrl,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => fallbackPortrait(),
              )
            : fallbackPortrait(),
      ),
    );

    if (isMe || maskedPeer) return avatar;
    return GestureDetector(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => UserDetailScreen(
            userId: widget.friendId,
            nickname: _peerName ?? widget.friendName,
          ),
        ),
      ),
      child: avatar,
    );
  }

  Widget _buildMessageRow(Map<String, dynamic> message, int index) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isMe = message['is_mine'] == true;
    final payload = ChatMediaCodec.decodeMessage(message);
    final timeStr = _formatTime(message['created_at']);
    final msgKey = message['id']?.toString() ??
        message['message_id']?.toString() ??
        'msg_$index';

    final maxBubbleWidth = MediaQuery.of(context).size.width * 0.68;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment:
            isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
        children: [
          if (!isMe) ...[
            _buildChatAvatar(isMe: false, isDark: isDark),
            const SizedBox(width: 10),
          ],
          Flexible(
            child: Column(
              crossAxisAlignment:
                  isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxBubbleWidth),
                  child: _buildBubbleContent(
                    payload: payload,
                    isMe: isMe,
                    isDark: isDark,
                    messageKey: msgKey,
                  ),
                ),
                if (timeStr.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4, left: 4, right: 4),
                    child: Text(
                      timeStr,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: AppTheme.adaptiveSubtitleColor(context)
                            .withValues(alpha: 0.72),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (isMe) ...[
            const SizedBox(width: 10),
            _buildChatAvatar(isMe: true, isDark: isDark),
          ],
        ],
      ),
    );
  }

  Widget _buildBubbleContent({
    required ChatMediaPayload payload,
    required bool isMe,
    required bool isDark,
    required String messageKey,
  }) {
    switch (payload.type) {
      case ChatMediaType.image:
        return _buildImageBubble(payload, isMe, isDark);
      case ChatMediaType.video:
        return _buildVideoBubble(payload, isMe, isDark);
      case ChatMediaType.voice:
        return _buildVoiceBubble(payload, isMe, isDark, messageKey);
      case ChatMediaType.text:
        return _buildTextBubble(payload.text, isMe, isDark);
    }
  }

  Widget _buildTextBubble(String text, bool isMe, bool isDark) {
    final borderRadius = BorderRadius.only(
      topLeft: const Radius.circular(20),
      topRight: const Radius.circular(20),
      bottomLeft: Radius.circular(isMe ? 20 : 6),
      bottomRight: Radius.circular(isMe ? 6 : 20),
    );

    if (isMe) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isDark
                ? const [Color(0xFF3E6FA2), Color(0xFF2B5685)]
                : const [Color(0xFF3A6C9E), Color(0xFF27527F)],
          ),
        ),
        child: Text(
          text,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 15,
            height: 1.48,
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        color: isDark
            ? const Color(0xFF0E1D33).withValues(alpha: 0.66)
            : const Color(0xFFFAFBFD).withValues(alpha: 0.74),
        border: Border.all(
          color: isDark
              ? const Color(0xFFA8CCF0).withValues(alpha: 0.16)
              : Colors.white.withValues(alpha: 0.62),
        ),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: AppTheme.adaptiveTitleColor(context),
          fontSize: 15,
          height: 1.48,
        ),
      ),
    );
  }

  Size? _computeNaturalImageSize(ChatMediaPayload payload) {
    if (!payload.hasDimensions) return null;
    const maxW = 236.0;
    const maxH = 300.0;
    const minW = 104.0;
    const minH = 84.0;
    final ratio = (payload.width! / payload.height!).clamp(0.45, 2.4);
    double w;
    double h;
    if (ratio >= 1.0) {
      w = maxW;
      h = w / ratio;
      if (h < minH) {
        h = minH;
        w = (h * ratio).clamp(minW, maxW);
      }
    } else {
      h = maxH;
      w = h * ratio;
      if (w > maxW) {
        w = maxW;
        h = (w / ratio).clamp(minH, maxH);
      } else if (w < minW) {
        w = minW;
        h = (w / ratio).clamp(minH, maxH);
      }
    }
    return Size(w, h);
  }

  Widget _buildImageBubble(
    ChatMediaPayload payload,
    bool isMe,
    bool isDark,
  ) {
    final url = MediaService.resolveMediaUrl(payload.url ?? '');
    final sized = _computeNaturalImageSize(payload);

    final imageChild = sized != null
        ? SizedBox(
            width: sized.width,
            height: sized.height,
            child: Image.network(
              url,
              fit: BoxFit.cover,
              loadingBuilder: (context, child, progress) {
                if (progress == null) return child;
                return _buildImageFallbackArt(isDark, loading: true);
              },
              errorBuilder: (_, __, ___) =>
                  _buildImageFallbackArt(isDark, loading: false),
            ),
          )
        : ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: 236,
              maxHeight: 300,
              minWidth: 112,
              minHeight: 88,
            ),
            child: Image.network(
              url,
              fit: BoxFit.contain,
              loadingBuilder: (context, child, progress) {
                if (progress == null) return child;
                return SizedBox(
                  width: 196,
                  height: 150,
                  child: _buildImageFallbackArt(isDark, loading: true),
                );
              },
              errorBuilder: (_, __, ___) => SizedBox(
                width: 196,
                height: 150,
                child: _buildImageFallbackArt(isDark, loading: false),
              ),
            ),
          );

    return GestureDetector(
      onTap: () => _openImageLightbox(url, payload.fileName),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.18)
                : Colors.white.withValues(alpha: 0.88),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF102A4C)
                  .withValues(alpha: isDark ? 0.34 : 0.12),
              blurRadius: 14,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(17),
          child: imageChild,
        ),
      ),
    );
  }

  Widget _buildImageFallbackArt(bool isDark, {required bool loading}) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? const [Color(0xFF1B3358), Color(0xFF11213A)]
              : const [Color(0xFFCDE2FC), Color(0xFF9AC3F5)],
        ),
      ),
      child: Center(
        child: loading
            ? SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: isDark ? Colors.white70 : AppTheme.primaryColor,
                ),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.landscape_outlined,
                    size: 32,
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.72)
                        : AppTheme.primaryDarkColor.withValues(alpha: 0.78),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '点击查看大图',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.72)
                          : AppTheme.primaryDarkColor.withValues(alpha: 0.78),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildVideoBubble(
    ChatMediaPayload payload,
    bool isMe,
    bool isDark,
  ) {
    final url = MediaService.resolveMediaUrl(payload.url ?? '');
    return GestureDetector(
      onTap: () => _playVideoInApp(url, payload.fileName),
      child: Container(
        width: 232,
        height: 146,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF163159), Color(0xFF0A182E)],
          ),
          border: Border.all(
            color: isDark
                ? const Color(0xFF93C5FD).withValues(alpha: 0.24)
                : Colors.white.withValues(alpha: 0.85),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0C1E38)
                  .withValues(alpha: isDark ? 0.40 : 0.16),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Stack(
          children: [
            // 柔和湖光高光
            Positioned(
              right: -24,
              top: -24,
              child: Container(
                width: 110,
                height: 110,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      const Color(0xFF60A5FA).withValues(alpha: 0.28),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            Center(
              child: Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.22),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.75),
                    width: 1.2,
                  ),
                ),
                child: const Icon(
                  Icons.play_arrow_rounded,
                  color: Colors.white,
                  size: 30,
                ),
              ),
            ),
            Positioned(
              left: 12,
              right: 12,
              bottom: 10,
              child: Row(
                children: [
                  const Icon(
                    Icons.videocam_outlined,
                    size: 14,
                    color: Colors.white70,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      payload.fileName ?? '视频片段',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  if (payload.durationSeconds > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        payload.formattedDuration,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVoiceBubble(
    ChatMediaPayload payload,
    bool isMe,
    bool isDark,
    String messageKey,
  ) {
    final isPlaying = _playingVoiceId == messageKey;
    final duration = payload.durationSeconds > 0 ? payload.durationSeconds : 4;
    final url = MediaService.resolveMediaUrl(payload.url ?? '');
    final fg = isMe ? Colors.white : AppTheme.adaptiveTitleColor(context);
    final accent = isMe
        ? Colors.white
        : (isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor);

    final borderRadius = BorderRadius.only(
      topLeft: const Radius.circular(20),
      topRight: const Radius.circular(20),
      bottomLeft: Radius.circular(isMe ? 20 : 6),
      bottomRight: Radius.circular(isMe ? 6 : 20),
    );

    final width = (158.0 + duration * 4.5).clamp(168.0, 240.0);

    final inner = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: accent.withValues(alpha: isMe ? 0.22 : 0.14),
          ),
          child: Icon(
            isPlaying ? Icons.stop_rounded : Icons.play_arrow_rounded,
            size: 20,
            color: accent,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: SizedBox(
            height: 22,
            child: AnimatedBuilder(
              animation: _waveController,
              builder: (context, _) {
                return Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: List.generate(12, (i) {
                    final base = 0.28 + ((i * 37 + 13) % 10) / 15.0;
                    final anim = isPlaying
                        ? (0.35 +
                            0.65 *
                                (0.5 +
                                    0.5 *
                                        math.sin((_waveController.value *
                                                2 *
                                                math.pi) +
                                            i * 0.65)))
                        : base;
                    return Container(
                      width: 2.6,
                      height: (20 * anim).clamp(4.0, 20.0),
                      decoration: BoxDecoration(
                        color: fg.withValues(alpha: isPlaying ? 0.92 : 0.62),
                        borderRadius: BorderRadius.circular(999),
                      ),
                    );
                  }),
                );
              },
            ),
          ),
        ),
        const SizedBox(width: 10),
        Text(
          '$duration"',
          style: TextStyle(
            color: fg,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(width: 4),
        GestureDetector(
          onTap: () => _openExternalMedia(url, '语音'),
          child: Padding(
            padding: const EdgeInsets.all(2),
            child: Icon(
              Icons.open_in_new_rounded,
              size: 14,
              color: fg.withValues(alpha: 0.65),
            ),
          ),
        ),
      ],
    );

    return GestureDetector(
      onTap: () => _toggleVoicePlayback(messageKey, payload),
      child: Container(
        width: width,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          gradient: isMe
              ? LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: isDark
                      ? const [Color(0xFF3E6FA2), Color(0xFF2B5685)]
                      : const [Color(0xFF3A6C9E), Color(0xFF27527F)],
                )
              : null,
          color: isMe
              ? null
              : (isDark
                  ? const Color(0xFF0D1B30).withValues(alpha: 0.70)
                  : const Color(0xFFFAFBFD).withValues(alpha: 0.76)),
          border: isMe
              ? null
              : Border.all(
                  color: isDark
                      ? const Color(0xFFC8DCF4).withValues(alpha: 0.14)
                      : AppTheme.lightBorder,
                ),
        ),
        child: inner,
      ),
    );
  }

  Widget _buildFloatingComposer(
    bool isDark,
    Color titleColor,
    Color subtitleColor,
  ) {
    final bottomSafe = MediaQuery.of(context).padding.bottom;
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;

    return Padding(
      padding: EdgeInsets.fromLTRB(12, 6, 12, bottomSafe + 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 悬浮毛玻璃输入胶囊（Apple HIG 浮层保留轻量 Liquid Glass）
          ClipRRect(
            borderRadius: BorderRadius.circular(28),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(28),
                  color: isDark
                      ? const Color(0xFF12233B).withValues(alpha: 0.66)
                      : const Color(0xFFFAFBFD).withValues(alpha: 0.64),
                  border: Border.all(
                    color: isDark
                        ? const Color(0xFFC8DCF4).withValues(alpha: 0.20)
                        : Colors.white.withValues(alpha: 0.72),
                    width: 1,
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    // 语音 / 键盘模式切换
                    _buildComposerIconButton(
                      icon: _voiceMode
                          ? Icons.keyboard_rounded
                          : Icons.mic_rounded,
                      tooltip: _voiceMode ? '切换文字输入' : '语音消息',
                      color: _voiceMode ? accent : titleColor,
                      onTap: () {
                        if (_isRecordingVoice || _voiceBusy) {
                          _cancelVoiceRecording();
                        }
                        setState(() {
                          _voiceMode = !_voiceMode;
                          if (_voiceMode) {
                            FocusScope.of(context).unfocus();
                            _showMediaTray = false;
                          } else {
                            _inputFocusNode.requestFocus();
                          }
                        });
                      },
                    ),
                    // 输入区或语音录制条
                    Expanded(
                      child: _voiceMode
                          ? _buildVoiceRecorderBar(isDark, accent, titleColor)
                          : TextField(
                              controller: _controller,
                              focusNode: _inputFocusNode,
                              keyboardType: TextInputType.text,
                              minLines: 1,
                              maxLines: 4,
                              style: TextStyle(
                                color: titleColor,
                                fontSize: 15,
                                height: 1.4,
                              ),
                              decoration: InputDecoration(
                                hintText: '写点什么，轻轻发过去…',
                                hintStyle: TextStyle(
                                  color: subtitleColor.withValues(alpha: 0.78),
                                  fontSize: 14.5,
                                ),
                                filled: false,
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 11),
                              ),
                              onTap: () {
                                if (_showMediaTray) {
                                  setState(() => _showMediaTray = false);
                                }
                                _scrollToBottom();
                              },
                              textInputAction: TextInputAction.send,
                              // 提交输入法组合文本，避免默认失焦造成键盘收起。
                              onEditingComplete: _controller.clearComposing,
                              onSubmitted: (_) => _sendTextMessage(),
                            ),
                    ),
                    // 富媒体抽屉开关
                    _buildComposerIconButton(
                      icon: _showMediaTray
                          ? Icons.close_rounded
                          : Icons.add_rounded,
                      tooltip: '图片 / 视频 / 语音',
                      color: _showMediaTray ? accent : titleColor,
                      onTap: () {
                        FocusScope.of(context).unfocus();
                        setState(() {
                          _showMediaTray = !_showMediaTray;
                        });
                      },
                    ),
                    if (!_voiceMode) ...[
                      const SizedBox(width: 2),
                      GestureDetector(
                        onTap: _isSending ? null : _sendTextMessage,
                        child: Container(
                          width: 40,
                          height: 40,
                          margin: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: accent,
                          ),
                          child: Center(
                            child: _isSending
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Icon(
                                    Icons.arrow_upward_rounded,
                                    color: isDark
                                        ? const Color(0xFF0A1324)
                                        : Colors.white,
                                    size: 20,
                                  ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          AnimatedCrossFade(
            duration: const Duration(milliseconds: 220),
            firstCurve: Curves.easeOutCubic,
            secondCurve: Curves.easeOutCubic,
            crossFadeState: _showMediaTray
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            firstChild: const SizedBox.shrink(),
            secondChild: Padding(
              padding: const EdgeInsets.only(top: 10),
              child: _buildMediaTray(isDark, titleColor),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVoiceRecorderBar(bool isDark, Color accent, Color titleColor) {
    if (!_isRecordingVoice) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        child: Material(
          color: accent.withValues(alpha: isDark ? 0.18 : 0.10),
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: _startVoiceRecording,
            child: SizedBox(
              height: 38,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.graphic_eq_rounded, size: 18, color: accent),
                  const SizedBox(width: 8),
                  Text(
                    '轻触开始录制语音',
                    style: TextStyle(
                      color: titleColor,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      child: Row(
        children: [
          GestureDetector(
            onTap: _cancelVoiceRecording,
            child: Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: AppTheme.errorColor.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(999),
              ),
              alignment: Alignment.center,
              child: const Text(
                '取消',
                style: TextStyle(
                  color: AppTheme.errorColor,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: AppTheme.errorColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  _draft == null
                      ? '录制中 ${_recordSeconds}s'
                      : '已录制 ${_draft!.seconds}s',
                  style: TextStyle(
                    color: titleColor,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          GestureDetector(
            onTap: _finishAndSendVoiceRecording,
            child: Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: accent,
                borderRadius: BorderRadius.circular(999),
              ),
              alignment: Alignment.center,
              child: const Text(
                '发送',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMediaTray(bool isDark, Color titleColor) {
    final items = [
      (
        icon: Icons.photo_library_rounded,
        color: LakeGlyphColors.indigo,
        label: '相册图片',
        onTap: () => _pickAndSendImage(ImageSource.gallery),
      ),
      (
        icon: Icons.photo_camera_rounded,
        color: LakeGlyphColors.celadon,
        label: '拍摄照片',
        onTap: () => _pickAndSendImage(ImageSource.camera),
      ),
      (
        icon: Icons.video_library_rounded,
        color: LakeGlyphColors.violet,
        label: '选择视频',
        onTap: () => _pickAndSendVideo(ImageSource.gallery),
      ),
      (
        icon: Icons.videocam_rounded,
        color: LakeGlyphColors.amber,
        label: '拍摄视频',
        onTap: () => _pickAndSendVideo(ImageSource.camera),
      ),
      (
        icon: Icons.mic_rounded,
        color: LakeGlyphColors.jade,
        label: '语音消息',
        onTap: _startVoiceRecording,
      ),
    ];

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        color: isDark
            ? const Color(0xFF15253C).withValues(alpha: 0.96)
            : const Color(0xFFFAFBFD).withValues(alpha: 0.96),
        border: Border.all(
          color: isDark
              ? const Color(0xFFC8DCF4).withValues(alpha: 0.16)
              : AppTheme.lightBorder,
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: items.map((item) {
          return InkWell(
            onTap: item.onTap,
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  LakeIconBadge(
                    icon: item.icon,
                    color: item.color,
                    size: 46,
                    iconSize: 29,
                    isCircle: true,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    item.label,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: titleColor,
                    ),
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildComposerIconButton({
    required IconData icon,
    required String tooltip,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 44,
            height: 44,
            child: Icon(icon, size: 22, color: color),
          ),
        ),
      ),
    );
  }
}
