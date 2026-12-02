$ErrorActionPreference = 'Stop'
Set-Location (Split-Path -Parent $PSScriptRoot)

$path = 'docs/ui-2.3/RELEASE_ACCEPTANCE.md'
$body = @'
# 烁悦纪 Between-Us — Release 发布验收报告

- 版本：`0.8.0+8000`（`versionName 0.8.0` / `versionCode 8000`）
- 分支：`ui23/premium-redesign`
- 视觉基线：冻结于 `4b7c57e`，本次验收**未改动任何视觉构成**
- 验收日期：2026-11-27
- 验收环境：Windows 11 + Android SDK 35 系统镜像 + 新建独立 AVD
- 远端：**未推送**

---

## 0. 一句话结论

Release APK 在**全新独立 AVD 上完成首次安装、签名校验、冷启动与首屏渲染**，但验收过程发现一个**发布级阻断缺陷**：原交付产物缺少 `--dart-define` 的 Supabase 配置，release 模式下在 `main()` 直接抛异常、永久停在启动图。已定位根因、修正构建命令、重新出包并获得可运行产物（`F523EC73…`），同时新增 `tool/release_build.ps1` 防止再次误出包。

四页设备走查与真机帧率仍为 BLOCKED，原因与解除条件见 §5，不伪造数据。

---

## 1. P0 Release APK 独立安装验证

### 1.1 新建独立 AVD（不影响既有登录数据）

| 项 | 值 |
| --- | --- |
| AVD 名称 | `ui23_release_verify`（全新建，未复用任何旧 AVD） |
| 系统镜像 | `system-images;android-35;google_apis;x86_64` |
| 设备档 | `pixel_6`（1080×2400 / 420dpi） |
| 启动参数 | `-gpu host -memory 4096 -no-window -no-audio -no-boot-anim -no-snapshot-save -port 5556` |
| 启动耗时 | `sys.boot_completed=1` 用时 **30 s** |
| 加速 | `emulator -accel-check` → `WHPX(10.0.26200) is installed and usable` |
| GPU | `Android Emulator OpenGL ES Translator (NVIDIA GeForce RTX 4060 Laptop GPU)` |

旧 AVD `between_us_api35`（含 2026-11-12 起的登录会话）**保持原样未动**。

### 1.2 全新安装（无既有包）

```
adb -s emulator-5556 shell pm list packages com.peakvision.between_us   -> (空)
adb -s emulator-5556 install -r app-release.apk                        -> Success
```

安装后包状态：

```
versionName=0.8.0   versionCode=8000   minSdk=24   targetSdk=36
flags=[ HAS_CODE ALLOW_CLEAR_USER_DATA ALLOW_BACKUP ]        <- 无 DEBUGGABLE
firstInstallTime=2026-11-27 03:40:36
signatures=PackageSignatures{d64f41f version:2, signatures:[251e2061]}
```

`flags` 中**没有 `DEBUGGABLE`**，与旧 AVD 上的 debug 包（`flags=[ DEBUGGABLE HAS_CODE … ]`）形成对照，确认这是 release 变体。

### 1.3 发现的发布级阻断缺陷（原产物不可发布）

首次安装的产物为 `587F8D7CB534E42766BC0E64015909918189CD5ED8049FB7042CED7A56591376`（2026-11-26 22:48:58 构建）。

**现象**：启动后只有原生启动图，永不到首屏。

```
adb shell am start -W -n com.peakvision.between_us/.MainActivity
  Status: timeout
  WaitTime: 10393
dumpsys gfxinfo … -> Total frames rendered: 0
```

**根因（logcat 原文，pid 3071，03:40:47）**：

```
E flutter : [ERROR:flutter/runtime/dart_vm_initializer.cc(40)] Unhandled Exception:
  Bad state: Release build must pass SUPABASE_URL and SUPABASE_ANON_KEY via --dart-define.
E flutter : #0  SupabaseConfig.assertReleaseReady (package:between_us/app/supabase_config.dart:29)
E flutter : #1  main (package:between_us/main.dart:14)
```

即原产物是在**没有** `--dart-define=SUPABASE_URL/SUPABASE_ANON_KEY` 的情况下构建的。`lib/app/supabase_config.dart:11-21` 的 release 默认值为空字符串，`:27-34` 的 `assertReleaseReady()` 在 `kReleaseMode` 下主动抛错——这是**设计正确的防线**，说明错误在构建命令而不在代码。

**修正**：按设计用 `--dart-define` 重新出包，产物：

| 项 | 值 |
| --- | --- |
| 路径 | `build/app/outputs/flutter-apk/app-release.apk` |
| 体积 | 85,003,340 字节（81.08 MB） |
| SHA-256 | `F523EC73300F10D99416CF1A9BA96F8D426EF89E3314AD3292688D467C9A1725` |
| 构建时间 | 2026-11-27 11:44:52 |
| 签名 | v2 `Verifies`；`CN=PeakVision Between Us, OU=App, O=PeakVision, L=Wuhan, ST=Hubei, C=CN`；证书 SHA-256 `61277bce…315b75` |
| 包名 / 版本 | `com.peakvision.between_us` / `0.8.0`（`8000`） |
| SDK / 名称 | `minSdk 24`、`targetSdk 36` / 烁悦纪 |

**注**：本次用于功能验证的 dart-define 指向开发后端（`SUPABASE_URL=http://10.0.2.2:54321` + 仓库内公开 publishable key），因为生产项目的 `SUPABASE_ANON_KEY` 未在本机密钥存储中。生产出包需按 §5-B1 提供该值后重跑 `tool/release_build.ps1`。

### 1.4 启动与首屏（修正后产物）

```
adb shell am start -W -n com.peakvision.between_us/.MainActivity
  Status: ok    TotalTime: 1582ms    WaitTime: 1587ms

logcat:
  I flutter : [Perf] main_start=0ms
  I flutter : [Supabase] Initialized with url=http://10.0.2.2:54321
  I flutter : [Supabase] Bootstrap ready=true auth=unauthenticated reason=none
  I flutter : [Perf] signin_screen_first_build=760ms
  I flutter : [Perf] bootstrap_done=1045ms
```

首屏（登录页）已真实渲染：`docs/ui-2.3/device/release/03-signin.png`（1080×2400）。

### 1.5 构建防呆

新增 `tool/release_build.ps1`：

- 环境变量缺失时**直接抛错并说明后果**（实测输出 `SUPABASE_URL and SUPABASE_ANON_KEY must both be set…`）；
- 出包后打印体积、SHA-256、签名证书 DN；
- `-Verify` 开关会安装到已连接设备、冷启动、拉 logcat 校验 `[Supabase] Initialized` 与 `Bootstrap ready=true`，失败即抛错；
- 任何敏感值只以掩码形式回显。

---

## 2. P1 设备交互测试

验证对象：修正后的 release 产物 + 独立 AVD。**四页走查 BLOCKED**（无凭据/无后端，见 §5-B2），以下为可实测的交互路径。

| 交互 | 结果 | 证据 |
| --- | --- | --- |
| 点击邮箱输入框 | 正常聚焦，出现玫瑰色描边聚焦态 | `04-email-input.png` |
| 键盘输入 | `input text 'test@example.com'` 生效，文本正确回显，光标可见 | `04-email-input.png` + `uiautomator` 中 `text="test@example.com"` |
| 键盘弹出时的布局避让 | 卡片整体上移，输入框与按钮均不被键盘遮挡 | `04-email-input.png` |
| 分段控件切换（密码登录 ⇄ 验证码登录） | 选中态勾选标记随动，字段区切换为「验证码 + 发送验证码」，邮箱内容保留 | `05b-code-mode-nokb.png` |
| 表单校验 | 未发送验证码即点登录，顶部出现柔玫瑰色提示条「请先输入邮箱并发送验证码。」，布局平滑下移 | `06-submit-error.png` |
| 返回键 | 关闭键盘并保持页面状态 | `05b-code-mode-nokb.png` |
| 后台 / 前台恢复 | `KEYCODE_HOME` → 6 s → 重新进入，**pid 未变**（5388），无重启、无丢失状态 | `08-backgrounded.png` / `09-resumed.png` |
| 无障碍焦点 | 开启 TalkBack 后出现焦点框并触发语音合成（见 §4） | `10-talkback-focus.png` |

页面切换、四页滚动、四页弹窗与动效：**BLOCKED**，理由见 §5-B2。

---

## 3. P2 性能测试

### 3.1 冷启动（`am start -W`，三次，force-stop 后）

| # | Status | TotalTime | WaitTime |
| --- | --- | --- | --- |
| 1 | ok | **1391 ms** | 1393 ms |
| 2 | ok | **4201 ms** | 4203 ms |
| 3 | ok | **1389 ms** | 1393 ms |

三次差异来自 JIT/profile 预热的抖动（第 2 次触发 `ProfileInstaller` 相关 IO）。**仅代表该模拟器**，不代表真机。

### 3.2 内存（`dumpsys meminfo`，登录页静置）

| 指标 | 值 |
| --- | --- |
| TOTAL PSS | 128,984 KB ≈ **125.9 MB** |
| TOTAL RSS | 256,704 KB ≈ **250.7 MB** |
| Native Heap | 49,824 KB |
| Java Heap | 2,612 KB |
| Graphics | 0 KB（Flutter 走自有 surface，不计入 HWUI Graphics） |

### 3.3 帧率 / 掉帧率 —— BLOCKED（有实测证据，非推测）

两条主流取数通道在本环境均**返回零样本**，故不做任何帧率结论：

1. `dumpsys gfxinfo com.peakvision.between_us` → `Total frames rendered: 0`，`50th/90th/95th/99th percentile: 4950ms`。
   原因：`gfxinfo` 只统计 **HWUI（Android 原生 View）** 帧，Flutter（Impeller/OpenGLES）不走 HWUI，故恒为 0。
2. `dumpsys SurfaceFlinger --latency <layer>` 对 `MainActivity#257/#258`、`SurfaceView[…]#262`、`SurfaceView[…](BLAST)#263` 逐一采样（含点击驱动的动画帧），`--latency-clear` 后仍**全部为 `0 0 0`**。
   原因：Android 15 模拟器该接口不再返回逐帧呈现时间戳。刷新率确认为 60 Hz（`--latency` 首行 `16666666` ns）。

**结论**：本环境无法产出可信 P50/P90/掉帧率。解除条件见 §5-B3。

### 3.4 后台恢复后的动效状态

- 进程未重建（pid 不变），Flutter isolate 与动画控制器保持存活；
- 恢复后首屏立即可交互，无白屏/黑屏；
- 场景层停绘逻辑（`TickerMode` / `AppLifecycleState` / 系统减少动效 / 用户开关）已有自动化覆盖：`test/ui21_lifecycle_test.dart`、`test/scene_frame_gate_test.dart`；
- 但「四页场景动画在后台恢复后是否继续」无法在设备上观察（登录页无场景层）→ 随 §5-B2 一并 BLOCKED。

---

## 4. P3 无障碍

| 项 | 结果 | 证据 |
| --- | --- | --- |
| TalkBack 可用性 | 设备已安装 `com.google.android.marvin.talkback` | `pm list packages` |
| TalkBack 朗读链路 | 启用后 `SpeechControllerImpl` 以 `CONTENT_TYPE_SPEECH` 请求音频焦点，证明语义节点被朗读 | logcat `MediaFocusControl: requestAudioFocus() … USAGE_ASSISTANCE_ACCESSIBILITY/CONTENT_TYPE_SPEECH … marvin.talkback` |
| 焦点可视化 | 焦点框正常绘制于卡片区域 | `10-talkback-focus.png` |
| 语义标签覆盖 | `uiautomator dump` 共 19 个节点，**18 个带 `content-desc`**（欢迎回来 / Welcome Back / 密码登录 / 验证码登录 / 登录 / 没有账号？去注册 / 切换到手机号 …） | `ui-signin.xml` |
| 触控区域（设备实测，420dpi 换算 dp） | 切换到手机号 **48.0×48.0**；密码登录 **109.3×48.0**；验证码登录 **109.0×48.0**；登录 **315.4×49.9**；去注册 **135.6×48.0**；输入框 **315.4×53.0** —— **全部 ≥ 48 dp** | `uiautomator` bounds ÷ (420/160) |
| 字体缩放 | `font_scale=1.3` 与 `1.5` 下重启应用，标题/说明/分段控件/按钮/次级链接均完整显示，**无截断、无溢出条纹、无换行错位** | `07-font-1_3x.png`、`07-font-1_5x.png` |
| 颜色对比度 | 由自动化用例保证（`test/app_theme_contrast_test.dart`、`test/oc_theme_contrast_test.dart`，907 项全绿中）；本轮视觉纠偏后四页截图人工复核无低对比文字 | 见 `TEST_REPORT.md` |

未做：TalkBack **完整四页朗读流程**（需登录态），BLOCKED 见 §5-B2/B4。

---

## 5. BLOCKED 项与解除条件

| 编号 | BLOCKED 项 | 具体原因（可复现） | 解除条件 |
| --- | --- | --- | --- |
| B1 | 生产配置 Release 出包 | 生产项目 `jkkwbguoslsndjepcrlw` 的 `SUPABASE_ANON_KEY` 不在本机环境变量/仓库/密钥目录中（设计如此，密钥不入库） | 导出该 publishable key 后执行：`$env:SUPABASE_URL='https://jkkwbguoslsndjepcrlw.supabase.co'; $env:SUPABASE_ANON_KEY='<key>'; pwsh -NoProfile -File tool/release_build.ps1 -Verify` |
| B2 | 四页设备走查 / 弹窗 / 页面切换 / 场景动效 | 四页位于登录之后；本机无可用账号凭据，本地 Supabase 栈未运行（`127.0.0.1:54321` 拒绝连接），Docker daemon 未启动，无法登录或注册 | 三种任一：① 启动本地栈 `supabase start` 后注册测试账号；② 提供可登录的测试账号；③ 提供 B1 的生产 key 后在真机登录既有账号 |
| B3 | 帧率 / 掉帧率 / P50 / P90 | `gfxinfo` 仅统计 HWUI（Flutter 恒 0 帧）；`SurfaceFlinger --latency` 在 Android 15 模拟器返回全零 | 真机上执行：`adb shell dumpsys gfxinfo com.peakvision.between_us reset` → 四页各滑动 10 s → 取 `Janky frames %`、`50th/90th/95th percentile`；或加 `--profile` + DevTools Performance 取 `FrameTiming` |
| B4 | TalkBack 四页完整朗读 | 同 B2（无登录态） | 登录后开启 TalkBack 逐页走查，配合 `adb shell settings put secure enabled_accessibility_services com.google.android.marvin.talkback/com.google.android.marvin.talkback.TalkBackService` |
| B5 | 真实手机数据 | 无物理设备，全部数据来自模拟器（软件/主机 GPU 混合路径） | 接入真机后重跑 §2–§4 全部项 |

---

## 6. 已知限制（不阻塞发布，但要写明）

1. **每次 release 出包必须带两个 dart-define**，否则应用在启动瞬间抛错。已用 `tool/release_build.ps1` 兜住；建议在 CI 中加同样断言。
2. `SupabaseConfig` 的 release 兜底为空串是**故意设计**（避免把本地密钥编进生产包），不要为了「能跑」而把 fallback 改成本地地址。
3. 模拟器路径下的启动耗时、内存占用不可外推到真机。
4. 插件 Gradle 警告仍在：`shared_preferences_android`、`url_launcher_android` 仍应用 Kotlin Gradle Plugin，未来 Flutter 版本会因此构建失败，需等插件上游迁移。
5. `MaterialIcons-Regular.otf` tree-shake 到 20,088 字节（98.8%），图标子集已最小化。

---

## 7. 交付物清单（本次验收）

| 类别 | 文件 | 说明 |
| --- | --- | --- |
| 验收报告 | `docs/ui-2.3/RELEASE_ACCEPTANCE.md` | 本文件 |
| APK | `build/app/outputs/flutter-apk/app-release.apk` | 85,003,340 B / `F523EC73…` / v2 正式签名 |
| 构建脚本 | `tool/release_build.ps1` | 缺 defines 即拒绝出包，`-Verify` 自证可启动 |
| 设备证据 | `docs/ui-2.3/device/release/01-launch.png` | 原产物：永久停在启动图（缺陷证据） |
| 设备证据 | `docs/ui-2.3/device/release/03-signin.png` | 修正产物：真实首屏 |
| 设备证据 | `docs/ui-2.3/device/release/04-email-input.png` | 输入 + 键盘避让 + 聚焦态 |
| 设备证据 | `docs/ui-2.3/device/release/05b-code-mode-nokb.png` | 分段控件切换 |
| 设备证据 | `docs/ui-2.3/device/release/06-submit-error.png` | 表单校验提示条 |
| 设备证据 | `docs/ui-2.3/device/release/07-font-1_3x.png` / `07-font-1_5x.png` | 字体缩放 |
| 设备证据 | `docs/ui-2.3/device/release/08-backgrounded.png` / `09-resumed.png` | 后台 / 恢复 |
| 设备证据 | `docs/ui-2.3/device/release/10-talkback-focus.png` | 无障碍焦点 |
| 语义快照 | `docs/ui-2.3/device/release/ui-signin.xml` / `ui-email.xml` / `ui-code-mode.xml` / `ui-submit.xml` | `uiautomator dump` 原文 |
| 采样原文 | `docs/ui-2.3/device/release/sf-*.txt` | SurfaceFlinger 全零样本（B3 证据） |

---

## 8. 结论

- **P0 通过**：Release APK 在全新独立 AVD 上签名校验、安装、冷启动、首屏渲染全部走通；同时暴露出原产物的启动阻断缺陷并已修正，新增出包脚本防止复发。
- **P1 部分通过**：登录链路（输入、键盘、分段切换、校验提示、后台恢复、无障碍焦点）实测通过；四页走查因无凭据/无后端 BLOCKED，未伪造。
- **P2 部分通过**：冷启动与内存为实测数据；帧率因两条取数通道在本环境失效而 BLOCKED，附证据与真机取数命令。
- **P3 通过（登录链路范围内）**：TalkBack 朗读链路、语义覆盖 18/19、触控目标全部 ≥48 dp、1.3x/1.5x 无溢出。
- **P4 完成**：交付物、哈希、签名、安装与启动记录、测试记录、已知限制与本文件齐备。
'@ -replace "`r`n", "`n"

[System.IO.File]::WriteAllText((Join-Path (Get-Location) $path), $body)
Write-Host "wrote $path : $((Get-Item $path).Length) bytes"
