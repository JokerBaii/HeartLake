// 灯火守护页面（原 VIP）
//
// 澄澈湖蓝开放水域画布 + 克制灯火金点缀，展示灯火状态、权益清单与点亮说明。


import 'package:flutter/material.dart';

import '../../utils/app_error.dart';
import '../../data/datasources/vip_service.dart';
import '../../di/service_locator.dart';
import '../../utils/app_theme.dart';
import '../widgets/lake_icon_badge.dart';
import '../widgets/lake_top_dock.dart';
import '../widgets/water_background.dart';
import '../providers/theme_provider.dart';

/// 灯火计划页面（原 VIP）
///
/// 展示灯火计划的权益介绍和订阅状态：
/// - 当前点亮状态与剩余时长
/// - 灯火权益明细
/// - 自动点亮机制说明
class VIPScreen extends StatefulWidget {
  const VIPScreen({super.key});

  @override
  State<VIPScreen> createState() => _VIPScreenState();
}

class _VIPScreenState extends State<VIPScreen>
    with SingleTickerProviderStateMixin {
  final _vipService = sl<VIPService>();

  bool _isLoading = true;
  bool _hasConfirmedStatus = false;
  bool _hasLight = false;
  int _daysLeft = 0;
  String? _statusErrorMessage;
  bool _privilegesLoading = true;
  String? _privilegesErrorMessage;
  List<_PrivilegeItem> _privileges = [];
  late AnimationController _animController;

  bool get _isLightActive => _hasConfirmedStatus && _hasLight;

  bool get _isPermanentLight => _isLightActive && _daysLeft <= 0;

  static final Map<String, IconData> _iconMap = {
    'water_drop': Icons.water_drop_rounded,
    'psychology': Icons.psychology_outlined,
    'local_fire_department': Icons.local_fire_department_rounded,
    'people': Icons.people_outline_rounded,
    'auto_awesome': Icons.auto_awesome_rounded,
    'favorite': Icons.favorite_outline_rounded,
    'star': Icons.workspace_premium_rounded,
    'shield': Icons.shield_outlined,
    'spa': Icons.spa_outlined,
    'lightbulb': Icons.lightbulb_outline_rounded,
    'emoji_emotions': Icons.auto_awesome_outlined,
    'health_and_safety': Icons.health_and_safety_outlined,
    'volunteer_activism': Icons.volunteer_activism_outlined,
    'diversity_3': Icons.diversity_3_rounded,
    'self_improvement': Icons.self_improvement_rounded,
  };

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat(reverse: true);
    _loadLightData();
    _loadPrivileges();
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  _PrivilegeItem _parsePrivilegeItem(dynamic raw) {
    if (raw is! Map) {
      throw const FormatException('灯火权益项格式错误');
    }

    final item = Map<String, dynamic>.from(raw.cast<String, dynamic>());
    final title = item['title']?.toString().trim() ?? '';
    final desc = item['desc']?.toString().trim() ?? '';
    if (title.isEmpty || desc.isEmpty) {
      throw const FormatException('灯火权益项缺少标题或描述');
    }

    final iconName = item['icon']?.toString() ?? 'star';
    final colorValue = item['color'];
    final resolvedColor = colorValue is int
        ? Color(colorValue)
        : colorValue is num
            ? Color(colorValue.toInt())
            : AppTheme.vipGold;

    return _PrivilegeItem(
      _iconMap[iconName] ?? Icons.workspace_premium_rounded,
      title,
      desc,
      resolvedColor,
    );
  }

  Future<void> _loadLightData() async {
    setState(() {
      _isLoading = true;
      _statusErrorMessage = null;
    });
    try {
      final status = await _vipService.getVIPStatus();
      if (status['success'] != true) {
        throw StateError(status['message']?.toString() ?? '加载灯火状态失败');
      }

      final payload = status['data'];
      if (payload is! Map<String, dynamic>) {
        throw const FormatException('灯火状态响应格式错误');
      }

      final isVip = payload['is_vip'];
      if (isVip is! bool) {
        throw const FormatException('灯火状态缺少 is_vip');
      }

      final daysLeftRaw = payload['days_left'];
      if (daysLeftRaw != null && daysLeftRaw is! num) {
        throw const FormatException('灯火状态中的 days_left 非数字');
      }

      if (!mounted) return;
      setState(() {
        _hasConfirmedStatus = true;
        _hasLight = isVip;
        _daysLeft = (daysLeftRaw as num?)?.toInt() ?? 0;
        _statusErrorMessage = null;
        _isLoading = false;
      });
    } catch (error, stackTrace) {
      reportAppError(error, stackTrace, 'loading vip status');
      if (!mounted) return;
      setState(() {
        _statusErrorMessage = '暂时未能获取灯火信息，请稍后重试';
        _isLoading = false;
      });
    }
  }

  Future<void> _loadPrivileges() async {
    setState(() {
      _privilegesLoading = true;
      _privilegesErrorMessage = null;
    });
    try {
      final result = await _vipService.getPrivileges();
      if (result['success'] != true) {
        throw StateError(result['message']?.toString() ?? '加载灯火权益失败');
      }

      final payload = result['data'];
      if (payload is! Map<String, dynamic>) {
        throw const FormatException('灯火权益响应格式错误');
      }

      final items = payload['privileges'];
      if (items is! List) {
        throw const FormatException('灯火权益响应缺少 privileges');
      }

      final privileges = items.map(_parsePrivilegeItem).toList();
      if (!mounted) return;
      setState(() {
        _privileges = privileges;
        _privilegesErrorMessage = null;
        _privilegesLoading = false;
      });
    } catch (error, stackTrace) {
      reportAppError(error, stackTrace, 'loading vip privileges');
      if (!mounted) return;
      setState(() {
        _privilegesErrorMessage = '暂时未能加载灯火权益，请稍后重试';
        _privilegesLoading = false;
      });
    }
  }

  Future<void> _refreshAll() async {
    await Future.wait([_loadLightData(), _loadPrivileges()]);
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

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final topPad = MediaQuery.of(context).padding.top + kLakeTopDockHeight + 12;
    final bottomPad = MediaQuery.of(context).padding.bottom + 32;
    final accent = _accentColor(isDark);

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: LakeTopDock(
        title: '灯火守护',
        showBack: true,
        actions: [
          LakeDockActionButton(
            icon: Icons.refresh_rounded,
            tooltip: '刷新灯火状态',
            onPressed: _refreshAll,
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned.fill(
            child: WaterBackground(showHorizon: true, scene: LakeBackdropStyle.xinghe),
          ),
          if (_isLoading)
            Center(
              child: CircularProgressIndicator(
                color: _isLightActive ? AppTheme.vipGold : accent,
                strokeWidth: 2.2,
              ),
            )
          else if (!_hasConfirmedStatus)
            _buildStatusFailureState(topPad, bottomPad)
          else
            RefreshIndicator(
              onRefresh: _refreshAll,
              edgeOffset: topPad,
              color: _isLightActive ? AppTheme.vipGold : accent,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                padding: EdgeInsets.fromLTRB(20, topPad, 20, bottomPad),
                children: [
                  if (_statusErrorMessage != null) ...[
                    _buildMessageBanner(
                      isDark: isDark,
                      icon: Icons.error_outline_rounded,
                      color: AppTheme.warningColor,
                      message: _statusErrorMessage!,
                      onRetry: _loadLightData,
                    ),
                    const SizedBox(height: 14),
                  ],
                  _buildOpenWaterHero(isDark),
                  const SizedBox(height: 16),
                  _buildStatusGlassStrip(isDark),
                  const SizedBox(height: 20),
                  _buildPrivilegesSection(isDark),
                  const SizedBox(height: 20),
                  _buildGuideSection(isDark),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildStatusFailureState(double topPad, double bottomPad) {
    final titleColor = AppTheme.adaptiveTitleColor(context);
    return Center(
      child: Padding(
        padding: EdgeInsets.fromLTRB(28, topPad, 28, bottomPad),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.workspace_premium_rounded,
              color: AppTheme.vipGold,
              size: 38,
            ),
            const SizedBox(height: 12),
            Text(
              _statusErrorMessage ?? '加载灯火状态失败',
              textAlign: TextAlign.center,
              style: TextStyle(color: titleColor, fontSize: 14.5),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _refreshAll,
              child: const Text('重试'),
            ),
          ],
        ),
      ),
    );
  }

  /// 开放水域主视觉：克制灯火金点缀，无厚重金色盒子、无同心描边环
  Widget _buildOpenWaterHero(bool isDark) {
    final accent = _accentColor(isDark);
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final statusAccent = _isLightActive ? AppTheme.vipGold : accent;

    return AnimatedBuilder(
      animation: _animController,
      builder: (context, _) {
        final glowAlpha = _isLightActive
            ? (isDark ? 0.24 : 0.20) + (_animController.value * 0.10)
            : (isDark ? 0.18 : 0.14) + (_animController.value * 0.06);

        return Container(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
          decoration: BoxDecoration(
            color: AppTheme.adaptiveCardColor(context),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: _isLightActive
                  ? AppTheme.vipGold.withValues(alpha: isDark ? 0.34 : 0.42)
                  : AppTheme.adaptiveBorderColor(context),
              width: 0.9,
            ),
          ),
          child: Column(
            children: [
              Container(
                width: 78,
                height: 78,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      statusAccent.withValues(alpha: glowAlpha),
                      statusAccent.withValues(alpha: 0.02),
                    ],
                  ),
                ),
                child: Icon(
                  _isLightActive
                      ? Icons.workspace_premium_rounded
                      : Icons.lightbulb_outline_rounded,
                  size: 38,
                  color: statusAccent,
                ),
              ),
              const SizedBox(height: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                decoration: BoxDecoration(
                  color: statusAccent.withValues(alpha: isDark ? 0.18 : 0.12),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: statusAccent.withValues(alpha: isDark ? 0.36 : 0.28),
                    width: 0.85,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _isLightActive
                          ? Icons.wb_incandescent_rounded
                          : Icons.nights_stay_outlined,
                      size: 14,
                      color: statusAccent,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      _isLightActive ? '灯火点亮中' : '灯火待点亮',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: statusAccent,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Text(
                _isLightActive ? '灯已点亮' : '灯未点亮',
                style: TextStyle(
                  color: titleColor,
                  fontSize: 25,
                  fontWeight: FontWeight.w800,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _isLightActive
                    ? '你正处于灯火守护中，全部关怀权益已为你敞开。'
                    : '当系统感知到你需要陪伴时，会自动为你免费点亮灯火。',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: subtitleColor,
                  fontSize: 13,
                  height: 1.5,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// 单行柔和玻璃指标条（替代多张状态卡）
  Widget _buildStatusGlassStrip(bool isDark) {
    final accent = _accentColor(isDark);
    final highlightColor = _isLightActive ? AppTheme.vipGold : accent;

    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: Container(
          padding: const EdgeInsets.symmetric(vertical: 15),
          decoration: BoxDecoration(
            color: _glassFill(isDark),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: _isLightActive
                  ? AppTheme.vipGold.withValues(alpha: isDark ? 0.28 : 0.34)
                  : _glassBorder(isDark),
              width: 0.9,
            ),
          ),
          child: Row(
            children: [
              _buildMetricColumn(
                label: '守护状态',
                value: _isLightActive ? '守护中' : '未激活',
                valueColor: highlightColor,
              ),
              _buildVerticalHairline(isDark),
              _buildMetricColumn(
                label: '剩余时长',
                value: _isLightActive
                    ? (_isPermanentLight ? '长期点亮' : '$_daysLeft 天')
                    : '—',
                valueColor: AppTheme.adaptiveTitleColor(context),
              ),
              _buildVerticalHairline(isDark),
              _buildMetricColumn(
                label: '权益状态',
                value: _isLightActive ? '已解锁' : '待解锁',
                valueColor: highlightColor,
              ),
            ],
          ),
        ),
    );
  }

  Widget _buildMetricColumn({
    required String label,
    required String value,
    required Color valueColor,
  }) {
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    return Expanded(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: valueColor,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              color: subtitleColor,
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  /// 灯火权益宣纸分组
  Widget _buildPrivilegesSection(bool isDark) {
    final accent = _accentColor(isDark);
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final sectionIconColor = _isLightActive ? AppTheme.vipGold : accent;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppTheme.sectionLabelPill(
          context,
          _isLightActive ? '灯火权益 · 全部可用' : '灯火权益 · 点亮解锁',
          icon: Icons.auto_awesome_rounded,
          accentColor: sectionIconColor,
        ),
        if (_privilegesErrorMessage != null) ...[
          _buildMessageBanner(
            isDark: isDark,
            icon: Icons.warning_amber_rounded,
            color: AppTheme.warningColor,
            message: _privilegesErrorMessage!,
            onRetry: _loadPrivileges,
          ),
          const SizedBox(height: 10),
        ],
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          decoration: BoxDecoration(
            color: AppTheme.adaptiveCardColor(context),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: AppTheme.adaptiveBorderColor(context),
              width: 0.85,
            ),
          ),
          child: _privilegesLoading
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                    child: CircularProgressIndicator(
                      color: sectionIconColor,
                      strokeWidth: 2,
                    ),
                  ),
                )
              : _privileges.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 20),
                      child: Center(
                        child: Text(
                          '暂无灯火权益信息',
                          style: TextStyle(
                            color: subtitleColor,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    )
                  : Column(
                      children: _privileges.asMap().entries.map((entry) {
                        final index = entry.key;
                        final item = entry.value;
                        return Column(
                          children: [
                            _buildPrivilegeRow(
                                item, isDark, titleColor, subtitleColor),
                            if (index < _privileges.length - 1)
                              _buildWaterDivider(isDark, verticalMargin: 2),
                          ],
                        );
                      }).toList(),
                    ),
        ),
      ],
    );
  }

  Widget _buildPrivilegeRow(
    _PrivilegeItem item,
    bool isDark,
    Color titleColor,
    Color subtitleColor,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LakeIconBadge(
            icon: item.icon,
            color: _isLightActive ? LakeGlyphColors.amber : LakeGlyphColors.indigo,
            size: 38,
            iconSize: 19,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  style: TextStyle(
                    color: titleColor,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  item.desc,
                  style: TextStyle(
                    color: subtitleColor,
                    fontSize: 12.5,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Icon(
              _isLightActive
                  ? Icons.check_circle_rounded
                  : Icons.lock_outline_rounded,
              size: 18,
              color: _isLightActive
                  ? AppTheme.vipGold
                  : subtitleColor.withValues(alpha: 0.65),
            ),
          ),
        ],
      ),
    );
  }

  /// 点亮机制说明（半透宣纸步骤卡）
  Widget _buildGuideSection(bool isDark) {
    final accent = _accentColor(isDark);
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final stepAccent = _isLightActive ? AppTheme.vipGold : accent;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppTheme.sectionLabelPill(
          context,
          '点亮机制',
          icon: Icons.tips_and_updates_outlined,
          accentColor: stepAccent,
        ),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppTheme.adaptiveCardColor(context),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: AppTheme.adaptiveBorderColor(context),
              width: 0.85,
            ),
          ),
          child: Column(
            children: [
              _stepItem(
                isDark: isDark,
                stepNumber: '1',
                icon: Icons.insights_rounded,
                title: '情绪感知',
                content: '温柔留意你的日常心绪波动。',
                accent: stepAccent,
                titleColor: titleColor,
                subtitleColor: subtitleColor,
              ),
              const SizedBox(height: 14),
              _stepItem(
                isDark: isDark,
                stepNumber: '2',
                icon: Icons.wb_incandescent_outlined,
                title: '自动点亮',
                content: '需要陪伴时自动点亮，无需申请。',
                accent: stepAccent,
                titleColor: titleColor,
                subtitleColor: subtitleColor,
              ),
              const SizedBox(height: 14),
              _stepItem(
                isDark: isDark,
                stepNumber: '3',
                icon: Icons.volunteer_activism_outlined,
                title: '守护生效',
                content: '即刻开启全部灯火关怀权益。',
                accent: stepAccent,
                titleColor: titleColor,
                subtitleColor: subtitleColor,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _stepItem({
    required bool isDark,
    required String stepNumber,
    required IconData icon,
    required String title,
    required String content,
    required Color accent,
    required Color titleColor,
    required Color subtitleColor,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: accent.withValues(alpha: isDark ? 0.18 : 0.12),
          ),
          child: Text(
            stepNumber,
            style: TextStyle(
              color: accent,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 15, color: accent),
                  const SizedBox(width: 6),
                  Text(
                    title,
                    style: TextStyle(
                      color: titleColor,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 3),
              Text(
                content,
                style: TextStyle(
                  color: subtitleColor,
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMessageBanner({
    required bool isDark,
    required IconData icon,
    required Color color,
    required String message,
    required Future<void> Function() onRetry,
  }) {
    final titleColor = AppTheme.adaptiveTitleColor(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.16 : 0.10),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: color.withValues(alpha: isDark ? 0.34 : 0.26),
        ),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: titleColor,
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          TextButton(
            onPressed: () {
              onRetry();
            },
            child: const Text('重试'),
          ),
        ],
      ),
    );
  }
}

class _PrivilegeItem {
  final IconData icon;
  final String title;
  final String desc;
  final Color color;

  _PrivilegeItem(this.icon, this.title, this.desc, this.color);
}
