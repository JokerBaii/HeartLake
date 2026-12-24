// 我的纸船列表界面
//
// 展示当前用户发送的所有纸船（评论）记录。

import 'package:flutter/material.dart';
import '../../utils/app_error.dart';
import '../../data/datasources/interaction_service.dart';
import '../../data/datasources/social_payload_normalizer.dart';
import '../../data/datasources/websocket_manager.dart';
import '../../di/service_locator.dart';
import '../../utils/app_theme.dart';
import '../../utils/mood_colors.dart';
import '../../utils/payload_contract.dart';
import '../../domain/entities/stone.dart';
import '../widgets/lake_top_dock.dart';
import '../widgets/water_background.dart';
import 'stone_detail_screen.dart';
import '../providers/theme_provider.dart';

/// 我发出的纸船列表页面
///
/// 纸船是用户对他人石头的匿名回应。
/// 展示当前用户发出的所有纸船记录，点击可跳转到对应石头详情。
/// 支持左滑删除、长按删除，通过 WebSocket 实时同步纸船和石头的删除事件。
class MyBoatsScreen extends StatefulWidget {
  final InteractionDataSource? interactionService;
  final WebSocketClient? wsClient;

  const MyBoatsScreen({
    super.key,
    this.interactionService,
    this.wsClient,
  });

  @override
  State<MyBoatsScreen> createState() => _MyBoatsScreenState();
}

/// 纸船列表页面的状态管理
///
/// 通过 [InteractionService] 加载纸船数据，使用 [WebSocketManager] 监听删除事件。
class _MyBoatsScreenState extends State<MyBoatsScreen> {
  final List<Map<String, dynamic>> _boats = [];
  final Map<String, int> _boatIndexById = {};
  final Map<String, Set<String>> _boatIdsByStoneId = {};
  bool _isLoading = false;
  late final InteractionDataSource _interactionService;
  late final WebSocketClient _wsClient;

  // WebSocket 监听器引用，dispose 时精确移除
  late void Function(Map<String, dynamic>) _boatDeletedListener;
  late void Function(Map<String, dynamic>) _stoneDeletedListener;

  @override
  void initState() {
    super.initState();
    _interactionService = widget.interactionService ?? sl<InteractionService>();
    _wsClient = widget.wsClient ?? WebSocketManager();
    _loadMyBoats();
    _initWebSocket();
  }

  @override
  void dispose() {
    _wsClient.off('boat_deleted', _boatDeletedListener);
    _wsClient.off('stone_deleted', _stoneDeletedListener);
    super.dispose();
  }

  /// 注册 WebSocket 监听器，处理纸船删除和关联石头删除事件
  void _initWebSocket() {
    // 监听纸船删除
    _boatDeletedListener = (data) {
      if (!mounted) return;
      final boatId = extractBoatEntityId(data);
      if (boatId == null) return;
      setState(() {
        _removeBoatById(boatId);
      });
    };
    _wsClient.on('boat_deleted', _boatDeletedListener);

    // 监听石头删除（石头没了，评论也该没了）
    _stoneDeletedListener = (data) {
      if (!mounted) return;
      final stoneId = extractStoneEntityId(data);
      if (stoneId == null) return;
      setState(() {
        _removeBoatsByStoneId(stoneId);
      });
    };
    _wsClient.on('stone_deleted', _stoneDeletedListener);
  }

  void _rebuildBoatIndices() {
    _boatIndexById.clear();
    _boatIdsByStoneId.clear();
    for (var i = 0; i < _boats.length; i++) {
      final boatId = _boats[i]['boat_id']?.toString();
      if (boatId != null && boatId.isNotEmpty) {
        _boatIndexById[boatId] = i;
      }
      final stoneId = _boats[i]['stone_id']?.toString();
      if (stoneId != null &&
          stoneId.isNotEmpty &&
          boatId != null &&
          boatId.isNotEmpty) {
        (_boatIdsByStoneId[stoneId] ??= <String>{}).add(boatId);
      }
    }
  }

  void _replaceBoats(List<Map<String, dynamic>> boats) {
    _boats
      ..clear()
      ..addAll(boats);
    _rebuildBoatIndices();
  }

  void _insertBoatAt(int index, Map<String, dynamic> boat) {
    _boats.insert(index, boat);
    _rebuildBoatIndices();
  }

  bool _removeBoatById(String boatId) {
    final index = _boatIndexById[boatId];
    if (index == null) return false;
    _boats.removeAt(index);
    _rebuildBoatIndices();
    return true;
  }

  int _removeBoatIds(Set<String> boatIds) {
    if (boatIds.isEmpty) return 0;
    final retained = <Map<String, dynamic>>[];
    var removedCount = 0;

    for (final boat in _boats) {
      final boatId = boat['boat_id']?.toString();
      if (boatId != null && boatIds.contains(boatId)) {
        removedCount++;
        continue;
      }
      retained.add(boat);
    }

    if (removedCount == 0) return 0;
    _boats
      ..clear()
      ..addAll(retained);
    _rebuildBoatIndices();
    return removedCount;
  }

  bool _removeBoatsByStoneId(String stoneId) {
    final boatIds = _boatIdsByStoneId[stoneId];
    if (boatIds == null || boatIds.isEmpty) return false;
    return _removeBoatIds(boatIds) > 0;
  }

  /// 从后端加载纸船列表，当前固定加载第一页（最多50条）
  Future<void> _loadMyBoats() async {
    if (mounted) setState(() => _isLoading = true);

    try {
      final result = await _interactionService.getMyBoatsComments(
        page: 1,
        pageSize: 50,
      );

      if (result['success'] == true && mounted) {
        final boats = extractNormalizedList(
          result,
          itemNormalizer: normalizeBoatPayload,
          listKeys: const ['boats'],
        );
        setState(() {
          _replaceBoats(boats);
          _isLoading = false;
        });
      } else {
        if (mounted) {
          setState(() => _isLoading = false);
        }
      }
    } catch (error, stackTrace) {
      reportAppError(error, stackTrace, 'MyBoatsScreen._loadMyBoats');
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('加载失败，请下拉重试')),
        );
      }
    }
  }

  /// 弹出确认对话框后删除指定纸船，成功后从本地列表移除
  Future<void> _deleteBoat(String boatId) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除纸船'),
        content: const Text('确定要删除这条纸船吗？此操作无法撤销。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppTheme.errorColor),
            child: const Text('删除'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      final messenger = ScaffoldMessenger.of(context);
      final result = await _interactionService.deleteBoat(boatId);
      if (result['success'] == true) {
        setState(() {
          _removeBoatById(boatId);
        });
        messenger.showSnackBar(
          const SnackBar(
            content: Text('已轻轻放下'),
            backgroundColor: AppTheme.primaryColor,
          ),
        );
      } else {
        messenger.showSnackBar(
          SnackBar(
            content: Text(result['message'] ?? '删除失败'),
            backgroundColor: AppTheme.errorColor,
          ),
        );
      }
    }
  }

  /// 根据纸船关联石头的心情类型获取对应的颜色配置
  MoodColorConfig _getMoodConfig(Map<String, dynamic> boat) {
    final moodType = boat['stone_mood_type'] as String?;
    if (moodType != null) {
      return MoodColors.getConfig(MoodColors.fromString(moodType));
    }
    return MoodColors.getConfig(MoodType.neutral);
  }

  void _openStoneDetail(Map<String, dynamic> boat) {
    final stoneId = boat['stone_id']?.toString();
    if (stoneId == null || stoneId.isEmpty) return;
    try {
      final stone = Stone.fromBoatReference(boat);
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => StoneDetailScreen(stone: stone),
        ),
      );
    } catch (error, stackTrace) {
      reportAppError(
        error,
        stackTrace,
        'MyBoatsScreen.openStoneDetail',
      );
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('这颗心石已随波远去'),
        ),
      );
    }
  }

  Widget _buildWaterDivider(bool isDark) {
    return Container(
      height: 1,
      margin: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Colors.transparent,
            (isDark ? const Color(0xFF93C5FD) : AppTheme.primaryColor)
                .withValues(alpha: isDark ? 0.16 : 0.14),
            Colors.transparent,
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(
    BuildContext context, {
    required bool isDark,
    required double topPadding,
    required double bottomPadding,
  }) {
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final glassFill = isDark
        ? const Color(0xFF16253D).withValues(alpha: 0.56)
        : Colors.white.withValues(alpha: 0.44);
    final glassBorder = isDark
        ? const Color(0xFFBFDBFE).withValues(alpha: 0.14)
        : Colors.white.withValues(alpha: 0.72);

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(24, topPadding, 24, bottomPadding),
      children: [
        SizedBox(
          height: MediaQuery.of(context).size.height * 0.62,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: glassFill,
                    border: Border.all(color: glassBorder, width: 1),
                  ),
                  child: Icon(
                    Icons.sailing_outlined,
                    size: 32,
                    color: accent.withValues(alpha: 0.85),
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  '尚未放飞纸船',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: titleColor,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '试着给湖面上的陌生人送去一程回响',
                  style: TextStyle(
                    fontSize: 13.5,
                    color: subtitleColor,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBoatRow(
    BuildContext context, {
    required Map<String, dynamic> boat,
    required int index,
    required bool isDark,
  }) {
    final brightness = Theme.of(context).brightness;
    final moodConfig = _getMoodConfig(boat);
    final moodAccent = moodConfig.adaptiveAccentColor(brightness);
    final boatId = boat['boat_id']?.toString() ?? '';
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final glassFill = isDark
        ? const Color(0xFF16253D).withValues(alpha: 0.56)
        : Colors.white.withValues(alpha: 0.44);
    final glassBorder = isDark
        ? const Color(0xFFBFDBFE).withValues(alpha: 0.14)
        : Colors.white.withValues(alpha: 0.72);

    return Dismissible(
      key: Key(boatId),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        margin: const EdgeInsets.symmetric(vertical: 4),
        decoration: BoxDecoration(
          color: AppTheme.errorColor.withValues(alpha: isDark ? 0.28 : 0.14),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.delete_outline_rounded,
              color: isDark ? const Color(0xFFFCA5A5) : AppTheme.errorColor,
              size: 20,
            ),
            const SizedBox(width: 6),
            Text(
              '删除',
              style: TextStyle(
                color: isDark ? const Color(0xFFFCA5A5) : AppTheme.errorColor,
                fontWeight: FontWeight.w600,
                fontSize: 13.5,
              ),
            ),
          ],
        ),
      ),
      confirmDismiss: (direction) async {
        return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('删除纸船'),
            content: const Text('确定要删除这条纸船吗？'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('取消'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                style:
                    TextButton.styleFrom(foregroundColor: AppTheme.errorColor),
                child: const Text('删除'),
              ),
            ],
          ),
        );
      },
      onDismissed: (direction) async {
        final removedBoat = Map<String, dynamic>.from(boat);
        final removedIndex = index;
        setState(() {
          _removeBoatById(boatId);
        });
        final result = await _interactionService.deleteBoat(boatId);
        if (!context.mounted) return;

        if (result['success'] == true) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('已轻轻放下')),
          );
          return;
        }

        setState(() {
          _insertBoatAt(removedIndex, removedBoat);
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(result['message'] ?? '删除失败'),
            backgroundColor: AppTheme.errorColor,
          ),
        );
      },
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(-0.85, -0.7),
            radius: 0.9,
            colors: [
              moodConfig.primary.withValues(alpha: isDark ? 0.12 : 0.10),
              moodConfig.primary.withValues(alpha: 0.0),
            ],
          ),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => _openStoneDetail(boat),
            onLongPress: () => _deleteBoat(boatId),
            splashColor: moodConfig.primary.withValues(alpha: 0.08),
            highlightColor: moodConfig.primary.withValues(alpha: 0.04),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 15, 4, 15),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: glassFill,
                              border: Border.all(color: glassBorder, width: 1),
                            ),
                            child: Icon(
                              Icons.sailing_outlined,
                              color: moodAccent,
                              size: 17,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            '我的纸船',
                            style: TextStyle(
                              fontSize: 13.5,
                              color: titleColor,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: moodConfig.adaptiveTintColor(brightness),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              moodConfig.name,
                              style: TextStyle(
                                fontSize: 11,
                                color: moodAccent,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          const Spacer(),
                          Text(
                            boat['created_at']?.toString() ?? '',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: subtitleColor,
                            ),
                          ),
                          const SizedBox(width: 4),
                          IconButton(
                            icon: Icon(
                              Icons.delete_outline_rounded,
                              color: subtitleColor.withValues(alpha: 0.72),
                              size: 19,
                            ),
                            tooltip: '删除纸船',
                            onPressed: () => _deleteBoat(boatId),
                            padding: const EdgeInsets.all(4),
                            constraints: const BoxConstraints(
                              minWidth: 32,
                              minHeight: 32,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 11),
                      IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Container(
                              width: 2.5,
                              margin: const EdgeInsets.only(left: 15, right: 14),
                              decoration: BoxDecoration(
                                color: moodAccent.withValues(alpha: 0.55),
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 2),
                                child: Text(
                                  boat['content']?.toString() ?? '',
                                  style: TextStyle(
                                    fontSize: 15,
                                    height: 1.55,
                                    color: titleColor,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                _buildWaterDivider(isDark),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final mediaPadding = MediaQuery.of(context).padding;
    final topClearance = mediaPadding.top + kLakeTopDockHeight + 12;
    final bottomClearance = mediaPadding.bottom + 24;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: LakeTopDock(
        title: '我的纸船',
        showBack: true,
        actions: [
          LakeDockActionButton(
            icon: Icons.refresh_rounded,
            tooltip: '刷新',
            onPressed: _loadMyBoats,
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned.fill(
            child: WaterBackground(showHorizon: true, scene: LakeBackdropStyle.muxia),
          ),
          RefreshIndicator(
            onRefresh: _loadMyBoats,
            edgeOffset: mediaPadding.top + kLakeTopDockHeight,
            color: accent,
            backgroundColor: isDark ? AppTheme.nightSurface : Colors.white,
            child: _isLoading && _boats.isEmpty
                ? Center(
                    child: Padding(
                      padding: EdgeInsets.only(top: topClearance * 0.5),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircularProgressIndicator(
                            strokeWidth: 2.4,
                            color: accent,
                          ),
                          const SizedBox(height: 14),
                          Text(
                            '正在追踪纸船的漂流...',
                            style: TextStyle(
                              fontSize: 13.5,
                              color: subtitleColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : _boats.isEmpty
                    ? _buildEmptyState(
                        context,
                        isDark: isDark,
                        topPadding: topClearance,
                        bottomPadding: bottomClearance,
                      )
                    : ListView.builder(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: EdgeInsets.fromLTRB(
                          16,
                          topClearance,
                          16,
                          bottomClearance,
                        ),
                        itemCount: _boats.length + 1,
                        itemBuilder: (context, index) {
                          if (index == 0) {
                            return Padding(
                              padding: const EdgeInsets.fromLTRB(4, 2, 4, 8),
                              child: Text(
                                '已放飞 ${_boats.length} 只纸船 · 左滑或长按可删除',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                  color: subtitleColor,
                                  letterSpacing: 0.3,
                                ),
                              ),
                            );
                          }
                          final boatIndex = index - 1;
                          return _buildBoatRow(
                            context,
                            boat: _boats[boatIndex],
                            index: boatIndex,
                            isDark: isDark,
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
