# 烁悦纪 0.4.0 全 App 测试矩阵

- 执行日期：2026-11-02
- 目标版本：`0.4.0+6040`
- 命令与结果（真实输出）：
  - `flutter analyze` → `No issues found! (61.7s)`（对话框补丁后复跑 `42.0s`，仍 0 issue）
  - `flutter test -j 1` → `01:41 +722: All tests passed!`
  - 分组抽样：`test/daily_qa_comments_test.dart` + `calendar_screen_test.dart` + `plans_notes_idempotency_test.dart` + `plans_notes_write_test.dart` → `+59: All tests passed!`

> 说明：本文件只登记**实际执行过**的自动化测试；真机项一律标 `NOT TESTED`，不以模拟器或测试宿主结果代替。

---

## 1. 测试资产总览

| 项目 | 数量 |
| --- | --- |
| 测试文件 | 62 |
| 通过用例 | 722 |
| Golden 基准图 | 12（`test/goldens/*.png`） |
| 端到端 harness（Node，仓库外） | 2 个：`dual_sync.mjs`（34 checks）、`prod_probe.mjs`（22 checks，本地栈） |
| SQL 套件（隔离双库） | 17 runs / 17 passed |

---

## 2. 页面 × 测试覆盖矩阵

图例：`✅` 有直接覆盖用例；`◐` 间接覆盖（同模块或组件级）；`—` 无直接覆盖。

| 页面 / 模块 | 直接测试文件 | 覆盖 | 备注 |
| --- | --- | --- | --- |
| `auth/email_otp_sign_in_screen` | `widget_test.dart`、`recovery_email_delivery_test.dart` | ◐ | 登录主流程经 controller 用例覆盖 |
| `auth/email_register_screen` | `recovery_email_delivery_test.dart`、`display_name_test.dart` | ◐ | 注册/资料校验 |
| `auth/first_profile_setup_screen` | `display_name_test.dart`、`avatar_initial_test.dart` | ◐ | 资料字段与首字母头像 |
| `home/home_screen` | `oc_home_screen_test.dart`、`today_together_test.dart`、`partner_activity_test.dart` | ✅ | 卡片、问答入口、伴侣动态 |
| `home/daily_qa_detail_screen` | `daily_qa_v2_test.dart`、`daily_qa_comments_test.dart`、`entry_comments_section_test.dart` | ✅ | 答题、解锁、评论 |
| `home/daily_qa_history_screen` | `daily_qa_history_screen_test.dart`（6 用例） | ✅ | 首屏/翻页/月历/回前台 |
| `timeline/timeline_screen` | `timeline_screen_test.dart`、`oc_timeline_screen_test.dart`、`plans_notes_write_test.dart`、`plans_notes_local_first_test.dart`、`plans_notes_idempotency_test.dart` | ✅ | 含 4 项幂等用例 |
| `anniversaries/anniversaries_screen` | `calendar_screen_test.dart`、`oc_calendar_screen_test.dart`、`calendar_entry_data_test.dart` | ✅ | 事件增删改与校验 |
| `memories/*` | `memories_test.dart`、`longterm_test.dart`、`note_media_test.dart` | ◐ | 仓库与列表逻辑 |
| `longterm/annual_report_screen` | `longterm_test.dart` | ◐ | 数据聚合 |
| `longterm/festival_screen` | `china_calendar_test.dart`、`china_day_label_test.dart` | ◐ | 农历/节日数据 |
| `longterm/memory_export_screen` | `longterm_test.dart` | ◐ | 导出数据装配 |
| `notifications/notifications_screen` | `notifications_screen_test.dart`、`app_notification_test.dart`、`notification_preferences_sync_test.dart` | ✅ | 列表、偏好同步 |
| `settings/settings_screen` | `app_theme_contrast_test.dart`、`oc_theme_contrast_test.dart`、`home_cover_*_test.dart` | ◐ | 主题对比度与封面入口 |
| `settings/account_security_screen` | `recovery_email_delivery_test.dart`、`recovery_email_sql_test.dart` | ◐ | 邮箱恢复链路 |
| `settings/privacy_settings_screen` | `supabase_config_test.dart`、`cycle_record_test.dart` | ◐ | 隐私开关与本地敏感数据 |
| `settings/{appearance,notification}_settings_screen` | `notification_preferences_sync_test.dart`、`app_theme_contrast_test.dart` | ◐ | |
| `settings/{profile,settings_more}_screen` | `avatar_initial_test.dart`、`display_name_test.dart` | ◐ | |
| `profile/profile_screen`、`wishlist_screen` | — | — | 占位/静态内容为主，无独立断言 |
| `app_shell`（4 tab 导航） | `oc_theme_contrast_test.dart`、`widget_test.dart` | ◐ | 主题对比度 + 导航结构；窄屏 360dp 无专门断言 |

---

## 3. 关键行为测试清单（按专项）

### 3.1 数据写入与幂等（新增）

| 用例 | 文件 | 断言要点 |
| --- | --- | --- |
| `isDuplicateKeyError` 仅识别 `23505` | `plans_notes_idempotency_test.dart` | 其他 code / 普通异常为 false |
| 失败后重试复用同一客户端 id | 同上 | `createPlanIds` 长度 1 → 2 且两次 id 相同；对话框不关闭（不假成功） |
| 编辑既有计划不发送客户端 id | 同上 | `updatePlanCalls==1`，`createPlanIds` 为空 |
| 计划写入被 RLS 拒绝时报错而非静默成功 | `plans_notes_write_test.dart` | `PlansNotesWriteRejectedException` |
| 本地优先读缓存再刷新 | `plans_notes_local_first_test.dart` | 首帧来自缓存、随后被远端覆盖 |

### 3.2 每日问答 V2 + 评论

| 用例 | 文件 |
| --- | --- |
| 模型解析（`server_today`/`is_today`/`can_answer`/`comment_count`） | `daily_qa_v2_test.dart` |
| 提交后不重复拉题（请求数 3→1） | `daily_qa_v2_perf_test.dart` |
| 刚解锁时定向补拉一次伴侣答案 | `daily_qa_v2_perf_test.dart` |
| 慢响应代际号防止旧响应覆盖新状态 | `daily_qa_v2_test.dart` |
| 历史游标翻页去重 | `daily_qa_v2_test.dart` |
| 未解锁时评论锁定 / 软删除保留回复 | `daily_qa_comments_test.dart`（3 项） |
| 月历按服务端月份、回前台对齐 | `daily_qa_history_screen_test.dart`（6 项） |

### 3.3 图片显示与缓存

| 用例 | 文件 |
| --- | --- |
| 16:9 / 9:16 / 1:1 单轴解码保持比例 | `storage_image_spec_test.dart` |
| 双轴解码复现 0.3.8 拉伸（回归守卫） | 同上 |
| 混合九宫格三图比例与 fit | 同上 |
| 签名 URL 过期重签、首败自动重试 | 同上 + `signed_url_cache_test.dart` |
| 账号/空间切换缓存隔离、登出清理 | 同上 + `media_cache_test.dart` |
| 仓库守卫：`lib/` 无 `cacheHeight`、`resizeIfNeeded(` 第二参为 null | 同上 |

### 3.4 视觉与主题

| 用例 | 文件 |
| --- | --- |
| 4 个主页面 golden（ambient_*） | `ambient_goldens_test.dart` |
| 场景 golden（e4_scene_autumnMaple 等 8 张） | `scene_goldens_test.dart` |
| 对比度（浅/深色主题） | `app_theme_contrast_test.dart`、`oc_theme_contrast_test.dart` |
| 动效组件（花瓣、环境光） | `ambient_effect_test.dart`、`petal_drift_test.dart` |

---

## 4. 端到端（真实服务）测试

| 套件 | 环境 | 结果 | 覆盖 |
| --- | --- | --- | --- |
| `dual_sync.mjs` | 本地真实 Supabase 栈（API `127.0.0.1:54321`） | **34/34 PASS** | 建空间/邀请/加入、计划与随记双端同步、评论与通知、断线重连收敛、并发 LWW、关闭空间失权、清理 |
| `prod_probe.mjs` | 本地真实 Supabase 栈 | **22/22 PASS** | 三账号、同题、首答不可见、解锁互见、评论/回复/软删除、历史与月历、Realtime 91 ms、非成员 0 事件 |
| `rls_verify.py` | **生产**（只读，`db query` + `set local role`） | **25/25 PASS** | 伴侣可见性、非成员拒绝（`42501`）、未来日期不泄露、通知不含答案正文 |
| SQL 套件 ×2 库 | 隔离容器 `qa-v2-test` | **17/17 PASS** | 题库 365、选题 365 天不重复、RLS/解锁、分页、月历、权限/publication、重复应用幂等 |

---

## 5. 未覆盖项（必须如实标注）

| 项目 | 状态 | 原因 |
| --- | --- | --- |
| vivo / Redmi 真机双端验收 | **NOT TESTED** | 当前无设备连接（`adb devices` 为空），`device_acceptance.ps1` 已就绪待跑 |
| 生产写入路径（计划/随记/评论真实落库） | **NOT TESTED** | 本机出口对 `*.supabase.co` TLS 被 RST，`api.supabase.com` 仍可达 |
| 生产 Realtime 托管运行时 | **NOT TESTED** | 同上（仅本地栈验证） |
| 设备冷启动/后台耗电/帧率 | **NOT TESTED** | 需真机；`[Perf]` 打点已就位 |
| 图片导出/分享到系统相册 | **NOT TESTED** | 依赖真机权限流 |
| 计划/随记离线写入队列 | 功能缺失 | ISSUE-05，非测试缺口 |

---

## 6. 复跑命令

```bash
cd F:/Between-Us
flutter analyze
flutter test -j 1

# 双端同步（需本地 Supabase 栈：supabase start）
node F:/Between-Us-QA-V2-Work/release/dual_sync.mjs

# 生产联调探针（需本机可访问 *.supabase.co）
node F:/Between-Us-QA-V2-Work/release/prod_probe.mjs

# 真机验收（需连接设备）
powershell -File F:/Between-Us-QA-V2-Work/release/device_acceptance.ps1 -Serial <序列号> -Apk "F:/Between-Us-QA-V2-Work/release/artifacts/ShuoYueJi-v0.4.0+6040-rc-arm64-release-20261102.apk"
```
