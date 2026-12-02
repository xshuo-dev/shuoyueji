# OpenCode 新版 UI/UX 复核矩阵

- 复核日期：2026-10-22
- 起始基线：`b690678`（包含 Qoder 安全检查点 `b72548c`）
- Qoder `master`：`b72548c`（本地 `qoder/master`）
- 工作分支：`agent/opencode`
- 方法：源码静态检查、现有测试阅读、定向 Widget Test；未运行 Android、未连接远程 Supabase、未做真实帧率 Profile。
- 状态定义：`FIXED` 已解决；`PARTIAL` 部分解决；`OPEN` 仍存在；`NOT_APPLICABLE` 不再适用；`NEEDS_RUNTIME` 需真机/真实数据验证；`QODER_OWNED` 属 Qoder 文件。

## 25 项矩阵

| ID | 当前状态 | 源码位置与证据 | 测试建议 | 责任人 | 本轮处理 |
| --- | --- | --- | --- | --- | --- |
| P0-1 纪念日同源 | FIXED（静态） | 首页读取 `anniversaries` 并按空间过滤：`lib/features/home/home_screen.dart:151`；日历读取同表并合并 `calendar_events`：`lib/features/anniversaries/anniversaries_screen.dart:323`、`:1005`。首页不写数据库。 | 双端同日显示一致性、空间切换清理、空/失败态 | OpenCode UI；Qoder 数据 | 保持并补状态验证 |
| P0-2 浅色对比度 | PARTIAL | 主题主色/正文 token 达标：`lib/app/app_theme.dart:349`；强调色与低透明度棕色仍可能低于 4.5:1。 | 对比度单测、亮暗遍历 | OpenCode 自有页面/主题 | 本轮收口自有页面文字色 |
| P0-3 日历动态模糊/重绘 | PARTIAL | 已无 `BackdropFilter`；42 日格仍有 `Align.heightFactor` + `Opacity`：`lib/features/anniversaries/anniversaries_screen.dart:2041`。 | 组件重建计数、真机 Profile | OpenCode 代码；Qoder Profile | 消除折叠 Opacity、缩小折叠重建 |
| P0-4 监听器重复/刷新风暴 | PARTIAL | 首页有 identity guard：`home_screen.dart:60`；日历有 boolean guard：`anniversaries_screen.dart:142`；设置页仍无 guard（Qoder 文件）。 | 通知次数计数、空间切换 | OpenCode 首页/日历；Qoder 设置 | 首页去掉时间兜底通知刷新；日历加数据签名 |
| P0-5 错误与空数据 | FIXED（静态） | 首页 `_loadFailed` + 重试；日历 `_loadFailed` + 重试；计划/随记 `_plansFailed/_notesFailed` 接入 `JournalStateView.error(compact)` 并区分 Supabase 未初始化空态：`timeline_screen.dart`、`plans_notes_repository.dart`。测试：`test/oc_home_screen_test.dart`、`test/oc_calendar_screen_test.dart`、`test/oc_timeline_screen_test.dart`。 | 失败重试、空数据不误报 | OpenCode UI；Qoder 异常契约 | 已完成（f2b6385/5ce7b07/4a8a564）；真实网络重试 NEEDS_RUNTIME |
| P1-1 语义 token 单一来源 | PARTIAL | `AppTheme` 已有语义 token，但页面仍混用 `brown.withValues(alpha: ...)`、`warmGray400` 等。 | token 使用扫描、对比度测试 | OpenCode 自有页面 | 逐步替换文字色 |
| P1-2 固定 92px 顶部布局 | PARTIAL | 共享 `PageAtmosphere.subPage` 使用安全区 + `kToolbarHeight`：`page_visual_language.dart:17`；自行页面未见固定 92。 | 360/412/600/840 布局测试 | OpenCode 自有页面；Qoder 设置 | 保持并补测试 |
| P1-3 窄屏/横屏/平板 | NEEDS_RUNTIME | 现有测试覆盖 360dp + 1.3x；600/840 与横屏覆盖不足。 | 多宽度 overflow 捕获 | OpenCode 自有页面 | 新增宽度测试 |
| P1-4 日格/切换控件语义与触控 | FIXED（静态） | 日历工具按钮 48dp 命中/34px 视觉、日格 44 高 + 全日期语义、折叠尊重 reduce motion；计划 `_ToggleChip`/`_EntryActionsButton`/`_SecondaryHint` 48dp + Semantics（`timeline_screen.dart`）。测试：`test/oc_calendar_screen_test.dart`、`test/oc_timeline_screen_test.dart`（48dp 断言）。 | Semantics + 48dp 命中区域 | OpenCode 自有页面 | 已完成（5ce7b07/4a8a564） |
| P1-5 5 语言文案泄漏 | PARTIAL | 图片错误态已改用 `networkCheckConnectionError`/`authRetryLabel`（`note_image_gallery.dart`）；加载更多/编辑/更多操作/加载中仍内联双语，需 5 locale key。 | 5 locale 遍历 | OpenCode 找缺口；Qoder 加 key | 其余写契约（见 CONTRACT_REQUESTS） |
| P1-6 首页 Hero/单双人态 | FIXED（静态） | Hero 已有照片/纸张空态、单双人态；未配对 Hero 提供 `home-hero-invite` 真实邀请 CTA（`home_screen.dart`）。 | 单双人态点击、1.3x、窄屏 | OpenCode | 已完成（f2b6385） |
| P1-7 日历编辑/创建/重复/计划转日历 | PARTIAL | 创建/编辑/删除/循环字段已存在；计划转日历未在页面发现。 | CRUD + 权限路径 | OpenCode UI；Qoder 数据 | 本轮不伪造缺失动作，写契约 |
| P1-8 计划/随记状态变化/编辑删除 | PARTIAL | 计划状态切换、计划编辑、随记编辑已有；删除缺失；计划更新 RLS 仅创建者。 | 作者权限、状态回滚 | OpenCode UI；Qoder RLS | 按当前 RLS 收口动作可见性；删除写契约 |
| P1-9 长列表懒加载/分页 | FIXED（静态） | 新增 `plans_notes_repository.dart`：`fetchPlans/fetchNotes(limit, offset)` + `hasMore`，页大小 20，realtime 数据截断到 limit；`timeline_screen.dart` 提供 `plans-load-more`/`notes-load-more`。测试：`test/oc_timeline_screen_test.dart`（首屏 20、加载更多第 2 页）。 | 首屏条数、加载更多 | OpenCode UI；Qoder 分页契约 | 已完成（4a8a564）；服务端分页由 Qoder 最终确认 |
| P1-10 轻量交互/减少动画 | PARTIAL | 日历日格/折叠、计划模式切换已尊重 `disableAnimations`；首页过渡待 OC-06 审计。 | reduce motion 测试 | OpenCode | OC-06 收口 |
| P1-11 共享状态组件 | FIXED（静态） | `JournalStateView` 新增紧凑 loading/empty/error，接入首页、日历、计划/随记。测试：`test/journal_state_view_test.dart` + 三个 `oc_*` 页面测试。 | 组件 + 页面状态测试 | OpenCode | 已完成（a022df8 等） |
| P1-12 我们页 Hero/昵称 | QODER_OWNED | `lib/features/settings/**` 属 Qoder；无法直接修改。 | Qoder QA | Qoder | 仅记录 |
| P2-1 字体与包体积 | PARTIAL | `NotoSerifSC.ttf` 约 25.1 MB，主题实际使用；资源拆分属 Qoder。 | 包体积对比 | OpenCode 审查；Qoder 资源 | 不修改 `pubspec` |
| P2-2 文件名/功能名 | NOT_APPLICABLE | 本轮不做非必要重命名。 | — | OpenCode | 不做 |
| P2-3 大类拆分 | OPEN | 日历约 3334 行、首页约 1950 行、计划随记约 1540 行。 | 仅在有测试保护时拆分 | OpenCode | 本轮不做高风险大重构 |
| P2-4 未用组件/文档漂移 | PARTIAL | A1 Handoff 仍写“无缩放”，实际有缩放滑杆；文档需更新。 | 文档对照 | OpenCode | 更新交接说明，不清死代码 |
| P2-5 输入控制器生命周期/键盘 | FIXED（静态） | 写随记控制器已 dispose；计划弹窗重构为 `_PlanEditorDialog`（State 内 initState/dispose 管理控制器，保存中禁用重复提交）：`timeline_screen.dart`。测试：`test/oc_timeline_screen_test.dart`（二次点击不重复提交）。 | 反复开关弹窗、键盘 inset | OpenCode | 已完成（4a8a564）；键盘遮挡 NEEDS_RUNTIME |
| P2-6 日格/缩放/错误/动画测试 | PARTIAL | 新增 `test/oc_home_screen_test.dart`、`test/oc_calendar_screen_test.dart`、`test/oc_timeline_screen_test.dart`（错误/空态、48dp、分页、空间切换、1.3x）；宽屏与主题对比度待 OC-06/07。 | 新增 `test/oc_*` | OpenCode | OC-06/07 续补 |
| P2-7 日期年份/筛选一致 | PARTIAL | 月份无固定年份边界；筛选与数据同源，但筛选空态未明确。 | 跨年、筛选组合 | OpenCode | 本轮补测试/空态验证 |
| P2-8 首页单/双人引导 | PARTIAL | 单双人 Hero 已有区分；未配对邀请入口不够明确。 | 单双人点击 | OpenCode | 与 P1-6 一并处理 |

## 本轮优先顺序

1. `JournalStateView` 增加紧凑错误态并接入首页、日历、计划/随记。
2. 首页：移除通知时间兜底刷新、增加请求失败可重试、未配对邀请入口、响应式宽度。
3. 日历：加载错误重试、控制器签名去抖、日格 Semantics、48dp 工具按钮、折叠重绘优化。
4. 计划/随记：空间切换重订阅、显式空间过滤、错误态、首屏上限/加载更多、操作触控与弹窗生命周期。
5. 主题与可访问性：自有页面低对比文字色、1.3x/宽屏测试、减少动画。

## 跨界契约候选

- 计划/随记删除能力、5 语言删除文案、计划双人更新权限。
- 日历“计划转日历”持久化规则。
- 真实设备 Profile 与 Android 最终验收。
