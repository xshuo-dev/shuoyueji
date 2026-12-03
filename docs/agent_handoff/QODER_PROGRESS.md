# Qoder 主线进度日志（Between Us / 烁悦纪）

> 总控依据：`QODER_MASTER_EXECUTION.md` v1.0（2026-10-22）。
> 工作目录 `F:\Between-Us`，分支 `master`。本日志不含凭据、访问令牌或用户真实隐私数据。

---

## QD-00 · 安全基线与现状恢复（2026-10-22）

实测命令输出（全部为当轮真实运行，不沿用历史结论）：

| 项 | 结果 |
| --- | --- |
| `git branch --show-current` | `master` |
| `git log -3 --oneline` | `b72548c` chore: stop tracking local Supabase CLI cache ／ `20450de` checkpoint: save ShuoYueJi A1 UI, journal images, and cover preview ／ `b545b93` Refactor app flows and update UI tests |
| `git diff --check` | 无输出（干净） |
| `git worktree list` | `F:/Between-Us` @ `b72548c` [master]；`F:/Between-Us-OpenCode` @ `b545b93` [agent/opencode] |
| OpenCode 独立 clone | `F:/Between-Us-Desktop`，分支 `agent/opencode`，基线含 `b72548c`，其上有 **1 个新提交 `b690678` feat: add shared journal state view**，且 remote `qoder → F:\Between-Us` 已配置 |
| Flutter | `D:\flutter\flutter`（3.47.3 / Dart 3.13.3） |
| ADB | 不在 Git-Bash PATH，使用 `C:/Users/<username>/AppData/Local/Android/Sdk/platform-tools/adb.exe` |
| 模拟器 | `emulator-5554`，1080×2400 @420dpi（=411dp）；360dp 用 `wm size 1080x1920` + `wm density 480` 临时切换后必还原 |
| 本地后端 | Docker Supabase 栈，Kong 在 `127.0.0.1:54321`；模拟器经 `10.0.2.2:54321`，`adb reverse tcp:54321 tcp:54321` 生效 |
| `docs/agent_handoff/` | 本轮之前不存在，已由 Qoder 创建 |

开工时工作树存在 Qoder 自己的未提交改动（头像首字母修复）。**没有执行任何 `reset`/`clean`/批量 add**。

### 所有权冲突与处置（本轮关键决策）

`QODER_MASTER_EXECUTION.md` §2 把 `lib/features/home/**` 与 `lib/features/timeline/**` 判给 OpenCode，而开工查验发现 OpenCode 正在其独立 clone 中修改同名文件。Qoder 此前为修头像缺陷改过这两个文件，构成「两边同时编辑同一文件」风险。处置：

1. 将 Qoder 的改动完整导出为 `docs/agent_handoff/patches/QD-UI-001-avatar-initial.patch`（证据留存）。
2. 把 `home_screen.dart`、`timeline_screen.dart` 回退到 `b72548c`，Qoder 不再持有对 OpenCode 所有文件的未提交修改。
3. 缺陷改为问题单 `QD-UI-001` 交 OpenCode；Qoder 只保留自有范围内的修复（`settings_screen.dart`）并把可复用接口 `displayInitial` 提交到主线，使其对 OpenCode 可见。
4. 头像缺陷属 P1 视觉问题，不阻断安装与启动，因此**不启用**§2 的紧急最小修复例外。

---

## QD-01 · Phase 7 视觉与交互 QA

目标画面与验收标准取自 `ShuoYueJi_A1_Codex_Kit/A1_DESIGN_SPEC.md` §8、`docs/SHUOYUEJI_UI_SCREEN_MAP.md` §6、`docs/A1_VISUAL_GAP_ANALYSIS.md`。
逐项结论与证据文件写在 `QODER_PHASE7_QA.md`（同目录）。

---

## QD-03 · 自动化与静态质量（本轮实测）

| 命令 | 工具版本 | 结果 | 日志 |
| --- | --- | --- | --- |
| `flutter pub get` | Flutter 3.47.3 | `Changed 1 dependency!`；`pubspec.lock` 仅 `characters` 由 `transitive` 变 `direct main`，版本与 sha256 未变 | 本轮控制台 |
| `flutter analyze` | 同上 | **No issues found!**（曾出现 1 项 `depend_on_referenced_packages`，已按分析器建议声明依赖后消除） | 本轮控制台 |
| `flutter test` | 同上 | **268 通过 / 3 跳过 / 0 失败**（检查点为 264，+4 为新增 `test/display_name_test.dart`） | 本轮控制台 |

3 项跳过是 `test/widget_test.dart` 第 3746、3771、3793 行既有的 `skip: true`，Qoder **未删除也未改动**这些测试。日志中 `[PlansNotes] fetchNotes failed: ... supabase not ready` 属单测未初始化 Supabase 时的既有输出，对应用例仍通过。

## QD-04 · Phase 8

已完成，结果见 `QODER_PHASE8_APK.md`（同目录）。交付两个 split-ABI Debug APK，安装后从设备回读 `base.apk` 校验哈希一致，并在新构建上重跑冷启动与四标签导航冒烟。

---

## 主线提交记录

| 哈希 | 内容 |
| --- | --- |
| `c3237cd` | `fix: make partner avatar initials distinguishable`（`displayInitial` 接口 + 4 例单测 + 「我们」页接入 + `characters` 依赖声明） |
| `d09e698` | `docs: open agent_handoff with QD-UI-001 avatar defect for OpenCode` |
| `779051d` | `docs: close Phase 7 visual QA and file the plan-dialog validation defect`（QD-UI-003 提单 + QD-UI-004 撤回误报） |
| `143adf2` | `docs: review soft-delete RLS against the live local policies`（只读评审，未应用迁移） |
| `16dda2f` | `docs: record Phase 8 APK delivery and the OpenCode integration review` |

未推送任何远端；`F:\Between-Us-Desktop` 未被写入（只对它做过 `git fetch` 只读取对象）；旧 worktree `F:\Between-Us-OpenCode` 未被触碰。
