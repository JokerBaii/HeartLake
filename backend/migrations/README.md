# 数据迁移说明

`backend/migrations/` 当前负责数据库结构和基础数据变更。

## 当前执行方式

```bash
psql "$DATABASE_URL" -f backend/migrations/<file>.sql
```

## 当前迁移清单

### 基础域模型

- `001_users.sql`
- `002_stones.sql`
- `003_social.sql`
- `004_interactions.sql`

### AI、关怀与后台

- `005_ai_system.sql`
- `006_guardian.sql`
- `007_admin.sql`
- `008_notifications.sql`
- `009_consultation.sql`
- `010_data_export.sql`

### 契约补齐与性能治理

- `011_performance_schema_hardening.sql`
- `012_users_username_compat.sql`
- `013_schema_fixes.sql`
- `014_stones_embedding_vector.sql`
- `015_runtime_schema_hotfix.sql`
- `016_admin_runtime_tables.sql`
- `017_account_schema_alignment.sql`
- `018_user_identity_contract.sql`
- `019_feature_contract_completion.sql`
- `020_query_path_index_tuning.sql`
- `021_auth_refresh_sessions.sql`
- `022_persistent_conversations.sql`
- `023_device_binding.sql`
- `024_account_lifecycle.sql`

部署会话即时撤销版本前执行 024。旧停用账号从 updated_at 回填停用时间，没有该时间的从迁移时计起。未携带会话 ID 的旧访问令牌需通过有效刷新令牌换新，或重新登录。

部署设备绑定版本前先备份并执行 023。旧设备号重复时仅保留排序首位的绑定，其余账号需通过恢复密钥重新绑定。

部署新版会话服务前请先执行 022。仍有效的纸船联系人和匿名会话将取消到期时间，已关闭或已过期的记录不会重新开放。

## 当前数据域

### 用户与身份

- `users`
- `user_similarity`
- `user_sessions`
- `login_logs`
- `security_events`
- `user_privacy_settings`
- `user_blocks`
- `data_export_tasks`

### 内容与互动

- `stones`
- `stone_embeddings`
- `ripples`
- `paper_boats`
- `notifications`

### 关系与消息

- `friends`
- `temp_friends`
- `friend_messages`
- `connections`
- `connection_messages`

### AI、情绪与推荐

- `lake_god_messages`
- `user_emotion_history`
- `user_interaction_history`
- `emotion_tracking`
- `resonance_points`
- `edge_ai_inference_logs`
- `federated_learning_rounds`
- `differential_privacy_budget`
- `community_emotion_snapshots`
- `edge_nodes`
- `vector_index_metadata`

### 管理、关怀与增值

- `admin_users`
- `sensitive_words`
- `operation_logs`
- `reports`
- `moderation_logs`
- `broadcast_messages`
- `consultation_sessions`
- `consultation_messages`
- `vip_privileges`
- `vip_privilege_usage`
- `high_risk_events`
- `admin_interventions`

## 当前重点索引

- `stones(status, created_at)`
- `stones(status, mood_type, created_at)`
- `paper_boats(stone_id)`
- `paper_boats(sender_id)`
- `paper_boats(receiver_id)`
- `temp_friends(user1_id)`
- `temp_friends(user2_id)`
- `temp_friends(expires_at)`
- `friend_messages(sender_id, receiver_id, pair_created)`
- `notifications(user_id, is_read, created_at)`
- `consultation_messages(session_id, created_at)`
- `reports(status, created_at)`
- `user_sessions(refresh_token_hash, refresh_expires_at)`

## 当前要求

- 迁移只写结构和基础数据
- 已上线表结构变更前先核对代码引用
- 新字段需要同步更新模型和接口文档
- 删除列前先完成代码清理
- 迁移说明、接口说明和运行时代码必须一起更新
