// 登录设备管理页面
//
// 展示当前账号的登录会话列表，支持分页加载与移除其他会话。

import 'package:flutter/material.dart';

import '../../data/datasources/account_service.dart';
import '../../di/service_locator.dart';
import '../../utils/app_theme.dart';
import '../../utils/storage_util.dart';
import '../widgets/lake_top_dock.dart';
import '../widgets/water_background.dart';
import '../providers/theme_provider.dart';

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
        title: const Text('移除这次登录？'),
        content: const Text('此登录会话将立即失效，其他会话不受影响。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppTheme.errorColor),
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

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final mediaPadding = MediaQuery.of(context).padding;
    final topClearance = mediaPadding.top + kLakeTopDockHeight + 12;
    final bottomClearance = mediaPadding.bottom + 28;
    final glassFill = isDark
        ? const Color(0xFF16253D).withValues(alpha: 0.56)
        : Colors.white.withValues(alpha: 0.44);
    final glassBorder = isDark
        ? const Color(0xFFBFDBFE).withValues(alpha: 0.14)
        : Colors.white.withValues(alpha: 0.72);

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
            child: WaterBackground(showHorizon: true, scene: LakeBackdropStyle.hantan),
          ),
          RefreshIndicator(
            onRefresh: () => _load(reset: true),
            edgeOffset: mediaPadding.top + kLakeTopDockHeight,
            color: accent,
            backgroundColor: isDark ? AppTheme.nightSurface : Colors.white,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(
                16,
                topClearance,
                16,
                bottomClearance,
              ),
              children: [
                // 轻薄玻璃提示条
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: glassFill,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: glassBorder, width: 1),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.shield_outlined,
                        color: accent,
                        size: 19,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '匿名账号与当前安装绑定。换机或清除数据前，请妥善保存恢复密钥。同一设备可能有多次登录记录。',
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.5,
                            color: subtitleColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                for (final device in _devices) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 13,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: glassFill,
                            border: Border.all(color: glassBorder, width: 1),
                          ),
                          child: Icon(
                            Icons.devices_rounded,
                            color: accent,
                            size: 19,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                device['device_name']?.toString() ?? '心湖客户端',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w500,
                                  color: titleColor,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                device['last_active_at']?.toString() ?? '',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: subtitleColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (device['session_id'] == _current)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: accent.withValues(
                                alpha: isDark ? 0.20 : 0.12,
                              ),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: accent.withValues(alpha: 0.28),
                              ),
                            ),
                            child: Text(
                              '当前登录',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: accent,
                              ),
                            ),
                          )
                        else
                          TextButton(
                            style: TextButton.styleFrom(
                              foregroundColor: AppTheme.errorColor,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                            ),
                            onPressed: _loading || _current == null
                                ? null
                                : () => _remove(device['session_id']),
                            child: const Text('移除'),
                          ),
                      ],
                    ),
                  ),
                  _buildWaterDivider(isDark),
                ],

                const SizedBox(height: 16),
                if (_loading)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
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
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  )
                else if (_devices.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 48),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 60,
                            height: 60,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: glassFill,
                              border: Border.all(color: glassBorder, width: 1),
                            ),
                            child: Icon(
                              Icons.devices_rounded,
                              size: 28,
                              color: accent.withValues(alpha: 0.85),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            '暂无有效登录',
                            style: TextStyle(
                              fontSize: 15,
                              color: subtitleColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
