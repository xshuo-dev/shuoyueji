# 正式 Android APK 交付记录（0.3.1，2026-10-25）

状态：**已构建、已验签、可安装；未公开分发。** 真机体验由用户自行完成。

## 1. 交付产物

| 项 | 值 |
|---|---|
| 路径 | `F:\Between-Us\dist\Shuoyueji-Production-Android-arm64-0.3.1.apk` |
| 大小 | 40,320,891 B |
| SHA-256 | `ec05832d41b5aab2976c60c5e96c4d305254f4045c1f9298bee529cf408701fb` |
| versionName / versionCode | **0.3.1 / 4011**（> 0.3.0+4010；覆盖升级兼容） |
| applicationId | `com.peakvision.between_us` |
| 应用名 | 烁悦纪 |
| 签名证书 SHA-256 | `61277bce57e38eb049dc525d5ea2b62247099279070ec27ceacb949c0f315b75`（与历史正式包一致） |
| 签名 | APK Signature Scheme v2 通过 |
| 云端配置 | 含东京 URL；无 `10.0.2.2`/`127.0.0.1`；无 service_role/sb_secret |

旧 `dist\Shuoyueji-Production-Android-arm64.apk`（0.3.0，`397b225d…68e9`）已被本包取代；旧包保留但请勿分发。

## 2. 本次包含的用户可见变更

- 全站卡片/面板降低不透明度（`PageSurfaceCard`、计划/随记卡、我们页卡片、首页拍立得与天数卡、日期卡），让四境背景更明显透出；文字为深色/浅色高对比配色，未降低可读性。
- 计划与随记新增评论：卡片底部「评论」入口 → 底部评论面板；任一方可发评论，双端实时刷新计数；评论写库有 RLS 与目标校验（不能评论其他情侣空间的条目）；无物理删除，评论 1000 字上限。

## 3. 生产配套

- 迁移 `20261025120000_v030_entry_comments.sql` 已应用生产：**41/41** 迁移，新增 `entry_comments` 表（RLS 3 条策略、目标校验触发器、Realtime publication）。
- 迁移前备份：`F:\between-us-backups\20261025_comments\schema_pre_comments.sql`（SHA-256 `0152d218…1fe5`）、`data_pre_comments.sql`（SHA-256 `e6ec0b89…1897`）。
- 数据完整性：迁移前后既有 public 表 COPY 行数 0 变化；新表 0 行（等待真实评论）。

## 4. 构建说明

Flutter 3.47 在 release 构建时错误地把 `dev_dependency: integration_test` 注册进 `GeneratedPluginRegistrant.java`，导致 release 编译失败。本次构建采用：构建前临时移除 `integration_test` dev 依赖 → 构建 → 恢复 `pubspec.yaml` 并 `pub get`。APK 产物未包含该测试插件；仓库中 `integration_test` 仍保留供测试使用。

## 5. 工程质量门禁

- `flutter analyze`：No issues
- `flutter test -j 1`：**617 PASS / 0 SKIP / 0 FAIL**

## 6. 未测试事项

- 真机安装与体验：**NOT TESTED**（用户自行安装）。
- 生产双账号评论/实时同步、生产 RLS 行为越权测试：**NOT TESTED**（无隔离生产测试账号；本地已完成发表评论与读取的流程验证，生产结构已核验）。
- 已使用本地模拟器验证：透明卡片显示、计划评论面板、评论写入本地库成功、评论在面板中回显。

---

## 7. 0.3.2 更新（2026-10-25 晚，更高透明度 + 更明显动效）

用户要求“透明度继续增加、背景动态更明显”，已更新：

| 项 | 值 |
|---|---|
| 路径 | `F:\Between-Us\dist\Shuoyueji-Production-Android-arm64-0.3.2.apk` |
| 大小 | 40,320,891 B |
| SHA-256 | `b46aa86bbe43804cf239ce28529b860f124b7e86872eeaa46a345011cee12a01` |
| versionName / versionCode | **0.3.2 / 4012** |
| 签名证书 | 与历史正式包一致（`61277bce…5b75`） |
| 配置扫描 | 含东京 URL；无本地地址、无 service_role/secret |

本次变更：卡片/面板进一步降低不透明度（共享卡片 0.72/0.66，计划/随记与我们页 0.68，日历头/月卡 0.48/0.62，首页拍立得 0.72、天数卡 0.78/0.70）；同时增强已有动态层：玫瑰花瓣 20 片更大更亮、枫叶 11 片、日历月光/波纹/倒影增强、星河 36+14 颗星与 6 次/分钟不规则流星。动态资源仍为独立图层，不重绘背景静态图。

门禁：`flutter analyze` 干净；`flutter test -j 1` **617 PASS**（ambient 金色基线已按本次有意视觉调整重新生成）。真机体验仍 **NOT TESTED**。

---

## 8. 0.3.3 更新（2026-10-25 深夜，主页伴侣新内容提醒）

| 项 | 值 |
|---|---|
| 路径 | `F:\Between-Us\dist\Shuoyueji-Production-Android-arm64-0.3.3.apk` |
| 大小 | 40,320,891 B |
| SHA-256 | `b41ea420233b784dd56cc610200a83be0655b41348932152acce260ad63a282a` |
| versionName / versionCode | **0.3.3 / 4013** |
| 签名证书 | 与历史正式包一致 |
| 配置扫描 | 含东京 URL；无本地地址、无 service_role/secret |

新增「对方新内容提醒」：伴侣新写的计划 / 随记 / 评论，在首页顶部显示“TA 新写了 N 条内容 + 最新预览”，点击跳转到计划笔记并标记已读；按设备本地保存已读时间，不跨设备同步已读状态。日历详情卡也进一步降低不透明度。

门禁：`flutter analyze` 干净；`flutter test -j 1` **620 PASS**。真机体验 **NOT TESTED**。


