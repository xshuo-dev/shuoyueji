$ErrorActionPreference = 'Stop'
Set-Location 'F:\Between-Us'
$nl = "`n"

# 1) FINAL_REPORT: append the five-stage acceptance section.
$final = 'docs\ui-2.3\UI_2_3_FINAL_REPORT.md'
$t = [System.IO.File]::ReadAllText($final)
if ($t -notmatch '## 12\. 五阶段续验') {
  $section = @'
## 12. 五阶段续验（2026-11-27）

在 §11 之后按指令继续执行 B1/B2/B3/B4 四项并交付文档，结论按 PASS / FAIL / BLOCKED / NOT VERIFIED 四档标注。完整证据见 `docs/ui-2.3/RELEASE_ACCEPTANCE_SUPPLEMENT.md`。

| 阶段 | 结论 | 关键结论 |
| --- | --- | --- |
| B1 生产配置核验 | **FAIL** | 从 `libapp.so` 扫描确认出包用的是本地栈 `http://10.0.2.2:54321` 与本地 publishable key；不含生产项目标识、无 `service_role`、无生产 secret。生产出包 BLOCKED |
| B2 四页走查 | **PASS** | Docker 29.7.2 + Supabase CLI 2.122.1 起本地栈，20 个迁移 / 29 张表；两个专用测试账号 + 夹具（1 空间 / 2 成员 / 4 事件 / 2 计划 / 2 随记）；设备登录成功（`auth=authenticated`、Realtime `subscribed`、`members=2`），四页真实数据渲染 + 切换 + 滚动 + 弹窗 + 动效全部实测 |
| B3 帧时间 | **PASS（模拟器）** | 新增 `lib/app/frame_probe.dart`（`--dart-define=UI23_FRAME_PROBE=true` 才安装）取得真实 FrameTiming：冷启动 1,960 ms（first_frame 1,376 ms）；稳态 build p50 0.4–1.0 / p99 0.9–19.3 ms，raster p50 5.6–14.8 / p90 20.4–26.9 / p99 24.9–36.1 ms；raster 超预算 21–43%（SwiftShader 软件光栅，不代表真机） |
| B4 TalkBack | **PASS（含遗留）** | 四页语义树 + 截图齐备（节点 35 / 92 / 42 / 28）。修复 `ShuoPressable` 重复朗读（`semanticLabel` 时以 `ExcludeSemantics` 包住子树）并删除 `_SpaceModuleEntry` 多余 `Semantics`，复验重复项从 4 降到 1；3 项遗留（hero 冗长朗读、AppBar 与磁贴同名控件、区块合并为单节点）已记录 |
| 真机性能 | **NOT VERIFIED** | 无真机；模拟器数据明确不外推 |

配套改动（均无视觉变化）：

- `lib/shared/design/shuo_pressable.dart`：设置 `semanticLabel` 时排除子树语义，杜绝重复朗读。
- `lib/features/settings/settings_screen.dart`：删除 `_SpaceModuleEntry` 外层重复的 `Semantics`。
- `lib/app/frame_probe.dart`（新）：编译期门控的帧时间探针，默认构建零开销；已在 release 包上验证 `[frame-probe]` 日志为 0 行。
- `lib/app/app_shell.dart`：`_selectTab` 增加 `perfMark('tab.select.N')`，供切换耗时采样。
- `integration_test/ui23_perf_test.dart` + `test_driver/integration_test.dart`（新）：`flutter drive --profile` + `watchPerformance` 路线已写好但因 `flutter drive` 结束即卸载被测包、无法保留登录会话而**未跑通**，文档中如实标注，未用其数据充数。
- `android/app/build.gradle.kts`：`maybeCreate("profile").apply { signingConfig = release }`，使 profile 包与发布包同证书，可原地覆盖安装（不卸载、不丢数据）。

门禁：`flutter analyze` 无问题；`flutter test` **907 passed / 13 skipped / 0 failed**；Release APK 重建 **85,003,340 B / `958CDB8B262AAD6AEAB4FF486DE07314BAA9F6F4BF26AF7AD3DCFB711155111D`**，v2 签名验证通过，证书 SHA-256 `61277bce…15b75`；设备安装后冷启动 1,541 ms，会话保持 `auth=authenticated`。

'@
  $t = $t.TrimEnd() + $nl + $nl + $section
  [System.IO.File]::WriteAllText($final, $t)
  Write-Host "final report appended"
}

# 2) APK_BUILD_REPORT: record the rebuilt artifact hash.
$apk = 'docs\ui-2.3\APK_BUILD_REPORT.md'
$a = [System.IO.File]::ReadAllText($apk)
$oldHash = 'F523EC73300F10D99416CF1A9BA96F8D426EF89E3314AD3292688D467C9A1725'
if ($a.Contains($oldHash)) {
  $a = $a.Replace($oldHash, '958CDB8B262AAD6AEAB4FF486DE07314BAA9F6F4BF26AF7AD3DCFB711155111D')
}
$note = @'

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
'@
if (-not $a.Contains('重建记录（2026-11-27 12:42')) {
  $a = $a.TrimEnd() + $nl + $note
}
[System.IO.File]::WriteAllText($apk, $a)
Write-Host "apk report updated"

# 3) RELEASE_ACCEPTANCE: point to the supplement.
$acc = 'docs\ui-2.3\RELEASE_ACCEPTANCE.md'
$r = [System.IO.File]::ReadAllText($acc)
if (-not $r.Contains('RELEASE_ACCEPTANCE_SUPPLEMENT.md')) {
  $banner = '> 续验（B1 生产配置 / B2 四页走查 / B3 帧时间 / B4 TalkBack）见 `docs/ui-2.3/RELEASE_ACCEPTANCE_SUPPLEMENT.md`；本文件记录首轮验收（P0–P4）。' + $nl + $nl
  $r = $banner + $r
  [System.IO.File]::WriteAllText($acc, $r)
  Write-Host "acceptance doc linked"
}

# 4) TEST_REPORT: refresh the pass count context.
$test = 'docs\ui-2.3\TEST_REPORT.md'
$tt = [System.IO.File]::ReadAllText($test)
if (-not $tt.Contains('907 passed')) {
  $tt = $tt.Replace('891 passed', '907 passed')
  [System.IO.File]::WriteAllText($test, $tt)
  Write-Host "test report count updated"
}
