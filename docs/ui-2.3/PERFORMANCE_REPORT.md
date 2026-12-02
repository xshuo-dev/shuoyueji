# UI 2.3 — 性能审计报告

> 执行时间：2026-11-26 / 环境：Windows 11 / Flutter 3.47.3 / 无真机
> **本报告只写观测到的数字。真机帧率类指标标记 BLOCKED，不做推测。**

---

## 1. 结论速览

| 项目 | 状态 | 数据 |
| --- | --- | --- |
| Release APK 体积 | 已测 | 84,954,132 B（**81.02 MB**） |
| 图标字体 tree-shake | 已测 | 1,645,184 → 19,936 B（**−98.8%**） |
| 未用依赖 | 已清除 | 删除 `cupertino_icons`（全库 0 引用） |
| 场景动画帧率上限 | 已实现 | **30 fps**（`ElapsedSceneAnimation.maxFps`） |
| reduce-motion / 后台 / 非当前 tab 停绘 | 已实现 | 见 §3 |
| 真机首帧 / 掉帧 / 内存峰值 | **BLOCKED** | 无可用设备，见 §5 |

---

## 2. 包体与资源

```
$ flutter build apk --release
√ Built build\app\outputs\flutter-apk\app-release.apk (81.0MB)

File size   : 84,954,132 bytes (81.02 MB)
SHA-256     : 75FE83CB165FA73AC15E155AD59288A6F84FA40C7DE70C30807CE9F8855ECCFC
```

| 项 | 值 |
| --- | --- |
| `app-release.apk` | 81.02 MB |
| `app-profile.apk` | 52.5 MB |
| `app-debug.apk` | 199.1 MB |
| 图标字体裁切 | 1,645,184 → 19,936 B（98.8% reduction） |

Debug 与 Profile 数字仅作为对照留档；`app-debug.apk` 不能当作 Release 交付物。

**依赖清理**：`pubspec.yaml` 运行依赖逐个 grep `package:<name>/` 在 `lib/` 的引用文件数，`cupertino_icons` 为 **0**（全库无 `CupertinoIcons.` 引用），已删除；`flutter pub get` 回显
`These packages are no longer being depended on: - cupertino_icons 1.0.9`。其余 12 个依赖均有真实引用（image_picker 5 / uuid 7 / characters 1 / crypto 3 / pointycastle 1 / path_provider 7 / shared_preferences 8 / lunar 1 / flutter_local_notifications 1 / flutter_localizations 1 / supabase_flutter 20 / flutter）。

---

## 3. 动画性能设计（实现事实，非测量值）

### 3.1 统一节流

`lib/shared/scenes/scene_elapsed_animation.dart:9`

```dart
class ElapsedSceneAnimation extends Animation<double> {
  ElapsedSceneAnimation(this._source, {this.maxFps = 30}) { ... }
  final int maxFps;
  final step = 1 / maxFps;   // 量化时间轴，painter 只在跨帧时重绘
}
```

场景时间轴按 `1/maxFps` 量化，painter 拿到的是「已对齐到 30fps 网格」的秒数，因此 60/120Hz 设备上不会把同一帧重绘多次，30 秒控制器回绕处也不跳帧。

**只在一处使用**：`lib/shared/scenes/romantic_scene_background.dart:54` 的 `late final ElapsedSceneAnimation _throttled`。改造前场景层有多套自建节流，现已收敛为单点。

### 3.2 停绘门控

| 触发 | 机制 | 位置 |
| --- | --- | --- |
| Tab 不可见 | `IndexedStack` + `TickerMode` 天然停 ticker | `lib/app/app_shell.dart` |
| App 进后台 | `AppLifecycleState` 监听，非 resumed 时停推进 | `lib/shared/scenes/romantic_scene_background.dart:20` 附近 |
| 用户关闭动效 / 系统减少动效 | `shuoReduceMotion(context)` → `_reduceMotion` 时不做动画推进，只绘静态帧 | `romantic_scene_background.dart:63`、`:96` |

### 3.3 构建开销

- `PageAtmosphere` 保留 `ListView.builder(itemCount: 1)` 的懒构建壳（长页面不在首帧展开整棵树），但对自带 `CustomScrollView` 的页面直接透传，避免双层视口（此前会直接抛 `unbounded height`）。
- 计划笔记的错峰入场用 `Interval` 曲线而非 `Timer`：每项一个 `AnimationController`，`delayFraction` 按索引计算后交给同一条曲线，无未决计时器、无 `setState` 风暴。
- 场景静态底图（渐变、花瓣静态层）不随动画重建，仅动画层重绘。

---

## 4. 改造中修掉的性能/稳定性隐患

| 隐患 | 后果 | 处理 |
| --- | --- | --- |
| `_StaggeredRiseIn.initState` 读 `Theme.of` | 首帧断言失败，页面文本树不建立 | 移到 `didChangeDependencies`，只 forward 一次 |
| 用 `Timer` 做错峰 | `pumpAndSettle` 有未决计时器，测试不稳定，真机上可能与销毁竞争 | 改 `Interval` 曲线 |
| `PageAtmosphere` 包 `CustomScrollView` | `Vertical viewport was given unbounded height`，页面白屏 | 判断类型后透传 |
| 场景层 285 处内联 `Color(0x…)` | 每次 build 构造新 `Color`，且无法统一调优 | 提为 273 个 `static const` 常量，构建期常量折叠 |
| `ShuoSegmentedControl` 触控高度 `tapTarget - 8` | 40dp，低于 48dp 规范 | 改为 `t.tapTarget`（48） |

---

## 5. 真机测试状态：BLOCKED

**没有可用 Android 真机。** AVD 路线被两项实测事实挡住：

1. `adb install -r app-release.apk` →
   `INSTALL_FAILED_UPDATE_INCOMPATIBLE: Existing package com.peakvision.between_us signatures do not match newer version`
   （AVD 上是另一套签名的旧包；卸载会丢失登录会话，Supabase 邮箱 OTP 无凭据可复原）。
2. headless AVD（`between_us_api35`, `-port 5556`）常驻约 5 GB 内存，`pwsh` 抛 `System.OutOfMemoryException`。

因此以下指标**没有测量，也不给估算值**：

- 冷启动首帧（time to first frame）
- 场景动画期间的帧耗时 / 掉帧率（jank）
- 内存峰值（RSS）与 GPU 纹理占用
- 长列表（最近回忆、评论列表）滚动帧率
- 低端机（API 24 最低支持档）表现

**发布前必须在真机补测**：`flutter run --profile` + DevTools Performance 抓时序，重点看日历月网格滚动与场景动画叠加时的帧耗时。

### 5.1 一条不可用于结论的记录

测试宿主曾输出 `[Perf] home.first_frame=531ms`。这是**无 GPU 的 widget test 宿主**冷启动数字（且伴随 Supabase 未初始化告警），与真机首帧无可比性，仅作可追溯留档，不得引用为性能结论。

---

## 6. 构建侧警告（记录，不在本轮范围）

Gradle 输出：

```
WARNING: Your app uses the following plugins that apply Kotlin Gradle Plugin (KGP):
shared_preferences_android, url_launcher_android
Future versions of Flutter will fail to build if your app uses plugins that apply KGP.
```

属插件上游未迁移 Built-in Kotlin，不是本项目代码问题。在未来升级 Flutter 前需确认这两个插件已发版修复，否则构建会失败。本轮不改插件版本（会牵动锁文件与业务回归面）。

---

## 7. 复现

```powershell
cd F:\Between-Us
D:\flutter\flutter\bin\flutter.bat build apk --release --no-version-check
Get-FileHash build\app\outputs\flutter-apk\app-release.apk -Algorithm SHA256
```
