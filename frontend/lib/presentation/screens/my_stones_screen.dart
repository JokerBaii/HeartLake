// 我的石头列表界面
//
// 展示当前用户发布的所有石头，支持下拉刷新和删除操作。
// 通过 WebSocket 监听石头删除、涟漪和纸船变更事件实时更新列表。
// 依赖 [StoneService] 加载数据，依赖 [WebSocketManager] 接收实时推送。

import 'package:flutter/material.dart';
import '../../utils/app_error.dart';
import '../../domain/entities/stone.dart';
import '../widgets/lake_top_dock.dart';
import '../widgets/stone_card/stone_card.dart';
import '../widgets/water_background.dart';
import '../../data/datasources/stone_service.dart';
import '../../data/datasources/websocket_manager.dart';
import '../../di/service_locator.dart';
import '../../utils/app_theme.dart';
import '../../utils/payload_contract.dart';
import '../providers/theme_provider.dart';

/// 我的石头列表页面
///
/// 展示当前用户投出的所有石头，支持下拉刷新和删除操作。
/// 通过 WebSocket 监听石头删除、涟漪增减、纸船增减共 5 种事件实时更新列表。
class MyStonesScreen extends StatefulWidget {
  const MyStonesScreen({super.key});

  @override
  State<MyStonesScreen> createState() => _MyStonesScreenState();
}

class _MyStonesScreenState extends State<MyStonesScreen> {
  final List<Stone> _myStones = [];
  final Map<String, int> _stoneIndexById = {};
  bool _isLoading = false;
  final StoneService _stoneService = sl<StoneService>();
  final WebSocketManager _wsManager = WebSocketManager();

  // WebSocket 事件监听器引用，dispose 时逐个移除
  late void Function(Map<String, dynamic>) _stoneDeletedListener;
  late void Function(Map<String, dynamic>) _rippleUpdateListener;
  late void Function(Map<String, dynamic>) _rippleDeletedListener;
  late void Function(Map<String, dynamic>) _boatUpdateListener;
  late void Function(Map<String, dynamic>) _boatDeletedListener;

  @override
  void initState() {
    super.initState();
    _loadMyStones();
    _initWebSocket();
  }

  @override
  void dispose() {
    // 移除WebSocket监听器
    _wsManager.off('stone_deleted', _stoneDeletedListener);
    _wsManager.off('ripple_update', _rippleUpdateListener);
    _wsManager.off('ripple_deleted', _rippleDeletedListener);
    _wsManager.off('boat_update', _boatUpdateListener);
    _wsManager.off('boat_deleted', _boatDeletedListener);
    super.dispose();
  }

  /// 注册 WebSocket 事件监听器
  ///
  /// 监听 5 种事件：石头删除、涟漪增/删、纸船增/删。
  /// 所有回调都使用服务端返回的精确计数更新本地状态。
  void _initWebSocket() {
    // 监听石头删除
    _stoneDeletedListener = (data) {
      if (!mounted) return;
      final stoneId = extractStoneEntityId(data);
      if (stoneId == null) return;
      setState(() {
        _removeStoneById(stoneId);
      });
    };
    _wsManager.on('stone_deleted', _stoneDeletedListener);

    // 监听涟漪更新 - 使用服务器实际总数和copyWith
    _rippleUpdateListener = (data) {
      if (!mounted) return;
      final stoneId = extractStoneEntityId(data);
      final rippleCount = data['ripple_count'];
      if (stoneId == null || rippleCount is! int) return;
      setState(() {
        final index = _stoneIndexById[stoneId];
        if (index != null) {
          _myStones[index] =
              _myStones[index].copyWith(rippleCount: rippleCount);
        }
      });
    };
    _wsManager.on('ripple_update', _rippleUpdateListener);

    // 监听涟漪删除
    _rippleDeletedListener = (data) {
      if (!mounted) return;
      final stoneId = extractStoneEntityId(data);
      final rippleCount = data['ripple_count'];
      if (stoneId == null || rippleCount is! int) return;
      setState(() {
        final index = _stoneIndexById[stoneId];
        if (index != null) {
          _myStones[index] =
              _myStones[index].copyWith(rippleCount: rippleCount);
        }
      });
    };
    _wsManager.on('ripple_deleted', _rippleDeletedListener);

    // 监听纸船更新 - 使用服务器实际总数和copyWith
    _boatUpdateListener = (data) {
      if (!mounted) return;
      final stoneId = extractStoneEntityId(data);
      final boatCount = data['boat_count'];
      if (stoneId == null || boatCount is! int) return;
      setState(() {
        final index = _stoneIndexById[stoneId];
        if (index != null) {
          _myStones[index] = _myStones[index].copyWith(boatCount: boatCount);
        }
      });
    };
    _wsManager.on('boat_update', _boatUpdateListener);

    // 监听纸船删除
    _boatDeletedListener = (data) {
      if (!mounted) return;
      final stoneId = extractStoneEntityId(data);
      final boatCount = data['boat_count'];
      if (stoneId == null || boatCount is! int) return;
      setState(() {
        final index = _stoneIndexById[stoneId];
        if (index != null) {
          _myStones[index] = _myStones[index].copyWith(boatCount: boatCount);
        }
      });
    };
    _wsManager.on('boat_deleted', _boatDeletedListener);
  }

  void _rebuildStoneIndex() {
    _stoneIndexById.clear();
    for (var i = 0; i < _myStones.length; i++) {
      _stoneIndexById[_myStones[i].stoneId] = i;
    }
  }

  void _replaceMyStones(List<Stone> stones) {
    _myStones
      ..clear()
      ..addAll(stones);
    _rebuildStoneIndex();
  }

  bool _removeStoneById(String stoneId) {
    final index = _stoneIndexById[stoneId];
    if (index == null) return false;
    _myStones.removeAt(index);
    _rebuildStoneIndex();
    return true;
  }

  /// 从后端加载当前用户的石头列表（一次性加载，不分页）
  Future<void> _loadMyStones() async {
    setState(() => _isLoading = true);

    try {
      final result = await _stoneService.getMyStones(page: 1, pageSize: 100);

      if (result['success'] == true && mounted) {
        setState(() {
          _replaceMyStones(result['stones'] as List<Stone>);
          _isLoading = false;
        });
      } else {
        if (mounted) {
          setState(() => _isLoading = false);
        }
      }
    } catch (error, stackTrace) {
      reportAppError(error, stackTrace, 'MyStonesScreen._loadMyStones');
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
                    Icons.water_drop_rounded,
                    size: 32,
                    color: accent.withValues(alpha: 0.85),
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  '尚未投出石头',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: titleColor,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '去湖畔放下你的第一颗心石吧',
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
        title: '我的石头',
        showBack: true,
        actions: [
          LakeDockActionButton(
            icon: Icons.refresh_rounded,
            tooltip: '刷新',
            onPressed: _loadMyStones,
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned.fill(
            child: WaterBackground(showHorizon: true, scene: LakeBackdropStyle.qinglan),
          ),
          RefreshIndicator(
            onRefresh: _loadMyStones,
            edgeOffset: mediaPadding.top + kLakeTopDockHeight,
            color: accent,
            backgroundColor: isDark ? AppTheme.nightSurface : Colors.white,
            child: _isLoading && _myStones.isEmpty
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
                            '正在打捞你的石头...',
                            style: TextStyle(
                              fontSize: 13.5,
                              color: subtitleColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : _myStones.isEmpty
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
                        itemCount: _myStones.length + 1,
                        itemBuilder: (context, index) {
                          if (index == 0) {
                            return Padding(
                              padding: const EdgeInsets.fromLTRB(4, 2, 4, 8),
                              child: Text(
                                '共 ${_myStones.length} 颗心石',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                  color: subtitleColor,
                                  letterSpacing: 0.4,
                                ),
                              ),
                            );
                          }
                          final stone = _myStones[index - 1];
                          return StoneCard(
                            stone: stone,
                            onDeleted: () {
                              setState(() {
                                _removeStoneById(stone.stoneId);
                              });
                            },
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
