# 0.4.0 → 0.6.0 最终集成验收

* 验收时间：2026-11-02
* 范围：`v0.4.0`（稳定性基础版）→ `v0.4.1`（体验精修版）→ `v0.5.0`（回忆体验增强版）→ `v0.6.0`（数据长期保障版）
* **最终结论：`RELEASE PARTIAL`**
  * 代码 / 测试 / 构建 / 覆盖升级条件：**通过**
  * 真机双端验收、生产网络联调：**NOT TESTED**（无设备连接；生产 `*.supabase.co` 在本机被 TLS RST）
  * 生产数据库：**零变更**（四版本均未新增迁移，未执行任何生产写入）

## 一、四版本一览

| 版本 | versionCode | 主题 | 测试（`flutter test -j 1`） | APK 字节 | SHA-256 |
| --- | --- | --- | --- | --- | --- |
| 0.4.0 | 6400 | 稳定性基础（离线队列 / 草稿 / 幂等写入 / 双端同步） | 744 全绿 | 40,845,284 | `03ec49bf7de8e4d21a62721ebffd1f2730e4c282ea01a8d18b0e4ccc515bc166` |
| 0.4.1 | 6401 | 体验精修（统一状态组件 / 深链失败反馈 / 弹窗可滚动） | 755 全绿 | 40,845,392 | `20532ae52e9136201f646959e86d16bd1380bee3bb1eb9abb2ec1c5cd05c1d4a` |
| 0.5.0 | 6500 | 回忆体验（全局搜索 / 去年的今天 / 纪念日回顾） | 784 全绿 | 40,845,744 | `8bf8fed4475f3ec3da9632f184bd9d3e413aea8aae0fd67b7bab4bc57ddd5af7` |
| 0.6.0 | 6600 | 数据长期保障（私密导出 / 恢复校验 / 同步健康 / 迁移兼容） | 798 全绿 + 1 skip | 40,911,524 | `2956443b4d4a2679739bbdc22af9f4796ab580f5b60b9393c81541e54efc981a` |

四份 APK 均在 `dist/releases/<版本>/`，各含 `SHA256SUMS.txt`、`VERSION.json`、`TEST_SUMMARY.md`、`RELEASE_NOTES.md`。`release-delivery/*` 与 `dist/*.apk` 的历史包 mtime 未变（未被覆盖）。

## 二、跨版本一致性

| 项 | 结果 |
| --- | --- |
| applicationId | `com.peakvision.between_us`，四版一致 |
| 签名证书 | `CN=PeakVision Between Us…`，SHA-256 `61277bce57e38eb049dc525d5ea2b62247099279070ec27ceacb949c0f315b75`，与 0.3.7 起同证书 |
| versionCode 递增 | 6018(0.3.8) < 6400 < 6401 < 6500 < 6600 ✅ |
| 数据库迁移 | 0.4.0–0.6.0 **无新增迁移**；生产 schema 停留在 `20261029000000`（v033） |
| 旧客户端兼容 | 新增字段/接口均为可选消费；`list_daily_qa_history` 等旧 RPC 保留兼容包装 |

## 三、跨版本共享门禁（每版都跑过）

| 门禁 | 证据 |
| --- | --- |
| `flutter analyze` | 四版均 `No issues found!` |
| `flutter test -j 1` | 744 → 755 → 784 → 798（+1 skip） |
| 双端同步 E2E（本地真实 Supabase 栈） | `F:\Between-Us-QA-V2-Work\release\dual_sync.mjs`：**34/34 PASS**（建/改/删同步、评论通知、离线重连、并发 LWW、解绑停止同步、清理 0 残留） |
| 数据可靠性 | 计划/随记/纪念日/评论 四处写入带客户端 id，重放返回 `409/23505` 视为成功；超时后回查行是否落库再决定入队 |
| 隐私安全 | 生产/本地 ACL 与 RLS 复核、Storage 私有策略、缓存按账号+空间隔离、日志无 token/正文 |
| 图片显示规范 | 0.3.9 起单一维度解码；仓库级守卫测试断言 `lib/` 无 `cacheHeight`、`resizeIfNeeded(` 第二参恒 `null` |
| 导出完整性（0.6.0） | 独立 Python 校验器 **13/13 PASS**（`VERIFY=OK`） |

## 四、双真机验收清单（待执行，当前 NOT TESTED）

前置：`C:\Users\<username>\AppData\Local\Android\Sdk\platform-tools\adb.exe`（不在 PATH）。

```powershell
# 0) 确认设备已授权连接
& "C:\Users\<username>\AppData\Local\Android\Sdk\platform-tools\adb.exe" devices -l

# 1) 覆盖安装（保留数据，不做 uninstall / pm clear）
& "C:\Users\<username>\AppData\Local\Android\Sdk\platform-tools\adb.exe" -s <SERIAL> install -r `
  "F:\Between-Us\dist\releases\0.6.0\ShuoYueJi-v0.6.0+6600-arm64-release.apk"

# 2) 或者用既有验收入口（自带序列号校验、只做 install -r、采集截图与日志）
powershell -NoProfile -ExecutionPolicy Bypass -File `
  "F:\Between-Us-QA-V2-Work\release\device_acceptance.ps1" -Serial <SERIAL>
```

手工检查（两台设备各一遍，A=vivo / B=Redmi）：

1. 覆盖安装后**应用数据仍在**（登录态、随记、计划、历史问答）。
2. 登录与情侣绑定：A 建空间发邀请码，B 输入加入，双方头像/昵称正确。
3. 首页：情侣照片不变形、卡片高度与动画不变。
4. 每日问答：两人同题；A 先答 B 看不到；B 答后双方自动解锁（无需手动刷新）。
5. 评论与回复：解锁后可发评论、A 评论 B 实时收到、软删除后显示 `[deleted]` 且回复保留。
6. 计划/随记：新建 → 对方端出现；断网新建 → 恢复网络后自动补同步（同步健康页待同步数回到 0）。
7. 断网重连与后台恢复：飞行模式 30 秒后恢复，首页与问答自动刷新且无重复记录。
8. 历史分页与月历：滚动加载更早、按日期查看、月份切换与「回到今天」。
9. 0.6.0 导出：设置 → 数据与隐私 → 导出数据 → 确认 → 记录条数/校验值/路径；文件管理器中确认两个 JSON 存在。
10. 0.6.0 同步健康：断网写入两条后查看待同步数，恢复网络后手动重试，计数归零。
11. 北京跨日：等待或改系统时间到 00:00 后，确认首页与弹层日期一致（可隔离模拟，需在报告中标注模拟）。
12. 通知深链：点通知进入对应随记/计划并高亮；内容已删除时出现「这条内容已被删除或暂时不可见」。

任一项未在真机验证 → 该项在发布报告中必须标 **PARTIAL / NOT TESTED**，不得宣称通过。

## 五、未覆盖项与风险

1. **真机（vivo/Redmi）全部项目 NOT TESTED**：无设备连接，四版都未做过覆盖安装验证。
2. **生产网络联调未执行**：本机到 `jkkwbguoslsndjepcrlw.supabase.co` 的 TLS 握手被 RST（`api.supabase.com` 可达），Phase 5 生产写入路径仍未验证。
3. **导出范围有限**：仅随记 + 计划；评论/纪念日/每日问答未纳入。
4. **完整性校验非密码学**（FNV-1a/64）；无压缩、无加密归档（缺 `archive` 依赖）。
5. **图片上传计数**：同步健康中心默认注入源显示 0，未接 `CoverUploadQueue`。
6. **0.5.0 未做**：时间线「快速定位某天」、大数据量搜索压测。
7. **长期运行**：四版均未做 8 小时以上挂机/内存曲线的真机观测。

## 六、发布建议

* 可以对外分发的条件：完成第四节双真机清单 1–11 项，并把结果回填到本文件（真机通过才可把 `RELEASE PARTIAL` 提升为 `RELEASE READY`）。
* 如需先小范围内测：建议只发 `0.6.0`（versionCode 6600 可覆盖 0.3.8 及之后所有版本），不必逐版分发 0.4.x/0.5.0。
* 生产数据库无需任何动作；`v031/v032/v033` 已上线并验证，0.4.0–0.6.0 不引入迁移。

## 七、证据索引

| 产物 | 路径 |
| --- | --- |
| 四版本 APK 与交付信息 | `dist/releases/0.4.0|0.4.1|0.5.0|0.6.0/` |
| 路线图 | `docs/agent_handoff/releases/ROADMAP_040_TO_060.md` |
| 各版报告 | `docs/agent_handoff/releases/RELEASE_040_REPORT.md`、`RELEASE_041_REPORT.md`、`RELEASE_050_REPORT.md`、`RELEASE_060_REPORT.md` |
| 双端同步 E2E | `F:\Between-Us-QA-V2-Work\release\dual_sync.mjs`（34 项） |
| 导出独立校验 | `F:\Between-Us-QA-V2-Work\release\verify_export.py` + `verify_export.log` |
| 导出样例 | `F:\Between-Us-QA-V2-Work\release\export-sample\exports\20261102-123000` |
| 真机验收入口 | `F:\Between-Us-QA-V2-Work\release\device_acceptance.ps1` |

## 已由 Phase 5 总验收取代

本文件的结论（`RELEASE PARTIAL`）保留为四版本交付时点记录。之后执行的完整验收（六版本覆盖升级实测、双端同步复跑、导出上限审计、真机与生产门禁状态）见
`docs/agent_handoff/releases/FINAL_060_ACCEPTANCE.md`，其结论同样为 `RELEASE PARTIAL`，但给出逐项 PASS/FAIL/BLOCKED/NOT TESTED 与实测证据。
