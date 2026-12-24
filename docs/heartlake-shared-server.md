# 共享服务器运行说明

当前后端入口为 `https://121.41.195.165/heartlake/api`，WebSocket 入口为 `wss://121.41.195.165/heartlake/ws/broadcast`。[管理后台](https://121.41.195.165/heartlake/admin/) 使用相同前缀。

## 运行环境

Ubuntu 24.04 的 Nginx 在 HTTP server 中包含 `deploy/nginx/heartlake-http.conf`，在 HTTPS server 中包含 `deploy/nginx/heartlake-shared.conf`。PostgreSQL 16（含 vector 扩展）、Redis 与后端只监听回环地址。独立的 heartlake 数据库已应用 001 至 026。凭证仅存放在服务器 `/etc/heartlake.env` 与受限的 `/opt/heartlake/config.json`。不要将这些文件提交到仓库。

服务使用 `deploy/systemd/heartlake.service`，运行目录为 `/opt/heartlake`。Release 二进制与构建环境配套的 x86-64 运行库及加载器一起部署在应用目录，未替换系统库。升级时请成套更新，保留可回滚版本。已开启 CPU ONNX 本地情绪推理，配置单线程和单个模型实例。开启后程序会将 HTTP 工作线程提升至 4。服务内存软限制为 384 MiB，硬限制为 512 MiB。自动守护、情绪追踪、自动跟进仍关闭，未配置外部模型。

服务器 `/etc/heartlake.env` 中的推理参数如下。部署前将模型及匹配的词表放入对应目录。用户认证后向 `/heartlake/api/edge-ai/analyze` 提交 `{"text":"今天心情很好","prefer_onnx":true}`，本次正向和负向样例的 method 均为 `dual_route_onnx_ensemble`。

```ini
EDGE_AI_ENABLED=true
EDGE_AI_ONNX_ENABLED=true
EDGE_AI_ONNX_THREADS=1
EDGE_AI_ONNX_SESSION_POOL=1
EDGE_AI_MODEL_PATH=/opt/heartlake/models/sentiment_zh.onnx
EDGE_AI_VOCAB_PATH=/opt/heartlake/models/vocab.txt
```

Docker Compose 是另一种独立部署方式。

```bash
systemctl status heartlake
journalctl -u heartlake -n 50
curl -fsS http://127.0.0.1:18088/api/health/detailed
curl -fsS https://121.41.195.165/heartlake/api/health/detailed
```

## 管理端

在 admin 目录下执行以下命令，将 dist 下的内容同步至服务器 /opt/heartlake/admin/。后台使用相对路径，浏览器通过 WSS 接收实时消息。管理员通过服务端环境变量 ADMIN_USERNAME、ADMIN_PASSWORD_HASH 配置。

```bash
VITE_API_BASE_URL=/heartlake/api VITE_WS_URL=/heartlake/ws/broadcast npm run build -- --base=/heartlake/admin/
```

## Android 更新

正式客户端使用 HTTPS 和 WSS。所有心湖 HTTP 请求都重定向至 HTTPS，更新清单及 APK 只通过 HTTPS 提供。当前个人页打开时静默检查，点击“检查更新”可查看说明并下载。授权安装后应用会继续打开系统安装页，用户仍需确认。更新地址默认跟随 API，可用 `ANDROID_UPDATE_URL` 编译参数独立指定。没有发布清单时 Nginx 返回 204。

发布前配置 `frontend/android/key.properties`，每次使用相同的正式签名并递增构建号。示例命令在仓库根目录运行，版本号按实际发布修改。

```bash
(cd frontend && flutter build apk --release --build-name=1.0.1 --build-number=2)
python3 scripts/prepare-android-update.py frontend/build/app/outputs/flutter-apk/app-release.apk --notes '新增登录设备管理'
scp deploy/updates/heartlake-2.apk root@121.41.195.165:/opt/heartlake/updates/
scp deploy/updates/android.json root@121.41.195.165:/opt/heartlake/updates/android.json.new
ssh root@121.41.195.165 'cd /opt/heartlake/updates && mv android.json.new android.json'
curl -fsS https://121.41.195.165/heartlake/api/app/android.json
```

先上传 APK 再切换清单。保持旧包可用，避免打断正在下载的用户。需要暂停推送时可将清单移出更新目录。

## 排查连接超时

在 GitHub Actions 手动运行 HeartLake public health check，可从另一条网络验证 HTTPS、数据库和 Redis。检查只读取公开健康接口。外网失败时，通过云控制台核对实例状态、安全组和系统资源，再分别检查 Nginx 与本地后端。仅凭外部连接超时无法判断后端进程是否退出。

## 互动与媒体部署

升级前备份数据库，使用 heartlake 角色依次执行 025_friend_message_delivery.sql 和 026_account_export_payload.sql，再替换后端二进制和 Nginx 心湖片段。新字段允许空值，回退旧二进制时保留迁移和文件。上传目录取 Drogon 最终配置，当前位于 /opt/heartlake/public/uploads。数据库备份不含媒体文件。

同机博客和 Maian 应用已停用并关闭自启。Nginx 保留心湖、Plant、独立管理站及 ACME 路径，其他路径返回 404。心湖 IP 证书使用 maian-ip 证书名，保留 maian-certbot-renew.timer 与 /var/www/maian-acme。

## 客户端联调

1.0.2（构建号 3）合并并发登录与令牌刷新。只有服务端明确拒绝刷新时才触发失效处理。湖面在回到前台时重新加载，分页结果必须与当前刷新轮次一致。评论、聊天和石头列表绕过通用 GET 缓存。文本发送失败时，在同一会话页面重试相同草稿会复用消息编号。

1.0.3（构建号 4）在启动页和登录页使用日夜动态湖面。客户端按主题加载 `assets/images/cover_art_day.jpg` 或 `cover_art_night.jpg`，由 Flutter 实时绘制动画。系统要求减少动态效果时展示静态画面。发布前运行 `flutter test test/lake_cover_test.dart`，并核对成品 APK 中的两张图片。

1.0.4（构建号 5）完成全客户端 30 页澄澈湖蓝无卡片改版、全平台应用名统一为中文「心湖」及新版自适应图标；好友聊天接入图片、视频与 Android 原生 AAC（`.m4a`）录音/播放通道（`VoiceChannel.kt` + `RECORD_AUDIO`），所有 `MethodChannel.Result` 回调切回主线程，并兼容后端 `media_url` / `message_type` 附件消息结构。发布前需核对成品 APK 的签名、`application-label:'心湖'`、`RECORD_AUDIO` 权限、自适应图标及两张封面底图。

1.0.5（构建号 6）修复 `AuthService.refreshToken` 在 `whenComplete(() => _refreshRequests.remove(key))` 中返回自身 `Future` 导致已登录用户冷启动永久卡在启动页转圈的问题，并加固 `WebSocketManager.connect` 并发断开时的空指针保护；新增 `test/auth_refresh_test.dart` 回归覆盖。
