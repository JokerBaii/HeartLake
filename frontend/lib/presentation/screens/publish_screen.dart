// 发布石头界面
//
// 投石编辑页面，支持情绪选择、标签添加和内容审核。

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../utils/app_error.dart';
import '../widgets/water_background.dart';
import '../widgets/lake_top_dock.dart';
import '../widgets/psych_support_dialog.dart';
import '../widgets/ai_content_preview.dart';
import '../../utils/app_theme.dart';
import '../../utils/mood_colors.dart';
import '../../data/datasources/stone_service.dart';
import '../../data/datasources/cache_service.dart';
import '../../di/service_locator.dart';
import '../providers/edge_ai_provider.dart';
import '../providers/theme_provider.dart';

/// 投石（发布石头）页面
///
/// 用户在此编写心声并投入心湖，核心流程：
/// 1. 输入文字内容（最多 500 字）
/// 2. 端侧 EdgeAI 实时分析情绪，自动选择情绪标签和背景色
/// 3. AI 内容预览（摘要、情绪分析结果）
/// 4. 提交到后端，成功后清除缓存并返回
///
/// 如果 EdgeAI 检测到心理风险内容，会弹出 [PsychSupportDialog]
/// 提供心理援助资源引导。
class PublishScreen extends StatefulWidget {
  const PublishScreen({super.key, this.onPublished});

  final VoidCallback? onPublished;

  @override
  State<PublishScreen> createState() => _PublishScreenState();
}

/// 投石页面状态管理
///
/// 核心状态：
/// - 文本输入与 debounce 定时器
/// - EdgeAI 情绪分析结果与 AI 建议心情
/// - 手动/自动心情选择的锁定机制
/// - AI 内容预览的异步合并（通过 postFrameCallback 避免 build 期间 setState）
class _PublishScreenState extends State<PublishScreen> {
  final TextEditingController _contentController = TextEditingController();
  final StoneService _stoneService = sl<StoneService>();
  final EdgeAIProvider _provider = EdgeAIProvider();
  String _selectedType = 'medium';
  String _selectedColor = '#ADA59E';
  MoodType _selectedMood = MoodType.neutral; // 新增：选中的心情
  bool _isAnonymous = false; // 默认公开网名与头像，可随时一键切回匿名漂流
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _loadIdentityPreference();
  }

  Future<void> _loadIdentityPreference() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getBool('publish_default_anonymous');
      if (mounted && saved != null) {
        setState(() => _isAnonymous = saved);
      }
    } catch (_) {}
  }

  Future<void> _toggleAnonymousMode() async {
    HapticFeedback.selectionClick();
    final next = !_isAnonymous;
    setState(() => _isAnonymous = next);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('publish_default_anonymous', next);
    } catch (_) {}
  }
  Map<String, double>? _emotionResult;
  String? _topEmotion;
  Timer? _debounceTimer;
  Timer? _aiPulseTimer;
  AIPreviewResult _previewResult = const AIPreviewResult();
  MoodType? _aiSuggestedMood;
  MoodType? _aiPulseMood;
  double _aiSuggestionConfidence = 0.0;
  bool _manualMoodLocked = false;
  int _analysisSeq = 0;
  AIPreviewResult? _pendingPreviewResult;
  bool _previewApplyScheduled = false;

  /// 接收 AIContentPreview 的结果回调，合并到下一帧统一刷新，避免 build 期间 setState
  void _handlePreviewResultChanged(AIPreviewResult preview) {
    final unchanged = _previewResult.status == preview.status &&
        _previewResult.message == preview.message;
    if (unchanged) return;
    _pendingPreviewResult = preview;
    if (_previewApplyScheduled) return;
    _previewApplyScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _previewApplyScheduled = false;
      final pending = _pendingPreviewResult;
      _pendingPreviewResult = null;
      if (!mounted || pending == null) return;
      setState(() => _previewResult = pending);
    });
  }

  final List<({String key, String label, String hint})> _stoneTypes = const [
    (key: 'light', label: '轻石', hint: '随波轻漾'),
    (key: 'medium', label: '中石', hint: '缓沉生涟'),
    (key: 'heavy', label: '重石', hint: '静听回响'),
  ];

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    final selectedMoodConfig = MoodColors.getConfig(_selectedMood);
    final paperBg = isDark
        ? const Color(0xFF0D1B30).withValues(alpha: 0.70)
        : const Color(0xFFFAFBFD).withValues(alpha: 0.76);
    final paperBorder = isDark
        ? const Color(0xFFA8CCF0).withValues(alpha: 0.16)
        : Colors.white.withValues(alpha: 0.58);
    final moodDotColor =
        selectedMoodConfig.adaptiveAccentColor(Theme.of(context).brightness);

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Scaffold(
        extendBodyBehindAppBar: true,
        backgroundColor: isDark ? AppTheme.nightDeep : AppTheme.backgroundColor,
        appBar: const LakeTopDock(title: '投石'),
        body: Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fill(
              child: WaterBackground(
                showHorizon: true,
                horizonRatio: 0.21,
                moodTint: selectedMoodConfig.primary,
                scene: LakeBackdropStyle.muxia,
              ),
            ),
            SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: EdgeInsets.only(
                top: MediaQuery.of(context).padding.top +
                    kLakeTopDockHeight +
                    16,
                left: 20,
                right: 20,
                bottom: 112,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 宋韵宣纸手笺：统一留白、朱砂印点与柔和书写区
                  Container(
                    decoration: BoxDecoration(
                      color: paperBg,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: paperBorder, width: 0.9),
                      boxShadow: [
                        BoxShadow(
                          color: (isDark
                                  ? Colors.black
                                  : const Color(0xFF1E3E66))
                              .withValues(alpha: isDark ? 0.22 : 0.05),
                          blurRadius: 18,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // 宣纸顶眉：朱砂印点 + 匿名手笺 + 字数
                        Padding(
                          padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
                          child: Row(
                            children: [
                              Container(
                                width: 7,
                                height: 7,
                                decoration: const BoxDecoration(
                                  color: AppTheme.sealVermilion,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                _isAnonymous ? '匿名手笺' : '署名手笺',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 1.4,
                                  color: subtitleColor,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                '${_contentController.text.length} / 500',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
                                  color: _contentController.text.length > 450
                                      ? AppTheme.sealVermilion
                                      : subtitleColor.withValues(alpha: 0.78),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Divider(
                          height: 1,
                          thickness: 0.6,
                          indent: 18,
                          endIndent: 18,
                          color: paperBorder.withValues(alpha: 0.7),
                        ),
                        // 开放无边框书写区域
                        TextField(
                          controller: _contentController,
                          minLines: 6,
                          maxLines: 10,
                          maxLength: 500,
                          onChanged: _onContentChanged,
                          decoration: InputDecoration(
                            hintText: '将此刻想说的话，轻轻落于纸上…',
                            hintStyle: TextStyle(
                              color: subtitleColor.withValues(alpha: 0.65),
                              fontSize: 15.5,
                              height: 1.7,
                            ),
                            counterText: '',
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            contentPadding:
                                const EdgeInsets.fromLTRB(18, 14, 18, 12),
                          ),
                          style: TextStyle(
                            fontSize: 16,
                            height: 1.72,
                            color: titleColor,
                          ),
                        ),
                        // 宣纸落款：当前情绪印记与匿名保护
                        Padding(
                          padding: const EdgeInsets.fromLTRB(18, 4, 18, 14),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: moodDotColor.withValues(
                                      alpha: isDark ? 0.16 : 0.10),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 6,
                                      height: 6,
                                      decoration: BoxDecoration(
                                        color: moodDotColor,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      selectedMoodConfig.name,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: moodDotColor,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Spacer(),
                              GestureDetector(
                                onTap: _toggleAnonymousMode,
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _isAnonymous
                                        ? (isDark
                                            ? Colors.white
                                                .withValues(alpha: 0.08)
                                            : const Color(0xFFE7EEF6))
                                        : accent.withValues(
                                            alpha: isDark ? 0.22 : 0.12),
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: _isAnonymous
                                          ? paperBorder
                                          : accent.withValues(alpha: 0.35),
                                      width: 0.8,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        _isAnonymous
                                            ? Icons.shield_outlined
                                            : Icons.person_outline_rounded,
                                        size: 13.5,
                                        color: _isAnonymous
                                            ? subtitleColor
                                            : accent,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        _isAnonymous ? '匿名漂流' : '公开网名',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                          color: _isAnonymous
                                              ? subtitleColor
                                              : accent,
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
                  ),

                  // 合并为单条克制的湖神情绪感知提示
                  if (_aiSuggestedMood != null) ...[
                    const SizedBox(height: 12),
                    _buildAIMoodSuggestionBanner(),
                  ] else if (_emotionResult != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: paperBg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: paperBorder, width: 0.8),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.auto_awesome_rounded,
                            size: 15,
                            color: accent,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _buildAIHintText(),
                              style: TextStyle(
                                fontSize: 12.5,
                                color: titleColor,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  if (_contentController.text.trim().length >= 8) ...[
                    const SizedBox(height: 12),
                    AIContentPreview(
                      text: _contentController.text,
                      onResultChanged: _handlePreviewResultChanged,
                    ),
                  ],

                  const SizedBox(height: 22),

                  // 心情选择区
                  _buildSectionLabel(context, '此刻心境'),
                  const SizedBox(height: 10),
                  _buildMoodSelector(),

                  const SizedBox(height: 22),

                  // 石头分量：统一三段宣纸胶囊选择器
                  _buildSectionLabel(context, '石之分量'),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: paperBg,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: paperBorder, width: 0.8),
                    ),
                    child: Row(
                      children: _stoneTypes.map((item) {
                        final isSelected = _selectedType == item.key;
                        return Expanded(
                          child: GestureDetector(
                            onTap: () {
                              setState(() {
                                _selectedType = item.key;
                                _updateStoneColor();
                              });
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              curve: Curves.easeOutCubic,
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              decoration: BoxDecoration(
                                color: isSelected ? accent : Colors.transparent,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    item.label,
                                    style: TextStyle(
                                      color: isSelected
                                          ? (isDark
                                              ? const Color(0xFF0A1525)
                                              : Colors.white)
                                          : titleColor,
                                      fontWeight: isSelected
                                          ? FontWeight.w700
                                          : FontWeight.w600,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    item.hint,
                                    style: TextStyle(
                                      color: isSelected
                                          ? (isDark
                                              ? const Color(0xFF0A1525)
                                                  .withValues(alpha: 0.76)
                                              : Colors.white
                                                  .withValues(alpha: 0.84))
                                          : subtitleColor,
                                      fontSize: 10.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),

                  const SizedBox(height: 28),

                  // 投石入湖按钮
                  _PublishButton(
                    isSubmitting: _isSubmitting,
                    onPressed: _submitStone,
                    moodConfig: selectedMoodConfig,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionLabel(BuildContext context, String label) {
    return AppTheme.sectionLabelPill(
      context,
      label,
      margin: EdgeInsets.zero,
    );
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _aiPulseTimer?.cancel();
    _contentController.dispose();
    super.dispose();
  }

  /// 文本变化回调，500ms debounce 后触发 EdgeAI 情绪分析
  ///
  /// 使用递增序列号 [_analysisSeq] 丢弃过期的分析结果
  void _onContentChanged(String text) {
    _debounceTimer?.cancel();
    final trimmed = text.trim();
    if (trimmed.length < 4) {
      setState(() {
        _emotionResult = null;
        _topEmotion = null;
        _aiSuggestedMood = null;
        _aiSuggestionConfidence = 0.0;
        _manualMoodLocked = false;
      });
      return;
    }
    final currentSeq = ++_analysisSeq;
    _debounceTimer = Timer(const Duration(milliseconds: 500), () async {
      final snapshot = _contentController.text.trim();
      if (snapshot.isEmpty) return;
      try {
        final result = await _provider.classifyText(snapshot);
        if (!mounted || currentSeq != _analysisSeq) return;
        if (_contentController.text.trim() != snapshot) return;

        final topEmotion = _provider.lastEmotion;
        final topConfidence =
            topEmotion == null ? 0.0 : (result[topEmotion] ?? 0.0);
        final suggestedMood =
            topEmotion == null ? null : MoodColors.fromString(topEmotion);
        var autoSelected = false;
        setState(() {
          _emotionResult = result;
          _topEmotion = topEmotion;
          autoSelected = _applyAIMoodSuggestion(suggestedMood, topConfidence);
        });
        if (autoSelected && suggestedMood != null) {
          _triggerAIMoodPulse(suggestedMood);
        }
      } catch (error, stackTrace) {
        reportAppError(error, stackTrace, 'PublishScreen._onContentChanged');
        if (!mounted || currentSeq != _analysisSeq) return;
        if (_contentController.text.trim() != snapshot) return;
        setState(() {
          _emotionResult = null;
          _topEmotion = null;
          _aiSuggestedMood = null;
          _aiSuggestionConfidence = 0.0;
          _manualMoodLocked = false;
          _aiPulseMood = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('此刻请以你的真实感受为准'),
          ),
        );
      }
    });
  }

  /// 构建情绪感知提示文本
  String _buildAIHintText() {
    if (_provider.usedLocalFallback && _provider.lastRemoteWarning != null) {
      return '湖面已轻声感知到你的心绪';
    }
    if (_topEmotion == null || _emotionResult == null) return '正在感受字里行间的情绪…';
    final confidence = _emotionResult![_topEmotion!] ?? 0.0;
    if (confidence < 0.45) {
      return '字里行间透着一份平和';
    }
    return '湖神感知此刻心境偏向「${_provider.getEmotionLabel(_topEmotion!)}」';
  }

  /// 尝试将 AI 建议的心情应用到选择器
  ///
  /// 仅在用户未手动锁定、置信度 >= 0.58 且与当前选择不同时才自动切换。
  /// 返回 true 表示成功应用了建议。
  bool _applyAIMoodSuggestion(MoodType? suggestedMood, double confidence) {
    _aiSuggestedMood = suggestedMood;
    _aiSuggestionConfidence = confidence.clamp(0.0, 1.0).toDouble();
    if (suggestedMood == null) return false;
    if (_manualMoodLocked && _selectedMood != suggestedMood) return false;
    if (_aiSuggestionConfidence < 0.58) return false;
    if (_selectedMood == suggestedMood) return false;
    _selectedMood = suggestedMood;
    _updateStoneColor();
    return true;
  }

  /// 触发 AI 建议心情的脉冲放大动画，1.4 秒后自动消失
  void _triggerAIMoodPulse(MoodType mood) {
    _aiPulseTimer?.cancel();
    if (!mounted) return;
    setState(() => _aiPulseMood = mood);
    _aiPulseTimer = Timer(const Duration(milliseconds: 1400), () {
      if (!mounted) return;
      setState(() => _aiPulseMood = null);
    });
  }

  /// AI 心情建议横幅，展示联动状态和置信度，支持手动接管
  Widget _buildAIMoodSuggestionBanner() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final mood = _aiSuggestedMood;
    if (mood == null) return const SizedBox.shrink();
    final config = MoodColors.getConfig(mood);
    final linked = _selectedMood == mood && !_manualMoodLocked;
    final confidence = (_aiSuggestionConfidence * 100).toStringAsFixed(0);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isDark
            ? config.primary.withValues(alpha: 0.20)
            : config.primary.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: config.primary.withValues(alpha: isDark ? 0.40 : 0.28)),
      ),
      child: Row(
        children: [
          Icon(Icons.auto_awesome, size: 16, color: config.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              linked
                  ? '湖神已联动心情到「${config.name}」$confidence%'
                  : '湖神建议「${config.name}」$confidence%',
              style: TextStyle(
                color: config.primary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          TextButton(
            onPressed: () {
              setState(() => _manualMoodLocked = true);
            },
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 30),
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            child: Text(
              linked ? '手动接管' : '保持手动',
              style: const TextStyle(fontSize: 11),
            ),
          ),
        ],
      ),
    );
  }

  // 提交石头，内容审核由后端完成
  /// 校验输入和预览状态后提交到后端，成功后清除缓存并返回上一页。
  /// 若后端检测到高风险内容（403），弹出心理支持弹窗。
  Future<void> _submitStone() async {
    if (_contentController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('请输入内容'),
          backgroundColor: AppTheme.warningColor,
        ),
      );
      return;
    }
    if (!_previewResult.canSubmit) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('请先轻调这段文字后再投石'),
          backgroundColor: AppTheme.warningColor,
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      // 内容审核由后端 StoneController.createStone 内置的
      // ContentFilter::checkContentSafety() 完成，高危内容返回403
      final result = await _stoneService.createStone(
        content: _contentController.text.trim(),
        stoneType: _selectedType,
        stoneColor: _selectedColor,
        moodType: _selectedMood.name,
        isAnonymous: _isAnonymous,
      );

      if (!mounted) return;

      if (result['success'] == true) {
        if (result['stone_id'] == null) {
          reportAppError(
            StateError('createStone succeeded without stone_id'),
            StackTrace.current,
            'PublishScreen._submitStone',
          );
        }
        // 清除石头列表缓存，确保刷新能拿到最新数据
        CacheService().removeByPrefix('stones_');

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('你的石头已投入湖中，等待涟漪...'),
            backgroundColor: AppTheme.skyBlue,
          ),
        );
        _contentController.clear();
        setState(() {
          _selectedType = 'medium';
          _selectedColor = '#ADA59E';
          _selectedMood = MoodType.neutral;
          _emotionResult = null;
          _topEmotion = null;
          _aiSuggestedMood = null;
          _aiSuggestionConfidence = 0.0;
          _manualMoodLocked = false;
          _aiPulseMood = null;
          _previewResult = const AIPreviewResult();
        });
        widget.onPublished?.call();
        if (mounted && Navigator.of(context).canPop()) {
          Navigator.pop(context, true);
        }
      } else if (result['high_risk'] == true) {
        final tip = result['help_tip']?.toString();
        if (mounted) {
          PsychSupportDialog.show(context, helpTip: tip);
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(result['message'] ?? '投石失败'),
            backgroundColor: AppTheme.errorColor,
          ),
        );
      }
    } catch (error, stackTrace) {
      reportAppError(error, stackTrace, 'PublishScreen._submitStone');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('暂时没能投出，请稍后再试'),
            backgroundColor: AppTheme.errorColor,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  // 心情选择器UI
  /// 严格的 2×4 对称宣纸网格心情选择器（左右齐边、等宽等高、绝不参差）
  Widget _buildMoodSelector() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final moods = MoodColors.allMoods;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final paperBg = isDark
        ? const Color(0xFF0D1B30).withValues(alpha: 0.70)
        : const Color(0xFFFAFBFD).withValues(alpha: 0.76);
    final paperBorder = isDark
        ? const Color(0xFFA8CCF0).withValues(alpha: 0.16)
        : Colors.white.withValues(alpha: 0.58);

    const columns = 4;
    final rowCount = (moods.length / columns).ceil();

    return Column(
      children: List.generate(rowCount, (rowIndex) {
        final start = rowIndex * columns;
        return Padding(
          padding: EdgeInsets.only(bottom: rowIndex < rowCount - 1 ? 8 : 0),
          child: Row(
            children: List.generate(columns, (colIndex) {
              final itemIndex = start + colIndex;
              if (itemIndex >= moods.length) {
                return Expanded(
                  child: SizedBox(
                    width: colIndex < columns - 1 ? 8 : 0,
                  ),
                );
              }
              final mood = moods[itemIndex];
              final config = MoodColors.getConfig(mood);
              final isSelected = _selectedMood == mood;
              final isSuggested = _aiSuggestedMood == mood;
              final isPulsing = _aiPulseMood == mood;
              final chipAccent =
                  config.adaptiveAccentColor(Theme.of(context).brightness);
              final selectedBg = isDark ? chipAccent : config.primary;
              final onSelected = selectedBg.computeLuminance() > 0.35
                  ? const Color(0xFF0A1525)
                  : Colors.white;

              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(
                    right: colIndex < columns - 1 ? 8 : 0,
                  ),
                  child: AnimatedScale(
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutBack,
                    scale: isPulsing ? 1.05 : 1.0,
                    child: GestureDetector(
                      onTap: () {
                        setState(() {
                          _manualMoodLocked = true;
                          _selectedMood = mood;
                          _updateStoneColor();
                        });
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        height: 40,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: isSelected ? selectedBg : paperBg,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isSelected
                                ? Colors.transparent
                                : (isSuggested ? chipAccent : paperBorder),
                            width: isSuggested && !isSelected ? 1.2 : 0.85,
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 6.5,
                              height: 6.5,
                              decoration: BoxDecoration(
                                color: isSelected ? onSelected : chipAccent,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              config.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: isSelected ? onSelected : titleColor,
                                fontWeight: isSelected
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        );
      }),
    );
  }

  // 根据心情和类型更新石头颜色
  /// 将当前心情的主色按石头类型（轻/中/重）混合不同透明度，转为 hex 色值
  void _updateStoneColor() {
    final moodConfig = MoodColors.getConfig(_selectedMood);

    // 将颜色转换为十六进制字符串（确保格式正确）
    String colorToHex(Color color) {
      final r = (color.r * 255.0)
          .round()
          .clamp(0, 255)
          .toRadixString(16)
          .padLeft(2, '0')
          .toUpperCase();
      final g = (color.g * 255.0)
          .round()
          .clamp(0, 255)
          .toRadixString(16)
          .padLeft(2, '0')
          .toUpperCase();
      final b = (color.b * 255.0)
          .round()
          .clamp(0, 255)
          .toRadixString(16)
          .padLeft(2, '0')
          .toUpperCase();
      return '#$r$g$b';
    }

    // 根据石头类型和心情设置颜色 - 使用完整的不透明颜色
    Color targetColor;
    if (_selectedType == 'light') {
      targetColor = Color.lerp(Colors.white, moodConfig.primary, 0.3)!;
    } else if (_selectedType == 'medium') {
      targetColor = Color.lerp(Colors.white, moodConfig.primary, 0.6)!;
    } else {
      targetColor = moodConfig.primary;
    }

    _selectedColor = colorToHex(targetColor);
  }
}

/// 投石按钮，带按压缩放动画和心情主题色渐变背景
class _PublishButton extends StatefulWidget {
  final bool isSubmitting;
  final VoidCallback onPressed;
  final MoodColorConfig moodConfig;

  const _PublishButton({
    required this.isSubmitting,
    required this.onPressed,
    required this.moodConfig,
  });

  @override
  State<_PublishButton> createState() => _PublishButtonState();
}

class _PublishButtonState extends State<_PublishButton>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 120));
    _scale = Tween<double>(begin: 1.0, end: 0.95)
        .animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    final fgColor = isDark ? const Color(0xFF0A192F) : Colors.white;
    return GestureDetector(
      onTapDown: widget.isSubmitting ? null : (_) => _controller.forward(),
      onTapUp: widget.isSubmitting
          ? null
          : (_) {
              _controller.reverse();
              widget.onPressed();
            },
      onTapCancel: () => _controller.reverse(),
      child: AnimatedBuilder(
        animation: _scale,
        builder: (context, child) =>
            Transform.scale(scale: _scale.value, child: child),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: double.infinity,
          height: 50,
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(25),
            boxShadow: [
              BoxShadow(
                color: bgColor.withValues(alpha: isDark ? 0.20 : 0.22),
                blurRadius: 14,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Center(
            child: widget.isSubmitting
                ? SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: fgColor))
                : Text('投石入湖',
                    style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 1.4,
                        color: fgColor)),
          ),
        ),
      ),
    );
  }
}
