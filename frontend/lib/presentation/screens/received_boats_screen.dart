// 收到的纸船列表界面
//
// 展示其他用户对我的石头的匿名回应。

import 'package:flutter/material.dart';
import '../../utils/app_error.dart';
import '../../data/datasources/social_payload_normalizer.dart';
import '../../data/datasources/user_service.dart';
import '../../data/datasources/websocket_manager.dart';
import '../../di/service_locator.dart';
import '../../domain/entities/stone.dart';
import '../../utils/app_theme.dart';
import '../../utils/payload_contract.dart';
import '../widgets/lake_top_dock.dart';
import '../widgets/water_background.dart';
import 'stone_detail_screen.dart';
import '../providers/theme_provider.dart';

/// 收到的纸船列表页面
///
/// 展示其他用户对我的石头发出的匿名纸船回应，
/// 点击可跳转到对应石头详情查看完整内容。
/// 通过 WebSocket 实时监听新纸船到达事件。
class ReceivedBoatsScreen extends StatefulWidget {
  const ReceivedBoatsScreen({super.key});

  @override
  State<ReceivedBoatsScreen> createState() => _ReceivedBoatsScreenState();
}

/// 收到的纸船列表页面状态管理
///
/// 通过 WebSocket 监听三类实时事件：
/// - boat_update: 重新加载整个列表
/// - boat_deleted: 按 boat_id 从本地列表移除
/// - stone_deleted: 移除该石头关联的所有纸船
class _ReceivedBoatsScreenState extends State<ReceivedBoatsScreen> {
  final List<Map<String, dynamic>> _boats = [];
  final Map<String, int> _boatIndexById = {};
  final Map<String, Set<String>> _boatIdsByStoneId = {};
  final UserService _userService = sl<UserService>();
  final WebSocketManager _wsManager = WebSocketManager();
  bool _isLoading = false;

  // WebSocket 监听器
  late void Function(Map<String, dynamic>) _boatUpdateListener;
  late void Function(Map<String, dynamic>) _boatDeletedListener;
  late void Function(Map<String, dynamic>) _stoneDeletedListener;

  @override
  void initState() {
    super.initState();
    _loadReceivedBoats();
    _initWebSocket();
  }

  @override
  void dispose() {
    _wsManager.off('boat_update', _boatUpdateListener);
    _wsManager.off('boat_deleted', _boatDeletedListener);
    _wsManager.off('stone_deleted', _stoneDeletedListener);
    super.dispose();
  }

  /// 注册 WebSocket 实时事件监听器
  void _initWebSocket() {
    // 监听纸船更新 - 重新加载列表
    _boatUpdateListener = (data) {
      if (mounted) {
        _loadReceivedBoats();
      }
    };
    _wsManager.on('boat_update', _boatUpdateListener);

    // 监听纸船删除 - 从列表中移除
    _boatDeletedListener = (data) {
      if (!mounted) return;
      final boatId = extractBoatEntityId(data);
      if (boatId == null) return;
      setState(() {
        _removeBoatById(boatId);
      });
    };
    _wsManager.on('boat_deleted', _boatDeletedListener);

    // 监听石头删除 - 移除该石头相关的收到的纸船
    _stoneDeletedListener = (data) {
      if (!mounted) return;
      final stoneId = extractStoneEntityId(data);
      if (stoneId == null) return;
      setState(() {
        _removeBoatsByStoneId(stoneId);
      });
    };
    _wsManager.on('stone_deleted', _stoneDeletedListener);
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

  /// 从后端加载收到的纸船列表，支持下拉刷新
  Future<void> _loadReceivedBoats() async {
    setState(() => _isLoading = true);

    try {
      final result = await _userService.getMyBoats();

      if (result['success'] == true && mounted) {
        final items = extractNormalizedList(
          result,
          itemNormalizer: normalizeBoatPayload,
          listKeys: const ['boats'],
        );
        setState(() {
          _replaceBoats(items);
          _isLoading = false;
        });
      } else {
        if (mounted) setState(() => _isLoading = false);
      }
    } catch (error, stackTrace) {
      reportAppError(
        error,
        stackTrace,
        'ReceivedBoatsScreen._loadReceivedBoats',
      );
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('加载失败，请下拉重试')),
        );
      }
    }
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
        'ReceivedBoatsScreen.openStoneDetail',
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
                  '尚未收到纸船',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: titleColor,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '旅人们会在你的心石下留下回应',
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

  Widget _buildReceivedBoatRow(
    BuildContext context, {
    required Map<String, dynamic> boat,
    required bool isDark,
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

    final isAiReply = boat['is_ai_reply'] == true;
    final senderName = isAiReply
        ? '湖神'
        : boat['sender_name']?.toString() ??
            boat['author']?['nickname']?.toString() ??
            '匿名旅人';
    final stoneContent = boat['stone_content']?.toString() ?? '';

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => _openStoneDetail(boat),
        splashColor: accent.withValues(alpha: 0.08),
        highlightColor: accent.withValues(alpha: 0.04),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 16, 4, 16),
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
                          isAiReply
                              ? Icons.auto_awesome_rounded
                              : Icons.sailing_outlined,
                          size: 17,
                          color: accent,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          senderName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: titleColor,
                          ),
                        ),
                      ),
                      if (isAiReply) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: accent.withValues(
                              alpha: isDark ? 0.18 : 0.12,
                            ),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            'AI回复',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: accent,
                            ),
                          ),
                        ),
                      ],
                      const Spacer(),
                      Text(
                        boat['created_at']?.toString() ?? '',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: subtitleColor,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: Text(
                      boat['content']?.toString() ?? '',
                      style: TextStyle(
                        fontSize: 15.5,
                        height: 1.55,
                        color: titleColor,
                      ),
                    ),
                  ),
                  if (stoneContent.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF16253D).withValues(alpha: 0.36)
                            : Colors.white.withValues(alpha: 0.28),
                        borderRadius: BorderRadius.circular(12),
                        border: Border(
                          left: BorderSide(
                            color: accent.withValues(alpha: 0.55),
                            width: 2.5,
                          ),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '回应你的石头',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w500,
                              color: subtitleColor,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            stoneContent,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              height: 1.45,
                              color: titleColor.withValues(alpha: 0.86),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            _buildWaterDivider(isDark),
          ],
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
        title: '收到的纸船',
        showBack: true,
        actions: [
          LakeDockActionButton(
            icon: Icons.refresh_rounded,
            tooltip: '刷新',
            onPressed: _loadReceivedBoats,
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned.fill(
            child: WaterBackground(showHorizon: true, scene: LakeBackdropStyle.liushui),
          ),
          RefreshIndicator(
            onRefresh: _loadReceivedBoats,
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
                            '正在拾取漂来的纸船...',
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
                                '共收到 ${_boats.length} 只纸船',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                  color: subtitleColor,
                                  letterSpacing: 0.4,
                                ),
                              ),
                            );
                          }
                          return _buildReceivedBoatRow(
                            context,
                            boat: _boats[index - 1],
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
