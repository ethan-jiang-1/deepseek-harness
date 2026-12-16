# 10 · 迁移质量验证手册（从“能启动”到“真的没坏”）

本页是给执行测试的人/Agent 用的操作单，不是变更说明。变更原因和源级细节见 [09](./09-source-diff-audit.md)，本机插件现状见 [07](./07-local-plugin-compatibility.md)。

目标不是“把插件跑起来”，而是证明：

1. 插件声明的每个入口、服务、工具、命令、技能、槽、路由、Remote、配置项都还在；
2. 每个功能的效果都真实出现；
3. 旧 Session/旧配置/旧浏览器行为在需要兼容的地方仍然兼容，在需要拒绝的地方明确失败；
4. 升级引入的新默认值没有悄悄改变模型可见行为或用户可见 UI。

---

## 一、测试设计原则

### 1. 三层验证，缺一不可

| 层 | 看什么 | 常见漏点 |
|---|---|---|
| **接口层** | 包名/子路径/导出是否存在，Cordis service 方法是否存在，配置/schema 是否接受，插件行是否激活 | 只做 `tsc`，不做 Node `import()`；只检查 `apply` 没报错，不检查注入是否满足 |
| **效果层** | 工具是否出现在模型请求，提示词/上下文是否含预期文本，UI 是否出现，路由是否 200，事件是否写入 Session | 注册成功但槽不存在/包名被跳过/参数被忽略/路由 401 |
| **持久层** | 重启、resume、fork、压缩、回滚后状态是否仍符合预期，旧日志是否被正确解释/拒绝 | 只测新 Session；不测旧 `working-directory/change`、旧 `system/message`、新事件降级 |

### 2. 对每条测试都准备“反例”

只验证“有”不够，至少再验证一个“应该在此时消失/失败”的场景：

- 工具在默认 Agent 可见，但在 `restrict({ deny })` 的 Agent 上不可见，且其 `guidance` 一起消失；
- 路由在已登录页面 200，但匿名请求按配置是 401/503/放行（按 `auth` 配置）；
- 技能在本地可见，但在 `allowHostSwitch: false` 的远端 host 上按规则过滤；
- 槽在正常页面出现，但禁用注册插件后立即消失；
- 旧版 reader 读到新事件时拒绝，而不是无提示地略过。

### 3. 基线、隔离和证据

- **隔离**：测试期间给新旧版本不同的 `DSH_HOME` 和 Session 目录，禁止两个版本共享同一存储目录。需要回滚时先备份 `~/.dsh/sessions/`（或实际 persistence root）。
- **基线**：能保留旧版（`dsh-v0.2.2-rc.5` 的全局/独立 profile）就保留；至少用迁移前记录的模型请求、工具列表、页面截图、Session 日志片段做基线。
- **证据**：每次失败都记录 `stderr` 片段、`dsh --dump-config` 对应行、浏览器 Console/Network、模型请求中的工具/系统文本、Session 事件 `seq/type`。不要只记“功能坏了”。
- **一次只改一个变量**：一次只升级一个插件/改一个配置；否则无法归因。

### 4. 测试工具

- **Cordis 运行时**：`cordis_inspect`（`standard`/`sdk-preset` 有 `tool-cordis`，或手动挂 `dsh-tool-cordis`）看服务/Provider 目录；`ctx.get('...')` 后检查对象/方法。
- **配置结果**：`dsh --profile <p> --dump-config`。注意派生值（如 `tool-fs.applyPatch`）不在 dump 中，要看实际模型请求。
- **模型可见面**：用临时 LLM adapter（mock/replay）或 `headless` 捕获发送给模型的 tool schemas、system messages、user-context reminders；不要只通过 UI 判断。
- **Session**：直接读 JSONL（或 SQLite）日志、`dsh --profile <p> --session-id <id>`、resume/fork 测试。
- **浏览器**：DevTools Network/Console、`data-slot`/`data-plugin`/`data-slot-item` 选择器、`window.__ModuleLoader__` 模块表检查（自定义壳层时）。
- **插件自带测试**：升级后把插件自身的单测/e2e 全部跑一遍；但不要只依赖它们（它们往往 mock 掉了服务/UI 运行时）。

---

## 二、分层检查清单

### 第 0 层：清单与静态面（最先做，成本最低）

- [ ] `package.json` 的 `engines.dsh` 上限覆盖目标运行时（例如 `>=0.2.2-rc.5 <0.4.0-0`，或按插件上游声明）；无 `engines.dsh` 时至少保证 DSH peer 范围不拒绝 0.3.0。
- [ ] 所有 `@deepseek-ai/dsh-*` 依赖/peer 的存在性、版本范围、`dsh.client.inject` 里的包名。已删包：`dsh-tool-executor-*`、`dsh-tool-office`、`dsh-tool-working-directory`、`dsh-experimental-ptc-runtime-python`、`dsh-experimental-cua-macos`、`dsh-cua-bundle`、`dsh-personalized-recommendations`、`dsh-client-ui-settings-plugins`、`dsh-client-ui-settings-plugin-inventory`。
- [ ] `exports`/子路径：不要在运行时 import 已移除的 `dsh-session/{surface,fork,locale/*.json}`、`dsh-commands/brand`、`browser-use/brand`、`computer-use/brand`、`jobs/brand`、`llm/brand`、`dsh-tools/presentation`、`dsh-file-reference-local/search`、`dsh-tool-cordis/host`、`dsh-deepseek-chat-import/cordis.patch.yml`。
- [ ] 对每个 JS 入口（Host、`/client`、`/remote`、`/types`、locale 等）用 Node 真正 `import()` 一次，确认命名导出存在；`import type` 检查不能替代这一步。
- [ ] Client 插件：`./client` 导出、`dsh.client.platform='web'`、`dsh.client.external` 只含允许的非基线请求；CSS/资源是否走 `meta`；`react`/`react-dom` 不在运行时打包副本。
- [ ] 若插件带测试：按 `dsh-agent-loop-testkit`/`dsh-client-test-runtime` 新 API 核对（`mountAgentLoopTestDependencies` 现在挂 7 个服务；`responsiveHooks()`/`themeHooks()`；`MemorySessionDataService`；`SessionId`/branded id 构造）。

### 第 1 层：启动与装配

- [ ] 启动日志没有 `disabling profile plugin row`（兼容性预检）、`invalid plugin`、`invalid entry options`、`invalid config`、`missing module`。
- [ ] `dsh --profile <p> --dump-config` 能完成，目标插件行存在且未意外 disabled。
- [ ] 目标插件没有停在 pending：用 `cordis_inspect` 看服务/插件目录，或检查其对外效果（工具/页面/命令）。特别注意 `ctx.tools`、`ctx.sessionData`、`ctx.sessionProjections`、`ctx.deepseekAuth`、`ctx.agentPresets`、`uiReact`/`uiResponsive`/`uiSessionStatus`、Web 的 authentication provider。
- [ ] 若使用自定义 Web 组合：确认列了 `ui-react`、`ui-slots`、`ui-primitives`、`ui-dockkit`；用到响应式/会话状态/主题时确认 `ui-responsive`/`ui-session-status`/`ui-theme`；确认有 Token/认证 provider。
- [ ] 退役 bundle 的自动迁移结果检查：`dsh.profile.bundles` 中已无 `@deepseek-ai/dsh-cua-bundle`/`dsh-personalized-recommendations`/`dsh-deepseek-chat-import`；`cua` 选择是否变成 `ui-cua.enabled` 或 `cua-*` 行（按 `cua-bundle-retired` 行为）；`cordis.patch.yml` 的旧覆盖是否仍有意义。
- [ ] `compatibility.json` 里只有真正需要的精确豁免；加豁免后功能是否真的可用（豁免不等于代码兼容）。

### 第 2 层：服务与 API 行为

按插件实际注入/调用的服务逐项核对（优先做出现过的）：

- [ ] `ctx.tools`：`get/getAll/execute` 是否有可用 root；`register` 是否还传了第二个 `{ when }` 参数；`register` 的 `guidance` 是否与预期一致；`restrict` 后工具与 guidance 是否同时消失；`tools/change` 监听器是否可能抛错。
- [ ] `ctx.sessions`/`ctx.sessionData`：创建、打开、fork 是否走新 API；`prepare` 传的是 data 而不是旧参数；session data 服务重启/卸载后行为是否符合（`SESSION_DATA_SERVICE_UNAVAILABLE`）。
- [ ] `ctx.systemPrompt`：`section()` 同名注册、释放回退、`replacement`/`retirement`、trim、`complete`；自定义 assembler 是否调用 `assembly.systemUpdates(retry)`；prompt 回调是否仍读 `context.toolSet`（已改 `toolStep`）；`toolOrder` 是否列了不被 root 声明的 `run_code`。
- [ ] `ctx.agentLoop`/`ctx.agents`：不再有 `createAgent`/`resume` 方法；自定义 `AgentFactory` 是否实现 `createFromData`；`agents` 配置是否被淘汰；`SessionObservation` 是否有 `data`。
- [ ] `ctx.skills`/`tool-skill`：`host` 查询、`excludedSkills`、资源 base 的 host 后缀、用户 `/name` 调用；技能目录是否被意外加入 `dsh-doc` 等新技能。
- [ ] `ctx.actionCards`：`act` 用 `cardId`；旧 `callId` 路径是否还残留；`proposed_action` 调用/旧 Session 卡片；`action-card` block 是否真的产生卡片。
- [ ] `ctx.userQuestions`：approval intent 是否用 `remember: { approve, reject }` 而非 `always`；`PROVIDER_ERROR`/`BAD_ANSWER` 等错误分支。
- [ ] `ctx.messageFeedback`：冷会话 `list` 是否 resume；`feedback/committed` 监听器是否删除；无 session controller 时的行为。
- [ ] `ctx.mcpManager`/`mcp-client`：OAuth 账号/`mcpAccounts`；`toolLoading` 默认 eager；on-demand 工具是否延迟出现在工具列表；`tool-session-control`/`mcp-account` 行缺失时的降级。
- [ ] `ctx.forge`/`forgeSession`/`forgePanel`/`worktrees`：provider 必填字段、`registerCommands`、`host`/`head`/`fresh` 参数、`cleanupOf(SessionId)`；旧 `create_worktree` 调用。
- [ ] `ctx.pluginManager`/`pluginMarket`：错误类型改为 `PluginManagerError`/`PluginMarketError`；`listBundles` 的过滤/缓存；HMR 下 `already-installed`；退役 bundle 自动迁移是否重写 profile。
- [ ] `ctx.deepseekAuth`：自定义 profile 是否挂载；旧 credential helper/`apiKeyEnv` 解析路径；没有 `deepseekAuth` 时 provider 是否 pending。
- [ ] `ctx.webServer`/`ctx.connection`：自定义路由/Upgrade/Fallback 的 `auth`；`peer` 参数；`cookieMaxAgeDays` 是否移到 authentication-token；`pluginEvents/follow` 权限；`webserver/entry-url`。

### 第 3 层：模型可见行为

用同一个测试提示词、同一个 Agent/preset，对比升级前后的**请求内容**（不是最终回答）：

- [ ] **工具列表**：工具名、顺序、schema 是否多出/少了 `apply_patch`、`cordis_inspect`、`document_*`、`office_*`、`run_code`、`session_send_message`、`list_session`、`team_task_*`；PTC root 下只应出现 `run_code`。
- [ ] **system messages**：每次只发新增/变化的 section；初始空 head；notice/replacement/retirement；压缩后的头重建；`plan:policy`/`plan:status`；`dsh-doc` 技能说明；trim 造成的前后空白变化。
- [ ] **user context**：`Current working directory` 来源是 `working-directory-context`；目录变更走 notice；时间/时区包裹为 `system-reminder`；`sdk-prompt-time-zone` 的 `Browser time zone...`。
- [ ] **技能目录**：`skill` 工具的 catalog 文本、`excludedSkills`、`dsh-doc` 是否出现；工具被 restrict 后 catalog 是否仍出现（新版行为）以及这是否可接受。
- [ ] **提醒**：重复工具提醒的 `exclude`/`restartCountAfter`、`todo_write` reminder（默认关）、`latest-reminder`、action card 后的状态通知。
- [ ] **PTC 程序**：`run_code` 的 Description/SDK 指令/`inspect`/Image/输出截断；旧程序用 `return`/最终表达式/`console.log` 是否仍能给出模型可见结果（预期：scoped REPL 下行为不同）。
- [ ] **action cards**：标准/PTC/Creator/SDK 下 `action-card` block 是否变为卡片；`propose_action` 是否从工具列表消失；旧 Session 的 `propose_action` 只作为普通工具行。
- [ ] **错误码**：`INVALID_TOOL_ARGUMENTS`、`WEB_FETCH_*`、`SKILL_*`、`PLAN_*`、`HOST_*`、`TOOL_REGISTRY_UNAVAILABLE` 等是否进入正确的重试/展示/审计分支。

### 第 4 层：Session 与持久化

- [ ] 打开一个 **rc.5 写出的普通 Session**：历史、标题、工具结果、模型选择、系统消息都能显示；继续发消息成功。
- [ ] 打开 **rc.5 写出的 worktree/切换过目录 Session**：确认它回到原项目/最后 `workspace-root/change`（不是旧 `working-directory/change`），并在新会话里验证 `enter_worktree`/`setWorkingDirectory` 能恢复预期目录。
- [ ] **旧 system/message 格式**：最早一份完整提示词 + 后续空/增量消息，升级后下一请求是否以正确的完整头+增量显示。
- [ ] 在 rc.2 写：普通对话、工具调用、PTC 程序、subagent、sidechat、rewind、exec-host 切换、action card decision、CUA、IM（如启用）、feedback、compaction；然后 **resume、fork、再次压缩、切换模型、重启进程**。
- [ ] 在 rc.2 中打开旧 Session 后，检查 `session/end-seed` 位置、`permission/preset`、header `origin`/`parentSession`。
- [ ] 用旧版 reader（或旧版本地进程）读取新 Session，确认包含 `workspace-root/change` 等非 ignorable 事件时**拒绝**，不要混跑同一存储目录。
- [ ] SQLite 存储：备份后首次打开升级，确认新库可用；旧版本不能再打开；恢复/回滚流程演练。
- [ ] `ctx.sessionData` 服务重启/卸载后尝试 create/open/fork，确认报 `SESSION_DATA_SERVICE_UNAVAILABLE` 而不是静默丢失。

### 第 5 层：Web/Client/UI

- [ ] 页面加载：Console 无模块表错误、无 React 错误/告警、无 `Cannot read properties of null (reading 'useState')`；Network 中 `/plugins/events` 不再是所需端口（改为 Remote 流）。
- [ ] 自定义槽：目标槽仍存在且渲染；移除的槽（`settings.plugins.tab`、`conversation.session.header.actions.subagent.footer`、`conversation.session.panel.indicator`）不再被依赖；`settings.general.*` group 槽注册位置正确。
- [ ] 标准 props：手写组件测试/运行时收到 `useTheme`、`useMobile`、`useMediaQuery`、`useDocumentPortal`、`useDocumentViewport`；组件读取的插件已注入 `uiResponsive`/`theme`/`uiSession.sessionStatus`。
- [ ] 视觉/选择器：旧 CSS Modules 类名、`[data-plugin-css]`、直子选择器是否失效；`data-slot`/`data-slot-item`/`data-slot-children`/`data-plugin` 是否匹配；Portal 内容是否在 body 正确挂载。
- [ ] 设置页：Plugins 页能看到插件设置页/配置 tab；Settings 中 Built-in plugins 旧入口不存在；group 槽内置行位置正确；`settings.section` 的包名归属没有导致页面跑到错误位置。
- [ ] 自定义路由：登录页/静态资源/登录回调的 `auth` 策略正确；匿名请求被拒绝或放行符合声明；匿名接口仍能过源检查；`trustedHosts` 覆盖反代/隧道主机。
- [ ] 登录/Cookie：旧 Cookie、`/connect`、页面 v2 Cookie、SSO/设备登录、Remote connection（如启用）；`cookieMaxAgeDays` 从 authentication-token 读取。
- [ ] 插件启用/禁用/更新：页面不刷新能收到 graph 变化（`pluginEvents/follow` 有权限时）；禁用后样式/模块卸载；enable 后重新加载；release 不匹配时只提示不应用。
- [ ] HMR/重建：改一个插件资源后刷新页与不刷新页的行为；`ui-react` 被重建需要整页刷新。

### 第 6 层：领域能力（按启用情况选做）

- CUA：系统输入默认关；`show`；其它 Space；窗口被遮挡；Windows AUMID；`cua_run_code`；`app-cast` 帧率；旧 native 构建产物清理。
- IM/连接器：账号挂载、`im/*` 消息来源持久化、消息工具、鉴权/Token 提供者。
- 语音/朗读/sidechat：新 bundle 默认值与 provider 选择；`side` origin 的 Session 可读。
- Office/文档：`document_*` 工具是否出现、`document_render` 的 renderer、`poppler` 默认；旧 `office_*` 调用在旧 Session 中仅作为历史显示。
- Schedule/LiveShare/Forge：`schedule` 工具、`liveshare` 插件方法延迟、Forge provider 新必填字段、`tool-missing`/`rate-limited`。
- 设备/远程配置/桌面：`deviceHub`、`remoteConfig`、`desktopFiles`、`nativeOpen`、Desktop 认证 IPC。

---

## 三、高风险用例库（可直接执行）

下面每个用例都给“操作 → 预期 → 不通过时看什么”。

### 用例 A：旧条件工具变成永远可见

1. 在插件里注册工具：`ctx.tools.register(tool, { when: () => false })`（旧写法）。
2. 用该插件启动一个 Agent，抓模型请求。
3. **预期（迁移后）**：工具仍然出现且可调用；`when` 从未执行。
4. **不通过**：工具消失（说明仍走到旧条件）或启动报“参数过多”（说明代码/构建仍是旧版）。
5. 修复方向：改用 `AgentToolRegistry` 按 Agent 增加/移除工具。

### 用例 B：没有 root registry 的自定义组合

1. 组合里只挂 `@deepseek-ai/dsh-tools`，不挂 native/PTC root。
2. 让插件注册一个工具，并调用 `ctx.tools.get/getAll`。
3. **预期**：`register` 不抛；`get/getAll` 抛 `TOOL_REGISTRY_UNAVAILABLE`；模型请求无该工具。
4. 加挂 `@deepseek-ai/dsh-tool-registry-native` 后：root 被选中，工具出现。

### 用例 C：system-prompt 缺 `sessionProjections`

1. 自定义组合只挂 `dsh-system-prompt`，不挂 `dsh-session-projection`。
2. 观察插件状态与模型请求。
3. **预期**：system-prompt 插件停在 pending（不是启动崩溃）；依赖它的 Agent 拿不到系统提示。
4. 补 `dsh-session-projection`：提示词出现，且自定义循环需要调用 `assembly.systemUpdates(retry)`。

### 用例 D：system-prompt 同名 section / trim / retirement

1. 同一 scope 依次 `section({name:'x',order:10,text:'A'})`、`section({name:'x',order:10,text:'B '})`。
2. **预期**：请求中只有 `B`（按 trim 后）；不抛重名错误。
3. dispose 第二个注册，下一请求收到 `A`；dispose 第一个并确认已提交过，下一请求收到 retirement notice 或默认 `The earlier instructions from x no longer apply.`（取决于配置）。
4. 用 `replacement`/`interpolate:false` 再跑一遍，确认 notice 不参与文本比较。

### 用例 E：旧 `working-directory/change` 被忽略

1. 取一个 rc.5 Session：模型调用过 `working_directory({cd: ...})`，或进入过 worktree。
2. 在 rc.2 中新开该 Session。
3. **预期**：cwd 是原项目/最后 `workspace-root/change`；模型请求的 `Current working directory` 反映这个目录；旧 `working_directory` 调用只是历史。
4. 确认新写入 `workspace-root/change` 后，rc.5 reader 无法解码该日志。

### 用例 F：exec-host 上的工具（`host` 默认值）

1. 组合连接一个 SSH/exec-host，选该 host 执行；调用一个未声明 `host` 的自定义工具。
2. **预期**：调用在 policy 之前以 `HOST_UNSUPPORTED` 失败，不落到本地。
3. 给工具加 `host: 'bound'`（或按能力正确声明 `explicit`/`independent`）再跑，确认按目标 host 执行。
4. 同时确认 `toolExecHosts`/`workingDirectory.host` 与 `workingDirectoryHost` 投影一致。

### 用例 G：自定义 Web 路由的 auth

1. 在插件里注册 `{ kind: 'exact', path: '/custom', handler }`，不带 `auth`。
2. 未登录请求 / 已登录请求各发一次。
3. **预期**：默认 `required`；没有认证时 401/503；有 Peer 时 200。
4. 显式加 `auth: 'anonymous'` 后未登录可访问（仍过源检查）；`auth: 'deny'` 对所有请求拒绝。

### 用例 H：Cookie 期限迁移

1. 在 profile 中给 `connection` 配置 `cookieMaxAgeDays: 7`（旧位置）。
2. 启动并登录。
3. **预期**：该值被忽略；实际 Cookie 有效期取 `authentication-token` 的 `cookieMaxAgeDays`（默认 30）。
4. 移到 `authentication-token` 后重启，确认值生效。

### 用例 I：`ui-react` 缺失/重复 React

1. 自定义 Web 组合不列 `ui-react`。
2. 打开页面。
3. **预期**：浏览器报 `require("react/jsx-runtime") missed the module table`（boot 页列出失败插件），不是静默空白。
4. 加回 `ui-react`；刷新后恢复。若插件自己打包了 React 18，确认元素不渲染/旧 API 报错，改为 external。

### 用例 J：Client 同步配置

1. 写一个 Host `Volatile<string>` 字段和共享 `Config` interface，Client 不导出 `Config` schema。
2. 验证 Client `apply(ctx, config)` 收到的是 `SyncedConfigRef` 对象，不是 `undefined`；`config.field.get()` 返回 Host 当前值并随 Host 更新。
3. 再给 Client 加 `export const Config = ...` 并让 Host 声明 volatile 字段：**预期激活失败**。
4. 检查 secret 字段不会出现在 graph row/浏览器。

### 用例 K：`dsh.client.inject` 已删包

1. 在浏览器插件的 `dsh.client.inject` 里保留 `@deepseek-ai/dsh-client-ui-settings-plugins`。
2. 加载页面、打开该插件功能。
3. **预期**：模块图静默跳过该依赖，加载不报错；但真正依赖该包内容的 UI 不出现。删掉后用 Cordis service 注入替代。

### 用例 L：PTC 程序输出与状态

1. 默认配置（`persistent-in-memory`，`replScoped` 默认 true）运行：
   - `const x = 1; x`（最终表达式）→ 预期无模型可见输出；
   - `const x = 1; inspect(x)` → 预期输出 `1`；
   - 先存 `let n = 1`，再调用：`n = n + 2; inspect(n)`，然后第三次 `inspect(n)` → 观察 scoped 复制语义；
   - 顶层 `return` → 预期不支持（scoped REPL）。
2. 自定义 bootstrap 仍报协议 3/4/5 → 预期派发前被拒；协议 6 正常。
3. 触发 runtime reset/unload 后运行程序 → 确认 `ptc-runtime/state-lost` 与模型提醒出现。

### 用例 M：Skill 目录与 host

1. 本地与远程两个 host 各放一个同名/不同名技能。
2. `tool-skill` 的 catalog、`skill({name})`、用户 `/name` 调用。
3. **预期**：远程 host 查询不被本地缓存污染；`allowHostSwitch: false` 时只保留该 host 或 URL/无 base 的技能；`excludedSkills` 在 catalog、按名加载、用户调用三处都排除。
4. 工具被 `restrict` 后：模型工具消失，但技能 catalog 是否仍出现与 `guidance`/配置有关，按预期记录。

### 用例 N：Action card 迁移

1. 使用注册了卡片的技能/插件，让模型输出 `action-card` block。
2. **预期**：卡片出现在回答下方，`propose_action` 工具从请求中消失；`ctx.actionCards.act(..., cardId, ...)` 能记录决定。
3. 打开一个 rc.5 用 `propose_action` 写的旧 Session：**预期**该调用只是普通工具行、不产生卡片，旧决策不读取。
4. `cardId` 决策跨 turn 保留，旧 `replaced` 阶段不再出现。

### 用例 O：审批问题 `remember`

1. 自定义 answerer 或 UI 构造 `intent.kind === 'approval'`。
2. **预期**：用 `remember: { approve, reject }`（而非 `always`）构造；选项标签集合与 `options` 匹配。
3. 传旧的 `always` → 新字段缺失，审批 UI 不会出现“记住”选项（或在严格校验处失败）。

### 用例 P：消息反馈的冷/热路径

1. 对一个已存储（未加载）Session 调 `messageFeedback.list`。
2. **预期**：Host 解析/恢复该 Session（需 session controller）；没有 controller 时拒绝；不再依赖 projection cache。
3. 监听 `feedback/committed` 的插件不再收到事件；评分/撤回只通过 live Session 写入并触发 OTel 采集（如启用）。

### 用例 Q：`session/resume` 与 SDK 时区

1. 向 SDK server 发 `session/resume` 时带额外字段（例如旧的 `model`）→ **预期**拒绝未知字段。
2. 发 `session/prompt` 带非法 `timeZone: 'CST'` → **预期**请求在创建 Session/路由输入前失败（JSON-RPC 错误）。
3. 不传 `timeZone`：模型请求出现进程时区（若可规范化），或 `unavailable`；容器 `TZ=GMT` 之类需实测。
4. 开启 `mcpManager` 时设 `startupWaitMs`，观察 `initialize` 是否等待首次 MCP 连接及超时后仍成功。

### 用例 R：Headless 与预设

1. 用自定义 headless profile 挂 `dsh-headless` 但不挂 `agentPresets`，执行 `--session-id <id>`。
2. **预期**：明确报错（需要 agentPresets），不是“直接运行”。
3. 在 Web 中打开一个无 preset 的 Session 并发送消息 → 记录 `agent-preset/selected`；再用 headless `--session-id` 接管 → 预期拒绝并说明 preset 不被 one-shot runner 支持。
4. 用 `sdk-preset` profile 验证 SDK server 挂 preset registry 的行为。

### 用例 S：bundle 行包选择与 profile 覆盖

1. 在 profile 里放一个与 `@deepseek-ai/dsh-tool-skill` 同名的本地包（改 description）。
2. 启动并抓模型工具描述。
3. **预期**：bundle 行仍用 bundle 自己的 package（改过的副本不生效）；要在 profile 里替换，必须 disable 原行并按路径插入。

### 用例 T：旧 profile 自动迁移

1. 用一份带 `@deepseek-ai/dsh-cua-bundle`、`@deepseek-ai/dsh-personalized-recommendations`、`@deepseek-ai/dsh-deepseek-chat-import` 的 profile 启动 rc.2。
2. **预期**：加载时改写 `package.json` 去掉退役 bundle；CUA 选择转为 `ui-cua.enabled`/相关行（若 CUA bundle 被选中）；原有 `cordis.patch.yml` 覆盖不自动删除，需人工检查。
3. 备份的旧 profile 能回滚；新 profile 与旧 DSH 不共享 Session 存储。

---

## 四、按插件类型的快速矩阵

| 插件类型 | 必做效果验证 | 必做反例/持久验证 |
|---|---|---|
| 工具/Prompt 扩展 | 工具在模型请求中出现；schema 正确；guidance 随可见性；system section 更新/trim | `{when}` 不生效；无 root；restrict/shadow；PTC 下 bindings |
| Prompt/System integration | section 增量、notice、complete/retirement、toolOrder；compaction 后重建 | 同名注册覆盖；resume 旧 system/message；adapter 累计 |
| Web 路由/Remote/SSH 工具 | 路由 200/401/503；Peer 参数；`auth: anonymous`；Remote 权限 | 匿名请求、反代/trustedHosts、Cookie、SSH host 的 `HOST_UNSUPPORTED` |
| Client UI/Slot 插件 | 槽渲染、标准 props、DOM/CSS 选择器、设置/插件页入口 | 删槽不渲染；禁用卸载；React 19；synced config；HMR |
| Session/存储读取插件 | 旧日志打开、resume、fork、投影读取 | 旧 `working-directory/change`、新事件旧 reader 拒绝、sessionData 生命周期 |
| LLM adapter/provider | 流式响应、工具调用、重试、model catalog、图像 target | 旧导出删除；`deepseekAuth` 缺失；pi-ai 请求默认/目录；非法时区 |
| exec-host/远程工具 | 本地/远程工具调用、host 选择、cwd/投影、文件读取 | 未声明 `host` 的 `HOST_UNSUPPORTED`；SSH bootstrap/协议；`workingDirectoryHost` |
| subagent/team | `list_agents` 对象形状、给初始任务来源、continuable、model selection | `prepareContinuable` 删除；`list_agents` 旧数组解析；team task blocked |
| MCP/连接器 | 工具加载（eager/on-demand）、OAuth 账号、连接重试 | 旧 helper 导出删除；SDK 无 mcp-account；toolLoading 默认 |
| SDK/Headless 自动化 | initialize 等待、prompt/query、resume、working-directory、timeZone | 未知字段拒收；agent preset；prompt 失败回队列；`startupWaitMs` |

---

## 五、本机 profile 的专项核对（2026-12-16 快照）

当前全局 `dsh` 已是 `0.3.0-rc.2`，Web profile 已装上：`dsh-better-sidebar@0.35.1`、`dsh-client-auto-continue@0.24.0`、`dshmarket@1.88.2`、`dsh-agy-link@0.6.170`、`@arcships/dsh-dim-oauth@0.2.2`、`@quill507/dsh-auto-approval-llm@0.0.43`、`dsh-bundle-cursor-acp@0.1.1`。`compatibility.json` 里有一条 `dsh-bundle-cursor-acp@0.1.1 → 0.3.0-rc.2` 的豁免；旧 `dsh-cua-bundle` 已不在 `dsh.profile.bundles`。

建议按下面的“每插件一张卡”验证：

### 5.1 `dsh-better-sidebar@0.35.1`

- [ ] 右侧栏出现，`/sidebar/*` 路由（bundle/api/upload/write/archive/file/html）行为正常；这些路由显式 `auth: "anonymous"`，确认未登录/跨源仍被其 fence 拒绝，未因默认 auth 改变而 401。
- [ ] 它使用 `useTheme`/新的 `ui-responsive` props 的组件是否正常（构建版本应已适配）。
- [ ] 文件监听/Worktree/文件树在 Session 切换、目录变更后仍刷新；`workingDirectory` 事件语义变化是否影响其路径解析。
- [ ] 其 `dsh.client.inject` / 对 `dsh-client-ui-slots`、`ui-primitives` 的导入是否全部改走 `/client`。

### 5.2 `dsh-client-auto-continue@0.24.0`

- [ ] 两个路由 `/api/auto-continue-bridge`、`/api/auto-continue-action` **没有显式 `auth`**：在 0.3.0 默认 `required` 下，浏览器同源页面是否仍能连上 SSE/发送 action（在已登录/未登录两种状态都看一次 Network 状态码）。
- [ ] `dsh.client.inject` 仍包含已删除的 `@deepseek-ai/dsh-client-ui-settings-plugins`（静默忽略）——确认设置页实际由 `settings.section` 等新路径出现，而不是靠旧包。
- [ ] 自动继续的会话恢复/停止/菜单在 `agent-loop`/inbox 返回语义变化后仍按预期工作。

### 5.3 `dshmarket@1.88.2`

- [ ] Plugins 页的 Discover/设置页来自 `plugins.tab`/`plugins.bundle.config` 等新槽；旧 `settings.plugins.tab` 注册仍在客户端 bundle 里（等待一个不存在的声明），确认它不导致报错、也不阻塞新页面。
- [ ] 市场路由的自定义 `refuseUnadmitted` 与新的路由默认 `auth` 叠加后，匿名/登录/错误源请求结果符合预期。
- [ ] 安装/更新/回滚流程中的 `plugin-manager` 新错误码、`already-installed`、元数据缓存没有破坏市场 UI。

### 5.4 `dsh-agy-link@0.6.170`

- [ ] `appendPluginRecord` 仍从 `@deepseek-ai/dsh-session` 动态 import，预期在 0.3.0 里降级：日志出现 `translation records unavailable`，翻译记录/ACP notice 写不进 Session。判断这是否仍可接受；若要修，改为 `dsh-session-store`。
- [ ] 它调用 `ctx.connection` 旧方法时有 `typeof requestRejection === 'function'` 守卫，可能走 fallback；在本地/反代/远程场景验证媒体/open 路由的鉴权与 403。
- [ ] `Response`/上下文大小、`useSessionStatus`/`actionCards` 等 UI 在 0.3.0 的新协议下正常；重点测翻译、媒体预览、ACP。

### 5.5 `dsh-bundle-cursor-acp@0.1.1`

- [ ] 预检豁免生效（无 `disabling profile plugin row`）。
- [ ] Host 的 ACP 会话、`settings.section`、`conversation.input.right` 配额药丸、`modelDirectories` 仍正常。
- [ ] Host 文件 `fence.js` 对 `connection.requestRejection` 有 `typeof` 守卫；验证反代/远程/本地三种来源下路由拒绝逻辑。
- [ ] 它仍声明 `engines.dsh <0.3.0`；任意次升级都要维护豁免或改本地 manifest，升级后重跑预检。

### 5.6 `@quill507/dsh-auto-approval-llm@0.0.43`

- [ ] `tools/pre-execute`、`dsh-llm`、`dsh-session`、`dsh-permission-presets`、`dsh-user-approval` 的行为；尤其 **审批策略/auto review** 在 `permission-presets` 的新会话/恢复语义下是否正确。
- [ ] Client `dsh.client.inject` 仍引用已删 `ui-settings-plugins`（静默忽略）；确认其设置页仍通过新的 `settings.section`/Plugins 页出现。
- [ ] `createUserMessage`、`LlmError`、`ctx.approval`/`userQuestions` 的错误/决策分支是否仍匹配 0.3.0。

### 5.7 `@arcships/dsh-dim-oauth@0.2.2`

- [ ] `LlmAdapter`/`LlmError`/`@deepseek-ai/dsh-llm-pi-ai` 的兼容性（它自定义 provider 与模型选择）；尤其 pi-ai 1.8/1.9 catalog 与请求默认值变化是否影响其模型列表。
- [ ] `webServer.register` 的 OAuth 路由默认 `auth: required` 后，本地登录回调/状态接口是否仍可用；其本地来源检查是否与新 auth 重复/冲突。
- [ ] `dsh-attachment`/图像预算 API 是否用到已改名的 `ImageRequestTarget` 字段（如果它只做文本模型可忽略）。

### 5.8 通用检查

- [ ] 所有插件重做一次 `import()`/页面加载 + 功能点击；`dshmarket` 与系统插件列表能显示；`compatibility.json` 只保留必要豁免。
- [ ] 备份 `~/.dsh/profiles/web` 的 manifest/patch/lock；升级期间产生的 Session 与旧版不混跑。

---

## 六、判定与记录模板

每个测试项记录一行：

```text
ID: A-01
插件/版本:
场景:
操作/输入:
预期:
证据（日志/请求/截图/Session seq）:
结果: PASS / FAIL / BLOCKED / 不适用
备注/下一步:
```

判定建议：

- **PASS**：效果出现且反例也符合预期，重启/恢复后仍成立；
- **FAIL**：功能缺失、行为与预期不符、或出现未明确允许的降级；
- **BLOCKED**：被环境/其他插件阻塞（记录具体错误，不要写“不正常”）；
- **不适用**：插件未使用该能力（在记录中写明依据，例如“未挂 exec-host”）。

完成迁移验证至少需要：

1. 第 0–2 层无 FAIL；
2. 模型可见面与迁移前基线逐项对比（差异必须是 [09](./09-source-diff-audit.md) 能解释的）；
3. 至少一份 rc.5 Session 的打开/继续/压缩/恢复通过；
4. 所有启用的自定义路由、槽、工具、命令、技能都有正向+反向验证；
5. 明确记录所有仍存在的降级/豁免（如 `dsh-agy-link` 的 `appendPluginRecord`、`dsh-bundle-cursor-acp` 的豁免），供下次升级复查。

---

## 七、可自动化/可脚本化的部分

不建议把所有检查都做成一键脚本，但以下值得脚本化，作为每次升级的“门”：

```sh
# 1) 插件包里的 @deepseek-ai/* 引用与旧符号扫描
rg -n "dsh-session/(surface|fork)|dsh-tool-executor-|dsh-tool-office|dsh-tool-working-directory|dsh-experimental-ptc-runtime-python|dsh-experimental-cua-macos|dsh-cua-bundle|dsh-client-ui-settings-plugins?|settings\.plugins\.tab|appendPluginRecord|ToolExecutor|ResolvedToolSet|sessionFileReferences|requestRejection|cookieMaxAgeDays" ./node_modules/<plugin> ./src

# 2) 每个 JS 入口真正加载（Node 端）；用插件自己的依赖解析
node --input-type=module -e "await import(process.argv[1])" ./node_modules/<plugin>/lib/index.js

# 3) profile 预检与组合
dsh --profile web --dump-config > /tmp/web-config.txt
rg -n "disabling profile plugin row|invalid plugin|invalid entry options|invalid config|missing module" /tmp/web-start.log

# 4) 旧日志/新日志目录分离
export DSH_HOME=/tmp/dsh-test-home
```

模型请求、DOM、Session 事件的对比建议保留为测试夹具（fixtures）而不是临时人工看：下次升级直接重放，比重新口头描述可靠得多。
