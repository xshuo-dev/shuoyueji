# 生产环境业务验收方案（Production acceptance plan）

> **状态：NOT EXECUTED。本文件是方案，不是结果。**
> 生产环境写入需要显式批准；本仓库当前没有可用的生产 Supabase 凭据（anon key 在既有文档里
> 只以掩码形式出现），因此计划中的任何一步都尚未在生产环境执行过。
> 依据：`docs/ui-2.3/RELEASE_ACCEPTANCE_SUPPLEMENT.md`（B1 FAIL）与
> `docs/ui-2.3/UI_2_3_FINAL_REPORT.md` §13。
> 本文件在 UI 2.3 开发冻结（基线 `4e84d82`）后整理为**可逐条执行**的清单。

## 0. 前置条件

### 0.1 凭据与授权（执行前一次性确认）

| 项 | 要求 | 当前状态 |
| --- | --- | --- |
| 生产 `SUPABASE_URL` | `https://<project-ref>.supabase.co`（项目 Dashboard → Settings → API） | URL 主机可从项目文档推导，但**未正式取得/授权使用** |
| 生产 `SUPABASE_ANON_KEY` | Dashboard → Settings → API 的 publishable / anon key | **无**（文档中仅掩码 `sb_publishable_gPAxUNL-…`） |
| `service_role` key | **禁止**进入客户端；本方案不需要 | 未使用 |
| 生产写入授权 | 需要明确批准后才能在项目内写入测试数据（§1、§2、§6） | **未授予** |
| 出包 | `pwsh -NoProfile -File tool/release_build.ps1`（11 项守卫，见 §0.3） | 已就绪，11/11 拦截 |

**结论：** 缺 anon key → **构建与业务验收均 BLOCKED**。本文件保持 NOT EXECUTED。

### 0.2 预检（只读，无需写入授权）

在获得凭据后、写入任何数据前，先跑只读预检；这一步不写库、不注册账号：

```powershell
# 0.2.1 环境（只在当前 shell 设置，不写进仓库/脚本/日志）
$PROD_URL = 'https://<project-ref>.supabase.co'   # 替换为真实主机
$ANON     = 'sb_publishable_...'                    # 从 Secret 管理器读取，勿粘贴到聊天/日志

# 0.2.2 项目可达（REST 健康检查，期望 200）
curl.exe -s -o NUL -w '%{http_code}\n' "$PROD_URL/rest/v1/"

# 0.2.3 匿名角色可读（RLS 生效时应只返回空数组或受限行，不应报 500）
curl.exe -s -H "apikey: $ANON" "$PROD_URL/rest/v1/profiles?select=id&limit=1"

# 0.2.4 确认不是本地栈（主机必须 *.supabase.co，且不是 10.0.2.2/localhost）
```

判定：0.2.2 = 200，0.2.3 不返回 500，0.2.4 主机为 `*.supabase.co`。任一不满足即停止，不进入写入阶段。

### 0.3 守卫覆盖（`tool/ui23_release_guard_test.ps1` 实测 11/11 BLOCKED）

缺变量、`10.0.2.2`、`localhost`、`localhost.`、`[::1]`、本地 publishable key、`sb_secret_*`、
`service_role` JWT、http scheme、非 `*.supabase.co` 主机、`x.supabase.co.evil.com` 后缀攻击。
`-AllowLocalStack` 只对**本地主机**生效，产物强制 `NOT-SHIPPABLE-` 前缀，**不能**绕过任何生产形态检查。

### 0.4 获取 access token（用于 §5 越权测试）

用与 App 相同的密码授权链路拿 token（不直插用户表）：

```powershell
function Get-Token($email, $password) {
  $body = @{ email = $email; password = $password } | ConvertTo-Json
  (Invoke-RestMethod -Method Post -Uri "$PROD_URL/auth/v1/token?grant_type=password" `
    -Headers @{ apikey = $ANON; 'Content-Type' = 'application/json' } -Body $body).access_token
}
$TOKEN_A = Get-Token 'ui23.prod.owner@<自有域名>'   '<password>'
$TOKEN_B = Get-Token 'ui23.prod.partner@<自有域名>' '<password>'
```

判定：两 token 均为非空 JWT；用 `$TOKEN_A` 调 `$PROD_URL/auth/v1/user` 返回 owner 的邮箱。token 不写入仓库。

## 1. 账号与空间（专用，不与真实用户混用）

1. 注册 `ui23.prod.owner@<自有域名>`：走 App 内「没有账号？去注册」，走真实邮件/OTP 链路，**不**用管理后台直插用户。
2. 登录 owner，完成首次资料设置：昵称 `验收A`、性别按需。
3. 创建情侣空间「验收小屋」，记录 `space_id`。
4. 生成邀请码/邀请链接；用第二台设备（或第二个 AVD）以 `ui23.prod.partner@<自有域名>` 注册、登录、接受邀请，成为 partner。
5. 把两个 `profile_id`、`space_id`、`space_name` 记入本次验收记录（`docs/ui-2.3/device/prod/`，**不写入仓库**）。

判定：两台设备都能看到同一 `space_name`；`couple_memberships` 两行均为 `active`：

```powershell
curl.exe -s -H "apikey: $ANON" -H "Authorization: Bearer $TOKEN_A" `
  "$PROD_URL/rest/v1/couple_memberships?select=space_id,profile_id,status&space_id=eq.$SPACE_ID"
# 期望：2 行，status 均为 active
```

## 2. 双端同步（Realtime）

| 步骤 | 期望 |
| --- | --- |
| A 端新建日历事件「验收-约会」 | B 端 ≤3 s 内出现该事件，无需手动刷新 |
| B 端修改事件标题 | A 端同步更新 |
| A 端新建计划「验收-计划」 | B 端计划列表出现 |
| B 端发表评论 | A 端评论数 +1，且评论内容一致 |
| A 端写随记 | B 端随记列表出现 |
| A 端删除（软删） | B 端该条消失，且重进页面仍不出现 |

判定依据：`logcat` 中 `[Realtime] Channel public:space:<space_id> subscribed`，以及两端截图时间差 ≤3 s。
失败即记录该条并进入 §7 中止流程。

## 3. 退出与重登

1. B 端「设置与更多 → 退出登录」，回到登录页。
2. 重新登录，会话恢复，空间与数据仍在。
3. A 端「空间状态 → 退出双人空间」：
   - 先验证**非 owner** 发起时得到「需对方确认」状态；
   - 再验证 owner 确认后空间转为 `ended`，两端首页回到未配对态；
   - 最后恢复：重新邀请并接受，确认可继续写入。
4. 全程核对 `deleted_at` 只做软删：`calendar_events` / `plans` / `notes` 无物理 DELETE。

```powershell
# 软删核对（期望该行仍在，deleted_at 非空）
curl.exe -s -H "apikey: $ANON" -H "Authorization: Bearer $TOKEN_A" `
  "$PROD_URL/rest/v1/calendar_events?select=id,deleted_at&space_id=eq.$SPACE_ID&id=eq.$EVENT_ID"
```

## 4. Storage 上传与读取

1. 首页封面：A 端从相册选图 → 上传 → B 端能看到同一封面（`home_cover` 桶）。
2. 笔记配图：A 端在随记里加图 → B 端可读。
3. 越权读取：用 B 的 token 直接请求 A 空间路径之外的图片路径，期望 403/空。
4. 大图与格式：>5 MB 与 HEIC 输入应有明确失败提示，不崩。

判定：1/2 两端可见；3 拒绝；4 不崩且有提示。

## 5. RLS 越权访问测试（只读为主）

先建**第二个隔离空间**（可由 owner 再建一个空间，或用第三个账号），记录 `$OTHER_SPACE_ID`
与其中一条事件 `$OTHER_EVENT_ID`。然后逐条执行：

```powershell
# 1) 未带 token（期望 401）
curl.exe -s -o NUL -w '%{http_code}\n' "$PROD_URL/rest/v1/calendar_events?select=id"

# 2) 带 B 的 token 读自己空间（对照组，期望 200 + 自己数据）
curl.exe -s -H "apikey: $ANON" -H "Authorization: Bearer $TOKEN_B" `
  "$PROD_URL/rest/v1/calendar_events?select=id&space_id=eq.$SPACE_ID"

# 3) 用 B 的 token 读别人空间（期望 200 + 空数组，不是别人数据）
curl.exe -s -H "apikey: $ANON" -H "Authorization: Bearer $TOKEN_B" `
  "$PROD_URL/rest/v1/calendar_events?select=id&space_id=eq.$OTHER_SPACE_ID"

# 4) 用 B 的 token 按 id 读别人的事件（期望 200 + 空数组）
curl.exe -s -H "apikey: $ANON" -H "Authorization: Bearer $TOKEN_B" `
  "$PROD_URL/rest/v1/calendar_events?select=*&id=eq.$OTHER_EVENT_ID"

# 5) 用 B 的 token 改别人的事件（期望 0 行受影响 / 403）
curl.exe -s -X PATCH -H "apikey: $ANON" -H "Authorization: Bearer $TOKEN_B" `
  -H 'Content-Type: application/json' -H 'Prefer: return=representation' `
  -d '{\"title\":\"hijack\"}' "$PROD_URL/rest/v1/calendar_events?id=eq.$OTHER_EVENT_ID"

# 6) 用 B 的 token 插入到别人空间（期望 403 / check violation）
curl.exe -s -X POST -H "apikey: $ANON" -H "Authorization: Bearer $TOKEN_B" `
  -H 'Content-Type: application/json' `
  -d "{\"space_id\":\"$OTHER_SPACE_ID\",\"title\":\"x\"}" "$PROD_URL/rest/v1/calendar_events"

# 7) 未登录读 profiles（期望只拿到 RLS 允许的范围，不返回全部用户）
curl.exe -s -H "apikey: $ANON" "$PROD_URL/rest/v1/profiles?select=id,display_name"

# 8) 邀请 RPC 越权：非成员调用 accept_invite 别人的邀请码（期望错误）
#    先从 owner 侧拿到 $INVITE_CODE，再用 B 的 token 调用：
curl.exe -s -X POST -H "apikey: $ANON" -H "Authorization: Bearer $TOKEN_B" `
  -H 'Content-Type: application/json' -d "{\"code\":\"$INVITE_CODE\"}" `
  "$PROD_URL/rest/v1/rpc/accept_couple_invite"
```

判定：3/4/5/6/7/8 全部失败或有明确错误；任何一条返回他人数据即为 **FAIL**。逐条记编号。

## 6. 端到端回归（真实数据少而精）

每次验收只写入以下最小集合，验收结束按 §8 软删清理：

| 类型 | 内容 |
| --- | --- |
| 日历 | 1 条纪念日（yearly）、1 条约会（once）、1 条提醒 |
| 计划 | 2 条（1 条 `idea`、1 条 `discussing`），各 1 条评论 |
| 随记 | 2 条（其中 1 条带图） |
| 心情 | 两个账号各 1 条心情 + 1 条悄悄话 |

## 7. 中止与回滚

遇到下列任一情况立即停止，**不做后续写入**，保留现场并记录：

- §0.2 预检失败（项目不可达 / 非 500 之外的异常 / 主机不是 `*.supabase.co`）。
- §5 任意越权用例返回他人数据（视为 RLS 缺陷，安全事件）。
- 双端同步连续 2 条失败（排除网络因素后）。
- 出现物理 DELETE（而非软删）。
- 上传/删除导致 App 崩溃且可复现。

回滚：本方案只写测试数据，不迁移、不改策略；回滚 = 按 §8 软删本次写入的行（`deleted_at` 置值），无需恢复快照。

## 8. 收尾清理（软删，不物理删除）

```powershell
# 对本次写入的每条记录做软删（示例：日历事件；其余表同理）
curl.exe -s -X PATCH -H "apikey: $ANON" -H "Authorization: Bearer $TOKEN_A" `
  -H 'Content-Type: application/json' -H 'Prefer: return=representation' `
  -d '{\"deleted_at\":\"'$(Get-Date -Format o)'\"}' `
  "$PROD_URL/rest/v1/calendar_events?id=eq.$EVENT_ID"
```

判定：清理后 §2 的实时列表不再出现这些条目；`deleted_at` 非空、无物理 DELETE。

## 9. 结果记录模板

```
日期：
APK sha256：
生产 URL 主机（只记主机名）：
账号（仅记录邮箱前缀）：
预检（0.2）：PASS / FAIL
双端同步：PASS / FAIL（附时间差）
退出与重登：PASS / FAIL
Storage：PASS / FAIL
RLS 越权：PASS / FAIL（逐条编号 1-8）
清理（软删）：PASS / FAIL
截图位置：docs/ui-2.3/device/prod/
备注：
```

## 10. 需要人工授权的动作

- 在生产项目写入上述测试数据（§1、§2、§6）。
- 在生产项目注册 `ui23.prod.*` 账号（会真实发信）。
- 任何 `service_role` 操作（本方案不需要）。

未获授权时，本方案保持 **NOT EXECUTED**，不以本地栈结果代替。
