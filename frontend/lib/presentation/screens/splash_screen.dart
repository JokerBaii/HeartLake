// 启动页面
//
// 应用启动时的闪屏页，负责认证状态检查和路由跳转。

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../widgets/water_background.dart';
import '../../utils/app_theme.dart';
import '../../data/datasources/auth_service.dart';
import '../../data/datasources/api_client.dart';
import '../../di/service_locator.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 启动页面
///
/// 应用冷启动时的第一个页面，负责：
/// 1. 展示水面动画和品牌 Logo
/// 2. 检查本地 token 是否存在且有效
/// 3. 根据检查结果导航到首页、引导页或认证页
///
/// 首次安装时会跳转到引导页，已登录用户直接进入首页。
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

/// 启动页面状态管理
///
/// 使用 1.5 秒淡入动画展示品牌元素，同时异步执行登录检查。
/// 动画和认证检查并行，取较长者完成后跳转。
class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _fadeAnimation;
  final AuthService _authService = sl<AuthService>();
  bool _isCheckingSession = true;
  String? _sessionErrorMessage;

  /// 兼容读取 SharedPreferences 中的 bool 值（可能存为 String）
  bool _readBoolCompat(SharedPreferences prefs, String key) {
    final value = prefs.get(key);
    if (value is bool) return value;
    if (value is String) {
      final normalized = value.trim().toLowerCase();
      return normalized == 'true';
    }
    return false;
  }

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeIn),
    );

    _controller.forward();

    _checkLoginAndNavigate();
  }

  /// 启动分流：仅允许已登录会话直接进入首页，未登录统一进入认证页。
  Future<void> _checkLoginAndNavigate() async {
    if (mounted) {
      setState(() {
        _isCheckingSession = true;
        _sessionErrorMessage = null;
      });
    }

    final prefs = await SharedPreferences.getInstance();
    final manualLogout = _readBoolCompat(prefs, 'manual_logout');
    if (manualLogout) {
      await prefs.remove('manual_logout');
      if (!mounted) return;
      context.go('/auth');
      return;
    }

    try {
      final isLoggedIn = await _authService.isLoggedIn();
      if (!isLoggedIn) {
        if (!mounted) return;
        context.go('/auth');
        return;
      }

      final result = await _authService.refreshToken();
      if (result['success'] == true) {
        if (!mounted) return;
        context.go('/home');
        return;
      }

      final code = result['code'];
      if (code == 401) {
        // 会话失效：清除本地令牌并回到认证页，不再自动匿名登录。
        await ApiClient().clearToken();
        await prefs.remove('manual_logout');
        if (!mounted) return;
        context.go('/auth');
        return;
      }

      _reportSessionError(
        Exception('登录态刷新失败(code=$code): ${result['message'] ?? '未知错误'}'),
      );
      _showSessionError('暂时无法验证当前登录状态，请重试或重新登录');
    } catch (e, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: e,
          stack: stackTrace,
          library: 'splash_screen',
          context: ErrorDescription('while refreshing auth session'),
        ),
      );
      _showSessionError('网络异常，暂时无法验证当前登录状态');
    }
  }

  void _reportSessionError(Object error, [StackTrace? stackTrace]) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stackTrace,
        library: 'splash_screen',
        context: ErrorDescription('while validating auth session'),
      ),
    );
  }

  void _showSessionError(String message) {
    if (!mounted) return;
    setState(() {
      _isCheckingSession = false;
      _sessionErrorMessage = message;
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          const Positioned.fill(child: WaterBackground()),
          Center(
            child: FadeTransition(
              opacity: _fadeAnimation,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 120,
                    height: 120,
                    decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        shape: BoxShape.circle,
                        border: Border.all(
                            color: Colors.white.withValues(alpha: 0.5),
                            width: 2),
                        boxShadow: [
                          BoxShadow(
                            color: AppTheme.primaryColor.withValues(alpha: 0.2),
                            blurRadius: 20,
                            offset: const Offset(0, 10),
                          )
                        ]),
                    child: const Icon(
                      Icons.water_drop,
                      size: 60,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 32),
                  Text(
                    '心湖',
                    style: TextStyle(
                        fontSize: 48,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                        letterSpacing: 4,
                        shadows: [
                          Shadow(
                              color: AppTheme.heavyStone.withValues(alpha: 0.3),
                              blurRadius: 10,
                              offset: const Offset(0, 5))
                        ]),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Heart Lake',
                    style: TextStyle(
                      fontSize: 16,
                      color: Colors.white70,
                      letterSpacing: 6,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    '把心事投到湖里',
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.white.withValues(alpha: 0.7),
                      letterSpacing: 2,
                    ),
                  ),
                  const SizedBox(height: 48),
                  if (_isCheckingSession) ...[
                    const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    ),
                  ] else if (_sessionErrorMessage != null) ...[
                    Container(
                      width: 320,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.24),
                        ),
                      ),
                      child: Column(
                        children: [
                          Text(
                            _sessionErrorMessage!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              height: 1.5,
                            ),
                          ),
                          const SizedBox(height: 12),
                          FilledButton(
                            onPressed: _checkLoginAndNavigate,
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: AppTheme.primaryColor,
                            ),
                            child: const Text('重试验证'),
                          ),
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: () => context.go('/auth'),
                            child: const Text(
                              '返回登录',
                              style: TextStyle(color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
