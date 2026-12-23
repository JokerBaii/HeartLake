# 后端说明

后端是 Drogon + C++20 单体服务，统一承载 API、实时链、推荐链、AI 链和管理链。

## 入口

- API：`https://121.41.195.165/heartlake/api`
- 管理 API：`https://121.41.195.165/heartlake/api/admin`
- WebSocket：`wss://121.41.195.165/heartlake/ws/broadcast`

## 分层结构

```text
+------------------------+
| interfaces/api         |
| HTTP / WS Controllers  |
+-----------+------------+
            |
            v
+------------------------+
| application            |
| 用例编排 / 事务边界    |
+-----------+------------+
            |
            v
+------------------------+
| domain                 |
| 规则 / 仓储接口        |
+-----------+------------+
            |
            v
+------------------------+
| infrastructure + utils |
| DB / Redis / AI / Auth |
| Realtime / Storage     |
+------------------------+
```

## 文件结构

```text
backend/
|-- src/main.cpp
|-- include/interfaces/api/
|-- src/interfaces/api/
|-- src/application/
|-- include/domain/
|-- src/domain/
|-- include/infrastructure/ai/
|-- src/infrastructure/ai/
|-- src/infrastructure/services/
|-- src/infrastructure/cache/
|-- src/infrastructure/vector/
|-- src/utils/
|-- migrations/
`-- models/
```

## 构建

```bash
cd backend
cmake -S . -B build-2c2g -DCMAKE_BUILD_TYPE=Release
cmake --build build-2c2g -j2
```

## 运行条件

- `PASETO_KEY`
- `ADMIN_PASETO_KEY`
- `DB_PASSWORD`
- `REDIS_PASSWORD`
- `PUBLIC_API_URL`
- `PUBLIC_WS_URL`
- `CORS_ALLOWED_ORIGIN`

## 启动链

### 关键文件

- `src/main.cpp`
- `include/infrastructure/ArchitectureBootstrap.h`
- `src/application/ApplicationServiceFactory.cpp`

### 启动顺序

1. 加载 `.env` 和配置文件路径。
2. 校验关键环境变量。
3. 计算线程数并应用低配机参数。
4. 配置监听地址、日志、静态目录和上传目录。
5. 注册异常处理、CORS、安全响应头、认证和链路追踪。
6. 执行 `ArchitectureBootstrap::initialize()`。
7. 初始化 RBAC、过滤器、AI、Embedding、EdgeAI、共鸣、推荐、RAG、Redis、TTL 和搜索服务。
8. 根据环境变量启动后台守护任务和 WebSocket 心跳。
9. `app.run()`。

## 目录职责

### `interfaces/api/`

- 鉴权
- 参数校验
- 响应封装
- WebSocket 接入

控制器包括：

- `AccountController`
- `AdminController`
- `AdminManagementController`
- `BroadcastWebSocketController`
- `ConsultationController`
- `EdgeAIController`
- `FriendController`
- `GuardianController`
- `HealthController`
- `InteractionController`
- `MediaController`
- `PaperBoatController`
- `PrivacyController`
- `RecommendationController`
- `ReportController`
- `SafeHarborController`
- `StoneController`
- `TempFriendController`
- `UserController`
- `VIPController`
- `VectorSearchController`

### `application/`

- `StoneApplicationService`
- `UserApplicationService`
- `InteractionApplicationService`
- `ApplicationServiceFactory`

### `domain/`

- `stone/`
- `user/`
- `friend/`

### `infrastructure/ai/`

- `AIService`
- `AdvancedEmbeddingEngine`
- `RecommendationEngine`
- `EmotionResonanceEngine`
- `DualMemoryRAG`
- `EdgeAIEngine`
- `SentimentAnalyzer`
- `ContentModerator`
- `EmotionPulseDetector`
- `FederatedLearner`
- `EdgeDifferentialPrivacy`
- `HNSWIndex`
- `ModelQuantizer`
- `EdgeNodeMonitor`
- `OnnxSentimentEngine`
- `SemanticCache`
- `SummaryService`

### `infrastructure/services/`

- `LakeGodGuardianService`
- `EmotionTrackingService`
- `UserFollowUpService`
- `ResonanceSearchService`
- `SafeHarborService`
- `VIPService`
- `GuardianIncentiveService`

### `utils/`

- `PasetoUtil.*`
- `RBACManager.*`
- `ResponseUtil.*`
- `RealtimeEvent.*`
- `AdminConfigStore.*`
- `EnvUtils.*`

## 装配与事件

`ArchitectureBootstrap::initialize()` 注册：

- `CacheManager`
- `EventBus`
- `MilvusClient`
- `SummaryService`
- `IStoneRepository -> StoneRepository`
- `IUserRepository -> UserRepository`
- `IFriendRepository -> FriendRepository`
- `StoneService`
- `FriendService`

事件订阅：

- `StonePublishedEvent -> StonePublishedHandler`
- `BoatSentEvent -> BoatSentHandler`

## 认证、加密与隐私

### 用户认证

- `UserController` 负责 `/api/auth/anonymous`、`/api/auth/recover`、`/api/auth/refresh`。
- 匿名登录和恢复密钥找回都会下发 `token`、`refresh_token`、`session_id`；首次匿名登录还会返回 `recovery_key`。
- `user_sessions` 是 refresh session、设备管理、登录日志和会话续期的底层表。

### PASETO 与权限

- `utils/PasetoUtil.*` 提供用户端和管理端两套 PASETO 令牌能力。
- 用户令牌使用 `PASETO_KEY`，管理员令牌使用 `ADMIN_PASETO_KEY`。
- `SecurityAuditFilter` 校验用户 Bearer token 并注入 `user_id`。
- `AdminAuthFilter` 校验管理员 Bearer token，并结合 `RBACManager` 做路径级权限检查。

### 咨询端到端加密

- `interfaces/api/ConsultationController.*` 负责创建会话、密钥交换和密文消息读写。
- `utils/E2EEncryption.*` 使用 `X25519 + HKDF-SHA256 + AES-256-GCM`。
- `consultation_messages` 只保存 `ciphertext / iv / tag`，不保存明文。
- `IdentityShadowMap` 把咨询消息发送方映射为阴影身份，避免直接暴露真实用户 ID。

### 限流、审计与隐私

- `RateLimitFilter` 普通 API 默认 `100` 次/分钟，AI API 默认 `20` 次/分钟。
- `SecurityAuditFilter` 会做路径规范化、拒绝路径遍历并记录安全审计日志。
- `AccountController` 覆盖设备列表、登录日志、安全事件、隐私设置、导出、停用和永久删除。
- `PrivacyController` 提供差分隐私统计和预算报告，底层依赖 `DifferentialPrivacyEngine`。

## AI 与后台任务

### 八大 Edge AI 子系统

1. `SentimentAnalyzer`
2. `ContentModerator`
3. `EmotionPulseDetector`
4. `FederatedLearner`
5. `EdgeDifferentialPrivacy`
6. `HNSWIndex`
7. `ModelQuantizer`
8. `EdgeNodeMonitor`

### 上层 AI 能力

- `AIService`：情感分析、内容审核、对话生成、嵌入向量。
- `RecommendationEngine`：协同过滤、内容推荐、探索策略。
- `EmotionResonanceEngine`：语义相似、DTW 轨迹、时间衰减、多样性奖励。
- `DualMemoryRAG`：湖神双记忆对话与情绪洞察。
- `ResonanceSearchService`：向量召回和共鸣结果拼装。
- `LakeGodGuardianService`：零互动内容巡检和自动关怀。

### EdgeAIController 能力

- `/api/edge-ai/status`
- `/api/edge-ai/metrics`
- `/api/edge-ai/analyze`
- `/api/edge-ai/moderate`
- `/api/edge-ai/emotion-pulse`
- `/api/edge-ai/federated/aggregate`
- `/api/edge-ai/privacy-budget`
- `/api/edge-ai/vector-search`
- `/api/edge-ai/vector-insert`
- `/api/edge-ai/emotion-sample`

### 其余 AI 入口

- `RecommendationController`
- `VectorSearchController`
- `GuardianController`

## 实现约束

- 控制器只做鉴权、参数校验和响应封装。
- 业务编排收敛在 application/service。
- 写链成功后才广播事件。
- 集合接口显式返回总数。
- AI、推荐、共鸣失败显式暴露。

## 性能说明

- PASETO 密钥读取已缓存。
- token 验证路径只解析一次 JSON payload。
- WebSocket 鉴权成功和错误消息使用最小 JSON 载荷。
- 现网基准见 [../docs/06_测试验证与压测手册.md](../docs/06_测试验证与压测手册.md)。

## 环境变量分组

### 服务监听

- `SERVER_HOST`
- `SERVER_PORT`
- `SERVER_THREADS`
- `LOG_LEVEL`
- `HEARTLAKE_CONFIG_PATH`
- `HEARTLAKE_DOCUMENT_ROOT`
- `HEARTLAKE_UPLOAD_PATH`

### 数据库与缓存

- `DB_HOST`
- `DB_PORT`
- `DB_NAME`
- `DB_USER`
- `DB_PASSWORD`
- `DB_POOL_SIZE`
- `REDIS_HOST`
- `REDIS_PORT`
- `REDIS_PASSWORD`
- `REDIS_DB`

### 认证与公开入口

- `PASETO_KEY`
- `ADMIN_USERNAME`
- `ADMIN_PASSWORD`
- `ADMIN_PASETO_KEY`
- `ADMIN_PASSWORD_HASH`
- `CORS_ALLOWED_ORIGIN`
- `PUBLIC_API_URL`
- `PUBLIC_WS_URL`
- `PUBLIC_QUIC_URL`

### AI 与后台任务

- `AI_PROVIDER`
- `AI_API_KEY`
- `AI_BASE_URL`
- `AI_MODEL`
- `EDGE_AI_MODEL_PATH`
- `EDGE_AI_VOCAB_PATH`
- `ENABLE_LAKE_GOD_GUARDIAN`
- `ENABLE_EMOTION_TRACKING`
- `ENABLE_USER_FOLLOWUP`
- `ENABLE_WS_HEARTBEAT`

## 相关手册

- [../docs/04_技术实现全景手册.md](../docs/04_技术实现全景手册.md)
- [../docs/05_API接口全量清单.md](../docs/05_API接口全量清单.md)
- [../docs/06_测试验证与压测手册.md](../docs/06_测试验证与压测手册.md)
- [../backend/migrations/README.md](../backend/migrations/README.md)
- [../backend/models/README.md](../backend/models/README.md)
