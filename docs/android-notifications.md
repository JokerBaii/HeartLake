# 心湖 Android 消息通知

## 如何在后台收消息

1. 进入「消息提醒」，打开顶部的「后台接收」，按系统提示允许通知。
2. 确认页面显示「服务运行中」，通知栏出现「心湖 · 后台接收」。按 Home 键或从底部上滑回桌面即可，也可以锁屏。
3. 如只有图标没有横幅，点「收不到消息？查看本机设置」或「检查系统通知设置」，检查悬浮与锁屏权限。系统设置返回后，心湖会重新读取服务和通知权限状态。
4. 如锁屏后收不到消息，按本机提示检查心湖的电池或应用启动管理设置。各品牌菜单名称随系统版本变化，无需关闭全局省电保护。
5. 随时可在原处关闭开关。强行停止应用会中断接收，重新打开心湖后请检查开关。

## 当前实现

- 后端把私信、涟漪、纸船和对应通知写进同一条 PostgreSQL 语句，提交后向收件人发出 `new_notification`。私信提醒不含正文。
- 前台由 Flutter 展示应用内提示。用户开启后台接收后，[flutter_foreground_task 9.2.2](https://pub.dev/packages/flutter_foreground_task/versions/9.2.2) 启动独立引擎，通过心湖自己的 WebSocket 接收事件。状态通知使用低重要性频道，消息使用高重要性频道。后台接收会增加耗电和连接数，切换账号或退出时停止。
- 手机断网、系统限制运行或强行停止应用时，可能无法即时弹窗。首次连接建立基线，不提醒历史消息。重连时检查最近 50 条通知，多条新增消息合并为一次提醒。按会话保留最多 128 个通知编号用于去重，未在此缓存中保存正文。更早的消息可以在消息中心继续加载。应用没有获得厂商系统推送权限。
- 时间统一以数据库记录为准。旧记录的无效日期在读取时隐藏，不用当前时间代替。

## 个人开发者试接华为 Push Kit

1. 使用个人账号登录 [AppGallery Connect](https://developer.huawei.com/consumer/cn/service/josp/agc/index.html)，按控制台要求完成实名认证，创建 Android 项目和应用「心湖」。
2. Android 包名为 `com.heartlake.heart_lake`。本次正式 APK 的签名证书 SHA-256 指纹为
   `6B:7B:95:05:06:2F:F4:CF:EF:7D:63:E7:0B:AA:5A:3B:3E:10:0A:89:6C:11:CA:1D:2C:6F:30:43:56:15:57:3B`。
   若应用商店重新签名，需核对实际分发 APK 的证书。
3. 在项目设置中按[华为配置说明](https://developer.huawei.com/consumer/cn/doc/HMScore-Guides/android-config-agc-0000001050170137/)开通推送，下载 agconnect-services.json。服务端凭据只存放在服务器密钥配置中，不上传到仓库、不发到聊天、不编入 APK。
4. 后续需接入 HMS 客户端、按登录会话绑定和撤销设备令牌、后端发送与去重、真机测试。按[华为分类标准](https://developer.huawei.com/consumer/cn/doc/hmscore-guides/message-classification-0000001149358835/)区分符合条件的好友聊天、互动和系统提醒。实际开通权限、分类与额度以控制台审核为准。

[厂商参数与上架条件对照](https://docs.jiguang.cn/jpush/client/Android/android_3rd_param) · [小米推送服务](https://dev.mi.com/xiaomihyperos/ability/mipush) · [Android 通知渠道](https://developer.android.com/design/ui/mobile/guides/home-screen/notifications?hl=zh-cn)

## Android 1.0.8 更新策略

[构建 12 的发布清单](releases/android-1.0.8.json)记录了本次正式包的摘要与强制更新配置。发布脚本支持 `--force` 和 `--min-build 12`。更新检查先比较构建号，已安装构建 12 的设备不会被要求重复安装同一版本。

从 1.0.8 开始，客户端启动时会检查强制更新。1.0.7 的更新页面不识别这两个参数，用户仍需手动更新。离线或请求失败时，启动检查会跳过本次提示。
