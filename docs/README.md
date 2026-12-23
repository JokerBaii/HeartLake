# 文档索引

这套文档只写 HeartLake 的现行实现。地址、命令、接口和性能指标都以云端部署事实为准。

## 云端信息

- 公网入口：`https://121.41.195.165/heartlake`
- API：`https://121.41.195.165/heartlake/api`
- 管理后台：`https://121.41.195.165/heartlake/admin/`
- WebSocket：`wss://121.41.195.165/heartlake/ws/broadcast`
- 云端仓库目录：`/root/HeartLake`

## 阅读顺序

1. [仓库入口 README](../README.md)
2. [新手入门指南](00_新手入门指南.md)
3. [本地启动与运行手册](01_本地启动与运行手册.md)
4. [API 与实时链路手册](02_API与实时链路手册.md)
5. [技术实现全景手册](04_技术实现全景手册.md)
6. [后端说明](../backend/README.md)
7. [移动端说明](../frontend/README.md)
8. [管理端说明](../admin/README.md)
9. [数据迁移说明](../backend/migrations/README.md)
10. [模型资源说明](../backend/models/README.md)
11. [API 接口全量清单](05_API接口全量清单.md)
12. [测试验证与压测手册](06_测试验证与压测手册.md)
13. [上线检查清单](10_上线检查清单.md)
14. [Ubuntu 2C2G 部署手册](deploy-ubuntu-2c2g.md)

## 文档清单

- [00_新手入门指南.md](00_新手入门指南.md)
- [01_本地启动与运行手册.md](01_本地启动与运行手册.md)
- [02_API与实时链路手册.md](02_API与实时链路手册.md)
- [03_端到端测试与故障排查手册.md](03_端到端测试与故障排查手册.md)
- [04_技术实现全景手册.md](04_技术实现全景手册.md)
- [05_API接口全量清单.md](05_API接口全量清单.md)
- [06_测试验证与压测手册.md](06_测试验证与压测手册.md)
- [07_编码与注释规范.md](07_编码与注释规范.md)
- [08_参考文献.md](08_参考文献.md)
- [09_架构修补与性能治理方案.md](09_架构修补与性能治理方案.md)
- [10_上线检查清单.md](10_上线检查清单.md)
- [deploy-ubuntu-2c2g.md](deploy-ubuntu-2c2g.md)

## 配套代码手册

- [../backend/README.md](../backend/README.md)
- [../frontend/README.md](../frontend/README.md)
- [../admin/README.md](../admin/README.md)
- [../backend/migrations/README.md](../backend/migrations/README.md)
- [../backend/models/README.md](../backend/models/README.md)

## 文档约束

- 只写可用能力和现行限制。
- 不写历史版本和迁移叙述。
- 文档内链统一使用相对路径。
- 云端事实和仓库事实必须一致。
