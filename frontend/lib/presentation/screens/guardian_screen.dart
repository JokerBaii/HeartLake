// 守护者页面
//
// 展示守护者成长状态、共鸣数据、情感洞察与灯火转赠能力。


import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../utils/app_error.dart';
import '../../data/datasources/guardian_service.dart';
import '../../di/service_locator.dart';
import '../../utils/app_theme.dart';
import '../../utils/payload_contract.dart';
import '../providers/friend_provider.dart';
import '../widgets/lake_icon_badge.dart';
import '../widgets/lake_top_dock.dart';
import '../widgets/water_background.dart';
import 'lake_god_chat_screen.dart';
import '../providers/theme_provider.dart';

/// 守护者页面
///
/// 守护者机制允许用户通过温暖互动积累共鸣点，解锁守护者身份与灯火转赠能力，
/// 同时查看情绪洞察并与湖神对话。
class GuardianScreen extends StatefulWidget {
  const GuardianScreen({super.key});

  @override
  State<GuardianScreen> createState() => _GuardianScreenState();
}

class _GuardianScreenState extends State<GuardianScreen>
    with SingleTickerProviderStateMixin {
  final _service = sl<GuardianService>();
  Map<String, dynamic>? _stats;
  bool _loading = true;
  String? _statsError;
  late AnimationController _animController;
  late Animation<double> _fadeAnim;
  late Animation<double> _scaleAnim;

  // 情感洞察
  Map<String, dynamic>? _insights;
  bool _insightsLoading = true;
  String? _insightsError;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      duration: const Duration(milliseconds: 560),
      vsync: this,
    );
    _fadeAnim = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeOut),
    );
    _scaleAnim = Tween<double>(begin: 0.96, end: 1.0).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeOutCubic),
    );
    _loadStats();
    _loadInsights();
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  Future<void> _refreshAll() async {
    setState(() {
      _insightsLoading = true;
      _insightsError = null;
    });
    await Future.wait([_loadStats(), _loadInsights()]);
  }

  Future<void> _loadStats() async {
    try {
      final stats = await _service.getStats();
      if (!mounted) return;
      if (stats['success'] != true || stats['data'] is! Map) {
        setState(() {
          _loading = false;
          _statsError = stats['message']?.toString() ?? '加载守护者数据失败';
        });
        return;
      }
      final normalized = normalizePayloadContract(stats['data'] as Map);
      const requiredKeys = [
        'is_guardian',
        'can_transfer_lamp',
        'resonance_points',
        'quality_ripples',
        'warm_boats',
      ];
      final missingKeys =
          requiredKeys.where((key) => !normalized.containsKey(key)).toList();
      if (missingKeys.isNotEmpty) {
        reportAppError(
          StateError('守护者统计缺少字段: ${missingKeys.join(', ')}'),
          StackTrace.current,
          'GuardianScreen._loadStats',
        );
        setState(() {
          _loading = false;
          _stats = null;
          _statsError = '暂时未能加载守护者信息，请稍后再试';
        });
        return;
      }
      final isGuardian = normalized['is_guardian'];
      final canTransferLamp = normalized['can_transfer_lamp'];
      const numericKeys = [
        'resonance_points',
        'quality_ripples',
        'warm_boats',
      ];
      final invalidNumericKeys = numericKeys.where((key) {
        final value = normalized[key];
        return value is! num &&
            (value is! String || int.tryParse(value.trim()) == null);
      }).toList();
      if (isGuardian is! bool ||
          canTransferLamp is! bool ||
          invalidNumericKeys.isNotEmpty) {
        reportAppError(
          StateError(
            '守护者统计字段类型非法: '
            'is_guardian=$isGuardian, '
            'can_transfer_lamp=$canTransferLamp, '
            'invalidNumericKeys=${invalidNumericKeys.join(', ')}',
          ),
          StackTrace.current,
          'GuardianScreen._loadStats',
        );
        setState(() {
          _loading = false;
          _stats = null;
          _statsError = '暂时未能加载守护者信息，请稍后再试';
        });
        return;
      }
      setState(() {
        _stats = normalized;
        _loading = false;
        _statsError = null;
      });
      _animController.forward();
    } catch (error, stackTrace) {
      reportAppError(error, stackTrace, 'GuardianScreen._loadStats');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _statsError = '加载守护者数据失败，请稍后重试';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('加载守护者数据失败，请稍后重试')),
      );
    }
  }

  Future<void> _loadInsights() async {
    try {
      final insights = await _service.getEmotionInsights();
      if (mounted) {
        setState(() {
          if (insights['success'] == true && insights['data'] is Map) {
            final normalized =
                normalizePayloadContract(insights['data'] as Map);
            if (_hasInsightContent(normalized)) {
              _insights = normalized;
              _insightsError = null;
            } else {
              reportAppError(
                StateError('情感洞察响应缺少有效内容'),
                StackTrace.current,
                'GuardianScreen._loadInsights',
              );
              _insights = null;
              _insightsError = '暂时还没有新的心绪洞察';
            }
          } else {
            _insights = null;
            _insightsError = insights['message']?.toString().isNotEmpty == true
                ? insights['message'].toString()
                : '加载情感洞察失败';
          }
          _insightsLoading = false;
        });
      }
    } catch (error, stackTrace) {
      reportAppError(error, stackTrace, 'GuardianScreen._loadInsights');
      if (mounted) {
        setState(() {
          _insights = null;
          _insightsLoading = false;
          _insightsError = '加载情感洞察失败';
        });
      }
    }
  }

  bool _hasInsightContent(Map<String, dynamic> insights) {
    final profile = insights['profile'];
    final longTermProfile = insights['long_term_profile'];
    final profileMap = profile is Map
        ? normalizePayloadContract(profile)
        : const <String, dynamic>{};
    final longTermMap = longTermProfile is Map
        ? normalizePayloadContract(longTermProfile)
        : const <String, dynamic>{};
    final trend = profileMap['emotion_trend'] ??
        longTermMap['emotion_trend'] ??
        insights['emotion_trend'] ??
        insights['trend'];
    final summary = insights['summary'] ??
        insights['emotion_summary'] ??
        insights['trend_description'];
    final suggestions = insights['suggestions'] ?? insights['advice'];
    return trend != null ||
        summary != null ||
        (suggestions is List && suggestions.isNotEmpty);
  }

  String _requiredNumericStatText(String key) {
    final value = _stats?[key];
    if (value is int) return value.toString();
    if (value is num) return value.toInt().toString();
    if (value is String) {
      final parsed = int.tryParse(value.trim());
      if (parsed != null) return parsed.toString();
    }
    throw StateError('守护者统计字段 $key 不是合法数字');
  }

  Color _accentColor(bool isDark) => Theme.of(context).colorScheme.primary;

  Color _glassFill(bool isDark) => isDark
      ? const Color(0xFF0D1B30).withValues(alpha: 0.70)
      : const Color(0xFFFAFBFD).withValues(alpha: 0.76);

  Color _glassBorder(bool isDark) => isDark
      ? const Color(0xFFBFDBFE).withValues(alpha: 0.14)
      : Colors.white.withValues(alpha: 0.72);

  Widget _buildWaterDivider(bool isDark, {double verticalMargin = 20}) {
    final lineColor = isDark
        ? const Color(0xFFBFDBFE).withValues(alpha: 0.14)
        : AppTheme.primaryColor.withValues(alpha: 0.14);
    return Container(
      height: 1,
      margin: EdgeInsets.symmetric(vertical: verticalMargin),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [Colors.transparent, lineColor, Colors.transparent],
        ),
      ),
    );
  }

  Widget _buildVerticalHairline(bool isDark) {
    final color = isDark
        ? const Color(0xFFBFDBFE).withValues(alpha: 0.14)
        : AppTheme.primaryColor.withValues(alpha: 0.14);
    return Container(
      width: 1,
      height: 36,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, color, Colors.transparent],
        ),
      ),
    );
  }

  Widget _buildInsightsSection(bool isDark) {
    final accent = _accentColor(isDark);
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            AppTheme.sectionLabelPill(
              context,
              '情感洞察',
              icon: Icons.insights_rounded,
              margin: EdgeInsets.zero,
            ),
            const Spacer(),
            if (!_insightsLoading && _insightsError == null)
              IconButton(
                tooltip: '刷新洞察',
                icon: Icon(
                  Icons.refresh_rounded,
                  size: 19,
                  color: subtitleColor,
                ),
                onPressed: () {
                  setState(() {
                    _insightsLoading = true;
                    _insightsError = null;
                  });
                  _loadInsights();
                },
              ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppTheme.adaptiveCardColor(context),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: AppTheme.adaptiveBorderColor(context),
              width: 0.85,
            ),
          ),
          child: _insightsLoading
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Center(
                    child: SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: accent,
                      ),
                    ),
                  ),
                )
              : _insightsError != null
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Center(
                        child: Column(
                          children: [
                            Icon(
                              Icons.insights_outlined,
                              color: subtitleColor,
                              size: 26,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _insightsError!,
                              style:
                                  TextStyle(color: subtitleColor, fontSize: 13),
                            ),
                            const SizedBox(height: 6),
                            TextButton(
                              onPressed: () {
                                setState(() {
                                  _insightsLoading = true;
                                  _insightsError = null;
                                });
                                _loadInsights();
                              },
                              child: const Text('重试'),
                            ),
                          ],
                        ),
                      ),
                    )
                  : _insights != null
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: _buildInsightsContent(
                            isDark,
                            titleColor,
                            subtitleColor,
                          ),
                        )
                      : const SizedBox.shrink(),
        ),
      ],
    );
  }

  List<Widget> _buildInsightsContent(
    bool isDark,
    Color titleColor,
    Color subtitleColor,
  ) {
    final accent = _accentColor(isDark);
    final List<Widget> widgets = [];
    final profile = _insights?['profile'] is Map
        ? Map<String, dynamic>.from(_insights!['profile'] as Map)
        : const <String, dynamic>{};
    final longTermProfile = _insights?['long_term_profile'] is Map
        ? Map<String, dynamic>.from(_insights!['long_term_profile'] as Map)
        : const <String, dynamic>{};

    // 情感趋势
    final trend = profile['emotion_trend'] ??
        longTermProfile['emotion_trend'] ??
        _insights!['emotion_trend'] ??
        _insights!['trend'];
    if (trend != null) {
      widgets.add(
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            color: _glassFill(isDark),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _glassBorder(isDark), width: 0.9),
          ),
          child: Row(
            children: [
              Icon(Icons.trending_up_rounded, color: accent, size: 19),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _trendLabel(trend.toString()),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: titleColor,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
      widgets.add(const SizedBox(height: 12));
    }

    // 情感摘要
    final summary = _insights!['summary'] ??
        _insights!['emotion_summary'] ??
        _insights!['trend_description'];
    if (summary != null) {
      widgets.add(
        Text(
          '$summary',
          style: TextStyle(
            fontSize: 14,
            color: subtitleColor,
            height: 1.55,
          ),
        ),
      );
      widgets.add(const SizedBox(height: 12));
    }

    // 建议列表
    final suggestions = _insights!['suggestions'] ?? _insights!['advice'];
    if (suggestions is List && suggestions.isNotEmpty) {
      for (final suggestion in suggestions) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Icon(
                    Icons.auto_awesome_rounded,
                    size: 15,
                    color: accent,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '$suggestion',
                    style: TextStyle(
                      fontSize: 13.5,
                      color: titleColor.withValues(alpha: 0.88),
                      height: 1.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      }
    }

    return widgets;
  }

  String _trendLabel(String trend) {
    const mapping = {
      'stable': '最近情绪比较平稳',
      'rising': '最近情绪正在回暖',
      'falling': '最近情绪有些低落',
      'volatile': '最近情绪波动较大',
    };
    return mapping[trend.toLowerCase()] ?? trend;
  }

  String? _extractFriendId(Map<String, dynamic> friend) =>
      extractFriendEntityId(friend);

  Future<void> _showTransferDialog() async {
    if (_stats?['can_transfer_lamp'] != true) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('继续积累共鸣点后才能转赠灯火')),
        );
      }
      return;
    }

    final controller = TextEditingController();
    List<Map<String, dynamic>> friends = <Map<String, dynamic>>[];
    final friendProvider = context.read<FriendProvider>();
    try {
      final result = await friendProvider.fetchFriends();
      if (result['success'] == true) {
        friends = friendProvider.friends;
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result['message']?.toString() ?? '好友列表加载失败，可手动输入用户ID',
            ),
          ),
        );
      }
    } catch (error, stackTrace) {
      reportAppError(error, stackTrace, 'GuardianScreen._showTransferDialog');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('好友列表加载失败，可手动输入用户ID')),
        );
      }
    }

    if (!mounted) {
      controller.dispose();
      return;
    }

    final result = await showDialog<String>(
      context: context,
      builder: (ctx) {
        final subtitleColor = AppTheme.adaptiveSubtitleColor(ctx);
        String selectedFriendId = '';
        return AlertDialog(
          title: const Text('转赠灯火'),
          content: StatefulBuilder(
            builder: (context, setDialogState) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '将你的温暖传递给需要的人',
                    style: TextStyle(color: subtitleColor, fontSize: 13.5),
                  ),
                  const SizedBox(height: 16),
                  if (friends.isNotEmpty) ...[
                    DropdownButtonFormField<String>(
                      initialValue:
                          selectedFriendId.isEmpty ? null : selectedFriendId,
                      decoration: const InputDecoration(
                        labelText: '从好友中选择',
                      ),
                      items: friends
                          .map((friend) {
                            final friendId = _extractFriendId(friend);
                            if (friendId == null) return null;
                            final nickname = friend['nickname']?.toString() ??
                                friend['nick_name']?.toString() ??
                                '好友';
                            final username =
                                friend['username']?.toString() ?? '';
                            return DropdownMenuItem<String>(
                              value: friendId,
                              child: Text('$nickname ($username)'),
                            );
                          })
                          .whereType<DropdownMenuItem<String>>()
                          .toList(),
                      onChanged: (value) {
                        final id = value?.trim() ?? '';
                        setDialogState(() {
                          selectedFriendId = id;
                          controller.text = id;
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextField(
                    controller: controller,
                    decoration: const InputDecoration(
                      labelText: '对方ID',
                    ),
                  ),
                  if (controller.text.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: () async {
                          await Clipboard.setData(
                            ClipboardData(text: controller.text.trim()),
                          );
                        },
                        icon: const Icon(Icons.copy_rounded, size: 16),
                        label: const Text('复制ID'),
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, controller.text.trim()),
              child: const Text('转赠'),
            ),
          ],
        );
      },
    );
    controller.dispose();
    if (result != null && result.isNotEmpty && mounted) {
      try {
        final response = await _service.transferLamp(result);
        final bool success = response['success'] == true;
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                success
                    ? '灯火已传递'
                    : (response['message']?.toString() ?? '转赠失败'),
              ),
              backgroundColor:
                  success ? AppTheme.successColor : AppTheme.errorColor,
            ),
          );
          if (success) _loadStats();
        }
      } catch (error, stackTrace) {
        reportAppError(error, stackTrace, 'GuardianScreen.transferLamp');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('网络不太顺畅，请稍后再试'),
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
    final topPad = MediaQuery.of(context).padding.top + kLakeTopDockHeight + 12;
    final bottomPad = MediaQuery.of(context).padding.bottom + 32;
    final accent = _accentColor(isDark);
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: LakeTopDock(
        title: '守护者',
        showBack: true,
        actions: [
          LakeDockActionButton(
            icon: Icons.refresh_rounded,
            tooltip: '刷新数据',
            onPressed: _refreshAll,
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned.fill(
            child: WaterBackground(showHorizon: true, scene: LakeBackdropStyle.yueying),
          ),
          if (_loading)
            Center(
              child: CircularProgressIndicator(
                color: accent,
                strokeWidth: 2.2,
              ),
            )
          else if (_stats == null)
            Center(
              child: Padding(
                padding: EdgeInsets.fromLTRB(28, topPad, 28, bottomPad),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.shield_outlined,
                      color: accent,
                      size: 38,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _statsError ?? '加载守护者数据失败',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: titleColor, fontSize: 14.5),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () {
                        setState(() => _loading = true);
                        _loadStats();
                      },
                      child: const Text('重试'),
                    ),
                  ],
                ),
              ),
            )
          else
            FadeTransition(
              opacity: _fadeAnim,
              child: ScaleTransition(
                scale: _scaleAnim,
                child: RefreshIndicator(
                  onRefresh: _refreshAll,
                  edgeOffset: topPad,
                  color: accent,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(
                      parent: BouncingScrollPhysics(),
                    ),
                    padding: EdgeInsets.fromLTRB(20, topPad, 20, bottomPad),
                    children: [
                      _buildGuardianHero(isDark, titleColor, subtitleColor),
                      const SizedBox(height: 16),
                      _buildMetricsGlassBar(isDark),
                      const SizedBox(height: 20),
                      _buildInsightsSection(isDark),
                      const SizedBox(height: 18),
                      if (_stats!['can_transfer_lamp'] == true) ...[
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: _showTransferDialog,
                            icon: const Icon(Icons.volunteer_activism_rounded),
                            label: const Text('转赠灯火'),
                            style: FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                      if (_stats!['is_guardian'] == true &&
                          _stats!['can_transfer_lamp'] != true) ...[
                        Row(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: AppTheme.vipGold
                                    .withValues(alpha: isDark ? 0.18 : 0.14),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(
                                Icons.lock_outline_rounded,
                                color: AppTheme.vipGold,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '灯火转赠暂未解锁',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                      color: titleColor,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '继续积累共鸣点后可开启转赠能力',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: subtitleColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        _buildWaterDivider(isDark, verticalMargin: 16),
                      ],
                      _buildLakeGodEntryRow(isDark, titleColor, subtitleColor),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// 开放水域守护者状态主视觉（无卡片、无同心描边环）
  Widget _buildGuardianHero(
    bool isDark,
    Color titleColor,
    Color subtitleColor,
  ) {
    final isGuardian = _stats!['is_guardian'] == true;
    final accent = _accentColor(isDark);
    final emblemColor = isGuardian ? AppTheme.vipGold : accent;

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
      decoration: BoxDecoration(
        color: AppTheme.adaptiveCardColor(context),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: AppTheme.adaptiveBorderColor(context),
          width: 0.9,
        ),
      ),
      child: Column(
        children: [
          Container(
            width: 76,
            height: 76,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  emblemColor.withValues(alpha: isDark ? 0.32 : 0.24),
                  emblemColor.withValues(alpha: 0.03),
                ],
              ),
            ),
            child: Icon(
              isGuardian ? Icons.shield_rounded : Icons.shield_outlined,
              size: 38,
              color: emblemColor,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: emblemColor.withValues(alpha: isDark ? 0.18 : 0.12),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: emblemColor.withValues(alpha: isDark ? 0.34 : 0.26),
                width: 0.8,
              ),
            ),
            child: Text(
              isGuardian ? '守护灯火已点亮' : '守护者成长中',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: emblemColor,
                letterSpacing: 0.4,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            isGuardian ? '你是一位守护者' : '成为守护者',
            style: TextStyle(
              fontSize: 23,
              fontWeight: FontWeight.w700,
              color: titleColor,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            '用温暖的涟漪，照亮他人的心湖',
            style: TextStyle(
              fontSize: 13,
              color: subtitleColor,
            ),
          ),
        ],
      ),
    );
  }

  /// 单行柔和半透明水玻璃统计条（替代三张重卡片）
  Widget _buildMetricsGlassBar(bool isDark) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: Container(
          padding: const EdgeInsets.symmetric(vertical: 16),
          decoration: BoxDecoration(
            color: _glassFill(isDark),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: _glassBorder(isDark), width: 0.9),
          ),
          child: Row(
            children: [
              _GuardianStatCell(
                label: '共鸣点数',
                value: _requiredNumericStatText('resonance_points'),
              ),
              _buildVerticalHairline(isDark),
              _GuardianStatCell(
                label: '优质涟漪',
                value: _requiredNumericStatText('quality_ripples'),
              ),
              _buildVerticalHairline(isDark),
              _GuardianStatCell(
                label: '温暖纸船',
                value: _requiredNumericStatText('warm_boats'),
              ),
            ],
          ),
        ),
    );
  }

  /// 湖神对话开放式入口行
  Widget _buildLakeGodEntryRow(
    bool isDark,
    Color titleColor,
    Color subtitleColor,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.adaptiveCardColor(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppTheme.adaptiveBorderColor(context),
          width: 0.85,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const LakeGodChatScreen()),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                const LakeIconBadge(
                  icon: Icons.auto_awesome_rounded,
                  color: LakeGlyphColors.violet,
                  size: 42,
                  iconSize: 21,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '与湖神对话',
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          color: titleColor,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '倾诉心事，获得温暖陪伴',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: subtitleColor,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: subtitleColor,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GuardianStatCell extends StatelessWidget {
  final String label;
  final String value;

  const _GuardianStatCell({
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);

    return Expanded(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 23,
              fontWeight: FontWeight.w700,
              color: accent,
              height: 1.1,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: subtitleColor,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
