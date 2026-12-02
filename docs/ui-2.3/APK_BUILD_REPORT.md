# Between-Us UI 2.3 — Release APK 构建报告

> **2026-11-27 修正（发布阻断）**：下方记录的历史产物 `587F8D7C…` 是**缺少 `--dart-define` 的无效包**，
> 在 release 模式下于 `main()` 抛 `Bad state: Release build must pass SUPABASE_URL and SUPABASE_ANON_KEY`
> 并永久停在启动图（证据：`docs/ui-2.3/device/release/01-launch.png`、logcat `supabase_config.dart:29`）。
> **不得分发该产物。** 可用产物与完整验收见 `docs/ui-2.3/RELEASE_ACCEPTANCE.md` 与 `RELEASE_ACCEPTANCE_SUPPLEMENT.md`：
> 现行 `1DD28C5CDA599023B6F196B53F045CA263DE840A79F2DB297F0DDD94475E6CA7`（85,003,340 B，v2 正式签名，2026-12-01 P3 收尾重建，本地栈故 `NOT-SHIPPABLE-` 前缀）；
> 上一版 `958CDB8B262AAD6AEAB4FF486DE07314BAA9F6F4BF26AF7AD3DCFB711155111D` 已被取代。
> 出包一律使用 `tool/release_build.ps1`（含 8 项生产配置守卫）。

> 环境：Windows 11 / Flutter 3.47.3 / Android SDK build-tools 37.0.0
> 命令（现行）：`pwsh -NoProfile -File tool/release_build.ps1 -Verify`（自动带 `--dart-define=SUPABASE_URL/SUPABASE_ANON_KEY`、打印哈希与签名、缺值即拒绝出包）

---

## 1. 构建结果

```
Running Gradle task 'assembleRelease'...   44.9s
√ Built build\app\outputs\flutter-apk\app-release.apk (81.0MB)
```

| 项 | 值 |
| --- | --- |
| 产物 | `build/app/outputs/flutter-apk/app-release.apk` |
| 体积 | **85,003,340 字节（81.08 MB）** |
| SHA-256 | `587F8D7CB534E42766BC0E64015909918189CD5ED8049FB7042CED7A56591376` |
| 构建时间 | 2026-11-26 22:48:58 |
| 构建耗时 | 约 45s（增量，Gradle 缓存命中；最终代码重建） |

本报告数字对应**最终代码**（含 `ShuoAccents`、`JournalPageHeading.titleFontSize`、问候语不换行空格、`PageAtmosphere` 视口修复）。

---

## 2. 签名验证（真实 Release 签名，非 Debug）

```
$ apksigner verify --print-certs app-release.apk
V2 Signer: certificate DN: CN=PeakVision Between Us, OU=App, O=PeakVision, L=Wuhan, ST=Hubei, C=CN
V2 Signer: certificate SHA-256 digest: 61277bce57e38eb049dc525d5ea2b62247099279070ec27ceacb949c0f315b75
V2 Signer: certificate SHA-1 digest:   37c242bba6e9628eee5bed8edf16e03039f3e3b2

$ apksigner verify --verbose app-release.apk
Verifies
Verified using v2 scheme (APK Signature Scheme v2): true
Verified using v3 scheme (APK Signature Scheme v3): false
```

| 项 | 值 |
| --- | --- |
| 签名方式 | v2（APK Signature Scheme v2） |
| 证书主题 | `CN=PeakVision Between Us, OU=App, O=PeakVision, L=Wuhan, ST=Hubei, C=CN` |
| 证书 SHA-256 | `61277bce57e38eb049dc525d5ea2b62247099279070ec27ceacb949c0f315b75` |
| 证书 SHA-1 | `37c242bba6e9628eee5bed8edf16e03039f3e3b2` |
| 密钥库 | `F:/between-us-keystore/between-us-release.jks`（原样复用，未改动） |
| alias | `between-us-release` |
| v3 scheme | false（与 UI 2.2.1 一致，未改变签名策略） |

`android/app/build.gradle` 的签名选择逻辑（:50）：

```groovy
signingConfig = keystorePropertiesFile.exists()
    ? signingConfigs.getByName("release")
    : signingConfigs.getByName("debug")   // 仅在密钥缺失时降级
```

**本次 `key.properties` 存在且密钥库可用，因此走的是 release 分支** —— 上面的证书 DN 是独立签发的 `PeakVision` 证书，不是 Android debug 的 `CN=Android Debug`，可据此确认产物不是 Debug 包。

---

## 3. 包信息

```
$ aapt2 dump badging app-release.apk
package: name='com.peakvision.between_us' versionCode='8000' versionName='0.8.0'
         compileSdkVersion='36' compileSdkVersionCodename='16'
minSdkVersion:'24'
targetSdkVersion:'36'
application-label:'烁悦纪'
```

| 项 | 值 |
| --- | --- |
| applicationId | `com.peakvision.between_us` |
| versionName | `0.8.0` |
| versionCode | `8000` |
| minSdkVersion | 24（Android 7.0） |
| targetSdkVersion | 36 |
| compileSdkVersion | 36 |
| 应用名 | 烁悦纪 |

`pubspec.yaml` 的 `version: 0.8.0+8000` 与 badging 完全一致。

---

## 4. 资产与生产文件保护

| 项 | 状态 |
| --- | --- |
| UI 2.2.1 既有 APK | 未覆盖、未删除（`dist/releases/` 与 `releases/` 下的历史产物原样保留） |
| 签名密钥库与 `key.properties` | 未读取内容、未修改、未提交 |
| 生产发布资产 | 仅写入 `build/app/outputs/flutter-apk/`（构建输出目录） |
| 版本号 | 沿用 `0.8.0+8000`，未擅自升版（升版属发布决策） |

**本次没有把 Debug APK 当作 Release 交付。** `build/app/outputs/flutter-apk/` 下同时存在 debug/profile 产物，已在本报告中明确区分：

| 产物 | 体积 | 用途 |
| --- | --- | --- |
| `app-release.apk` | 81.02 MB | **交付物**（v2 签名） |
| `app-profile.apk` | 52.5 MB | 性能剖析用，非交付 |
| `app-debug.apk` | 199.1 MB | 调试用，非交付 |

---

## 5. 构建警告（记录，不在本轮处理）

```
WARNING: Your app uses the following plugins that apply Kotlin Gradle Plugin (KGP):
shared_preferences_android, url_launcher_android
Future versions of Flutter will fail to build if your app uses plugins that apply KGP.
```

- 属插件上游未迁移 Built-in Kotlin，非本项目代码问题。
- 另有三条 Java 关于 `--enable-native-access` 的提示，来自 Gradle 自身的 native-platform 库，与本项目无关。
- `MaterialIcons-Regular.otf` 被 tree-shake：1,645,184 → 19,936 字节（98.8%）。

---

## 6. 安装验证：BLOCKED

`adb install -r app-release.apk` 在唯一可用的 AVD 上失败：

```
INSTALL_FAILED_UPDATE_INCOMPATIBLE: Existing package com.peakvision.between_us
signatures do not match newer version
```

原因：AVD 上残留的是另一套签名的旧包。卸载旧包会丢失登录会话，而 Supabase 邮箱 OTP 无可用凭据，登录态无法复原；同时该 AVD 常驻约 5 GB 内存会让宿主机 `pwsh` 抛 `System.OutOfMemoryException`（已 `adb emu kill`）。

因此**「已安装可启动」这一项没有证据**，不做声明。可确认的只有：Gradle `assembleRelease` 成功、APK 结构可被 `apksigner` / `aapt2` 正确解析、签名链完整。

---

## 7. 复现

```powershell
cd F:\Between-Us
D:\flutter\flutter\bin\flutter.bat build apk --release --no-version-check

$apk = 'build\app\outputs\flutter-apk\app-release.apk'
(Get-Item $apk).Length
(Get-FileHash $apk -Algorithm SHA256).Hash

& "$env:LOCALAPPDATA\Android\Sdk\build-tools\37.0.0\apksigner.bat" verify --print-certs $apk
& "$env:LOCALAPPDATA\Android\Sdk\build-tools\37.0.0\aapt2.exe" dump badging $apk
```

### 重建记录（2026-11-27 12:42，五阶段续验后）

| 项 | 值 |
| --- | --- |
| 产物 | `build/release/between-us-20261127-124217-release.apk` |
| 体积 | 85,003,340 B（81.1 MB） |
| SHA-256 | `958CDB8B262AAD6AEAB4FF486DE07314BAA9F6F4BF26AF7AD3DCFB711155111D` |
| 证书 | `CN=PeakVision Between Us, OU=App, O=PeakVision, L=Wuhan, ST=Hubei, C=CN` / `61277bce57e38eb049dc525d5ea2b62247099279070ec27ceacb949c0f315b75` |
| 覆盖改动 | `ShuoPressable` 语义修复、`_SpaceModuleEntry` 语义去重、`frame_probe`（release 下 0 行输出）、`_selectTab` 计时标记、profile 签名配置 |
| 设备复验 | 覆盖安装 `Success`；冷启动 1,541 ms；`auth=authenticated`（会话保持）；`[frame-probe]` 0 行 |

配置仍为本地栈（`http://10.0.2.2:54321` + 本地 publishable key），生产配置出包见 `RELEASE_ACCEPTANCE_SUPPLEMENT.md` §1：**BLOCKED**。

### 重建记录（2026-12-01 12:29，P0–P5 生产发布准备后）

| 项 | 值 |
| --- | --- |
| 产物 | `build/release/NOT-SHIPPABLE-between-us-20261201-122935-release.apk` |
| 体积 | 85,003,340 B（81.1 MB） |
| SHA-256 | `1DD28C5CDA599023B6F196B53F045CA263DE840A79F2DB297F0DDD94475E6CA7` |
| 证书 | `CN=PeakVision Between Us, OU=App, O=PeakVision, L=Wuhan, ST=Hubei, C=CN` / `61277bce57e38eb049dc525d5ea2b62247099279070ec27ceacb949c0f315b75` |
| 覆盖改动 | P3 无障碍收尾（头像簇/通知铃/写答案 `excludeSemantics`、AppBar「打开设置/打开我的资料」独立串、问答区与悄悄话各 Text `Semantics(container:true)` 拆分、心情芯片 `toggled`）；`release_build.ps1` 8 项生产守卫 |
| 设备复验 | 覆盖安装 `Success`；冷启动 1,115 ms；`auth=authenticated`；TalkBack 四页合并节点消失（首页 38/20、日历 85/64、计划 42/30、我们 28/17） |
| 守卫 | `tool/ui23_release_guard_test.ps1` 8/8 BLOCKED；本地栈故 `NOT-SHIPPABLE-` 前缀 |

配置仍为本地栈，生产出包 **BLOCKED**（需生产 `SUPABASE_URL` / `SUPABASE_ANON_KEY`）；生产业务验收方案见 `PRODUCTION_ACCEPTANCE_PLAN.md`（NOT EXECUTED）。四类归档见 `UI_2_3_FINAL_REPORT.md` §13。