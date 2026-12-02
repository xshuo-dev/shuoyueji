$ErrorActionPreference = 'Stop'
Set-Location (Split-Path -Parent $PSScriptRoot)
$path = 'docs/ui-2.3/UI_2_3_FINAL_REPORT.md'
$text = [System.IO.File]::ReadAllText($path)
$nl = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }

$section = @'

---

## 10. 最终验收（2026-11-27）

### 10.1 视觉基线冻结

自 `4b7c57e` 起冻结四页视觉构成，验收期间**未再改动任何页面结构、照片底板、玻璃卡面与页面分组**，也未回退 `ec01495` 的动效硬化。本轮只做了只读核对、设备侧只读检查、文档更新与一次 `docs` 提交。

### 10.2 测试审计

| 指标 | 值 |
| --- | --- |
| 测试文件 | 80 个（`test/**/*_test.dart`） |
| 通过 | **907** |
| 跳过 | **13** |
| 失败 | **0** |
| 静态分析 | `flutter analyze --no-version-check` → No issues found! |

**13 项跳过的具体原因（逐条核对，非「未知跳过」）**

| 数量 | 位置 | 原因 | 是否已单独验证 |
| --- | --- | --- | --- |
| 12 | `test/ui23_capture_screenshots_test.dart:58 / :64 / :69` | `skip: !enabled`，`enabled = Platform.environment['UI23_CAPTURE'] == '1'`。默认 `flutter test` 不截图，故跳过 4 页 × 3 组 = 12 项 | **已单独验证**：`$env:UI23_CAPTURE='1'` 时该文件 `+12 All tests passed!`，产出 28 张 PNG |
| 1 | `test/data_export_test.dart:606` | `markTestSkipped('EXPORT_SAMPLE_DIR not set')`，需要一个目录来写出「可离线恢复的样本导出包」 | 未执行（需显式指定 `EXPORT_SAMPLE_DIR`）；同文件其余导出用例通过 |

**关键业务流程覆盖映射**

| 业务流程 | 代表测试文件 |
| --- | --- |
| 登录 / 注册 / 找回 | `invite_flow_test`、`recovery_email_delivery_test`、`recovery_email_sql_test`、`display_name_test` |
| 情侣空间创建 / 邀请 / 退出 | `couple_space_guard_test`、`invite_flow_test`、`exit_space_test` |
| 日历（新建 / 筛选 / 重复规则 / 农历） | `calendar_screen_test`（38 项）、`oc_calendar_screen_test`、`calendar_entry_data_test`、`china_calendar_test`、`china_day_label_test` |
| 计划 / 随记写入与幂等 | `plans_notes_write_test`、`plans_notes_idempotency_test`、`plans_notes_local_first_test`、`note_record_test`、`write_outbox_test` |
| 评论与实时同步 | `entry_comment_test`、`entry_comments_section_test`、`daily_qa_comments_test`、`sync_health_test` |
| 首页（封面 / 天数 / 纪念日 / 今日彼此） | `widget_test`（154 项）、`home_cover_test`、`home_cover_album_hero_test`、`home_anniversary_test`、`home_perf_state_test`、`today_together_test`、`light_interactions_test` |
| 计划笔记页（模式切换 / 48dp / 滚动保位） | `timeline_screen_test`、`oc_timeline_screen_test`、`composer_draft_store_test` |
| 回忆 / 搜索 / 导出 | `memories_test`、`memory_search_test`、`data_export_test`、`secure_export_screen_test`、`on_this_day_test` |
| 通知与偏好同步 | `app_notification_test`、`notifications_screen_test`、`notification_preferences_sync_test` |
| 主题 / 对比度 / 国际化 | `app_theme_contrast_test`、`oc_theme_contrast_test`、`scene_chrome_test`、`widget_test` 内的语言切换用例 |
| 动效与场景 | `scene_frame_gate_test`（7 项）、`romantic_scene_test`、`petal_drift_test`、`ui21_lifecycle_test`、`scene_goldens_test`、`ambient_goldens_test` 等 6 组 golden |
| 生命周期 / 后台停绘 | `ui21_lifecycle_test`、`ui22_quality_test` |

### 10.3 截图完整性

| 项 | 结果 |
| --- | --- |
| 数量 | **28 张**（4 页 × 7 变体），`docs/ui-2.3/screenshots/` |
| 尺寸 | 824×1813（默认/字号/暗色/动效关闭）、720×1585（360dp） |
| 字节 | 510 KB – 1546 KB，**无 0 字节文件** |
| 唯一性 | 28 个 SHA-256 前缀**互不相同**（不是同一张图复制的） |
| 来源 | `RepaintBoundary.toImage()` 走本机 Flutter 引擎光栅化，`UI23_CAPTURE=1` 时 `+12 All tests passed!` 现采 |

### 10.4 真实设备验证（模拟器）

**签名冲突根因（实证，不是推测）**

| 对象 | 证书 DN | 证书 SHA-256 |
| --- | --- | --- |
| AVD 上已安装的 `base.apk`（`adb pull` 后 `apksigner --print-certs`） | `C=US, O=Android, CN=Android Debug` | `f444eb93fb0f038bcb3a31970a571b496d329a5d1068a2ed98b2b31750f27eea` |
| 本机 debug keystore（`~/.android/debug.keystore`） | `C=US, O=Android, CN=Android Debug` | `F4:44:EB:93:…:7E:EA`（同上） |
| Release APK | `CN=PeakVision Between Us, OU=App, O=PeakVision, L=Wuhan, ST=Hubei, C=CN` | `61277bce57e38eb049dc525d5ea2b62247099279070ec27ceacb949c0f315b75` |

结论：旧包是 `flutter run` 的 **debug 签名**，Release APK 是**正式签名**，两者不同 → `INSTALL_FAILED_UPDATE_INCOMPATIBLE`。

**数据保留方案（已执行，未丢数据）**

1. 先 `adb pull` 旧 `base.apk` 到 `.backup/avd/installed-base-20261126.apk`（208,750,809 B，SHA-256 `37C50E39…B55A4`）作为回滚副本；
2. `flutter build apk --debug`（同包名 `com.peakvision.between_us`，debug key 一致）；
3. `adb install -r app-debug.apk` → `Success`，**未卸载、未 `pm clear`**；
4. 复核 `dumpsys package`：`firstInstallTime=2026-11-12 13:10:04` **保持不变**（仅 `lastUpdateTime` 前移），证明是原地升级而非重装。

**设备实测数据（仅作模拟器参考，不作产品结论）**

| 项 | 实测 | 说明 |
| --- | --- | --- |
| 冷启动 `am start -W` | `TotalTime: 9046 ms` | `between_us_api35` + `-gpu swiftshader_indirect`（纯软件渲染）+ 3 GB + 无网络 |
| `dumpsys gfxinfo` | `Total frames rendered: 1`，`150 ms` | 采样帧数不足以形成任何帧率结论，不作性能判断 |
| 渲染结果 | `docs/ui-2.3/device/01-auth-light.png`（1080×2400，实测） | 应用在设备上真实启动并渲染登录页 |

**会话状态说明（如实记录）**

12 小时后重新启动应用，界面回到登录页：Supabase access token 已过期，且模拟器无网络（`3G`、`Network stats: not connected`）无法静默刷新。**不是数据被清除** —— `firstInstallTime` 未变、`ALLOW_CLEAR_USER_DATA` 未被使用、未执行 `pm clear`。恢复登录需要邮箱验证码或密码，属凭据不可得。

**模拟器稳定性**：多次在交互过程中 `error: closed` → `adb.exe: device offline`，进程随后消失（软件渲染 + 内存压力）。因此「四页交互式走查」「滚动帧率」只能标记 BLOCKED。

### 10.5 Release APK（最终产物）

| 项 | 值 |
| --- | --- |
| 路径 | `build/app/outputs/flutter-apk/app-release.apk` |
| 体积 | **85,003,340 字节（81.08 MB）** |
| SHA-256 | `587F8D7CB534E42766BC0E64015909918189CD5ED8049FB7042CED7A56591376` |
| 构建时间 | 2026-11-26 22:48:58 |
| 包名 / 版本 | `com.peakvision.between_us` / `0.8.0`（`versionCode 8000`） |
| SDK | `minSdk 24`，`targetSdk 36` |
| 应用名 | 烁悦纪 |
| 签名 | v2 `Verifies`（v1 false / v3 false / v3.1 false / v3.2 false / v4 false），证书 SHA-256 `61277bce…315b75` |
| 与源码一致性 | 源码最后一次改动 `timeline_screen.dart` 22:44:57 < APK 22:48:58；其后仅改文档，APK 与已提交代码一致 |
| 安装验证 | **BLOCKED**（签名与旧 debug 包不一致；见 10.4 的保留数据方案） |

### 10.6 Git 状态

| 项 | 值 |
| --- | --- |
| 分支 | `ui23/premium-redesign` |
| 提交链（线性） | `0f2f4f9`（基线）→ `c638885` → `f608e3f` → `ec01495` → `36d2917` → `1641b89` → `4b7c57e` → `fb21fc9` |
| 父子关系逐条核对 | `ec01495^=f608e3f`、`4b7c57e^=1641b89`、`fb21fc9^=4b7c57e` |
| 已跟踪文件改动 | **0**（`git status --short --untracked-files=no` 为空） |
| 远端 | `origin` 存在（`github.com/PeakVision0814/between_us`），**未推送** |
| 未跟踪 | 均为本地草稿/参考（`.backup/`、`design-reference/`、`reports/`、一次性 `tool/*.py` 等），未纳入提交 |

### 10.7 未完成项（明确清单）

| 项 | 原因 | 影响 |
| --- | --- | --- |
| `data_export_test` 的样本导出验证 | 需显式 `EXPORT_SAMPLE_DIR` | 1 项跳过，导出主流程其余用例通过 |
| 四页设备端交互式走查 | 模拟器软件渲染下持续 offline 崩溃 | 见 10.8 |
| TalkBack 真机朗读走查 | 无稳定设备 | 语义标签已补（`Semantics` + `semanticLabel`），未做朗读验证 |
| 真机帧率 / 内存曲线 | 无真机 | 见 10.8 |
| 二级页面（auth / longterm / memories / notifications / profile）的圆角字面量 | 超出四页范围 | 不影响四页一致性 |
| `AppTheme` 33 个 history 常量 | `ShuoTokens` 尚无对应语义 | 保留并注明，未强行合并 |

### 10.8 BLOCKED 项目与解除条件

| BLOCKED 项 | 阻塞原因（可复现） | 解除条件 |
| --- | --- | --- |
| Release APK 在 AVD 上安装 | `INSTALL_FAILED_UPDATE_INCOMPATIBLE`：旧包 debug 签名（`f444eb93…`）≠ Release 签名（`61277bce…`） | 二选一：① 用 `flutter build apk --debug` + `adb install -r`（已验证可原地升级且保留数据）；② 在一台未安装过 debug 包的干净设备/新 AVD 上安装 Release APK |
| 四页设备截图与交互走查 | 模拟器（`swiftshader_indirect`）在连续 `screencap`/`input` 后 `device offline` 并退出 | 换 `-gpu host` 的可用 GPU 环境，或用真机；命令：`emulator -avd <AVD> -gpu host -memory 4096` |
| 真机性能数据（帧率 / 首帧 / 内存） | 无物理设备；模拟器 `dumpsys gfxinfo` 仅采样到 1 帧（150 ms） | 接入真机后执行：`adb shell dumpsys gfxinfo com.peakvision.between_us reset` → 滑动四页 → `adb shell dumpsys gfxinfo com.peakvision.between_us` 取 P50/P90/掉帧率；`am start -W` 取冷启动 |
| 设备侧登录态恢复 | access token 过期 + 模拟器离线，无法静默刷新；OTP 需邮箱凭据 | 恢复网络（`adb shell svc wifi enable` 或宿主机可联网）后用现有账号重新登录，或提供测试账号 |
| TalkBack 全流程 | 同上（无稳定设备） | 真机执行 `adb shell settings put secure enabled_accessibility_services com.google.android.marvin.talkback/...` 后逐页走查 |

### 10.9 验收结论

- 视觉：四页构成与原版一致，质感经 token / 组件 / 动效统一后优于原版；28 张截图唯一、非空、来自真实引擎。
- 质量：907 通过 / 0 失败 / 13 跳过（全部有明确原因），静态分析零问题。
- 产物：Release APK 85,003,340 B，`587F8D7C…`，v2 正式签名，版本 0.8.0/8000。
- 仓库：提交链线性且与上述哈希一致，工作区干净，未推送。
- 剩余 5 项 BLOCKED 均有可复现原因与明确解除条件，不涉及代码缺陷。
'@ -replace "`r`n", $nl

$text = $text.TrimEnd() + $nl + $section
[System.IO.File]::WriteAllText($path, $text)
Write-Host ('final report sections: ' + (([regex]::Matches($text, '(?m)^## ')).Count))
