// 情绪热力图页面
//
// 展示用户近期情绪分布的年度热力图可视化与开放水域情绪洞察。

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../utils/app_error.dart';
import '../../utils/emotion_score.dart';
import '../../data/datasources/user_service.dart';
import '../../data/datasources/websocket_manager.dart';
import '../../di/service_locator.dart';
import '../../utils/app_theme.dart';
import '../../utils/mood_colors.dart';
import '../../utils/payload_contract.dart';
import '../../utils/storage_util.dart';
import '../widgets/lake_top_dock.dart';
import '../widgets/shimmer_loading.dart';
import '../widgets/water_background.dart';
import '../providers/theme_provider.dart';

/// 情绪热力图页面
///
/// 以年度贡献网格展示用户长期情绪分布，配合开放水域情绪洞察提示。
/// 通过 WebSocket 实时监听石头增删事件，自动刷新热力图数据。
class EmotionHeatmapScreen extends StatefulWidget {
  const EmotionHeatmapScreen({super.key});

  @override
  State<EmotionHeatmapScreen> createState() => _EmotionHeatmapScreenState();
}

/// 情绪热力图页面的状态管理
///
/// 使用 [UserService] 获取热力图数据，通过 WebSocket 监听石头增删事件自动刷新。
/// 本地生成情绪洞察文案（近7天趋势、连续积极天数、高能日分析）。
class _EmotionHeatmapScreenState extends State<EmotionHeatmapScreen>
    with SingleTickerProviderStateMixin {
  final UserService _userService = sl<UserService>();
  final WebSocketManager _wsManager = WebSocketManager();
  Map<String, Map<String, dynamic>> _heatmapData = {};
  List<String> _insights = [];
  bool _isLoading = true;
  String? _loadErrorMessage;
  String? _currentUserId;
  String? _selectedDateKey;
  late AnimationController _gridAnimController;
  late final void Function(Map<String, dynamic>) _onNewStoneListener;
  late final void Function(Map<String, dynamic>) _onStoneDeletedListener;
  late final void Function(Map<String, dynamic>) _onReconnectedListener;
  Timer? _refreshDebounce;
  int _refreshSeq = 0;

  static const _weekdayLabels = ['一', '二', '三', '四', '五', '六', '日'];
  static const _monthLabels = [
    '1月',
    '2月',
    '3月',
    '4月',
    '5月',
    '6月',
    '7月',
    '8月',
    '9月',
    '10月',
    '11月',
    '12月',
  ];

  @override
  void initState() {
    super.initState();
    _gridAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..forward();
    _onNewStoneListener = (payload) {
      if (!_isCurrentUserEvent(payload)) {
        return;
      }
      _scheduleRealtimeRefresh(withFollowUp: true);
    };
    _onStoneDeletedListener = (payload) {
      if (!_isCurrentUserEvent(payload)) {
        return;
      }
      _scheduleRealtimeRefresh();
    };
    _onReconnectedListener = (_) {
      _scheduleRealtimeRefresh(withFollowUp: true);
    };
    _initRealtimeSync();
    _loadHeatmapData();
  }

  @override
  void dispose() {
    _wsManager.leaveRoom('lake');
    _wsManager.off('new_stone', _onNewStoneListener);
    _wsManager.off('stone_deleted', _onStoneDeletedListener);
    _wsManager.off('reconnected', _onReconnectedListener);
    _refreshDebounce?.cancel();
    _gridAnimController.dispose();
    super.dispose();
  }

  /// 初始化 WebSocket 实时同步：获取用户ID、加入 lake 房间、注册事件监听
  Future<void> _initRealtimeSync() async {
    _currentUserId = await StorageUtil.getUserId();
    if (!_wsManager.isConnected) {
      _wsManager.connect();
    }
    _wsManager.joinRoom('lake');
    _wsManager.on('new_stone', _onNewStoneListener);
    _wsManager.on('stone_deleted', _onStoneDeletedListener);
    _wsManager.on('reconnected', _onReconnectedListener);
  }

  /// 判断 WebSocket 事件是否由当前用户触发，用于过滤无关事件
  bool _isCurrentUserEvent(Map<String, dynamic> payload) {
    final currentUserId = _currentUserId;
    if (currentUserId == null || currentUserId.isEmpty) {
      return false;
    }
    return extractPayloadUserId(payload) == currentUserId;
  }

  /// 防抖刷新：300ms 内合并多次事件，[withFollowUp] 为 true 时 2s 后再补刷一次
  void _scheduleRealtimeRefresh({bool withFollowUp = false}) {
    _refreshDebounce?.cancel();
    _refreshDebounce = Timer(const Duration(milliseconds: 300), () {
      _loadHeatmapData();
      if (!withFollowUp) return;
      final token = ++_refreshSeq;
      Future.delayed(const Duration(seconds: 2), () {
        if (!mounted || token != _refreshSeq) return;
        _loadHeatmapData();
      });
    });
  }

  /// 从后端加载热力图数据，解析 days 字典并生成本地洞察文案
  Future<void> _loadHeatmapData() async {
    if (mounted) setState(() => _isLoading = true);
    try {
      final result = await _userService.getEmotionHeatmap(days: 365);
      if (!mounted) return;
      if (result['success'] == true) {
        final rawData = (result['data'] as Map<String, dynamic>?)?['days'];
        if (rawData is! Map) {
          throw StateError('Emotion heatmap days payload is not a map');
        }
        final parsed = _normalizeHeatmapDays(rawData);
        setState(() {
          _heatmapData = parsed;
          _insights = _generateInsights(parsed);
          _isLoading = false;
          _loadErrorMessage = null;
        });
        _gridAnimController.forward(from: 0);
        return;
      } else {
        final message = result['message']?.toString().trim();
        setState(() {
          _isLoading = false;
          _loadErrorMessage =
              message == null || message.isEmpty ? '情绪热力图加载失败' : message;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_loadErrorMessage!)),
        );
      }
    } catch (error, stackTrace) {
      reportAppError(
        error,
        stackTrace,
        'EmotionHeatmapScreen._loadHeatmapData',
      );
      if (mounted) {
        setState(() {
          _isLoading = false;
          _loadErrorMessage = '情绪热力图加载失败，请稍后重试';
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('情绪热力图加载失败，请稍后重试')),
        );
      }
    }

    if (mounted) {
      setState(() => _isLoading = false);
    }
  }

  Map<String, Map<String, dynamic>> _normalizeHeatmapDays(Map rawData) {
    final parsed = <String, Map<String, dynamic>>{};
    for (final entry in rawData.entries) {
      if (entry.value is! Map) {
        continue;
      }
      final dayData = Map<String, dynamic>.from(
        (entry.value as Map).cast<String, dynamic>(),
      );
      final mood = _normalizeMood(dayData['mood']);
      final score = normalizedDayScore(dayData);
      final rawScore = daySentimentScore(dayData);
      if (mood == null && score == null && rawScore == null) {
        continue;
      }
      if (mood != null) {
        dayData['mood'] = mood;
      }
      if (score != null) {
        dayData['score'] = score;
      }
      if (rawScore != null) {
        dayData['raw_score'] = rawScore;
      }
      parsed[entry.key.toString()] = dayData;
    }
    return parsed;
  }

  String? _normalizeMood(dynamic mood) {
    final text = mood?.toString().trim();
    if (text == null || text.isEmpty) {
      return null;
    }
    return text;
  }

  /// 根据热力图数据生成情绪洞察文案
  ///
  /// 分析维度：近7天均值趋势、连续积极天数、一周中情绪最佳的星期几
  List<String> _generateInsights(Map<String, Map<String, dynamic>> data) {
    if (data.isEmpty) return [];
    final insights = <String>[];
    final now = DateTime.now();

    double recentTotal = 0.0;
    int recentCount = 0;
    for (int i = 0; i < 7; i++) {
      final date = now.subtract(Duration(days: i));
      final key = _formatDate(date);
      final dayData = data[key];
      if (dayData != null) {
        final score = normalizedDayScore(dayData);
        if (score == null) continue;
        recentTotal += score;
        recentCount++;
      }
    }
    if (recentCount >= 3) {
      final avg = recentTotal / recentCount;
      if (avg >= 0.65) {
        insights.add('最近 7 天情绪整体向上。');
      } else if (avg <= 0.35) {
        insights.add('最近 7 天有些低落，记得给自己留出恢复时间。');
      } else {
        insights.add('最近 7 天情绪较为平稳。');
      }
    }

    int positiveStreak = 0;
    for (int i = 0; i < 30; i++) {
      final date = now.subtract(Duration(days: i));
      final key = _formatDate(date);
      final dayData = data[key];
      final score = dayData != null ? normalizedDayScore(dayData) : null;
      if (score != null && score >= 0.6) {
        positiveStreak++;
      } else {
        break;
      }
    }
    if (positiveStreak >= 2) {
      insights.add('你已连续 $positiveStreak 天保持积极状态。');
    }

    final weekdayScores = <int, List<double>>{};
    for (final entry in data.entries) {
      try {
        final date = DateTime.parse(entry.key);
        final score = normalizedDayScore(entry.value);
        if (score == null) {
          continue;
        }
        weekdayScores.putIfAbsent(date.weekday, () => []).add(score);
      } catch (error, stackTrace) {
        reportAppError(
          error,
          stackTrace,
          'EmotionHeatmapScreen._generateInsights(${entry.key})',
        );
      }
    }
    if (weekdayScores.isNotEmpty) {
      double bestAvg = -1.0;
      int bestDay = 1;
      for (final entry in weekdayScores.entries) {
        final avg = entry.value.reduce((a, b) => a + b) / entry.value.length;
        if (avg > bestAvg) {
          bestAvg = avg;
          bestDay = entry.key;
        }
      }
      const dayNames = ['', '周一', '周二', '周三', '周四', '周五', '周六', '周日'];
      insights.add('你的高能日通常出现在 ${dayNames[bestDay]}。');
    }

    return insights;
  }

  List<DateTime> _generateYearDates() {
    final today = DateTime.now();
    final daysBack = 52 * 7 + (today.weekday - 1);
    final startDate = today.subtract(Duration(days: daysBack));

    final dates = <DateTime>[];
    var current = startDate;
    while (!current.isAfter(today)) {
      dates.add(current);
      current = current.add(const Duration(days: 1));
    }
    return dates;
  }

  String _formatDate(DateTime date) {
    final y = date.year.toString();
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  List<_HeatmapMonthLabel> _computeMonthLabels(List<DateTime> dates) {
    final labels = <_HeatmapMonthLabel>[];
    int? lastMonth;
    for (int i = 0; i < dates.length; i++) {
      final date = dates[i];
      if (date.month != lastMonth) {
        labels.add(
          _HeatmapMonthLabel(
            label: _monthLabels[date.month - 1],
            column: i ~/ 7,
          ),
        );
        lastMonth = date.month;
      }
    }
    return labels;
  }

  Color _accentColor(bool isDark) =>
      isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;

  Color _glassFill(bool isDark) => isDark
      ? const Color(0xFF0D1B30).withValues(alpha: 0.70)
      : const Color(0xFFFAFBFD).withValues(alpha: 0.76);

  Color _glassBorder(bool isDark) => isDark
      ? const Color(0xFFBFDBFE).withValues(alpha: 0.14)
      : Colors.white.withValues(alpha: 0.72);

  Color _emptyCellColor(bool isDark) => isDark
      ? const Color(0xFFBFDBFE).withValues(alpha: 0.08)
      : AppTheme.primaryColor.withValues(alpha: 0.09);

  Color _getCellColor(Map<String, dynamic>? dayData, bool isDark) {
    final empty = _emptyCellColor(isDark);
    if (dayData == null) return empty;
    final score = normalizedDayScore(dayData);
    final moodType = MoodColors.resolve(
      dayData['mood'] as String?,
      daySentimentScore(dayData),
    );
    if (moodType == null) return empty;
    final config = MoodColors.getConfig(moodType);
    if (score == null) {
      return config.primary.withValues(alpha: 0.85);
    }
    final intensity = score.clamp(0.28, 1.0);
    return Color.lerp(empty, config.primary, intensity) ?? config.primary;
  }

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

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final topPad = MediaQuery.of(context).padding.top + kLakeTopDockHeight + 12;
    final bottomPad = MediaQuery.of(context).padding.bottom + 28;
    final accent = _accentColor(isDark);
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: LakeTopDock(
        title: '情绪热力图',
        showBack: true,
        actions: [
          LakeDockActionButton(
            icon: Icons.refresh_rounded,
            tooltip: '刷新热力图',
            onPressed: _loadHeatmapData,
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned.fill(
            child: WaterBackground(showHorizon: true, scene: LakeBackdropStyle.daishan),
          ),
          RefreshIndicator(
            onRefresh: _loadHeatmapData,
            edgeOffset: topPad,
            color: accent,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              padding: EdgeInsets.fromLTRB(18, topPad, 18, bottomPad),
              children: [
                if (_loadErrorMessage != null) ...[
                  _buildLoadWarningBanner(isDark),
                  const SizedBox(height: 14),
                ],
                // 开放水域页头说明
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Icon(
                        Icons.calendar_month_rounded,
                        size: 18,
                        color: accent,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '热力图聚焦长期波动，日历聚焦单日记录。已拆分展示，便于你分别查看。',
                        style: TextStyle(
                          fontSize: 13.5,
                          color: subtitleColor,
                          height: 1.5,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (_isLoading)
                  const SizedBox(
                    height: 220,
                    child: Center(
                      child: WarmLoadingIndicator(
                        messages: [
                          '正在汇总情绪热力图...',
                          '计算最近情绪密度...',
                          '生成情绪关怀提示...',
                        ],
                      ),
                    ),
                  )
                else if (_heatmapData.isEmpty && _loadErrorMessage != null)
                  _buildLoadErrorState(subtitleColor)
                else
                  _buildHeatmapGlassPanel(isDark, titleColor, subtitleColor),
                if (_insights.isNotEmpty) ...[
                  _buildWaterDivider(isDark, verticalMargin: 22),
                  _buildOpenWaterInsights(isDark, titleColor, subtitleColor),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeatmapGlassPanel(
    bool isDark,
    Color titleColor,
    Color subtitleColor,
  ) {
    final accent = _accentColor(isDark);
    final dates = _generateYearDates();
    final monthLabels = _computeMonthLabels(dates);
    final totalColumns = (dates.length / 7).ceil();
    const double cellSize = 12.5;
    const double cellGap = 3.0;
    const double weekdayWidth = 22.0;

    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: _glassFill(isDark),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: _glassBorder(isDark), width: 0.9),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.grid_view_rounded, size: 17, color: accent),
                  const SizedBox(width: 8),
                  Text(
                    '情绪贡献图',
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      color: titleColor,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '过去一年 · 已记录 ${_heatmapData.length} 天',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: subtitleColor,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              // 横向联动滚动（月份标题 + 热力网格同步）
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 左侧固定星期列
                  Padding(
                    padding: const EdgeInsets.only(top: 20),
                    child: SizedBox(
                      width: weekdayWidth,
                      child: Column(
                        children: List.generate(7, (row) {
                          final showLabel = row == 0 || row == 2 || row == 4;
                          return SizedBox(
                            height: cellSize + cellGap,
                            child: showLabel
                                ? Align(
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      _weekdayLabels[row],
                                      style: TextStyle(
                                        fontSize: 9.5,
                                        color: subtitleColor,
                                      ),
                                    ),
                                  )
                                : const SizedBox.shrink(),
                          );
                        }),
                      ),
                    ),
                  ),
                  // 右侧可滚动年度网格
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      child: SizedBox(
                        width: totalColumns * (cellSize + cellGap),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              height: 16,
                              child: Stack(
                                children: monthLabels.map((ml) {
                                  return Positioned(
                                    left: ml.column * (cellSize + cellGap),
                                    child: Text(
                                      ml.label,
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: subtitleColor,
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                            const SizedBox(height: 4),
                            AnimatedBuilder(
                              animation: _gridAnimController,
                              builder: (context, _) {
                                return Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: List.generate(totalColumns, (col) {
                                    return _buildHeatmapColumn(
                                      dates: dates,
                                      col: col,
                                      cellSize: cellSize,
                                      cellGap: cellGap,
                                      totalColumns: totalColumns,
                                      isDark: isDark,
                                      accent: accent,
                                    );
                                  }),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              if (_selectedDateKey != null) ...[
                const SizedBox(height: 12),
                _buildSelectedDayTooltip(isDark, titleColor, subtitleColor),
              ],
              const SizedBox(height: 12),
              _buildLegendRow(isDark, subtitleColor),
            ],
          ),
        ),
    );
  }

  Widget _buildHeatmapColumn({
    required List<DateTime> dates,
    required int col,
    required double cellSize,
    required double cellGap,
    required int totalColumns,
    required bool isDark,
    required Color accent,
  }) {
    final animProgress = _gridAnimController.value;
    final colRatio = totalColumns > 0 ? col / totalColumns : 0.0;
    final cellOpacity = ((animProgress - colRatio * 0.55) / 0.45).clamp(0.0, 1.0);

    return Column(
      children: List.generate(7, (row) {
        final index = col * 7 + row;
        if (index >= dates.length) {
          return SizedBox(
            width: cellSize + cellGap,
            height: cellSize + cellGap,
          );
        }

        final dateKey = _formatDate(dates[index]);
        final dayData = _heatmapData[dateKey];
        final cellColor = _getCellColor(dayData, isDark);
        final isSelected = _selectedDateKey == dateKey;

        return GestureDetector(
          onTap: () {
            HapticFeedback.lightImpact();
            setState(() => _selectedDateKey = dateKey);
          },
          child: SizedBox(
            width: cellSize + cellGap,
            height: cellSize + cellGap,
            child: Padding(
              padding: EdgeInsets.all(cellGap / 2),
              child: Opacity(
                opacity: cellOpacity,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  decoration: BoxDecoration(
                    color: cellColor,
                    borderRadius: BorderRadius.circular(3),
                    border: isSelected
                        ? Border.all(color: accent, width: 1.4)
                        : null,
                  ),
                ),
              ),
            ),
          ),
        );
      }),
    );
  }

  Widget _buildSelectedDayTooltip(
    bool isDark,
    Color titleColor,
    Color subtitleColor,
  ) {
    final dateKey = _selectedDateKey!;
    final dayData = _heatmapData[dateKey];
    if (dayData == null) {
      return Text(
        '$dateKey · 暂无情绪记录',
        style: TextStyle(fontSize: 12, color: subtitleColor),
      );
    }

    final score = normalizedDayScore(dayData);
    final moodType = MoodColors.resolve(
      dayData['mood'] as String?,
      daySentimentScore(dayData),
    );
    if (moodType == null) {
      return Text(
        '$dateKey · 记录不完整',
        style: TextStyle(fontSize: 12, color: subtitleColor),
      );
    }
    final config = MoodColors.getConfig(moodType);
    final brightness = isDark ? Brightness.dark : Brightness.light;
    final moodAccent = config.adaptiveAccentColor(brightness);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: config.primary.withValues(alpha: isDark ? 0.18 : 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: config.primary.withValues(alpha: isDark ? 0.34 : 0.25),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(config.icon, size: 16, color: moodAccent),
          const SizedBox(width: 8),
          Text(
            dateKey,
            style: TextStyle(fontSize: 12, color: subtitleColor),
          ),
          const SizedBox(width: 8),
          Text(
            config.name,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: titleColor,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            score != null ? '${(score * 100).toInt()}%' : '未提供指数',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: moodAccent,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLegendRow(bool isDark, Color subtitleColor) {
    final accent = _accentColor(isDark);
    final legendItems = <(String, Color)>[
      ('开心', MoodColors.getConfig(MoodType.happy).primary),
      ('平静', MoodColors.getConfig(MoodType.calm).primary),
      ('悲伤', MoodColors.getConfig(MoodType.sad).primary),
      ('愤怒', MoodColors.getConfig(MoodType.angry).primary),
      ('无记录', _emptyCellColor(isDark)),
    ];

    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 8,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('浅', style: TextStyle(fontSize: 10.5, color: subtitleColor)),
            const SizedBox(width: 4),
            ...List.generate(5, (i) {
              final alpha = 0.18 + (i * 0.20);
              return Container(
                width: 11,
                height: 11,
                margin: const EdgeInsets.symmetric(horizontal: 1.5),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: alpha),
                  borderRadius: BorderRadius.circular(2.5),
                ),
              );
            }),
            const SizedBox(width: 4),
            Text('深', style: TextStyle(fontSize: 10.5, color: subtitleColor)),
          ],
        ),
        ...legendItems.map(
          (item) => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: item.$2,
                  borderRadius: BorderRadius.circular(2.5),
                ),
              ),
              const SizedBox(width: 4),
              Text(
                item.$1,
                style: TextStyle(fontSize: 10.5, color: subtitleColor),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// 开放水域情绪关怀提示（无卡片）
  Widget _buildOpenWaterInsights(
    bool isDark,
    Color titleColor,
    Color subtitleColor,
  ) {
    final accent = _accentColor(isDark);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.auto_awesome_rounded, size: 17, color: accent),
            const SizedBox(width: 8),
            Text(
              '情绪关怀提示',
              style: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
                color: titleColor,
              ),
            ),
            const Spacer(),
            Text(
              '湖神分析',
              style: TextStyle(
                fontSize: 11.5,
                color: accent,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ..._insights.asMap().entries.map((entry) {
          final index = entry.key;
          final text = entry.value;
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Icon(
                        Icons.water_drop_rounded,
                        size: 14,
                        color: accent.withValues(alpha: 0.85),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        text,
                        style: TextStyle(
                          fontSize: 14,
                          color: titleColor.withValues(alpha: 0.90),
                          height: 1.55,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (index < _insights.length - 1)
                _buildWaterDivider(isDark, verticalMargin: 4),
            ],
          );
        }),
      ],
    );
  }

  Widget _buildLoadWarningBanner(bool isDark) {
    final titleColor = AppTheme.adaptiveTitleColor(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: AppTheme.warningColor.withValues(alpha: isDark ? 0.16 : 0.10),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppTheme.warningColor.withValues(alpha: isDark ? 0.34 : 0.26),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.warning_amber_rounded,
            color: AppTheme.warningColor,
            size: 19,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _loadErrorMessage!,
              style: TextStyle(
                fontSize: 13,
                color: titleColor,
                height: 1.45,
              ),
            ),
          ),
          TextButton(
            onPressed: _loadHeatmapData,
            child: const Text('重试'),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadErrorState(Color subtitleColor) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 42, horizontal: 20),
      child: Column(
        children: [
          const Icon(
            Icons.insights_rounded,
            color: AppTheme.errorColor,
            size: 40,
          ),
          const SizedBox(height: 12),
          Text(
            _loadErrorMessage ?? '情绪热力图加载失败',
            style: TextStyle(fontSize: 14, color: subtitleColor),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: _loadHeatmapData,
            child: const Text('重新加载'),
          ),
        ],
      ),
    );
  }
}

class _HeatmapMonthLabel {
  final String label;
  final int column;

  const _HeatmapMonthLabel({
    required this.label,
    required this.column,
  });
}
