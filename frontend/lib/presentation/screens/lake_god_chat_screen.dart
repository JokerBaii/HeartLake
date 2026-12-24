// 湖神聊天界面
//
// AI 陪伴对话页面，采用「澄澈湖蓝 + Apple HIG Liquid Glass + 开放水面」设计语言。


import 'dart:ui';

import 'package:flutter/material.dart';

import '../../data/datasources/edge_ai_service.dart';
import '../../data/datasources/lake_god_service.dart';
import '../../di/service_locator.dart';
import '../../utils/app_error.dart';
import '../../utils/app_theme.dart';
import '../../utils/mood_colors.dart';
import '../widgets/lake_top_dock.dart';
import '../widgets/water_background.dart';
import '../providers/theme_provider.dart';

/// 湖神聊天页面
///
/// 用户与 AI 湖神的对话界面，集成 EdgeAI 情绪脉搏感知与后端陪伴回复。
class LakeGodChatScreen extends StatefulWidget {
  const LakeGodChatScreen({super.key});

  @override
  State<LakeGodChatScreen> createState() => _LakeGodChatScreenState();
}

class _LakeGodChatScreenState extends State<LakeGodChatScreen> {
  final LakeGodService _service = sl<LakeGodService>();
  final EdgeAIService _edgeAIService = sl<EdgeAIService>();
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final List<Map<String, dynamic>> _messages = [];
  bool _isSending = false;
  bool _isLoadingHistory = false;
  String? _historyError;

  // 情绪脉搏数据
  Map<String, dynamic>? _emotionPulse;
  bool _isPulseLoading = true;

  @override
  void initState() {
    super.initState();
    _initSession();
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  /// 初始化会话：并行加载历史消息和情绪脉搏
  Future<void> _initSession() async {
    final results = await Future.wait([
      _loadHistory(),
      _loadEmotionPulse(),
    ]);
    if (results.first == true && _messages.isEmpty && mounted) {
      _addWelcome();
    }
  }

  /// 加载历史消息
  Future<bool> _loadHistory() async {
    if (mounted) setState(() => _isLoadingHistory = true);
    try {
      final result = await _service.getMessages();
      if (!mounted) return false;
      if (result['success'] != true) {
        setState(() {
          _historyError = result['message']?.toString() ?? '历史消息加载失败';
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_historyError!)),
        );
        return false;
      }

      final history = (result['messages'] as List? ?? const [])
          .whereType<Map>()
          .map(
            (msg) => <String, dynamic>{
              'content': msg['content'] ?? '',
              'is_mine': msg['role'] == 'user',
              'mood': msg['mood'],
              'created_at': msg['created_at'],
            },
          )
          .toList();

      setState(() {
        _messages
          ..clear()
          ..addAll(history);
        _historyError = null;
      });
      if (history.isNotEmpty) {
        _scrollToBottom();
      }
      return true;
    } catch (error, stackTrace) {
      reportAppError(error, stackTrace, 'LakeGodChatScreen._loadHistory');
      if (mounted) {
        setState(() {
          _historyError = '历史消息加载失败，请稍后重试';
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('历史消息加载失败，请稍后重试')),
        );
      }
      return false;
    } finally {
      if (mounted) setState(() => _isLoadingHistory = false);
    }
  }

  /// 加载情绪脉搏（公开端点）
  Future<bool> _loadEmotionPulse() async {
    if (mounted) setState(() => _isPulseLoading = true);
    try {
      final result = await _edgeAIService.getEmotionPulse();
      if (!mounted) return false;

      if (result['success'] == true && result['data'] is Map) {
        setState(() {
          _emotionPulse = Map<String, dynamic>.from(result['data'] as Map);
        });
        return true;
      }
      return false;
    } catch (error, stackTrace) {
      reportAppError(error, stackTrace, 'LakeGodChatScreen._loadEmotionPulse');
      return false;
    } finally {
      if (mounted) setState(() => _isPulseLoading = false);
    }
  }

  /// 下拉刷新 - 重新加载历史消息和情绪脉搏
  Future<void> _onRefresh() async {
    final results = await Future.wait([
      _loadHistory(),
      _loadEmotionPulse(),
    ]);
    if (results.first == true && _messages.isEmpty) {
      _addWelcome();
    }
  }

  /// 添加湖神欢迎语到消息列表
  void _addWelcome() {
    setState(() {
      _messages.add({
        'content': '你好，我是湖神。此刻有什么心事，想放在湖边慢慢说吗？',
        'is_mine': false,
      });
    });
  }

  /// 在下一帧将消息列表滚动到底部
  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients && _scrollController.offset > 0) {
        _scrollController.animateTo(
          0.0,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  /// 发送消息给湖神并刷新情绪脉搏
  Future<void> _sendMessage() async {
    final content = _controller.text.trim();
    if (content.isEmpty || _isSending) return;

    setState(() => _isSending = true);

    try {
      final messenger = ScaffoldMessenger.of(context);
      final result = await _service.sendMessage(content);

      if (mounted) {
        if (result['success'] != true || result['data'] is! Map) {
          setState(() => _isSending = false);
          messenger.showSnackBar(
            SnackBar(
              content: Text(result['message']?.toString() ?? '消息发送失败，请稍后再试'),
            ),
          );
          return;
        }
        final data = result['data'] as Map<String, dynamic>;
        final reply = data['reply']?.toString();
        final mood = data['mood']?.toString();
        final responseSource =
            data['response_source']?.toString() ?? data['source']?.toString();
        final degraded =
            data['degraded'] == true || responseSource == 'local_fallback';
        final warning =
            data['warning']?.toString() ?? data['ai_error']?.toString();
        setState(() {
          _isSending = false;
          _messages.add({
            'content': content,
            'is_mine': true,
            if (mood != null) 'mood': mood,
          });
          _messages.add({
            'content': reply,
            'is_mine': false,
            if (mood != null) 'mood': mood,
          });
        });
        _controller.clear();
        _scrollToBottom();
        if (degraded) {
          messenger.showSnackBar(
            SnackBar(
              content: Text(
                warning == null || warning.trim().isEmpty
                    ? '远端湖神暂不可用，当前为本地陪伴回复'
                    : '远端湖神暂不可用，当前为本地陪伴回复: $warning',
              ),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }

      await _loadEmotionPulse();
    } catch (error, stackTrace) {
      reportAppError(error, stackTrace, 'LakeGodChatScreen._sendMessage');
      if (mounted) {
        final messenger = ScaffoldMessenger.of(context);
        setState(() => _isSending = false);
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              error.toString().replaceFirst(RegExp(r'^Exception:\s*'), ''),
            ),
          ),
        );
      }
    }
  }

  /// 情绪中文映射
  String _moodLabel(String? mood) {
    if (mood == null) return '';
    final normalized = MoodColors.fromString(mood);
    return MoodColors.getConfig(normalized).name;
  }

  /// 情绪趋势中文映射
  String _trendLabel(String? trend) {
    const map = {
      'stable': '平稳',
      'rising': '回暖',
      'falling': '趋缓',
      'volatile': '波动',
    };
    if (trend == null) return '未知';
    return map[trend.toLowerCase()] ?? trend;
  }

  /// 根据情绪趋势斜率判断趋势方向
  String _trendFromSlope(dynamic slopeRaw) {
    final slope = slopeRaw is num ? slopeRaw.toDouble() : 0.0;
    if (slope > 0.03) return 'rising';
    if (slope < -0.03) return 'falling';
    return 'stable';
  }

  double _normalizedPulseScore() {
    if (_emotionPulse == null) return 0.5;
    final explicit = _emotionPulse!['normalized_score'];
    if (explicit is num) {
      return explicit.toDouble().clamp(0.0, 1.0);
    }
    final raw = ((_emotionPulse!['avg_score'] ?? 0.0) as num).toDouble();
    return ((raw.clamp(-1.0, 1.0) + 1.0) / 2.0).clamp(0.0, 1.0);
  }

  /// 情绪对应自适应强调色
  Color _moodColor(String? mood, Brightness brightness) {
    if (mood == null) {
      return brightness == Brightness.dark
          ? AppTheme.primaryLightColor
          : AppTheme.primaryColor;
    }
    final normalized = MoodColors.fromString(mood);
    return MoodColors.getConfig(normalized).adaptiveAccentColor(brightness);
  }

  /// 脉搏点色（纯正湖蓝系与暖琥珀，零青绿）
  Color _pulseColor(bool isDark) {
    if (_emotionPulse == null) {
      return isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    }
    final normalized = _normalizedPulseScore();
    if (normalized >= 0.65) {
      return isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    }
    if (normalized >= 0.4) {
      return isDark ? const Color(0xFF93C5FD) : AppTheme.secondaryColor;
    }
    return AppTheme.warmOrange;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    final topInset =
        MediaQuery.of(context).padding.top + kLakeTopDockHeight + 12;
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return Scaffold(
      extendBodyBehindAppBar: true,
      resizeToAvoidBottomInset: true,
      backgroundColor: Colors.transparent,
      appBar: LakeTopDock(
        title: '湖神',
        showBack: true,
        actions: [
          LakeDockActionButton(
            icon: Icons.refresh_rounded,
            tooltip: '刷新对话与脉搏',
            onPressed: _onRefresh,
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned.fill(
            child: WaterBackground(showHorizon: true, scene: LakeBackdropStyle.tingyue),
          ),
          Column(
            children: [
              SizedBox(height: topInset),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: _buildEmotionPulsePill(context, isDark),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _onRefresh,
                  color: accent,
                  child: _isLoadingHistory && _messages.isEmpty
                      ? Center(
                          child: CircularProgressIndicator(
                            color: accent,
                            strokeWidth: 2.4,
                          ),
                        )
                      : _historyError != null && _messages.isEmpty
                          ? _buildHistoryErrorView(context, isDark)
                          : Align(
                              alignment: Alignment.topCenter,
                              child: ListView.separated(
                                controller: _scrollController,
                                reverse: true,
                                shrinkWrap: true,
                                physics: const BouncingScrollPhysics(
                                  parent: AlwaysScrollableScrollPhysics(),
                                ),
                                padding: const EdgeInsets.fromLTRB(
                                  18,
                                  8,
                                  18,
                                  14,
                                ),
                                itemCount: _messages.length,
                                separatorBuilder: (_, __) => Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 6),
                                  child: _buildWaterHairline(isDark),
                                ),
                                itemBuilder: (context, index) =>
                                    _buildMessageBubble(
                                  _messages[_messages.length - 1 - index],
                                ),
                              ),
                            ),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(14, 6, 14, bottomInset + 10),
                child: _buildFloatingGlassComposer(context, isDark),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryErrorView(BuildContext context, bool isDark) {
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    final titleColor = AppTheme.adaptiveTitleColor(context);

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        const SizedBox(height: 120),
        Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Column(
              children: [
                Text(
                  _historyError!,
                  style: TextStyle(color: titleColor, fontSize: 14.5),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: _loadHistory,
                  style: FilledButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor:
                        isDark ? const Color(0xFF0A192F) : Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(22),
                    ),
                  ),
                  child: const Text('重试'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// 轻盈液态玻璃情绪脉搏胶囊
  Widget _buildEmotionPulsePill(BuildContext context, bool isDark) {
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final pulseAccent = _pulseColor(isDark);

    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: Container(
          padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF0D1B30).withValues(alpha: 0.70)
                : const Color(0xFFFAFBFD).withValues(alpha: 0.76),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isDark
                  ? const Color(0xFFBFDBFE).withValues(alpha: 0.14)
                  : Colors.white.withValues(alpha: 0.72),
              width: 1,
            ),
          ),
          child: _isPulseLoading
              ? Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 1.8,
                        color: pulseAccent,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '正在感知湖面脉搏...',
                      style: TextStyle(
                        color: subtitleColor,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                )
              : Row(
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: pulseAccent.withValues(alpha: 0.16),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.water_drop_outlined,
                        size: 16,
                        color: pulseAccent,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '湖面情绪脉搏',
                            style: TextStyle(
                              color: titleColor,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _emotionPulse != null
                                ? '均值 ${_normalizedPulseScore().toStringAsFixed(2)}'
                                    ' · 趋势${_trendLabel(_trendFromSlope(_emotionPulse!['trend_slope']))}'
                                    ' · ${_emotionPulse!['sample_count'] ?? 0}条样本'
                                : '暂无样本数据',
                            style: TextStyle(
                              color: subtitleColor,
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(
                      width: 44,
                      height: 44,
                      child: IconButton(
                        onPressed: _loadEmotionPulse,
                        tooltip: '刷新情绪脉搏',
                        icon: Icon(
                          Icons.sync_rounded,
                          size: 18,
                          color: subtitleColor,
                        ),
                      ),
                    ),
                  ],
                ),
        ),
    );
  }

  /// 开放水面 + 轻盈毛玻璃消息气泡
  Widget _buildMessageBubble(Map<String, dynamic> message) {
    final brightness = Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final isMe = message['is_mine'] == true;
    final mood = message['mood'] as String?;
    final moodText = _moodLabel(mood);
    final moodAccent = _moodColor(mood, brightness);

    return Column(
      crossAxisAlignment:
          isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment:
              isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!isMe) ...[
              Container(
                width: 32,
                height: 32,
                margin: const EdgeInsets.only(top: 2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: accent.withValues(alpha: isDark ? 0.16 : 0.12),
                  border: Border.all(
                    color: accent.withValues(alpha: 0.24),
                    width: 0.8,
                  ),
                ),
                child: Icon(
                  Icons.auto_awesome_rounded,
                  size: 16,
                  color: accent,
                ),
              ),
              const SizedBox(width: 10),
            ],
            Flexible(
              child: ClipRRect(
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(20),
                  topRight: const Radius.circular(20),
                  bottomLeft: Radius.circular(isMe ? 20 : 6),
                  bottomRight: Radius.circular(isMe ? 6 : 20),
                ),
                child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 15,
                      vertical: 11,
                    ),
                    constraints: BoxConstraints(
                      maxWidth: MediaQuery.of(context).size.width * 0.74,
                    ),
                    decoration: BoxDecoration(
                      color: isMe
                          ? (isDark
                              ? AppTheme.primaryColor.withValues(alpha: 0.92)
                              : AppTheme.primaryColor)
                          : (isDark
                              ? const Color(0xFF0D1B30).withValues(alpha: 0.70)
                              : const Color(0xFFFAFBFD).withValues(alpha: 0.76)),
                      borderRadius: BorderRadius.only(
                        topLeft: const Radius.circular(20),
                        topRight: const Radius.circular(20),
                        bottomLeft: Radius.circular(isMe ? 20 : 6),
                        bottomRight: Radius.circular(isMe ? 6 : 20),
                      ),
                      border: Border.all(
                        color: isMe
                            ? Colors.white
                                .withValues(alpha: isDark ? 0.16 : 0.20)
                            : (isDark
                                ? const Color(0xFFBFDBFE)
                                    .withValues(alpha: 0.14)
                                : Colors.white.withValues(alpha: 0.72)),
                        width: 1,
                      ),
                    ),
                    child: Text(
                      message['content']?.toString() ?? '',
                      style: TextStyle(
                        color: isMe ? Colors.white : titleColor,
                        fontSize: 15,
                        height: 1.55,
                      ),
                    ),
                  ),
              ),
            ),
          ],
        ),
        if (isMe && moodText.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6, right: 4),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(
                color: moodAccent.withValues(alpha: isDark ? 0.18 : 0.12),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: moodAccent.withValues(alpha: 0.25),
                  width: 0.8,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.spa_outlined, size: 11, color: moodAccent),
                  const SizedBox(width: 4),
                  Text(
                    moodText,
                    style: TextStyle(
                      color: moodAccent,
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  /// 悬浮液态玻璃底部输入胶囊（44x44 触控热区）
  Widget _buildFloatingGlassComposer(BuildContext context, bool isDark) {
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);

    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            color: isDark
                ? const Color(0xFF16253D).withValues(alpha: 0.72)
                : Colors.white.withValues(alpha: 0.66),
            border: Border.all(
              color: isDark
                  ? const Color(0xFFBFDBFE).withValues(alpha: 0.18)
                  : Colors.white.withValues(alpha: 0.82),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: (isDark ? Colors.black : const Color(0xFF1B52A8))
                    .withValues(alpha: isDark ? 0.36 : 0.12),
                blurRadius: 20,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: _controller,
                  keyboardType: TextInputType.text,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.send,
                  // 提交输入法组合文本，避免默认失焦造成键盘收起。
                  onEditingComplete: _controller.clearComposing,
                  onSubmitted: (_) => _sendMessage(),
                  style: TextStyle(
                    color: titleColor,
                    fontSize: 15,
                    height: 1.4,
                  ),
                  decoration: InputDecoration(
                    hintText: '和湖神说说心里话...',
                    hintStyle: TextStyle(
                      color: subtitleColor.withValues(alpha: 0.8),
                      fontSize: 14.5,
                    ),
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 11),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: _isSending ? null : _sendMessage,
                  customBorder: const CircleBorder(),
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: accent,
                    ),
                    child: Center(
                      child: _isSending
                          ? SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: isDark
                                    ? const Color(0xFF0A192F)
                                    : Colors.white,
                              ),
                            )
                          : Icon(
                              Icons.arrow_upward_rounded,
                              size: 21,
                              color: isDark
                                  ? const Color(0xFF0A192F)
                                  : Colors.white,
                            ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWaterHairline(bool isDark) {
    return Container(
      height: 0.7,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Colors.transparent,
            (isDark ? const Color(0xFFBFDBFE) : AppTheme.primaryColor)
                .withValues(alpha: isDark ? 0.11 : 0.09),
            Colors.transparent,
          ],
        ),
      ),
    );
  }
}
