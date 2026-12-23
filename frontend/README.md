# 移动端说明

移动端是 Flutter 客户端，负责匿名登录、内容互动、关系链、情绪链和 AI 互动链。

## 入口

- 公网入口：`https://121.41.195.165/heartlake`
- API：`https://121.41.195.165/heartlake/api`
- WebSocket：`wss://121.41.195.165/heartlake/ws/broadcast`
- release 包：`frontend/build/app/outputs/flutter-apk/app-release.apk`
- APK SHA-256：`9654d5facf294ab1c0d21e6ce6f73728d346977994fe911a23be1de02553ac31`

## 文件结构

```text
frontend/lib/
|-- main.dart
|-- router/app_router.dart
|-- di/service_locator.dart
|-- data/datasources/
|-- domain/entities/
|-- edge_ai/
|-- presentation/providers/
|-- presentation/screens/
|-- presentation/widgets/
|   |-- animations/
|   `-- stone_card/
`-- utils/
```

## 石头卡片

湖面、发现和个人列表共用 `presentation/widgets/stone_card/` 下的组件。

- `stone_card.dart` 负责组装卡片、导航和菜单。列表复用卡片时，石头 ID 变化会触发控制器替换。
- `stone_card_controller.dart` 负责互动请求、计数和实时事件订阅。同一颗石头刷新时，只同步上游发生变化的字段。
- `boat_sheet.dart` 管理纸船列表、输入框和发送状态。弹窗关闭后，已发出的请求仍可更新原卡片的计数。

在 `frontend/` 下运行 `flutter test test/stone_card_test.dart` 可单独验证这些行为。

## 本地开发

```bash
cd frontend
flutter pub get
flutter run
```

## 构建与检查

```bash
cd frontend
flutter analyze
flutter test
flutter build apk --release
```

## 启动链

### 入口文件

- `lib/main.dart`
- `lib/router/app_router.dart`
- `lib/utils/app_config.dart`
- `lib/di/service_locator.dart`

### 启动顺序

1. `runZonedGuarded` 包裹全局异常。
2. 注册 `FlutterError.onError`、`platformDispatcher.onError`、`ErrorWidget.builder`。
3. 执行 `setupServiceLocator()`。
4. 执行 `appConfig.initialize()`。
5. 启动 `CacheService().startAutoCleanup()`。
6. 配置 `ApiClient` 的 token 刷新和 401 处理。
7. 挂载 `MultiProvider`。

## 环境变量

- `PUBLIC_ORIGIN`
- `API_BASE_URL`
- `WS_URL`
- `PRODUCTION_PUBLIC_ORIGIN`
- `DEV_API_URL`
- `ANDROID_API_HOST`
- `IOS_API_HOST`
- `ENABLE_CERT_PINNING`
- `CERT_SHA256_PINS`

## 依赖注入

`service_locator.dart` 注册：

- `AuthService`
- `UserService`
- `AccountService`
- `StoneService`
- `InteractionService`
- `FriendService`
- `TempFriendService`
- `NotificationService`
- `GuardianService`
- `ReportService`
- `EdgeAIService`
- `AIRecommendationService`
- `RecommendationService`
- `LakeGodService`
- `ConsultationService`
- `PsychSupportService`
- `VIPService`

## Provider 结构

- `ThemeProvider`
- `UserProvider`
- `NotificationProvider`
- `StoneProvider`
- `FriendProvider`
- `EdgeAIProvider`

## 数据源结构

### 账号与认证

- `auth_service.dart`
- `account_service.dart`
- `user_service.dart`

### 内容与互动

- `stone_service.dart`
- `interaction_service.dart`
- `notification_service.dart`

### 关系链

- `friend_service.dart`
- `temp_friend_service.dart`
- `guardian_service.dart`

### AI 与推荐

- `ai_recommendation_service.dart`
- `recommendation_service.dart`
- `edge_ai_service.dart`
- `lake_god_service.dart`

### 关怀与增值

- `psych_support_service.dart`
- `vip_service.dart`

### 网络与基础件

- `api_client.dart`
- `websocket_manager.dart`
- `cache_service.dart`
- `payload_contract.dart`
- `storage_util.dart`

## 页面与路由

### 公开路由

- `/`
- `/onboarding`
- `/auth`

### 登录后路由

- `/home`
- `/notifications`
- `/stone-detail`
- `/profile`
- `/my-stones`
- `/my-boats`
- `/my-ripples`
- `/received-boats`
- `/emotion-heatmap`
- `/emotion-calendar`
- `/emotion-trends`
- `/guardian`
- `/safe-harbor`
- `/consultation`
- `/light`
- `/help`
- `/privacy-settings`
- `/lake-god-chat`
- `/personalized`
- `/friends`
- `/friend-chat`
- `/temp-friends`
- `/user-detail`
- `/discover`
- `/lake-feed`

路由守卫通过 `StorageUtil.getToken()` 和 `StorageUtil.getUserId()` 判断是否放行。

## 网络与存储

- `api_client.dart`：Dio base URL、token 注入、401 刷新、缓存配合、证书 pinning、请求 ID。
- `websocket_manager.dart`：query `token` 鉴权、`auth_success` 握手确认、离线队列、房间引用计数、自动重连、心跳。
- `payload_contract.dart`：字段镜像、ID 提取、事件 payload 归一。
- `storage_util.dart`：敏感数据走 `FlutterSecureStorage`，普通数据走 `SharedPreferences`。

## 认证、恢复与咨询预览

### 认证链

- `auth_service.dart` 负责匿名登录、恢复密钥找回、refresh session 续期和登出。
- 匿名登录时，后端会返回 `token`、`refresh_token`、`session_id`、`recovery_key`；恢复链会返回新的访问令牌和 refresh session。
- `auth_screen.dart` 会强制用户先保存恢复密钥，再进入主页。

### 本地存储与网络安全

- `storage_util.dart` 把 `token`、`refresh_token`、`user_id`、`session_id` 放进 `FlutterSecureStorage`。
- 设备号、昵称、匿名态和偏好设置走 `SharedPreferences`。
- `api_client.dart` 在 401 时统一触发 refresh，不让页面各自重登。
- 当 `ENABLE_CERT_PINNING=true` 且配置了 `CERT_SHA256_PINS` 时，客户端会按证书 SHA-256 指纹校验服务端证书。

### 咨询预览

`consultation_screen.dart` 仅在本地演示预约和对话，不向后端提交咨询内容。页面中的回复来自本地演示数据。

### 隐私与账号安全

- `privacy_settings_screen.dart` 管理 `profile_visibility`、`show_online_status`、`allow_message_from_stranger` 三个真实生效字段。
- `account_service.dart` 负责设备列表、登录日志、安全事件、数据导出、停用和永久删除。
- `profile_screen.dart`、`auth_screen.dart`、`privacy_settings_screen.dart` 一起构成账号安全与隐私入口。

## AI 功能

### 情绪分析与发帖辅助

- `edge_ai_service.dart`
- `edge_ai_provider.dart`
- `publish_screen.dart`
- `ai_content_preview.dart`

### 推荐与共鸣

- `discover_screen.dart`
- `personalized_screen.dart`
- `similar_stones_section.dart`

### 湖神与守护

- `lake_god_chat_screen.dart`
- `guardian_screen.dart`

### 情绪可视化

- `emotion_calendar_screen.dart`
- `emotion_heatmap_screen.dart`
- `emotion_trends_screen.dart`
- `emotion_pulse_widget.dart`

## 约束

- 发布版默认直连生产网关，不回落到占位域名。
- 数据源负责协议归一和错误抛出。
- Provider 负责状态编排，不在页面里拼接口分叉。
- WebSocket 建连必须携带 token。
- 敏感凭证只走安全存储。

## 相关手册

- [../docs/04_技术实现全景手册.md](../docs/04_技术实现全景手册.md)
- [../docs/02_API与实时链路手册.md](../docs/02_API与实时链路手册.md)
- [../docs/05_API接口全量清单.md](../docs/05_API接口全量清单.md)
