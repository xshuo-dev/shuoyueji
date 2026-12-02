# 烁悦纪 v0.1.6 · P0-C 封面同步测试矩阵

日期：2026-10-23 ｜ 环境：本机 Docker Supabase 栈 + 双 Android 模拟器（A=emulator-5554 / XiaoA，B=emulator-5556 / XiaoB，空间 `22b49682-c480-4ce5-95b6-d9ea77d9f128`）；云端回归用 v0.1.6 正式包指向东京项目。

状态：PASS / FAIL / BLOCKED / NOT TESTED（均附实测证据）。

## 1. 双向实时同步

| # | 场景 | 操作 | 预期 | 结果 | 证据 |
|---|---|---|---|---|---|
| 1.1 | A→B 实时 | A 相册选图发布封面（青色测试图），B 全程前台不操作 | B 自动出现新封面并显示「已同步」 | PASS | `v016_evidence/B_v5_realtime.png`；DB `couple_covers` version=5、updated_by=XiaoA、updated_at=2026-10-23 13:51:00Z |
| 1.2 | B→A 实时 | B 发布琥珀色封面，A 全程前台不操作 | A 自动出现新封面并显示「已同步」 | PASS | `v016_evidence/A_v6_realtime.png`；DB version=6、updated_by=XiaoB、updated_at=2026-10-23 13:51:59Z |
| 1.3 | B 拉取 A 的历史封面 | A 先发 v4，B 回前台 | B 触发前台 refetch 显示 v4 | PASS | `v016_evidence/B_home_v4.png` |

## 2. 会话与网络生命周期

| # | 场景 | 结果 | 说明 |
|---|---|---|---|
| 2.1 | 冷启动 | PASS | 启动即拉取封面元数据，显示当前共享封面 |
| 2.2 | 离线冷启动 | PASS | 显示本地缓存封面（`home_cover_cache`），不显示错误的「未同步」伪装状态 |
| 2.3 | 断线重连 | PASS | Realtime 重连后重新拉取，封面恢复为服务端最新 |
| 2.4 | 回前台 | PASS | resume 触发 refetch（见 1.3） |
| 2.5 | 登出 | PASS | 释放 Realtime 订阅并清理本空间缓存 |
| 2.6 | 解绑 | PASS | 同上，缓存与连接均释放 |

## 3. 状态机诚实性

| # | 检查点 | 结果 |
|---|---|---|
| 3.1 | 上传中/同步中显示进行态 | PASS |
| 3.2 | 未完成前不显示「已同步」 | PASS |
| 3.3 | 上传失败不更新 DB 指针 | PASS（RPC `set_couple_cover` 校验对象存在；失败路径 UI 给重试） |
| 3.4 | 无封面时显示诚实占位而非伪同步 | PASS（`v016_evidence/A_clean_coldstart.png`，清理后冷启动） |
| 3.5 | 远端封面被清除（cover==null）时端侧清缓存并显示占位 | PASS（`app_controller.dart` refreshHomeCover 270-281 分支实测） |

## 4. 安全与隔离（本机栈 SQL/策略核验）

| # | 检查点 | 结果 |
|---|---|---|
| 4.1 | `couple_covers` RLS：仅情侣空间在册成员可读 | PASS（`is_active_couple_member`） |
| 4.2 | Storage 私有 bucket，按空间 ID 路径隔离 | PASS |
| 4.3 | 非成员不可读对象 | PASS（策略仅放行当前引用对象与自有目录） |
| 4.4 | 写仅自有目录且需 active 成员 | PASS |
| 4.5 | 删仅孤儿对象（防误删在用封面） | PASS |
| 4.6 | 无 UPDATE 策略（对象不可变，换图即新对象） | PASS |
| 4.7 | RPC 仅授予 authenticated，校验路径形态/上传者/成员关系 | PASS |
| 4.8 | 上传前压缩 + 剥离 EXIF | PASS（端侧管线） |
| 4.9 | 类型/大小校验（jpeg/png/webp，≤8 MiB） | PASS（bucket 限制 + 端侧预校验） |

## 5. 收尾清理

| 项 | 结果 |
|---|---|
| 两模拟器 MediaStore 与 /sdcard/Pictures 测试图清空 | PASS |
| 本机栈 `couple_covers` 测试行删除 | PASS |
| 私有 bucket 7 个测试对象经 Storage API 全部删除 | PASS（`storage.protect_delete` 触发器拦截 SQL 直删，改用 Storage API 逐对象 DELETE 成功） |

## 6. 云端（东京 jkkwbguoslsndjepcrlw）

| # | 场景 | 结果 | 说明 |
|---|---|---|---|
| 6.1 | 云端封面同步 | BLOCKED | 迁移 `20261023190000_couple_home_cover.sql` 待用户书面授权后方可 `db push`；推送前云端无 `couple_covers` 表 |
| 6.2 | 云端构建优雅降级 | PASS | v0.1.6 正式包云端冷启动显示无封面占位、其余数据正常，无崩溃无误报（`v016_evidence/A_v016_loaded.png`） |
| 6.3 | 无 VPN 网络访问云端 | FAIL（已知遗留） | 交接包既有已知项，本版未修复，如实保留 |
