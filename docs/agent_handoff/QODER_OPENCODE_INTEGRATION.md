# QD-05 · OpenCode 成果集成评审（只读，未合并）

> 协作规则原文：「不修改 OpenCode 目录」「**不自动合并 OpenCode 的代码**」「保留现有 Git 历史与全部交付文档」。
> 因此本轮**只做只读评审**：把 `F:\Between-Us-Desktop` 作为 remote 来源 `git fetch` 进本仓库的对象库（不改任何分支、不动工作树），用 `git merge-tree` 做无副作用的冲突预演。**没有创建 `integration/…` 分支，没有 merge，没有 cherry-pick。**

---

## 1. OpenCode 侧状态（2026-10-22 读取）

| 项 | 值 |
| --- | --- |
| 仓库 | `F:\Between-Us-Desktop`（独立克隆） |
| 分支 | `agent/opencode` |
| 相对主线 | 领先 1 个提交：`b690678 feat: add shared journal state view` |
| 分叉点 | `b72548c`（即我方 `b72548c`，在 `c3237cd` / `d09e698` 之前） |
| 未提交改动 | 6 个已改文件 + 5 个未跟踪文件（见 §3） |
| 远端配置 | 存在名为 `qoder` 的 remote 指向我方仓库，`qoder/master`、`qoder/agent/opencode` 可见 |

## 2. `b690678` 评审结论：**可安全集成**

```
lib/shared/widgets/journal_state_view.dart | 231 ++++++++
test/journal_state_view_test.dart          | 227 ++++++++
2 files changed, 458 insertions(+)
```

| 检查项 | 结果 |
| --- | --- |
| 文件边界 | ✅ **纯新增**，两个文件此前在主线不存在，不触碰任何 Qoder 所有权文件（`app_strings.dart`、`supabase_config.dart`、`display_name.dart`、主题/令牌文件） |
| 与 `c3237cd`（`displayInitial`）冲突 | ✅ 无冲突：该提交不引用 `display_name.dart` |
| 自包含性 | ✅ 只 import `app/app_theme.dart` 与 `shared/widgets/journal_empty_illustration.dart`，两者在主线 `master` 均已跟踪（`git cat-file -e master:…` 通过） |
| 凭据扫描 | ✅ `git show b690678` 全 diff 无 `password` / `secret` / `token` / `api_key` / `service_role` / JWT / 私钥块 |
| 冲突预演 | ✅ `git merge-tree --write-tree master FETCH_HEAD` → 干净树 `ccf221df29cdc23c2a73a978a3a17180049261b0`，**0 冲突** |
| 是否已在真机/模拟器验证 | ❓ **未验证**。这是 OpenCode 的组件，其页面接线还在工作树里未提交（§3），单独合入 `b690678` 只会多出一个尚无人调用的 widget + 测试 |

## 3. OpenCode 的未提交工作（**不可集成，也不得触碰**）

```
 M lib/features/anniversaries/anniversaries_screen.dart
 M lib/features/home/home_screen.dart
 M lib/features/timeline/note_image_gallery.dart
 M lib/features/timeline/timeline_screen.dart
 M lib/shared/widgets/journal_state_view.dart
 M test/journal_state_view_test.dart
?? docs/agent_handoff/
?? lib/features/timeline/plans_notes_repository.dart
?? test/oc_calendar_screen_test.dart
?? test/oc_home_screen_test.dart
?? test/oc_timeline_screen_test.dart
```

**关键观察**：`home_screen.dart`、`timeline_screen.dart`、`anniversaries_screen.dart` 正是 QD-UI-001 与 QD-UI-003 的归属文件，OpenCode 正在改。
→ Qoder 本轮**没有**触碰这三个文件的任何一行，双方所有权边界保持干净，符合规则 4。

`plans_notes_repository.dart` 是未跟踪新文件，说明他们正在把计划/随记的数据层从 `timeline_screen.dart` 里抽出来 —— 这会影响 QD-UI-003 的落点（校验分支可能搬到 repository 里）。**提单时已按当前行号定位，OpenCode 若重构需自行映射。**

## 4. 建议的集成路径（等用户点头后再执行）

推荐**分两步**，而不是现在合并：

1. **等 OpenCode 把 §3 的工作提交**（尤其是 QD-UI-001 / QD-UI-003 的修复和 `OPENCODE_HANDOFF.md`），一次性集成，避免先合一个没人调用的组件、再合接线代码造成两次回归。
2. 集成时**不动 `master`**：
   ```
   git -C "F:/Between-Us" fetch "F:/Between-Us-Desktop" agent/opencode
   git -C "F:/Between-Us" switch -c integration/opencode-journal-state master
   git -C "F:/Between-Us" merge --no-ff FETCH_HEAD
   flutter analyze && flutter test        # 在 integration 分支上跑
   ```
   全绿后再由用户决定是否 fast-forward `master`。任何一步失败都可以直接删分支回退，主线历史不受影响。

**如果用户现在就要一个「已集成」的构建**：可只合 `b690678`（0 冲突、纯新增、带 227 行测试），代价是它尚未被任何页面调用，对界面可见行为**零影响** —— 也就是说合了也不会改变 Phase 7/8 的任何结论。基于这一点，本轮判断为**没有集成价值，不值得冒改动主线的风险**。

## 5. 本轮实际执行的 Git 操作清单（可审计）

| 操作 | 是否执行 |
| --- | --- |
| `git fetch F:/Between-Us-Desktop agent/opencode` | ✅ 执行（只写对象库与 `FETCH_HEAD`，无分支移动） |
| `git merge-tree`（无副作用预演） | ✅ 执行 |
| `git show` / `git cat-file` / `git log` / `git status`（只读） | ✅ 执行 |
| 创建或切换分支 | ❌ 未执行 |
| `merge` / `cherry-pick` / `rebase` | ❌ 未执行 |
| 在 `F:\Between-Us-Desktop` 内写任何文件 | ❌ 未执行 |
| `git push`（任何远端） | ❌ 未执行 |
