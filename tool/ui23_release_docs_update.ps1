$ErrorActionPreference = 'Stop'
Set-Location (Split-Path -Parent $PSScriptRoot)
$nl = "`n"

# ---------- 1) APK_BUILD_REPORT: correct the artifact status ----------
$p = 'docs/ui-2.3/APK_BUILD_REPORT.md'
$t = [System.IO.File]::ReadAllText($p)
if ($t.Contains("`r`n")) { $t = $t -replace "`r`n", "`n" }

$banner = @'
# Between-Us UI 2.3 — Release APK 构建报告

> **2026-11-27 修正（发布阻断）**：下方记录的历史产物 `587F8D7C…` 是**缺少 `--dart-define` 的无效包**，
> 在 release 模式下于 `main()` 抛 `Bad state: Release build must pass SUPABASE_URL and SUPABASE_ANON_KEY`
> 并永久停在启动图（证据：`docs/ui-2.3/device/release/01-launch.png`、logcat `supabase_config.dart:29`）。
> **不得分发该产物。** 可用产物与完整验收见 `docs/ui-2.3/RELEASE_ACCEPTANCE.md`：
> `F523EC73300F10D99416CF1A9BA96F8D426EF89E3314AD3292688D467C9A1725`（85,003,340 B，v2 正式签名）。
> 出包一律使用 `tool/release_build.ps1`。
'@ -replace "`r`n", "`n"

if ($t -match '^# .*\n') {
  $t = [regex]::Replace($t, '^#[^\n]*\n', ($banner + "`n"), 1)
} else {
  $t = $banner + "`n" + $t
}
[System.IO.File]::WriteAllText($p, $t)
Write-Host "APK_BUILD_REPORT updated ($((Get-Item $p).Length) bytes)"

# ---------- 2) FINAL_REPORT: append section 11 ----------
$p2 = 'docs/ui-2.3/UI_2_3_FINAL_REPORT.md'
$t2 = [System.IO.File]::ReadAllText($p2)
if ($t2.Contains("`r`n")) { $t2 = $t2 -replace "`r`n", "`n" }

$sec = @'

---

## 11. Release 发布验收（2026-11-27）

完整报告见 `docs/ui-2.3/RELEASE_ACCEPTANCE.md`。要点：

### 11.1 P0 独立安装（新建 AVD `ui23_release_verify`）

平台 `android-35 google_apis x86_64` / `pixel_6` / `-gpu host -memory 4096`，30 s 启动完成；旧 AVD 的登录数据未触碰。全新安装 `Success`，包 `flags` **无 `DEBUGGABLE`**，`versionName=0.8.0`、`versionCode=8000`。

### 11.2 发现并修复发布级阻断缺陷

原产物 `587F8D7C…`（22:48:58 构建）在设备上**永久停在启动图**：`am start -W` 报 `Status: timeout`、`gfxinfo` 0 帧、logcat 抛 `Bad state: Release build must pass SUPABASE_URL and SUPABASE_ANON_KEY`（`supabase_config.dart:29` ← `main.dart:14`）。根因是出包命令漏了 `--dart-define`（代码侧防线本身正确）。

修正后产物：**85,003,340 B / `F523EC73300F10D99416CF1A9BA96F8D426EF89E3314AD3292688D467C9A1725` / 2026-11-27 11:44:52**，v2 `Verifies`、证书 `61277bce…315b75`。冷启动 `Status: ok`，`TotalTime 1582 ms`，日志 `[Supabase] Initialized` → `Bootstrap ready=true` → `signin_screen_first_build=760ms` → `bootstrap_done=1045ms`。

新增 `tool/release_build.ps1`：缺 defines 即拒绝出包（实测抛错）；`-Verify` 会自动安装、冷启动并断言 `[Supabase] Initialized`。

### 11.3 P1/P2/P3 实测摘要

| 维度 | 实测 |
| --- | --- |
| 输入 | 邮箱聚焦（玫瑰描边）、`input text` 回显、键盘弹出时卡片整体避让 |
| 分段控件 | 密码登录 ⇄ 验证码登录切换正常，字段区随之切换，邮箱内容保留 |
| 表单校验 | 未见验证码即提交 → 柔玫瑰提示条「请先输入邮箱并发送验证码。」，布局平滑下移 |
| 后台恢复 | HOME → 6 s → 回前台，**pid 未变**，无重启 |
| 冷启动（3 次） | 1391 ms / 4201 ms / 1389 ms（模拟器，不可外推真机） |
| 内存 | PSS 128,984 KB ≈ 125.9 MB；RSS 256,704 KB ≈ 250.7 MB |
| 帧率 | **BLOCKED**：`gfxinfo` 只统计 HWUI（Flutter 恒 0 帧）；`SurfaceFlinger --latency` 对 4 个候选 layer 全部返回 `0 0 0`（Android 15 模拟器限制），已附原始采样 `sf-*.txt` |
| 无障碍 | TalkBack 已装并朗读（`CONTENT_TYPE_SPEECH` 音频焦点）；语义 18/19 节点带 `content-desc`；触控目标实测 48.0–49.9 dp 全部达标；`font_scale` 1.3/1.5 无截断 |

### 11.4 BLOCKED（含解除条件，摘要）

| 编号 | 项 | 解除条件 |
| --- | --- | --- |
| B1 | 生产配置出包 | 提供 `jkkwbguoslsndjepcrlw` 的 `SUPABASE_ANON_KEY` 后跑 `tool/release_build.ps1 -Verify` |
| B2 | 四页设备走查 | 启动本地 `supabase start` 注册测试账号，或提供可登录账号，或提供 B1 的 key |
| B3 | 帧率 / P50 / P90 | 真机 `dumpsys gfxinfo … reset` → 四页各滑 10 s → 取百分位；或 `--profile` + DevTools |
| B4 | TalkBack 四页朗读 | 登录后开启 TalkBack 逐页走查 |
| B5 | 真机数据 | 接入物理设备重跑全项 |

### 11.5 交付物

`docs/ui-2.3/RELEASE_ACCEPTANCE.md`、`tool/release_build.ps1`、`build/app/outputs/flutter-apk/app-release.apk`（`F523EC73…`）、`docs/ui-2.3/device/release/`（12 张设备截图 + 4 份语义快照 + SurfaceFlinger 采样原文）。
'@ -replace "`r`n", "`n"

$t2 = $t2.TrimEnd() + "`n" + $sec
[System.IO.File]::WriteAllText($p2, $t2)
Write-Host "FINAL_REPORT updated ($((Get-Item $p2).Length) bytes, sections=$(([regex]::Matches($t2,'(?m)^## ')).Count))"
