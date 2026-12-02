# QD-UI 缺陷与阻断交接单（Qoder → OpenCode）

> 依据 `QODER_MASTER_EXECUTION.md` §2：首页、日历、时光轴与视觉系统默认由 OpenCode 拥有，Qoder 只做只读 QA 并提交问题单。
> 本文件中每一项都给出**复现证据、涉及文件、验收条件**。Qoder 不在这些文件上落未授权改动。

---

## QD-UI-001 · 双人头像首字母在 XiaoC / XiaoD 类命名下不可区分

- **最新主线 commit**：`b72548c4d3a456f9420747682d7f8cd279880018`
- **优先级**：P1（视觉/身份辨识缺陷，不阻断安装，但直接削弱首页「双人感」验收项）
- **屏幕与状态**：模拟器 `emulator-5554`，411dp 浅色，账号 C 与账号 D 已在同一情侣空间配对。
- **复现步骤**：
  1. 登录后进入首页「我们的日常」。
  2. 观察顶部双人头像叠放处，以及首页中央署名水印。
  3. 进入时光轴，查看任一由 TA 发布的随记卡片头像。
- **期望**：两枚头像字母不同（`XiaoC` → `C`，`XiaoD` → `D`），能一眼区分「我 / TA」。
- **实际**：两枚均渲染 `X`。当前实现只取 `name.trim().characters.first`，对驼峰式（camelCase）拉丁名和同名首字母的组合完全无区分能力。
- **截图证据**：`artifacts/ui-redesign-a1/p7_03_home_dark.png`、`artifacts/ui-redesign-a1/p7_home_with_cover.png`、`artifacts/ui-redesign-a1/p7_05_us.png`。
- **涉及文件（OpenCode 所有）**：
  - `lib/features/home/home_screen.dart` → `_HomeHeader._initialOf`（约 749 行）与复用它的 `_MonogramWatermark`。
  - `lib/features/timeline/timeline_screen.dart` → `_NoteCard` 内 `final initial = ...`（约 1038 行）。
- **已提供的稳定接口（主线已提交，OpenCode 可直接消费）**：
  `lib/shared/utils/display_name.dart` → `String displayInitial(String? name, {required String fallback})`
  规则：空白名回退 fallback 首字符；含空格取最后一个词；驼峰拉丁名取尾部大写字母；其余取首字符（按字素簇，不硬编码任何真实用户名）。
  单元证据：`test/display_name_test.dart`（4 例，已先观察 4 例失败再实现转绿）。
- **验收条件**：
  1. 首页双人头像、首页署名水印、随记卡片头像三处全部改用 `displayInitial`。
  2. `XiaoC` / `XiaoD` 渲染为两个不同字母；`陈小雨` 渲染为 `陈`；空名渲染 fallback 首字符且不抛异常。
  3. 页面测试补一条「两枚头像字母不相等」的断言，禁止用硬编码账号名凑通过。
  4. `flutter analyze` 无新增问题、`flutter test` 全绿。
- **Qoder 已退出该文件的所有权**：Qoder 本轮曾在本地临时改过这两处，改动已完整导出为 `docs/agent_handoff/patches/QD-UI-001-avatar-initial.patch` 并把两个文件回退到 `b72548c`。主线工作树不再持有对 OpenCode 所有文件的未提交修改，避免两边同时编辑。
  注意：该 patch 里混入了 `dart format` 对该文件的无关重排（`onEdit:` / `entries:` 两处），仅作参考，**不要整包 apply**；请以最小改动接入 `displayInitial`。

---

## QD-UI-002 · 「写随记」快捷入口落到段落页而非直接弹出输入框（体验差异，非缺陷）

- **最新主线 commit**：`b72548c`
- **优先级**：P2（记录以备核对，不要求本轮修复）
- **屏幕与状态**：首页 2×2 快捷区点击「写随记」/「添加计划」。
- **实测过程**：冷启动后点「写随记」，正确切到时光轴的「随记」段；`lib/features/timeline/timeline_screen.dart:438` 的 `didUpdateWidget` 确实会传播 `widget.mode`。
- **结论**：**不是 bug**，导航+切段是现行设计。若希望一步直达输入弹窗，属产品决策，需 OpenCode/产品确认后再改，Qoder 不擅自改交互。

---

## QD-UI-003 · 计划「新建/编辑」弹窗把校验失败与网络失败混成同一句提示

- **最新主线 commit**：`d09e698`
- **优先级**：P1（交互正确性；不阻断安装，但会让用户对着「创建失败，请重试」反复点一个本来就没填标题的表单）
- **屏幕与状态**：计划笔记页 →「新建计划」弹窗，标题留空直接点「创建」。
- **复现步骤**：
  1. 进入计划笔记段，点「新建计划」。
  2. 标题输入框留空，点「创建」。
  3. 观察弹出的 SnackBar 文案。
- **期望**：提示「请先写个标题」这类**校验**语义，且不进入提交态。
- **实际**：提示「创建失败，请重试」（英文 `Failed to create. Please try again.`），与真正的后端写入失败完全同句。
- **根因（代码定位）**：
  - `lib/features/timeline/timeline_screen.dart:172` — `_savePlan` 用 `if (title.trim().isEmpty) return false;` 把「校验不通过」和「写入失败」压成同一个 `false`。
  - `lib/features/timeline/timeline_screen.dart:307-333` — 调用方只按 `success` 布尔值二选一，`false` 一律走失败 SnackBar。
  - 同一函数 `:173` 的 `if (!AppScope.read(context).hasActiveCoupleSpace) return false;` 同理：未配对时也被说成「创建失败」。
- **对照实现（同一文件族里已有正确写法，可直接照搬）**：
  `lib/features/timeline/write_note_dialog.dart:88-109` 的 `_submit()` 先用 `canPublishNote(...)` 拦校验并 `_showMessage('写点文字或选一张图片')`，只有 `onSubmit` 返回 false 才提示「发送失败，请重试」。
- **截图证据**：`artifacts/ui-redesign-a1/p7b_41_new_plan_dialog.png`（弹窗结构）、`p7b_42_empty_plan.png`（空标题被拒 + 通用失败文案）、`p7b_43_plan_created.png`（填了标题后同一弹窗创建成功）。
- **涉及文件（OpenCode 所有）**：`lib/features/timeline/timeline_screen.dart`（`_savePlan` 与其 plan dialog 提交分支）。
- **验收条件**：
  1. 标题为空 → 提示校验语义，不发请求、不进入 `_submitting`。
  2. 无情侣空间 → 提示「还没有配对」语义，不得说成创建失败。
  3. 真正的写入异常 → 保留「创建失败，请重试」。
  4. 编辑态同理（保存失败 / 请先写个标题 分开）。
  5. 补一条 widget 测试断言：空标题提交后 `notes/plans` 表无写入且 SnackBar 文案为校验文案。
- **Qoder 处置**：未改动该文件，仅提单。

---

## QD-UI-004 · 「新建日历项」弹窗日期行裁切 —— **经复核为误报，不成立**

- **最新主线 commit**：`d09e698`
- **最初观察**：`artifacts/ui-redesign-a1/p7b_46_event_dialog.png` 中日期行的「2026-10-22」下半截与圆角下边框看起来被裁掉，怀疑与软键盘弹出压缩可用高度有关。
- **复核方法**：`uiautomator` 取弹窗内每个节点真实像素边界；再用 `System.Drawing.Bitmap.DrawImage(..., GraphicsUnit.Pixel)` 做**像素精确**裁剪并 3× 放大，分别看键盘弹出态与键盘收起态。
- **复核结果**：两态节点边界完全一致 —— 弹窗 `[173,199][908,1454]`，日期行 `[236,1110][845,1197]`，取消 `[475,1262][643,1388]`，创建 `[664,1260][844,1391]`，全部落在弹窗内且互不重叠；像素精确裁剪显示日期行文字与圆角边框完整。
  证据：`p7b_46_date_row_3x.png`、`p7b_57_date_row_3x.png`（键盘收起态）、`p7b_46_dialog_exact.png`、`p7b_57_dialog_exact.png`。
- **结论**：**不是缺陷**。之前的「裁切」是把 1080×2400 截图整体降采样后再目视造成的假象。Qoder 已把「视觉缺陷必须先做像素精确裁剪再判定」写入验证规范。
- **Qoder 处置**：不提修复要求，仅留此条以免 OpenCode 重复排查。

---

## QD-UI-005 · 计划/随记删除按钮在真实后端上永远失败 —— **已修复并双机实测（`bb9c73d`）**

- **引入 commit**：`b5cff1b`（把删除入口重新放回 UI）。
- **症状**：C 上点 ⋯ → 删除 → 确认，UI 报失败，列表不变；数据库里 `deleted_at` 仍是 null。
- **根因**：`plans`/`notes` 的 SELECT policy 含 `deleted_at is null`，而 PostgREST 的 UPDATE 要对新行做 SELECT 校验，于是 `authenticated` 角色打墓碑直接 `42501 new row violates row-level security policy for table "plans"`，整条语句回滚。logcat 原文：`[PlansNotes] archivePlan failed: PostgrestException(code: 42501)`。
- **为什么单测没抓到**：测试用 `_FakePlansNotesRepository`，绕过了 RLS。
- **修复**：方案 A（墓碑可见 + 内容销毁 trigger），详见 `QODER_SOFTDELETE_RLS_REVIEW.md` §7。
- **验证**：本机栈双模拟器，D 零触控实时收到新增与删除；`[redacted]` 空壳不出现在任一端时间线。

## QD-UI-006 · 删除成功却提示「删除失败，请重试」 —— **已修复并双机实测（`42b1112`）**

- **性质**：QD-UI-005 修好后才暴露出来的**假阴性**，与 RLS 无关。
- **根因**：`plansNotesWriteCopy` 没有 success 分支（非 rejected 一律返回 fallback 文案），而 `_confirmAndDeletePlan` / `_confirmAndDeleteNote` 无条件调用 `_showWriteFeedback`。另外三处反馈点（`_togglePlanStatus`、计划编辑弹窗、写随记弹窗）本来就有 `outcome != success` 守卫。
- **为什么既有成功用例没抓到**：它们只断言「行消失了」，没断言「不该弹提示」。
- **修复**：两处删除处理函数补 success 守卫；给两条成功用例补 `expect(_snackTexts(tester), isEmpty)`，先取 RED（复现出设备上的同一句文案）再改。
- **验证**：`v2_c_after_del.png` 显示删除后无任何 SnackBar。

