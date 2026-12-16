# 09 · 源码级差异审计：类型通过、启动成功之后仍会错的东西

这一章不重复 01–08 的“按章节迁移说明”，而是回答一个更窄的问题：**从 `dsh-v0.2.2-rc.5` 到 `dsh-v0.3.0-rc.2`，哪些变化即使编译通过、插件能加载、界面能打开，仍可能悄悄改变行为或让功能失效？**

结论的核对口径：

- 起点 `dsh-v0.2.2-rc.5`（`9c2670d3bce5275e0d1610272958121af87787bb`），终点 `dsh-v0.3.0-rc.2`（`3c8592f5417a5cb74e52832ac656260f3a3b58ee`）。
- 一手材料：两 tag 的源码与 `package.json`、生成的 `docs/config-catalog.md`、`docs/tool-catalog.md`、`docs/subsystems/*.md`（含生成的 Cordis API 区域）、各包 README、`docs/upgrade-guide` 新增的 135 篇指南、`docs/persistence-changes` 新增的 16 份记录、`packages/bundle/*/cordis.patch.yml` 与 `presets/`。
- 本目录原有章节（00–08 原稿）引用了 135 篇新指南中的 93 篇；本轮补充后在正文覆盖 95 篇，原先未引用的 42 篇仍完整列在 [§9](#九42-篇未在原目录出现的升级指南)。
- **指南的版本目录名不等于它在 `rc.5` 里已经存在。** 例如 `exec-host`、`client-ui-rewind`、`dsh-session-store` 都是 `rc.5` 之后才出现或拆分的；对“从 rc.5 直接升级”的人来说，它们是新能力/新包，不是“把旧包改个名”。判断一个 API 是否在 rc.5 存在，以 `git grep <symbol> dsh-v0.2.2-rc.5` 为准。

---

## 零、先分清三种“变了”

| 类型 | 典型表现 | 单靠 typecheck/冒烟测试能否发现 |
|---|---|---|
| **硬失败** | 包/子路径/命名导出不存在、服务方法不存在、插件行找不到包、Cordis 插件入口不是 `apply` | 基本能（但只在真正加载对应 JS 入口时，`import type` 不会） |
| **静默降级** | 注册成功但永远不显示；多传的第二个参数被忽略；未知包名被跳过；配置字段被忽略；路由返回 401/503；可选服务缺失导致插件停在 pending | **几乎不能**。需要看“寄存器→效果”是否真的出现 |
| **语义漂移** | 同名 API 返回值/默认值/时序/持久化含义/模型可见文本变了；旧日志能读但解释不同 | 只能靠行为测试和旧数据样本对比 |

对每一条变化，至少问四个问题：

1. **注册成功了吗？**（没有报错不等于注册成功）
2. **效果真的发生了吗？**（界面出现、工具可见、模型收到新文本、事件写入日志）
3. **反例也符合预期吗？**（被限制/被禁用/换 scope 后应该消失的确实消失）
4. **重启、恢复、fork、回滚后还成立吗？**

---

## 一、迁移方式本身会制造的假象（先排除）

这些不是 DSH 0.3.0 的“新 bug”，但会让迁移质量测试得出错误结论，先排除：

| 假象 | 原因 | 验证方法 |
|---|---|---|
| 在 profile 里装了同名包，就以为替换了 bundle 的行 | `bundle-row-package-selection`：bundle 行加载该 bundle `dependencies`/`optionalDependencies` 里的包，不再优先 `profile/node_modules` | 在 profile 里放一个改了描述/行为的同名包，抓模型工具列表或实际加载 path；要替换必须 disable 原行并按路径插入新行 |
| `--dump-config` 里看不到某配置值，就以为没生效 | 派生值（如 `tool-fs.applyPatch`）不写入 dump；dump 展示的是合并后的行配置，不是运行时解析结果 | 看实际模型请求的工具列表、日志、`ctx` 服务状态 |
| `dsh.client.inject` 列了某包，就以为它是依赖 | `dsh.client.inject` 只是信息性元数据，不是加载/激活顺序；引用一个已不存在包时模块图对 `graphRows.get(name) === undefined` 直接 `continue` | 浏览器模块表/控制台、实际打开对应 UI；`dsh.client.inject` 不能代替 Cordis `inject` |
| 启动出现 `disabling profile plugin row` 后只加 `allow-version` | 豁免是精确的 `包@版本 × 运行时版本`，且只绕过兼容性预检，不修复代码层面缺失的导出/服务/槽 | 重新启动、检查版本对；恢复插件代码后撤销豁免 |
| 旧 `lib/` 或旧浏览器 bundle 还在用 | Client 插件服务的是构建后的 `lib/client.js`，不是源码；旧 bundle 可能带旧 `meta`/样式/manifest | 重新构建并刷新页面；确认 `lib` 时间戳和 `dsh.client` 元数据 |
| 只跑 `tsc`/`vitest` 就认为运行时没问题 | 类型层可以 `import type`；Node ESM 缺命名导出、浏览器缺模块表项、`ctx` 服务缺注入都只在运行时暴露 | 用 Node 真正 `import()` 每个入口；在浏览器实际加载插件、触发功能 |
| 两个版本的 DSH 共享同一个 Session 存储目录 | 新写入的 `workspace-root/change` 等事件没有 `ignorable` 标记，旧 reader 会拒绝整条日志；SQLite 存储升级后旧版打不开 | 迁移测试期间隔离 `DSH_HOME`/Session 目录；回滚前备份并禁止混跑 |
| 以为自动迁移已经把手改补丁也搬好了 | 加载 profile 会自动移除退役 bundle、改写 `package.json`，但 `cordis.patch.yml` 中的旧覆盖、旧行 id、旧配置字段不会被自动改写 | 迁移前后对比 `package.json`、`cordis.patch.yml`、`compatibility.json`；看启动日志 |
| 把中间 alpha 的变化当成 rc.5 的“改名” | 指南按版本线归档，部分包只在 0.2.3-alpha.* 存在过 | `git ls-tree`/`git grep` 确认旧 tag 里是否真的有该包/符号 |

---

## 二、装配期：服务、注入与根注册表（最容易“静默不启动”）

### 2.1 已删除的服务方法（来源：`docs/subsystems/*.md` 生成的 Cordis API 逐 tag 对比）

下面这些在 rc.5 的生成 API 中存在、在 rc.2 中消失；有些已有升级指南，有些只在源码里能看到。

| 旧 API | 现状/替代 | 典型症状 |
|---|---|---|
| `ctx.sessionFileReferences` / `SessionFileReferences` | 删除；文件引用由 `ctx.fileReferences`（`FileReferenceService`）直接拥有 `fileReferences` Remote namespace | 编译报错；纯 JS 调用 `undefined.list`；`/api/fileReferences` 客户端调用链变化 |
| `ctx.agentLoop.createAgent()` / `resume()` / `createFromData()` | 改为私有；用 `ctx.agents.create()` / `resume()` / `createFromData()` | 编译报错，或运行时 `is not a function` |
| `ctx.connection.requestRejection()` / `admitConnection()` / `authorizeIndex()` / `authenticatedUrl()` / `peer()` | 删除；鉴权改由 `webserver/authorize`、`connection.authentication`、路由 `auth` 策略承担 | 自定义路由/壳层的入口请求 401/403/503；旧代码抛 `is not a function` |
| `ctx.deepseekAccount.resolveToken()` / `rejectToken()` | 删除；`ctx.deepseekAccount.resolveRequestCredential(url)`（Host-only）或由 `ctx.deepseekAuth` 在请求时取凭证 | 自定义 DeepSeek provider/请求链路拿不到凭证或编译失败 |
| `ctx.sessionController.workspaceDesktop()` | 删除；桌面文件操作改走 `desktopFiles` Remote | 桌面相关按钮/远程方法失效 |
| `ctx.sessionProjectionCache.cachedSnapshot()` / `cachedPredecessorTitle()` / `hydratePrepared()` / `coldSnapshot()` | 删除；用 `ctx.sessionProjections.getProjectionsFromCache()` / `getProjections()` | 列表标题、预热、冷快照逻辑失效 |
| `ctx.sessionProjections.snapshot()` / `checkpoint()` / `restoreFloor()` / `viewCheckpoint()` / `restore()` / `hydrate()` | 删除；用 `getProjections()`、`getProjectionsFromCache()`，checkpoint 类型改为内部/新行接口 | 会话恢复、投影读取失效 |
| `ctx.sessions.create()` / `fork()` 与旧 `prepare(id?, options)` 签名 | 删除/改签名；用 `ctx.sessionData.create/open/fork` + `ctx.sessions.prepare(data, options)` | 自定义工厂/脚本创建会话失败 |
| `ctx.tools.register(def, options)` 的 `when`；`executable()`、`resolve()`、`definitions()`、`schemas()`、`setExecutor()`、`get(..., toolSet)` | 删除/改写；见 [§三](#三工具与提示词最多能跑但行为不同的部分) | 条件工具变成“永远可见”；旧查询方法抛 `is not a function`；无 root 时 `TOOL_REGISTRY_UNAVAILABLE` |
| `ctx.tools` 相关导出：`ToolRegistrationOptions`、`ToolActivationContext`、`ToolActivationError`、`ResolvedToolSet`、`ToolExecutor`、`ToolExecutorUnavailableError`、`ToolModelInput`、`ToolPromptSection` | 删除 | 编译失败；JS 动态 import 缺导出 |
| `ctx.tools.register` 的 `ToolDefinition.host` | **新增**；默认只在本地运行 | 自定义工具在 SSH/exec-host 会话里报 `HOST_UNSUPPORTED`（在 policy 之前） |
| `ctx.actionCards.act(agent, callId, ...)` | 参数改名/改义为 `cardId`（`ActionCardId`） | 编译报错；JS 传旧 callId 找不到卡片 |
| `ctx.forge.register()` / `readiness()` / `watch()` / `refresh()` / `session.watch()` / `forgePanel.*` 多处签名 | 新增/要求 `hosts`、`label`、`changeRequestNoun`、`signIn`、`reviewEvents`、`head`、`options`、`fresh` 等 | 编译报错；自定义 Forge provider 注册即抛；面板不刷新/列表缺项 |
| `ctx.worktrees.cleanupOf(session)`、`ctx.forgePanel.worktreeCleanup(session)`、`ctx.forgePanel.refresh(session)` | 参数改为 `SessionId`；`ctx.worktrees.restore` 的 `onPhase` 不再收到 `fetch` | 编译报错；JS 传 `Session` 对象后查不到 |
| `ctx.cordisInspect.resolveClientQuery(agent, ...)`、`ctx.dynamicCordisRunner.resolveInspectQuery(agent, ...)` | 参数由 `Agent` 改为 `SessionId` | 自定义 inspect provider 行为不匹配/运行时类型不匹配 |
| `ctx.userQuestions.ask` 的 `approval` intent | `always?: string` 改为 `remember?: { approve, reject }` | 旧审批 UI/调用者拿不到“总是允许”选项；新字段校验失败 |
| `ctx.skills.list/snapshot/get` | 新增 `host` 查询维度；带 `host` 的查询不缓存 | 远程主机上的 skill 明明存在却找不到，或本地 skill 在 `allowHostSwitch: false` 下被过滤 |
| `ctx.planMode` / `ctx.permissionPresets` / `ctx.messageFeedback` | 错误类型/事件/注入变化；`feedback/committed` 删除、`inspectSession` 删除 | 冷反馈写入、旧监听器、旧错误类判断失效 |

### 2.2 注入关系变化（来源：`docs/config-catalog.md` 的 `inject` 行逐包对比）

Cordis 的 `inject` 未满足时插件只是停在 pending，**不会抛错**；表现常常是“服务明明在却功能没出现”。自定义组合必须补齐：

| 包 | rc.5 注入 | rc.2 注入 | 后果 |
|---|---|---|---|
| `dsh-agent-loop` | `agents, sessions, llm, tools, systemPrompt, sessionProjections` | 再加 **`sessionData`** | 缺 `sessionData` provider 时 AgentLoop 不发布工厂，创建 Agent 失败 |
| `dsh-system-prompt` | 无 | **`sessionProjections`** | 拼提示词的插件全部等待；会话无系统提示 |
| `dsh-compaction-basic` | `llm, tokenMeter, sessions` | 再加 **`sessionProjections`** | 压缩插件不启动 |
| `dsh-deepseek-chat-import` | `typert, connection, sessionPersistence, workspaceRegistry` | 再加 **`agents, sessionData`** | 导入入口不出现/导入失败 |
| `dsh-llm-deepseek-account`、`-api-key`、`dsh-web-deepseek-api`、`dsh-web-search-deepseek` | 原注入 | 再加 **`deepseekAuth`** | DeepSeek 路由没有认证服务，模型/搜索调用失败或 provider 不启动 |
| `dsh-tool-web` | `tools, web, systemPrompt` | 再加 **`agents`** | Web 工具不启动/不能按 Agent 裁剪 |
| `dsh-tool-goal` | `agents, goals, tools, systemPrompt` | 再加 **`sessionProjections`** | Goal 工具不出现 |
| `dsh-tool-agent-team` | `agentTeams, subagents, tools, systemPrompt` | 再加 **`agents`** | Team 任务工具不出现 |
| `dsh-working-directory` | `fs, sessionProjections, systemPrompt` | 去掉 `systemPrompt`；另挂 **`dsh-working-directory-context`** 才能把 cwd 给模型 | 模型请求里没有 `Current working directory` |
| `dsh-message-feedback` | `sessionPersistence, sessions` | `sessions, sessionProjections`；Remote 操作需 Session controller 才能恢复冷会话 | 冷会话反馈读取/评分失败 |
| `dsh-session-projection-cache` | `storageDomain, sessionProjections, sessions` | `storageDomain, sessionData, sessions` | 缓存/checkpoint 不工作 |
| `dsh-session-query-sqlite` | `sessions` | 再加 **`sessionProjections`** | SQLite 查询服务不启动 |
| `dsh-session-reference` | `sessionQuery` | 再加 **`sessions, sessionProjections`** | 跨会话引用不工作 |
| `dsh-sdk-jsonrpc-server` | `agents, workingDirectory` | 去掉 `workingDirectory` | 没有 cwd 服务时 `session/working-directory/*` 请求直接报错 |
| `dsh-client-connection` | `credentials` | 无（Token/credentials 职责迁移） | 自定义壳层需要显式挂 authentication-token |
| `dsh-client-hmr` | `clientModules, webServer` | `clientModules` | HMR 不再注册匿名 `/plugins/events`，改走认证 Remote 流 |
| `dsh-action-cards` | `tools, agents, sessionProjections, remoteAccess` | 去掉 `tools` | `propose_action` 工具消失（改由回答中的 fenced block 产生卡片） |
| `dsh-tool-subagent` | `tools, subagents, systemPrompt, sessionProjections` | 去掉 `sessionProjections` | 自定义子代理/模型选择路径需确认 |

### 2.3 根工具注册表不是“可选加速器”

- `dsh-tools` 自己只提供注册表路由；**必须另挂一个 root registry**（`dsh-tool-registry-native` 或 `dsh-tool-registry-ptc`，行 id 通常是 `tool-registry-native` / `tool-registry-ptc`；插件的 `name` 是 `native-tool-registry` / `ptc-tool-registry`）。
- 没有可用 root 时：`ctx.tools.get()`、`getAll()`、`execute()` 抛 **`TOOL_REGISTRY_UNAVAILABLE`**（旧码名 `TOOL_EXECUTOR_UNAVAILABLE`）；`register()` 本身仍能成功，于是“注册了但模型看不到任何工具”。
- root 被卸载后保持“已选但不可用”，**不会回退到 native**。PTC root 缺少 runtime 会在启动阶段停止应用；自定义组合必须保证 runtime 存在，且 `language: 'typescript'`。
- 一个 scope 只能选一个 root；`setRoot` 冲突会抛错。`tools/change` 监听器抛错会**使该次选择/注册回滚**（这是 Cordis emit 错误隔离与贡献事务的组合，见 01 §3 / 02 §7）。

### 2.4 自定义 AgentFactory / SessionObservation

- 自定义 `AgentFactory` 必须新增 `createFromData(ownerCtx, data, options)`，并在失败/卸载时关闭被交出的 data；否则 `ctx.agents.createFromData` 无法工作。
- 自定义 `SessionObservation` 对象要新增 `data`；只读/冷观察路径依赖它。
- 所有 `Session` 构造都改为“先有 SessionData，再 `Session.fromData` / `sessions.prepare(data, { mode })`”；旧的 `ctx.sessions.create/fork` 已删。

### 2.5 自定义 Web 组合必须列出的行（Client 面，缺了对应能力/插件不可用）

不是“可选优化”，缺了就在浏览器里缺模块或插件停在 pending：

- `ui-react`：提供 `react`、`react/jsx-runtime`、`react-dom`、`react-dom/client`、`@tanstack/react-virtual` 这五个模块 id。**Web shell 自己不再打包 React**；缺少时典型错误是 `require("react/jsx-runtime") missed the module table`。
- `ui-slots`、`ui-primitives`、`ui-dockkit`：`immediately: true` 的动态插件包；自定义 roster 要在 `cordis.yml`/bundle 里列出这三行，并用 `/client` 作为推荐 specifier。
- `ui-responsive`：提供 `useMediaQuery`/`useMobile`；注入 `uiResponsive` 的插件（composer、session panel、model selector、agent preset、inspector、forge 等）缺它会保持 pending。
- `ui-session-status`：提供 `ctx.uiSession.sessionStatus` 和 `useSessionStatus`；只挂 `ui-session` 不再有状态表；使用 `useSessionStatus` 的插件必须带这一行。
- `authentication-token`（或你自己的认证 provider）：Web 路由默认 `auth: 'required'`；没有可用的认证 provider 时受保护请求返回 503，而不是自动放行。
- 每个 page 只能有一个 React provider；替换 `ui-react` 行后必须**重新加载页面**，否则旧 bundle 仍持有旧 React 实例，新 bundle 会报 `Cannot read properties of null (reading 'useState')`。

---

## 三、工具与提示词：最多“能跑但行为不同”的部分

### 3.1 `ctx.tools`：最危险的“参数被忽略”

- `ctx.tools.register(tool, { when })` 的新签名只有一个参数；**多余的第二个参数不会报错，`when` 不再被调用**。原来按步骤/Agent 条件隐藏的工具会变成始终注册/可见。替代方案是按 Agent 的 `AgentToolRegistry`（`set(agent, names)`，在 `agent/created`、状态变化、`agent-preset/selected` 等时机更新），并由 provider 在 `ctx.tools.getAll(agent)` 中体现。
- `ctx.tools.get(name, scope)` 现在从选定 root 读取；PTC root 只有 `run_code`，不再列出绑定工具。`schemas()`/`definitions()` 没有替代；保留自己注册的 definition 或使用 `getAll()`。
- `restrict({ allow, deny })`：`allow` 必须指向继承来的注册/包含；`deny` 可以提前拒绝尚未出现的名字。限制会隐藏工具的 `guidance` 段。旧 `allow` 依赖“全局注册表始终可见”的插件需要检查。
- `ToolDefinition.guidance` 是新的“随工具可见性出现/消失”的系统提示段；文件工具（read/write/edit/apply_patch/glob/grep）现在用它。用 `systemPrompt.section()` 独立注册的工具说明**不会**随工具限制消失。
- `ToolExecutionInput.toolSet` 删除，改 `toolStep`；`parent` 从 token 变为 `{ token, host? }` 形状；`exec.definition` 是本次执行解析到的定义；`parent` 现在也承载执行宿主目标。
- `executeToolBatch(input, pipeline)` 去掉 `maxParallel`（用 `DEFAULT_MAX_PARALLEL_TOOL_CALLS`），`ToolExecutionSource.get()` 变必需，`reject(name, nested)` 改为 `reject(exec)`。
- 错误码：无 root 时为 `TOOL_REGISTRY_UNAVAILABLE`；宿主不支持/不可用时为 `HOST_UNSUPPORTED` / `HOST_UNAVAILABLE`；不再产生 `TOOL_ACTIVATION_FAILED`。

### 3.2 System Prompt：重复名字、裁剪、增量更新

- `section()` 不再因同名而抛错：**同一 scope 内后注册的覆盖先注册的**，释放后恢复前一个；最近 scope 覆盖外层。旧代码依赖“重名即启动失败”来发现冲突的，升级后要自己检查。
- `AssembleContext` 新增 `session`；工具回调参数由 `toolSet` 改为 `toolStep`（旧代码里 `context.toolSet` 会编译失败/为 `undefined`）。`PromptAssembly` 新增 `systemUpdates(retry)`；自定义循环不再能只靠 `assemble()` 的 `sections` 自行写系统消息，否则会错过增量/压缩后的重建。
- 每个 section/notice 会被 **trim**（包括 `interpolate: false` 和 `complete`），内部空白保留；仅空白变化不发更新。依赖段落前后空白的自定义提示文本会变。
- 新增 `replacement` / `retirement`；section 被释放且没有同 scope 可见注册时发一条 retirement；`complete` 段落通过 notice 取代之前的系统段，而不是只覆盖初始节点。`renderPrompt()` 会过滤 `retire` 项。`system/message` 的 `source.sections` 现在按 source 记录 `state/order/contentIndex/noticeIndex`；自定义 transcript/SDK adapters 必须累计。
- `personaPrefix`/`personaSuffix` 变为 `Volatile<string>`：改配置不再重挂插件，而是作为普通 section 更新到达会话；`{cwd}` 等变量仍需由 context 插件提供。
- `toolOrder` 在 `assemble()` 时校验：列出的每个名字都必须被 scope 自己的/继承的注册或 union 提供，或由 root 声明；native root 下列 `run_code` 会失败。
- `system-prompt` 需要 `sessionProjections`，见 §2.2。缺少时不是“提示词少一段”，而是插件停在 pending。

**Plan mode 也是一个“系统提示行为变化”点**：`plan:policy` 进入后保留在历史中，退出只追加/更新 `plan:status`；首次进入、退出、再进入和压缩后的文本/时序都与 0.2.2 不同。`exit_plan_mode` 的 `PlanModeError` 代码（`PLAN_NOT_ACTIVE`、`PLAN_STATE_UNAVAILABLE`、`PLAN_REVIEW_INTERRUPTED`）也取代了旧的普通错误。

### 3.3 PTC / `run_code`

- 默认执行模式从 `per-call` 变为 **`persistent-in-memory` + `scoped-repl`**（`executionMode` 默认、`replScoped` 默认 true）。`per-call` 现在需要显式配置。变量跨调用保留，但每次调用开始时复制上一轮顶层绑定；`let/const/class` 可被重新声明，赋值不会回写给其他仍持有旧绑定的代码。顶层 `return` 在 scoped REPL 中不支持，Promise 完成值也不自动等待。
- 输出规则变化：最终表达式/返回值不再自动显示，必须 `inspect(...)`；`console` 的 stdout/stderr 会被捕获但模型指令要求不要用它。缺少 `inspect` 的程序会“成功但无输出”。
- 自定义 Node bootstrap 必须支持 **bootstrap protocol 6**（`launch.bootstrapPath`），并处理 `ProgramBootData.disableNodeApi`、`HostMethods.invoke` 的 `{ value, inspection? }`、初始化阶段 `initialized()` RPC；旧协议 3/4/5 在派发前拒绝。
- `run_code` 的 schema/instruction 大改：新增 `maxSubCallsPerMinute`（默认 1024，总调用配额按 timeout 计算）、`maxParallelSubCalls`（默认 10）、`inspect`、`Image` 值、`outputTruncated`；`disableNodeApi` 可选限制 Node API。自定义 PTC `PtcRuntime` 必须报告 `language: 'typescript'`，新增 `registerEnvironmentInitializer(program)` 并支持 `ptc-runtime/state-lost` 上报；否则宿主 reset 后模型会丢状态提醒。
- 启用 PTC root 而没有 `ptcRuntime` 会在启动时停止应用；运行时卸载后 root 保持不可用且不回退 native。`workingDirectory` 对 Agent 拥有的程序是必要条件。

### 3.4 默认组合与工具集

- `tool-fs.applyPatch` 未设置时等于解析后的 `edit`；`dsh-base` 和各 Web preset 删除了显式 `applyPatch: false`，因此 `apply_patch` 默认出现在所有 `edit` 开启的 profile/preset 中；`minimal`/`sdk-minimal` 因 `edit: false` 仍没有。`--dump-config` 不显示该派生值。
- `dsh-base` 的 root 行从 `tool-executor-*` 改为 `tool-registry-*`；native 默认启用，PTC 行默认 `disabled: true`。自定义组合只改名而不挂 root 会得到 §2.3 的失败。
- `standard` Web preset 新增 `tool-cordis`（`cordis_inspect`）；PTC preset 的 `tool-plugin-manager` 由 `disabled: true` 变为按 `profileContext` 条件启用；新增 `chat` preset（order 2），原 ptc/minimal/cordis 顺序后移。
- `dsh-tool-skill` 新增 `excludedSkills`（默认 `[]`），`cordis` preset 排除了 `official-plugins` / `personalized-pages`；标准/PTC/SDK 的 `skill-filesystem` 加入 `customSkillDirs`（`dsh-doc` 技能目录）。技能目录内容、顺序和 `skill` 工具结果都会变化。
- `dsh-repeat-tool-reminder` 新增 `restartCountAfter`，base 配置新增 `exclude`（`todo_write, team_task_update, update_goal`）与 `restartCountAfter`（`wait_agent, job_output, ask_user_question`）；重复调用的提醒时机/内容会变。
- `dsh-tool-todo` 新增 `reminder`（默认 disabled、间隔 64、最大 16384 字符）；默认开启/关闭状态不要靠旧快照推断。
- `dsh-agent-loop` 的 `agents` 配置被忽略（不报错，只有非空/truthy 时才警告），启动时不再创建声明的 Agent；请用 `ctx.agents`。

---

## 四、Session 与持久化：能读不代表含义相同

### 4.1 拆包与构造

- `@deepseek-ai/dsh-session` 变为纯库且没有 default/apply；`ctx.sessions` 由 `@deepseek-ai/dsh-session-store` 提供；`ctx.sessionData` 由 `@deepseek-ai/dsh-session-data` + provider（`@deepseek-ai/dsh-session-data-persisted`）提供。`Session` 和 `SessionStore` 在 `dsh-session` 中是 interface，值导入必须从 `dsh-session-store`。
- 旧 `Session` 构造/静态工厂：`Session.fromData(data, { mode })`；旧 `ctx.sessions.prepare(id, options)` 改为 `prepare(data, options)`；旧 `create/fork` 已删；`SessionDataService` 创建的数据绑定到创建它的服务实例，服务卸载/重启后 `create/open/fork` 抛 `SESSION_DATA_SERVICE_UNAVAILABLE`（`ArraySessionData` 构造函数现在需要第二个 `service` 参数）。
- 空 seed：`ctx.sessionData.create(header, { seed: [] })` / `agents.create({ seed: [] })` 不再追加 `session/end-seed`，因此后续事件 `seq` 少 1，且 `permission-presets` 会把它当“新会话”，套用 `defaultPreset`。
- 自定义 `SessionObservation` 需带 `data`；自定义 `AgentFactory` 需实现 `createFromData`。

### 4.2 旧的“改目录”事件被忽略

这是最容易在“旧会话能打开”的测试里漏掉的语义变化：

- 旧版本模型调用 `working_directory` 或进入 worktree 时写的是 `working-directory/change`。
- 新版 reader **只从 `workspace-root/change` 恢复目录，完全忽略 `working-directory/change`**。旧 Session 会回到原项目/最后一次 `workspace-root/change` 的目录，而不是模型最后切到的目录。
- 旧的 `working_directory` 工具调用仍在历史里，但新调用它是 `unknown tool`；目录文本改由 `dsh-working-directory-context` 提供，目录变更通过 inbox notice 进入模型请求。
- 新版写出的 `workspace-root/change` 没有 `ignorable` 标记，**旧版 reader 遇到它会拒绝解码整条日志**。共享 Session 目录的进程不能混跑。

### 4.3 `system/message` 的日志语义变化

- 后续 `system/message` 不再是一份完整提示词，而是 section 增量；一个 `system/message` 内的各段是独立 text block，notice 与正文由 `source.sections[].noticeIndex/contentIndex` 关联。
- `workspace-root/change` 的 `data.environment` 在中间版本被改名为 `host`；新版只认 `host`，旧记录只有 `environment` 时按“本地主机”处理。
- 旧的自定义 transcript/viewer/adapter 如果只读最后一条系统消息或把每条 system 当完整提示，会把更新误判为完整提示，丢掉前面仍有效的指令。请按 `source.sections` 累计。
- `source.reset` / `complete` / retirement 的语义、压缩后的头重建、以及 `systemPromptUpdate` 能力（native in-history/system-reminder/combined field）都会改变实际 wire 文本。

### 4.4 新增的 persistence-change（16 份）与旧 reader

`SESSION_FORMAT_VERSION` 仍为 4，但新写入的新字段/事件不都是旧 reader 能安全忽略的。新增记录：

`2026-10-19-plugin-reference-source`、`2026-10-21-system-section-admissions`、`2026-10-28-im-message-source`、`2026-11-05-timeline-priority-notice`、`2026-11-09-sdk-prompt-time-zone`、`2026-11-13-workspace-root-change`、`2026-11-17-action-card-decision-event`、`2026-11-18-cua-activity-context`、`2026-11-19-cua-input-notices`、`2026-11-20-side-session-origin`、`2026-11-24-session-auto-resume-source`、`2026-11-24-todo-reminder-source`、`2026-11-25-latest-reminder-source`、`2026-11-27-workspace-root-change-environment`、`2026-12-03-session-origin-rewind`、`2026-12-07-workspace-root-change-host`。

测试要点：

1. 用 rc.5 写出的代表性 Session（普通、带 worktree、带 `working_directory`、带 subagent、带反馈、带 system prompt 旧格式、带压缩）在 rc.2 打开；
2. 在 rc.2 中继续对话、压缩、fork、切换 exec host、写 action card decision、写 CUa/side/rewind 事件；
3. 把新日志给 rc.5 的 reader（或在测试里构造旧 `KNOWN_SESSION_EVENT_TYPES`）读取，确认**拒绝而不是静默降级**，并记录哪些事件应拒绝；
4. opt-in SQLite 存储首次打开会升级数据库，升级后旧进程打不开，须单独备份。

### 4.5 Session 相关 API 的删除/改名

- `ctx.sessionQuery.inspectSession` 删除；用 `observeSession()` 读取投影 wire value，不要创建未发布的 Session。
- `ctx.sessionProjections` 的 checkpoint/snapshot 方法删除；新读 API 是 `getProjections` / `getProjectionsFromCache`，`acceptLowerFormatVersion` 默认 false。
- `ctx.sessionProjectionCache.cachedPredecessorTitle` 及旧快照方法删除；`ctx.sessionProjectionCache` 现在依赖 `sessionData`。
- `feedback/committed` 事件删除；`messageFeedback.list/put/delete` 必须先解析 live Session，冷 Session 的读取会触发 resume，Host 没有 session controller 时不再可用。`MessageFeedbackSessionNotFound` 也删除。
- `session/end-seed`、fork 的 `parentSource`、`origin: 'side'|'rewind'`、`SessionHeader.parentSession` 的语义都变了；自定义读取 header 的插件不要只依赖 `agentPreset`/`origin` 的旧二值含义。

---

## 五、Client / Web：类型过了，页面仍可能是坏的

### 5.1 React 19 与模块表

- Web 与 Desktop 客户端运行时是 React 19；react 18 已被移除 API（`ReactDOM.render`、`findDOMNode`、`unmountComponentAtNode`、`react-dom/test-utils`、字符串 ref、legacy context、函数组件 `defaultProps`/`propTypes`）会运行时报错。打包了 React 18 副本的元素不会渲染，因为页面模块表提供的是 React 19 实例。
- 自建浏览器 bundle 要用匹配的 `clientBundle` preset 重建；`dsh.client` 的 `meta` 需要描述编译后的 stylesheet，否则样式不会安装；旧的 `style[data-plugin-css]` 选择器失效，改为 `style[data-plugin][data-path]`，CSS Modules 类名从 `_<local>_<hash>` 变为 `<hash>_<local>`。
- `ui-react` 提供 id，`ui-slots`/`ui-primitives`/`ui-dockkit` 是 `immediately` 动态行；自定义 roster 或壳层如果只保留旧 `PLATFORM_MODULES` 假设，会缺模块。

### 5.2 标准 props、槽与 DOM

- 所有 Slot 组件现在会收到 `useTheme`、`useMobile`、`useMediaQuery`、`useDocumentPortal`、`useDocumentViewport`；手写完整 props 的测试要补齐（`responsiveHooks()`、`themeHooks()` 等来自 `dsh-client-test-runtime`）。组件读取 `useMediaQuery`/`useMobile` 的插件还必须注入 `uiResponsive` 服务。
- 删除的槽：`settings.plugins.tab`、`conversation.session.header.actions.subagent.footer`（以及 `conversation.session.panel.indicator`）。对已删除槽 `register` 不会显示；`slots.inject` 会一直等声明出现。
- 拆除/改义的槽：`settings.general.item` 迁到 group item 槽（`settings.general.group.display/interaction/notifications/data/updates.item`），新增 `settings.general.group`、`settings.notice`、`plugins.tab` 之外的插件页槽（`plugins.item`、`plugins.bundle.config`、`plugins.row.config`、`plugins.detail.badge`）、会话面板 `conversation.session.panel.activity.*` / `conversation.session.panel.section*`、`conversation.chat.user-actions`、`conversation.chat.selection-actions`、`conversation.input.placeholder`、`conversation.input.model.pane` 等。
- DOM 结构：Factory 输出、HOC children outlet（现在还有 `[data-slot-children]`）、list item roots、`data-plugin`/`data-slot` 标记；子/兄弟/空选择器会变。`useDocumentPortal` 的内容在 `body > [data-document-portal]`，键盘事件和 `data-plugin` 标记有专门约定。
- `settings.general.item` 的行仍可由第三方新增，但内置行已迁 group 槽；`settings.section` 页面与 Plugins 页的 `plugins.bundle.config`/`plugins.row.config` 会互相认领，注册包名/模块名要对得上。

### 5.3 同步的 Client 配置（容易完全没注意）

- Host 的顶层 `Volatile` Config 字段会投影到浏览器 graph row；Client 插件 `apply(ctx, config)` 在旧版收到的是 `undefined`，新版收到的是 `SyncedConfig` 对象（没有 volatile 字段时为空对象）。把 `config === undefined` 当“无配置”的浏览器插件逻辑会变。
- 字段读取改为 `config.field.get()` / `getSnapshot` + `subscribe`；可注入到槽的 `hooks` 后由组件用 `use<Field>` 读取。`role('secret')` 字段不会下发；其他 Peer 只收到 schema 默认值。
- Client 面仍然导出自己的 `Config` schema 的插件，若 graph row 同时带 synced 值，**激活失败**。Host face 的 `Volatile` 字段、共享的 `Config` interface 应放在 `src/types.ts`；Client 只从 `@deepseek-ai/dsh-client-config/types` 导入类型。

### 5.4 Web 鉴权与连接（rc.5→rc.2 最容易被忽略的一整块）

`connection-page-peer` 指南没有出现在 01–08 的正文里，但影响所有自定义 HTTP/WebSocket 插件：

1. **`WebServer.register`、`registerFallback`、`registerUpgrade` 的路由默认 `auth: 'required'`**。以前“没有声明鉴权”的公开路由/资源/fallback 需要显式 `auth: 'anonymous'`（或 `auth: 'deny'` 拒绝），否则本地/远端请求按情况 401/503。受保护路由的处理函数还会收到 trailing `peer` 参数；不要再用旧的 `requestRejection` 自己判定。
2. `ctx.connection` 删除了 `requestRejection`、`admitConnection`、`authorizeIndex`、`authenticatedUrl`、`peer(id)`、`createPeer.socketOwned` 等；`cookieMaxAgeDays` 从 `connection.config` 移到 `authentication-token.config`，旧位置**既不迁移也不拒绝，只是无效**。Cookie 格式与 `/connect` 保留；v2 Cookie 现在也能认证页面。
3. 需要认证的路由默认要求 live Peer；`required` 在没有授权决定时返回 503，`anonymous` 放行；`webserver/authorize` 是 bail waterfall。`trustedHosts` 要覆盖所有公开资源/登录端点所使用的主机名（包括反代/隧道场景）。
4. 路由的源检查也作用于 anonymous 路由；`webServer.register` 的 `auth` 可接受同步 selector。自定义 Desktop shell/Host 对：凭证通过私有 IPC 在 ready 前传递，主进程使用 `authenticationCookie` 和普通 Host URL；不要再自己拼 `authenticatedUrl`。
5. `client-hmr` 删除了匿名 `GET /plugins/events` 与 `EVENTS_ENDPOINT`，改为认证的 `pluginEvents/follow` Remote 流；非 owner Peer（如 LiveShare viewer）需要在策略中授予 `pluginEvents/follow` 才能实时更新。自定义 Shell 不能再用 `window.__DSH_TRANSPORT__.fetch` 接管这个事件流。
6. `web-app` 的 URL 打印/打开改为收集 `webserver/entry-url` entries；自定义壳层或 Token 提供者通过这个事件追加 `{ label, url, open }`，不再依赖 `webApp` 自己拼一个 URL。

### 5.5 样式与作用域

- 包样式默认全局；可在 Loader entry 上设 `__unstable_enable_client_isolation: style`（或 `scriptandstyle`）让该包样式包进原生 `@scope`。这不是安全边界；`script` 只是同源 iframe 测试开关。
- 现有选择器依赖旧 CSS Modules 类名、`data-plugin-css` 或 DOM 直子关系的（尤其第三方主题/增强插件），要改为 `data-plugin`、`data-path`、源码提供的 `data-slot`/`data-slot-item`/`data-slot-children` 或可访问角色。

### 5.6 设置页与插件页

- `settings.plugins.tab` 与 `dsh-client-ui-settings-plugins`、`dsh-client-ui-settings-plugin-inventory` 删除；旧注册会等待/消失。插件设置统一到 `settings.section` 页面；Plugins 页通过 `plugins.item`、`plugins.bundle.config`、`plugins.row.config`、`plugins.tab` 扩展。
- `settings.general.item` 的新增行仍可用，但内置行改 group item 槽；第三方替换内置行的注册需迁移。
- `settings.section` 的注册包（match 到 bundle/row 模块名）决定它出现在哪个 bundle/row 页；只靠 bundle id 不匹配包名的旧页面可能落回 Settings 而不出现在 Plugins 页。
- `useSessionStatus` 与 `ctx.uiSession.sessionStatus` 迁到 `ui-session-status`；插件要新增 `'uiSession.sessionStatus'` inject，并加 `dsh.client.inject`/包依赖；没有该行时状态表和 hook 都不存在。

### 5.7 运行构建产物与 HMR

- 页面只应用与启动 release 相同的 Host release；Host 升级/切换后旧页面会冻结并发布 `releaseChange`，需要手动刷新。HMR 刷新的是模块与 graph，不会替换已存在页面的 React/平台基座。
- `dsh.client.external` 只用于基础设施/传输/生成 API 等非基线值请求；`ui-react` 是唯一 `provides` 模块 id 的行。自己打包或复制 React 、或把 feature 插件当共享模块，会导致双实例/渲染失败。

---

## 六、领域包：功能“还在”不等于契约没变

| 领域 | 源级需要额外注意的变化 |
|---|---|
| **Action cards** | `propose_action` 工具删除；卡片由回答里的 `action-card` fenced block 产生；`ActionCardKind` 去掉 `skill`/`invitation`；`ActionCardProposal/Decision`、`ctx.actionCards.act()` 全部从 `callId` 改为 `cardId`；`ActionCardError` 导出删除；`action-cards` 配置只剩 `enabled`，`queuedMessageLimit` 被忽略；新提案不再把早先卡片标成 `replaced`（`independent-action-cards`）。 |
| **Skills** | 新增 `ctx.skills` 的 `host` 查询维度、`SkillError` 代码、`SkillResourceBase` 的 `host` 字段、`renderSkillContent` 的 host 后缀；`tool-skill` 新增 `excludedSkills`，目录不再因工具被限制而清空，远程 host 查询不缓存；`skill` 工具标为 `host: 'independent'`。 |
| **Plan / User questions** | `plan:policy` 保留 + `plan:status` 增量；`exit_plan_mode` 错误码改为 `PlanModeError`；`AskUserQuestionIntent` 的 approval `always` 改为 `remember: { approve, reject }`；answerer 非 HarnessError 会变成 `PROVIDER_ERROR`。 |
| **Agent team** | 任务只能 pending 且依赖完成后 claim，违规报 `TEAM_TASK_BLOCKED`；投影损坏报 `TEAM_STATE_CORRUPT`；文件写入范围重叠只作 advisory；成员工具改用 `AgentToolRegistry`。 |
| **Message feedback** | `feedback/committed` 删除；冷写/冷读删除；`list` 会 resume Session；需要 `sessionProjections` 与 session controller；`MessageFeedbackSessionNotFound` 删除。 |
| **MCP** | `dsh-mcp-client` 删除 `ReconnectSchema`、`SERVER_NAME_PATTERN`、`assertTemplateSyntax`、`connectionStatusOf`、`probeServer`、`resolveReconnectPolicy` 等根导出；新增 `toolLoading: 'eager'|'on-demand'`（默认 eager）、`catalogDescriptionMaxLength`、OAuth 配置与 `mcpAccounts`；`mcp-manager` 的 OAuth 需要 credentials/`mcp-account` 行（SDK 不挂它，只用已保存授权）。 |
| **Office/Image** | `office_*` → `document_*`，新增 `renderer` 参数与 `DocumentRenderer`；`office-kit` 新增 `renderers`/`poppler` 配置，PDF 默认先走 `poppler`；`ImageRequestTarget.maxBytes` → `maxImageBytes` + `imageTargetBytes`，`readImageRequest` 校验与缩放规则变化；`requestImageBudgetCount` 默认 20。 |
| **Forge / worktrees** | `ForgeProvider` 必填 `hosts`/`label`/`changeRequestNoun`；`ForgeReadiness.signIn`、`ForgeReviewData.reviewEvents`；`ForgeFailure.code` 新增 `rate-limited`/`tool-missing`；`ForgeViewerQuery` 要求 `state/order/author`；`ChangeRequestSummary` 去掉 `closingIssues*`；`forge-session` 改由 provider 注册命令规则；`worktrees.cleanupOf`/`restore` 签名和 `SessionId` 化；`create_worktree` 并入 `enter_worktree`/`exit_worktree`。 |
| **Plugin manager / market** | `listBundles` 支持缓存与过滤选项，`listBundles`/`listPlugins` 的显示 meta 在操作结束前保持；新增 `PluginManagerError` 代码（`PLUGIN_MANAGER_PROFILE_READ_FAILED`、`PLUGIN_MANAGER_UNAVAILABLE`）、`plugin_manager` 工具 `ToolArgsError`、HMR 下 `already-installed`、`bundleCatalogEntry` 子路径；`pluginMarket` 新增 `PluginMarketError`；旧 `plugin-manager`/`plugin-market` 调用者不要只看返回值。 |
| **DeepSeek 认证** | `deepseek-auth` 是模型/搜索 provider 的必需服务；旧 credential helper 与 `api-key` 导出删除；`ctx.deepseekAccount` token 方法删除；`dsh-deepseek-chat-import` 归档从 `archive(bytes)` 变为 `archiveFd`，`stagingDirectory` 必填，旧 profile 中覆盖 config 的 patch 会丢 staging 目录。 |
| **CUA** | `dsh-experimental-cua-macos` → `dsh-cua-macos`，`cua-bundle` 退役；系统输入默认关、`app-cast` 默认 15 fps、`cua-*/types` 去掉 `CuaScreenshot`/`CuaAxOptions`/`CuaObservationSink`/`CuaFoundAppInfo` 等；旧 native 构建产物会阻塞清理。 |
| **SDK / Headless** | `session/resume` 只接受 `sessionId`+可选 `permissionMode`，未知字段拒绝；SDK prompt 新增时区（省略时采样进程时区，非法时区请求失败）；`startupWaitMs` 默认 0（SDK app 设 5000），`initialize` 等待 MCP 首次连接；`session/working-directory/*` 在无 cwd 服务时明确报错；headless `--session-id` 需要 `agentPresets`，且会拒绝在 Web 被记录过 preset 的 Session；`sdk-preset` 新 profile。 |
| **Jobs / Reminders / Errors** | `JOB_BACKGROUND_DISABLED` 删除、`read_image` 改 `MODEL_DOES_NOT_SUPPORT_IMAGES`；`WEB_PROVIDER_ERROR` 的本地网络失败拆成多枚 `WEB_FETCH_*`；实验/工具错误码与 `HarnessError` 子类化；`INVALID_TOOL_ARGUMENTS` 默认可重试；`repeat-tool-reminder`/`todo` 新提醒字段。 |

---

## 七、最容易漏的 20 个点（按“测试时最容易被简单冒烟骗过”排序）

1. **`ctx.tools.register(tool, { when })` 的第二个参数被忽略**，条件工具变成永远可见。
2. **`dsh.client.inject` 里的已删包被静默跳过**，页面不报错但对应 UI 永远不出现。
3. **`settings.plugins.tab` 注册成功但不渲染**；对已删 slot 的 `inject` 永远等不到。
4. **自定义 Web 路由没有 `auth`**，本地看似“登录了”其实测试的是 401/503 路径；公开资源必须显式 `anonymous`。
5. **缺 root registry 时 `ctx.tools.register` 仍成功**，但 `get/getAll/execute` 抛 `TOOL_REGISTRY_UNAVAILABLE`，模型没有工具。
6. **缺 `sessionProjections` 时 system-prompt/plan/compaction 等停在 pending**，表现是“没有提示词/没有工具”，不是启动崩溃。
7. **旧 Session 的 `working-directory/change` 被忽略**，会话静默回到原项目，工作树/路径测试可能只在“新会话”里通过。
8. **`cookieMaxAgeDays` 放到 connection.config 不生效也不报错**；旧配置看起来存在。
9. **`dsh.client` 同步配置**：Client `apply` 的第二个参数可能是空的 `SyncedConfig` 而不是 `undefined`；导出 Client `Config` schema 与 Host volatile 字段共存会激活失败。
10. **React 19**：peer 写 `react ^18` 不会阻止加载（预检只看 DSH 依赖/engines），但页面实际提供 React 19；旧 API/重复副本在运行时才炸。
11. **`applyPatch` 默认跟随 `edit`**，旧 profile 的显式 `false` 在 base/preset 被删后可能不再生效；dump 看不到派生值。
12. **新 `workspace-root/change` 会让旧 reader 拒绝日志**；只做“新版本打开旧日志”测试不会发现“旧版本打不开新日志”。
13. **PTC 默认 persistent/scoped REPL**：程序能跑但 `return`/最终表达式不再输出；性能、状态保留、`inspect` 行为与旧版完全不同。
14. **工具 `guidance` 与工具可见性绑定**；被 restrict 的工具以前仍留下提示段，现在文件工具的说明会一起消失（自定义 `systemPrompt.section` 则不会）。
15. **自定义工具没有声明 `host`**，在本地会话正常，在 exec-host/SSH 会话报 `HOST_UNSUPPORTED`（在 policy 前失败）。
16. **`system-prompt` 同名注册不再抛错**，开发期冲突被静默覆盖；`renderPrompt` 还 trim 了文本。
17. **技能目录/工具目录变化**：`dsh-doc` 新技能、`excludedSkills`、`tool-cordis` 默认出现在 standard、`apply_patch` 默认出现；旧快照/旧脚本模型的工具列表会不匹配。
18. **`messageFeedback`/`actionCards`/`forge`/`userQuestions` 的错误类型与字段变了**，只捕获旧错误名或旧字段不会报错但会走错分支。
19. **HMR/插件事件流改为认证 Remote**：自定义壳层/无 `pluginEvents/follow` 权限的 Peer 收不到 graph/rebuild 更新，页面“看起来正常”但热更新失效。
20. **`dsh-session` 的 `Session`/`SessionStore` 作为值导入**在旧代码里仍能编译（若用 interface）却在运行时是 `undefined`；`Session.fromData` 等必须从 `dsh-session-store` 导入。

---

## 八、源码可见、但指南未直接点名的变化（补充清单）

下面这些是本次逐 tag 比对时发现的、在 135 篇指南里没有被直接以符号名提及（或只被很泛地提到）的点，做代码审阅/测试时要额外看：

- **移除的根导出**：`@deepseek-ai/dsh-session` 的 `Session`/`SessionStore`（值）/`foldSurface`/`appendPluginRecord`/`canonicalHeader`/`headerEquals`/`foldRequestHeader`/`validateSessionLog`/`SessionPreparation*`；`@deepseek-ai/dsh-tools` 的 `ToolExecutor*`/`ToolModelInput`/`ToolPromptSection`/`ToolRegistrationOptions`/`ToolActivation*`/`ResolvedToolSet`；`@deepseek-ai/dsh-llm` 的 `ApiKeyCheck`/`ApiKeyRejection`/`assertUsableApiKey`/`normalizeApiKey`；`@deepseek-ai/dsh-llm-deepseek` 的 `DEFAULT_REQUEST_IMAGE_MAX_BYTES`/`deepSeekApiKeyConfigured`/`resolveDeepSeekApiKey`/`resolveRequestImageMaxBytes`/`rejectDeepSeekAccountToken`/`resolveDeepSeekAccountToken`；`@deepseek-ai/dsh-llm-deepseek-account` 的 `plainAccountOptions`/`resolveAccountOptions`；`@deepseek-ai/dsh-llm-deepseek-api-key` 的 `plainOptions`/`resolveAdapterOptions`；`@deepseek-ai/dsh-mcp-client` 的 `ReconnectSchema`/`SERVER_NAME_PATTERN`/`assertTemplateSyntax`/`connectionStatusOf`/`probeServer`/`resolveReconnectPolicy`；`@deepseek-ai/dsh-otel` 的 `SessionLogRecord`；`@deepseek-ai/dsh-ptc-runtime` 的 `DUNDER_MEMBER`/`PORTABLE_RESERVED_WORDS`；`@deepseek-ai/dsh-session-projection` 的 `ProjectionCheckpoint*`；`@deepseek-ai/dsh-session-projection-cache` 的 `checkpointRow`；`@deepseek-ai/dsh-subagent` 的 `ContinuableCreateRequest`/`ContinuableCreateSpec`；`@deepseek-ai/dsh-cua/types` 的 `CuaAxOptions`/`CuaFoundAppInfo`/`CuaObservationOptions`/`CuaObservationSink`/`CuaScreenshot`；`@deepseek-ai/dsh-api-session-controller` 的 `SessionFileReferences` 与模型目录类型（后者的替代见 `models-remote`）；客户端 `ForgeBranches`/`ForgeTabProps`/`LocalChangesCardProps`/`JobListActionProps`/`SubagentCatalogActionProps`/`TeamBoardProps`/`PresentationInjected`/`SettingsPluginsTabOwnerProps`/`ImportSessionsActionProps`；`@deepseek-ai/dsh-host-directory-picker-auto` 的 `SURFACE_PACKAGES`。
- **移除的包/子路径**（除 00 已列的包名重命名外）：`@deepseek-ai/dsh-commands/brand`、`dsh-browser-use/brand`、`dsh-computer-use/brand`、`dsh-jobs/brand`、`dsh-llm/brand`、`dsh-tools/presentation`、`dsh-file-reference-local/search`、`dsh-tool-cordis/host`、`dsh-deepseek-chat-import/cordis.patch.yml`、`dsh-session/{fork,surface,locale/*.json}`、`dsh-client-ui-slots`/`ui-primitives`/`ui-dockkit` 的包根运行时值导出。
- **服务方法签名变化但指南未逐个列出**：`ctx.actionCards.act` 的 `callId → cardId`；`ctx.cordisInspect.resolveClientQuery(agent → sessionId)`；`ctx.dynamicCordisRunner.resolveInspectQuery(agent → sessionId)`；`ctx.forge`/`ctx.forgeSession`/`ctx.forgePanel` 的 `watch/refresh/cleanup/head/SessionId` 化；`ctx.webServer.registerFallback` 的 fallback 参数形状；`ctx.configEditor.configuration()` 新增 `inserted`。
- **事件/消息来源**：新增 `action-cards/decision`、`workspace-root/change`、`webserver/authorize`、`webserver/request`、`webserver/upgrade`、`webserver/entry-url`、`exec-hosts/change`、`ptc-runtime/state-lost`、`im/*`、`timeline/*`、`forge/review-changed`、`cua/*`；删除 `feedback/committed`、`agent-loop/config-start-failed`。
- **模型可见/日志格式**：`system/message` 的 `source.sections`/noticeIndex；`workspace-root/change` 无 `ignorable`；`sdk-prompt-time-zone`；`sdk` 的 `session/end-seed`/prompt 时区；`list_agents` 返回 `{ capacity, agents }`；`run_code` 的 `inspect`/output 变化。
- **认证/入口**：`connection` 的旧方法与 `cookieMaxAgeDays`；`WebServer` 路由默认 required；`ui-react` 提供模块 id；`host-authentication-token` 是新配置位置。
- **测试工具链**（如果插件带测试）：`agent-loop-testkit` 的 `mountAgentLoopTestDependencies` 现在挂 7 个服务（含 sessionData），新增 `MemorySessionDataService`、`replayDecodedLog`、`checkpointRowsOf`、`createLiveSession` 等；`client-test-runtime` 新增 `responsiveHooks`/`StaticUiResponsive`、`react-test-provider`；`SessionId` 等 branded id 的构造推荐 `brandString<T>()`，旧测试里的直接构造代码要逐项核对。

---

## 九、42 篇未在原目录出现的升级指南

原 00–08 引用了 135 篇新增指南中的 93 篇。下面按版本列出其余 42 篇，说明它们覆盖什么、为什么不能直接跳过（CUA 平台细节除外；CUA 仍建议按 06/10 的清单实机验证一次）：

| 指南（`docs/upgrade-guide/` 下） | 主题 | 与本次迁移的关系 |
|---|---|---|
| `v0.2.2-rc.1/package-export-cleanup` | `dsh-file-reference-local`/`llm-pi-ai`/`lsp-stdio` 根入口移除一批内部 helper | 插件若 import 这些 helper 会解析失败；改用 `ctx.fileReferences`/`ctx.lsp` 或 grammar 子路径 |
| `v0.2.2-rc.1/ptc-bootstrap-protocol` | Node PTC bootstrap 协议 2→3、scoped-repl 格式 | 自定义 `launch.bootstrapPath`、`PtcProgramFormat` 穷尽 switch |
| `v0.2.2-rc.1/ptc-inspect-output` | PTC 输出改 `inspect(...)`，返回值/最终表达式不再显示，`output` 替代 `logs` | 自定义 PTC runtime/program/测试断言；CUA 观察值不再自动输出 |
| `v0.2.2-rc.1/web-fetch-transport-error-codes` | 本地 `web_fetch` 网络失败拆成 `WEB_FETCH_*` | 捕获 `WEB_PROVIDER_ERROR` 的插件/守卫 |
| `v0.2.2-rc.2/connection-page-peer` | Token Provider、所有 Web 路由默认 required、`connection` API 删除、Cookie 迁移 | **必读**，影响所有自定义路由/壳层/登录；见 §5.4 |
| `v0.2.2-rc.2/cua-agents-without-preset` | 无 preset Agent 的 `cua_run_code` | CUA/Agent 组合 |
| `v0.2.2-rc.2/cua-macos-provider` | macOS CUA provider 名称 | CUA provider 配置/脚本 |
| `v0.2.2-rc.2/cua-partial-observations` | macOS CUA 隔离不可用 AX 分支 | CUA 观察测试 |
| `v0.2.2-rc.2/deepseek-files-timeout` | DeepSeek 图片上传超时 | DeepSeek 文件 provider |
| `v0.2.2-rc.2/experimental-tool-error-codes` | 实验/工具插件失败带 `error` 码，若干错误类改为 `HarnessError` 子类 | 分析/重试规则读 `tool/result.error`；CUA/browser/worktree/terminal/OAR/Liveshare 等 |
| `v0.2.2-rc.2/package-export-cleanup` | 移除 `commands/browser-use/computer-use/jobs/llm` 的 `/brand`、`tools/presentation`、`file-reference-local/search` | 见 §八；`.mjs` 运行时也受影响 |
| `v0.2.2-rc.3/action-card-blocks` | 卡片改由回答 block；删 `propose_action`、`queuedMessageLimit`、`callId`→`cardId` | 卡片插件/技能/旧 Session |
| `v0.2.2-rc.3/deepseek-file-policy` | `DeepSeekFileStore` 文件策略解析 | DeepSeek 文件/附件 |
| `v0.2.2-rc.3/ptc-tool-result-inspection` | `inspect(result)` 使用工具渲染文本；bootstrap 协议 5 | PTC 程序/自定义 bootstrap/期望输出 |
| `v0.2.2-rc.3/session-panel-entries` | Session header entries 移入 Session panel | 自定义 Session header 插件 |
| `v0.2.2-rc.3/subagent-initial-task-source` | 子 Agent 初始任务作为 agent message | 子 Agent 首发消息/摘要/审计 |
| `v0.2.2-rc.3/subagent-model-selection-live-setting` | 子 Agent 模型选择读当前 setting | 模型选择 UI/子 Agent 路由 |
| `v0.2.2-rc.5/compaction-summary-preview` | 压缩摘要预览 | 自定义 compaction/摘要显示 |
| `v0.2.2-rc.5/cua-activity-helper` | 覆盖的 macOS helper 更新 | CUA macOS |
| `v0.2.2-rc.5/cua-held-inputs` | CUA 程序结束后报告 held input | CUA |
| `v0.2.2-rc.5/cua-system-input` | CUA 系统输入能力/语义 | CUA |
| `v0.2.2-rc.5/independent-action-cards` | 卡片跨 turn 保留，`replaced` 阶段移除 | 卡片状态/决策投影 |
| `v0.2.2-rc.5/pi-image-resize-defaults` | `imageMaxBytes`→`imageTargetBytes`、硬/软限制、`requestImageBudgetCount` | 图片 provider、附件、坐标映射 |
| `v0.2.2-rc.5/sdk-prompt-time-zone` | SDK 无时区时报告进程时区，非法时区失败 | SDK/JSON-RPC 调用与时间上下文 |
| `v0.2.2-rc.5/session-query-inspect-session-removed` | 删除 `inspectSession`，改 `observeSession` | 冷 Session 读取插件 |
| `v0.2.3-alpha.2/cua-macos-show` | `show()` 区分显示应用/恢复窗口 | CUA macOS |
| `v0.2.3-alpha.2/cua-windows-partial-observations` | Windows 可访问性读取可返回部分树 | CUA Windows |
| `v0.2.3-alpha.2/windows-cua-identities` | Windows 应用权限按 AUMID 共享 | CUA Windows |
| `v0.2.3-alpha.3/cua-application-authorization` | CUA 应用授权 | CUA |
| `v0.2.3-alpha.3/cua-macos-other-spaces` | 其它 Space 的窗口处理 | CUA macOS |
| `v0.2.3-alpha.3/cua-macos-window-obscured` | 被遮挡目标报 `WINDOW_OBSCURED` | CUA macOS |
| `v0.2.3-alpha.3/macos-cua-foreground-input` | 前景动作时用户输入处理 | CUA macOS |
| `v0.2.3-alpha.3/message-feedback-live-sessions` | 反馈 API 需 live Session；删 `feedback/committed` 与冷读/冷写 | 反馈客户端/遥测/自定义 Session 控制 |
| `v0.2.3-alpha.3/session-empty-seed` | 空 seed 不再写 `session/end-seed` | 构造 Session 的 SDK/测试/权限 preset |
| `v0.2.3-alpha.4/app-cast-frame-rate` | app-cast 默认帧率 30→15 | CUA/预览性能预期 |
| `v0.2.3-alpha.4/cua-macos-window-watches` | 窗口 watch | CUA |
| `v0.2.3-alpha.4/cua-windows-user-active` | Windows 动作可返回 `USER_ACTIVE` | CUA Windows |
| `v0.2.3-alpha.4/projection-cache-cached-snapshot-options` | 删 `cachedPredecessorTitle`；`getProjectionsFromCache` 的 version 选项 | Session 列表/冷缓存读取 |
| `v0.2.3-alpha.4/session-data-service-binding` | Session data 构造绑定服务；服务卸载后拒绝；`SESSION_DATA_SERVICE_UNAVAILABLE` | 自定义 SessionData provider/测试 |
| `v0.2.3-alpha.4/subagent-continuable-provider` | 本地 subagent provider 声明 `continuable` 替代 `prepareContinuable()` | 自定义 subagent provider |
| `v0.3.0-alpha.1/client-ui-rewind-removed` | `client-ui-rewind` 包/`ctx.rewind`/Remote 移除 | 若曾在 alpha 装过 rewind，需清理 profile/bundle/引用 |
| `v0.3.0-rc.2/cua-native-cleanup` | 旧 CUA native 构建产物阻塞 `make clean` | CUA 本地开发/构建 |

> 这 42 篇并非都同等重要：连接认证、PTC、action cards、message feedback、image resize、session data、session status、SDK 时区、package export cleanup 是外部插件最可能撞到的；CUA 系列按是否使用 CUA 取舍。

---

## 十、怎么复跑这次源码审计（下次升级可直接换 tag）

```sh
# 1. 基线与目标
OLD=dsh-v0.2.2-rc.5
NEW=dsh-v0.3.0-rc.2

# 2. 包增删/改名/目录搬迁
git diff --name-status $OLD $NEW -- packages apps | grep -E 'package.json$'

# 3. 包导出映射变化（子路径删除/新增）
python3 - <<'PY'
import json, subprocess
def pkgs(tag):
    out = {}
    for n in subprocess.check_output(['git','ls-tree','-r','--name-only',tag,'--','packages'], text=True).splitlines():
        if n.endswith('/package.json') and '/tests/' not in n:
            try: d = json.loads(subprocess.check_output(['git','show',f'{tag}:{n}'], text=True))
            except Exception: continue
            out[d.get('name')] = d
    return out
a, b = pkgs('dsh-v0.2.2-rc.5'), pkgs('dsh-v0.3.0-rc.2')
for name in sorted(set(a) & set(b)):
    ea, eb = a[name].get('exports') or {}, b[name].get('exports') or {}
    if ea != eb: print(name, 'removed=', sorted(set(ea)-set(eb)), 'added=', sorted(set(eb)-set(ea)))
PY

# 4. 服务 API 与事件：直接比较生成的子系统文档（含 Cordis API 区域）
git diff $OLD $NEW -- docs/subsystems

# 5. 配置/注入：比较生成的 config catalog
git show $OLD:docs/config-catalog.md > /tmp/config-old.md
# 然后按 config-catalog 的包块提取 `inject` 与 ts 代码块做 diff

# 6. 工具 schema：比较生成的 tool catalog
git diff $OLD $NEW -- docs/tool-catalog.md

# 7. Client 槽：比较源码中的 SlotMap 接口与 slots.register 调用
git grep -l 'interface SlotMap' $NEW -- packages apps

# 8. 默认组合：bundle 与 presets
git diff $OLD $NEW -- packages/bundle/base/cordis.patch.yml packages/bundle/web-app packages/bundle/headless packages/bundle/sdk-app packages/bundle/sdk-minimal packages/bundle/sdk-preset

# 9. 指南覆盖缺口：本目录引用集合 vs 新指南集合
#    见 §九；新增指南路径为 docs/upgrade-guide/<version>/<item>/guide.md
```

如果要把审计结果转成测试，逐项保留“**证据文件 + 预期行为 + 可观察信号 + 反例**”四列；只写“确认可用”无法在下次升级时复用。
