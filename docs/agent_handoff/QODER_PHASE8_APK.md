# Phase 8 · APK 构建、安装与启动验证

> 全部结论来自本轮真实执行的命令与回读校验。**没有**推送远程、**没有**部署云端、**没有**改动生产数据库。

---

## 1. 交付产物

| # | 路径 | 大小（字节） | SHA-256 | ABI |
| --- | --- | --- | --- | --- |
| 1 | `F:\Between-Us\dist\Between-Us-A1-0.1.1-debug-arm64-v8a.apk` | 104,119,681 | `65b60fd0d8a7ccdc10c2b0bdf0e47b5a72adef7019322503818cd8dee2574110` | arm64-v8a（真机） |
| 2 | `F:\Between-Us\dist\Between-Us-A1-0.1.1-debug-x86_64.apk` | 90,137,036 | `91a2cebbdd1832a268bbaf5c8405f6cb17e1a53991c4268c1b899553153e97b1` | x86_64（模拟器） |

同时产出的 `app-armeabi-v7a-debug.apk`（83,154,927 字节）留在 `build/app/outputs/flutter-apk/`，未复制到 `dist/`：32 位 ARM 真机已属少数，且本轮没有 32 位设备可验证，不交付未验证产物。

## 2. 构建溯源

| 项 | 值 |
| --- | --- |
| 命令 | `flutter build apk --debug --split-per-abi` |
| 构建时 HEAD | `143adf2`（`docs: review soft-delete RLS against the live local policies`） |
| 构建时间 | 2026-10-22 23:33 (+08:00)，Gradle `assembleDebug` 35.9s |
| `flutter analyze` | **No issues found!** |
| `flutter test` | **`+268 ~3: All tests passed!`**（268 通过 / 3 跳过 / 0 失败） |
| 后端指向 | 编译期默认 `http://10.0.2.2:54321`（`lib/app/supabase_config.dart:4`），即**本机 Docker Supabase**，未传任何 `--dart-define` |
| 日志 | `dist/smoke/build_p8.log`、`dist/smoke/analyze_p8.log`、`dist/smoke/test_p8.log` |

构建过程有一条 Flutter 提示：插件应迁移到 Built-in Kotlin（`docs.flutter.dev/.../migrate-to-built-in-kotlin`）。这是**上游插件的弃用警告，非本轮引入**，构建成功。

## 3. 安装与身份回读（不是只看 `Success`）

```
adb -s emulator-5554 install -r dist/Between-Us-A1-0.1.1-debug-x86_64.apk  -> Success
adb -s emulator-5556 install -r dist/Between-Us-A1-0.1.1-debug-x86_64.apk  -> Success
```

安装后从设备 `pm path` 取回 `base.apk` 并哈希，**两台设备均等于** `91a2cebbdd1832a268bbaf5c8405f6cb17e1a53991c4268c1b899553153e97b1`；`lastUpdateTime` 分别为 15:33:40 / 15:33:45（UTC）。临时副本已删除。

> 说明：本轮 Phase 7 的视觉 QA 是在 22:36 那次构建（SHA `7305db57…`，HEAD `d09e698`）上做的。`d09e698 → 143adf2` 只增加了文档，**源码零差异**，但 Flutter Debug APK 内嵌构建时间戳、不可复现，所以两个包哈希不同。为不交付未验证的二进制，23:33 的包已重新安装并**重新做了启动与四页导航冒烟**（§4）。

## 4. 启动与冒烟（23:33 构建，两台设备）

| 检查 | 结果 | 证据 |
| --- | --- | --- |
| 冷启动到前台 | PASS ×2 | `am force-stop` + `monkey` 后 `mCurrentFocus = com.peakvision.between_us/…MainActivity`，pid 9308 / 5564 |
| 会话恢复（重装后免登录） | PASS ×2 | 两端首页均直接渲染，未落到登录页 |
| 真实数据渲染 | PASS | 「我们已经一起走过 84 天 / 从 2026.07.31」、「下一个重要日期 相识纪念日 2027.07.31 倒计时 282 天」 |
| 双人视角正确 | PASS | 5554（C）显示 `XiaoC XiaoD`，5556（D）显示 `XiaoD XiaoC` |
| 四标签导航 | PASS | 首页 `p8_01_launch_5554.png` / 日历 `p8_02_calendar.png`（`岁月有约`+`收起月历`+`新建提醒`）/ 计划笔记 `p8_03_notes.png` / 我们 `p8_04_us.png` / 回首页 `p8_06_home_back.png` |
| 崩溃与溢出扫描 | PASS | `logcat -d -t 400` 无 `FATAL` / `Lost connection to device` / `RenderFlex overflow`；仅有的 `AndroidRuntime` 行属于 `uiautomator` 自身（uid 2000） |
| 数据为空后的空态 | PASS | QA 数据清理后，计划/随记段显示信纸空态与单一主操作，未报错 |

## 5. 关于 Release 包（必须说清楚）

`android/app/build.gradle.kts:33` 写死 `signingConfig = signingConfigs.getByName("debug")`，且 `android/key.properties` **不存在**。

→ 因此本仓库当前任何 `flutter build apk --release` 产物都是 **debug 签名**。按总控约束「不能使用 Debug 签名冒充正式发布签名」，本轮**不交付** release 包，也**不**把 10-21 遗留的 `dist/Between-Us-arm64-release.apk`（21,562,943 字节）当作正式发布产物 —— 它对应的是更早的源码，且同样是 debug 签名。

要出真正的发布签名，需要用户提供 keystore 与 `key.properties`（属敏感凭据，不应提交进仓库）。

## 6. 已知限制

1. **Debug 包**：包含 Dart VM Service、未混淆、体积大；仅用于功能与视觉验证，不是分发形态。
2. **指向开发者本机**：默认后端是 `10.0.2.2:54321`。装到真机上**连不上**任何后端，除非同时满足「真机能路由到这台开发机」+「重新构建并传 `--dart-define`」。
3. **云端后端未验证**：`A1` 界面在云端 Supabase 下的表现属 `未测试`（见 Phase 7 §4.2）。
4. **QD-UI-001 / QD-UI-003 未修**：首页与随记卡头像仍显示 `X`（§4 冒烟里可见），计划弹窗空标题仍提示「创建失败，请重试」。二者均为 OpenCode 所有权文件。
