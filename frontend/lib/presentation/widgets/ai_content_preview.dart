// AI内容审核预览组件 - 实时情感分析 + 内容审核
// 类光遇温暖风格：毛玻璃卡片、柔和渐变、脉动动画

import 'dart:async';
import 'package:flutter/material.dart';
import '../../utils/app_error.dart';
import '../../utils/app_theme.dart';
import '../../data/datasources/edge_ai_service.dart';
import '../../di/service_locator.dart';

/// AI审核状态
enum ModerationStatus { idle, loading, passed, warning, rejected }

/// AI内容审核预览结果（供外部读取）
class AIPreviewResult {
  final ModerationStatus status;
  final String? message;

  const AIPreviewResult({this.status = ModerationStatus.idle, this.message});

  bool get canSubmit =>
      status == ModerationStatus.idle ||
      status == ModerationStatus.passed ||
      status == ModerationStatus.warning;
}

class AIContentPreview extends StatefulWidget {
  final String text;
  final ValueChanged<AIPreviewResult>? onResultChanged;

  const AIContentPreview({
    super.key,
    required this.text,
    this.onResultChanged,
  });

  @override
  State<AIContentPreview> createState() => _AIContentPreviewState();
}

class _AIContentPreviewState extends State<AIContentPreview>
    with SingleTickerProviderStateMixin {
  final EdgeAIService _aiService = sl<EdgeAIService>();
  Timer? _debounceTimer;

  ModerationStatus _status = ModerationStatus.idle;
  String? _sentimentLabel;
  double? _sentimentScore;
  String? _moderationMessage;
  bool _showCareHint = false;
  String? _careHintText;
  bool _abstained = false;

  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat(reverse: true);
    _pulseAnimation = Tween<double>(begin: 0.4, end: 1.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
  }

  @override
  void didUpdateWidget(covariant AIContentPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) {
      _scheduleAnalysis();
    }
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _pulseController.dispose();
    super.dispose();
  }

  void _scheduleAnalysis() {
    _debounceTimer?.cancel();

    if (widget.text.trim().length <= 10) {
      setState(() {
        _status = ModerationStatus.idle;
        _sentimentLabel = null;
        _sentimentScore = null;
        _moderationMessage = null;
        _showCareHint = false;
        _abstained = false;
      });
      _notifyResult();
      return;
    }

    setState(() => _status = ModerationStatus.loading);
    _notifyResult();

    _debounceTimer = Timer(const Duration(milliseconds: 800), _runAnalysis);
  }

  Future<void> _runAnalysis() async {
    final text = widget.text.trim();
    if (text.length <= 10) return;

    try {
      // 仅调用情感分析（内容审核为admin端点，后端在发布时已内置审核）
      final sentimentRes = await _aiService.analyzeSentiment(text);

      if (!mounted) return;

      if (sentimentRes['success'] != true) {
        setState(() {
          _status = ModerationStatus.warning;
          _sentimentLabel = null;
          _sentimentScore = null;
          _moderationMessage = sentimentRes['message']?.toString() ??
              '湖面此刻安静，写完后直接投石即可。';
          _showCareHint = false;
          _careHintText = null;
          _abstained = false;
        });
        _notifyResult();
        return;
      }
      if (sentimentRes['data'] is! Map) {
        throw StateError('Sentiment analysis payload is not a map');
      }

      // 解析情感分析结果
      final data = Map<String, dynamic>.from(sentimentRes['data'] as Map);
      final rawMood = data['mood']?.toString() ??
          data['sentiment']?.toString() ??
          data['label']?.toString();
      _sentimentLabel = _normalizeMoodLabel(rawMood);

      final score = data['score'];
      final confidence = data['calibrated_confidence'] ?? data['confidence'];
      if (score != null) {
        _sentimentScore = (score is num)
            ? score.toDouble()
            : double.tryParse(score.toString());
      } else if (confidence != null) {
        _sentimentScore = (confidence is num)
            ? confidence.toDouble()
            : double.tryParse(confidence.toString());
      }
      final abstainedRaw = data['abstained'];
      if (abstainedRaw is bool) {
        _abstained = abstainedRaw;
      } else {
        final decision = data['decision']?.toString().toLowerCase();
        _abstained = decision == 'abstain';
      }

      // 检测心理风险（情感分析结果中可能包含风险标记）
      final highRisk = data['high_risk'] == true || data['mental_risk'] == true;
      if (highRisk) {
        _showCareHint = true;
        _careHintText = data['help_tip']?.toString() ??
            '湖神看见你可能正承受很重的情绪。如果你愿意，请先联系可信任的人，也可以拨打心理援助热线：400-161-9995。';
      } else {
        _showCareHint = false;
        _careHintText = null;
      }

      // 前端不做硬拦截：不确定时给 warning 提示，由用户决定
      _status = _abstained ? ModerationStatus.warning : ModerationStatus.passed;
      _moderationMessage = _abstained ? '湖神暂时不确定当前语境，建议补充更具体的事件与感受。' : null;

      setState(() {});
      _notifyResult();
    } catch (error, stackTrace) {
      reportAppError(error, stackTrace, 'AIContentPreview._runAnalysis');
      if (!mounted) return;
      setState(() {
        _status = ModerationStatus.warning;
        _sentimentLabel = null;
        _sentimentScore = null;
        _moderationMessage = '湖面此刻安静，写完后直接投石即可。';
        _showCareHint = false;
        _careHintText = null;
        _abstained = false;
      });
      _notifyResult();
    }
  }

  void _notifyResult() {
    widget.onResultChanged?.call(AIPreviewResult(
      status: _status,
      message: _moderationMessage,
    ));
  }

  @override
  Widget build(BuildContext context) {
    if (_status == ModerationStatus.idle) {
      return const SizedBox.shrink();
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AnimatedSize(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 260),
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: isDark
              ? const Color(0xFF132238).withValues(alpha: 0.86)
              : const Color(0xFFFAFBFD).withValues(alpha: 0.88),
          border: Border.all(
            color: _cardBaseColor.withValues(alpha: isDark ? 0.36 : 0.28),
            width: 0.9,
          ),
        ),
        child: _status == ModerationStatus.loading
            ? _buildLoadingState()
            : _buildResultState(),
      ),
    );
  }

  Color get _cardBaseColor {
    switch (_status) {
      case ModerationStatus.passed:
        return AppTheme.successColor;
      case ModerationStatus.warning:
        return AppTheme.warningColor;
      case ModerationStatus.rejected:
        return AppTheme.errorColor;
      case ModerationStatus.loading:
        return AppTheme.primaryColor;
      case ModerationStatus.idle:
        return AppTheme.primaryColor;
    }
  }

  Widget _buildLoadingState() {
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final accent = Theme.of(context).colorScheme.primary;
    return AnimatedBuilder(
      animation: _pulseAnimation,
      builder: (context, child) {
        return Opacity(
          opacity: _pulseAnimation.value,
          child: Row(
            children: [
              SizedBox(
                width: 15,
                height: 15,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: accent.withValues(alpha: _pulseAnimation.value),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                '湖神正在轻声感知文字…',
                style: TextStyle(
                  fontSize: 12.5,
                  color: subtitleColor,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildResultState() {
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 审核状态行
        _buildStatusRow(),

        // 情感分析
        if (_sentimentLabel != null) ...[
          const SizedBox(height: 10),
          _buildSentimentBar(),
        ],

        // 心理关怀提示
        if (_showCareHint) ...[
          const SizedBox(height: 10),
          _buildCareHint(),
        ],

        // 审核消息
        if (_moderationMessage != null &&
            _status != ModerationStatus.passed) ...[
          const SizedBox(height: 6),
          Text(
            _moderationMessage!,
            style: TextStyle(
              fontSize: 12,
              color: subtitleColor,
              height: 1.4,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildStatusRow() {
    final titleColor = AppTheme.adaptiveTitleColor(context);
    IconData icon;
    String label;
    Color accentColor;

    switch (_status) {
      case ModerationStatus.passed:
        icon = Icons.check_circle_outline_rounded;
        label = '湖神已感知，可安心投石';
        accentColor = AppTheme.successColor;
        break;
      case ModerationStatus.warning:
        icon = Icons.info_outline_rounded;
        label = '语境较轻，可补充更多心绪';
        accentColor = AppTheme.warningColor;
        break;
      case ModerationStatus.rejected:
        icon = Icons.shield_outlined;
        label = '内容暂未通过审核';
        accentColor = AppTheme.errorColor;
        break;
      default:
        return const SizedBox.shrink();
    }

    return Row(
      children: [
        Icon(icon, size: 17, color: accentColor),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: titleColor,
            ),
          ),
        ),
      ],
    );
  }

  String _normalizeMoodLabel(String? mood) {
    if (mood == null || mood.trim().isEmpty) return 'neutral';
    final key = mood.trim().toLowerCase();
    const moodMap = {
      'happy': '开心',
      'joy': '开心',
      'love': '开心',
      'happiness': '开心',
      'calm': '平静',
      'neutral': '中性',
      'anxious': '焦虑',
      'fear': '焦虑',
      'fearful': '焦虑',
      'stressed': '焦虑',
      'worried': '焦虑',
      'sad': '难过',
      'sadness': '难过',
      'lonely': '难过',
      'angry': '愤怒',
      'anger': '愤怒',
      'surprised': '惊讶',
      'surprise': '惊讶',
      'confused': '困惑',
      'hopeful': '有希望',
      'grateful': '感恩',
      'gratitude': '感恩',
    };
    return moodMap[key] ?? mood;
  }

  double _normalizeSentimentScore(double? rawScore) {
    if (rawScore == null) return 0.5;
    if (rawScore >= -1.0 && rawScore <= 1.0) {
      return ((rawScore + 1.0) / 2.0).clamp(0.0, 1.0);
    }
    return rawScore.clamp(0.0, 1.0);
  }

  Widget _buildSentimentBar() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final score = _normalizeSentimentScore(_sentimentScore);
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              '情绪感知 · ${_sentimentLabel ?? "分析中"}',
              style: TextStyle(
                fontSize: 12,
                color: subtitleColor,
              ),
            ),
            Text(
              '${(score * 100).toInt()}%',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: accent,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: SizedBox(
            height: 5,
            child: Stack(
              children: [
                Container(
                  color: (isDark ? Colors.white : AppTheme.primaryColor)
                      .withValues(alpha: isDark ? 0.10 : 0.12),
                ),
                FractionallySizedBox(
                  widthFactor: score,
                  child: Container(
                    decoration: BoxDecoration(
                      color: accent,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCareHint() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: AppTheme.sealVermilion.withValues(alpha: isDark ? 0.16 : 0.08),
        border: Border.all(
          color: AppTheme.sealVermilion.withValues(alpha: isDark ? 0.34 : 0.24),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.favorite_outline_rounded,
            size: 17,
            color: AppTheme.sealVermilion,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _careHintText ?? '',
              style: TextStyle(
                fontSize: 12,
                height: 1.5,
                color: titleColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
