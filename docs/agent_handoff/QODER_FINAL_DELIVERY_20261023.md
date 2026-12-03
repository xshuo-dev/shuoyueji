# 烁悦纪 Between Us · 最终接管、集成与交付报告（Qoder，2026-10-23）

> 对应指令：《烁悦纪 Between Us — Qoder 最终接管、集成与交付总控指令》§八「最终交付物清单」12 项。
> 本报告**取代** `QODER_FINAL_DELIVERY.md`（2026-10-22）作为当前交付结论；上一份继续作为 A1 视觉阶段的明细存档。
> 写作标准：只有本机实际跑过并回读结果的才写「✅」；跑不了、没做的**一律标 `未测试`**，不写推测。

---

## 1. 完整源码状态

| 项 | 值 |
| --- | --- |
| 仓库 | `F:\Between-Us` |
| 当前分支 | `master` |
| 代码 HEAD（两个 APK 的构建输入） | `2756a6f044cbea8830695a487688ea362f14c422` |
| 报告 HEAD | `2756a6f` 之后的 `docs:` 提交，不改变任何产物；以 `git log -1` 为准 |
| 与 `origin/master` | **领先多个提交、未推送**（`git rev-list --count origin/master..HEAD` 可复核；按 §三 A3「不推送远程仓库，除非用户明确授权」） |
| 工作树 | 干净，仅两项**刻意保留的未跟踪目录**：`ShuoYueJi_A1_Codex_Kit/`、`docs/design_kit/`（非本轮产出、未逐项审阅，按「不做未审阅的批量 add」不入库） |
| 仓库外备份 | `F:\OpenCode-Handoff-20261023`（§二 要求，未改动） |

---

## 2. 集成说明（Task A）

`integration/opencode-20261023` 的集成工作**在本轮开始前已完成并合入 master**（提交 `45b66ca` 起）。本轮按 §二 要求重新核验了 Git 实况，并发现指令中记录的快照已过期：

| 指令记录的 Git 态 | 实测复核结果 |
| --- | --- |
| `master` 停在 `dc96a09` | 实际已在更靠后的位置，且 A3「合并到 master」已成立 |
| `integration/opencode-20261023` 停在 `7c00b50` | 分支存在，其成果已进 master |
| 4 个未提交的 UI 文件 | 工作树里**没有**这 4 个未提交文件；只有本轮我自己新建的文件 |

已按此事实继续执行，未重复应用任何补丁（全程未使用 `git apply` 重放 `patches/`，未产生重复改动）。

---

## 3. 本轮（Task B）实际改了什么

四个代码提交，全部走「先写失败测试 → 最小实现 → 双模拟器实测」：

| 提交 | 内容 |
| --- | --- |
| `b5cff1b` | 写操作不再静默假成功：`ensureRowWritten` + `PlansNotesWriteRejectedException`，服务端没落行就报错 |
| `8e823e1` | 回到前台时重拉计划/随记（Realtime socket 在 Android 冻结进程期间掉线，且没有补投机制） |
| `bb9c73d` | **方案 A（墓碑化）落地**：两个迁移 + 把 `parsePlans`/`parseNotes` 提到顶层并加 `deleted_at` 过滤 + 4 项新测试 |
| `42b1112` | 修复 `bb9c73d` 暴露的第二个缺陷：删除**成功**却弹「删除失败，请重试」（`plansNotesWriteCopy` 无 success 分支） |

明细见 `QODER_SOFTDELETE_RLS_REVIEW.md` §7、`QODER_UI_BLOCKERS.md` QD-UI-005 / QD-UI-006。

**未做的大规模重构**：§四 B3 列的 ChangeNotifier 生命周期、重复请求、分页、日历滚动性能，本轮只动了经过验证的两处（前台重拉、写结果校验），其余未改。

---

## 4. 功能清单与验证状态

### 4.1 核心业务（§四 B1）

| 功能 | 状态 | 证据 |
| --- | --- | --- |
| 注册 / 密码登录 | ✅ 本机栈实测；⚠️ **云端注册受邮件验证码卡点阻断**（见 §11.1） | 双模拟器登录 XiaoC/XiaoD |
| 情侣配对（创建空间→邀请→接受） | ✅ 云端整条链路此前已跑通 | `between-us-cloud-backend-plan` 记录 |
| 双人信息展示 | ✅ 首页/我们页双头像、昵称、性别符号 | `dist/smoke/qd/f8_home.png`、`f8_us.png` |
| 首页纪念日与天数 | ✅ 「85 天 / 从 2026.07.31」「相识纪念日 281 天倒计时」实时读自云端/本机库 | `f8_home.png`、`f8_home_dark.png` |
| 日历事件（增 + 实时） | ✅ 双机实时订阅已接（`calendar_events`/`cycle_records` stream） | 上一轮实测 |
| 计划：新建 | ✅ C 建 → D **零操作**秒级出现 | `v2_c_created.png` → `v2_d_after_add.png` |
| 计划：删除 | ✅ 修复后双向实时消失，且不再误报失败 | `v2_c_after_del.png`、`v2_d_after_del.png` |
| 随记：新建 | ✅ C 发 → D 端 Realtime 事件先于任何触摸到达 | `v2_note_created`、D 侧 logcat `04:48:18.926 [Realtime] Data changed` |
| 随记：删除 | ✅ 本轮补测：C 删 → D **零操作**空状态恢复；C 无提示条 | `v2_c_note_after_del.png`、`v2_d_note_after_del.png` |
| 图片上传 / 查看 / 同步 | ✅ 跨账号私有图在对方端渲染、双向 ≤2s（上一轮）；本轮回归确认图文随记写入路径未被迁移破坏 | `between-us-note-images` |
| 个人资料 / 设置 | ✅ 入口可达、四页无溢出 | `f8_us.png` |
| 退出与安全管理 | ⚠️ **未测试**：账号注销端到端需伪造 profile 注销态，未获授权执行 | — |
| 数据增删改查 | ✅ 增/查/改/删四路均有设备证据（改=计划状态切换与标题编辑） | `QD-SOFTDELETE-PROBE (edited by C)` |
| 网络错误与重试 | ✅ 写失败如实报错（`b5cff1b`）；断网/回前台场景实测（QD-04） | `QODER_UI_BLOCKERS.md` |

### 4.2 权限门禁（本轮再次实测）

D 端在 C 创建的计划卡上**不显示 ⋯**，无法进入删除流程 —— `v2_d_note_received.png` / 上一轮 `rs_*` 系列复现一致。

---

## 5. `flutter analyze` 结果（最终源码，实测）

```
Analyzing Between-Us...
No issues found! (ran in 13.7s)
```

---

## 6. `flutter test` 全量结果（最终源码，实测）

```
flutter test -j 1
00:55 +329 ~3: All tests passed!
```

- **329 通过 / 3 跳过 / 0 失败**。3 项跳过是 `test/widget_test.dart` 既有的 `skip:true`，未删未改。
- **必须用 `-j 1`**：默认并行跑会触发 Dart VM 段错误（`Crash occurred when compiling unknown function in unoptimized JIT mode`），把整个套件误报为加载失败。本轮先复现了该现象，再串行复跑确认非代码回归。
- 日志里的 `[Calendar] loadEvents failed: … You must initialize the supabase instance` 是单测故意不初始化 Supabase 的既有降级输出，对应用例仍通过。

---

## 7. 交付 APK

| # | 路径 | 大小 | SHA-256 | 后端 | 验证状态 |
| --- | --- | --- | --- | --- | --- |
| **A（已验证代码）** | `F:\Between-Us\dist\Between-Us-0.1.1+4004-debug-本地后端-已验证.apk` | 177,612,702 B | `55ad41b48c21144e0dc035f7b063e93260025dc967a77eace230c3770db6c954` | `http://10.0.2.2:54321`（仅模拟器可达） | ✅ 已安装两台 AVD、已跑完 §4.1 全部设备实测 |
| **B（给真机用的）** | `F:\Between-Us\dist\Between-Us-0.1.1-云端联机版-release-arm64-20261023.apk` | 37,369,571 B | `86dc585f3f57f6d84c2f3fa451d8b03f017f1fcb367be61a41a03ce17706292d` | `https://jkkwbguoslsndjepcrlw.supabase.co`（东京） | ⚠️ **未安装、未启动、未联调** —— 见下方三条限制 |

**构建溯源**：包 A 由 `build/app/outputs/flutter-apk/app-debug.apk`（12:40:06）复制而来；其输入源码 `timeline_screen.dart` 最后修改 12:37:02、`plans_notes_repository.dart` 11:46:34，**均早于构建时刻**，即包 A 确实含 `bb9c73d` + `42b1112` 两个修复（设备表现也一致：删除成功后不再弹提示条）。`2756a6f` 只改文档，不改变产物。包 B 由同一 HEAD 以 `dist/build-with-backend.ps1 -Abi arm64 -Mode release` 构建，Gradle 99.5s，`√ Built`。

**包 B 的三条限制（必须写明，不能当作可分发正式版）**：
1. **Release 用的是 Debug 签名** —— `android/app/build.gradle.kts:33` 写死 `signingConfigs.getByName("debug")`，`android/key.properties` 不存在。按约束**不得用 Debug 签名冒充正式发布签名**。
2. **云端两个迁移尚未应用**（§11.2）。应用前，云端的计划/随记删除会走 `b5cff1b` 的写校验、如实返回失败提示；**这条行为我没有在云端实测**。
3. 与包 A 只有 `--dart-define` 差异，**代码同一 HEAD**；但「同一份代码」不等于「这个包测过」。

---

## 8. 模拟器安装 / 启动 / 回归

| 检查 | emulator-5554 (XiaoC) | emulator-5556 (XiaoD) |
| --- | --- | --- |
| `versionCode` / `versionName` | 4004 / 0.1.1 | 4004 / 0.1.1 |
| `lastUpdateTime` | 2026-10-23 04:40:19 | 04:40:27 |
| 启动 | ✅ 无崩溃，`mCurrentFocus=…MainActivity` 回读确认 | ✅ |
| 四个主页面 | ✅ 首页 / 日历 / 计划笔记 / 我们 逐屏截图，无 RenderFlex 溢出 | ✅ 计划、随记两分段截图 |
| 深色模式 | ✅ `cmd uimode night yes` 后首页与随记页重绘正常，随后已还原浅色 | 未单独取证 |

截图：`dist/smoke/qd/f8_home.png`、`f8_calendar.png`、`f8_us.png`、`f8_home_dark.png`、`f8_notes_light.png`、`f8_notes_dark.png`；删除/实时链路取证：`v2_*` 系列。

---

## 9. Supabase 同步与安全验证

### 9.1 本轮新增证据（本机栈，两台模拟器）

| 验证 | 结论 |
| --- | --- |
| 跨设备实时新增（计划） | ✅ C 建 → D 零操作出现 |
| 跨设备实时删除（计划） | ✅ C 删 → D 零操作消失（迁移生效前永久丢失） |
| 跨设备实时新增（随记） | ✅ D 侧 logcat 在任何触摸前记录 `[Realtime] Data changed` |
| 跨设备实时删除（随记） | ✅ C 删 → D 零操作回到「还没有随记」，C 端无误报提示条 |
| 墓碑内容销毁 | ✅ psql 直查：`plans.title='[redacted]'`、`notes.body='[redacted]'`、`notes.image_paths='{}'`，`deleted_at` 均已置位 |
| 墓碑不外泄 | ✅ 两台设备全程未渲染任何 `[redacted]` 行 → 客户端 `deleted_at` 过滤是承重墙 |
| 非创建者无删除入口 | ✅ D 端在 C 的卡片上看不到 ⋯ |
| Service Role Key | ✅ 未进入任何 APK；包 B 内只有 publishable key（本就是客户端公开值） |

### 9.2 此前已验证、本轮未重做的安全项

Storage 读权限矩阵（4 身份 × 同一私有对象）、Storage 写隔离（跨成员/跨空间/非成员 403）、图文随记发布回滚（3 次失败提交 → 0 孤儿对象）。明细在 `QODER_FINAL_DELIVERY.md` §4。

### 9.3 仍存在的语义不一致（本轮**没有**扩大修复范围）

`calendar_events` / `cycle_records` 的伴侣侧「墓碑可见」策略是 2026-10-21 单独补的，`anniversaries` 完全没有软删除概念。本轮只统一了 `plans` / `notes`。

---

## 10. 最终 Git 哈希

```
5066218   docs: close the final delivery with both APKs and their honest test boundaries   ← 最终 HEAD
2756a6f044cbea8830695a487688ea362f14c422   ← 代码 HEAD，两个 APK 的构建输入
```

本轮提交（时间序）：`b5cff1b` → `8e823e1` → `bb9c73d` → `42b1112` → `2756a6f` → 本报告及其后的 `docs:` 提交。
`2756a6f` 之后的提交全为 `docs:`，不改变任何产物。

---

## 11. 遗留风险

### 11.1 阻断「装到手机上就能用」的

1. **云端两个迁移未应用**（任务 #75）。两个迁移文件已在仓库：
   `supabase/migrations/20261023120000_show_plans_notes_tombstones.sql`、
   `20261023120100_destroy_deleted_entry_content.sql`。
   **卡点是凭证**：`supabase` CLI（v2.121.0，`C:\Users\<username>\AppData\Local\supabase-cli\bin\supabase.exe`）`projects list` 报 `Access token not provided`；环境无 `SUPABASE_ACCESS_TOKEN`，`~/.supabase` 只有 `cli-latest` 与 `telemetry.json`；仓库内检索 `pooler.supabase.com` 无命中。**只有你能提供其中一样**：`SUPABASE_ACCESS_TOKEN`，或 pooler 的数据库密码。
   在应用之前，按策略推断云端的删除功能不可用（依据：本机栈应用迁移前同一操作直接返回 `42501`，客户端会如实报错）。**这条推断未在云端实测**，见 §11.3。
2. **云端注册验证码卡点**（任务 #20）：App 要求 6 位数字码，云端 GoTrue 确认邮件模板仍是 `{{ .ConfirmationURL }}` 链接形式；改模板要本人登录 dashboard 或 API token。同样需要你的凭证。
3. **无正式发布签名**：包 B 是 Debug 签名的 release 构建，可个人安装，**不可作为上架/分发包**。要正式签名需 `android/key.properties` + keystore。
4. **真机双机联机未测**（任务 #21）。

### 11.2 数据与后端

5. **方案 A 的 Storage 清理未实现**：迁移里的 trigger 只把 `image_paths` 置空，**没有删除对应 Storage 对象** —— `storage.protect_delete()` 会拦 SQL 删除。被删随记的图片对象成为孤儿，需调用侧走 Storage API 才能清。已在 `QODER_SOFTDELETE_RLS_REVIEW.md` §7 明写。
6. **软删除行永久留存**：五张表仍无 DELETE policy，墓碑行没有清除路径。
7. **本地 `schema_migrations` 落后物理 schema**：`supabase db reset` 会丢手工补的部分，与云端不一致。
8. `anniversaries` 的 SELECT policy 未走 `is_active_couple_member()`（缺 4 项校验）—— **静态发现，未实测复现**（需伪造注销状态，未获授权）。

### 11.3 未测试（不得当作通过）

- 包 B（云端 release arm64）的安装、启动、任何界面
- 云端后端下的删除行为
- 真机（非模拟器）双机联机
- 账号注销端到端
- 计划卡 ⋯ 菜单在 **1.3× 系统文字缩放**下的表现（⋯ 菜单本身已在真机分辨率实测通过；缩放那半仍未做，任务 #68）
- 弱网/断连重连下的图片随记渲染
- 动效流畅度（帧率未测）

---

## 12. 遗留测试数据（按 §六 全部保留，未清理）

本机栈 `supabase_db_between_us`：

| 表 | 行 | 说明 |
| --- | --- | --- |
| `plans` | `OFFLINE-TEST-QD04`（已完成） | **指令明确要求保留** |
| `plans` | `QD-SOFTDELETE-PROBE (edited by C)`（想法中） | 本轮 RLS 探针，live |
| `plans` | 3 条 `[redacted]` 墓碑 | 分别 03:34 / 04:34 / 04:41，来自 `QD-DELSYNC-TEST`、`QD-REALTIME-DEL-1/2` 及本轮计划删除 |
| `notes` | 1 条 `[redacted]` 墓碑 | 04:50，本轮随记删除探针 `QD-NOTE-DEL-PROBE` |

两台模拟器上的合成测试图（`qa_note_fixture.png`、`a1_cover_test_fixture.png`、`BetweenUsTest/*`）此前已删除并触发媒体扫描。云端库本轮**未写入任何数据**（无凭证，且不愿在生产库留下无法清理的行）。

---

## 13. 本轮明确**没有**做的事

| 项 | 状态 |
| --- | --- |
| `git push` 到任何远端 | ❌ 未执行 |
| `git add -A` / `git add .` / 未审阅批量 add | ❌ 未执行（每次只 `git add` 指定文件） |
| `git reset --hard` / `git clean -fd` / 强推 / 删分支 | ❌ 未执行 |
| 重复应用 `patches/` 里的补丁 | ❌ 未执行 |
| 清理任何数据库记录（含测试数据） | ❌ 未执行（§六） |
| 应用迁移到**云端** | ❌ 未执行 —— 凭证缺失，非遗漏 |
| 应用迁移到**本机栈** | ✅ 已执行（§五 第 1 项，你已批准） |
| 放宽任何写权限 | ❌ 未执行，只改了 SELECT 可见性 |
| 部署/修改云端 Supabase 配置或 Edge Function | ❌ 未执行 |
| 删除旧 APK 产物 | ❌ 未删除。10-21 的 `Between-Us-arm64-release.apk` 在重建前已改名为 `dist/history/Between-Us-arm64-release.apk.20261021` 保留（经 SHA 比对，它与 `首页焕新-精简版.apk` 字节相同，本有副本） |
| 安装 Android 模拟器 / 改系统代理 / 改全局环境变量 / 换依赖镜像 | ❌ 未执行（仅重启既有 AVD） |
| 把 Service Role Key 或真实凭据写入代码、APK、提交 | ❌ 未发生 |
| 伪造/夸大任何测试结论 | ❌ 无。包 B 与全部云端项均标 `未测试` |

---

## 14. 需要你点头才能继续的事（一次问清）

1. **给我 `SUPABASE_ACCESS_TOKEN` 或 pooler 数据库密码** → 我一次性完成：应用两个云端迁移（#75）、改邮件验证码模板 + 部署两个 Edge Function（#20）。
2. **要不要在把包 B 装到两台模拟器上做云端联调？** 好处是云端交付包变成「实测过」；代价是会在你的生产库产生测试行，而**删除在云端目前是坏的**，所以那些行我清理不掉，只能等你给凭证。默认我**不做**。
3. **正式签名**：是否有 keystore？没有的话包 B 只能作为个人安装用。
4. 真机两台联机（#21）需要你的手机到手。
