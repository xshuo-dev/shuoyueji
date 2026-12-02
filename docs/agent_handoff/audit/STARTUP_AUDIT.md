# 启动 / 认证 / 首屏阻塞路径 · 性能审计

- 项目：`F:\Between-Us`（Flutter + Supabase，Dart）
- 版本：`pubspec.yaml` → `version: 0.3.7+4017`，`supabase_flutter ^2.10.3`、`shared_preferences ^2.5.5`、`path_provider ^2.1.5`、`flutter_local_notifications ^22.3.3`
- 性质：**只读审计**。除本报告外未修改任何文件。
- 目标：`main()` → `BetweenUsApp` → `AppController` 初始化 → 首屏（`AppShell`）之间的阻塞点、远程调用、超时与失败面、重复初始化风险、可复用的本地缓存、可落地改造。

> 行号基线：`lib/app/app_controller.dart` 共 2852 行，`lib/features/home/home_screen.dart` 共 2623 行。下列所有 `file:line` 均对应当前工作区代码。

---

## 0. 结论摘要（先看这个）

| # | 结论 | 证据 |
|---|---|---|
| 1 | **首屏（shell）被"4 次串行 HTTP"硬阻塞**，且这 4 次调用**全部没有 `.timeout`** | `lib/app/app_controller.dart:2370` → `:1605` → `:1628` → `:1630` → `:1650` |
| 2 | **首帧是纯 spinner**，没有任何"先用缓存渲染"的分支；`initializing` 与 `profileCheckInProgress` 两个状态都把整棵树换成 `_AuthLoadingScreen` | `lib/app/between_us_app.dart:64`、`:65-66`、`:78-99` |
| 3 | **`Supabase.initialize` 无超时、无 watchdog**：session 恢复/token 刷新一旦卡住，`_authStatus` 永远停在 `initializing` → 永久 spinner | `lib/app/app_controller.dart:712`、`:700` |
| 4 | **全库只有 1 处 `.timeout`**（纪念日页面），启动链路上 0 处 | `lib/features/anniversaries/anniversaries_screen.dart:430` |
| 5 | **Realtime → 全量 `loadPreferences` → 退订再订阅** 形成系统性放大：任意表任意写事件 = 4 次远程 + 1 次 websocket 重建 | `lib/app/app_controller.dart:2195-2202`、`:1974-1975` |
| 6 | **`memberCount < 2` 时存在 3 秒自循环全量刷新**（无次数上限） | `lib/app/app_controller.dart:2172-2184` |
| 7 | `AppController` 有 **98 处 `notifyListeners()`**，顶层 `AnimatedBuilder(animation: controller)` 包住整个 `MaterialApp` → 每次通知全量重建 | `lib/app/between_us_app.dart:22-58` |
| 8 | **已有可复用的离线快照设施但完全没接线**：`SharedPreferencesSnapshotCache`（`local_first_snapshot_v1.*`）只在定义处出现，`lib/` 内零引用 | `lib/data/local_snapshot_cache.dart:72-130`、`:76` |

---

## 1. 启动时序：从 `main()` 到首屏

### 1.1 时序总览

| 阶段 | 代码位置 | 阻塞首帧？ | 阻塞 shell？ | 远程调用 |
|---|---|---|---|---|
| A. 绑定与配置检查 | `lib/main.dart:11-12` | 是（同步、极快） | — | 无 |
| B. 构造 `AppController` | `lib/main.dart:14` | 是（构造函数纯同步，只 new 仓库/缓存对象） | — | 无 |
| C. `runApp` | `lib/main.dart:15` | — | — | 无 |
| D. 首帧构建 | `lib/app/between_us_app.dart:20-58` | 首帧即 `_AuthLoadingScreen`（`authStatus == initializing`） | — | 无 |
| E. `_startServices`（`unawaited`） | `lib/main.dart:16`、`:19-28` | 否 | 间接 | `Future.wait` 并行两件事：本地通知初始化、`controller.bootstrap()` |
| F. `bootstrap()` | `lib/app/app_controller.dart:689-739` | 否 | **是** | `Supabase.initialize`（内部可能刷新 token） |
| G. 订阅 auth 流 + 首次 `_syncSession` | `lib/app/app_controller.dart:730-735` | 否 | 是 | — |
| H. `_applySessionSnapshot` 置 `_profileCheckInProgress = true` | `lib/app/app_controller.dart:2362-2370` | 否 | **是（门关）** | — |
| I. `loadPreferences(force:true)` | `lib/app/app_controller.dart:1587-1790` | 否 | **是（核心）** | 3~5 次串行（见 1.2）+ 1 次磁盘 IO |
| J. 清 `_profileCheckInProgress` + `notifyListeners` | `lib/app/app_controller.dart:2384-2387` | 否 | **门开** | — |
| K. 首屏 `AppShell` 渲染 | `lib/app/between_us_app.dart:72` | — | — | — |
| L. 首屏后的后台四连发 | `lib/app/app_controller.dart:1778-1782` | 否 | 否（但抢带宽/连接池） | 未读数、通知偏好、封面、封面相册 |
| M. `HomeScreen` 首载 | `lib/features/home/home_screen.dart:88-90` → `:175-214` | 否 | 否 | 5 次 + 轻互动 RPC |

**结论**：D（首帧）不阻塞网络，但用户看到的只是一个全屏 `CircularProgressIndicator`（`lib/app/between_us_app.dart:85-96`）。真正"用户可感知的启动时间" = F（`Supabase.initialize`）+ I（`loadPreferences` 串行链）之和。**没有任何一步是在首帧之后并发做的**——它们全在 shell 门内。

### 1.2 shell 阻塞路径上的远程调用（严格按执行顺序）

| # | 调用 | 位置 | 类型 | 触发条件 | 是否必发 |
|---|---|---|---|---|---|
| 1 | `Supabase.initialize(url, anonKey)` | `lib/app/app_controller.dart:712-715` | SDK 初始化 + 本地 session 恢复（过期时会向 `/auth/v1/token` 刷新） | 每次 `bootstrap` | 是 |
| 2 | `rpc('get_my_profile')` | `lib/app/app_controller.dart:1605` | RPC | 每次 `loadPreferences` | 是（最多 3 次，见 2.3） |
| 3 | `from('couple_memberships').select('couple_space_id').eq('profile_id',uid).eq('status','active').maybeSingle()` | `lib/app/app_controller.dart:2678-2683`（由 `:1628` → `:2648` 调用） | PostgREST 表 | 恒发 | 是 |
| 4 | `rpc('create_couple_space')` | `lib/app/app_controller.dart:2655` | RPC（写） | 仅当 #3 无命中（新账号 / 解绑后） | 否 |
| 5 | 重复 #3 取回新空间 | `lib/app/app_controller.dart:2670` | PostgREST 表 | 仅当走了 #4 | 否 |
| 6 | `from('couple_memberships').select('profile_id').eq('couple_space_id',sid).eq('status','active')` | `lib/app/app_controller.dart:1630-1634` | PostgREST 表 | 仅当有 space | 是（通常） |
| 7 | `rpc('get_partner_public_profile', {p_profile_id})` | `lib/app/app_controller.dart:1650-1653` | RPC | 仅双人态 | 通常 |
| 8 | `_homeCoverCache.retainSpace(currentSpaceId)` | `lib/app/app_controller.dart:1711` | **磁盘 IO**（`path_provider`） | space 变化或为 null | 首次 |

**典型已配对用户冷启动 = #1 + #2 + #3 + #6 + #7 = 5 次串行往返**（#1 常还含一次 token 刷新 → 6 次）。
**新账号 / 刚解绑 = #1 + #2 + #3 + #4 + #5 + #6 ≈ 6 次串行**。

其次是 `lib/app/app_controller.dart:1711` 的 `await _homeCoverCache.retainSpace(...)`：同步串在门内的磁盘操作（建/删目录 + 清理非当前 space 的缓存），低端机 + 大缓存时可见，且与网络串行叠加。

### 1.3 关键路径 RTT 估算

`loadPreferences` 内部**没有任何并发**（`await` 一条条走：`:1605`、`:1628`、`:1630`、`:1650`）：

| 网络条件 | 单次 RTT | 首屏等待（4 RTT） | 首屏等待（含 initialize 5~6 RTT） |
|---|---|---|---|
| 优秀 Wi-Fi | 40 ms | ≈ 0.16 s | ≈ 0.20~0.24 s |
| 4G 一般 | 150 ms | ≈ 0.6 s | ≈ 0.75~0.9 s |
| 弱网 / 跨境 | 600 ms | ≈ 2.4 s | ≈ 3.0~3.6 s |
| 断网但未触发 socket 错误 | 0 超时 → 等 OS | **数十秒 ~ 2 分钟** | **同左（永久 spinner 风险）** |

唯一可并行的机会：#2（profile）、#3（membership）、#6（members）互不依赖，只有 #7 需要 #6 的结果。

### 1.4 从首帧到 shell 之间的三个"门"

`lib/app/between_us_app.dart:62-75` 的 `switch` 是唯一的首屏路由：

```dart
AppAuthStatus.initializing => const _AuthLoadingScreen(),                       // :64
AppAuthStatus.authenticated when controller.profileCheckInProgress
    => const _AuthLoadingScreen(),                                              // :65-66
AppAuthStatus.authenticated when controller.requiresRegistrationCompletion
    => const EmailRegisterScreen(finalizeOnly: true),                           // :67-69
AppAuthStatus.authenticated when controller.requiresProfileSetup
    => const FirstProfileSetupScreen(),                                         // :70-71
AppAuthStatus.authenticated => const AppShell(),                                // :72
_ => const EmailOtpSignInScreen(),                                              // :73
```

- 门 1（`:64`）：`_authStatus == initializing`，由 `app_controller.dart:700` 设置，只有 `:735` → `_applySessionSnapshot` → `:2318-2321` 才变 `authenticated`。**`Supabase.initialize` 卡住 → 此门永不开。**
- 门 2（`:65-66`）：`profileCheckInProgress`，`:2362-2364` 置 true，`:2384-2387` 才清。**`loadPreferences` 卡住 → 此门永不开。**
- 门 3（`:70-71` / `:67-69`）：`requiresProfileSetup`（`:654-659`）与 `requiresRegistrationCompletion`（`:660-666`）都要求 `_profileLoadedForCurrentSession == true`；该标志在 `:2365-2367` 被主动置 false、只在 `:1776` 成功后置 true。**好处：profile 拉取失败不会误跳资料填写页；代价：直接落到 `:72` 的空数据壳层，无错误提示。**

---

## 2. 超时设置与失败表现

### 2.1 全库 `.timeout` 盘点（唯一一处）

```
$ grep -rn "\.timeout(" lib/
lib/features/anniversaries/anniversaries_screen.dart:430:  .timeout(const Duration(seconds: 15));
```

- 除此之外，`lib/` 内**没有任何** `.timeout(...)`。
- `lib/data/home_cover_repository.dart:159` 把 `TimeoutException` 映射成 `HomeCoverErrorKind.offline`，但**该仓库自身从不 arm 超时**，这是个永远走不到的分支（伪安全感）。
- 结论：所有 Supabase 调用依赖底层 `http` + 平台 socket，超时值等于操作系统默认（Android/iOS 常见 30 s ~ 2 min）；`Supabase.initialize` 内部的 token 刷新同样无天花板上限。

### 2.2 逐调用超时 / 失败表现

| 调用 | `.timeout` | 失败表现 | 判定 |
|---|---|---|---|
| `Supabase.initialize`（`app_controller.dart:712`） | ❌ | 抛异常 → `_supabaseReady=false`、`_authStatus=unauthenticated`、`_authErrorCode='initialize_failed'`，进登录页（`:720-728`）。**若挂起而不抛**：永久 `initializing` + 永久 spinner（门 1） | 🟥 严重 |
| `rpc('get_my_profile')`（`:1605`） | ❌ | 抛异常 → 穿透到 `:1784` 的 catch → **静默吞掉**。`_loadedPreferencesUserId` 仍为 null → 壳层出现但 `_currentSpaceId == null` → 首页清空数据（`home_screen.dart:184-198`） | 🟧 降级无提示 |
| `couple_memberships` 查询（`:2678-2683`） | ❌ | 同上，被 `:1784` 吞 | 🟧 |
| `rpc('create_couple_space')`（`:2655`） | ❌ | 有局部 try/catch（`:2666-2668`）只 debugPrint，随后重查 `:2670` | 🟩 尚可 |
| `couple_memberships` 成员列表（`:1630-1634`） | ❌ | 被 `:1784` 吞 | 🟧 |
| `rpc('get_partner_public_profile')`（`:1650-1653`） | ❌ | 被 `:1784` 吞 → 对方昵称为空 | 🟧 |
| `_homeCoverCache.retainSpace`（`:1711`） | ❌（磁盘） | 异常被 `:1784` 吞 | 🟨 |
| `refreshNotificationUnreadCount`（`:1779` → `:1802-1821`） | ❌ | 内部 try/catch | 🟩 |
| `syncNotificationPreferences`（`:1780` → `notification_preferences_sync.dart:34`） | ❌ | `:45-48` catch，保留本地缓存，标记 dirty 稍后重试 | 🟩 设计正确 |
| `refreshHomeCover`（`:1781`） | ❌ | `:333` `fetchCover` / `:380` `downloadCover`；异常 → `_recoverCachedCover` + `HomeCoverStatus.failed` + notify（`:392-404`） | 🟨 有降级，但要白等 socket 超时 |
| `_syncCoverAlbum`（`:1782`） | ❌ | `cover_album_controller.dart:125-154` 内部 catch 保留旧快照 | 🟨 |
| `HomeScreen` 首载（`home_screen.dart:204-208` 的 `Future.wait`） | ❌ | `:211-213` 置 `_loadFailed = true` | 🟧 |

### 2.3 `get_my_profile` 的"3 次重试"是个假重试

```dart
// lib/app/app_controller.dart:1604-1619
for (var attempt = 0; attempt < 3; attempt++) {
  final response = await client.rpc('get_my_profile');   // ← 异常直接跳出循环
  ...
  if (attempt < 2) {
    await Future<void>.delayed(const Duration(milliseconds: 250));
  }
}
```

- 只有"调用成功但返回空"才进下一轮；一旦抛异常，直接跳到 `:1784` 的 catch。
- 最坏情况要么 3 次成功往返（+0~500 ms 空转），要么 1 次长尾挂起——都不是想要的语义。

### 2.4 三个"可以无限等待"的点（按危险度）

1. **`app_controller.dart:712`** `await Supabase.initialize(...)`：无超时无 watchdog。挂住 → 门 1 永闭 → **永久转圈，且没有错误页/重试按钮**（`_buildHome` 的 `initializing` 分支是纯 spinner）。
2. **`app_controller.dart:2370`** `await reloadProfile(force: true)`：内部 4 次串行无超时 HTTP + 1 次磁盘 IO。挂住 → 门 2 永闭 → **同样永久 spinner**，而此时 `_authStatus` 已是 `authenticated`、`Supabase` 明明可用。
3. **`app_controller.dart:1711`** `await _homeCoverCache.retainSpace(...)`：门内磁盘 IO。

> 补充：`_startServices`（`main.dart:19-28`）只有 `catch`，没有 `Future.wait` 超时；`Future.wait` 取最慢者。本地通知初始化内部有 try/catch（`local_notification_service.dart:214-216`），不会拖死 `bootstrap`，但两者共享同一个 `Future.wait` 完成点。

### 2.5 失败面形态总结

| 场景 | 用户实际看到 |
|---|---|
| 正常 | spinner 0.2~3 s → shell |
| profile 拉取失败（有网但报错） | shell 出现，首页空白（纪念日/随记/计划/对方动态全空），**无任何错误提示** |
| 完全断网冷启动 | 取决于 socket 何时报错：可能 30 s+ spinner，之后 shell + 空数据；封面走 `_restoreCachedCover`（`:2381-2383`、`:575-607`）显示离线徽标 |
| `Supabase.initialize` 挂起 | **永久 spinner**（无超时、无重试、无退出） |
| `loadPreferences` 挂起 | **永久 spinner**（同上） |

---

## 3. 重复初始化 / 重复订阅 / 重建风暴

### 3.1 `Supabase.initialize` 可能被调用两次

- `lib/main.dart:23` 首次调用 `controller.bootstrap()`。
- `lib/features/auth/auth_email_flow.dart:104` 的错误页"重试"按钮会再次 `controller.bootstrap()`。
- `bootstrap()`（`:689`）**没有"已初始化"短路保护**：`:712` 无条件再调 `Supabase.initialize(...)`。`supabase_flutter` 二次初始化会抛 `already initialized`，被 `:720` 捕获 → `_supabaseReady = false` + `_authStatus = unauthenticated` + `initialize_failed`。
  - 后果：从"某个局部错误"重试，反而把**已工作的 Supabase 客户端**降级成未初始化。
  - `:707-709` 先 `cancel()` 旧 `onAuthStateChange` 订阅并重置 `_sessionSyncQueue`，清理是对的，但没阻止二次 initialize。

### 3.2 Realtime 订阅风暴（最高优先级的"非首屏但耗电/耗流量"问题）

- `_subscribeToRealtime()`（`:1974-2168`）第一行就是 `_unsubscribeFromRealtime()`（`:1975`）——**每次都先拆再建**。
- 该方法在 **11 张表** 上挂 `onPostgresChanges`：`couple_spaces`(:1992)、`couple_memberships`(:2009)、`couple_space_exit_requests`(:2026)、`calendar_events`(:2043)、`plans`(:2054)、`notes`(:2065)、`anniversaries`(:2076)、`notifications`(:2087)、`cycle_records`(:2108)、`couple_covers`(:2119)、`couple_cover_photos`(:2133)。
- 其中 **8 张表** 的回调都是 `_onRealtimeDataChanged()`（`:1998`、`:2015`、`:2032`、`:2049`、`:2060`、`:2071`、`:2082`、`:2114`）。
- `_onRealtimeDataChanged()`（`:2195-2202`）做的是：`_loadedPreferencesUserId = null; loadPreferences(force: true);`
- `loadPreferences` 成功结尾（`:1778`）又调用 `_subscribeToRealtime()`。

**闭环**：任意表任意写入 → 全量刷新（4 次 HTTP）→ 退订 + 重订阅 websocket（11 个 binding 重新注册）→ 再 `_scheduleSafetyRetry`（见 3.3）。两人同时在线时，对方发一条随记 = 本机 4 次串行 HTTP + 一次完整 Realtime 重连握手；期间若再有写入，事件落在重连窗口会丢失，又被 3 s 安全重试兜底（再次全量刷新）。

### 3.3 `memberCount < 2` 时的 3 秒自循环

```dart
// lib/app/app_controller.dart:2172-2184
void _scheduleSafetyRetry(String spaceId) {
  _realtimeSafetyTimer?.cancel();
  _realtimeSafetyTimer = Timer(const Duration(seconds: 3), () {
    if (_currentSpaceId != spaceId) return;
    if (_memberCount >= 2) return;
    _loadedPreferencesUserId = null;
    loadPreferences(force: true);   // ← 内部再次 _subscribeToRealtime() → 再次 _scheduleSafetyRetry()
  });
}
```

- 单人未配对态（`memberCount == 1`）下这是**无限循环**：每 3 s 一次全量刷新（4 次 HTTP）+ websocket 重建。
- **没有尝试次数上限**（对比 `_scheduleRealtimeRejoin` 在 `:1957` 有 5 次上限——这里漏了）。

### 3.4 `didChangeAppLifecycleState` 双通道，且无去抖

| 位置 | 动作 | 远程开销 |
|---|---|---|
| `lib/app/app_shell.dart:50-58` | `resumeHomeCover()`（`:56`，**未 await 也未 `unawaited`，异常会变成未捕获异步错误**）+ `syncNotificationPreferences()`（`:57`） | `loadPreferences(force:true)` 或 `refreshHomeCover` + 相册 `resume` + 1 次偏好拉取 |
| `lib/features/home/home_screen.dart:94-101` | `_loadHomeData(force: true)`（`:96`，**强制绕过 5 分钟节流**）+ `_lightInteractions.onAppForeground()`（`:98`）+ `refreshNotificationUnreadCount()`（`:99`） | 5 次查询 + 轻互动 RPC + 1 次未读数 |

- 每次回到前台 ≈ **8~10 次远程调用**；`AppShell:57` 与 `HomeScreen:99` 重复刷未读数。
- `resumeHomeCover()`（`app_controller.dart:249-260`）在 `_currentSpaceId == null` 时还会再走一次 `loadPreferences(force: true)`（`:252`）。

### 3.5 `notifyListeners` × 98 → `MaterialApp` 全量重建

- `AppController` 内 `notifyListeners()` 共 **98 处**（从 `:222` 到 `:2820`），启动相关：`:703`、`:726`、`:747`、`:1783`、`:1797`、`:1814`、`:2357`、`:2386`。
- 顶层 `AnimatedBuilder(animation: controller, ...)`（`lib/app/between_us_app.dart:22-58`）包的是**整个 `MaterialApp`**，每次通知都重建 `MaterialApp` + `_buildHome` + 主题 + 本地化 + `AnnotatedRegion`。
- 启动阶段实际通知次数（典型）：`:703` → `:2357`/`:2386` → `:1783` → 封面 `:329`/`:385`/`:404`/`:408` → 相册 notify → 未读数 `:1797`，**≥ 6 次全量重建**，其中大部分（封面字节、未读角标）与 `MaterialApp` 无关。
- `build` 里还有 `WidgetsBinding.instance.addPostFrameCallback((_) => _consumePendingNotificationOpen());`（`lib/app/app_shell.dart:173-175`）——**每次重建都注册一次 post-frame 回调**，属小泄漏型写法。
- 正面：`AppShell` 用 `IndexedStack` + `TickerMode` 包 4 个 tab（`lib/app/app_shell.dart:219-228`），切页不重建，这点是对的。

### 3.6 首屏自身的重复加载

- `HomeScreen` 在 `didChangeDependencies`（`home_screen.dart:104-119`）里 `controller.addListener(_onControllerChanged)`（`:113`）。
- `_onControllerChanged`（`:153-162`）在 signature（`supabaseReady|spaceId|memberCount|partnerDisplayName`，`:164-167`）变化时调 `_loadHomeData(force: true)`——**绕过 5 分钟节流**。
- 启动阶段 `currentSpaceId`/`memberCount`/`partnerDisplayName` 分几次被设置，配合 realtime 的 `_loadedPreferencesUserId = null`，`_loadHomeData(force:true)` 可能被连续触发 3~5 次；`_loading`（`:176`）只挡并发，不挡串行排队。
- `initState` 里 **20 秒周期**定时器（`:78-87`）无条件打 `_loadPartnerActivity`（`:86`），内部是 3 个查询（`:372` plans、`:381` notes、`:394` entry_comments`）。

---

## 4. 已有本地持久化（可直接复用来做"缓存优先"）

### 4.1 清单

| 存储 | 键 / 路径 | 定义位置 | 现状 | 能否用于启动首屏 |
|---|---|---|---|---|
| SharedPreferences | `petal_animation_enabled` | `lib/data/local_settings_store.dart:52`（读 `:19-20`，写 `:29-30`） | 已用 | 与启动无关 |
| SharedPreferences | `local_first_snapshot_v1.<namespace>.<userId>.<spaceId\|account>` | `lib/data/local_snapshot_cache.dart:76`、`:80-82` | **已实现但零引用** | ✅ **最佳载体**（见 4.2） |
| SharedPreferences | `light_miss_queue_v1_<spaceId>` | `lib/features/home/light_interactions_controller.dart:49`（读 `:54`，删 `:72`，写 `:75`） | 已用（离线队列） | 间接 |
| SharedPreferences | `partner_activity_seen_<spaceId>` | `lib/features/home/home_screen.dart:341`（读 `:358-360`，写 `:363`、`:435`） | 已用 | 间接 |
| SharedPreferences | `notifications.system_enabled` / `.comments_enabled` / `.replies_enabled` / `.plans_enabled` / `.anniversaries_enabled` / `.preview_enabled` / `.sync_dirty` | `lib/features/notifications/local_notification_service.dart:112-118` | 已用（读 `:123-140`，写 `:145-151`） | 间接 |
| path_provider | `<ApplicationSupport>/home_covers` + `cover_context.json`（space/owner/version） | `lib/data/home_cover_cache.dart:73-75`、`:68` | 已用（离线封面） | ✅ 封面首屏已走缓存 |
| path_provider | `<ApplicationSupport>/cover_albums/<spaceId>` + `album_context.json` | `lib/data/cover_album_cache.dart:138-140`、`:276`、`:290` | 已用 | ✅ 相册首屏已走缓存 |
| path_provider | `<ApplicationSupport>/cover_uploads/<spaceId>/queue.json` | `lib/data/cover_upload_queue.dart:133-135`、`:175`、`:198` | 已用（上传队列） | 否 |

### 4.2 关键发现：`LocalSnapshotCache` 已经写好，但没人用

`lib/data/local_snapshot_cache.dart`（218 行）已定义完整契约：

- 接口 `LocalSnapshotCache`（`:48-70`）：`write/read/clearSpace/clearUser/clearAll`；
- 实现 `SharedPreferencesSnapshotCache`（`:72-176`）：`keyPrefix = 'local_first_snapshot_v1'`（`:76`），key 结构 `'$keyPrefix.$namespace.$userId.${spaceId ?? 'account'}'`（`:81`）；
- `LocalSnapshot.savedAt`（`:10-13`）就是为了让调用方判断"是否足够新、能否免 spinner"（`:7-8` 注释原话）；
- 还有 `MemorySnapshotCache`（`:177`）供测试；
- 契约注释原文（`:42-43`）："a snapshot is never authoritative: callers paint it first and refresh from Supabase in the background"。

**但全 `lib/` 里没有任何一处 import 它。** 项目已经决定了"缓存优先"的架构、也写好了基础设施，却没接到 `AppController`。这是本次审计"改动最小、收益最大"的点。

### 4.3 现在的"缓存优先"只覆盖封面/相册

- 封面：`_recoverCachedCover`（`app_controller.dart:558-568`）、`_restoreCachedCover`（`:575-607`，含离线状态 + `HomeCoverErrorKind.offline`）。
- 相册：`cover_album_controller.dart:101-123` `restoreColdStart()`（逐张 `readPhoto`，`:114-118`），`_syncCoverAlbum`（`app_controller.dart:281-297`）先 restore 再 remote（`:295-297`）。
- **auth/space/profile 三元组没有任何本地缓存**——这正是 shell 门（`between_us_app.dart:65-66`）必须联网的原因：不联网就不知道该显示谁、哪个 space、对方叫什么。

---

## 5. 可落地的改造点（按"改动小 × 收益大"排序）

> 只给函数名 + 行号 + 伪代码，**不写文件**（本次审计只读）。

### R1（收益 ★★★★★ / 改动 ★）给 `loadPreferences` 的每次 HTTP 加超时

- 位置：`lib/app/app_controller.dart:1605`、`:1630-1634`、`:1650-1653`、`:2678-2683`
- 现状：零超时，断网时把首屏交给操作系统 socket 超时（30 s~2 min）。
- 建议：

```dart
static const _rpcTimeout = Duration(seconds: 8);
static const _readTimeout = Duration(seconds: 6);

final response = await client.rpc('get_my_profile').timeout(_rpcTimeout);          // :1605
final memberships = await client.from('couple_memberships')...
    .timeout(_readTimeout);                                                       // :1630
final partnerResponse = await client.rpc('get_partner_public_profile', ...)
    .timeout(_rpcTimeout);                                                        // :1650
return client.from('couple_memberships')...maybeSingle().timeout(_readTimeout);    // :2678
```

- 效果：断网首屏从"最长 2 分钟"降到 ≤ 8 s，失败即落入 R3 缓存分支。
- 风险：极低（`TimeoutException` 已被 `:1784` 的 catch 兜住；`home_cover_repository.dart:159` 早就会映射成 `offline`）。

### R2（收益 ★★★★☆ / 改动 ★★）把 4 次串行改成 2 段并发

- 位置：`lib/app/app_controller.dart:1604-1662`
- 现状：profile → membership → members → partner 严格串行。
- 建议：

```dart
final results = await Future.wait([
  client.rpc('get_my_profile').timeout(_rpcTimeout),
  _loadOrCreateCurrentSpaceId(client, userId),   // :2648，已自带 create 兜底
]);
// 拿到 spaceId 之后：
final memberships = await client.from('couple_memberships')...timeout(_readTimeout);
// 唯一真依赖边：#7 partner 需要 #6 的成员列表
```

- 效果：首屏 RTT 4 次 → 2 次（弱网省 1.2 s 量级）。
- 风险：低（`:1628` 之后才用 `currentSpaceId`，两者之间无数据依赖）。

### R3（收益 ★★★★★ / 改动 ★★）接线已有 `SharedPreferencesSnapshotCache`，shell 不再等网络

- 位置：`lib/app/app_controller.dart:689-739`（`bootstrap`）、`:2297-2388`（`_applySessionSnapshot`）、`lib/app/between_us_app.dart:65-66`
- 现状：门 2 硬等网络；而 `local_snapshot_cache.dart` 已写好却没接线。
- 建议（三步，可拆 PR）：

```dart
// 1) 字段
final LocalSnapshotCache _snapshots = SharedPreferencesSnapshotCache();
bool _hydratedFromSnapshot = false;

// 2) bootstrap() 里、Supabase.initialize 之前 hydrate（纯本地，几毫秒）
Future<void> _hydrateFromSnapshot() async {
  final uid = _sessionUserId();                         // 已有 :621-627
  if (uid == null) return;
  final s = await _snapshots.read(namespace: 'profile', userId: uid);
  if (s == null) return;
  _displayName        = s.stringField('display_name');
  _currentSpaceId     = s.stringField('space_id');
  _memberCount        = (s.data['member_count'] as int?) ?? 0;
  _partnerDisplayName = s.stringField('partner_display_name');
  _profileLoadedForCurrentSession = true;               // ← 关键
  _hydratedFromSnapshot = true;
  notifyListeners();                                    // 立刻可渲染 AppShell
}

// 3) 放宽门（:2312-2315）
final shouldBlockForProfileCheck =
    forceBlockingProfileCheck ||
    _authStatus != AppAuthStatus.authenticated ||
    (_loadedPreferencesUserId != userId && !_hydratedFromSnapshot);

// 4) loadPreferences 成功结尾（:1775 附近）写回快照
await _snapshots.write(namespace: 'profile', userId: userId, spaceId: currentSpaceId,
  data: { 'display_name': displayName, 'gender': gender, 'birthday': ...,
          'space_id': currentSpaceId, 'member_count': memberCount,
          'partner_display_name': partnerDisplayName,
          'preferred_locale': locale, 'theme_preference': theme });
```

- 效果：**已登录用户冷启动首屏 ≈ 0 次网络**（spinner 消失），网络在 shell 之后静默刷新；断网冷启动也能进壳层且数据非空。
- 风险：中（`_clearAuthenticatedState`（`:2454-2497`）与解绑时必须清理快照——接口已有 `clearSpace`/`clearUser`，正是为这个场景预留的）。

### R4（收益 ★★★★☆ / 改动 ★★）拆掉 realtime → 全量 reload → 重订阅闭环

- 位置：`lib/app/app_controller.dart:2195-2202`、`:1974-1975`
- 建议：

```dart
// a) 订阅幂等：spaceId 未变就不要拆了重建
String? _subscribedSpaceId;
void _subscribeToRealtime() {
  final spaceId = _currentSpaceId;
  if (_realtimeChannel != null && _subscribedSpaceId == spaceId) return;
  _unsubscribeFromRealtime();
  ...
  _subscribedSpaceId = spaceId;
}

// b) 数据变更走局部刷新 + 去抖，而不是全量 profile 重拉
Timer? _realtimeRefreshDebounce;
void _onRealtimeDataChanged() {
  _realtimeRefreshDebounce?.cancel();
  _realtimeRefreshDebounce = Timer(const Duration(milliseconds: 400), () {
    unawaited(refreshSpaceContent());   // 只刷当前界面需要的数据
  });
}
```

- 效果：写事件从"4 次 HTTP + websocket 重连"降到"0~1 次 HTTP"，也避免事件在重连窗口丢失。
- 风险：中（成员态变化仍需全量重拉：只对 `couple_memberships`/`couple_spaces` 保留 `loadPreferences`，其余 6 张表走局部刷新）。

### R5（收益 ★★★☆☆ / 改动 ★）给 3 秒安全重试加上限与退避

- 位置：`lib/app/app_controller.dart:2172-2184`
- 建议：

```dart
int _safetyRetries = 0;

void _scheduleSafetyRetry(String spaceId) {
  if (_safetyRetries >= 3) return;                        // 对齐 :1957 的 5 次上限风格
  final delay = Duration(seconds: 3 * (1 << _safetyRetries));
  _realtimeSafetyTimer?.cancel();
  _realtimeSafetyTimer = Timer(delay, () {
    if (_currentSpaceId != spaceId || _memberCount >= 2) return;
    _safetyRetries++;
    _loadedPreferencesUserId = null;
    unawaited(loadPreferences(force: true));
  });
}
// 订阅成功时（:2151-2153）把 _safetyRetries 归零
```

- 效果：单人态后台流量从"每 3 s 4 次调用"降到 3 次封顶。

### R6（收益 ★★★☆☆ / 改动 ★★）收窄 notifyListeners 的重建面

- 位置：`lib/app/between_us_app.dart:22-58`、`lib/app/app_controller.dart`（98 处）
- 建议（由小到大）：

```dart
// 方案 A（最小）：把"壳层路由无关"的状态拆成独立 notifier
final ValueNotifier<int> unreadCount = ValueNotifier(0);              // 替代 :1794-1798 的 notifyListeners
final ValueNotifier<Uint8List?> coverBytes = ValueNotifier(null);     // 替代 :329/:385/:404/:408

// 方案 B：MaterialApp 只监听路由/主题/语言
//   抽一个 ChangeNotifier（AuthViewState，仅 authStatus/profileCheckInProgress/
//   requiresProfileSetup/requiresRegistrationCompletion/locale/themeMode），
//   AnimatedBuilder 改为监听它；controller 本身交给 AppScope 的 InheritedNotifier。

// 方案 C（顺手）：把 :173-175 的 addPostFrameCallback 从 build 移到 initState
```

- 效果：启动阶段 ≥6 次全量 `MaterialApp` 重建降到 2 次（initializing → authenticated）。

### R7（收益 ★★★☆☆ / 改动 ★）`bootstrap()` 加幂等 + 加超时

- 位置：`lib/app/app_controller.dart:689-739`（被 `lib/main.dart:23` 与 `lib/features/auth/auth_email_flow.dart:104` 两处调用）
- 建议：

```dart
Future<void>? _bootstrapFuture;
Future<void> bootstrap() {
  if (_supabaseReady) return Future.value();                  // 幂等短路
  return _bootstrapFuture ??= _bootstrapInner()
      .whenComplete(() => _bootstrapFuture = null);
}
// _bootstrapInner 内：
await Supabase.initialize(...).timeout(const Duration(seconds: 6));
// catch 里除了置 unauthenticated，还要让 _buildHome 的 initializing 分支有"重试"出口
```

- 效果：消除 3.1 的"重试反而弄坏客户端"；把 2.4 的永久 spinner 变成 6 s 后可见错误页 + 重试。

### R8（收益 ★★☆☆☆ / 改动 ★）前台恢复去抖 + 修未捕获异步错误

- 位置：`lib/app/app_shell.dart:50-58`、`lib/features/home/home_screen.dart:94-101`
- 建议：

```dart
// app_shell.dart:50-58
DateTime? _lastResumeAt;
void didChangeAppLifecycleState(AppLifecycleState state) {
  if (state != AppLifecycleState.resumed || !mounted) return;
  final now = DateTime.now();
  if (_lastResumeAt != null && now.difference(_lastResumeAt!) < const Duration(seconds: 30)) return;
  _lastResumeAt = now;
  unawaited(AppScope.read(context).resumeHomeCover());        // :56 补 unawaited
  unawaited(AppScope.read(context).syncNotificationPreferences());
}

// home_screen.dart:94-101 —— 删掉 :99（已被 app_shell:57 覆盖）
// home_screen.dart:78-87 —— 20s 周期改为"距上次活动 > 60s 才发"，或直接复用 realtime
```

- 效果：单次前台恢复 ~10 次远程 → ~5 次。

### R9（收益 ★★☆☆☆ / 改动 ★★）首屏数据批量拿，去掉同页重复查询

- 位置：`lib/features/home/home_screen.dart:204-208`（`Future.wait([_loadAnniversaries, _loadRecentContent, _loadPartnerActivity])`）
- 现状：`_loadRecentContent` 查 `notes`(:281) 与 `plans`(:287)；`_loadPartnerActivity` 又查 `plans`(:372)、`notes`(:381)、`entry_comments`(:394)。**同一页把 `plans`/`notes` 各查了两次。**
- 建议：

```dart
final notesF = client.from('notes')...;
final plansF = client.from('plans')...;
final (notes, plans) = await (notesF, plansF).wait;   // Dart 3 records
// 结果同时喂给 _recentNote/_recentPlan 与 _partnerActivity
// 更彻底：合一为 rpc('get_home_summary', {p_couple_space_id})，1 次往返
```

- 效果：首屏远程 5 次 → 3 次（RPC 合并后 2 次）。

### R10（收益 ★★☆☆☆ / 改动 ★）把 `retainSpace` 移出门外

- 位置：`lib/app/app_controller.dart:1711`
- 建议：`unawaited(_homeCoverCache.retainSpace(currentSpaceId));`，或在首帧后 `addPostFrameCallback` 触发。安全语义不变（只是延后执行），门内少一次磁盘 IO。

---

## 6. 建议的验收方式（改造后怎么量）

1. **冷启动到首屏可交互**：`flutter run --profile` + `Timeline`，在 `between_us_app.dart:72`（`AppShell` 首次 build）打点，对比 P50/P90。
2. **断网冷启动**：飞行模式 + 强杀，观察是否永久 spinner（R1/R3/R7 后应 ≤ 8 s 或直接出壳层）。
3. **网络调用计数**：包一层 `debugPrint`（沿用现有 `[Supabase]`/`[Realtime]` 前缀），统计一次冷启动 HTTP 条数（现状 ≈ 10~12 条；R1+R2+R9 后 ≈ 5 条）。
4. **单人未配对态挂机 5 分钟**：统计 `get_my_profile` 次数（现状约 100 次 / 5 min；R5 后 ≤ 3 次）。
5. **回前台一次**：统计远程条数（现状 ~10；R8 后 ~5）。

---

## 附录 A：本报告引用的「表 / RPC / Storage」清单

| 类型 | 名称 | 出现位置 |
|---|---|---|
| RPC | `get_my_profile` | `app_controller.dart:1605` |
| RPC | `create_couple_space` | `app_controller.dart:2655` |
| RPC | `get_partner_public_profile` | `app_controller.dart:1650` |
| RPC | `set_couple_cover` | `home_cover_repository.dart:86-89` |
| RPC | `clear_couple_cover` | `home_cover_repository.dart:118-121` |
| Edge Function | `delete-account` | `app_controller.dart:2549-2562` |
| 表 | `couple_memberships` | `app_controller.dart:1630`、`:2678` |
| 表 | `couple_covers` | `home_cover_repository.dart:45-49`、`app_controller.dart:2119` |
| 表 | `notifications` | `app_controller.dart:1802-1821`、`:2087` |
| 表 | `anniversaries` / `notes` / `plans` | `home_screen.dart:224`、`:281`、`:287`、`:372`、`:381` |
| 表 | `entry_comments` | `home_screen.dart:394` |
| 表（realtime 其余） | `couple_spaces`、`couple_space_exit_requests`、`calendar_events`、`cycle_records`、`couple_cover_photos` | `app_controller.dart:1992`、`:2026`、`:2043`、`:2108`、`:2133` |
| Storage | `home_covers` bucket（`homeCoverBucket`） | `home_cover_repository.dart:40`、`:71-80`、`:131` |
| Storage | `note-images` bucket | `data/note_image_storage.dart:9` |

## 附录 B：本次审计读过的文件

`lib/main.dart`、`lib/app/between_us_app.dart`、`lib/app/app_shell.dart`、`lib/app/app_controller.dart`（全文 2852 行）、`lib/app/supabase_config.dart`、`lib/data/{local_settings_store,home_cover_cache,home_cover_repository,cover_album_cache,cover_album_repository,cover_upload_queue,local_snapshot_cache}.dart`、`lib/features/notifications/{local_notification_service,notification_preferences_sync}.dart`、`lib/features/home/{home_screen,cover_album_controller,light_interactions_controller}.dart`（节选）、`pubspec.yaml`。
