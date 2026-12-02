# 烁悦纪 v0.4.0 → v0.6.0 升级路线与执行口径

本文件记录四个版本的连续升级计划、实际执行顺序、每版门禁口径与不可跨越的红线。
后续 `RELEASE_040_REPORT.md` / `RELEASE_041_REPORT.md` / `RELEASE_050_REPORT.md` /
`RELEASE_060_REPORT.md` / `FINAL_INTEGRATION_ACCEPTANCE.md` 均以本文件的版本边界为准。

- 起始基线：`0.3.9+4019`（图片比例修复版），本地 `master` 未提交改动约 116 项，全部保留。
- 生产技术栈：Flutter / Supabase Auth / PostgreSQL + RLS / Storage / Realtime / Android。
- 生产项目 `jkkwbguoslsndjepcrlw`；applicationId `com.peakvision.between_us`；签名 `between-us-release.jks`。
- 交付目录：`dist/releases/<版本>/`；报告目录：`docs/agent_handoff/releases/`。

## 一、版本边界

| 版本 | 主题 | 关键交付 |
| --- | --- | --- |
| v0.4.0 | 稳定性基础版 | 离线写入队列（幂等重放）、随记草稿恢复、写入超时校验、双端同步实测、异常恢复与安全审计 |
| v0.4.1 | 体验精修版 | 统一 Loading/Empty/Error/Offline/Saving 状态组件、逐页交互统一、通知深度跳转、图片操作反馈 |
| v0.5.0 | 回忆体验增强版 | 全局搜索（随记 + 计划）、时间线年月/类型筛选、去年的今天、纪念日回顾入口 |
| v0.6.0 | 数据长期保障版 | 主动导出（含 manifest 与校验）、恢复验证、同步健康中心、升级兼容矩阵 |

## 二、执行顺序（不可跳跃）

审计基线 → v0.4.0 开发 → 测试 → 独立 APK → v0.4.1 开发 → 测试 → 独立 APK →
v0.5.0 开发 → 测试 → 独立 APK → v0.6.0 开发 → 测试 → 独立 APK → 最终集成验收。

后续版本一律基于前一版本已验证的代码，不另起分支、不复制代码树。

## 三、每版质量门禁

1. `flutter analyze` 必须 `No issues found!`。
2. `flutter test -j 1` 必须全绿，且记录真实用例总数（不得使用历史数字）。
3. 新增能力必须有对应自动化测试；仅靠手工验证的能力在报告中标注 PARTIAL。
4. 隔离环境（本地 Supabase 栈 `http://127.0.0.1:54321`）验证服务端行为，不触碰生产数据。
5. 每版独立 APK，`versionCode` 严格递增，`applicationId` 与证书指纹不变。
6. APK 产出后记录 `SHA-256` / `versionName` / 实际 `versionCode` / 证书指纹 / 体积。
7. 真机未连接时一律记录 `NOT TESTED`，禁止把模拟器或 widget test 结果写成真机通过。

## 四、versionCode 规划

历史实测最高为 `0.3.8` 的 **6018**（arm64 split），故 0.4.x 起统一抬到 64xx：

| 版本 | versionName | versionCode |
| --- | --- | --- |
| v0.4.0 | 0.4.0 | 6400 |
| v0.4.1 | 0.4.1 | 6401 |
| v0.5.0 | 0.5.0 | 6500 |
| v0.6.0 | 0.6.0 | 6600 |

`0.4.0+6040` 的早期 RC 已废弃（低于 0.3.8 的 6018 会造成升级倒挂），本路线统一改用 6400 起。

## 五、安全红线（四版通用）

- 不删除真实用户数据、不改生产用户记录、不执行生产数据库迁移。
- 不关闭 RLS；不把私密图片或未解锁答案暴露给第三方或导出到未授权位置。
- 不覆盖历史 APK、不卸载现有 App、不清除设备数据、不自动提交 Git。
- 不伪造测试结果；阻塞项（需生产迁移、需真机授权、需破坏性操作）单独记录并在其余部分继续推进。

## 六、当前进度（2026-11-02 全部完成）

- [x] 基线审计（依赖、目录、未提交改动、历史 APK versionCode）
- [x] v0.4.0 稳定性：离线写入队列 `lib/data/write_outbox.dart`、草稿恢复 `lib/data/composer_draft_store.dart`、四处写入幂等（计划/随记/纪念日/评论）、双端同步 34 项实测、APK `6400`（744 测试）
- [x] v0.4.1 体验精修：`lib/shared/widgets/page_states.dart` 统一状态组件、历史页接入、深链目标缺失反馈、12 个弹窗可滚动、APK `6401`（755 测试）
- [x] v0.5.0 回忆体验：`lib/features/search/memory_search.dart` + `memory_search_screen.dart` 全局搜索、`lib/features/memories/on_this_day.dart` 去年的今天、纪念日回顾入口、APK `6500`（784 测试）
- [x] v0.6.0 数据长期保障：`lib/data/data_export.dart` 私密导出、`export_flow.dart` + `data_export_screen.dart`、`sync_health.dart` + `sync_health_screen.dart` 同步健康、设置页两个入口、APK `6600`（798 测试 + 1 skip，导出独立校验 13/13）
- [x] 最终集成验收：`FINAL_INTEGRATION_ACCEPTANCE.md`（结论 `RELEASE PARTIAL`）
- [x] Phase 5 总验收：`FINAL_060_ACCEPTANCE.md`（0.6.0：8 PASS / 3 FAIL / 2 BLOCKED / 1 NOT TESTED，结论 `RELEASE PARTIAL`）
- [x] v0.6.1 定向修复：导出分页（`lib/data/export_pager.dart`）、五类数据源（`lib/data/export_data_source.dart`）、导出格式 v2 + sha256、恢复校验 `tools/restore_verify.mjs`（30/30 PASS）、`dual_sync.mjs` 订阅就绪探测（38/38 ×4）、APK `6601`（805 测试 + 1 skip）
- [ ] 真机双端验收（vivo / Redmi）—— 无设备，**NOT TESTED**，执行清单见 `FINAL_INTEGRATION_ACCEPTANCE.md` 第四节
