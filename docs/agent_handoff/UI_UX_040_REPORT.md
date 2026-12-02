# 烁悦纪 0.4.0 UI/UX 报告

- 日期：2026-11-02
- 目标版本：`0.4.0+6040`
- 口径：本报告只覆盖**代码与自动化可验证**的部分；真机视觉回归（vivo / Redmi）标 `NOT TESTED`。

---

## 1. 界面与设计系统现状

| 项目 | 数值 / 现状 |
| --- | --- |
| 页面 | 24 个 `*screen*.dart`，11 个功能模块 |
| 设计令牌 | `lib/app/app_theme.dart` 中 **80** 个 `static const Color`（ink/paper/midnight/nightSurface/cream/blush/berry/gold/…） |
| 文案 | `lib/app/app_strings.dart` **597** 个 getter，5 语言（zhCn/zhTw/en/ja/ko） |
| 视觉语言组件 | `page_visual_language.dart`、`app_page.dart`、`ambient_effect.dart`、`petal_drift.dart`、`paper_atmosphere.dart`、`soft_light_wash.dart`、`journal_state_view.dart`、`journal_page_heading.dart`、`circle_badge.dart`、`feature_tile.dart`、`section_header.dart` |
| 空态/错误态组件 | `JournalStateView` 被 **5** 个文件复用（统一空态与重试按钮） |
| Golden 基准 | 12 张（`test/goldens/`：ambient_home / ambient_calendar / ambient_notes / ambient_us + 8 张场景图） |

---

## 2. 本轮 UI 改动（仅缺陷修复，无重设计）

| 改动 | 位置 | 说明 |
| --- | --- | --- |
| 12 处输入型 `AlertDialog` 补 `scrollable: true` | `memories/bucket_list_screen.dart`(2)、`settings/account_security_screen.dart`(3)、`settings/settings_screen.dart`(6)、`timeline/entry_comments_section.dart`(1) | 超大字号/矮屏下对话框可滚动，不再溢出 |
| 图片显示统一规范 | `storage_image_spec.dart`（新增）+ 9 个调用点 | 5 种角色（thumbnail/grid/cover/avatar/viewer）统一 fit、圆角、解码轴与占位；**不改变任何页面布局** |
| 历史页月份以服务端日期为准 | `daily_qa_history_screen.dart` | 跨时区不显示错误月份；回前台自动对齐 |

未改动：颜色令牌、字体、间距体系、页面结构、动效参数、图标资源。

---

## 3. 可用性与无障碍审计

| 检查项 | 结果 | 说明 |
| --- | --- | --- |
| IconButton 标签 | **13 / 25** 缺 `tooltip` 或 `Semantics` | 明细：`auth/email_otp_sign_in_screen.dart:260`、`auth/email_register_screen.dart:416/446`、`home/cover_album_sheet.dart:408`、`home/daily_qa_history_screen.dart:388`、`longterm/annual_report_screen.dart:282/299`、`longterm/memory_export_screen.dart:124`、`memories/bucket_list_screen.dart:314`、`memories/time_letters_screen.dart:430`、`notifications/notifications_screen.dart:269`、`settings/account_security_screen.dart:532`（ISSUE-11，P3） |
| `Semantics(` 使用量 | 16 处 | 覆盖不足，建议对纯图标按钮补 `tooltip` |
| 字号放大 | 已有测试覆盖 `1.3`（`china_day_label_test.dart:99`）、`1.45`（`calendar_screen_test.dart:1118`）、`2.0`（`china_day_label_test.dart:124`）、参数化（`journal_state_view_test.dart:259`、`ambient_effect_test.dart:805`） | 关键长文本与日历标签不会因放大而裁切 |
| 窄屏宽度 | 未针对 360dp 做专门断言 | 真机/多尺寸回归 `NOT TESTED` |
| 对比度 | `app_theme_contrast_test.dart`、`oc_theme_contrast_test.dart` 通过 | 浅色/深色主题均校验 |
| 触控区域 | 未见小于 44dp 的显式约束问题（抽查 25 个 IconButton 均为默认 `IconButton` 尺寸 48dp） | 逐页未全量审计 |
| 危险操作确认 | 归档/删除均走确认对话框或软删除 | PASS |
| 加载/空/错三态 | 主要列表（计划、随记、历史、通知、回忆）均具备 | PASS |

---

## 4. 交互质量（已实测）

| 场景 | 结论 |
| --- | --- |
| 提交计划后对话框行为 | 成功关闭；失败保留输入并显示「创建失败，请重试」（`plans_notes_idempotency_test.dart`） |
| 双击提交 | `_saving` / `_submitting` 拦截，只写一次 |
| 历史页翻页 | 首屏 + 「看更早的问答」+ 触底自动加载；`has_more` 由服务端给出 |
| 月历 | 当月禁右箭头、非当月显示「回到今天」、按服务端月份渲染 |
| 图片查看器 | `BoxFit.contain`，竖图不裁剪，支持缩放/翻页；缩略图 `cover` 等比例裁剪 |
| 双端实时 | 计划/随记/评论事件 61–276 ms 到达（本地栈） |

---

## 5. 发现与建议（按优先级）

| 级别 | 建议 | 理由 |
| --- | --- | --- |
| P2 | 统一对话框滚动策略（全部 `AlertDialog` 显式 `scrollable: true` 或统一包装） | 当前 25 个对话框策略不一致（12 已补，13 为纯文本确认框，影响小） |
| P3 | 为 13 个图标按钮补 `tooltip` + `semanticLabel` | 屏幕阅读器体验；成本低 |
| P3 | 增加 360dp / 2.0x 的页面级 golden | 目前只有组件级字号测试 |
| P3 | 空态插画与文案统一到 `JournalStateView` | 5 个文件已用，其余列表仍各自实现 |

---

## 6. 未测项

| 项目 | 状态 |
| --- | --- |
| vivo / Redmi 真机视觉回归（截图对比） | **NOT TESTED**（无设备连接） |
| 深色模式在真机的 OLED 表现 | **NOT TESTED** |
| 手势冲突（图片查看器缩放 vs 页面滑动） | **NOT TESTED** |
| 大字体 + 折叠屏/平板布局 | **NOT TESTED** |

---

## 7. 结论

UI/UX 维度：**视觉系统一致、三态齐全、关键交互有自动化验证**；本轮只做缺陷修复（对话框滚动、图片规范），未改动设计语言。可读性/无障碍仍有 P3 级改进空间（13 个图标按钮缺标签、缺窄屏 golden）。真机视觉回归未执行。
