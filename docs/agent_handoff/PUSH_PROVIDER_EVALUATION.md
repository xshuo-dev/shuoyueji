# 远程推送技术选型与阻塞评估（Phase C）

日期：2026-10-26
目标设备：vivo、Redmi（同时兼容主流 Android）
约束：用户不希望直接接 vivo/小米官方 SDK；不绕过系统限制；不伪造推送成功。

## 1. 结论

**本轮不能真实接通后台远程推送。**
没有可用的 Firebase 项目配置/`google-services.json`/FCM 服务账号，也没有 vivo/小米等厂商开放平台账号或聚合推送账号。任何“已接通后台推送”的声明都会是伪造。

可执行的下一步只有：

1. 保留并强化站内消息中心 + 前台本地通知（已完成）。
2. 等用户提供第三方账号/配置后再接入真实远程推送。
3. 在此之前不把本地通知称为远程推送，不承诺锁屏/终止态送达。

## 2. FCM 评估

- FCM 客户端需要注册 Android 包名与签名、下载 `google-services.json`，并初始化 Firebase；服务端需要 FCM 服务账号。
  参考：[FCM 接入准备（uni-app 文档，含 Android 包名/签名/google-services.json）](https://uniapp.dcloud.net.cn/tutorial/app-push-fcm.html)
- FCM 在 Android 上依赖 Google Play 服务；中国大陆部分设备无 GMS/无稳定 Google 网络，不能假设 FCM 在所有 vivo/Redmi 上可用。必须用实际设备、实际网络验证。
- 若设备有 GMS 且网络可达，FCM 的通知消息可交由系统托盘展示，支持点击冷启动；这是本项目的优先候选。
- 当前缺少：Firebase 项目、`google-services.json`、FCM 服务账号 JSON、目标设备 GMS 验证。**BLOCKED（第三方凭据）**。

## 3. 国内聚合推送评估（个推 / 极光等）

聚合推送可以统一服务端 API，但**不能消除厂商通道依赖**。个推官方多厂商文档明确要求：

- 应用、个推平台、厂商平台的应用包名与参数一致；
- 华为 Push 权益需填写证书 SHA-256 指纹，华为消息推送需要正式签名包；
- 个推平台配置厂商参数并开启通道开关/兼容设置。

参考：[个推 · 多厂商推送接入说明](https://docs.getui.com/getui/dos/third_party/)

极光同类能力需以其官方文档和开发者后台实际配置为准：
[极光推送 Android 文档入口](https://docs.jiguang.cn/)

因此：
- 聚合 SDK 降低服务端适配成本，但仍需 vivo/小米/华为/OPPO 等开放平台账号、应用审核、包名/签名登记和厂商凭据；
- 未上架 APK、个人开发者准入、免费额度、厂商审核政策均需在申请时向平台确认；
- 本轮无账号/审核/凭据，**BLOCKED（第三方账号与审核）**。

## 4. 厂商官方通道评估

- 华为/荣耀、小米、OPPO、vivo 等均要求开发者账号、应用登记、包名/签名、推送服务开通、服务端密钥。
- 华为 Push 文档入口：[HMS Core Push](https://developer.huawei.com/consumer/cn/doc/HMSCore-Guides/android-basic-push-capability-0000001050040129)
- 用户明确不希望直接接 vivo/小米 SDK；只有聚合方案仍要求厂商凭据时，才需重新评估是否直接接厂商 SDK。

## 5. 对比矩阵

| 维度 | FCM | 聚合推送 | 厂商直连 |
|---|---|---|---|
| vivo/Redmi 无 GMS | 不可靠/不可用 | 依赖厂商通道配置 | 依赖对应厂商 |
| 国内网络可达性 | 需实测，不能假设 | 通常可配置国内通道 | 通常可用 |
| 后台/锁屏/进程回收 | GMS 可用时可 | 厂商通道支持时可 | 支持时可 |
| 个人开发者准入 | Firebase 项目即可 | 账号+应用审核+厂商配置 | 各厂商审核 |
| 未上架 APK | 可测试 | 需确认平台政策 | 需确认 |
| 维护成本 | 低（单 FCM） | 中（多厂商参数/审核） | 高（多 SDK） |
| Flutter 兼容 | 官方 FlutterFire | 有 Flutter 插件/需核实 | 有插件/需核实 |
| 当前是否可接入 | **否（无配置）** | **否（无账号）** | **否（无账号）** |

## 6. 推荐决策

1. **若目标 vivo/Redmi 实测具备 GMS 且网络可达**：优先 FCM；用户提供 Firebase 项目与 `google-services.json`，服务端保存 service account。
2. **若国内设备无 GMS/网络不可达**：走聚合推送（个推/极光）并开通 vivo/小米等厂商通道；需要用户提供平台账号、应用审核、包名/签名/证书指纹，服务端保存各厂商密钥。
3. **在凭据到位前**：只保留站内消息 + 前台本地通知；不部署假装可用的 dispatcher。

## 7. 需要用户提供的凭据/信息

- 实际手机型号、Android 版本、是否有 Google Play 服务；
- Firebase 项目（或授权新建）与 `google-services.json`；
- 或聚合推送账号 + vivo/小米等厂商开放平台账号、应用审核状态、包名/签名证书指纹；
- 付费/额度确认（不代为接受协议或付费）；
- 锁屏预览隐私策略。

## 8. 架构接口（已准备，不部署）

数据库表/令牌/投递日志/幂等键已在迁移中设计；dispatcher 契约见
`supabase/functions/notify-dispatch/README.md`。

- 业务事件 → notifications（持久化、幂等）
- dispatcher（服务端）→ 查 active 情侣/偏好/token → PushProvider → FCM/聚合/厂商
- delivery_logs 唯一约束防重复；失败重试/指数退避；失效 token revoke
- 客户端只保存公开配置与 token；服务端密钥永不进 APK/Git
- 点击 payload 只包含 notification_id/target；业务页重新校验权限

## 9. 状态

| 项 | 状态 |
|---|---|
| FCM 接入 | **BLOCKED（无配置/凭据）** |
| 聚合推送接入 | **BLOCKED（无账号/审核）** |
| 厂商直连 | **BLOCKED（无账号）** |
| 远程后台/锁屏/终止态 | **NOT TESTED / 未实现** |
| 站内消息中心 | PASS（本地） |
| 前台本地通知 | PASS（API35 模拟器） |
| vivo/Redmi 真机 | **NOT TESTED** |
