// 认证界面
//
// 提供匿名登录和恢复密钥找回两种认证方式，
// 登录成功后弹出恢复密钥保存对话框。

import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:heart_lake/data/datasources/auth_service.dart';
import 'package:heart_lake/di/service_locator.dart';
import 'package:heart_lake/presentation/widgets/artistic_lake_cover.dart';
import 'package:heart_lake/utils/app_theme.dart';

/// 认证页面
///
/// 心湖的登录入口，提供两种认证方式：
/// - 匿名登录：一键生成匿名账号，登录成功后弹出恢复密钥保存对话框
/// - 关键词恢复：通过之前保存的恢复密钥找回已有账号
///
/// 页面包含水面背景、淡入动画和按钮按压缩放反馈，
/// 整体风格强调隐私保护（不收集个人身份信息）。
class AuthScreen extends StatefulWidget {
  /// 可选固定动画相位（0.0 ~ 1.0），用于离线导出无缝视频帧；默认 null 实时 60fps 播放
  final double? coverAnimationPhase;

  const AuthScreen({super.key, this.coverAnimationPhase});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

/// 认证页面的状态管理
///
/// 管理匿名登录和密钥恢复两条认证流程，维护三组动画控制器：
/// - 匿名登录按钮按压缩放
/// - 恢复账号按钮按压缩放
/// - 页面整体淡入
class _AuthScreenState extends State<AuthScreen> with TickerProviderStateMixin {
  final AuthService _authService = sl<AuthService>();
  bool _isLoading = false;

  // 按钮缩放动画
  late AnimationController _enterBtnController;
  late AnimationController _recoverBtnController;
  late Animation<double> _enterBtnScale;
  late Animation<double> _recoverBtnScale;

  // 淡入动画
  late AnimationController _fadeController;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _enterBtnController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 120),
      lowerBound: 0.0,
      upperBound: 0.06,
    );
    _recoverBtnController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 120),
      lowerBound: 0.0,
      upperBound: 0.06,
    );
    _enterBtnScale = Tween<double>(begin: 1.0, end: 0.94).animate(
      CurvedAnimation(parent: _enterBtnController, curve: Curves.easeInOut),
    );
    _recoverBtnScale = Tween<double>(begin: 1.0, end: 0.94).animate(
      CurvedAnimation(parent: _recoverBtnController, curve: Curves.easeInOut),
    );

    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: Curves.easeOut,
    );
    _fadeController.forward();
  }

  @override
  void dispose() {
    _enterBtnController.dispose();
    _recoverBtnController.dispose();
    _fadeController.dispose();
    super.dispose();
  }

  /// 显示浮动 SnackBar 提示，[isError] 控制背景色为错误红或成功绿
  void _showSnackBar(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? AppTheme.errorColor : AppTheme.successColor,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      ),
    );
  }

  /// 登录成功后跳转到主页，使用 go_router 的 go 方法替换路由栈
  void _navigateToHome() {
    if (!mounted) return;
    context.go('/home');
  }

  // ==================== 匿名登录 ====================

  /// 匿名登录：调用后端生成匿名账号，成功后弹出恢复密钥保存对话框
  Future<void> _handleAnonymousLogin() async {
    setState(() => _isLoading = true);
    try {
      final result = await _authService.anonymousLogin();
      if (!mounted) return;
      setState(() => _isLoading = false);

      if (result['success'] == true) {
        final recoveryKey = result['recovery_key'] as String?;
        if (recoveryKey != null && recoveryKey.isNotEmpty) {
          await _showRecoveryKeySaveDialog(recoveryKey);
        } else {
          _navigateToHome();
        }
      } else {
        _showSnackBar(result['message']?.toString() ?? '登录失败，请稍后重试',
            isError: true);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _showSnackBar('网络不太顺畅，请检查连接后重试', isError: true);
    }
  }

  // ==================== 恢复密钥保存对话框 ====================

  /// 弹出恢复密钥保存对话框（不可关闭），用户必须确认已保存后才能进入主页
  Future<void> _showRecoveryKeySaveDialog(String recoveryKey) async {
    bool hasCopied = false;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final isDark = Theme.of(context).brightness == Brightness.dark;
            return AlertDialog(
              backgroundColor: isDark ? AppTheme.nightSurface : Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              title: Row(
                children: [
                  const Icon(Icons.key, color: AppTheme.accentColor, size: 24),
                  const SizedBox(width: 8),
                  Text(
                    '保存你的恢复密钥',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: isDark
                          ? AppTheme.darkTextPrimary
                          : AppTheme.textPrimary,
                    ),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '这是你恢复账号的唯一凭证，请妥善保管。\n丢失后将无法找回账号。',
                    style: TextStyle(
                      fontSize: 13,
                      color: isDark
                          ? AppTheme.darkTextSecondary
                          : AppTheme.textSecondary,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 16),
                  // 密钥展示卡片
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                        vertical: 18, horizontal: 16),
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppTheme.nightDeep.withValues(alpha: 0.6)
                          : AppTheme.lakeBackground.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isDark
                            ? AppTheme.primaryLightColor.withValues(alpha: 0.2)
                            : AppTheme.borderCyan.withValues(alpha: 0.4),
                      ),
                    ),
                    child: SelectableText(
                      recoveryKey,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w600,
                        color: isDark
                            ? AppTheme.primaryLightColor
                            : AppTheme.lakeBackground,
                        letterSpacing: 2,
                        height: 1.4,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  // 复制按钮
                  Center(
                    child: TextButton.icon(
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: recoveryKey));
                        setDialogState(() => hasCopied = true);
                        ScaffoldMessenger.of(dialogContext).showSnackBar(
                          SnackBar(
                            content: const Text('已复制到剪贴板'),
                            backgroundColor: AppTheme.successColor,
                            behavior: SnackBarBehavior.floating,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            duration: const Duration(seconds: 1),
                          ),
                        );
                      },
                      icon: Icon(
                        hasCopied ? Icons.check : Icons.copy_rounded,
                        size: 16,
                        color: isDark
                            ? AppTheme.primaryLightColor
                            : AppTheme.primaryColor,
                      ),
                      label: Text(
                        hasCopied ? '已复制' : '复制密钥',
                        style: TextStyle(
                          color: isDark
                              ? AppTheme.primaryLightColor
                              : AppTheme.primaryColor,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  // 截图提示
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTheme.warningColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.screenshot_monitor,
                            size: 16, color: AppTheme.warningColor),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '建议截图保存，这是找回账号的唯一方式',
                            style: TextStyle(
                              fontSize: 12,
                              color: isDark
                                  ? AppTheme.darkTextSecondary
                                  : AppTheme.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              actions: [
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.of(dialogContext).pop();
                      _navigateToHome();
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isDark
                          ? AppTheme.primaryLightColor
                          : AppTheme.primaryColor,
                      foregroundColor:
                          isDark ? AppTheme.nightDeep : Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      '我已保存，进入心湖',
                      style:
                          TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ],
              actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
            );
          },
        );
      },
    );
  }

  // ==================== 关键词恢复对话框 ====================

  /// 弹出关键词恢复对话框，用户输入恢复密钥后调用后端验证并恢复账号
  Future<void> _showRecoverDialog() async {
    final recoveryKeyController = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final isDark = Theme.of(dialogContext).brightness == Brightness.dark;
        return AlertDialog(
          backgroundColor: isDark ? AppTheme.nightSurface : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Row(
            children: [
              const Icon(Icons.vpn_key, color: AppTheme.primaryColor, size: 24),
              const SizedBox(width: 8),
              Text(
                '关键词恢复',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color:
                      isDark ? AppTheme.darkTextPrimary : AppTheme.textPrimary,
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '请输入你的恢复密钥来找回账号',
                style: TextStyle(
                  fontSize: 13,
                  color: isDark
                      ? AppTheme.darkTextSecondary
                      : AppTheme.textSecondary,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: recoveryKeyController,
                decoration: InputDecoration(
                  hintText: '例如：星辰-湖畔-微风-暖阳',
                  hintStyle: TextStyle(
                    color: isDark
                        ? AppTheme.darkTextSecondary.withValues(alpha: 0.5)
                        : AppTheme.textTertiary,
                    fontSize: 14,
                  ),
                  prefixIcon: Icon(
                    Icons.key,
                    color: isDark
                        ? AppTheme.primaryLightColor
                        : AppTheme.primaryColor,
                  ),
                  filled: true,
                  fillColor: isDark
                      ? AppTheme.nightDeep.withValues(alpha: 0.6)
                      : AppTheme.backgroundColor,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: isDark
                          ? AppTheme.primaryLightColor.withValues(alpha: 0.15)
                          : AppTheme.borderCyan.withValues(alpha: 0.3),
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: isDark
                          ? AppTheme.primaryLightColor
                          : AppTheme.primaryColor,
                      width: 1.4,
                    ),
                  ),
                ),
                style: TextStyle(
                  fontSize: 16,
                  color:
                      isDark ? AppTheme.darkTextPrimary : AppTheme.textPrimary,
                  letterSpacing: 0.5,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(
                '取消',
                style: TextStyle(
                  color: isDark
                      ? AppTheme.darkTextSecondary
                      : AppTheme.textSecondary,
                ),
              ),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: ElevatedButton.styleFrom(
                backgroundColor:
                    isDark ? AppTheme.primaryLightColor : AppTheme.primaryColor,
                foregroundColor: isDark ? AppTheme.nightDeep : Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              ),
              child: const Text('恢复账号'),
            ),
          ],
          actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        );
      },
    );

    if (confirmed != true) {
      recoveryKeyController.dispose();
      return;
    }

    final key = recoveryKeyController.text.trim();
    recoveryKeyController.dispose();

    if (key.isEmpty) {
      _showSnackBar('请输入恢复密钥', isError: true);
      return;
    }

    setState(() => _isLoading = true);
    try {
      final result = await _authService.recoverWithKey(key);
      if (!mounted) return;
      setState(() => _isLoading = false);

      if (result['success'] == true) {
        _showSnackBar('账号恢复成功，欢迎回来');
        await Future.delayed(const Duration(milliseconds: 500));
        _navigateToHome();
      } else {
        _showSnackBar(result['message']?.toString() ?? '恢复失败，请检查密钥是否正确',
            isError: true);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _showSnackBar('网络不太顺畅，请检查连接后重试', isError: true);
    }
  }

  // ==================== 构建UI ====================

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final titleColor = isDark ? AppTheme.darkTextPrimary : AppTheme.textPrimary;
    final subtitleColor =
        isDark ? AppTheme.darkTextSecondary : AppTheme.textSecondary;

    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 宋代青蓝水墨 / 静夜月湖动态艺术封面（60fps 微呼吸运镜、流雾、柔光、水鸟/星辉）
          Positioned.fill(
            child: ArtisticLakeCover(
              fixedPhase: widget.coverAnimationPhase,
            ),
          ),

          // 东方留白构图：上半屏完整留给山湖、日月与纸船，下半屏静置字标与拇指热区入口
          SafeArea(
            child: FadeTransition(
              opacity: _fadeAnimation,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(28, 0, 28, 24),
                child: Column(
                  children: [
                    const Spacer(flex: 11),
                    const ArtisticCoverEditorialTitle(
                      subtitle: '一纸轻舟，静听水声',
                    ),
                    const Spacer(flex: 2),
                    _buildAnonymousLoginButton(isDark),
                    const SizedBox(height: 12),
                    _buildRecoverButton(isDark, titleColor),
                    const SizedBox(height: 18),
                    _buildPrivacyStatement(isDark, subtitleColor),
                  ],
                ),
              ),
            ),
          ),

          // 加载遮罩
          if (_isLoading)
            Positioned.fill(
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                child: Container(
                  color: (isDark ? Colors.black : const Color(0xFF0F294A))
                      .withValues(alpha: 0.28),
                  child: Center(
                    child: CircularProgressIndicator(
                      color: isDark
                          ? AppTheme.primaryLightColor
                          : AppTheme.primaryColor,
                      strokeWidth: 2.4,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// 匿名步入主按钮（拇指热区、清晰克制、无多余装饰图标）
  Widget _buildAnonymousLoginButton(bool isDark) {
    return AnimatedBuilder(
      animation: _enterBtnScale,
      builder: (context, child) =>
          Transform.scale(scale: _enterBtnScale.value, child: child),
      child: GestureDetector(
        onTapDown: (_) => _enterBtnController.forward(),
        onTapUp: (_) {
          _enterBtnController.reverse();
          if (!_isLoading) _handleAnonymousLogin();
        },
        onTapCancel: () => _enterBtnController.reverse(),
        child: Container(
          width: double.infinity,
          height: 54,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: isDark
                  ? const [Color(0xFF7CB8FF), Color(0xFF4F93F6)]
                  : const [Color(0xFF347AE0), Color(0xFF1F58B8)],
            ),
            borderRadius: BorderRadius.circular(27),
            border: Border.all(
              color: Colors.white.withValues(alpha: isDark ? 0.24 : 0.35),
              width: 0.9,
            ),
            boxShadow: [
              BoxShadow(
                color:
                    (isDark ? const Color(0xFF3B82F6) : AppTheme.primaryColor)
                        .withValues(alpha: isDark ? 0.22 : 0.20),
                blurRadius: 16,
                spreadRadius: -2,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Text(
            '匿名步入心湖',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: isDark ? const Color(0xFF081426) : Colors.white,
              letterSpacing: 1.6,
            ),
          ),
        ),
      ),
    );
  }

  /// 恢复已有账号（液态玻璃次按钮）
  Widget _buildRecoverButton(bool isDark, Color titleColor) {
    return AnimatedBuilder(
      animation: _recoverBtnScale,
      builder: (context, child) =>
          Transform.scale(scale: _recoverBtnScale.value, child: child),
      child: GestureDetector(
        onTapDown: (_) => _recoverBtnController.forward(),
        onTapUp: (_) {
          _recoverBtnController.reverse();
          if (!_isLoading) _showRecoverDialog();
        },
        onTapCancel: () => _recoverBtnController.reverse(),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(27),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: Container(
              width: double.infinity,
              height: 50,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.white.withValues(alpha: 0.56),
                borderRadius: BorderRadius.circular(27),
                border: Border.all(
                  color: Colors.white.withValues(alpha: isDark ? 0.16 : 0.85),
                  width: 1,
                ),
              ),
              child: Text(
                '使用恢复密钥登录',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w500,
                  color: titleColor,
                  letterSpacing: 0.8,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 底部隐私声明文案
  Widget _buildPrivacyStatement(bool isDark, Color subtitleColor) {
    return Text(
      '全程匿名 · 不收集个人身份信息',
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: 12,
        color: subtitleColor.withValues(alpha: isDark ? 0.72 : 0.82),
        letterSpacing: 0.6,
      ),
    );
  }
}
