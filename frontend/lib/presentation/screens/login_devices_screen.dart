// 登录设备管理页面（Apple HIG 宣纸分组 + 友好设备名称与相对时间，彻底清除开发痕迹）

import 'package:flutter/material.dart';

import '../../data/datasources/account_service.dart';
import '../../di/service_locator.dart';
import '../../utils/app_theme.dart';
import '../../utils/storage_util.dart';
import '../providers/theme_provider.dart';
import '../widgets/lake_icon_badge.dart';
import '../widgets/lake_top_dock.dart';
import '../widgets/water_background.dart';

class LoginDevicesScreen extends StatefulWidget {
  const LoginDevicesScreen({super.key});

  @override
  State<LoginDevicesScreen> createState() => _LoginDevicesScreenState();
}

class _LoginDevicesScreenState extends State<LoginDevicesScreen> {
  final _account = sl<AccountService>();
  final _devices = <Map<String, dynamic>>[];
  String? _current;
  bool _loading = false;
  bool _more = true;
  bool _failed = false;
  int _page = 1;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool reset = false}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _failed = false;
      if (reset) {
        _devices.clear();
        _page = 1;
      }
    });
    try {
      _current = await StorageUtil.getSessionId();
      final result = await _account.getDevices(page: _page);
      final items = (result['devices'] as List).cast<Map<String, dynamic>>();
      _devices.addAll(items);
      _more = items.isNotEmpty && _devices.length < result['total'];
      _page++;
    } catch (_) {
      _failed = true;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _remove(String id) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('移除该设备登录？'),
        content: const Text('移除后该设备需要重新进入心湖，当前设备不受影响。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          TextButton(
            style:
                TextButton.styleFrom(foregroundColor: AppTheme.sealVermilion),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('移除'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() => _loading = true);
    try {
      await _account.removeDevice(id);
      if (!mounted) return;
      _loading = false;
      await _load(reset: true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('移除失败，请重试')),
      );
    }
  }

  /// 将后端原始 User-Agent / device_type 清洗为用户友好的设备名称与图标
  ({String label, IconData icon}) _presentDevice(Map<String, dynamic> device) {
    final rawName = (device['device_name'] ?? '').toString().trim();
    final rawType = (device['device_type'] ?? '').toString().trim().toLowerCase();
    final lower = '$rawType $rawName'.toLowerCase();

    if (lower.contains('iphone') || lower.contains('ios')) {
      return (label: 'iPhone · 心湖', icon: Icons.phone_iphone_rounded);
    }
    if (lower.contains('ipad')) {
      return (label: 'iPad · 心湖', icon: Icons.tablet_mac_rounded);
    }
    if (lower.contains('android') ||
        lower.contains('dart/') ||
        lower.contains('flutter') ||
        rawType == 'app') {
      return (label: 'Android 手机', icon: Icons.smartphone_rounded);
    }
    if (lower.contains('mozilla') ||
        lower.contains('chrome') ||
        lower.contains('safari') ||
        rawType == 'web') {
      return (label: '网页端', icon: Icons.language_rounded);
    }
    if (lower.contains('windows') ||
        lower.contains('mac os') ||
        lower.contains('linux') ||
        rawType == 'desktop') {
      return (label: '桌面端', icon: Icons.laptop_mac_rounded);
    }
    // 过滤包含斜杠、括号或英文字母技术标识的原始 UA
    final looksTechnical = rawName.isEmpty ||
        rawName.contains('/') ||
        rawName.contains('(') ||
        rawName.toLowerCase().contains('client') ||
        rawName.toLowerCase().contains('http');
    return (
      label: looksTechnical ? '心湖手机端' : rawName,
      icon: Icons.smartphone_rounded,
    );
  }

  /// 将 ISO / 数据库时间戳格式化为自然中文活跃时间
  String _formatActiveTime(dynamic raw) {
    if (raw == null) return '近期活跃';
    final dt = DateTime.tryParse(raw.toString())?.toLocal();
    if (dt == null) return '近期活跃';
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inMinutes < 2) return '刚刚活跃';
    if (diff.inMinutes < 60) return '${diff.inMinutes} 分钟前活跃';
    if (diff.inHours < 24 && dt.day == now.day) {
      final hh = dt.hour.toString().padLeft(2, '0');
      final mm = dt.minute.toString().padLeft(2, '0');
      return '今天 $hh:$mm';
    }
    if (diff.inDays < 7) return '${diff.inDays} 天前活跃';
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '${dt.month}月${dt.day}日 $hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = Theme.of(context).colorScheme.primary;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final mediaPadding = MediaQuery.of(context).padding;
    final topClearance = mediaPadding.top + kLakeTopDockHeight + 14;
    final bottomClearance = mediaPadding.bottom + 32;
    final dividerColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : accent.withValues(alpha: 0.10);

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: LakeTopDock(
        title: '登录设备',
        showBack: true,
        actions: [
          LakeDockActionButton(
            icon: Icons.refresh_rounded,
            tooltip: '刷新',
            onPressed: () => _load(reset: true),
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned.fill(
            child: WaterBackground(
              showHorizon: true,
              scene: LakeBackdropStyle.hantan,
            ),
          ),
          RefreshIndicator(
            onRefresh: () => _load(reset: true),
            edgeOffset: mediaPadding.top + kLakeTopDockHeight,
            color: accent,
            backgroundColor: isDark ? AppTheme.nightSurface : Colors.white,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              padding: EdgeInsets.fromLTRB(
                20,
                topClearance,
                20,
                bottomClearance,
              ),
              children: [
                if (_devices.isNotEmpty) ...[
                  AppTheme.sectionLabelPill(
                    context,
                    '已登录设备 · ${_devices.length}',
                    icon: Icons.devices_outlined,
                  ),
                  Container(
                    decoration: BoxDecoration(
                      color: AppTheme.adaptiveCardColor(context),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: AppTheme.adaptiveBorderColor(context),
                        width: 0.85,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        for (var i = 0; i < _devices.length; i++) ...[
                          _buildDeviceRow(
                            device: _devices[i],
                            isDark: isDark,
                            accent: accent,
                            titleColor: titleColor,
                            subtitleColor: subtitleColor,
                          ),
                          if (i < _devices.length - 1)
                            Divider(
                              height: 1,
                              thickness: 0.6,
                              indent: 64,
                              endIndent: 16,
                              color: dividerColor,
                            ),
                        ],
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                if (_loading)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 20),
                      child: SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: accent,
                        ),
                      ),
                    ),
                  )
                else if (_failed || _more)
                  Center(
                    child: TextButton(
                      onPressed: _load,
                      child: Text(
                        _failed ? '加载失败，点击重试' : '加载更多',
                        style: TextStyle(
                          color: accent,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  )
                else if (_devices.isEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 42,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.adaptiveCardColor(context),
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                        color: AppTheme.adaptiveBorderColor(context),
                        width: 0.85,
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.smartphone_rounded,
                          size: 32,
                          color: accent.withValues(alpha: 0.78),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          '暂无其他登录设备',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: titleColor,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDeviceRow({
    required Map<String, dynamic> device,
    required bool isDark,
    required Color accent,
    required Color titleColor,
    required Color subtitleColor,
  }) {
    final presented = _presentDevice(device);
    final isCurrent = device['session_id'] == _current;
    final activeText = _formatActiveTime(device['last_active_at']);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      child: Row(
        children: [
          LakeIconBadge(
            icon: presented.icon,
            color: isCurrent ? LakeGlyphColors.celadon : LakeGlyphColors.indigo,
            size: 38,
            iconSize: 20,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  presented.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: titleColor,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  activeText,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: subtitleColor,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (isCurrent)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: isDark ? 0.22 : 0.12),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                '本机',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: accent,
                ),
              ),
            )
          else
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: AppTheme.sealVermilion,
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                minimumSize: const Size(44, 36),
              ),
              onPressed: _loading || _current == null
                  ? null
                  : () => _remove(device['session_id'].toString()),
              child: const Text(
                '移除',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),
        ],
      ),
    );
  }
}
