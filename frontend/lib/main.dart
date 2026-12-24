// HeartLake应用主入口
//
// 作为Flutter应用的启动入口，负责：
// - 全局异常捕获和错误处理
// - 依赖注入容器初始化
// - 缓存服务启动
// - 认证状态管理
// - Provider状态管理树构建

import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'presentation/providers/theme_provider.dart';
import 'presentation/providers/user_provider.dart';
import 'presentation/providers/notification_provider.dart';
import 'presentation/providers/stone_provider.dart';
import 'presentation/providers/friend_provider.dart';
import 'presentation/providers/friend_remarks.dart';
import 'presentation/providers/edge_ai_provider.dart';
import 'data/datasources/cache_service.dart';
import 'data/datasources/background_alerts.dart';
import 'data/datasources/websocket_manager.dart';
import 'data/datasources/api_client.dart';
import 'data/datasources/auth_service.dart';
import 'utils/app_theme.dart';
import 'utils/app_config.dart';
import 'package:go_router/go_router.dart';
import 'di/service_locator.dart';
import 'router/app_router.dart';
import 'presentation/widgets/force_update_dialog.dart';
import 'presentation/widgets/lake_arrival_banner.dart';

/// 应用主入口
///
/// 使用runZonedGuarded捕获所有未处理的异常，配置全局错误处理器。
void _presentUnhandledError(
  Object error,
  StackTrace stack, {
  required String library,
}) {
  FlutterError.presentError(
    FlutterErrorDetails(
      exception: error,
      stack: stack,
      library: library,
      context: ErrorDescription('while starting or running HeartLake'),
    ),
  );
}

void main() {
  runZonedGuarded(() {
    WidgetsFlutterBinding.ensureInitialized();

    // 捕获Flutter框架内的同步错误
    FlutterError.onError = (details) {
      FlutterError.presentError(details);
    };

    // 捕获异步错误
    WidgetsBinding.instance.platformDispatcher.onError = (error, stack) {
      _presentUnhandledError(
        error,
        stack,
        library: 'platform dispatcher',
      );
      return false;
    };

    // 自定义错误页面，避免白屏
    ErrorWidget.builder = (FlutterErrorDetails details) {
      return Material(
        color: Colors.white,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Text(
              kDebugMode
                  ? '页面渲染异常，请刷新重试\n${details.exceptionAsString()}'
                  : '页面暂时开了点小差，请稍后重试',
              style: const TextStyle(color: Colors.black87, fontSize: 14),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    };

    // 初始化依赖注入容器
    appConfig.initialize();
    setupServiceLocator();
    CacheService().startAutoCleanup();

    final authService = sl<AuthService>();

    // 设置401未授权恢复链，优先刷新会话，失败后再跳转登录页
    ApiClient().configureAuth(
      tokenRefreshCallback: authService.refreshAccessToken,
      onUnauthorized: () async {
        await authService.logout(revoke: false);
        rootNavigatorKey.currentContext?.go('/auth');
      },
    );

    runApp(const HeartLakeApp());
  }, (error, stack) {
    _presentUnhandledError(
      error,
      stack,
      library: 'runZonedGuarded',
    );
  });
}

/// HeartLake应用根组件
///
/// 使用MultiProvider管理全局状态，包括主题、用户、通知、石头、好友和EdgeAI。
class HeartLakeApp extends StatefulWidget {
  const HeartLakeApp({super.key});

  @override
  State<HeartLakeApp> createState() => _HeartLakeAppState();
}

/// HeartLake应用状态
///
/// 管理路由器生命周期和资源清理。
class _HeartLakeAppState extends State<HeartLakeApp> {
  late final GoRouter _router;
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  String? _notificationUser;

  void _showArrival(String id) {
    final user = _notificationUser;
    if (!mounted || user == null) return;
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      unawaited(BackgroundAlerts.forward(user, id));
      return;
    }
    // 通知页本身，或正在私聊时（消息已实时显示在对话里），无需再弹提示。
    final path = _router.routeInformationProvider.value.uri.path;
    if (path == AppRoutes.notifications || path == AppRoutes.friendChat) {
      return;
    }
    final overlay = rootNavigatorKey.currentState?.overlay;
    if (overlay == null) return;
    LakeArrivalBanner.show(
      overlay,
      message: '心湖有新消息',
      onTap: () {
        if (mounted && _notificationUser != null) {
          _router.push(AppRoutes.notifications);
        }
      },
    );
  }

  @override
  void initState() {
    super.initState();
    _router = createRouter();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(LakeUpdateGate.checkAndPromptIfMandatory());
    });
  }

  @override
  void dispose() {
    // 清理WebSocket连接和缓存
    WebSocketManager().dispose();
    CacheService().dispose();
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(
          create: (_) {
            final provider = UserProvider();
            unawaited(provider.restoreUser());
            return provider;
          },
        ),
        ChangeNotifierProxyProvider<UserProvider, NotificationProvider>(
          lazy: false,
          create: (_) => NotificationProvider(onArrival: _showArrival),
          update: (_, user, current) {
            final notifications = current!;
            if (_notificationUser != user.userId) {
              if (_notificationUser != null) unawaited(BackgroundAlerts.stop());
              _notificationUser = user.userId;
              notifications.clear();
            }
            return notifications;
          },
        ),
        ChangeNotifierProvider(create: (_) => StoneProvider()),
        ChangeNotifierProvider(create: (_) => FriendProvider()),
        ChangeNotifierProxyProvider<UserProvider, FriendRemarks>(
          create: (_) => FriendRemarks(),
          update: (_, user, current) {
            final remarks = current!;
            unawaited(remarks.bind(user.userId));
            return remarks;
          },
        ),
        ChangeNotifierProvider(create: (_) => EdgeAIProvider()),
      ],
      child: Selector<ThemeProvider, (DayThemePreset, NightThemePreset, ThemeMode)>(
        selector: (_, theme) => (theme.dayTheme, theme.nightTheme, theme.themeMode),
        builder: (context, themes, child) {
          return MaterialApp.router(
            scaffoldMessengerKey: _messenger,
            title: '心湖',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.buildLightTheme(themes.$1),
            darkTheme: AppTheme.buildDarkTheme(themes.$2),
            themeMode: themes.$3,
            routerConfig: _router,
          );
        },
      ),
    );
  }
}
