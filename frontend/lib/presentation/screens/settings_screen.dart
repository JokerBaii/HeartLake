// 设置页面
//
// 集中承载身份可见性、主题画卷、通知、隐私安全、登录设备、更新与退出登录，
// 保持倒影主页轻盈克制，所有分组采用宋画半透宣纸质感。

import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/datasources/account_service.dart';
import '../../di/service_locator.dart';
import '../../utils/app_theme.dart';
import '../providers/theme_provider.dart';
import '../providers/user_provider.dart';
import '../widgets/app_update_tile.dart';
import '../widgets/lake_icon_badge.dart';
import '../widgets/lake_top_dock.dart';
import '../widgets/theme_gallery_sheet.dart';
import '../widgets/water_background.dart';
import 'help_screen.dart';
import 'login_devices_screen.dart';
import 'notification_screen.dart';
import 'privacy_settings_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final AccountService _accountService = sl<AccountService>();
  bool _publicIdentity = false;
  bool _savingIdentity = false;

  @override
  void initState() {
    super.initState();
    _loadIdentityPreference();
  }

  Future<void> _loadIdentityPreference() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final localDefaultAnon = prefs.getBool('publish_default_anonymous');
      if (localDefaultAnon != null && mounted) {
        setState(() => _publicIdentity = !localDefaultAnon);
      }
      final info = await _accountService.getAccountInfo();
      final data = info['data'];
      if (data is Map && data['is_anonymous'] is bool) {
        final serverIsAnon = data['is_anonymous'] as bool;
        await prefs.setBool('publish_default_anonymous', serverIsAnon);
        if (mounted) {
          setState(() => _publicIdentity = !serverIsAnon);
        }
      }
    } catch (_) {}
  }

  Future<void> _togglePublicIdentity(bool value) async {
    if (_savingIdentity) return;
    final previous = _publicIdentity;
    setState(() {
      _publicIdentity = value;
      _savingIdentity = true;
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('publish_default_anonymous', !value);
      await _accountService.updateProfile({'is_anonymous': !value});
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                value ? '已设为公开，全平台可见你的头像与网名' : '已设为匿名，仅好友私聊可见头像与网名',
              ),
            ),
          );
      }
    } catch (_) {
      if (mounted) {
        setState(() => _publicIdentity = previous);
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(content: Text('切换失败，请稍后重试')),
          );
      }
    } finally {
      if (mounted) setState(() => _savingIdentity = false);
    }
  }

  Future<void> _confirmLogout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('退出登录'),
        content: const Text('确定要退出当前账号吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          TextButton(
            style:
                TextButton.styleFrom(foregroundColor: AppTheme.sealVermilion),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('退出'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await context.read<UserProvider>().logout();
      if (!mounted) return;
      context.go('/auth');
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('退出失败，请重试')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = Theme.of(context).colorScheme.primary;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final themeProvider = context.watch<ThemeProvider>();
    final mediaPadding = MediaQuery.of(context).padding;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: const LakeTopDock(title: '设置', showBack: true),
      body: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned.fill(
            child: WaterBackground(
              showHorizon: true,
              scene: LakeBackdropStyle.xuefeng,
            ),
          ),
          ListView(
            physics: const BouncingScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              20,
              mediaPadding.top + kLakeTopDockHeight + 14,
              20,
              mediaPadding.bottom + 36,
            ),
            children: [
              AppTheme.sectionLabelPill(context, '身份与外观'),
              _buildGroup(context, isDark, [
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(
                    children: [
                      _buildIconBadge(
                        _publicIdentity
                            ? Icons.public_rounded
                            : Icons.visibility_off_rounded,
                        _publicIdentity
                            ? LakeGlyphColors.celadon
                            : LakeGlyphColors.indigo,
                        isDark,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '公开头像与网名',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: titleColor,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _publicIdentity
                                  ? '全平台及互动相遇均可见'
                                  : '仅成为好友后可见，互动相遇保持匿名',
                              style: TextStyle(
                                fontSize: 12,
                                color: subtitleColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Switch.adaptive(
                        value: _publicIdentity,
                        activeTrackColor: accent,
                        onChanged:
                            _savingIdentity ? null : _togglePublicIdentity,
                      ),
                    ],
                  ),
                ),
                _buildRow(
                  context,
                  icon: Icons.palette_rounded,
                  iconColor: LakeGlyphColors.violet,
                  title: '主题与画卷',
                  trailingText:
                      '${themeProvider.isDarkMode ? "黑夜" : "白天"} · ${themeProvider.currentThemeLabel}',
                  onTap: () => ThemeGallerySheet.show(context),
                ),
                _buildRow(
                  context,
                  icon: Icons.notifications_rounded,
                  iconColor: LakeGlyphColors.amber,
                  title: '消息通知',
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const NotificationScreen()),
                  ),
                ),
              ]),
              const SizedBox(height: 20),

              AppTheme.sectionLabelPill(context, '隐私与账号'),
              _buildGroup(context, isDark, [
                _buildRow(
                  context,
                  icon: Icons.shield_rounded,
                  iconColor: LakeGlyphColors.jade,
                  title: '隐私与安全',
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const PrivacySettingsScreen()),
                  ),
                ),
                _buildRow(
                  context,
                  icon: Icons.devices_rounded,
                  iconColor: LakeGlyphColors.indigo,
                  title: '登录设备',
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const LoginDevicesScreen()),
                  ),
                ),
              ]),
              const SizedBox(height: 20),

              AppTheme.sectionLabelPill(context, '关于心湖'),
              _buildGroup(context, isDark, [
                if (!kIsWeb && Platform.isAndroid) const AppUpdateTile(),
                _buildRow(
                  context,
                  icon: Icons.help_rounded,
                  iconColor: LakeGlyphColors.slate,
                  title: '帮助与反馈',
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const HelpScreen()),
                  ),
                ),
              ]),
              const SizedBox(height: 22),

              _buildGroup(context, isDark, [
                InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: _confirmLogout,
                  child: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 15),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.logout_rounded,
                          size: 18,
                          color: AppTheme.sealVermilion,
                        ),
                        SizedBox(width: 8),
                        Text(
                          '退出登录',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.sealVermilion,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ]),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildGroup(BuildContext context, bool isDark, List<Widget> children) {
    final dividerColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Theme.of(context).colorScheme.primary.withValues(alpha: 0.10);
    return Container(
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
          for (var i = 0; i < children.length; i++) ...[
            children[i],
            if (i < children.length - 1)
              Divider(
                height: 1,
                thickness: 0.6,
                indent: 58,
                endIndent: 16,
                color: dividerColor,
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildIconBadge(IconData icon, Color color, bool isDark) {
    return LakeIconBadge(
      icon: icon,
      color: color,
      size: 34,
    );
  }

  Widget _buildRow(
    BuildContext context, {
    required IconData icon,
    required Color iconColor,
    required String title,
    String? trailingText,
    required VoidCallback onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            _buildIconBadge(icon, iconColor, isDark),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: titleColor,
                ),
              ),
            ),
            if (trailingText != null && trailingText.isNotEmpty) ...[
              Flexible(
                child: Text(
                  trailingText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, color: subtitleColor),
                ),
              ),
              const SizedBox(width: 4),
            ],
            Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: subtitleColor.withValues(alpha: 0.72),
            ),
          ],
        ),
      ),
    );
  }
}
