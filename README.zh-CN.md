# 烁悦纪 · Shuoyueji

[English](README.md)

烁悦纪（Shuoyueji）是一款以隐私优先为原则、面向情侣两个人使用的移动 App。
当前产品方向已经调整为“轻实用型情侣空间”：让两个人在一个共享空间里
查看首页状态、管理日历、记录计划与随记，并维护“我们”的共同设置。


## 界面预览

以下为项目现有 Android 模拟器界面截图，展示四个核心页面的浅色与深色主题。截图文件保存在 `docs/ui-2.3/screenshots/`。

| 首页 · 浅色 | 日历 · 浅色 |
| --- | --- |
| <img src="docs/ui-2.3/screenshots/home-light.png" width="320" alt="烁悦纪首页浅色主题" /> | <img src="docs/ui-2.3/screenshots/calendar-light.png" width="320" alt="烁悦纪日历浅色主题" /> |

| 计划笔记 · 浅色 | 我们 · 浅色 |
| --- | --- |
| <img src="docs/ui-2.3/screenshots/plans-light.png" width="320" alt="烁悦纪计划笔记浅色主题" /> | <img src="docs/ui-2.3/screenshots/us-light.png" width="320" alt="烁悦纪我们页面浅色主题" /> |

| 首页 · 深色 | 日历 · 深色 |
| --- | --- |
| <img src="docs/ui-2.3/screenshots/home-dark.png" width="320" alt="烁悦纪首页深色主题" /> | <img src="docs/ui-2.3/screenshots/calendar-dark.png" width="320" alt="烁悦纪日历深色主题" /> |

| 计划笔记 · 深色 | 我们 · 深色 |
| --- | --- |
| <img src="docs/ui-2.3/screenshots/plans-dark.png" width="320" alt="烁悦纪计划笔记深色主题" /> | <img src="docs/ui-2.3/screenshots/us-dark.png" width="320" alt="烁悦纪我们页面深色主题" /> |

更多设备验收截图（窄屏、字体缩放、动效开关等）见 [UI 2.3 截图目录](docs/ui-2.3/screenshots/)。

## 产品焦点

- 构建一个真正的移动 App，而不是网页外壳。
- 把 MVP 收敛到 4 个核心界面：`首页`、`日历`、`计划笔记`、`我们`。
- 把产品做成“低压力的共享生活空间”，而不是重任务感工具或强打卡日记。
- 默认语言为简体中文；多语言基础设施已支持简体中文、繁體中文、English、日本語、한국어。
- 主题模式支持跟随系统、浅色、深色三档。
- 先验证留存，再扩展更多模块。
- 把隐私、数据归属和删除规则当作产品要求，而不是后补的技术项。
- 在共享基础能力被验证之前，不提前铺开低频功能。

## 计划技术栈

- App：Flutter
- 后端：Supabase
- 数据库：通过 Supabase 使用 PostgreSQL
- 身份认证：Supabase Auth
- 存储：Supabase Storage
- 目标平台：Android 优先，之后支持 iOS

## 当前状态

仓库当前包含一个 Android 优先的 Flutter App，特点包括：

- Material 3 App shell
- 已落地一级导航：`首页`、`日历`、`计划笔记`、`我们`
- 登录支持邮箱 / 手机号 + 密码 / 验证码双模式；注册与登录分离，手机号验证码真实送达仍依赖 Supabase SMS Provider 配置
- 注册在验证码验证通过后同页完成密码、昵称、性别；历史资料缺口用户仍通过昵称、性别、生日补全页进入
- Supabase 共享 Alpha：日历事件、计划、随记、邀请流程已接入双人空间同步
- `AppController` 统一持有用户资料、登录状态和当前 `spaceId`
- 主要页面已完成统一视觉系统 rollout
- 已添加导航、日历、空间门禁和认证状态相关 widget tests

本地运行：

```powershell
flutter pub get
flutter test
flutter run
```

## 当前 MVP 定义

当前 MVP 以登录后的共享生活空间为核心闭环：

- 首页展示真实昵称、共享概览、最近动态预览、下一个重要日期和快捷入口。
- 日历展示纪念日、约会、提醒等“有明确日期”的内容。
- 计划笔记展示未定日期的计划，以及自由随记，并接入共享空间同步。
- 我们页面承接个人资料入口、TA / 邀请入口、共享空间信息和二级设置页。
- 单人模式可以先使用核心内容，并通过邀请码进入双人模式。

登录、邀请、共享同步、Row Level Security、个人资料闭环、单人态能力白名单、多语言基础设施第一阶段和双人空间退出机制 MVP 已进入当前基础能力。手机号 OTP 目前只完成前端入口、状态流、11 位大陆手机号校验、`+86` 转换和 Supabase Phone OTP 调用边界；真实短信送达依赖私测前配置 Supabase SMS Provider 或 Send SMS Hook。进入敏感数据或私测 Beta 前，建议先用两个真实账号手工验收邀请配对、退出空间和语言偏好恢复；手机号真实收码验收需等短信服务配置完成后再做。

## 共享基础规则

共享数据开发必须遵守：

- 谁创建 couple space，以及如何邀请另一方加入。
- 更复杂的关系解绑规则如何处理，例如拒绝、取消、强制退出、超时自动关闭和通知推送。
- 解绑或删除请求发生后，共享数据如何保留、导出或永久删除。
- 数据导出、保留周期和彻底删除的规则。
- 通知、预览和锁屏展示如何避免泄露私密内容。

这些规则现在统一沉淀在
[docs/architecture/ARCHITECTURE.md](docs/architecture/ARCHITECTURE.md) 和
[docs/architecture/DATABASE.md](docs/architecture/DATABASE.md)。

## 暂缓的模块

在核心闭环被验证前，以下内容明确属于 backlog：

- 礼物想法 / 愿望清单
- 共享照片回忆
- 提醒与通知
- 旅行计划
- 家庭菜单
- 冲突冷静页
- 个人偏好笔记

## 项目结构

```text
lib/
  app/          应用外壳、路由、主题、多语言、Supabase 配置
  data/         仓储层、数据模型、本地 outbox 与同步
  features/     首页、日历、计划笔记、我们、登录、引导
  shared/       共享组件、场景美术、设计变量
supabase/
  migrations/   PostgreSQL schema、RLS 策略与 RPC 函数
  functions/    Edge Functions（注销账号、找回邮箱验证码）
test/           widget / 单元 / golden 测试
tool/           本地构建与真机验收脚本
docs/           架构、指南、UI 验收证据
assets/         字体与图标素材
```

## 环境配置

前置要求：Flutter SDK（Dart `^3.12.0`）；如需连接真实后端，还需要一个 Supabase 项目。

```powershell
flutter pub get
flutter test
```

Debug 构建会回退到本地 Supabase 栈（`http://10.0.2.2:54321`），因此在模拟器上直接 `flutter run` 即可，无需额外参数。

Release 构建在缺少显式后端配置时会拒绝启动，两个值必须在编译期传入：

```powershell
flutter build apk --release `
  --dart-define=SUPABASE_URL=https://<project-ref>.supabase.co `
  --dart-define=SUPABASE_ANON_KEY=<publishable-or-anon-key>
```

该约束由 `lib/app/supabase_config.dart` 中的 `assertReleaseReady()` 强制执行。
构建产物中只应出现客户端可公开的 publishable / anon key；`service_role` 密钥
不得打包进客户端，也不得提交到仓库。

数据库结构位于 `supabase/migrations/`，通过 Supabase CLI 应用（已关联项目用
`supabase db push`；本地 Docker 栈用 `supabase start` / `supabase db reset`）。

## 已知限制

- 目前只有 Android 完成了真机验收，iOS 尚未打包与签名。
- 手机号验证码仅覆盖前端入口、状态流、11 位大陆手机号校验、`+86` 归一化和
  Supabase Auth 调用边界；真实短信送达需要私测前配置 Supabase SMS Provider
  或 Send SMS Hook。
- Supabase Storage 已接入，但项目仍处于早期 alpha，多设备行为在模拟器上验证过，
  未覆盖广泛机型矩阵。
- 项目为早期 MVP，1.0 之前不承诺版本间兼容或数据迁移。

## 贡献说明

当前为单人维护项目，暂无正式的外部贡献流程。Issue 与 Pull Request 会尽力处理。
提交改动前请先阅读 [docs/guides/WORKFLOW.md](docs/guides/WORKFLOW.md)，并保持
`docs/architecture/` 中共享基础规则的一致性。

## 工作文档

- [docs/architecture/ROADMAP.md](docs/architecture/ROADMAP.md)：阶段规划与交付检查点
- [docs/architecture/ARCHITECTURE.md](docs/architecture/ARCHITECTURE.md)：产品结构与核心规则
- [docs/architecture/DATABASE.md](docs/architecture/DATABASE.md)：共享数据模型与访问边界
- [docs/guides/WORKFLOW.md](docs/guides/WORKFLOW.md)：本仓库的开发工作流

## 许可证

本项目基于 MIT License 授权。
