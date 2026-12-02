# 自定义 SMTP 配置需求（Supabase 云端）

## 当前状态

- **云端项目**：`jkkwbguoslsndjepcrlw`（东京 ap-northeast-1）
- **当前邮件限制**：免费版使用 Supabase 默认邮件提供商，**无法自定义邮件模板**
- **已完成的配置**：
  - `otp_length = 6`（已推送，匹配 App 要求）
  - `magic_link` 模板主题改为 `"Your Between Us sign-in code"`（已推送）
- **未完成的配置**：
  - 邮件模板**正文内容**无法修改（仍显示 `{{ .ConfirmationURL }}` 链接形式）
  - App 要求 6 位数字验证码，但模板仍是链接形式 → **注册流程仍不可用**

## 解锁邮件模板自定义的两种方式

### 方式 A：配置自定义 SMTP（推荐）

在 Supabase Dashboard → Authentication → Providers → Email 中配置：

**必填字段**：
- **SMTP Host**：例如 `smtp.qq.com`（QQ邮箱）或 `smtp.gmail.com`（Gmail）
- **SMTP Port**：`465`（SSL）或 `587`（TLS）
- **SMTP User**：你的邮箱地址（例如 `your-email@qq.com`）
- **SMTP Password**：邮箱的**授权码**（不是登录密码）
  - QQ邮箱：设置 → 账户 → POP3/SMTP 服务 → 生成授权码
  - Gmail：需要开启"允许不安全应用"或使用 App Password
- **Sender Email**：发件人地址（通常与 SMTP User 相同）
- **Sender Name**：发件人名称（例如 `"Between Us"`）

**可选字段**：
- **Confirm Email**：确认邮件模板（可自定义 HTML）
- **Recovery Email**：找回密码邮件模板
- **Magic Link Email**：魔术链接登录邮件模板（**App 使用这个**）

**配置步骤**：
1. 登录 Supabase Dashboard：https://supabase.com/dashboard/project/jkkwbguoslsndjepcrlw
2. 左侧菜单 → Authentication → Providers
3. 找到 "Email" 卡片，点击 "Configure"
4. 填入上述 SMTP 信息
5. 在 "Email Templates" 标签页，编辑 "Magic Link" 模板：
   - 将 `{{ .ConfirmationURL }}` 替换为 `{{ .Token }}`（6 位数字验证码）
   - 或保留链接形式，但修改文案说明"点击链接登录"
6. 保存配置

**验证**：
- 在 App 中输入测试邮箱，检查是否收到 6 位验证码
- 如果收到链接形式的邮件，说明模板未生效，需要清除浏览器缓存或等待几分钟

### 方式 B：升级 Supabase 计划

- **Pro 计划**：$25/月，解锁邮件模板自定义（无需配置 SMTP）
- **优点**：无需管理 SMTP 服务器，使用 Supabase 默认提供商
- **缺点**：每月 $25 费用

## 推荐方案

**方式 A（配置自定义 SMTP）**：
- 使用 QQ邮箱（`smtp.qq.com`）+ 授权码
- 零成本，完全控制邮件内容和发送频率
- 缺点：需要定期更新授权码（QQ邮箱授权码有效期约 6 个月）

## 配置完成后的后续步骤

1. **验证邮件模板**：在 App 中触发注册/登录，检查邮件内容
2. **部署 send-recovery-email-otp Edge Function**：需要 SMTP 凭证作为环境变量
3. **端到端测试**：注册 → 登录 → 找回密码 → 删除账号

## 安全注意事项

- **不要在代码或报告中明文存储 SMTP 密码/授权码**
- 授权码只在 Dashboard 中配置，不写入仓库或备份文件
- 如果需要我帮你部署 Edge Function，请通过环境变量或 Secret 提供凭证，不要在聊天中发送
