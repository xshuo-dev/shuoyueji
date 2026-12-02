# Phase 7 · 模拟器视觉与交互 QA 报告

> 依据 `QODER_MASTER_EXECUTION.md` §Phase 7 与 `ShuoYueJi_A1_Codex_Kit/A1_DESIGN_SPEC.md` §8「视觉质量门槛与可验证证据」。
> 本报告只写**实际跑过并留下证据**的结论；跑不动、没跑的一律标 `未测试`。
> 证据目录 `artifacts/ui-redesign-a1/`（被 `.gitignore:79` 忽略，不入库），每条给出文件名，同名 `.xml` 为当帧 `uiautomator` 语义树。

---

## 1. 被测构建（可追溯）

| 项 | 值 |
| --- | --- |
| Git commit（构建时 HEAD） | `d09e698`（`docs: open agent_handoff with QD-UI-001 avatar defect for OpenCode`） |
| 构建类型 | Android **Debug**，`--target-platform android-arm64,android-x64` 分 ABI 产物 |
| APK 路径 | `F:\Between-Us\build\app\outputs\flutter-apk\app-x86_64-debug.apk` |
| 大小 | 90,137,036 字节 |
| SHA-256 | `7305db577ea3304f2f8b065444036410bd376535054dff7a66ce43580803baae` |
| 构建时间 | 2026-10-22 22:36 (+08:00) |
| 安装时间 | `emulator-5554` 22:37、`emulator-5556` 22:48 |
| 安装一致性 | 两台设备 `pm path` 取回的 `base.apk` SHA-256 **与上表完全相同**（逐台拉回校验后删除临时副本） |
| 包名 | `com.peakvision.between_us`（注意：不是 `com.betweenus.between_us`，用错会让 `am force-stop` 静默失效） |
| versionName | `0.1.1` |

**这不是 Release 包，也不是云端后端包**：后端指向本机 Docker Supabase（`http://127.0.0.1:54321`，经 `adb reverse`）。云端 release 候选需要 `jkkwbguoslsndjepcrlw` 的 publishable key，该 key 不在仓库内，未经用户输入无法重建。

## 2. 测试环境

| 项 | 值 |
| --- | --- |
| Flutter / Dart | 3.47.3 / 3.13.3（`D:\flutter\flutter`） |
| 设备 | AVD `between_us_api35`（`emulator-5554`，1080×2400 @420dpi = 411dp，x86_64）；AVD `between_us_b`（`emulator-5556`，同规格） |
| 后端 | 本机 Supabase Docker 栈（Kong `127.0.0.1:54321`），账号 C↔D 已在同一情侣空间 `fb1f28bb…1dd7` 配对 |
| 静态检查 | `flutter analyze` → **No issues found!**（38.4s） |
| 全量测试 | `flutter test` → **`00:22 +268 ~3: All tests passed!`**（268 通过 / 3 跳过 / 0 失败） |

测试日志：`dist/smoke/analyze_p8.log`、`dist/smoke/test_p8.log`（`dist/` 已 gitignore）。
测试日志里出现的 `[PlansNotes] fetchNotes failed: … supabase instance …` 与 `[Space] skip load: supabase not ready` 是 widget 测试故意不初始化 Supabase 时的**预期降级路径输出**，非失败。

---

## 3. A1_DESIGN_SPEC §8 要求的 9 张目标图 —— 逐项对照

| # | 规范要求的画面 | 实际证据 | 结论 |
| --- | --- | --- | --- |
| 1 | `home_A1_360_light` 360dp 窄屏首页浅色 | `p7b_48_360dp_home.png`（`wm size 1080x1920` + `wm density 480`，测毕已 `reset`） | **PASS** |
| 2 | `home_A1_411_light` 411dp 首页浅色·无封面 | `p7b_01_launch.png`（Hero 为「为我们的故事选一张封面」占位） | **PASS** |
| 3 | `home_A1_411_dark` 411dp 首页深色 | `p7b_47_dark_home.png`（`cmd uimode night yes`，测毕已 `no`） | **PASS** |
| 4 | 带封面状态（**必须明确标注为测试 fixture**） | `p7b_54_cover_preview.png` + `p7_home_with_cover.png`，Hero 左上角带「本机预览 · 尚未同步」徽标 | **PASS（fixture）** |
| 5 | 日历「岁月有约」当前截图 | `p7b_44_calendar.png`（整页）、`p7b_45_calendar_day_scrolled.png`（日卡滚动后） | **PASS** |
| 6 | 计划笔记·计划段 | `p7b_40_plans_empty.png`（信纸空态+单主操作）、`p7b_43_plan_created.png`（有一条计划） | **PASS** |
| 7 | 计划笔记·随记段（含真实图片卡） | `p7b_05_notes.png`（空态）、`p7b_30_d_sees_c_image_note.png`（D 端渲染 C 的私有图片随记） | **PASS** |
| 8 | 我们页 | `p7b_02_us.png`（双人姓名头像 XiaoC/XiaoD、84 天、真实纪念日） | **PASS** |
| 9 | 封面操作链（入口→相册→裁剪→预览） | `p7b_52_cover_sheet.png` → `p7b_53_cover_crop.png`（拖动+缩放 1.0×→1.5×）→ `p7b_54_cover_preview.png` → `p7b_55_cover_after_restart.png` | **PASS** |

**第 4 项的诚实声明**：带封面状态使用的是自造纯色测试图 `a1_cover_test_fixture.png`，**不是真实情侣合照，更不是用户授权照片**；该 fixture 与其余合成图（`BetweenUsTest/photo_one.png`、`photo_two.png`、`test_cover.png`）已在 QA 结束后从两台模拟器删除并触发媒体重扫。规范 §0「设计基线与真实性」要求的「不拿概念图冒充真实照片」在本轮成立。

---

## 4. 逐屏 / 逐交互结果明细

### 4.1 视觉

| 屏幕 / 状态 | 结论 | 证据 | 备注 |
| --- | --- | --- | --- |
| 首页 浅色 / 深色 / 360dp | PASS | 上表 #1–#3 | 摄影式 Hero 未被纯色卡片替代，未把设计板当全屏背景 |
| 我们页 | PASS | `p7b_02_us.png` | 双人头像字母正确（`C`/`D`） |
| 日历页 + 日卡 | PASS | `p7b_44`、`p7b_45` | 早先的日卡折行问题已消除 |
| 计划空态 / 有数据 | PASS | `p7b_40`、`p7b_43` | 单一强主操作，未捏造内容 |
| 随记空态 / 图片卡 | PASS | `p7b_05`、`p7b_30` | 相纸式小图排布，未铺满背景 |
| 纪念日页 + 新建弹窗 | PASS | `p7b_37`、`p7b_38`、`p7b_39` | 空名被拒并给出校验文案 |
| 设置与更多 / 我的资料 / 空间状态 | PASS | `p7b_25`、`p7b_12`、`p7b_24` | 技术信息已降权 |
| 登录页 / 退出确认 | PASS | `p7b_28`、`p7b_26`、`p7b_27` | 退出保留二次确认 |
| 封面 sheet→相册→裁剪→预览 | PASS | `p7b_52`–`p7b_54` | 手势：拖动平移、双指/滑杆 1.0×→1.5× |
| 1.3× 系统文字缩放：首页 / 我们 / 随记 | PASS | `p7b_49`、`p7b_50`、`p7b_51` | `logcat` 全程 **0 处 `RenderFlex overflow`**；未钳制 `MediaQuery.textScaler` |

### 4.2 数据与交互链路（非视觉，同等重要）

| 验证项 | 结论 | 证据 |
| --- | --- | --- |
| C 发布带图随记 → D 端渲染同一张私有图 | PASS | `p7b_30_d_sees_c_image_note.png` |
| 双向实时同步（C↔D，≤2s 到达） | PASS | `p7b_31_d_live_sync.png`、`p7b_32_c_sees_d_note.png` |
| Storage 读权限矩阵（4 身份 × 同一对象） | PASS | 仅本空间两名成员 200；非成员/跨空间为不泄露存在性的 404 包裹拒绝 |
| Storage 写隔离（按 `<space>/<user>/<note>/` 前缀） | PASS | 跨成员、跨空间、非成员写入均 403（RLS） |
| 发布回滚：上传成功但 PostgREST 挂掉 | PASS | 停 `supabase_rest_between_us` 注入故障 → 3 次失败提交 → **0 个孤儿 Storage 对象、0 条半截 notes 行**；恢复后重试成功（`p7b_33`–`p7b_36`） |
| 失败提示可见 | PASS | `p7b_35_send_failed_snack.png`（`uiautomator` 抓不到 SnackBar，改为清 logcat→点发送→轮询 `submitNote failed`→立即截屏） |
| 封面持久化 | PASS（按设计） | 见 §5 |
| 计划卡右上角 ⋯ 溢出菜单 | **未测试** | 猜测坐标点击无响应，未继续盲试；不写成通过 |
| 真机（非模拟器）双机联机 | **未测试** | 本轮只有两台模拟器 |
| 云端后端下的 A1 界面 | **未测试** | 被测包指向本机栈 |

---

## 5. 封面数据持久化评估（P1 结论）

**问题**：首页 Hero 的封面是否被误报为「已同步」？

**取证**：
1. `run-as com.peakvision.between_us` 遍历 `files/`、`app_flutter/` → 无封面文件。
2. `FlutterSharedPreferences.xml` 仅含 `flutter.sb-10-auth-token`、`flutter.sb-127-auth-token` → 无封面键。
3. `am force-stop` + 重新 `monkey` 冷启动 → Hero 回到「为我们的故事选一张封面」（`p7b_55_cover_after_restart.png`）。
   - 坑：第一次用错包名 `com.betweenus.between_us`，`force-stop` 静默无效，导致误判「重启后仍在」。改用 `pm list packages` 得到的真实包名后重测。

**结论**：封面**只存在于内存**，应用内文案「仅在此设备预览，尚未同步给另一半。重启后预览会清除。」与 Hero 徽标「本机预览 · 尚未同步」**均准确**，无夸大。

**建议（未实施，需授权）**：若要真正双人共享，需要 ① 新增封面 Storage 路径约定 + ② `couple_spaces` 上的封面指针列迁移 + ③ RLS 策略。三项都属数据库/权限变更，按总控文档「未经授权不得应用数据库迁移」，本轮只出评估，不动 schema。

---

## 6. 本轮缺陷单索引

| 编号 | 状态 | 归属 |
| --- | --- | --- |
| QD-UI-001 双人头像首字母不可区分 | 已提单；`emulator-5556`（账号 D）二次复现，首页与随记卡头像均为 `X`，而我们页/纪念日页为正确字母 → 修复范围确实只在 OpenCode 所有文件 | OpenCode |
| QD-UI-002 「写随记」快捷入口落段落页 | 复核为**非缺陷** | — |
| QD-UI-003 计划弹窗把校验失败说成创建失败 | **本轮新增**，代码定位 `lib/features/timeline/timeline_screen.dart:172` / `:307-333`，同文件族已有正确范式可照搬（`write_note_dialog.dart:88-109`） | OpenCode |
| QD-UI-004 新建日历项日期行裁切 | **复核为误报，不成立**。像素精确裁剪 + `uiautomator` 真实 bounds 显示两态完全一致、渲染完整；先前判断来自整张 1080×2400 截图被降采样后目视 | — |

详见 `docs/agent_handoff/QODER_UI_BLOCKERS.md`。

**流程教训（已写入长期记忆）**：判定「裁切/溢出」类视觉缺陷，必须先取 `uiautomator` 真实 bounds，再做像素精确裁剪放大（`dist/smoke/crop.ps1`，需先 `SetResolution(96,96)` 抵消 PNG DPI 缩放），两者都异常才提单。

---

## 7. QA 数据清理记录

本机 Docker Supabase（**未触碰云端**）：

| 对象 | 处理 |
| --- | --- |
| `notes`：`QA-IMG-C-1` / `QA-REALTIME-1` / `QA-REALTIME-2` / `QA-ROLLBACK-1` | `DELETE 4` |
| `plans`：`QA-PLAN-1`（C/D 空间）、`SmokePlanA`（A/B 空间，10-20 遗留） | `DELETE 1` + `DELETE 1` |
| `calendar_events`：`SmokeDateA`（A/B 空间，10-20 遗留） | `DELETE 1` |
| `storage.objects` bucket `note-images` 下 2 个 QA 对象 | 直接 SQL 删除被 `storage.protect_delete()` 触发器拒绝；改用 Storage API `DELETE /storage/v1/object/note-images/<path>`（为上传者身份签发的 600s 短时 JWT）→ 两次 `Successfully deleted`，`count=0` |
| 设备合成图 `/sdcard/Pictures/QA/qa_note_fixture.png`、`a1_cover_test_fixture.png`、`BetweenUsTest/*` | 两台模拟器均已删除 + 媒体重扫 |

**保留未删**：`anniversaries` 4 行（`is_custom = f`，应用自动生成的相识/恋爱纪念日，删掉会让冒烟账号天数归零）；`profiles`/`couple_spaces`/`couple_memberships`/`couple_invites` 冒烟账号骨架。
清理后计数：`notes=0 plans=0 note-images=0 calendar_events=0`。
短时 JWT 与其签名密钥只在本机进程内使用，未写入任何文件、未提交。

---

## 8. 遗留风险（不得用「UI 已完成」掩盖）

1. **软删除 RLS 草案未修**：`calendar_events.deleted_at` 的删除实时同步缺陷仍在（RLS 抑制 DELETE 事件广播）；本轮已从 UI 移除删除入口以降低暴露面，**根因未修**。修复需应用迁移，未获授权。
2. **本地 `schema_migrations` 落后于物理 schema**：`note_images` 等迁移在本地栈是手工补的，`supabase db reset` 会丢；云端与本地不一致。
3. **Release 签名**：本轮只有 Debug 包。`android/key.properties` 不存在，按约束**不得用 Debug 签名冒充正式发布签名**。
4. **云端 APK 非最新**：云端 release 候选需要用户提供 `jkkwbguoslsndjepcrlw` 的 publishable key，仓库内没有。
5. **APK 体积**：`app-x86_64-debug.apk` 90MB；`Noto Serif SC` 约 25.1MB 是主要负担，Release 分 ABI 包约 21.5MB（10-21 旧数据，需重测）。
6. **QD-UI-001 / QD-UI-003 尚未修复**，属 OpenCode 所有权文件，Qoder 未越权改动。
7. **计划卡 ⋯ 菜单、真机联机、云端后端下的 A1 界面**三项为 `未测试`。
