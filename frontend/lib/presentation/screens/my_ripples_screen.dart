// 我的涟漪列表界面
//
// 展示当前用户产生过涟漪（共鸣/点赞）的所有石头，支持下拉刷新和左滑取消涟漪。
// 通过 WebSocket 监听涟漪删除、石头删除、涟漪计数更新事件实时同步列表。
// 依赖 [InteractionDataSource] 加载数据和执行删除，依赖 [WebSocketClient] 接收推送。

import 'package:flutter/material.dart';
import '../../utils/app_error.dart';
import '../../domain/entities/stone.dart';
import '../widgets/lake_top_dock.dart';
import '../widgets/stone_card/stone_card.dart';
import '../widgets/water_background.dart';
import '../../data/datasources/interaction_service.dart';
import '../../data/datasources/websocket_manager.dart';
import '../../di/service_locator.dart';
import '../../utils/app_theme.dart';
import '../../utils/payload_contract.dart';
import '../providers/theme_provider.dart';

/// 我的涟漪列表页面
///
/// 涟漪是用户对石头的共鸣（类似点赞）。
/// 展示当前用户产生过涟漪的所有石头，支持下拉刷新和左滑取消。
/// 通过 WebSocket 监听涟漪删除、石头删除、涟漪计数更新 3 种事件。
class MyRipplesScreen extends StatefulWidget {
  final InteractionDataSource? interactionService;
  final WebSocketClient? wsClient;

  const MyRipplesScreen({
    super.key,
    this.interactionService,
    this.wsClient,
  });

  @override
  State<MyRipplesScreen> createState() => _MyRipplesScreenState();
}

class _MyRipplesScreenState extends State<MyRipplesScreen> {
  /// 涟漪原始数据（保留 ripple_id 等元信息，用于删除和 WebSocket 匹配）
  final List<Map<String, dynamic>> _ripplesData = [];

  /// 解析后的 Stone 列表，与 _ripplesData 索引一一对应
  final List<Stone> _ripples = [];
  final Map<String, int> _rippleIndexById = {};
  final Map<String, Set<String>> _rippleIdsByStoneId = {};
  bool _isLoading = false;
  late final InteractionDataSource _interactionService;
  late final WebSocketClient _wsClient;

  // WebSocket 事件监听器引用
  late void Function(Map<String, dynamic>) _rippleDeletedListener;
  late void Function(Map<String, dynamic>) _stoneDeletedListener;
  late void Function(Map<String, dynamic>) _rippleUpdateListener;

  @override
  void initState() {
    super.initState();
    _interactionService = widget.interactionService ?? sl<InteractionService>();
    _wsClient = widget.wsClient ?? WebSocketManager();
    _loadMyRipples();
    _initWebSocket();
  }

  @override
  void dispose() {
    // 移除WebSocket监听器
    _wsClient.off('ripple_deleted', _rippleDeletedListener);
    _wsClient.off('stone_deleted', _stoneDeletedListener);
    _wsClient.off('ripple_update', _rippleUpdateListener);
    super.dispose();
  }

  /// 注册 WebSocket 事件监听器
  void _initWebSocket() {
    // 监听涟漪删除 - 从列表中移除对应条目
    _rippleDeletedListener = (data) {
      if (!mounted) return;
      final rippleId = extractRippleEntityId(data);
      if (rippleId == null) return;
      setState(() {
        _removeRippleById(rippleId);
      });
    };
    _wsClient.on('ripple_deleted', _rippleDeletedListener);

    // 监听石头删除 - 移除该石头相关的涟漪
    _stoneDeletedListener = (data) {
      if (!mounted) return;
      final stoneId = extractStoneEntityId(data);
      if (stoneId == null) return;
      setState(() {
        _removeRipplesByStoneId(stoneId);
      });
    };
    _wsClient.on('stone_deleted', _stoneDeletedListener);

    // 监听涟漪更新 - 更新石头的涟漪计数
    _rippleUpdateListener = (data) {
      if (!mounted) return;
      final stoneId = extractStoneEntityId(data);
      final rippleCount = extractRippleCount(data);
      if (stoneId == null || rippleCount is! int) return;
      setState(() {
        _updateRippleCountByStoneId(stoneId, rippleCount);
      });
    };
    _wsClient.on('ripple_update', _rippleUpdateListener);
  }

  void _rebuildRippleIndices() {
    _rippleIndexById.clear();
    _rippleIdsByStoneId.clear();
    for (var i = 0; i < _ripplesData.length; i++) {
      final rippleId = _ripplesData[i]['ripple_id']?.toString();
      final stoneId =
          _ripplesData[i]['stone_id']?.toString() ?? _ripples[i].stoneId;
      if (rippleId == null || rippleId.isEmpty) continue;
      _rippleIndexById[rippleId] = i;
      if (stoneId.isNotEmpty) {
        (_rippleIdsByStoneId[stoneId] ??= <String>{}).add(rippleId);
      }
    }
  }

  void _replaceRipples({
    required List<Map<String, dynamic>> data,
    required List<Stone> stones,
  }) {
    _ripplesData
      ..clear()
      ..addAll(data);
    _ripples
      ..clear()
      ..addAll(stones);
    _rebuildRippleIndices();
  }

  void _insertRippleAt(int index, Map<String, dynamic> data, Stone stone) {
    _ripplesData.insert(index, data);
    _ripples.insert(index, stone);
    _rebuildRippleIndices();
  }

  bool _removeRippleById(String rippleId) {
    final index = _rippleIndexById[rippleId];
    if (index == null) return false;
    _ripplesData.removeAt(index);
    _ripples.removeAt(index);
    _rebuildRippleIndices();
    return true;
  }

  bool _removeRipplesByStoneId(String stoneId) {
    final rippleIds = _rippleIdsByStoneId[stoneId];
    if (rippleIds == null || rippleIds.isEmpty) return false;

    final retainedData = <Map<String, dynamic>>[];
    final retainedStones = <Stone>[];
    var removed = false;

    for (var i = 0; i < _ripplesData.length; i++) {
      final rippleId = _ripplesData[i]['ripple_id']?.toString();
      if (rippleId != null && rippleIds.contains(rippleId)) {
        removed = true;
        continue;
      }
      retainedData.add(_ripplesData[i]);
      retainedStones.add(_ripples[i]);
    }

    if (!removed) return false;
    _ripplesData
      ..clear()
      ..addAll(retainedData);
    _ripples
      ..clear()
      ..addAll(retainedStones);
    _rebuildRippleIndices();
    return true;
  }

  bool _updateRippleCountByStoneId(String stoneId, int rippleCount) {
    final rippleIds = _rippleIdsByStoneId[stoneId];
    if (rippleIds == null || rippleIds.isEmpty) return false;

    var updated = false;
    for (final rippleId in rippleIds) {
      final index = _rippleIndexById[rippleId];
      if (index == null) continue;
      _ripples[index] = _ripples[index].copyWith(rippleCount: rippleCount);
      updated = true;
    }
    return updated;
  }

  /// 从后端加载当前用户的涟漪列表
  Future<void> _loadMyRipples() async {
    if (mounted) setState(() => _isLoading = true);

    try {
      final result = await _interactionService.getMyRipples(
        page: 1,
        pageSize: 50,
      );

      if (result['success'] == true && mounted) {
        final items = (result['ripples'] as List? ?? const [])
            .whereType<Map>()
            .map((json) =>
                normalizePayloadContract(Map<String, dynamic>.from(json)))
            .toList();
        final stones = items.map((json) => Stone.fromJson(json)).toList();
        setState(() {
          _replaceRipples(data: items, stones: stones);
          _isLoading = false;
        });
      } else {
        if (mounted) {
          setState(() => _isLoading = false);
        }
      }
    } catch (error, stackTrace) {
      reportAppError(error, stackTrace, 'MyRipplesScreen._loadMyRipples');
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('加载失败，请下拉重试')),
        );
      }
    }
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
                    Icons.waves_rounded,
                    size: 32,
                    color: accent.withValues(alpha: 0.85),
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  '尚无涟漪',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: titleColor,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '为共鸣的心石泛起第一圈水波',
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
        title: '我的涟漪',
        showBack: true,
        actions: [
          LakeDockActionButton(
            icon: Icons.refresh_rounded,
            tooltip: '刷新',
            onPressed: _loadMyRipples,
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned.fill(
            child: WaterBackground(showHorizon: true, scene: LakeBackdropStyle.zhuying),
          ),
          RefreshIndicator(
            onRefresh: _loadMyRipples,
            edgeOffset: mediaPadding.top + kLakeTopDockHeight,
            color: accent,
            backgroundColor: isDark ? AppTheme.nightSurface : Colors.white,
            child: _isLoading && _ripples.isEmpty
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
                            '正在寻回湖面的涟漪...',
                            style: TextStyle(
                              fontSize: 13.5,
                              color: subtitleColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : _ripples.isEmpty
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
                        itemCount: _ripples.length + 1,
                        itemBuilder: (context, index) {
                          if (index == 0) {
                            return Padding(
                              padding: const EdgeInsets.fromLTRB(4, 2, 4, 8),
                              child: Text(
                                '共 ${_ripples.length} 次共鸣 · 左滑可取消涟漪',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                  color: subtitleColor,
                                  letterSpacing: 0.3,
                                ),
                              ),
                            );
                          }
                          final itemIndex = index - 1;
                          final rippleId = _ripplesData[itemIndex]['ripple_id']
                                  ?.toString() ??
                              '';
                          return Dismissible(
                            key: Key(rippleId),
                            direction: DismissDirection.endToStart,
                            background: Container(
                              alignment: Alignment.centerRight,
                              padding: const EdgeInsets.only(right: 20),
                              margin: const EdgeInsets.symmetric(vertical: 4),
                              decoration: BoxDecoration(
                                color: AppTheme.errorColor.withValues(
                                  alpha: isDark ? 0.28 : 0.14,
                                ),
                                borderRadius: BorderRadius.circular(18),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.undo_rounded,
                                    color: isDark
                                        ? const Color(0xFFFCA5A5)
                                        : AppTheme.errorColor,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    '取消',
                                    style: TextStyle(
                                      color: isDark
                                          ? const Color(0xFFFCA5A5)
                                          : AppTheme.errorColor,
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
                                  title: const Text('取消涟漪'),
                                  content: const Text('确定要取消这个涟漪吗？'),
                                  actions: [
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.pop(context, false),
                                      child: const Text('取消'),
                                    ),
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.pop(context, true),
                                      style: TextButton.styleFrom(
                                        foregroundColor: AppTheme.errorColor,
                                      ),
                                      child: const Text('确定'),
                                    ),
                                  ],
                                ),
                              );
                            },
                            onDismissed: (direction) async {
                              // 保存备份用于回滚
                              final removedData = Map<String, dynamic>.from(
                                _ripplesData[itemIndex],
                              );
                              final removedStone = _ripples[itemIndex];
                              final removedIndex = itemIndex;
                              setState(() {
                                _removeRippleById(rippleId);
                              });
                              try {
                                final result =
                                    await _interactionService.deleteRipple(
                                  rippleId,
                                );
                                if (!context.mounted) return;
                                if (result['success'] != true) {
                                  throw Exception(
                                    result['message'] ?? '删除失败',
                                  );
                                }
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('涟漪已取消')),
                                );
                              } catch (e) {
                                // API 失败时回滚
                                reportAppError(
                                  e,
                                  StackTrace.current,
                                  'MyRipplesScreen.deleteRipple',
                                );
                                if (!context.mounted) return;
                                setState(() {
                                  _insertRippleAt(
                                    removedIndex,
                                    removedData,
                                    removedStone,
                                  );
                                });
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('删除失败，请重试')),
                                );
                              }
                            },
                            child: StoneCard(stone: _ripples[itemIndex]),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
