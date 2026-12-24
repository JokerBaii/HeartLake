/// 石头详情页
///
/// 采用「澄澈湖蓝 + Apple HIG Liquid Glass + 无卡片开放水面」设计语言，
/// 展示单颗石头的完整内容、实时互动数据与纸船回应列表。

library;

import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/datasources/interaction_service.dart';
import '../../data/datasources/social_payload_normalizer.dart';
import '../../data/datasources/websocket_manager.dart';
import '../../di/service_locator.dart';
import '../../domain/entities/stone.dart';
import '../../utils/app_error.dart';
import '../../utils/app_theme.dart';
import '../../utils/mood_colors.dart';
import '../../utils/payload_contract.dart';
import '../widgets/lake_top_dock.dart';
import '../widgets/report_dialog.dart';
import '../widgets/water_background.dart';

/// 石头详情页面
///
/// 展示单颗石头的完整内容，支持：
/// - 涟漪（共鸣）和纸船（匿名回应）交互
/// - WebSocket 实时同步涟漪/纸船计数变化及删除事件
/// - 举报功能与返回时携带更新计数
class StoneDetailScreen extends StatefulWidget {
  final Stone stone;
  final InteractionDataSource? interactionService;
  final RoomSubscriptionClient? wsClient;

  const StoneDetailScreen({
    super.key,
    required this.stone,
    this.interactionService,
    this.wsClient,
  });

  @override
  State<StoneDetailScreen> createState() => _StoneDetailScreenState();
}

class _StoneDetailScreenState extends State<StoneDetailScreen>
    with TickerProviderStateMixin {
  final List<Map<String, dynamic>> _boats = [];
  final Map<String, int> _boatIndexById = {};
  bool _isLoading = false;
  bool _isSendingRipple = false;
  bool _isSendingComment = false;
  int _localRipplesCount = 0;
  int _localBoatsCount = 0;
  String? _boatsErrorMessage;
  bool _hasInteraction = false;
  bool _hasRippled = false;
  late final InteractionDataSource _interactionService;
  final TextEditingController _commentController = TextEditingController();
  final FocusNode _commentFocusNode = FocusNode();
  late final RoomSubscriptionClient _wsManager;

  // WebSocket 监听器引用，用于精准移除
  late void Function(Map<String, dynamic>) _rippleListener;
  late void Function(Map<String, dynamic>) _boatListener;
  late void Function(Map<String, dynamic>) _rippleDeletedListener;
  late void Function(Map<String, dynamic>) _boatDeletedListener;
  late void Function(Map<String, dynamic>) _stoneDeletedListener;
  late void Function(Map<String, dynamic>) _reconnectedListener;

  // 涟漪缩放动画
  late AnimationController _heartAnimationController;
  late Animation<double> _heartScaleAnimation;

  String _resolveMessage(
    Object error, {
    required String fallback,
  }) {
    final message = error.toString().trim();
    if (message.isEmpty) {
      return fallback;
    }
    return message;
  }

  int? _extractExplicitPaginationTotal(Map<String, dynamic> payload) {
    int? parseTotal(dynamic candidate) {
      if (candidate is! Map) return null;
      final pagination = candidate['pagination'] ?? candidate['meta'];
      if (pagination is! Map) return null;
      final total = pagination['total'] ??
          pagination['count'] ??
          pagination['total_count'];
      if (total is int) return total;
      if (total is num) return total.toInt();
      if (total is String) return int.tryParse(total.trim());
      return null;
    }

    return parseTotal(payload) ?? parseTotal(payload['data']);
  }

  /// 从石头的 moodType 或 sentimentScore 推断情绪类型
  MoodType get _stoneMood =>
      MoodColors.resolve(widget.stone.moodType, widget.stone.sentimentScore) ??
      MoodType.neutral;

  bool _isAiBoat(Map<String, dynamic> boat) => boat['is_ai_reply'] == true;

  String _boatDisplayName(Map<String, dynamic> boat) {
    if (_isAiBoat(boat)) {
      return '湖神';
    }
    return boat['author']?['nickname']?.toString() ??
        boat['sender_name']?.toString() ??
        '匿名旅人';
  }

  @override
  void initState() {
    super.initState();
    _localRipplesCount = widget.stone.rippleCount;
    _localBoatsCount = widget.stone.boatCount;
    _hasRippled = widget.stone.hasRippled;
    _interactionService = widget.interactionService ?? sl<InteractionService>();
    _wsManager = widget.wsClient ?? WebSocketManager();
    _loadBoats();
    _setupWebSocketListener();

    _heartAnimationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
    _heartScaleAnimation = Tween<double>(begin: 1.0, end: 1.24).animate(
      CurvedAnimation(
        parent: _heartAnimationController,
        curve: Curves.easeOutBack,
      ),
    );
  }

  void _handlePop() {
    if (_hasInteraction) {
      Navigator.of(context).pop({
        'updated': true,
        'rippleCount': _localRipplesCount,
        'boatCount': _localBoatsCount,
        'deleted': false,
      });
    } else {
      Navigator.of(context).pop();
    }
  }

  /// 注册 WebSocket 监听器，加入石头专属房间接收实时事件
  void _setupWebSocketListener() {
    unawaited(_wsManager.connect());
    _wsManager.joinRoom('stone:${widget.stone.stoneId}');

    _rippleListener = (data) {
      if (extractStoneEntityId(data) == widget.stone.stoneId && mounted) {
        final serverCount = extractRippleCount(data);
        if (serverCount is int) {
          setState(() {
            _localRipplesCount = serverCount;
          });
        }
      }
    };

    _rippleDeletedListener = (data) {
      if (extractStoneEntityId(data) == widget.stone.stoneId && mounted) {
        final serverCount = extractRippleCount(data);
        if (serverCount is int) {
          setState(() {
            _localRipplesCount = serverCount;
          });
        }
      }
    };

    _boatListener = (data) {
      if (extractStoneEntityId(data) == widget.stone.stoneId && mounted) {
        final serverCount = extractBoatCount(data);
        if (serverCount is int) {
          setState(() {
            _localBoatsCount = serverCount;
          });
        }
        unawaited(_loadBoats(showLoading: false));
      }
    };

    _boatDeletedListener = (data) {
      if (extractStoneEntityId(data) == widget.stone.stoneId && mounted) {
        final deletedBoatId = extractBoatEntityId(data);
        final serverCount = extractBoatCount(data);
        setState(() {
          if (serverCount is int) {
            _localBoatsCount = serverCount;
          }
          if (deletedBoatId != null) {
            _removeBoatById(deletedBoatId);
          }
        });
        if (serverCount is! int) {
          unawaited(_loadBoats(showLoading: false));
        }
      }
    };

    _stoneDeletedListener = (data) {
      if (extractStoneEntityId(data) == widget.stone.stoneId && mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && Navigator.canPop(context)) {
            Navigator.of(context)
                .pop({'deleted': true, 'stone_id': widget.stone.stoneId});
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('这颗石头已被删除'),
              ),
            );
          }
        });
      }
    };

    _wsManager.on('ripple_update', _rippleListener);
    _wsManager.on('ripple_deleted', _rippleDeletedListener);
    _wsManager.on('boat_update', _boatListener);
    _wsManager.on('boat_deleted', _boatDeletedListener);
    _wsManager.on('stone_deleted', _stoneDeletedListener);

    _reconnectedListener = (data) {
      if (mounted) {
        _wsManager.joinRoom('stone:${widget.stone.stoneId}');
        unawaited(_loadBoats(showLoading: false));
      }
    };
    _wsManager.on('reconnected', _reconnectedListener);
  }

  void _rebuildBoatIndex() {
    _boatIndexById.clear();
    for (var i = 0; i < _boats.length; i++) {
      final normalized = normalizePayloadContract(_boats[i]);
      _boats[i] = normalized;
      final boatId = extractBoatEntityId(normalized);
      if (boatId == null) continue;
      _boatIndexById[boatId] = i;
    }
  }

  bool _removeBoatById(String boatId) {
    final index = _boatIndexById[boatId];
    if (index == null) return false;
    _boats.removeAt(index);
    _rebuildBoatIndex();
    return true;
  }

  /// 离开石头房间并移除所有 WebSocket 监听器
  void _removeWebSocketListener() {
    _wsManager.leaveRoom('stone:${widget.stone.stoneId}');
    _wsManager.off('ripple_update', _rippleListener);
    _wsManager.off('ripple_deleted', _rippleDeletedListener);
    _wsManager.off('boat_update', _boatListener);
    _wsManager.off('boat_deleted', _boatDeletedListener);
    _wsManager.off('stone_deleted', _stoneDeletedListener);
    _wsManager.off('reconnected', _reconnectedListener);
  }

  @override
  void dispose() {
    _removeWebSocketListener();
    _commentController.dispose();
    _commentFocusNode.dispose();
    _heartAnimationController.dispose();
    super.dispose();
  }

  /// 加载纸船列表，只接受服务端显式返回的总数
  Future<void> _loadBoats({bool showLoading = true}) async {
    if (mounted) {
      setState(() {
        if (showLoading) {
          _isLoading = true;
        }
        _boatsErrorMessage = null;
      });
    }

    try {
      final result = await _interactionService.getBoats(
        widget.stone.stoneId,
        page: 1,
        pageSize: 100,
      );

      if (result['success'] != true) {
        throw StateError(result['message']?.toString() ?? '加载纸船失败');
      }

      final normalizedBoats = extractNormalizedList(
        result,
        itemNormalizer: normalizeBoatPayload,
        listKeys: const ['boats'],
      );
      final resolvedBoatCount =
          extractBoatCount(result) ?? _extractExplicitPaginationTotal(result);
      if (!mounted) return;
      setState(() {
        _boats
          ..clear()
          ..addAll(normalizedBoats);
        _rebuildBoatIndex();
        if (resolvedBoatCount != null) {
          _localBoatsCount = resolvedBoatCount;
        }
        _boatsErrorMessage = null;
        _isLoading = false;
      });
    } catch (error, stackTrace) {
      reportAppError(error, stackTrace, 'loading boats for stone detail');
      if (!mounted) return;
      setState(() {
        _boatsErrorMessage = _resolveMessage(
          error,
          fallback: '加载纸船失败，请重试',
        );
        _isLoading = false;
      });
    }
  }

  /// 发送涟漪（共鸣）
  Future<void> _sendRipple() async {
    if (_isSendingRipple || _hasRippled) return;

    setState(() => _isSendingRipple = true);

    HapticFeedback.lightImpact();
    _heartAnimationController.forward().then((_) {
      _heartAnimationController.reverse();
    });

    try {
      final result =
          await _interactionService.createRipple(widget.stone.stoneId);

      if (result['success'] == true && mounted) {
        final payload = result['data'] is Map<String, dynamic>
            ? result['data'] as Map<String, dynamic>
            : null;
        final alreadyRippled = result['already_rippled'] == true ||
            payload?['already_rippled'] == true;
        final resolvedRippleCount = extractRippleCount(result) ??
            (payload != null ? extractRippleCount(payload) : null);
        setState(() {
          _hasInteraction = true;
          _hasRippled = true;
          if (resolvedRippleCount != null) {
            _localRipplesCount = resolvedRippleCount;
          }
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.waves_rounded, color: Colors.white, size: 18),
                const SizedBox(width: 8),
                Text(alreadyRippled ? '你已经点过这道涟漪了' : '你的共鸣已传递'),
              ],
            ),
            backgroundColor: AppTheme.primaryColor,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 1),
          ),
        );
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(result['message']?.toString() ?? '发送涟漪失败'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (error, stackTrace) {
      reportAppError(error, stackTrace, 'sending ripple from stone detail');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '发送涟漪失败: ${_resolveMessage(error, fallback: '请稍后重试')}',
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSendingRipple = false);
      }
    }
  }

  /// 发送纸船（匿名回应），仅以服务端确认结果为准
  Future<void> _sendComment() async {
    final content = _commentController.text.trim();
    if (content.isEmpty || _isSendingComment) return;

    final contentToSend = content;
    setState(() {
      _isSendingComment = true;
    });
    HapticFeedback.mediumImpact();

    try {
      final result = await _interactionService.createBoat(
        stoneId: widget.stone.stoneId,
        content: contentToSend,
      );

      if (result['success'] == true) {
        final payload = result['data'] is Map<String, dynamic>
            ? result['data'] as Map<String, dynamic>
            : null;
        final resolvedBoatCount =
            payload == null ? null : extractBoatCount(payload);

        if (!mounted) return;
        setState(() {
          _hasInteraction = true;
          if (resolvedBoatCount != null) {
            _localBoatsCount = resolvedBoatCount;
          }
        });
        _commentController.clear();
        FocusScope.of(context).unfocus();
        await _loadBoats(showLoading: false);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Row(
              children: [
                Icon(Icons.sailing_outlined, color: Colors.white, size: 18),
                SizedBox(width: 8),
                Text('纸船已随波漂出'),
              ],
            ),
            backgroundColor: AppTheme.primaryColor,
            behavior: SnackBarBehavior.floating,
            duration: Duration(seconds: 2),
          ),
        );
        return;
      }

      if (mounted) {
        ScaffoldMessenger.of(context).clearSnackBars();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(result['message']?.toString() ?? '纸船发送失败，请重试'),
            backgroundColor: AppTheme.errorColor,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (error, stackTrace) {
      reportAppError(error, stackTrace, 'sending boat from stone detail');
      if (mounted) {
        ScaffoldMessenger.of(context).clearSnackBars();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _resolveMessage(error, fallback: '纸船发送失败，请稍后重试'),
            ),
            backgroundColor: AppTheme.errorColor,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSendingComment = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    final moodConfig = MoodColors.getConfig(_stoneMood);
    final topInset =
        MediaQuery.of(context).padding.top + kLakeTopDockHeight + 12;
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _handlePop();
      },
      child: Scaffold(
        extendBodyBehindAppBar: true,
        backgroundColor: Colors.transparent,
        appBar: LakeTopDock(
          title: '石头详情',
          leading: LakeDockActionButton(
            tooltip: '返回',
            icon: Icons.arrow_back_ios_new_rounded,
            onPressed: _handlePop,
          ),
          actions: [
            LakeDockActionButton(
              icon: Icons.flag_outlined,
              tooltip: '举报',
              onPressed: _showReportDialog,
            ),
          ],
        ),
        body: Stack(
          children: [
            const Positioned.fill(
              child: WaterBackground(showHorizon: false),
            ),
            RefreshIndicator(
              onRefresh: () => _loadBoats(showLoading: false),
              color: accent,
              displacement: topInset + 16,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(
                  20,
                  topInset + 6,
                  20,
                  bottomInset + 100,
                ),
                children: [
                  _buildOpenStoneBody(context, isDark, brightness, moodConfig),
                  const SizedBox(height: 22),
                  _buildWaterHairline(isDark),
                  const SizedBox(height: 18),
                  _buildBoatsHeader(context, isDark),
                  if (_boatsErrorMessage != null) ...[
                    const SizedBox(height: 12),
                    _buildBoatErrorBanner(context, isDark),
                  ],
                  const SizedBox(height: 8),
                  if (_isLoading)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 48),
                      child: Center(
                        child: CircularProgressIndicator(
                          color: accent,
                          strokeWidth: 2.4,
                        ),
                      ),
                    )
                  else if (_boats.isEmpty)
                    _boatsErrorMessage != null
                        ? _buildBoatLoadFailureState(context, isDark)
                        : _buildEmptyBoatsState(context)
                  else
                    ...List<Widget>.generate(_boats.length, (int index) {
                      return Column(
                        children: [
                          _buildOpenBoatRow(
                            context,
                            isDark,
                            brightness,
                            _boats[index],
                          ),
                          if (index < _boats.length - 1)
                            _buildWaterHairline(isDark),
                        ],
                      );
                    }),
                ],
              ),
            ),
            Positioned(
              left: 14,
              right: 14,
              bottom: bottomInset + 10,
              child: _buildFloatingGlassComposer(context, isDark),
            ),
          ],
        ),
      ),
    );
  }

  /// 无卡片开放水面石头正文区
  Widget _buildOpenStoneBody(
    BuildContext context,
    bool isDark,
    Brightness brightness,
    MoodColorConfig moodConfig,
  ) {
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final moodAccent = moodConfig.adaptiveAccentColor(brightness);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 作者与情绪信息行
        Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: accent.withValues(alpha: isDark ? 0.16 : 0.12),
                border: Border.all(
                  color: accent.withValues(alpha: isDark ? 0.28 : 0.20),
                ),
              ),
              child: Icon(
                Icons.water_drop_outlined,
                size: 19,
                color: accent,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.stone.authorNickname ?? '匿名旅人',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: titleColor,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _formatTime(widget.stone.createdAt),
                    style: TextStyle(
                      fontSize: 12,
                      color: subtitleColor,
                    ),
                  ),
                ],
              ),
            ),
            if (widget.stone.moodType != null)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                decoration: BoxDecoration(
                  color: moodConfig.adaptiveTintColor(brightness),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: moodAccent.withValues(alpha: 0.28),
                    width: 0.8,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(moodConfig.icon, size: 14, color: moodAccent),
                    const SizedBox(width: 5),
                    Text(
                      moodConfig.name,
                      style: TextStyle(
                        fontSize: 12,
                        color: moodAccent,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 20),

        // 石头正文直接呼吸在水面上
        Text(
          widget.stone.content,
          style: TextStyle(
            fontSize: 18,
            height: 1.72,
            letterSpacing: 0.25,
            color: titleColor,
          ),
        ),

        // AI 标签
        if (widget.stone.aiTags != null && widget.stone.aiTags!.isNotEmpty) ...[
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: widget.stone.aiTags!.map((tag) {
              return Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF16253D).withValues(alpha: 0.56)
                      : Colors.white.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: isDark
                        ? const Color(0xFFBFDBFE).withValues(alpha: 0.14)
                        : Colors.white.withValues(alpha: 0.72),
                    width: 0.8,
                  ),
                ),
                child: Text(
                  '#$tag',
                  style: TextStyle(
                    fontSize: 12,
                    color: subtitleColor,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              );
            }).toList(),
          ),
        ],
        const SizedBox(height: 22),

        // 涟漪与纸船液态玻璃快捷操作胶囊
        Row(
          children: [
            _buildGlassActionPill(
              context: context,
              isDark: isDark,
              icon: Icons.waves_rounded,
              label: '涟漪',
              count: _localRipplesCount,
              active: _hasRippled,
              isLoading: _isSendingRipple,
              onTap: _hasRippled ? null : _sendRipple,
              animation: _heartScaleAnimation,
            ),
            const SizedBox(width: 12),
            _buildGlassActionPill(
              context: context,
              isDark: isDark,
              icon: Icons.sailing_outlined,
              label: '纸船',
              count: _localBoatsCount,
              active: false,
              onTap: () => _commentFocusNode.requestFocus(),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildGlassActionPill({
    required BuildContext context,
    required bool isDark,
    required IconData icon,
    required String label,
    required int count,
    required bool active,
    required VoidCallback? onTap,
    bool isLoading = false,
    Animation<double>? animation,
  }) {
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final fgColor = active
        ? (isDark ? const Color(0xFF0A192F) : Colors.white)
        : titleColor;

    final Widget pill = ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: active ? 0 : 16, sigmaY: active ? 0 : 16),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(22),
            child: Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: active
                    ? accent
                    : (isDark
                        ? const Color(0xFF16253D).withValues(alpha: 0.56)
                        : Colors.white.withValues(alpha: 0.45)),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: active
                      ? accent
                      : (isDark
                          ? const Color(0xFFBFDBFE).withValues(alpha: 0.14)
                          : Colors.white.withValues(alpha: 0.72)),
                  width: 1,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isLoading)
                    SizedBox(
                      width: 17,
                      height: 17,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: active ? fgColor : accent,
                      ),
                    )
                  else
                    Icon(
                      icon,
                      size: 18,
                      color: active ? fgColor : accent,
                    ),
                  const SizedBox(width: 7),
                  Text(
                    '$label $count',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: fgColor,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    if (animation != null) {
      return AnimatedBuilder(
        animation: animation,
        builder: (context, child) {
          return Transform.scale(scale: animation.value, child: child);
        },
        child: pill,
      );
    }

    return pill;
  }

  Widget _buildBoatsHeader(BuildContext context, bool isDark) {
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);

    return Row(
      children: [
        Icon(Icons.sailing_outlined, size: 19, color: accent),
        const SizedBox(width: 8),
        Text(
          '纸船回应',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: titleColor,
            letterSpacing: 0.3,
          ),
        ),
        const SizedBox(width: 8),
        Text(
          '$_localBoatsCount',
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: subtitleColor,
          ),
        ),
      ],
    );
  }

  Widget _buildBoatErrorBanner(BuildContext context, bool isDark) {
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF16253D).withValues(alpha: 0.62)
                : Colors.white.withValues(alpha: 0.56),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: AppTheme.warningColor.withValues(alpha: 0.45),
              width: 1,
            ),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.info_outline_rounded,
                color: AppTheme.warningColor,
                size: 19,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _boatsErrorMessage!,
                  style: TextStyle(color: titleColor, fontSize: 13),
                ),
              ),
              TextButton(
                onPressed:
                    _isLoading ? null : () => _loadBoats(showLoading: false),
                style: TextButton.styleFrom(foregroundColor: accent),
                child: const Text('重试'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBoatLoadFailureState(BuildContext context, bool isDark) {
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 16),
      child: Column(
        children: [
          Icon(
            Icons.cloud_off_rounded,
            size: 42,
            color: subtitleColor.withValues(alpha: 0.7),
          ),
          const SizedBox(height: 12),
          Text(
            _boatsErrorMessage ?? '加载纸船失败',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14.5,
              color: titleColor,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: _isLoading ? null : () => _loadBoats(),
            style: FilledButton.styleFrom(
              backgroundColor: accent,
              foregroundColor:
                  isDark ? const Color(0xFF0A192F) : Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22),
              ),
            ),
            child: const Text('重新加载'),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyBoatsState(BuildContext context) {
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 44),
      child: Column(
        children: [
          Icon(
            Icons.sailing_outlined,
            size: 42,
            color: subtitleColor.withValues(alpha: 0.48),
          ),
          const SizedBox(height: 12),
          Text(
            '还没有纸船漂来',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: subtitleColor,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '写一句温和的回应，让它随波漂给 TA',
            style: TextStyle(
              fontSize: 13,
              color: subtitleColor.withValues(alpha: 0.76),
            ),
          ),
        ],
      ),
    );
  }

  /// 开放水面纸船回应行（无嵌套卡片）
  Widget _buildOpenBoatRow(
    BuildContext context,
    bool isDark,
    Brightness brightness,
    Map<String, dynamic> boat,
  ) {
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final isAi = _isAiBoat(boat);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            margin: const EdgeInsets.only(top: 1),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: accent.withValues(alpha: isDark ? 0.16 : 0.12),
              border: Border.all(
                color: accent.withValues(alpha: isDark ? 0.28 : 0.20),
                width: 0.8,
              ),
            ),
            child: Icon(
              isAi ? Icons.auto_awesome_rounded : Icons.sailing_outlined,
              size: 16,
              color: accent,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      _boatDisplayName(boat),
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                        color: titleColor,
                      ),
                    ),
                    if (isAi) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: isDark ? 0.18 : 0.11),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '湖神回应',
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
                      _formatTime(
                        DateTime.tryParse(boat['created_at']?.toString() ?? '') ??
                            DateTime.now(),
                      ),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: subtitleColor.withValues(alpha: 0.82),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  boat['content']?.toString() ?? '',
                  style: TextStyle(
                    fontSize: 15,
                    height: 1.62,
                    color: titleColor.withValues(alpha: 0.94),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 悬浮液态玻璃底部纸船输入栏（44x44 触控热区）
  Widget _buildFloatingGlassComposer(BuildContext context, bool isDark) {
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);

    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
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
                  controller: _commentController,
                  focusNode: _commentFocusNode,
                  enabled: !_isSendingComment,
                  minLines: 1,
                  maxLines: 4,
                  maxLength: 200,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _sendComment(),
                  style: TextStyle(
                    color: titleColor,
                    fontSize: 15,
                    height: 1.4,
                  ),
                  decoration: InputDecoration(
                    hintText: '折一只纸船漂给 TA...',
                    hintStyle: TextStyle(
                      color: subtitleColor.withValues(alpha: 0.8),
                      fontSize: 14.5,
                    ),
                    counterText: '',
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
                  onTap: _isSendingComment ? null : _sendComment,
                  customBorder: const CircleBorder(),
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: accent,
                    ),
                    child: Center(
                      child: _isSendingComment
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
                              Icons.sailing_outlined,
                              size: 20,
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
      height: 0.8,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Colors.transparent,
            (isDark ? const Color(0xFFBFDBFE) : AppTheme.primaryColor)
                .withValues(alpha: isDark ? 0.16 : 0.13),
            Colors.transparent,
          ],
        ),
      ),
    );
  }

  /// 将时间格式化为相对时间
  String _formatTime(DateTime time) {
    final now = DateTime.now();
    final diff = now.difference(time);

    if (diff.inMinutes < 1) {
      return '刚刚';
    } else if (diff.inHours < 1) {
      return '${diff.inMinutes}分钟前';
    } else if (diff.inDays < 1) {
      return '${diff.inHours}小时前';
    } else if (diff.inDays < 7) {
      return '${diff.inDays}天前';
    } else {
      return '${time.month}月${time.day}日';
    }
  }

  /// 弹出举报对话框
  void _showReportDialog() async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => ReportDialog(
        targetType: 'stone',
        targetId: widget.stone.stoneId,
      ),
    );

    if (result == true && mounted) {
      // 举报成功的提示已在 ReportDialog 中展示
    }
  }
}
