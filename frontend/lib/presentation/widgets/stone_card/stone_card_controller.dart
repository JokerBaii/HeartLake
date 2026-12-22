// StoneCard状态控制器

import 'package:flutter/material.dart';
import '../../../domain/entities/stone.dart';
import '../../../data/datasources/interaction_service.dart';
import '../../../data/datasources/websocket_manager.dart';
import '../../../di/service_locator.dart';
import '../../../utils/payload_contract.dart';
import '../../../utils/storage_util.dart';

/// StoneCard 状态控制器 - 管理业务逻辑和WebSocket监听
class StoneCardController {
  Stone _stone;
  Stone get stone => _stone;
  final VoidCallback? onStateChanged;
  final InteractionDataSource _interactionService;
  final WebSocketClient _wsClient;
  final Future<String?> Function() _loadCurrentUserId;

  bool hasRippled = false;
  int localRipplesCount = 0;
  int localBoatsCount = 0;
  String? currentUserId;

  bool _disposed = false;
  bool _listening = false;
  bool _sendingRipple = false;
  bool get sendingRipple => _sendingRipple;
  late final _listeners = <String, void Function(Map<String, dynamic>)>{
    'ripple_update': _onRipple,
    'ripple_deleted': _onRipple,
    'boat_update': _onBoat,
    'boat_deleted': _onBoat,
  };

  StoneCardController({
    required Stone stone,
    this.onStateChanged,
    InteractionDataSource? interactionService,
    WebSocketClient? wsClient,
    Future<String?> Function()? loadCurrentUserId,
  })  : _stone = stone,
        _interactionService = interactionService ?? sl<InteractionService>(),
        _wsClient = wsClient ?? WebSocketManager(),
        _loadCurrentUserId = loadCurrentUserId ?? StorageUtil.getUserId {
    localRipplesCount = stone.rippleCount;
    localBoatsCount = stone.boatCount;
    hasRippled = stone.hasRippled;
  }

  void _notify() {
    if (!_disposed) onStateChanged?.call();
  }

  Future<void> init() async {
    if (_disposed || _listening) return;
    _listening = true;
    _listeners.forEach(_wsClient.on);
    currentUserId = await _loadCurrentUserId();
    _notify();
  }

  bool _accepts(Map<String, dynamic> data) {
    return !_disposed &&
        extractStoneEntityId(data) == stone.stoneId &&
        (currentUserId == null || extractPayloadUserId(data) != currentUserId);
  }

  void _onRipple(Map<String, dynamic> data) {
    if (!_accepts(data)) return;
    final count = extractRippleCount(data);
    if (count != null && count != localRipplesCount) {
      localRipplesCount = count;
      _notify();
    }
  }

  void _onBoat(Map<String, dynamic> data) {
    if (!_accepts(data)) return;
    final count = extractBoatCount(data);
    if (count != null && count != localBoatsCount) {
      localBoatsCount = count;
      _notify();
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    if (_listening) _listeners.forEach(_wsClient.off);
  }

  Future<Map<String, dynamic>> createRipple() async {
    if (hasRippled) {
      return {
        'success': false,
        'already_rippled': true,
        'message': '你已经在这里泛起过涟漪了 ~',
        'ripple_count': localRipplesCount,
      };
    }

    if (_sendingRipple) return {'success': false, 'message': '正在发送涟漪'};
    _sendingRipple = true;
    try {
      final result = await _interactionService.createRipple(stone.stoneId);
      if (result['success'] != true) {
        return result;
      }

      final dynamic serverCount = result['ripple_count'] ??
          (result['data'] is Map ? result['data']['ripple_count'] : null);
      if (serverCount is! int) {
        throw StateError('涟漪响应缺少 ripple_count');
      }

      localRipplesCount = serverCount;
      hasRippled = true;
      _notify();
      return result;
    } finally {
      _sendingRipple = false;
    }
  }

  Future<Map<String, dynamic>> deleteStone() async {
    return await _interactionService.deleteStone(stone.stoneId);
  }

  Future<Map<String, dynamic>> createBoat(String content) async {
    final result = await _interactionService.createBoat(
      stoneId: stone.stoneId,
      content: content,
    );
    if (result['success'] != true) {
      return result;
    }

    final payload = result['data'];
    if (payload is! Map<String, dynamic>) {
      throw StateError('纸船响应缺少 data');
    }

    final boatId = payload['boat_id'] ?? result['boat_id'];
    if (boatId == null || boatId.toString().trim().isEmpty) {
      throw StateError('纸船响应缺少 boat_id');
    }

    final serverCount = payload['boat_count'] ?? result['boat_count'];
    if (serverCount is int) {
      localBoatsCount = serverCount;
      _notify();
    }

    return result;
  }

  Future<Map<String, dynamic>> getBoats() =>
      _interactionService.getBoats(stone.stoneId, pageSize: 10);

  void updateCounts(int ripples, int boats) {
    localRipplesCount = ripples;
    localBoatsCount = boats;
    _notify();
  }

  // 父组件重建时只覆盖已变化的字段，保留实时推送的其他计数。
  void syncFromStone(Stone newStone) {
    assert(stone.stoneId == newStone.stoneId);
    if (stone.rippleCount != newStone.rippleCount) {
      localRipplesCount = newStone.rippleCount;
    }
    if (stone.boatCount != newStone.boatCount) {
      localBoatsCount = newStone.boatCount;
    }
    if (stone.hasRippled != newStone.hasRippled) {
      hasRippled = newStone.hasRippled;
    }
    _stone = newStone;
  }

  bool get isAuthor => currentUserId != null && currentUserId == stone.userId;
}
