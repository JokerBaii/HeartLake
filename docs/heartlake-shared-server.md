# 共享服务器运行说明

当前后端入口为 `http://121.41.195.165/heartlake/api`，WebSocket 入口为 `ws://121.41.195.165/heartlake/ws/broadcast`。原站点继续使用根路径、`/api` 和 `/admin`。这里只部署了心湖后端和更新源，未部署管理前端。旧版直连根路径的客户端需手动安装支持新地址和设备凭证的版本。

## 运行环境

Ubuntu 24.04 的 Nginx 在现有 HTTP server 中包含 `deploy/nginx/heartlake-shared.conf`。PostgreSQL 16（含 vector 扩展）、Redis 与后端只监听回环地址。独立的 heartlake 数据库已应用 001 至 023。凭证仅存放在服务器 `/etc/heartlake.env` 与受限的 `/opt/heartlake/config.json`。不要将这些文件提交到仓库。

服务使用 `deploy/systemd/heartlake.service`，运行目录为 `/opt/heartlake`。Release 二进制与构建环境配套的 x86-64 运行库及加载器一起部署在应用目录，未替换系统库。升级时请成套更新，保留可回滚版本。当前使用双线程，关闭 ONNX、自动守护、情绪追踪和自动跟进，未配置外部模型。Docker Compose 是另一种独立部署方式。

```bash
systemctl status heartlake
journalctl -u heartlake -n 50
curl -fsS http://127.0.0.1:18088/api/health/detailed
curl -fsS http://121.41.195.165/heartlake/api/health/detailed
```

## Android 更新

当前个人页打开时静默检查，点击“检查更新”可查看说明并下载。授权安装后应用会继续打开系统安装页，用户仍需确认。更新地址默认跟随 API，可用 `ANDROID_UPDATE_URL` 编译参数独立指定。没有发布清单时 Nginx 返回 204。

发布前配置 `frontend/android/key.properties`，每次使用相同的正式签名并递增构建号。示例命令在仓库根目录运行，版本号按实际发布修改。

```bash
(cd frontend && flutter build apk --release --build-name=1.0.1 --build-number=2)
python3 scripts/prepare-android-update.py frontend/build/app/outputs/flutter-apk/app-release.apk --notes '新增登录设备管理'
scp deploy/updates/heartlake-2.apk root@121.41.195.165:/opt/heartlake/updates/
scp deploy/updates/android.json root@121.41.195.165:/opt/heartlake/updates/android.json.new
ssh root@121.41.195.165 'cd /opt/heartlake/updates && mv android.json.new android.json'
curl -fsS http://121.41.195.165/heartlake/api/app/android.json
```

先上传 APK 再切换清单。保持旧包可用，避免打断正在下载的用户。需要暂停推送时可将清单移出更新目录。
