# 凭证、账号与第三方连接器：秘密边界与 Seam 复用

> **架构师视角**：DSH 把「秘密如何保管」「DeepSeek 服务如何按路由鉴权」「飞书、Notion、Linear 等外部应用如何接入对话」拆成三组职责正交的 Host 能力。第一条铁律是**秘密绝不越出 Host 进程**：`cordis.yml`、Session 日志、模型上下文与浏览器状态只保存引用名或脱敏视图，完整凭据只在实际请求或操作发生时于 Host 侧逐次解析；第二条铁律是**第三方连接器不造新循环钩子**：全部官方连接器均通过既有 capability seams（`skills`、`mcpManager`、`credentials`、`authorization`、`cliAccounts`、`systemPrompt`）装配上线，卸载即完整收回。

源码核验入口：`docs/subsystems/credentials.md`、`docs/subsystems/account.md`、`packages/credentials/`、`packages/account/`、`packages/connector/`、`packages/mcp/mcp-account/`、`packages/client/ui-connector-account/`、`packages/experimental/client-ui-connectors/`、`packages/util/official-bundles/src/bundles.ts`。

![凭证、账号与连接器架构诊断视图](./figures/credentials-and-connectors.svg)

## 一、凭证与授权 Seam（`packages/credentials/`）

### 1. 秘密为何不进 `cordis.yml`、Session 日志与浏览器

在 DSH 中，配置文档需要可同步、可共享、可由 Web 设置页读写，而会话日志与模型前缀需要保持可回放与缓存稳定。因此 `ctx.credentials`（`CredentialProvider`，`@deepseek-ai/dsh-credentials`）确立了一条贯穿整个子系统的边界：配置层只写**引用名或记录地址**，值归 provider 保管；Consumer 在**每次操作发生时重新解析**且不跨操作缓存，凭据轮换无需重启进程或编辑配置即可在下一条请求生效。

`ctx.credentials` 严格划分出两套语法互斥、语义不同的键空间（`/` 字符使两套命名永不碰撞）：

| 键空间 | 品牌类型与语法 | 回答什么问题 | 层叠与空值规则 | 写路径与枚举 | 变更事件 |
|---|---|---|---|---|---|
| **引用空间** | `CredentialRef`（POSIX 标识符，如 `DEEPSEEK_API_KEY`） | 配置字段（如 `apiKeyEnv`、`${credential:REF}`）背后是什么值 | 受管文件叠加环境回退；**空字符串一律视为缺失**（`resolve` 跳过、`describe` 报 `configured: false`、`set` 拒收空串） | `set` / `unset`；**不提供枚举**（配置页从 schema 得知所需引用） | `credentials/reference-updated` |
| **记录空间** | `CredentialKey`（`<scope>/<id>`，如 `deepseek-account-platform/default`、`mcp-client/notion`） | 某插件在某标识下持久持有哪份凭据 | **无环境层叠**，存在即事实；`ApiKeyRecord` 即使 `key` 与 `env` 均空也代表已确认环境鉴权 | **唯一写路径为 `modifyRecord(key, mutate)`**（独占读-改-写，适合并发 token 刷新）；`listRecords()` 返回 `{ key, kind }` 供 UI 展示授权与发现卸载插件遗留的孤儿记录 | `credentials/record-updated` |

记录空间区分两类 `CredentialRecord`：`ApiKeyRecord`（`kind: 'api-key'`，可选 `key` 与 provider `env` 字典）与 `GrantRecord`（`kind: 'grant'`，原样保存拥有者定义的 JSON `payload`，唯一要求是能无损通过 JSON 往返校验 `assertJsonValue`）。所有事件通过 `notifyUpdated` / `notifyRecordUpdated` 在提交落盘后扇出，监听器同步抛错或异步拒绝均被隔离记录，不会把已提交的写入伪装成失败。

在浏览器与 Remote 边界上，DSH 有三道互为补充的防泄露机制：

1. **单向 Remote 通道（`ctx.credentialsController`）**：`packages/api/settings-controller/src/credentials.ts` 支撑 `ctx.remote.credentials`。`describe(refs)` 限制单批最多 `MAX_DESCRIBE_REFS = 64` 个引用并经 `projectCredentialInfo` 逐字段投影为 `{ configured, source?, writable, masked? }`；`set(ref, value)` 与 `unset(ref)` 只允许完整秘密**单向流入 Host**，没有任何 Remote 读取接口返回完整值。
2. **Schema 级 `role('secret')` 结构剥离**：仍驻留在插件 `Config` 中的部署期敏感字段（例如 `DeepSeekAccount.Config` 的 `requestHeaders` 与 `accountRequestHeaders`）使用 Schemastery 的 `.role('secret')` 标注。`SettingsController`（`packages/api/settings-controller/src/index.ts`）的所有 Remote 读取均强制携带 `{ redactSecrets: true }`，经 `redactSecrets()`（`packages/settings/settings/src/redact.ts`）从 `value` / `base` / `user` 中剥离一切敏感路径，并附带 `secrets: [{ path, set }]` 侧车元数据，让设置页只渲染只写输入框。
3. **仅限受管文件的掩码预览**：`dsh-credentials-local` 的 `maskCredential()` 仅在 `source === 'file'` 时生成 `masked` 预览（环境回退不提供）。它按首个 `-` 或 `_` 切分可选前缀，且仅当隐藏部分仍保留至少 8 个 Unicode 码位时才露出前缀 + 前 5 / 后 4 码位，否则整串替换为 `•`。

> **[Watchpoint W1] 秘密边界**：若排查「凭据是否进入模型上下文或浏览器」，核验三处：（1）`CredentialsController` 无 `resolve` / `readRecord` Remote 方法；（2）所有通过 `settings` 暴露的敏感配置项均声明 `.role('secret')` 并经 `redactSecrets` 剥离；（3）`dsh-credentials-local` 的 YAML 解析错误 `describeYamlError` 仅报错误码与行列号，绝不引用包含秘密的原始源码行。

### 2. `dsh-credentials-local` 的精确优先级与存储不变量

`@deepseek-ai/dsh-credentials-local`（`LocalCredentialProvider`，`packages/credentials/credentials-local/src/index.ts`）是默认本机存储 Provider，读写 version 1 的 YAML 文档（默认 `$DSH_HOME/.credentials.yaml`，包含 `version: 1`、`refs:` 与 `records:` 两段）。

针对 `CredentialRef`，`resolve(ref)` 与 `describe(ref)` 严格按以下**四层固定顺序**求值，首个命中非空值的层胜出：

| 优先级 | 来源层 | `source` 标识 | 是否经 `set`/`unset` 写入 | 说明 |
|---|---|---|---|---|
| **1（最高）** | `$DSH_HOME/.credentials.yaml` 的 `refs` 段 | `file` | 是 | **受管文件压过一切环境层**，确保用户在配置界面显式保存的密钥对所有 Provider 一致生效；删除（`unset`）后才重新显露下层回退 |
| **2** | 进程启动继承环境（`launchEnvironmentOf(ctx)` 的 `process` 层） | `env` | 否 | 启动时冻结快照（如 `DEEPSEEK_API_KEY=... dsh`、CI 注入、容器 `-e`）；启动后进程内修改环境变量不可见 |
| **3** | 调用目录 `.env`（`<invocation cwd>/.env`） | `project-env` | 否 | 项目级环境回退，优先于 Harness home 的 `.env` |
| **4（最低）** | Harness home `.env`（`$DSH_HOME/.env`） | `user-env` | 否 | 全局默认 `.env` 回退 |

当组合中**未挂载**任何 `ctx.credentials` 服务时，消费方可通过辅助函数 `resolveCredentialRef(ctx, ref)` / `credentialRefConfigured(ctx, ref)` 退回读取启动环境快照；但只要挂载了 `ctx.credentials`，该服务就是唯一权威（哪怕它对某引用返回 `undefined`，也不会再绕过它偷读环境）。

存储安全与并发语义上的四条关键事实：

- **POSIX 属主权限校验（`assertOwnerOnly`）**：文件与目录分别以 `0600` / `0700` 创建和原子替换（`writeFileAtomic`）；POSIX 平台上启动、每次重载与每次写入前都会检查 `mode & 0o077`，若组或其他用户可读直接拒绝加载并提示执行 `chmod 600`（Windows 无 POSIX mode 位故跳过）。
- **诚实的威胁模型**：文件权限只隔离**同一机器上的其他 OS 用户**；Agent 启动的工具子进程与 Host 运行在同一 OS 用户下，因此该存储无法在 OS 层面对 Agent 自身形成强隔离——DSH 仅通过不向模型暴露文件路径、不把 `.credentials.yaml` 注入子进程环境来维持克制，而非宣称硬边界。
- **跨进程锁写与注释保留**：进程内通过单条串行 `operations` 队列协调写入与热重载；跨进程通过 `withFileLock` 加锁，等待上限固定为 `DOCUMENT_LOCK_WAIT_MS = 30_000`（覆盖 `modifyRecord` 持有锁期间执行网络 token 刷新的耗时）。写入前先 `reconcileFromDisk()` 合入外部修改，再用 `yaml.Document` 原位修补，保留未触及条目与注释。
- **启动严拒、热重载保底**：`chokidar`（默认 `watch: true`、`debounceMs: 100`）监听外部手工编辑。启动时遇到损坏 YAML、非 mapping 根、非法键名、空值或未知记录字段直接启动失败；运行期热重载失败则记录警告并继续沿用最后一份健康快照，避免打崩进程。未知顶层键会被保留在磁盘上并告警忽略，但不参与解析。

> **[Watchpoint W2] 导出环境变量未生效**：在 `dsh-credentials-local` 下，`$DSH_HOME/.credentials.yaml` 的优先级**高于**启动环境变量（`DEEPSEEK_API_KEY=... dsh`）。若命令行或 CI 导出的密钥被忽略，优先检查 `describe(ref)` 返回的 `source` 是否为 `file`；需要回退到导出变量时，必须对该引用执行 `unset` 或从 `.credentials.yaml` 的 `refs` 中移除对应键。

### 3. `ctx.authorization` 人工授权交接 Seam

当凭据无法由静态配置提供、必须通过 OAuth 登录、设备码或账号选择由人类交互取得时，`@deepseek-ai/dsh-authorization`（`AuthorizationService`，`packages/credentials/authorization/src/index.ts`，`static inject = ['credentials']`）充当人机授权交接 Seam。

其核心设计原则是**「Seam 掌管对话与生命周期，绝不掌管认证协议」**：

- **单 key 单流、同刻单尝试**：插件通过 `ctx.authorization.registerFlow({ key, label, methods, run })` 在自身 `ctx.effect()` 作用域内声明某个 `CredentialKey` 的获取流程（重复声明抛 `DUPLICATE_FLOW`；插件卸载自动撤销流程并取消在途尝试）。同一时刻对同一 `key` 最多允许一次 `begin(request)`，第二个调用方被直接拒绝（`ALREADY_IN_FLIGHT`）而非合并加入，防止两名用户互相回答对方的提示。
- **交互随请求携带，不入全局注册表**：调用方在 `AuthorizationRequest` 中传入 `interaction: { notify, prompt }`，因此所有通知与提问严格路由回发起这次授权的页面；无头调用方传入直接拒绝的 `interaction` 即可。词汇表保持协议无关：`AuthorizationNotice`（`message`、可选 `url` / `code`，严禁携带秘密）与 `AuthorizationPrompt`（`text` | `secret` | `select`，支持单题 `signal` 用于浏览器回调与手填码竞态时撤销落败提问）。
- **取消、拒绝与失败的分流**：人类拒绝提问（交互抛出 `AuthorizationDeclinedError`）或调用方撤回（`request.signal` 中止或二次请求调用 `cancel(key)`）均结算为正常结果 `{ status: 'cancelled' }`；其他异常向调用方抛出，并在释放 `key` 占用槽位后通过 `authorization/settled(key, settlement)`（`authorized` | `cancelled` | `failed`）以故障隔离方式广播给其他观察标签页。
- **双重提交确认与取消护栏**：流程拥有写入权，可在 `run(session)` 内调用 `session.commit(record)`（若已取消则拒绝写入；一旦进入提交则置 `committing = true`，使后续 `cancel()` 等待持久化完成而不中途撕裂）。为防止重新授权时流程未写入却误把旧记录当成新授权，`attempt()` 在运行期间监听 `credentials/record-updated`，并在 `run()` 返回后再次核验 `describeRecord(key).configured`；未观测到本次提交或记录被删除均抛出 `NOT_COMMITTED`。
- **模型零暴露**：授权是配置期的人类交互，没有任何 notice、prompt 或凭据进入模型请求或会话日志。

> **[Watchpoint W3] 授权流程结束却报 `NOT_COMMITTED` 或按钮卡死**：核查两点：（1）流程必须在同一次 `run()` 内实际触发对 `flow.key` 的 `ctx.credentials.modifyRecord`（或 `session.commit`）写入，不能静默复用既有记录；（2）若前端通过请求-响应式传输提供取消按钮，需调用 `ctx.authorization.cancel(key)`，并注意进入 `committing` 后取消会等待落盘结算而非强杀。

---

## 二、DeepSeek 账号、统一请求鉴权与聊天导入（`packages/account/`）

`packages/account/` 将「账号登录态与平台接口」「API 请求鉴权路由」与「官网聊天记录导入」切分为三个内聚服务，绝不把令牌暴露给浏览器端或模型层：

| 服务与包 | 挂载来源 | 持有状态 | 对外能力面 |
|---|---|---|---|
| `ctx.deepseekAccount` (`@deepseek-ai/dsh-deepseek-account`) | `dsh-base` 组合（`headless` 显式 `disabled: true`；注入 `credentials`、`authorization`） | 通过 `ctx.credentials` 存 `deepseek-account-platform/default` 授权 Grant 与 `.../device` 设备 UUID；内存存登录尝试态与最近有效 profile 缓存 | Remote（`ctx.remote.account`）仅安全视图与流程控制；Host-only 释放单请求凭据、内嵌 Platform 会话与聊天导出句柄 |
| `ctx.deepseekAuth` (`@deepseek-ai/dsh-deepseek-auth`) | 基础/SDK/Web 组合（可选读取 `credentials` 与 `deepseekAccount`） | **零凭据存储**；仅存模型路由插件注册的 `connect()` 部署映射 | 纯 Host 服务：`connect`、`routeKind`、`candidates`、`authorize` |
| `ctx.deepseekChatImport` (`@deepseek-ai/dsh-deepseek-chat-import`) | `@deepseek-ai/dsh-web-app` 默认内置行（可由 patch 设 `disabled: true` 关闭） | 单导入并发槽 `active`；归档流式暂存于 `stagingDirectory` 的无名文件 | 仅 owner：`@Remote limits()` + 两条 `ctx.connection.fetch` 路由（`/api/deepseek-chat-import/archive` 与 `/account`） |

### 1. `ctx.deepseekAccount`：登录生命周期与 Host-only 凭据释放

- **浏览器 S256 PKCE 登录**：服务向 `ctx.authorization` 注册针对 `deepseek-account-platform/default` 的 `browser` 流程；`startSignIn(client, callbackOrigin, loginSource)` 在 Host `webServer` 上为限定 loopback origin 临时挂接 `/oauth/callback` 的 `webserver/request` 监听（先于通用 RPC 鉴权），校验 `state` 并用 S256 PKCE 一次性换取 `{ version: 1, token, issuer }` 写入 `GrantRecord`。启动 `[Service.init]()` 时若发现本地 Grant 的 `issuer` 与配置的 `platformOrigin` 不一致，立即在本地删除并以未登录态继续启动（不删 API Key 与设备 ID）。
- **Remote 安全面 vs Host-only 出口**：
  - 浏览器经 `ctx.remote.account` 仅访问 `getState`、`getProfile`、`getBalance`、`getNotifications`、`getNotificationContent`、`reportNotificationEvent`、`startSignIn`、`cancelSignIn`、`signOut`、`hasRunningAccountTasks`、`watchExpiry` 与 `watch`（映射 `watchState`，剥离了 Host 专用的 `includeIdentityChanges` 参数）。所有返回均不含 token、PKCE 秘密或标记了 `role('secret')` 的 `requestHeaders` / `accountRequestHeaders`。
  - **`resolveRequestCredential(url)`（Host-only）**：严格校验目标 URL 的 origin 等于 `inferenceOrigin`（默认 `https://api.deepseek.com`）且不含嵌入式 URL 凭据；登录态缺失、正在登出、`dsh_mock_` 令牌或 loopback 签发却试图访问官方生产 API 时一律返回 `undefined`。通过后返回 `AccountRequestCredential`：`headers` 含 `x-dsh-auth-token` 及 `x-client-platform` / `x-client-version`；`credentialHeaders` 仅含 `x-dsh-auth-token`（供缓存键计算排除客户端元数据）；`reject()` 仅在本地存储仍匹配该 token 时清理 Grant（且在调用时刻的当前 `deepseekAccount` 实例上执行以跨越插件热重载，并吞掉存储异常以免掩盖上游 401）；`revoked` 信号在本地登出完成且 `deepseek-account/signed-out` 监听器返回后立即中止，从而即刻掐断在途模型、文件、搜索与抓取请求。
  - **`getPlatformSession()`（Host-only）**：面向 Desktop 原生内嵌 Usage / Top-up 页提供 `{ origin, token, userId, embeddedPageDist?, requestHeaders }`，严格绑定 `platformOrigin`（不放宽 `inferenceOrigin`），复用最近一次同 token 的 `getProfile` 稳定 `userId` 而不额外发请求。
  - **`openChatHistoryExport(client)`（Host-only）**：返回绑定到打开瞬间 `detailsLifetime` 的 `{ request, read }`，发往 `harnessOrigin` 的聊天导出接口；一旦期间切换或退出账号，旧句柄直接返回 `null`，避免跨账号续拉。
  - **`registerRunningTaskReport(report)`**：账单归属账号的模型路由在 `ctx.effect()` 中登记运行中任务探测函数，使登出确认弹窗能通过 `hasRunningAccountTasks()` 警告即将被中断的工作。
- **失效与登出语义**：上游返回 HTTP 401 或业务码 `40003` 时自动清除匹配的本地 Grant、触发非重放事件 `deepseek-account/session-expired`，再触发 `deepseek-account/signed-out` 并中止 `revoked`。主动 `signOut()` 先删除本地 Grant 立即返回未登录态，再在后台按指数退避（`logoutMaxRetries` 默认 5 次，`logoutRetryDelayMs` 1s→2s→4s→8s→16s）调用远程登出；远程失败永不恢复本地登录。

### 2. `ctx.deepseekAuth`：统一两种凭据的零存储中介

所有调用 DeepSeek API 的 Host 插件都不直接调用 `deepseekAccount.resolveRequestCredential()` 或硬编码密钥读取，而是向 `ctx.deepseekAuth` 提出 `authorize(request, signal)`（或免读存储的就绪探测 `candidates(request)`）：

- **路由注册与回退**：模型路由插件在 `ctx.effect()` 中调用 `connect(kind, route, connection)` 绑定部署配置（同一种 `kind` 重复连接抛 `DUPLICATE_CONNECTION`）：`@deepseek-ai/dsh-llm-deepseek-api-key` 连接 `'api-key'`（`deepseek-official`），`@deepseek-ai/dsh-llm-deepseek-account` 连接 `'account'`（`deepseek-account`）。未连接路由时，`'api-key'` 默认取 `DEEPSEEK_API_KEY` 发往 `https://api.deepseek.com`，`'account'` 默认取 `ctx.deepseekAccount` 发往 `DEEPSEEK_BASE_URL` 的 origin（缺省同样为 `https://api.deepseek.com`）。
- **按计费策略与对话路由排序**：

| `billing` 配置 | 当前对话模型路由（`routeKind(route)`） | 尝试顺序（再按消费方 `accepts` 过滤） |
|---|---|---|
| `api-key` | 任意 | `['api-key']` |
| `account` | 任意 | `['account']` |
| `auto` | 已连接的 `account` 路由（`deepseek-account`） | `['account', 'api-key']` |
| `auto` | 已连接的 `api-key` 路由（`deepseek-official`） | `['api-key']` |
| `auto` | 其他路由、路由未挂载或非对话上下文 | `['api-key', 'account']` |

- **Origin 绑定与校验**：若 `destination` 为相对 `path`，拼到对应部署的 origin；若为绝对 `url`，仅当其 origin 精确匹配该 `kind` 的部署 origin 且不含 URL 用户名/密码时才入候选，杜绝密钥或账号令牌被发往异源地址。API Key 经 `normalizeApiKey` 校验（拒绝空值或非法 HTTP header 字符，抛 `DeepSeekAuthError('INVALID_CREDENTIAL')`，报错只点名 `owner` 与引用名而不回显密钥）；连接配置不可解析时抛 `UNRESOLVED_CONNECTION` 并停止尝试后续候选。
- **Host 消费方全景**：模型路由（`@deepseek-ai/dsh-llm-deepseek-account`、`@deepseek-ai/dsh-llm-deepseek-api-key`）、Web 搜索与抓取（`@deepseek-ai/dsh-web-deepseek-api`、`@deepseek-ai/dsh-web-search-deepseek`）、实验性语音识别与合成（`@deepseek-ai/dsh-speech-to-text-deepseek` `/v1/tools/asr`、`@deepseek-ai/dsh-text-to-speech-deepseek` `/v1/tools/tts`）。

### 3. `ctx.deepseekChatImport`：内置流式无名暂存导入

`@deepseek-ai/dsh-deepseek-chat-import` 直接由 `@deepseek-ai/dsh-web-app`（`packages/bundle/web-app/cordis.patch.yml`）作为内置行 `id: deepseek-chat-import` 挂载在每个 Web 与 Desktop profile 中（可经 `cordis.patch.yml` 的 `disabled: true` 关闭；该包名在 `RETIRED_BUNDLES` 中登记以自动清理旧 profile 清单残留）。

- **入口与权限**：前端在 **Settings → General → Data management** 注册条目（`settings.general.group.data.item` order 92）。服务严格限定**仅 owner 可调用**：`@Remote limits()` 拒绝一切非 owner principal（`deepseekChatImport/owner-only`），上传与账号导入两条 HTTP 路由挂载在仅限 owner Peer 的 `ctx.connection.fetch` 上，并共享单个并发槽 `this.active`（并发请求报 `busy`）。
- **无名磁盘暂存 + `archiveFd` 流式解包（不整包进内存）**：
  - 浏览器上传（`POST /api/deepseek-chat-import/archive`，`requestBody: 'streaming'`）与账号直导（`POST /api/deepseek-chat-import/account`，通过 `ctx.deepseekAccount.openChatHistoryExport` 发起并轮询导出任务后，**不带账号请求头**拉取签名下载链接）都将响应体交给 `stageBody()`（`packages/account/deepseek-chat-import/src/staged-archive.ts`）。
  - `stageBody()` 在 `stagingDirectory`（`dsh-web-app` 显式设为 `$DSH_HOME/cache/deepseek-chat-import`，避免系统 `/tmp` 走内存盘；未覆写时默认系统临时目录下 `dsh-deepseek-chat-import`）创建 `0600` 文件后**立即 `unlink()` 删除目录项**，保留已打开的 `FileHandle` 流式落盘，默认接受最高 `maxUploadBytes = 5 GiB`（匹配 DeepSeek 导出 API 上限）。由于文件无名，导入结束关闭句柄或 Host 异常退出时操作系统立即回收磁盘空间。
  - `openExportArchive(fd, maxEntryBytes)`（`packages/account/deepseek-chat-import/src/archive.ts`）经 `yauzl.fromFdPromise` 直接从 `archiveFd` 读取 ZIP 中央目录，逐条按需解压并前置校验单条目解压上限 `maxEntryBytes = 256 MiB`。导入按 `chat_session_index.json` 选取最近更新的最多 `maxSessions = 1000` 条对话，分「图片附件落库 pass」与「逐对话转换写入 pass」执行；每条对话先经 `validateSessionLog` 校验，再通过 `ctx.sessionData.create` + 短生命周期 `ctx.agents.createFromData` 写入持久化与投影检查点并挂入目标 Workspace，全程以 `application/x-ndjson` 向浏览器回传进度与最终结果。

---

## 三、第三方连接器（`packages/connector/`）

### 1. 架构铁律与四块共享基础设施

DSH 的第三方连接器严格遵守一条架构约束：**连接器不向 `agent-loop` 添加专有逻辑或自定义执行钩子**，而是作为应用组合包把外部服务接入既有 capability seams——CLI 类连接器组合 `skills` + `subprocess` + `systemPrompt` 运行时上下文，托管 MCP 类连接器组合 `mcpManager` + `credentials` + `authorization` + `systemPrompt`。四块共享设施把重复样板抽离出各个连接器包：

| 共享设施 | 挂载位置 | 核心职责 |
|---|---|---|
| `ctx.cliAccounts` (`@deepseek-ai/dsh-cli-account`) | `dsh-base` | 接管 CLI 类连接器的可执行文件路径与账号操作：在运行时上下文（order 220）注入平台感知的绝对路径指令（POSIX vs PowerShell，未就绪或执行主机锁定在远端时省略）；经 `ctx.subprocess` **单并发**执行账号命令（普通命令 `commandTimeoutMs` 默认 30s，`awaitsUser` 固定 10 分钟，stdout 上限 1 MiB、stderr 尾 4 KiB）；仅放行属于 `authorizationHosts` 的无凭据 HTTPS 链接；失败**只返回并记录 `{ command, exitCode }`**，严禁回显原始 CLI 输出以防泄露令牌或二维码会话；若挂载了 `ctx.connectorAccounts` 则自动投影到 Plugins 页 |
| `ctx.upstreamSkills` (`@deepseek-ai/dsh-upstream-skills`) | `dsh-base` | 面向「指南仅存于厂商 GitHub 仓库」的 CLI 连接器（如企业微信、腾讯会议）：插件仅打包入口 `SKILL.md` 并锁定 `{ repository, commit, directory, exclude, license, bytes, sha256 }`（由 `scripts/upstream-skills-digest.ts` 生成）；运行时从 `skillsUrls`（默认 `https://codeload.github.com`，超时 120s）下载 tarball，在内存中完成路径安全、字节上限与确定性内容摘要校验后，原子发布到 `$DSH_HOME/cache/<name>/<profile>/skills-<digest16>` 并以 `bundled` 优先级注册到 `ctx.skills`；通过 `ready` / `install` 与 `cliAccounts` 的 `prepare` 阶段联动 |
| `ctx.mcpAccounts` (`@deepseek-ai/dsh-mcp-account`) & `ctx.connectorAccounts` (`@deepseek-ai/dsh-client-ui-connector-account`) | `dsh-web-app` | `ctx.connectorAccounts` 是 Plugins 页统一的账号展示注册表（Host Remote `connectorAccounts`），统一绘制账号区块、标题状态角标、启用后引导弹窗与操作结果通知（仅发起操作的浏览器标签页自动打开授权页并弹出结果提示），连接器包**无需自带任何浏览器端 UI 代码**；`ctx.mcpAccounts` 将 `ctx.mcpManager` 的服务器状态与 Host 侧 OAuth 操作（`startAuthorization`、`cancelAuthorization`、`signOut`、`restart`）适配为 `mcp:<server>` 账号源登记进 `ctx.connectorAccounts` |
| `@deepseek-ai/dsh-client-ui-connectors` | `OPTIONAL_BUNDLES`（实验性可选包，默认关闭） | 在 Plugins 页增加 **Connectors** 标签页：上半区展示全部官方连接器（含未安装项的图标与中英功能预览 `preview.svg` / `preview.zh.svg`）并按 `<pkg>@<DSH_CLIENT_VERSION>` 发起按需安装；下半区管理 profile patch 中的自定义 `@deepseek-ai/dsh-mcp-manager/server` 行（增改测启删，将 bearer token 与标记为 secret 的 header/env 写入 `ctx.credentials` 并存为 `${credential:MCP_<NAME>_<FIELD>}`，OAuth 行自动接入 `ctx.mcpAccounts`），并支持从 Codex (`config.toml`) 与 Claude Code (`.claude.json`) 扫描导入服务器定义（刻意不复制密钥、header、环境变量与 OAuth 凭据） |

### 2. 七个官方 `CONNECTOR_BUNDLES` 全景

`packages/util/official-bundles/src/bundles.ts` 声明的 7 个官方连接器恰好落入两种清晰拓扑（CLI 类 4 个、Hosted-MCP 类 3 个）：

| 包名 | 拓扑 | 底层 CLI / 托管端点 | 组合的 `ctx` Seam / 服务 | 凭据与授权归属 |
|---|---|---|---|---|
| `@deepseek-ai/dsh-feishu` | CLI | 官方 `lark-cli`（`@larksuite/cli`，内嵌指南） | `ctx.cliAccounts`、`ctx.skills`、`ctx.subprocess` | 厂商 CLI 默认配置（授权域 `feishu.cn` / `larksuite.com`） |
| `@deepseek-ai/dsh-wecom` | CLI | 官方 `wecom-cli`（`@wecom/cli`） | `ctx.cliAccounts`、`ctx.upstreamSkills`、`ctx.subprocess` | 厂商 CLI 默认配置（授权域 `work.weixin.qq.com`） |
| `@deepseek-ai/dsh-dingtalk` | CLI | 官方 `dws`（按固定 release 下载二进制 + `dws-skills.zip` 缓存） | `ctx.cliAccounts`、`ctx.skills`、`ctx.subprocess` | `~/.dws` 与系统钥匙串（授权域 `login.dingtalk.com`） |
| `@deepseek-ai/dsh-tencent-meeting` | CLI | 官方 `tmeet`（`@tencentcloud/tmeet`） | `ctx.cliAccounts`、`ctx.upstreamSkills`、`ctx.subprocess` | `~/.tmeet` 与系统钥匙串（授权域 `meeting.tencent.com`） |
| `@deepseek-ai/dsh-notion` | Hosted-MCP | `https://mcp.notion.com/mcp`（Streamable HTTP） | `ctx.mcpManager`、`ctx.systemPrompt`、`ctx.mcpAccounts` | `ctx.credentials` 的 `mcp-client/notion` `GrantRecord` + Host 回环 OAuth |
| `@deepseek-ai/dsh-tencent-docs` | Hosted-MCP | `https://docs.qq.com/openapi/mcp`（Streamable HTTP） | `ctx.mcpManager`、`ctx.systemPrompt`、`ctx.mcpAccounts` | `ctx.credentials` 的 `mcp-client/tencent-docs` `GrantRecord` + Host 回环 OAuth |
| `@deepseek-ai/dsh-linear` | Hosted-MCP | `https://mcp.linear.app/mcp`（Streamable HTTP） | `ctx.mcpManager`、`ctx.systemPrompt`、`ctx.mcpAccounts` | `ctx.credentials` 的 `mcp-client/linear` `GrantRecord` + Host 回环 OAuth |

三款 Hosted-MCP 连接器均默认启用 `toolLoading: 'on-demand'`（避免未加载时把数十个工具定义重复塞入每次模型请求前缀），并在 `ctx.systemPrompt` 注入前缀稳定的命名与连接引导；未授权时不暴露工具，卸载或关闭后保留 `mcp-client/<server>` 本地 Grant 以便重装复用，需显式登出或删除记录才清除。有关 MCP 桥命名规则与工具同步细节见 [`02-external-ecosystem.md`](./02-external-ecosystem.md)。

### 3. 按版本发布、默认不内置与 `OFFICIAL_CONNECTOR_CATALOG` 离线索引

7 个 `CONNECTOR_BUNDLES` 作为 DSH 公开成员与主版本**同步发布同一版本号**，但**刻意不打进默认安装依赖**，Plugin Manager 也不会在安装前将其列入已安装清单，而是由用户按需安装到目标 profile（通过 `dsh plugin --profile web add <package>` 或 Connectors 标签页按 `<package>@<DSH_CLIENT_VERSION>` 安装）：

- **为何不随默认安装包出货**：CLI 连接器携带第三方厂商平台二进制、受 pnpm 构建脚本审批约束的安装脚本（如 `@larksuite/cli`、`@tencentcloud/tmeet`）或外部大体积资源，且多数用户只需其中少数外部应用；剥离出默认安装可保持核心发行包轻量化并收敛供应链攻击面。
- **离线索引如何工作**：`packages/util/official-bundles/src/catalog.generated.ts` 由 `pnpm gen-official-bundle-catalog` 按 `CONNECTOR_BUNDLES` 顺序离线生成 `OFFICIAL_CONNECTOR_CATALOG`（包含 `packageName`、可选 `platforms` 声明、多语言 `meta.title`/`meta.description` 与内联 base64 SVG `meta.icon`），不依赖包是否已安装或 npm registry 是否可达，供插件推荐技能（`packages/extensions/plugin-recommendations/src/skill.ts`）离线发现并引导安装；Web 侧的 `@deepseek-ai/dsh-client-ui-connectors` 则额外在包内携带双语功能预览图，使用户在安装前即可预览并在同一界面触发按需安装。

> **[Watchpoint W4] 连接器不激活或工具不可见**：排查四件事：（1）Hosted-MCP 连接器依赖 `mcpManager`（仅 Web/Desktop 与 SDK 组合挂载），在 `headless` 等 profile 下不会激活；（2）CLI 连接器在 `prepare`（二进制或 `upstreamSkills` 下载）未完成前，刻意**不向模型注入 CLI 路径，也不向 Skill 目录列出入口技能**；（3）当 `ctx.toolExecHosts` 将会话锁定在远端执行主机时，`cliAccounts` 刻意不注入本机 CLI 路径；（4）自定义 MCP 服务器不可与已加载官方连接器同名（如 `notion`），否则第二次注册会因名称与 `mcp-client/<name>` 键冲突被 `mcpManager` 拒绝。

---

## 四、关键不变量与失败面速查

| 场景 | 错误码 / 行为 | 架构不变量 |
|---|---|---|
| `.credentials.yaml` 权限过宽 | 启动/重载/写入前抛错，提示 `chmod 600` | POSIX 下 `mode & 0o077 !== 0` 必在读取前拒收 |
| 同 key 并发授权或未落盘 | `AuthorizationError`: `ALREADY_IN_FLIGHT` / `NOT_COMMITTED` | 单 key 串行；必须观测到本次 `record-updated` 且记录仍存在 |
| 账号令牌被上游 401 或业务码 `40003` 拒绝 | 清理匹配 Grant，触发 `deepseek-account/session-expired` 与 `signed-out`，中止 `revoked` | 仅清理与发送令牌一致的 Grant；旧代响应绝不误删新登录 |
| `deepseekAuth` 密钥格式错误或部署不可解析 | `DeepSeekAuthError`: `INVALID_CREDENTIAL` / `UNRESOLVED_CONNECTION` | 报错只命名 `owner` 与引用名；遇不可解析候选立即停止，不静默降级 |
| 聊天导入超限、越权或落盘失败 | `deepseekChatImport/owner-only` / `too-large` / `staging-failed` / `busy` | 单 Host 单导入槽；归档流式写无名暂存文件（≤5 GiB），单条目 ≤256 MiB |
| CLI 连接器命令异常退出 | 页面与日志仅显示 `{ command, exitCode }` | 严禁透出原始 stdout/stderr 或异常文本，阻断凭据/二维码泄漏 |

---

## 五、源码入口与核验

| 路径 | 角色 |
|---|---|
| `packages/credentials/credentials/src/index.ts` | `ctx.credentials`（`CredentialProvider`）、`credentialRef`/`credentialKey` 品牌构造、故障隔离扇出与无服务回退辅助 |
| `packages/credentials/credentials/src/types.ts` | Client 安全类型面：`CredentialRef`、`CredentialKey`、`CredentialRecord`、`CredentialInfo` 与事件声明 |
| `packages/credentials/credentials-local/src/index.ts` | 四层优先级解析、`assertOwnerOnly`、`maskCredential`、锁写与 `chokidar` 热重载 |
| `packages/credentials/authorization/src/index.ts` | `ctx.authorization`（`AuthorizationService`）、单 key 单尝试、交互直达路由与双重提交确认 |
| `packages/api/settings-controller/src/credentials.ts` | `ctx.credentialsController`：`ctx.remote.credentials` 批控、字段投影与单向写入边界 |
| `packages/settings/settings/src/redact.ts` | `redactSecrets()`：按 Schema 剥离全部 `role('secret')` 字段并生成侧车元数据 |
| `packages/account/deepseek-account/src/index.ts` | `ctx.deepseekAccount`：PKCE 登录、Remote 安全面与 Host-only `resolveRequestCredential` / `getPlatformSession` / `openChatHistoryExport` |
| `packages/account/deepseek-auth/src/index.ts` | `ctx.deepseekAuth`：`connect`、计费排序、origin 绑定与统一鉴权释放 |
| `packages/account/deepseek-chat-import/src/index.ts` | `ctx.deepseekChatImport`：owner-only `limits()`、单并发槽与上传/账号导入路由注册 |
| `packages/account/deepseek-chat-import/src/staged-archive.ts` | `stageBody()`：无名暂存文件（`open` + `unlink`）与字节上限截断 |
| `packages/account/deepseek-chat-import/src/archive.ts` | `openExportArchive()`：基于 `archiveFd` 的 `yauzl` 流式解包与单条目大小护栏 |
| `packages/connector/cli-account/src/index.ts` | `ctx.cliAccounts`：CLI 路径上下文、单并发有界命令执行与脱敏失败报告 |
| `packages/connector/upstream-skills/src/index.ts` | `ctx.upstreamSkills`：固定 commit+SHA-256 归档校验、缓存发布与 Skill Provider 注册 |
| `packages/mcp/mcp-account/src/index.ts` | `ctx.mcpAccounts`：将 `ctx.mcpManager` 状态与 OAuth 生命周期适配到账号注册表 |
| `packages/client/ui-connector-account/src/index.ts` | `ctx.connectorAccounts`：Plugins 页统一账号视图与发起端浏览器通知 |
| `packages/experimental/client-ui-connectors/src/index.ts` | Connectors 实验性标签页：官方连接器发现/安装、自定义 MCP 行与 Codex/Claude Code 导入 |
| `packages/util/official-bundles/src/bundles.ts` | `CONNECTOR_BUNDLES`（7 个官方连接器）、`OPTIONAL_BUNDLES` 与 `RETIRED_BUNDLES` 权威清单 |
| `packages/util/official-bundles/src/catalog.generated.ts` | `OFFICIAL_CONNECTOR_CATALOG` 离线元数据目录 |

> 承重词按 [`canon/GLOSSARY.md`](../../canon/GLOSSARY.md) 的 DSH 原文用；本页自己的分类与指标不是 DSH 的词。
