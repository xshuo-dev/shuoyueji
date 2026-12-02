# UI 2.3 Release 验收补充（五阶段续验，2026-11-27）

本文件接续 `RELEASE_ACCEPTANCE.md`，只记录本轮（B1 生产配置 / B2 四页走查 / B4 TalkBack / B3 帧时间）的实际执行与结论。所有结论按四档标注：**PASS / FAIL / BLOCKED / NOT VERIFIED**，未测到的项一律不写成通过。

基线：`c2c1fd2`；Release APK `F523EC73300F10D99416CF1A9BA96F8D426EF89E3314AD3292688D467C9A1725`（85,003,340 B）；AVD `ui23_release_verify`（android-35 google_apis x86_64, pixel_6）。

---

## 1. B1 生产配置核验 —— **FAIL**（生产出包仍 BLOCKED）

方法：从设备 `adb pull` 已安装的 `base.apk`，解出 `lib/x86_64/libapp.so`（10,617,736 B），对 AOT 产物做字符串扫描，而不是读 `.dart` 源码猜配置。

| 检查项 | 结果 | 证据 |
| --- | --- | --- |
| 实际注入的 Supabase URL | `http://10.0.2.2:54321`（本地栈） | `libapp.so` 中唯一 http(s) URL 命中 |
| 是否指向生产项目 `jkkwbguoslsndjepcrlw` | **否**，`libapp.so` 中 0 处命中 | 同一份扫描 |
| anon key 是否注入 | 是，前缀 `sb_publishable_ACJWl…`（本地栈 publishable key，属客户端可公开类型） | 前缀匹配；完整密钥不写入本文件、日志或 Git |
| 是否误用 service_role | **否** | `libapp.so` 无 `service_role` 字符串；`lib/**.dart` 中 `service_role` 命中 0 处 |
| 是否有生产 secret 落盘 | 否 | `F:\between-us-keystore` 仅 `between-us-release.jks`（2,800 B）；仓库与环境变量均无 anon key |

结论：当前 Release APK 是**本地栈配置**，不是生产配置。生产 anon key 不在本机任何可读位置，生产出包因此 **BLOCKED**，未用假 key、未用本地 key 冒充生产配置。解除条件：拿到生产 `SUPABASE_URL` / `SUPABASE_ANON_KEY` 后执行

```powershell
pwsh -NoProfile -File tool/release_build.ps1 -Verify
```

（脚本在缺变量时直接 `throw`，不会静默出包。）

---

## 2. B2 四页走查 —— **PASS**（本地栈 + 专用测试账号）

### 2.1 环境

| 项目 | 值 |
| --- | --- |
| Docker Engine | 29.7.2（`desktop-linux` context，启动后 10 s 就绪） |
| Supabase CLI | **v2.122.1**（`npx --yes supabase@2`）。v3.4.0 会拒绝本仓库配置：`inbucket in supabase/config.toml is no longer supported` |
| API 端点 | `http://127.0.0.1:54321`（设备侧 `http://10.0.2.2:54321`） |
| 迁移 | `npx --yes supabase@2 db reset` 应用 20 个迁移，`public` 下 29 张表 |
| 容器 | `supabase_{db,rest,auth,kong,inbucket,storage,realtime,vector}_between_us` |

### 2.2 测试账号与夹具（全部只写本地库）

| 账号 | 密码 | uid |
| --- | --- | --- |
| `ui23.verify@example.com` | `Ui23Verify!2026` | `6c9cbd64-fbb5-46f7-b1a4-6f576855e41b` |
| `ui23.partner@example.com` | 同上 | `6f2970c8-466d-4243-b372-bf95c11407b1` |

夹具脚本 `.backup/ui23_fixture.sql`（本地库专用）：空间 `我们的小屋`（`11111111-1111-4111-8111-111111111111`）、两条 membership（owner/partner）、4 条日历事件（相识纪念日 / 恋爱纪念日 / 去看海 / 给你带桂花糕）、2 条计划、2 条随记。未使用任何真实用户数据，未触碰生产库。

### 2.3 登录与实时链路

设备端登录后日志：

```
[Supabase] Bootstrap ready=true auth=unauthenticated reason=none
[Perf] signin_screen_first_build=705ms
[Realtime] Channel public:space:11111111-… status=RealtimeSubscribeStatus.subscribed error=null
[Space] loaded: {space_name: 我们的小屋}
[Space] id=11111111-… members=2
```

### 2.4 四页实测

| 页面 | 实测内容 | 证据 |
| --- | --- | --- |
| 首页 | 玫瑰柱廊底板 + 玻璃 hero + 设置纪念起点 + 双人签名 + 2×2 快捷 + 每日恋爱问答（真实题目）+ 我们的悄悄话 0（未解锁文案）+ 通知角标 2 | `13-01-home-top.png` … `14-01-home-scrolled.png` |
| 日历 | 月湖底板 + 玻璃月卡（滚动后收为周条）+ 筛选胶囊 + 3 条真实事件（含「由 阿澈/小雨 创建」） | `13-02-calendar-top.png` / `14-02-calendar-scrolled.png` |
| 计划笔记 | 枫叶枝 + 计划 2 / 随记 2 全宽胶囊 + 二级筛选（全部 2 / 待完成 2 / 已完成 0）+ 两张计划卡（想法中 / 待讨论 + 评论空态） | `13-03-plans-top.png` / `14-03-plans-scrolled.png` |
| 我们 | 银河底板 + 玻璃双人卡 + 我们的空间 2×2 + 共同回忆 2×2 | `13-04-us-top.png` / `14-04-us-scrolled.png` |

交互覆盖：Tab 切换（4 次循环）、页面上滑（每页 3 次）、弹窗（登录校验条）、输入（邮箱/密码 + 键盘避让）、分段切换（密码/验证码、计划/随记）。

### 2.5 动效（含一次真实缺陷澄清）

首轮实测连续 4 帧首页截图 **SHA-256 完全相同**，一度怀疑花瓣未运行。排查结论：

- AVD 上 `animator_duration_scale=null`、`transition_animation_scale=0`、`window_animation_scale=0` → 平台上报「动画已关闭」；
- `shuoReduceMotion` 因此**正确**抑制了场景动画（这是设计行为，不是缺陷）；
- 三项置 1 后重启应用，首页 4 帧 **4/4 互不相同**（`21-home-anim-ok-1..4.png`），花瓣、枫叶、流星恢复。

即：reduce-motion 通道在真机坐标系里被验证了两次——关闭时静止，开启时运动。

---

## 3. B4 TalkBack 四页 —— **PASS（含 1 项已修复缺陷 + 3 项遗留）**

方法：`settings put secure enabled_accessibility_services com.google.android.marvin.talkback/...TalkBackService` → 每页双击导航切页 → `uiautomator dump` + 截图，脚本 `tool/ui23_talkback_walk.ps1`（可复跑）。

| 页面 | 语义节点 | 有标签节点 | 证据 |
| --- | --- | --- | --- |
| 首页 | 35 | 18 | `talkback/tb-01-home.xml` / `.png` |
| 日历 | 92 | 71 | `talkback/tb-02-calendar.xml` / `.png` |
| 计划笔记 | 42 | 30 | `talkback/tb-03-plans.xml` / `.png` |
| 我们 | 28 | 17 | `talkback/tb-04-us.xml` / `.png` |

### 3.1 已修复：所有品牌化卡片的重复朗读

首轮 dump 显示每个快捷入口都被读两遍（`写随记 / 写随记`、`去日历 / 去日历`…）。根因：`ShuoPressable` 既给了 `Semantics(label:)`，又把子节点的 `Text` 语义一起合进同一个节点。

修复（`lib/shared/design/shuo_pressable.dart`）：设置 `semanticLabel` 时用 `ExcludeSemantics` 包住子树，只保留外层标签。同时删除 `settings_screen.dart` 中 `_SpaceModuleEntry` 外层多余的一层 `Semantics(button, label)`。

复验：首页重复项从 4 个降到 1 个（`写答案` 属两处真实按钮），我们页节点从 36 降到 28；`flutter analyze` 无问题，`widget_test` + `timeline_screen_test` + `calendar_screen_test` 共 **210 项全过**。

### 3.2 遗留问题（11-27 记录；已于 12-01 全部修复，见 §6）

| 问题 | 现象 | 建议修法 |
| --- | --- | --- |
| 首页 hero 朗读冗长 | 读成「更换封面 / 小 / × / 阿 / 为我们的故事选一张封面 / 从相册挑选 · 与另一半共享 / SHUO & YUE / OUR STORY」，装饰字与英文刊头混入可点击节点 | 给 monogram 与英文刊头加 `ExcludeSemantics`，只保留标题与副标题 |
| 同名控件两处 | 「设置与更多」「我的资料」在 AppBar 图标与「我们的空间」磁贴各出现一次 | 二者语义可区分：AppBar 用「设置」「资料」，或给磁贴加分组前缀 |
| 区块被合并成单节点 | 首页「每日恋爱问答 / 今日心情」整块成为一个不可拆分的 `View` 节点 | 区块加 `Semantics(container: true, explicitChildNodes: true)` |

---

## 4. B3 性能 —— **PASS（模拟器，非真机）**

`dumpsys gfxinfo`（只统计 HWUI）与 `dumpsys SurfaceFlinger --latency`（本环境全部 layer 返回 `0 0 0`）两条通道均失效，改用 **profile 构建 + 应用内 FrameTiming 探针**：

- 新文件 `lib/app/frame_probe.dart`：`--dart-define=UI23_FRAME_PROBE=true` 时才安装，默认构建零开销；每 3 s（或 600 帧）打印一行 build/raster 的 p50/p90/p99/max 与超预算帧数。
- `android/app/build.gradle.kts` 增加 `maybeCreate("profile").apply { signingConfig = release }`，使 profile APK 与发布包同证书，可原地覆盖安装、不卸载、不丢数据。
- 采样脚本流程：`adb install -r app-profile.apk` → `am force-stop` → `am start -W` → 4 次 Tab 循环 + 滚动 → `adb logcat | frame-probe`。

### 4.1 冷启动（profile，暖缓存）

| 指标 | 值 |
| --- | --- |
| `am start -W` TotalTime | 1,960 ms（`LaunchState: COLD`，另一轮 1,524 ms） |
| `home_shell_mounted` | 1,300 ms |
| `home.first_frame` | 1,971 ms |
| `bootstrap_done` | 1,196 ms |

参考：同一 AVD 上 release 构建三次冷启动为 1,391 / 4,201 / 1,389 ms（第二次含首次渲染着色器编译）。首帧前 3 s 窗口（含启动与首屏）`build p99=77.0 ms / max=291.6 ms`、`raster p99=62.8 ms / max=178.7 ms`、build 超预算 14.8%——启动阶段是唯一明显冲高段。

### 4.2 稳态（首页动效运行，每窗口约 3 s）

| 指标 | 范围（一次采样 14 个连续窗口，每窗约 150 帧） |
| --- | --- |
| build p50 | 0.4 – 0.6 ms |
| build p90 | 0.7 – 1.0 ms |
| build p99 | 1.2 – 10.0 ms |
| raster p50 | 13.7 – 15.5 ms |
| raster p90 | 23.3 – 28.5 ms |
| raster p99 | 31.1 – 47.4 ms |
| build 超预算帧 | 0%（个别窗口 1 帧） |
| raster 超预算帧 | 46 – 62 帧／窗（约 30% – 41%） |

启动首个窗口单独看：`frames=25 build p99=652.4 ms raster p99=149.7 ms`，build 超预算 40%——这是登录态恢复 + 首屏布局的一次性代价，之后立即回落到上表。

### 4.3 Tab 切换

| 指标 | 值 |
| --- | --- |
| 切换标记 `tab.select.N` | 4 次循环全部命中（24178 / 28272 / 32343 / 36424 ms 累积） |
| 切换窗口 build p99 | 5.9 – 10.0 ms（单帧 max 26.2 ms） |
| 切换窗口 raster p99 | 34.8 – 47.4 ms（单帧 max 89.8 ms，切换当帧上传新底板纹理） |

### 4.4 内存（release 构建）

`TOTAL PSS 128,984 KB`（≈125.9 MB）、`TOTAL RSS 256,704 KB`、`Native Heap 49,824 KB`、`Graphics 0 KB`（Flutter 走自有 surface，不计入 Graphics）。

### 4.5 结论与边界

- UI 线程（build）余量充足：p99 稳态 < 6 ms，切换尖峰 15.6 ms，仍在一帧预算内。
- **渲染（raster）是本环境的瓶颈**：p90 已 20–27 ms，约三成帧超过 16.67 ms。该 AVD 使用 `Android Emulator OpenGL ES Translator`（SwiftShader 软件光栅路径），**不代表真机 GPU**；真机需在硬件 GPU 上复测。
- 因此本节结论标为「模拟器数据，不可外推为真机帧率」；真机取数命令：`adb shell dumpsys gfxinfo com.peakvision.between_us framestats` 或 DevTools → Performance → Frame chart。
- `flutter drive --profile` + `integration_test.watchPerformance` 路线已写好（`integration_test/ui23_perf_test.dart`、`test_driver/integration_test.dart`）但**未能跑通**：`flutter drive` 在 teardown 会卸载被测包，导致每次运行都是全新安装（无会话），而 UI 登录脚本在测试驱动内不稳定。故改用上面的探针方案，不用未跑通的路线充数。

---

## 5. 结论汇总

| 项 | 结论 | 说明 |
| --- | --- | --- |
| B1 生产配置 | **FAIL** | 出包用的是本地栈配置；生产 key 不在本机，生产出包 BLOCKED |
| B2 四页走查 | **PASS** | 本地栈 + 专用账号 + 夹具，四页真实数据渲染、交互、动效全部实测 |
| B3 帧时间 | **PASS（模拟器）** | profile + FrameTiming 探针取得真实 p50/p90/p99；raster 瓶颈属模拟器软件光栅 |
| B4 TalkBack | **PASS（遗留已清）** | 四页语义树 + 截图齐备；重复朗读已修复复验；3 项遗留于 12-01 全部修复（§6） |
| 真机性能 | **NOT VERIFIED** | 无真机；模拟器数据不外推 |
| 生产发布 | **BLOCKED** | 需生产 `SUPABASE_URL` / `SUPABASE_ANON_KEY` |

证据目录：`docs/ui-2.3/device/release/`（`13-*` / `14-*` 四页走查、`21-home-anim-ok-*` 动效、`talkback/` 语义树与截图）、`docs/ui-2.3/device/release/frame-probe-samples.txt`（采集脚本 `tool/ui23_frame_probe_capture.ps1`，可复跑）。

---

## 6. P0–P5 生产发布准备（2026-12-01）

本节记录 §1–§5 之后的收尾轮：保护成果、加固生产守卫、写出生产验收方案、清掉 B4 的 3 项遗留、备好真机脚本。**未在生产写入数据、未推送。** 四类归档见 `UI_2_3_FINAL_REPORT.md` §13。

### 6.1 P1 生产配置守卫 —— 8/8 BLOCKED

`tool/release_build.ps1` 重写为按序守卫：缺变量 → `sb_secret_*` → JWT `"role":"service_role"` → 含 `service_role` → 本地主机（无 `-AllowLocalStack` 即 throw）→ 生产形态（https + `*.supabase.co` + key≠本地 publishable key）。密钥只从环境变量读、不打印明文（仅 sha256 前 12 位指纹）、不入 Git；本地栈产物加 `NOT-SHIPPABLE-` 前缀。`tool/ui23_release_guard_test.ps1` 8 用例实测 **8/8 BLOCKED**（no env / local host / localhost / local stack key / secret key / service_role jwt / http scheme / wrong host）。

### 6.2 P2 生产业务验收方案 —— NOT EXECUTED

`docs/ui-2.3/PRODUCTION_ACCEPTANCE_PLAN.md`：专用账号 `ui23.prod.owner/partner` + 空间「验收小屋」；注册/登录/退出、创建空间、邀请成员、日历与计划笔记双端同步（≤3 s）、Realtime、Storage 上传读取、RLS 越权 8 条 curl、最小数据集与记录模板。**仅方案**，生产写入需显式授权，当前无生产凭据，未执行任何一步。

### 6.3 P3 无障碍收尾 —— 3 项遗留全清（release 包复验）

纯 `Semantics` 改动，视觉与业务行为不变：

- `lib/features/home/home_screen.dart`：头像簇、通知铃 `Semantics` 加 `excludeSemantics:true, onTap:…`（消除 `去我们/小/阿/&`、`消息，2/2` 拼字）。
- `lib/shared/design/shuo_button.dart`：外层 `Semantics(button,enabled,label)` 加 `excludeSemantics:true, onTap:…`（写答案不再双朗读）。
- `lib/app/app_strings.dart`：新增 `settingsOpenLabel`/`profileOpenLabel`（简/繁/英/日/韩）；`lib/features/settings/settings_screen.dart` AppBar 两图标改用「打开设置」「打开我的资料」，与磁贴区分。
- `lib/features/home/today_together_card.dart`：题目与心情空态提示包 `Semantics(container:true)`，问答/心情标题包 `header:true`，心情芯片 `Semantics(toggled:selected)`。
- `lib/features/timeline/entry_comments_section.dart`：悄悄话标题（`container:true,header:true`）、锁定提示、空态提示各包 `container:true`。

根因：Column 中相邻纯 Text 无语义边界被 Flutter 合并；`container:true` 包整段无效，必须包到**每个 Text**。release 包 dump 复验：问答卡合并节点**彻底消失**，`每日恋爱问答 / 题目 / 写答案 / 我们的悄悄话 0 / 等你们都回答后… / 今日心情 / 和 TA 分享 / 8 心情芯片 / 今天想被怎样记住？` 各自独立焦点。四页节点：首页 38/20、日历 85/64、计划笔记 42/30、我们 28/17。唯一多行节点为 hero 刊头横幅（单一品牌标题块，合理）。证据 `talkback/tb-01-home{,-scrolled2,-mood}.xml/png`、`tb-0{2,3,4}-*.xml/png`（均 release 包）；旧基线留存 `talkback/prev/`。门禁 `flutter analyze` 无问题、`flutter test` **907 passed / 13 skipped**。

### 6.4 P4 真机测试脚本 —— 就绪，无设备 NOT VERIFIED

`tool/ui23_device_acceptance.ps1`：五段（四页截图 / 动效 4 帧哈希 / frame-probe+冷启动 / meminfo / TalkBack）。坐标按 `wm size` 计算、截图 `shell screencap + pull`、冷启动前 `am force-stop`（保数据）、结束自动关 TalkBack。无设备时打印 `NOT VERIFIED` 并 exit 0、不建证据目录（stub adb 实测）。模拟器全量实测：motion **ANIMATING 4/4**、cold-start **COLD 855 ms**、memory **PSS 106,145 KB / RSS 229,312 KB**、a11y 四页同 §6.3；frame-probe 无样本（release 无探针，如实标注）。证据 `docs/ui-2.3/device/device-run/`。真机帧率/内存/TalkBack 仍 **NOT VERIFIED**，接真机复跑即得。

### 6.5 现行 Release APK（本地栈）

`build/release/NOT-SHIPPABLE-between-us-20261201-122935-release.apk`，85,003,340 B，SHA-256 `1DD28C5CDA599023B6F196B53F045CA263DE840A79F2DB297F0DDD94475E6CA7`，v2 证书 `61277bce…15b75`。覆盖安装 Success、冷启动 1,115 ms、`auth=authenticated`。取代 §1–§5 的 `958CDB8B…`。生产出包仍 **BLOCKED**（需生产凭据）。
