# P1 仓库内容与开源质量审计

- 审计时间：2026-12-03 11:25–11:35 (UTC+8)
- 审计范围：README（中/英）、`docs/`、`assets/`、`lib/`、`test/`、`supabase/`、`.gitignore`

---

## 1. README 审计

### 1.1 修复前结构

| 文件 | 行数 | 章节数 |
|---|---|---|
| `README.md` | 143 | 10 |
| `README.zh-CN.md` | 120 | 10 |

缺失项目展示必需项：**项目结构、环境配置示例、已知限制、贡献说明**。

### 1.2 修复后结构

| 文件 | 行数 | 章节数 |
|---|---|---|
| `README.md` | 210 | **13** |
| `README.zh-CN.md` | **179** | **13** |

章节一一对应：

| # | English | 中文 |
|---|---|---|
| 1 | Screenshots | 界面预览 |
| 2 | Product Focus | 产品焦点 |
| 3 | Planned Tech Stack | 计划技术栈 |
| 4 | Current Status | 当前状态 |
| 5 | Current MVP Definition | 当前 MVP 定义 |
| 6 | Shared Foundation Rules | 共享基础规则 |
| 7 | Backlog Modules | 暂缓的模块 |
| 8 | **Project Structure** ← 新增 | **项目结构** ← 新增 |
| 9 | **Local Setup** ← 新增 | **环境配置** ← 新增 |
| 10 | **Known Limitations** ← 新增 | **已知限制** ← 新增 |
| 11 | **Contributing** ← 新增 | **贡献说明** ← 新增 |
| 12 | Working Docs | 工作文档 |
| 13 | License | 许可证 |

### 1.3 新增内容的事实核对

所有新增内容均与代码实际状态一致，未虚构功能：

| 声明 | 核对依据 |
|---|---|
| Dart SDK `^3.12.0` | `pubspec.yaml` → `environment.sdk: ^3.12.0` ✅ |
| 版本 `0.8.0+8000` | `pubspec.yaml` → `version: 0.8.0+8000` ✅ |
| `SUPABASE_URL` | `lib/app/supabase_config.dart` → `String.fromEnvironment('SUPABASE_URL')` ✅ |
| `SUPABASE_ANON_KEY` | 同上 ✅ |
| Debug 回退 `http://10.0.2.2:54321` | 同上 → `defaultValue: kReleaseMode ? '' : 'http://10.0.2.2:54321'` ✅ |
| `assertReleaseReady()` | 同上 ✅ |
| `lib/` 四个顶层目录 | `lib/app`、`lib/data`、`lib/features`、`lib/shared` ✅ |
| `supabase/functions` 存在 | 目录存在（delete-account、send-recovery-email-otp） ✅ |
| `tool/` 为构建与验收脚本 | 目录含 `.ps1` / `.dart` 脚本 ✅ |

### 1.4 链接与图片有效性

```
README.md          : 失效 0    （8 个本地链接 + 8 张图片全部有效）
README.zh-CN.md    : 失效 0    （8 个本地链接 + 8 张图片全部有效）
```

验证方法：逐个解析 `[...](...)` 与 `<img src="...">`，对非 http 路径做 `os.path.exists` 检查。

### 1.5 截图引用

README 引用 `docs/ui-2.3/screenshots/` 下 8 张图：

| 文件 | 大小 |
|---|---|
| `home-light.png` | 1,242,225 B |
| `calendar-light.png` | 753,484 B |
| `plans-light.png` | 1,577,636 B |
| `us-light.png` | 769,522 B |
| `home-dark.png` | 1,163,587 B |
| `calendar-dark.png` | 693,159 B |
| `plans-dark.png` | 1,432,226 B |
| `us-dark.png` | 693,536 B |

全部存在，尺寸 824×1813（Android 模拟器原生分辨率）。

**数据来源**：截图使用 `ui23.verify@example.com` / `ui23.partner@example.com` 夹具账号，
空间 ID `11111111-1111-4111-8111-111111111111`，内容为虚构文案
（「我们的小屋」「去看海」「给你带桂花糕」），**不含真实用户数据**。

---

## 2. 文档与资源审计

### 2.1 目录规模

| 目录 | 文件数 |
|---|---|
| `docs/` | 1,000 |
| `lib/` | 156（`.dart`） |
| `test/` | 135 |
| `supabase/migrations/` | **48** |
| `supabase/functions/` | 4 |
| `assets/` | 17 |
| `tool/` | 36 |

### 2.2 迁移文件完整性

48 个迁移，版本号从 `20260527221500` 到 `20261112000000` 连续递增，无缺号、无重复。

### 2.3 重复与过时内容

`docs/` 下按版本分子目录，属于**交付证据归档**而非重复文档：

```
docs/ui-2.2/  docs/ui-2.2.1/  docs/ui-2.3/  docs/ui-2.4/
docs/ui-redesign-2.1/  docs/ui-redesign-2.1.1/  docs/ambient-background-3/
docs/agent_handoff/（历史交接记录）
```

**判定**：这些是逐版本的验收截图与报告，删除会导致交付证据链断裂。
按任务要求「不要为了减少文件数量而随意删除历史文档」，**保留**。

### 2.4 临时文件与调试产物

| 项 | 处理 |
|---|---|
| `widget_test_output.txt`（0 字节，无任何引用） | ✅ **已删除**（`git rm --cached` + 删除文件） |
| `.supabase/telemetry.json`、`traces/*.ndjson` | 保留（Supabase CLI 本地遥测，3 个小文件，无凭据） |
| `.gitignore` 中的 `*.log` | 已正确忽略日志 |

### 2.5 `.gitignore` 误伤修复

详见 [P0 报告 §8](P0-PRIVACY-SECURITY-AUDIT.md#8-gitignore-误伤修复)。

```
修复前被误伤的已跟踪文件：56
修复后：0
```

### 2.6 大文件

| 文件 | 大小 | 是否合理 |
|---|---|---|
| `assets/fonts/NotoSerifSC.ttf` | 25.1 MB | ✅ 中文字体，必需 |
| `assets/icons/couple_photo.jpg` | 14.7 MB | ✅ 应用图标素材 |
| 最大截图 | 2.8 MB | ✅ 正常 |

无 > 100 MB 文件，符合 GitHub 限制。

---

## 3. 项目展示质量

### 3.1 已具备

| 项 | 状态 |
|---|---|
| 项目名称与简介 | ✅ 中英文各一段，说明「隐私优先的情侣共享空间」 |
| 核心功能 | ✅ 四个主界面 + MVP 定义 |
| 技术架构 | ✅ Flutter / Supabase / PostgreSQL / RLS |
| 页面展示 | ✅ 8 张深浅色截图 |
| 安装运行 | ✅ 已补充 `flutter pub get / test / run` |
| 环境变量示例 | ✅ 已补充 `--dart-define` 用法与本地回退说明 |
| 已知限制 | ✅ 已补充（Android only、短信未通、早期 alpha） |
| 贡献说明 | ✅ 已补充 |
| 许可 | ✅ MIT |

### 3.2 未添加项及原因

| 项 | 原因 |
|---|---|
| `CONTRIBUTING.md` | 单人维护项目，README 内一节已足够；避免创建空壳文件 |
| `.env.example` | 项目不使用 `.env`，配置通过 `--dart-define` 传入；创建该文件会误导 |
| 徽章（build status 等） | 仓库无 CI workflow，添加徽章会展示失效状态 |

---

## 4. P1 验收

| 验收项 | 结果 |
|---|---|
| README 中英文内容一致 | ✅ 13 章节一一对应 |
| 图片引用全部有效 | ✅ 各 8 张，0 失效 |
| 项目结构描述准确 | ✅ 与 `lib/` 实际四目录一致 |
| 文档无明显过期信息 | ✅ 版本号、SDK 版本均与 `pubspec.yaml` 一致 |
| 无调试/临时文件 | ✅ 已移除 `widget_test_output.txt` |
| 不影响构建 | ✅ 仅改 README / `.gitignore` / 删除空文件，未触碰 `lib/`、`test/`、`supabase/` |

---

## 5. 修改文件清单

| 文件 | 变更 |
|---|---|
| `README.md` | +67 行（新增 4 章节） |
| `README.zh-CN.md` | +59 行（新增 4 章节） |
| `.gitignore` | 修复 4 条误伤规则 |
| `widget_test_output.txt` | 删除（0 字节孤儿文件） |

---

## 6. 恢复方式

```powershell
# README 恢复到重构完成时状态
git show 36aa340f80520d3bbcb7764987a04e85d4641f7d:README.md > README.md
git show 36aa340f80520d3bbcb7764987a04e85d4641f7d:README.zh-CN.md > README.zh-CN.md
git show 36aa340f80520d3bbcb7764987a04e85d4641f7d:.gitignore > .gitignore
```
