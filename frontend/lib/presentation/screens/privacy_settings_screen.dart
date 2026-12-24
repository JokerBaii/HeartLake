// 隐私与安全设置页面
//
// 提供隐私开关、数据导出和账号注销等功能。

import 'dart:async';
import 'package:flutter/material.dart';
import '../../data/datasources/account_service.dart';
import '../../data/datasources/auth_service.dart';
import '../../di/service_locator.dart';
import '../../utils/app_theme.dart';
import '../widgets/lake_top_dock.dart';
import '../widgets/water_background.dart';
import 'login_devices_screen.dart';
import '../providers/theme_provider.dart';

/// 隐私与安全设置页面
///
/// 用户可在此管理个人隐私偏好：
/// - 隐私开关：资料可见性、在线状态、陌生人纸船等真实生效的设置
/// - 数据导出：申请导出个人数据（GDPR 合规）
/// - 账号停用 / 永久删除（不可逆操作，需二次确认）
class PrivacySettingsScreen extends StatefulWidget {
  const PrivacySettingsScreen({super.key});

  @override
  State<PrivacySettingsScreen> createState() => _PrivacySettingsScreenState();
}

/// 隐私与安全设置页面状态管理
///
/// 通过 debounce 机制合并频繁的开关操作，减少网络请求。
/// 保存期间禁用所有开关，防止并发写入冲突。
class _PrivacySettingsScreenState extends State<PrivacySettingsScreen> {
  final AccountService _accountService = sl<AccountService>();
  bool _isLoading = true;
  bool _isSaving = false;
  bool _isExporting = false;
  bool _pendingSaveRequested = false;
  String? _loadErrorMessage;
  Timer? _saveDebounceTimer;

  // 隐私设置项
  bool _showOnlineStatus = true;
  bool _allowStrangerBoat = true;
  bool _showProfileToStranger = true;
  bool _savedShowOnlineStatus = true;
  bool _savedAllowStrangerBoat = true;
  bool _savedShowProfileToStranger = true;

  /// 将动态类型安全转换为 bool，兼容 String / num / bool 三种后端返回格式
  bool _asBool(dynamic value, {bool fallback = false}) {
    if (value is bool) return value;
    if (value is String) {
      final normalized = value.trim().toLowerCase();
      if (normalized == 'true') return true;
      if (normalized == 'false') return false;
    }
    if (value is num) {
      return value != 0;
    }
    return fallback;
  }

  bool _requireBoolField(Map<String, dynamic> data, String key) {
    if (!data.containsKey(key)) {
      throw StateError('missing $key');
    }
    final value = data[key];
    if (value is bool) return value;
    if (value is String || value is num) {
      return _asBool(value);
    }
    throw StateError('invalid $key');
  }

  String _requireVisibilityField(Map<String, dynamic> data) {
    if (!data.containsKey('profile_visibility')) {
      throw StateError('missing profile_visibility');
    }
    final visibility = data['profile_visibility']?.toString().trim();
    if (visibility == null || visibility.isEmpty) {
      throw StateError('empty profile_visibility');
    }
    if (visibility != 'public' &&
        visibility != 'private' &&
        visibility != 'friends') {
      throw StateError('invalid profile_visibility');
    }
    return visibility;
  }

  @override
  void initState() {
    super.initState();
    _loadPrivacySettings();
  }

  /// 从后端加载当前隐私设置，映射到各开关状态
  Future<void> _loadPrivacySettings() async {
    try {
      final result = await _accountService.getPrivacySettings();
      final payload = result['data'];
      if (payload is! Map) {
        throw StateError('missing privacy data');
      }
      final data = Map<String, dynamic>.from(payload.cast<String, dynamic>());
      if (mounted) {
        setState(() {
          final visibility = _requireVisibilityField(data);
          _showOnlineStatus = _requireBoolField(data, 'show_online_status');
          _allowStrangerBoat =
              _requireBoolField(data, 'allow_message_from_stranger');
          _showProfileToStranger = visibility != 'private';
          _savedShowOnlineStatus = _showOnlineStatus;
          _savedAllowStrangerBoat = _allowStrangerBoat;
          _savedShowProfileToStranger = _showProfileToStranger;
          _isLoading = false;
          _loadErrorMessage = null;
        });
      }
    } catch (e, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: e,
          stack: stackTrace,
          library: 'privacy_settings_screen',
          context: ErrorDescription('while loading privacy settings'),
        ),
      );
      if (mounted) {
        setState(() {
          _isLoading = false;
          _loadErrorMessage = '暂时未能加载隐私设置，请稍后重试';
        });
      }
    }
  }

  /// 组装隐私设置请求体，只发送当前后端真实支持的字段。
  Map<String, dynamic> _buildPrivacyPayload() {
    final visibility = _showProfileToStranger ? 'public' : 'private';
    return {
      'profile_visibility': visibility,
      'show_online_status': _showOnlineStatus,
      'allow_message_from_stranger': _allowStrangerBoat,
    };
  }

  String _extractErrorMessage(Object error, String fallback) {
    final raw = error.toString().replaceFirst(RegExp(r'^Exception:\s*'), '');
    final message = raw.trim();
    return message.isEmpty ? fallback : message;
  }

  void _restoreSavedSettings() {
    _showOnlineStatus = _savedShowOnlineStatus;
    _allowStrangerBoat = _savedAllowStrangerBoat;
    _showProfileToStranger = _savedShowProfileToStranger;
  }

  void _commitSavedSettings() {
    _savedShowOnlineStatus = _showOnlineStatus;
    _savedAllowStrangerBoat = _allowStrangerBoat;
    _savedShowProfileToStranger = _showProfileToStranger;
  }

  void _showErrorSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppTheme.errorColor,
      ),
    );
  }

  /// 延迟 350ms 后触发保存，合并短时间内的多次开关操作
  void _scheduleSave() {
    _saveDebounceTimer?.cancel();
    _saveDebounceTimer =
        Timer(const Duration(milliseconds: 350), _saveSettings);
  }

  /// 提交隐私设置到后端，若保存期间有新的变更则自动重新调度
  Future<void> _saveSettings() async {
    if (_isSaving) {
      _pendingSaveRequested = true;
      return;
    }
    setState(() => _isSaving = true);
    try {
      await _accountService.updatePrivacySettings(_buildPrivacyPayload());
      _commitSavedSettings();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('隐私设置已保存'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: e,
          stack: stackTrace,
          library: 'privacy_settings_screen',
          context: ErrorDescription('while saving privacy settings'),
        ),
      );
      if (mounted) {
        setState(_restoreSavedSettings);
      }
      _showErrorSnackBar(_extractErrorMessage(e, '保存失败，请检查网络后重试'));
    } finally {
      if (mounted) setState(() => _isSaving = false);
      if (_pendingSaveRequested) {
        _pendingSaveRequested = false;
        _scheduleSave();
      }
    }
  }

  @override
  void dispose() {
    _saveDebounceTimer?.cancel();
    super.dispose();
  }

  /// 申请导出个人数据，后端异步打包完成后通知用户下载
  Future<void> _exportData() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('导出个人数据'),
        content: const Text('我们将打包你的所有数据（石头、纸船、涟漪、个人资料等），准备好后会通知你下载。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('开始导出'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    setState(() => _isExporting = true);
    try {
      await _accountService.exportData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('数据导出已开始，完成后会通知你'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: e,
          stack: stackTrace,
          library: 'privacy_settings_screen',
          context: ErrorDescription('while exporting account data'),
        ),
      );
      _showErrorSnackBar(_extractErrorMessage(e, '导出失败，请稍后重试'));
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  /// 停用账号，资料隐藏但数据保留 30 天，期间可恢复
  Future<void> _deactivateAccount() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('停用账号'),
        content: const Text('停用后所有设备会退出。30 天内可通过原设备或恢复密钥恢复账号，逾期将无法恢复。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.errorColor),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('确认停用'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    try {
      await _accountService.deactivateAccount();
      await sl<AuthService>().logout(revoke: false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('账号已停用'),
            behavior: SnackBarBehavior.floating,
          ),
        );
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    } catch (e, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: e,
          stack: stackTrace,
          library: 'privacy_settings_screen',
          context: ErrorDescription('while deactivating account'),
        ),
      );
      _showErrorSnackBar(_extractErrorMessage(e, '操作失败，请稍后重试'));
    }
  }

  /// 永久删除账号，需两次确认，操作不可逆
  Future<void> _deleteAccountPermanently() async {
    final firstConfirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('永久删除账号'),
        content: const Text('此操作不可撤销！你的所有数据（石头、纸船、涟漪、个人资料）将被永久删除。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.errorColor),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('我理解，继续'),
          ),
        ],
      ),
    );
    if (firstConfirm != true) return;
    if (!mounted) return;

    // 二次确认
    final secondConfirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('最后确认'),
        content: const Text('请再次确认：你真的要永久删除账号吗？这将清除你在心湖的所有痕迹。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('我再想想'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.errorColor),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('永久删除'),
          ),
        ],
      ),
    );
    if (secondConfirm != true) return;

    try {
      await _accountService.deleteAccountPermanently();
      await sl<AuthService>().logout(revoke: false);
      if (mounted) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    } catch (e, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: e,
          stack: stackTrace,
          library: 'privacy_settings_screen',
          context: ErrorDescription('while deleting account permanently'),
        ),
      );
      _showErrorSnackBar(_extractErrorMessage(e, '删除失败，请稍后重试'));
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

  /// 构建分区标题（如"隐私设置"、"数据管理"）
  Widget _buildSectionHeader(String title, bool isDark) {
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 4, 6, 8),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: accent,
          letterSpacing: 0.8,
        ),
      ),
    );
  }

  Widget _buildLeadingIcon(IconData icon, Color iconColor, bool isDark) {
    final glassFill = isDark
        ? const Color(0xFF16253D).withValues(alpha: 0.56)
        : Colors.white.withValues(alpha: 0.44);
    final glassBorder = isDark
        ? const Color(0xFFBFDBFE).withValues(alpha: 0.14)
        : Colors.white.withValues(alpha: 0.72);
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: glassFill,
        border: Border.all(color: glassBorder, width: 1),
      ),
      child: Icon(icon, color: iconColor, size: 19),
    );
  }

  /// 通用开关行组件，保存中自动禁用交互
  Widget _buildSwitch({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required bool value,
    required bool isDark,
    required ValueChanged<bool> onChanged,
  }) {
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
      child: Row(
        children: [
          _buildLeadingIcon(icon, iconColor, isDark),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: titleColor,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: subtitleColor,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Switch.adaptive(
            value: value,
            activeTrackColor: accent,
            onChanged: _isSaving ? null : onChanged,
          ),
        ],
      ),
    );
  }

  Widget _buildActionRow({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required bool isDark,
    Color? titleTextColor,
    Widget? trailing,
    VoidCallback? onTap,
  }) {
    final titleColor = titleTextColor ?? AppTheme.adaptiveTitleColor(context);
    final subtitleColor = AppTheme.adaptiveSubtitleColor(context);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 13),
          child: Row(
            children: [
              _buildLeadingIcon(icon, iconColor, isDark),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: titleColor,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: subtitleColor,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              trailing ??
                  Icon(
                    Icons.chevron_right_rounded,
                    color: titleTextColor ?? subtitleColor,
                    size: 20,
                  ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor;
    final titleColor = AppTheme.adaptiveTitleColor(context);
    final mediaPadding = MediaQuery.of(context).padding;
    final topClearance = mediaPadding.top + kLakeTopDockHeight + 12;
    final bottomClearance = mediaPadding.bottom + 32;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: const LakeTopDock(
        title: '隐私与安全',
        showBack: true,
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned.fill(
            child: WaterBackground(showHorizon: true, scene: LakeBackdropStyle.songfeng),
          ),
          _isLoading
              ? Center(
                  child: Padding(
                    padding: EdgeInsets.only(top: topClearance * 0.5),
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      color: accent,
                    ),
                  ),
                )
              : _loadErrorMessage != null
                  ? Center(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          24,
                          topClearance,
                          24,
                          bottomClearance,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.error_outline_rounded,
                              color: AppTheme.errorColor,
                              size: 40,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              _loadErrorMessage!,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 14.5,
                                color: titleColor,
                              ),
                            ),
                            const SizedBox(height: 16),
                            FilledButton(
                              onPressed: _loadPrivacySettings,
                              child: const Text('重新加载'),
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView(
                      padding: EdgeInsets.fromLTRB(
                        16,
                        topClearance,
                        16,
                        bottomClearance,
                      ),
                      children: [
                        // 隐私设置
                        _buildSectionHeader('隐私设置', isDark),
                        _buildSwitch(
                          icon: Icons.radio_button_checked_rounded,
                          iconColor: accent,
                          title: '显示在线状态',
                          subtitle: '允许其他旅人看到你当前在线',
                          value: _showOnlineStatus,
                          isDark: isDark,
                          onChanged: (v) {
                            setState(() => _showOnlineStatus = v);
                            _scheduleSave();
                          },
                        ),
                        _buildWaterDivider(isDark),
                        _buildSwitch(
                          icon: Icons.sailing_outlined,
                          iconColor: accent,
                          title: '允许陌生人发纸船',
                          subtitle: '关闭后仅好友可为你投递纸船',
                          value: _allowStrangerBoat,
                          isDark: isDark,
                          onChanged: (v) {
                            setState(() => _allowStrangerBoat = v);
                            _scheduleSave();
                          },
                        ),
                        _buildWaterDivider(isDark),
                        _buildSwitch(
                          icon: Icons.person_outline_rounded,
                          iconColor: accent,
                          title: '对陌生人可见',
                          subtitle: '关闭后个人主页仅好友可见',
                          value: _showProfileToStranger,
                          isDark: isDark,
                          onChanged: (v) {
                            setState(() => _showProfileToStranger = v);
                            _scheduleSave();
                          },
                        ),
                        _buildWaterDivider(isDark),
                        const SizedBox(height: 22),

                        // 数据管理
                        _buildSectionHeader('数据管理', isDark),
                        _buildActionRow(
                          icon: Icons.download_rounded,
                          iconColor: accent,
                          title: '导出我的数据',
                          subtitle: '打包下载你在心湖的全部记录',
                          isDark: isDark,
                          trailing: _isExporting
                              ? SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: accent,
                                  ),
                                )
                              : null,
                          onTap: _isExporting ? null : _exportData,
                        ),
                        _buildWaterDivider(isDark),
                        const SizedBox(height: 22),

                        // 账号管理
                        _buildSectionHeader('账号管理', isDark),
                        _buildActionRow(
                          icon: Icons.devices_rounded,
                          iconColor: accent,
                          title: '登录设备',
                          subtitle: '查看登录会话并移除其他设备',
                          isDark: isDark,
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const LoginDevicesScreen(),
                            ),
                          ),
                        ),
                        _buildWaterDivider(isDark),
                        _buildActionRow(
                          icon: Icons.pause_circle_outline_rounded,
                          iconColor: AppTheme.warningColor,
                          title: '停用账号',
                          subtitle: '暂时隐藏资料，30 天内可恢复',
                          isDark: isDark,
                          onTap: _deactivateAccount,
                        ),
                        _buildWaterDivider(isDark),
                        _buildActionRow(
                          icon: Icons.delete_forever_rounded,
                          iconColor: AppTheme.errorColor,
                          title: '永久删除账号',
                          subtitle: '不可撤销，所有数据将被永久清除',
                          titleTextColor: AppTheme.errorColor,
                          isDark: isDark,
                          onTap: _deleteAccountPermanently,
                        ),
                        _buildWaterDivider(isDark),
                      ],
                    ),
        ],
      ),
    );
  }
}
