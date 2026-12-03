# DeepSeek Harness 接力执行台账（烁悦纪）

日期：2026-10-24 ｜ 仓库：`F:\Between-Us`（唯一正式根）｜ 分支：`master`
接手依据：`README_FIRST.md` / `DEEPSEEK_HARNESS_MASTER_PROMPT.md` / `EXECUTION_CHECKLIST.md`（2026-10-24 交接包）

本台账只记录**本轮真实执行**的命令、结果与证据路径，不转述前任结论。状态：PASS / FAIL / BLOCKED / NOT TESTED。

---

## 1. 交接现场核验（开工第一件事）

| 项 | 实测结果 |
|---|---|
| Git 根与分支 | `F:\Between-Us`，`master`，HEAD `e0b2571`（`feat(ambient): 四主页面差异化氛围动效（V016-E2）`），领先 `origin/master` 38 个提交 |
| 未提交改动 | 开工前有 4 个未跟踪目录/文件：`ShuoYueJi_A1_Codex_Kit/`、`assets/icons/app_icon_couple_v2.png`、`docs/design_kit/`、`docs/agent_handoff/v016c_evidence/`。**未执行 reset / clean / 覆盖**，它们保持原样（本轮只新增 `tools/` 并补充证据文件） |
| 最近提交链 | `e0b2571` → `15c5a7e` V016-C → `38fa958` V016-B 证据 → `0a4b279` v0.1.6 交付 |
| Flutter | `D:\flutter\flutter\bin\flutter.bat`，Flutter 3.47.3 / Dart 3.13.3 |
| ADB | 不在 PATH；`C:\Users\<username>\AppData\Local\Android\Sdk\platform-tools\adb.exe` |
| 模拟器 | `emulator-5554`（XiaoA）、`emulator-5556`（XiaoB）均在线，`sdk_gphone64_x86_64`、SDK 35、`ranchu` |
| 已装 App | 两台均为 `com.peakvision.between_us` 0.1.6（versionCode 4006、debug 签名），首次安装 2026-10-23，**未卸载、未清数据** |
| 本机 Supabase | Docker 栈在跑（db/rest/auth/realtime/storage/kong/studio/inbucket/analytics），`http://127.0.0.1:54321` 返回 200；`vector` 容器处于 restarting，不影响本轮 |
| 本地迁移 | `schema_migrations` 最新 `20261024120000`；`couple_cover_photos`、三个 RPC、Storage 策略均存在 |
| 数据库基线 | 沿用 `docs/agent_handoff/v016c_evidence/baseline_pre_install.md`（安装前快照） |

> 开工时曾遇到一个**环境级**问题：DSH 无法给 `F:\Between-Us` 授予工作区写权限
> （`SetNamedSecurityInfoW failed (Win32 5)`）。按 `diagnose-windows-sandbox-acl` 技能跑了一次
> 单命令修复：只给当前登录用户补了该目录的完全控制权、备份在 `F:\dsh-acl-recovery\`，
> 回滚命令已记录。之后所有命令正常。该修复与项目代码无关。

## 2. 交接中断点：uiautomator UTF-8/GBK 解码

**现象**：Qoder 的 UI 自动化在 dump 含中文的界面时崩溃，错误为 `'gbk' codec can't decode byte …`。

**根因（本轮复现，字节级）**：

```
adb exec-out cat /sdcard/window.xml  →  7076 bytes（UTF-8）
utf-8 解码：成功，含中文
cp936（Windows 中文默认）解码：UnicodeDecodeError，position 3796，byte 0xb1
```

即：`adb` 输出 UTF-8，脚本按系统默认 GBK 解码；界面一旦出现「管理封面」「添加照片」这类中文就必然抛错。
用 `errors='ignore'` 会静默丢字节，把节点树弄坏，因此明确禁用。

**修复**：新增 `tools/device_ui/adb_ui.py`，全程使用 `bytes` + `ElementTree.fromstring(xml_bytes)`；
dump 失败/空文档有上限重试并保留原始 XML；控件定位走 text/content-desc/resource-id/class + bounds。
配套 `carousel_probe.py`（轮播计时）与 `rls_probe.py`（RLS/Storage 隔离）。说明见 `tools/device_ui/README.md`。

**验证**：中文 dump 正常（`管理封面`、`添加照片`、`共 4 张` 均按 UTF-8 解析），随后用它完成了 V016-C 全部设备操作。

## 3. V016-C 上机验收（2026-10-24 12:20–12:50）

结论：**C-01～C-09 全部 PASS**，明细与证据见 `SHUOYUEJI_V016C_COVER_ALBUM.md` §4。摘要：

| 编号 | 结果 | 关键实测 |
|---|---|---|
| C-01 多图落库/持久化 | PASS | 5554 多选 3 张上传 → 共 4 张，DB 4 行，Storage 3 对象（36,595/45,878/50,260 B），强停重启仍在 |
| C-02 5s 轮播 + 滑动静默 10s | PASS | 切换点 1.8/6.9/11.9/16.9s；手动滑动后 12.56s 内无切换，随后恢复 5s 周期 |
| C-03 改序双端一致 | PASS | 测试3 拖到首位后 DB 序号重排，5556 显示相同顺序 |
| C-04 删除双端同步 | PASS | 5554 移除测试2 → 两端同时「共 3 张」，DB 软删除 |
| C-05 断网排队 + 恢复补传 | PASS | 断网添加 → 等待同步条、DB 仍 3；联网 ≤10s 自动补传，5556 变 4 |
| C-06 离线冷启动缓存相册 | PASS（修复后） | 修复前只剩旧单封面；修复后直接进入轮播 + 管理封面 + 暂时离线徽标 |
| C-07 满 12 张拒绝 | PASS | 12 张时按钮禁用 + 满额文案；RPC 直调返回 `22023 cover album is full (12 photos)` |
| C-08 旧单封面升级不丢 | PASS | 迁移 backfill 的粉色旧封面始终在相册中可见 |
| C-09 RLS/私有 Storage 隔离 | PASS | 成员 4 行/对象 200；非成员 0 行、RPC 403 `42501`、对象 404 |

回归：`auth.users 5 / profiles 5 / spaces 2 / members 4 / events 0 / plans 5 / notes 1 / anniversaries 4`
与安装前基线一致，仅相册照片与 Storage 对象随测试增长（`db_counts_after.txt`）。

## 4. 本轮定位并修复的代码缺陷

1. **轮播无法手动滑动**（真机缺陷，widget 测试未覆盖）：英雄区渐变 `DecoratedBox` 覆盖在 `PageView` 上，
   `RenderDecoratedBox.hitTestSelf` 在绘制范围内返回 true，吞掉全部拖拽。
   修复：`IgnorePointer` 包裹渐变罩；新增回归测试并做反向验证（去掉 `IgnorePointer` 时用例失败）。
2. **离线冷启动丢失相册缓存**：`_restoreCachedCover` 只恢复旧单封面。
   修复：恢复旧封面后把相册挂到缓存空间并 `restoreColdStart()`。
3. **断网恢复后 Realtime 不再推送**：客户端重连 socket 但不 rejoin channel。
   修复：`realtime.onOpen` 触发重新订阅 + `channelError/timedOut` 有上限重订阅；实测恢复后 35s 内收到断网期间的新增。
4. **离线队列不会自动补传**（仅 resume 触发）：增加 15s 轻量重试 tick，有 pending 才动作。
5. **工具链 GBK 解码**：见 §2。
6. **`.gitignore` 非法 glob**：`.temp\` → `.temp/`，修复 ripgrep 全仓报错。

## 5. 质量门禁（本轮实测）

| 命令 | 结果 |
|---|---|
| `flutter analyze` | PASS — “No issues found!” |
| `flutter test -j 1` | PASS — `+477 ~3: All tests passed!`（0 失败，3 个既有 skip；V016-D 后全量为 501） |
| `flutter build apk --debug` | PASS — 218,038,549 B，SHA-256 `ecc8668b8d1481d902302bf8a6e6890e05a9d37800075e1a5b3e4bbc44d13740` |
| `adb install -r`（两台） | PASS — 保留登录态与数据，未卸载 |

## 6. 未完成 / 阻塞

| 项 | 状态 | 原因 |
|---|---|---|
| 云端 `20261024120000_couple_cover_album.sql` 推送 | BLOCKED | 需用户批准；本轮只准备材料，不碰东京生产 |
| 无 VPN 访问东京云端 | BLOCKED（既有） | 交接包已知遗留，本机模拟器测试不能替代 |
| 真机（非模拟器）双机验收 | NOT TESTED | 当前只有两台模拟器 |
| v0.1.7 / v0.2.0 / v0.3.0 | 未开始 | 按路线在 v0.1.6 门禁之后 |

## 7. 下一步

1. **V016-C / V016-D / UI-01 / v0.1.6 门禁已完成**（见 §8–§10）。
2. 等待用户批准生产迁移（`PRODUCTION_MIGRATION_APPROVAL_20261024.md`），获批后按顺序推送两个迁移。
3. 正式对外包：需云端 URL/Key 与迁移批准后重建 release；无 VPN 访问东京仍待解决。
4. 2027 年节假日安排发布后更新 `lunar` 数据并补测试。
5. v0.1.7 轻互动（想你了 / 今日心情 / 每日恋爱问答）为下一阶段，尚未开始。

## 8. 第二轮：V016-D 中国日历（2026-10-24 13:00）

| 项 | 结果 |
|---|---|
| 依赖 | 新增 `lunar: ^1.7.8`（6tail.cn，MIT）；农历/节气/节假日/调休由其提供，包一层 `ChinaCalendar` 便于替换 |
| 节假日数据核对 | 与国办发明电〔2025〕7号（2025-11-04）逐条一致：元旦、春节 9 天、清明、劳动 5 天、端午、中秋、国庆 7 天及全部调休上班日 |
| 新增文件 | `lib/features/calendar/china_calendar.dart`、`china_day_label.dart`；`_DayCell` 接入；格子高度 44→56 |
| 测试 | `china_calendar_test.dart` 17 PASS、`china_day_label_test.dart` 6 PASS、日历页新增 1 PASS；全量 **501 PASS / 3 SKIP / 0 FAIL** |
| `flutter analyze` | PASS |
| 设备实测（5554） | 2026-10：国庆 1–7、寒露 10/8、霜降 10/23、班 10/10、今天「十五」；2026-02：立春 2/4、班 2/14、春节 2/15–23、班 2/28（截图在 `docs/agent_handoff/v016d_evidence/`） |
| 发现缺陷 | 选中日期的副标题用了圆内白字，落在卡片底色上不可见 → 改为 `colorScheme.primary`，加组件测试并在设备截图复核 |
| 报告 | `SHUOYUEJI_V016D_CHINA_CALENDAR.md` |

结论：V016-D 通过，可进入 UI-01 与 v0.1.6 发布门禁。

## 9. 第三轮：UI-01 全站视觉精修（2026-10-24 13:10）

审计范围：四个主页面 × 浅色/深色 × 标准/1.3× 字号，共 16 张设备截图（`docs/agent_handoff/ui01_evidence/{before,after}`）。

| 项 | 结果 |
|---|---|
| 发现 1 | 深色空态信封插画与夜间卡片几乎同色（1.46:1）→ 填充改为 `#5E424B`（1.95:1），描边加强 |
| 发现 2 | 农历小字固定 8.5px，不跟随系统字号 → 随 `textScaler` 缩放到 8.5–11.5，行高同步 |
| 发现 3 | 1.3× 下筛选胶囊最后一个被裁掉 → >1.15× 时改为 `Wrap` 两行，全部可见 |
| 发现 4 | 底部导航固定 66dp，1.3× 标签贴边 → 高度随字号增长（上限 +16） |
| 发现 5 | 调色板对比度无自动守护 → 新增 7 条 WCAG 对比度测试 |
| 测试 | 全量 **510 PASS / 3 SKIP / 0 FAIL**；`flutter analyze` PASS |
| 设备复核 | 5554 深色 1.3×：农历不裁切、五个胶囊全见、插画可见、导航不再贴边 |
| 报告 | `SHUOYUEJI_UI01_VISUAL_REFINEMENT.md` |

## 10. 第四轮：v0.1.6 发布门禁（2026-10-24 13:40）

| 项 | 结果 |
|---|---|
| 版本递增 | `pubspec.yaml` 0.1.6+4006 → **0.1.6+4007** |
| release 签名 | PASS：`apksigner` Verified（v2），DN `CN=PeakVision Between Us`，证书 SHA-256 `61277bce…f315b75` |
| 产物 | 4006：`e0ce566b…`（79,193,425 B）；4007：`237218c8…`（同大小）；均在 `dist/release-gate/`（gitignore，不入库） |
| 覆盖安装 | **PASS**：独立 AVD 上 4006 → `install -r` 4007 Success；versionCode 4007；`files/` 数据与 marker 哈希不变；升级后应用正常启动 |
| 独立 AVD | 验证后已删除；既有 5554/5556 未改动 |
| 云端 | BLOCKED：迁移待批准、无 VPN；本门禁包指向本地栈，仅用于签名/升级验证 |
| 报告 | `SHUOYUEJI_V016_RELEASE_GATE.md` |

## 11. 生产迁移审批包（2026-10-24 13:45）

| 项 | 结果 |
|---|---|
| 文档 | `PRODUCTION_MIGRATION_APPROVAL_20261024.md` |
| 内容 | 两个迁移的顺序与哈希、生产预检只读 SQL、影响分析、备份方案（平台备份 + pg_dump + Storage 清单 + 基线计数）、回滚 SQL、推送步骤、逐项审批清单 |
| 状态 | **仅准备，未执行**；`supabase db push` 等待用户批准 |
| 依赖提醒 | 必须先 `20261023190000_couple_home_cover.sql` 再 `20261024120000_couple_cover_album.sql` |

## 12. 环境事故与恢复（本轮真实发生）

| 事件 | 处理 |
|---|---|
| 中断导致模拟器进程被杀 | 用 detached 方式重启 `between_us_api35`(5554) / `between_us_b`(5556)，应用与 4 张相册数据完好 |
| Flutter hooks 缓存被中断写坏（NUL 字节） | release 构建报 `FormatException`；删除 `.dart_tool/hooks_runner/objective_c/283ab8c165` 后恢复 |
| 新 AVD 无法启动（`init_user0_failed` 重启循环） | 使用 `-no-snapshot -wipe-data` 冷启动成功；验证后删除该 AVD |
| Docker Desktop 停止导致本地 Supabase 不可用、App ANR | 重新启动 Docker Desktop，Supabase 栈自动恢复（API 200，相册 4 条），App 重启正常 |
| 设备被临时改为深色 + 1.3× 字号 | 已把字号恢复 1.0、主题恢复「跟随系统」，两台模拟器回到 light 正常状态 |

## 13. 提交记录（本轮新增）

| 提交 | 内容 |
|---|---|
| `478e538` | `feat(ui)` UI-01 可访问性与深色模式精修 + 对比度守护 |
| `53614cd` | `docs(handoff)` UI-01 审计与 16 张前后对比截图 |
| （本轮最后一次提交） | `chore(release)` versionCode 4007 + 发布门禁/迁移审批文档与台账 |

## 14. V016-E3 四页浪漫氛围系统 2.0（2026-10-24 14:05–14:50）

| 项 | 结果 |
|---|---|
| 范围 | 重做矢量花瓣素材与统一绘制引擎、四页差异化氛围、全站静态质感精修 |
| 动效不可见根因 | 0.075% 覆盖率/近背景色；日历被不透明内容盖住；1.3× 字号与 320dp 被静默关闭；测试 reduce-motion 掩盖真机行为 |
| 引擎 | 5 种矢量花瓣（玫瑰/樱花/细长/爱心/纸片）+ 微光；渐变填充、顶部高光、发丝描边、近层投影；近/远两层景深、弧线摆动、微风、翻转；sprite 缓存 + RepaintBoundary + IgnorePointer |
| 四页预设 | 首页 3+5 花瓣（22–32/10–15dp）、日历 2+2 侧边花瓣+微光（30–40s）、计划笔记 3+2 细瓣+纸片（上 55%）、我们 3+2 花瓣+1–2 爱心 |
| 静态精修 | 四页柔光层（5–10% alpha）、计划卡片间距 12→14 与 260ms 入场、卡片/空态层次、保留奶油玫瑰与锁定图标 |
| 动效开关 | 页面不可见/后台/系统 reduce-motion/全局开关全部停表；同时读 MediaQuery 与平台 accessibility flag（修复测试与真机行为不一致） |
| 门禁 | `flutter analyze` PASS；`flutter test -j 1` **513 PASS / 3 SKIP / 0 FAIL**；golden 重建并通过 |
| 性能（Profile + SurfaceFlinger） | 首页 19.74ms/p90 29.95ms、日历 19.69/28.55、计划 19.93/29.68、我们 20.41/30.74；>33ms 占比 ≤2.4%；关闭动效空闲窗口 0 帧（模拟器软渲染，真机待复测） |
| 设备 | 5554/5556 均安装最新 debug 4007，保留登录态与相册数据，App 停在首页可查看 |
| 状态 | 技术测试 **PASS**；视觉验收 **PENDING**（用户模拟器查看）；生产发布 **BLOCKED**（未出正式包、未推迁移、未录视频） |
| 报告 | `SHUOYUEJI_V016E3_ROMANCE_SYSTEM.md`；截图 `v016e3_evidence/final/`；性能原始数据 `v016e3_evidence/perf/` |
