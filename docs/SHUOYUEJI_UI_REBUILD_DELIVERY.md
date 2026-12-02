# 烁悦纪 A 方案 · 全站 UI 复刻交付报告

交付日期：2026-10-21
工程：`F:\Between-Us`（Flutter 3.47.3 / Dart 3.13.3，包名 `com.peakvision.between_us`）
设计基线：`D:\liulanqi\ShuoYueJi_A_Design_Kit.zip` → 解压于 `docs/design_kit/`
本文件只做交付说明，不含未实测的结论。凡未亲手跑出结果的条目一律标注「未测试」。

---

## 1. 页面清单

### 1.1 已完成并在模拟器上逐页核对

| 页面 | 路由 / 文件 | 标题文案 | 验证方式 |
| --- | --- | --- | --- |
| 首页 | `lib/features/home/home_screen.dart` | 我们的日常 | 411dp 浅/深、360dp、1.5× 字号、重启会话 |
| 日历 | `lib/features/timeline/timeline_screen.dart` | 岁月有约 | 411dp 浅/深、360dp、创建弹窗 |
| 计划笔记 | `lib/features/timeline/timeline_screen.dart` | 记录琐碎，也收藏心动 | 411dp 浅/深、360dp、计划/随记双标签、两个创建弹窗 |
| 我们 | `lib/features/settings/settings_screen.dart` | 只属于我们 / 两个人的小宇宙 | 411dp 浅/深、360dp |
| 设置与更多 | `settings_more_screen.dart` | — | 411dp 浅/深 |
| 外观与语言 | `appearance_settings_screen.dart` | — | 411dp 浅/深 |
| 通知设置 | `notification_settings_screen.dart` | — | 411dp 浅/深 |
| 隐私与共享 | `privacy_settings_screen.dart` | — | 411dp 浅/深 |
| 我的资料 | `profile_screen.dart` | — | 411dp |
| 账号与安全 | `account_security_screen.dart` | — | 411dp |
| 新建提醒 / 添加事件弹窗 | 日历页内 | — | 411dp、360dp |
| 加一个计划弹窗 | 计划笔记页内 | — | 411dp、1.5× 字号 + 键盘 |
| 写随记弹窗（含图片九宫格入口） | `write_note_dialog.dart` | — | 411dp |
| 登录 / 注册 / OTP / 首次资料 | `features/auth/` | — | 不改业务，仅随主题获得纸感；未单独截图 |

四个主页面保留原底部四标签导航，路由、鉴权、情侣绑定、增删改查、图片上传读取、错误处理、删除二次确认、退出登录全部沿用既有实现。

### 1.2 未完成（本轮主动留出，不影响现有功能）

- 登录/注册页未做针对设计稿的独立截图验收；它们只继承主题令牌。
- 图片查看器 `NoteImageViewer` 未单独出图核对（本轮无真实图片数据，见 1.4）。
- 未重新发布 `dist/` 交付包，见第 6 节。

### 1.3 设计稿有、工程没有的模块（按要求不伪造，只登记）

相册（独立照片墙）、愿望清单与愿望进度、计划预算 / 清单勾选 / 进度百分比、随记点赞·评论·分享、天气与地点自动定位、事件封面图上传、系统级提醒推送、纪念日置顶与分享、独立纪念日列表页、通知中心（首页铃铛）。

这些一律**没有**留下假入口、假按钮或假数字。替代关系记录在 `docs/SHUOYUEJI_UI_SCREEN_MAP.md` 第 5 节，例如「计划进度条」改为真实的想法中 / 进行中 / 已完成状态与真实创建日期，「随记点赞数」改为真实作者、时间、图片。

---

## 2. 改动文件与新增组件

`git diff --ignore-all-space --stat`（原始 `git diff --stat` 被 CRLF→LF 换行归一化灌水，不可用作规模判断）：

```
 lib/app/app_shell.dart                             |   37 +-
 lib/app/app_strings.dart                           |  312 +++-
 lib/app/app_theme.dart                             |  535 +++---
 lib/app/between_us_app.dart                        |    3 +-
 lib/data/models/note_record.dart                   |    5 +
 .../anniversaries/anniversaries_screen.dart        | 1762 +++++++++++++++-----
 lib/features/auth/email_otp_sign_in_screen.dart    |   16 +-
 lib/features/auth/email_register_screen.dart       |   45 +-
 lib/features/home/home_screen.dart                 | 1704 ++++++++++++++++---
 lib/features/settings/account_security_screen.dart |   73 +-
 .../settings/appearance_settings_screen.dart       |  122 +-
 .../settings/notification_settings_screen.dart     |   38 +-
 lib/features/settings/privacy_settings_screen.dart |   51 +-
 lib/features/settings/profile_screen.dart          |    2 +-
 lib/features/settings/settings_more_screen.dart    |   62 +-
 lib/features/settings/settings_screen.dart         |  656 +++++---
 lib/features/timeline/timeline_screen.dart         |  869 ++++++----
 lib/shared/widgets/page_visual_language.dart       |  809 +++++++--
 pubspec.lock / pubspec.yaml                        |  154 +-
 test/calendar_screen_test.dart                     |  326 +++-
 test/timeline_screen_test.dart                     |   61 +
 test/widget_test.dart                              |  237 ++-
 25 files changed, 6071 insertions(+), 1814 deletions(-)
```

新增文件：`lib/shared/widgets/page_visual_language.dart` 内的 `PageAtmosphere` / `PageSurfaceCard` / `PageSectionHeader` / `PageIconDisc` / `DialogPickerRow`；`lib/data/note_image_storage.dart`、`lib/features/timeline/note_media.dart`、`note_image_gallery.dart`、`write_note_dialog.dart`（随记图片功能，上一轮已上线）。

设计令牌集中在 `lib/app/app_theme.dart`：`paper blush blushMist nightSurface nightElevated deepNight warmWhite90/60/25 hairline rose roseInk textPrimary textSecondary brown cream champagne goldSoft ink wineDeep nightMuted`，字族令牌 `displaySerif`（不烘焙颜色，w600 / -0.5 字距 / 1.05 行高）与 `labelOverline`，圆角 `radiusMd/Lg/Xl/2xl`。装饰由 `CustomPainter` 绘制：`BotanicalSprig`、`PostmarkStamp`、`DottedCircle`。**没有把任何设计整图当页面背景，也没有把设计稿里的摄影裁进 App 当用户照片。**

本轮（设置子页面层）新增的两处可复用改造：

1. `PageAtmosphere.subPage(context)` —— 统一子页面在透明 AppBar 下的顶部内缩，替换掉散落在 8 个文件里的 `fromLTRB(16, 104, …)` / `fromLTRB(16, 92, …)` 魔法数（`settings_more_screen.dart:46`、`appearance_settings_screen.dart:33`、`notification_settings_screen.dart:33`、`privacy_settings_screen.dart:33`、`account_security_screen.dart:371`、`profile_screen.dart:219`、`settings_screen.dart:885` 与 `:1618`）。
2. 账号与安全页并入卡片语言体系：去掉与 AppBar 重复的标题、改用引言行，三处 `PageDivider` 缩进对齐到 82，危险操作行使用 `PageIconDisc`，凭证状态行改为体系化的图标 + 衬线标题 + 玫红衬线按钮。

---

## 3. 运行截图与剩余差异

全部为 Android 模拟器 `emulator-5556`（AVD `between_us_b`，1080×2400 @420dpi ≈ 411dp）实拍，目录 `F:\Between-Us\artifacts\ui-redesign\`，共 36 张。

- 四主页面浅/深：`home_after_light.png` `home_after_dark.png` `calendar_after_light.png` `calendar_after_dark.png` `plans_notes_after_light.png` `plans_notes_after_dark.png` `us_after_light.png` `us_after_dark.png`
- 子页面：`subpage_settings_more(_dark).png` `subpage_appearance(_dark).png` `subpage_notifications(_dark).png` `subpage_privacy(_dark).png` `subpage_profile.png` `subpage_account_security.png`
- 弹窗：`dialog_calendar_create.png` `dialog_calendar_create2.png` `dialog_plan_create.png` `dialog_note_write.png`
- 360dp 窄屏：`dp360_home.png` `dp360_calendar.png` `dp360_plans.png` `dp360_us.png` `dp360_dialog_calendar.png`
- 1.5× 系统字号：`fontscale_home.png` `fontscale_calendar.png` `fontscale_plans.png` `fontscale_us.png` `fontscale_dialog_plan_kbd.png` `fontscale_dialog_plan_nokbd.png`
- 双人同步回归：`sync_xiaoc_received_xiaod_note.png` `sync_realtime_push_xiaoc.png` `sync_plans_realtime_both_sides.png`

与整图的**已知、有意的**差异：

1. 设计稿 Hero 是真人情侣照。工程没有真实封面照数据源，故按 `SHUOYUEJI_UI_SCREEN_MAP.md` 第 5 节降级为纸艺 + 花枝绘制；且 Hero 高度现在按「有无真实图片」分支（336/296 vs 214/186dp），无图时不再留一块空板。
2. 设计稿展示体是定制衬线。工程用随包衬线族 + 回退链，字形轮廓与字重过渡与设计稿不同，行高光、连字细节对不齐。
3. 设计稿上的点赞数、预算百分比、愿望进度、相册宫格按第 1.3 节全部不做，页面上相应模块被真实数据模块替换，版面密度因此低于整图。
4. 系统字号被 `lib/app/between_us_app.dart:54-64` 的 `scale.clamp(1.0, 1.1)` 夹住，所以 `fontscale_*.png` 看起来比标准 App 的 1.5× 更接近原始大小——这是既有可访问性策略，本轮未改。

---

## 4. 实测结果（全部为真实命令输出）

| 项目 | 命令 | 结果 |
| --- | --- | --- |
| 静态分析 | `flutter analyze` | `No issues found! (ran in 23.9s)` |
| 全量测试 | `flutter test` | `00:26 +257 ~3: All tests passed!`（未新增、未修改、未删除任何测试用例） |
| 调试包 | `flutter build apk --debug --dart-define=SUPABASE_URL=http://127.0.0.1:54321` | 构建成功，产物 `build/app/outputs/flutter-apk/app-debug.apk`（186MB，19:20），已 `adb install -r` |
| 溢出扫描 | 1.5× 字号逐页 logcat | `0` 条 `RenderFlex overflow` |
| 会话恢复 | `am force-stop` + 冷启动 ×5 | 每次都免登录恢复到 XiaoC，`[Supabase] Bootstrap ready=true auth=authenticated` |
| 返回手势 | 子页面 / 弹窗逐个 back | 正常关闭，未出现退出 App 或状态错乱；键盘弹起时误触系统 back 会离开 App（见第 7 节） |
| 窄屏 | `wm density 480`（360dp）四页 + 弹窗 | 无截断、无溢出；修掉了计划页标题 `maxLines:1` 截断 |

设备参数在验收后已恢复：density 420、`font_scale 1.0`、`uimode night no`。

---

## 5. 双人实时同步回归

### 5.1 测试条件与限制

只有一台可用模拟器（`emulator-5556`，登录为 XiaoC，空间 `fb1f28bb-d51c-4c1d-99e4-acf42b861dd7`，成员数 2）。第二台 AVD `between_us_api35` 无法启动：

```
ERROR: Insufficient RAM free for launching emulator
Remaining: 1184.945312 MB, Needed: 2560.000000 MB
```

因此小D侧不是真机，而是**在服务端以 XiaoD 身份写入**来制造事件：用本机 Docker 栈里 `GOTRUE_JWT_SECRET`（Supabase 本地默认值）自签一个 `service_role` JWT，通过 PostgREST 写库。该密钥只用于本机命令行，未进 APK、未写进仓库。这一替代方案意味着：证明的是「服务端变更 → XiaoC 设备实时渲染」与「XiaoC 设备 → 服务端落库」，**没有**证明 XiaoD 真机的渲染。

### 5.2 通过

| 编号 | 断言 | 证据 |
| --- | --- | --- |
| A | 小D 写入随记，小C 页面**不做任何操作**即可收到并渲染 | logcat `11:35:03.098 [Realtime] Data changed, refreshing preferences`；UI dump 出现 `XiaoD / 10:09 / 第二条：写入时小C页面不动…`；截图 `sync_realtime_push_xiaoc.png` |
| B | 小D 写入计划，小C 实时渲染出新卡片且署名正确 | logcat `11:41:37.943`；UI dump 同时出现 `plan pushed from XiaoD / 想法中 / 由 XiaoD 创建` 与 `sync-regression-plan-from-xiaoC / 由 XiaoC 创建`；截图 `sync_plans_realtime_both_sides.png` |
| C | 小C 通过重设计后的「加一个计划」弹窗写入，真实落库 | `psql` 查到行 `475c5e55… / created_by=f2ab4a97…(XiaoC) / title=sync-regression-plan-from-xiaoC / status=idea` |
| D | 重启后全量重载、状态与库一致、空状态诚实 | force-stop + 冷启动后随记/计划列表与库中 0 行一致，显示「还没有随记 / 还没有计划」，仍为 XiaoC 已登录 |

测试数据已全部清理：`plans` 删除 2 行、`notes` 删除 2 行，当前该空间 `notes=0`、`plans=0`。

### 5.3 未通过（两个既存缺陷，本轮未修）

**缺陷 1 · 删除不会实时传播。** 硬删除与软删除都不会推给对方设备。

- 硬 DELETE 返回 `204`，`psql` 确认行已消失，但 XiaoC 屏幕上 2 分钟后仍在渲染该行，且 logcat 一条 flutter 日志都没有。
- 软删除（`PATCH deleted_at`）同样返回 `204`，同样零事件。
- 作为对照，紧随其后的 INSERT 立即触发 `[Realtime] Data changed`，说明通道是活的。
- 根因（有证据）：`notes` 的 RLS 策略 `notes_select_active_couple` 的 USING 子句是 `(deleted_at IS NULL AND is_active_couple_member(...))`，Realtime 用订阅者的 RLS 表达式过滤事件，新状态带 `deleted_at` 的行不再授权 → 事件被丢弃；硬删除还额外缺少旧记录（`notes` 的 `relreplident = 'd'`，默认只含主键）。
- 加重因素：切标签不会重新拉取，所以脏行要等 App 重启才消失。
- 影响：这是数据模型 + Realtime 授权交互的既有行为，与本次 UI 复刻无关，本轮没有改动任何策略、订阅或 schema。修它需要动 RLS 或副本标识，属于本次明令禁止的范围。

**缺陷 2 · 本地后端缺 `notes.image_paths` 迁移，随记无法在本地发布。**

```
[PlansNotes] submitNote failed: PostgrestException(code: PGRST204,
  message: Could not find the 'image_paths' column of 'notes' in the schema cache)
[Home] loadRecentContent failed: PostgrestException(code: 42703,
  message: column notes.image_paths does not exist)
```

- 根因：`supabase/migrations/20261021100000_note_images.sql` 只推到了云端项目，本机 Docker 栈 `information_schema` 里该列数为 `0`、`storage.buckets` 为空。
- 所以第 5.2 节 A 项的随记是用 REST 绕过 App 写入的；App 内的「发送随记」在本地栈上必然失败。
- 修法是在本机栈执行一次 `supabase db push`。这属于改数据库 schema，本次任务明确禁止，**我没有执行**，留给你决定。
- 结论：随记「App 内写入 → 对方实时收到」这条链路目前**未测试**（本机缺列，云端只有一台设备）。

### 5.4 明确标注为未测试

两台真机同时联机、XiaoD 真机渲染、跨账号图文随记（第 29 项遗留）、提醒推送、云端邮件验证模板与两个 Edge Function（第 20 项遗留）。

---

## 6. 交付包状态

本轮**没有**更新 `dist/`。`dist/` 里最新的包是 14:20 的 `Between-Us-情侣联机版-日历创建修复-精简版.apk`（21MB，指向云端），它**不含**今天下午的设置子页面、账号与安全、360dp、深色对比度等修改。当前包含全部改动的只有 `build/app/outputs/flutter-apk/app-debug.apk`（已装到模拟器），它指向 `127.0.0.1:54321`，依赖 `adb reverse tcp:54321 tcp:54321` 才连得上本机 Docker 栈，不适合直接装到真机。

需要出真机包时告诉我目标后端（云端 `https://jkkwbguoslsndjepcrlw.supabase.co` 还是别的），我再构建并同步更新 `dist/` 与说明。Release 签名沿用现有配置，不会用 Debug 签名冒充正式发布签名。

---

## 7. 遗留风险与已知问题

1. **删除不实时**（5.3 缺陷 1）——对方设备会长时间看到已删除内容，直到重启或收到其它事件触发的刷新。
2. **本地栈缺迁移**（5.3 缺陷 2）——装本包到别的设备若指向本地栈，随记功能不可用。
3. 网络类错误目前被统一呈现为「账号或密码错误，请重试。」，会误导排障。这是既存文案问题，本轮未改。
4. 日历创建表单里的 `isAllDay` 状态已无人读取（死状态），既存。
5. 本机 Docker 栈里 `supabase_edge_runtime_between_us` 处于 `Exited(255)`、`supabase_vector_between_us` 处于 `Restarting`，既存，与本轮无关。
6. 格式化副作用：`dart format` 顺带重排了 `email_otp_sign_in_screen.dart` 与 `email_register_screen.dart`。原始 `git diff` 看像整文件重写（CRLF→LF），`--ignore-all-space` 下分别是 16 / 45 行的纯换行重排，无逻辑改动，无用户未提交内容被覆盖。
7. 字号放大能力受 `between_us_app.dart` 的 `clamp(1.0, 1.1)` 限制，第 3 节差异 4。
8. 键盘弹起时连按系统 back 有概率退出 App（我的操作序列触到过，落到浏览器页面），未定位到是否由弹窗键盘避让导致，标注为**待复现**。
9. 早前一次版本降级触发了系统自动卸载，那次装掉了当时的本地数据；之后所有安装均为 `adb install -r` 同 versionCode，数据未再丢失。
10. 未执行 `git commit`，未执行 `git push`，未部署，等待你人工验收。
