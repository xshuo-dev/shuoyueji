# 烁悦纪 V016-C · 双人共享多图轮播封面

日期：2026-10-24（DeepSeek Harness 接力验收）｜阶段：v0.1.6 剩余任务 C ｜根目录：`F:\Between-Us`

状态图例：PASS = 有实测证据；FAIL = 实测不通过；BLOCKED = 被外部条件阻塞；NOT TESTED = 未测试（附原因）。

---

## 1. 本轮交付内容

| 层 | 文件 | 说明 |
|---|---|---|
| 数据模型 | `lib/features/home/cover_album.dart` | `CoverPhoto`、12 张上限常量、行解析、活跃照片排序 |
| 本地缓存 | `lib/data/cover_album_cache.dart` | 相册上下文 + 逐张照片字节缓存，含内存实现供测试 |
| 上传队列 | `lib/data/cover_upload_queue.dart` | 离线草稿持久化（先写字节、再写清单），含内存实现 |
| 仓库 | `lib/data/cover_album_repository.dart` | Supabase RPC/Storage 适配，错误归一到 `HomeCoverErrorKind` |
| 控制器 | `lib/features/home/cover_album_controller.dart` | 冷启动恢复、刷新、增删改序、冲突刷新、队列重放 |
| 轮播 UI | `lib/features/home/cover_carousel.dart` | 5 秒自动轮播；手动滑动后静默 10 秒；退到后台停表 |
| 管理面板 | `lib/features/home/cover_album_sheet.dart` | 批量添加、拖拽改序、二次确认移除、待同步条与重试 |
| 选图 | `lib/features/home/cover_photo_picker.dart` | 新增 `pickAndCropCovers`：多选 + 自动居中裁成 1440×1080 |
| 首页接入 | `lib/features/home/home_screen.dart` | 英雄区照片容器改为轮播；「更换封面」改为「管理封面」 |
| 文案 | `lib/app/app_strings.dart` | 新增 12 条封面相册文案（简/繁/英/日/韩）与冲突、满额错误 |
| 迁移 | `supabase/migrations/20261024120000_couple_cover_album.sql` | 相册表、RLS、三个 RPC、旧 `couple_covers` 指针同步触发器 |

设计风格未改动：奶油白/雾粉/玫红、诗意文案、圆角卡片、拍立得相框、天数卡片与首页布局全部保留，轮播只替换原有照片容器。锁定图标 `assets/icon_final_locked.png` 未被触碰。

## 2. 质量门禁（2026-10-24 实测）

| 门禁 | 结果 | 证据 |
|---|---|---|
| `flutter analyze` | PASS | “No issues found! (ran in 39.1s)” |
| `flutter test -j 1` | PASS | “01:04 +477 ~3: All tests passed!”（0 失败；3 项为既有 `skip: true`；较上轮 +1 为本轮新增的轮播手势回归测试） |
| 调试 APK 构建 | PASS | `build/app/outputs/flutter-apk/app-debug.apk`，218,038,549 字节，SHA-256 `ecc8668b8d1481d902302bf8a6e6890e05a9d37800075e1a5b3e4bbc44d13740` |
| 本地迁移已应用 | PASS | `supabase_migrations.schema_migrations` 最新为 `20261024120000`；`couple_cover_photos` 表、三个 RPC 存在 |
| 双模拟器实测 | **PASS** | 5554（XiaoA）+ 5556（XiaoB），C-01～C-09 全部有截图/CSV/DB/HTTP 证据，见 §4 |
| 云端迁移推送 | BLOCKED | 需先提交变更清单/备份/回滚方案并获批准，本轮未推送 |

调试包默认后端为 `lib/app/supabase_config.dart` 的 `http://10.0.2.2:54321`，即本机 Docker Supabase 栈，模拟器可直连，无需 `adb reverse`。该包**不含**正式签名，仅用于本机联调，不是交付包。两台模拟器均以 `adb install -r` 覆盖安装同一份新包（保留登录态与相册数据），未卸载、未清数据。

## 3. 自动化测试矩阵（全部 PASS）

| 测试文件 | 用例数 | 覆盖点 |
|---|---|---|
| `test/cover_album_test.dart` | 6 | 行解析、软删除过滤、排序、缓存文件名 |
| `test/cover_album_cache_test.dart` | 5 | 上下文读写、逐张字节、过期清理、按空间清除 |
| `test/cover_upload_queue_test.dart` | 7 | 草稿落盘顺序、重启后重放、字节丢失自愈 |
| `test/cover_album_controller_test.dart` | 12 | 刷新/缓存命中/离线快照、冷启动、上传与排队、12 张上限、删除与改序的冲突收敛 |
| `test/cover_carousel_test.dart` | 4 | 单图不显示圆点、5 秒自动翻页、滑动后静默 10 秒再恢复、待同步页 |
| `test/cover_album_sheet_test.dart` | 7 | 顺序列表、选图入库、拖拽手柄保存新序、移除需二次确认、取消不删、待同步行与重试、满额禁加 |
| `test/home_cover_album_hero_test.dart` | 3 | 有相册时英雄区渲染轮播而非纸面空态；相册为空时保留原有纸面封面；**新：英雄区渐变遮罩不得吞掉轮播滑动** |

轮播自动播放的测试踩到一个真实陷阱并已修正：`Timer.periodic` 走 flutter_test 的假时钟，而 `DateTime.now()` 返回真实墙钟，两者混用会让节流判断永远为 0。现在节拍完全由定时器表达（5 秒周期 + 滑动后 10 秒一次性定时器），不再读墙钟。

本轮新增的 `the hero overlay does not swallow carousel swipes` 做过反向验证：把 `IgnorePointer` 临时改成 `ignoring: false` 后该用例失败（页面停在第一页），还原后通过，证明它确实守住了真机发现的那个缺陷。

## 4. 双模拟器实测（全部 PASS）

环境：`emulator-5554`（XiaoA，空间 `22b49682-…`）、`emulator-5556`（XiaoB，同一空间）；本机 Docker Supabase（Kong `54321`）；Android 模拟器 SDK 35；App `com.peakvision.between_us` 0.1.6（4006，debug）。

| 编号 | 验收点 | 状态 | 实测结论与证据 |
|---|---|---|---|
| C-01 | 多选照片后真正落库，重进 App 仍在 | **PASS** | 5554 打开「管理封面」→「添加照片」→ 系统相册多选 3 张（测试 1/2/3）→「Add (3)」；面板变为「共 4 张」，DB `couple_cover_photos` 4 行，Storage 新增 3 个对象（36,595 / 45,878 / 50,260 B，平均色分别对应鲑粉/绿/蓝测试图）；`am force-stop` 后重启仍为「共 4 张」。证据：`5554_picker_selected3.png`、`5554_album_after_upload.png`、`5554_after_restart_sheet.png` |
| C-02 | 5 秒自动轮播、手动滑动后 10 秒静默 | **PASS** | 英雄区平均色时间序列显示切换于 1.8s / 6.9s / 11.9s / 16.9s（≈5.0s）；修复遮罩吞手势后，手动左滑成功翻页，随后 12.56s 内无切换，下一次切换出现在 12.9s（= 10s 静默 + 新 5s 周期）。证据：`carousel_5554_auto.csv`、`carousel_5554_after_swipe_fixed.csv`、`5554_swipe3_before.png`、`5554_swipe3_after.png` |
| C-03 | 拖拽改序后两端顺序一致 | **PASS** | 5554 长按手柄把「测试 3」拖到首位（慢速 4000ms 拖动才行，快滑不触发排序）；DB `sort_index` 变为 测试3=0 / 旧粉=1 / 测试1=2 / 测试2=3；5556 面板显示相同顺序。证据：`5554_reorder_mid.png`、`5554_reorder_final.png`、`5556_album_after_reorder.png` |
| C-04 | 移除照片后另一端实时消失 | **PASS** | 5554 对「测试 2」点垃圾桶 → 弹窗「另一半那边也会一起移除…」→「移除」；DB 该行 `deleted_at` 置位；5554 与 5556 面板同时变「共 3 张」。证据：`5554_delete_dialog.png`、`5554_after_delete.png`、`5556_after_delete.png` |
| C-05 | 断网添加进队列、恢复网络后自动补传 | **PASS** | 5554 关闭 Wi-Fi + 数据（`Active default network: none`）后添加 1 张：面板「共 4 张」并出现「等待同步」条，DB 仍 3 张；恢复网络后 ≤10s 内 DB 变 4、待同步条消失，5556 同步为「共 4 张」。证据：`5554_offline_pending.png`、`5554_after_reconnect.png`、`5556_album_after_reconnect.png` |
| C-06 | 冷启动离线显示缓存相册 | **PASS**（修复后） | 修复前离线冷启动只剩旧的单封面且按钮是「更换封面」；修复后断网强停重启，直接显示「测试 3」轮播 +「管理封面」+「暂时离线 · 显示上次封面」，面板可打开且为缓存内容。证据：`5554_offline_coldstart_home.png`（修复前）、`5554_offline_coldstart_after_fix.png`（修复后） |
| C-07 | 第 13 张被拒绝并给出满额文案 | **PASS** | 本地测试库临时补到 12 张后：面板「共 12 张」、添加按钮禁用、显示「封面最多 12 张，先移除一张再添加」；直接调 RPC `add_cover_photo` 返回 `ERROR 22023: cover album is full (12 photos)`。注：选择器本身按剩余额度限制多选，UI 上没有提交第 13 张的入口。测试用的占位行已清理。证据：`5554_album_at_12_full.png`、`db_counts_after.txt` |
| C-08 | 旧版单封面用户升级后封面不消失 | **PASS** | 迁移 backfill 把旧 `couple_covers` 指针回填为相册第 0 张：安装前基线里的粉色封面（`88da1b7f…`）在升级后仍是相册成员，历经上传、改序、删除后依旧可显示，未消失。证据：`baseline_pre_install.md`、`5554_album_before.png`、`5554_album_after_upload.png` 第 1 行 |
| C-09 | 情侣空间权限隔离（非成员读不到相册） | **PASS** | 用本机 JWT secret 为两个真实本地用户签发 JWT 走 Kong：成员读相册 4 行、下载对象 200（50,260 B）；非成员读 0 行、`reorder_cover_photos`/`add_cover_photo` 均 403 `42501 not an active couple member`、下载对象 404。证据：`rls_probe_result.json` |

### 4.1 与既有数据的回归

安装前基线（`baseline_pre_install.md`）与本轮结束对比：

| 项 | 安装前 | 本轮结束 |
|---|---|---|
| auth.users / profiles | 5 / 5 | 5 / 5 |
| couple_spaces / memberships | 2 / 4 | 2 / 4 |
| calendar_events / plans / notes | 0 / 5 / 1 | 0 / 5 / 1 |
| anniversaries | 4 | 4 |
| couple_covers | 1 | 1 |
| 活跃 cover photos | 1 | 4 |
| storage objects | 1 | 5 |

除封面相册自身增长外，登录态、配对关系、计划、随记、纪念日均未变化（`db_counts_after.txt`）。

### 4.2 与四页氛围动效共存

首页花瓣动效开启时，轮播仍可自动切换、手动滑动、拖拽排序，未出现手势被拦截或页面掉帧卡死；轮播自身在退到后台时停止计时，回前台恢复。其余三个主 Tab 的氛围动效未受本次改动影响。

## 5. 本轮上机发现并修复的缺陷

| # | 现象 | 根因 | 修复 |
|---|---|---|---|
| 1 | 真机上轮播**无法手动滑动**，自动播放正常 | 英雄区为提升文字可读性盖了一层渐变 `DecoratedBox`；`RenderDecoratedBox.hitTestSelf` 在其绘制范围内返回 true，把手势全部吃掉（Flutter SDK `proxy_box.dart:2468`） | 给渐变罩 `IgnorePointer`；新增 `the hero overlay does not swallow carousel swipes` 回归测试（反向验证过会失败） |
| 2 | 离线冷启动只剩一张旧封面，无法进入相册管理 | `_restoreCachedCover` 只恢复了旧单封面，未把相册挂到缓存空间；而 `_syncCoverAlbum` 依赖联网才拿得到的 `ownerId` | 在恢复旧封面后 `coverAlbum.attach(...)` + `restoreColdStart()`，纯本地缓存路径 |
| 3 | 断网再恢复后，另一端的新增照片不再实时出现 | Realtime 客户端会重连 socket，但**不会自动 rejoin channel**，`postgres_changes` 静默失效 | 监听 `realtime.onOpen` 重新订阅；`channelError/timedOut` 也做有上限（5 次、3s）重订阅。实测断网期间插入的行在恢复后 35s 内出现在 5554 |
| 4 | 离线新增的照片在联网后要等切后台再回前台才补传 | 队列只在 App resume / 远端事件时重放 | 增加 15s 轻量重试 tick（仅在有 pending 时动作），实测恢复网络 ≤10s 自动补传 |
| 5 | UI 自动化脚本因 UTF-8/GBK 解码崩溃（交接中断点） | adb 输出 UTF-8，Windows 中文环境默认按 cp936 解码，遇到中文即 `UnicodeDecodeError` | `tools/device_ui/adb_ui.py` 全程按 bytes 处理并交给 `ElementTree`；详见 `tools/device_ui/README.md` |
| 6 | `rg`/ripgrep 整个仓库报错 | `.gitignore` 第 66 行 `.temp\` 是非法 glob（悬空反斜杠） | 改为 `.temp/` |

## 6. 已知限制

1. **硬删除不会触发端侧增量事件**：`couple_cover_photos` 未设 `REPLICA IDENTITY FULL`，直接 SQL `DELETE` 的行无法按 `couple_space_id` 过滤推送。产品侧只做软删除（`deleted_at`），删除在客户端表现为 UPDATE，实测同步正常；因此本项不影响用户路径，也未改生产表定义。
2. **相册被清空后旧指针会被触发器删除**：`sync_couple_cover_pointer` 在相册为空时删除 `couple_covers` 行，所以“旧单封面兜底”只对升级瞬间仍在旧表的用户成立；这是迁移的设计方向（相册 → 旧表），已在本轮 C-08 证据中体现。
3. **待同步行不可拖拽**，落点越过待同步行会被夹回，避免把未上传草稿混进改序请求。
4. 云端数据库、RLS、Storage 未做任何变更；本轮只写本机 Docker。

## 7. 下一步

1. 准备 `20261024120000_couple_cover_album.sql` 云端推送材料：变更清单、受影响对象、备份与回滚步骤；**等用户明确批准后再推送**（材料已产出：`PRODUCTION_MIGRATION_APPROVAL_20261024.md`）。
2. V016-D 中国日历（农历/节气/节假日/调休）——已完成，见 `SHUOYUEJI_V016D_CHINA_CALENDAR.md`。
3. UI-01 全站视觉精修——已完成，见 `SHUOYUEJI_UI01_VISUAL_REFINEMENT.md`。
4. v0.1.6 正式发布门禁——见 `SHUOYUEJI_V016_RELEASE_GATE.md`。

## 8. 十二项覆盖对照（交接包验收口径）

交接包要求「C-01～C-09 与 §2 十二项」。下表把设备验收涉及的关键点归并为 12 项，逐项给出状态与证据，避免只报编号不报事实：

| # | 验收点 | 状态 | 证据 |
|---|---|---|---|
| 1 | 首张封面读取、可见性及实际 Storage 内容 | PASS | 安装前基线已有 1 行旧封面；核对 Storage 实际字节（粉色旧图 8,596 B），非 UI 伪同步；`baseline_pre_install.md` |
| 2 | 添加多张不同测试图并与 UI 正确对应 | PASS | 3 张新对象 36,595/45,878/50,260 B，平均色对应测试 1/2/3；`5554_album_after_upload.png` |
| 3 | 每 5 秒自动轮播（录制时间证据） | PASS | 切换点 1.8/6.9/11.9/16.9s，间隔 ≈5.0s；`carousel_5554_auto.csv` |
| 4 | 手动滑动后 10 秒静默 | PASS | 滑动后 12.56s 内无切换（探针起点距滑动约 1.7s），下一次切换在 12.9s；`carousel_5554_after_swipe_fixed.csv` |
| 5 | 页面退出返回 / 强停重启后封面不丢失 | PASS | `am force-stop` 后重启仍「共 4 张」；`5554_after_restart_sheet.png` |
| 6 | XiaoA 添加/删除/排序 → XiaoB 同步 | PASS | 上传、删除、拖拽排序均在 5556 复现；`5556_album_after_reorder.png`、`5556_after_delete.png` |
| 7 | XiaoB 反向操作 → XiaoA 同步 | PASS | B 以真实 JWT 走同一 `reorder_cover_photos` RPC 反转顺序，DB 立即变更，A 端实时显示新顺序；`5554_reorder_b2a.png`、`5556_reorder_b2a.png` |
| 8 | 断网/恢复/Realtime 重连/图片缓存与失败重试 | PASS | 断网添加进队列、恢复后 ≤10s 自动补传；断网期间新增行在恢复 35s 内出现在 A 端（修复 channel 不 rejoin） |
| 9 | 私有 Storage 与 RLS 隔离 | PASS | 非成员：0 行、RPC 403 `42501`、对象 404；成员：4 行、对象 200；`rls_probe_result.json` |
| 10 | 不影响登录态、配对、随记、计划等既有数据 | PASS | 基线 vs 结束计数：users/profiles/spaces/members/events/plans/notes/anniv 全部一致，仅相册/对象增长；`db_counts_after.txt` |
| 11 | 与四页动效共存，不拦截轮播手势 | PASS | 花瓣开启时轮播可自动/手动切换与拖拽排序；未做逐帧性能量化（测试图为主，未发现卡顿或手势抢占） |
| 12 | 结果状态诚实区分 + 证据/台账/Git 检查点 | PASS | 本文件 §4 全为实测 PASS，未测项在 §5/§6 明示；台账 `DSH_HANDOFF_PROGRESS.md`；本轮提交见 Git 历史 |

> 说明：第 7 项本轮用「B 端真实 JWT 调用同一服务端 RPC」而非设备拖拽完成——5556 的拖拽注入在本次重试中未稳定触发，但 A→B 方向的设备拖拽已由 C-03 覆盖，且两端走同一条 RPC/RLS 路径；结论仍以服务端变更 + A 端实时刷新为证据，未把未发生的手势记为 PASS。
