# 新执行面与编排 seam：面地图

> 除了 shell / fs / subprocess 这些教科书 seam，DSH 还有一批较新的能力面：浏览器与桌面控制、人机阻塞超时交互、语音、账号登录态、MCP resources、文档转换、交付物、插件编排、会话执行目录、翻译。它们的形状各不相同——有的是独占注册位，有的是 core 服务，有的直接是 Remote 服务。本篇按形状给每张面一个定位：Service 合同、provider 集、启用方式与消费者。SSH 远程执行族单独成页（[`03-ssh-execution.md`](./03-ssh-execution.md)），这里不重复；某个面挣到自己的深潜页时再展开。

源码核验入口：`packages/browser-use/`、`packages/computer-use/`、`packages/interaction/user-questions/`、`packages/experimental/speech-to-text/`、`packages/experimental/api-speech-to-text/`、`packages/experimental/speech-to-text-deepseek/`、`packages/experimental/speech-to-text-sensevoice/`、`packages/experimental/voice-input-bundle/`、`packages/experimental/client-ui-voice-input/`、`packages/account/deepseek-account/`、`packages/mcp/mcp-resources/`、`packages/document/office-kit/`、`packages/deliverables/`、`packages/boot/plugin-manager/`、`packages/boot/config-editor/`、`packages/session/working-directory/`、`packages/context/working-directory-context/`、`packages/experimental/worktree/`、`packages/experimental/tool-worktree/`、`packages/api/remote-access/`、`packages/boot/plugin-market/`、`packages/experimental/translator/`、`packages/experimental/client-ui-cot-translation/`、`packages/experimental/claude-code-mods/`、`packages/bundle/web-app/`、`packages/web/web-deepseek-api/`。

## 独占注册位：browserUse 与 computerUse

Definition 是 `BrowserUseRegistry`（`packages/browser-use/browser-use/src/index.ts`），合同极小：一个可选的 provider 名 + `register()` 独占槽位。第二次注册失败，**重复当前名字也失败**——一个部署同时最多一个浏览器后端。注册只是占位：provider 自己带 tools、自己拥有每个 Session 的浏览器资源，`ctx.browserUse` 不添加任何模型可见工具（组 README）。

provider 全部住在 `packages/experimental/`（见 [`../experimental/00-map.md`](../../experimental/00-map.md)）：`browser-use-stagehand-native`（`inject = ['browserUse', 'agents', 'tools', 'systemPrompt']`）、`browser-use-chrome-devtools-mcp` 与 `browser-use-playwright-mcp`（inject 五项、含 `workingDirectory`）。后两者经共享库 `browser-use-runtime` 的 `mountSessionMcp` 在 `agent/created` 时启动 per-Session MCP client 并在首个模型请求前完成 tool 发现（注册统一发生在 `packages/experimental/browser-use-runtime/src/mcp.ts`）。启用：核验全仓无 shipped bundle/app 挂载任何一个——纯 opt-in，仅 `snapshots/session/browser-use-*` 等快照场景显式挂 `browser-use` 注册服务 + 恰好一个 driver。

`ComputerUseRegistry`（`packages/computer-use/computer-use/src/index.ts`）与 browserUse 逐行同构：独占名槽、重复注册即败、不自带工具。实验性 driver 仍留在 `packages/experimental/`（`computer-use-cua-driver-mcp`、`computer-use-cua-driver-native`，后者 `inject = ['computerUse', 'tools', 'systemPrompt']`）；正式原生 CUA 家族位于 `packages/computer-use/`（`computer-use`、`cua`、`cua-macos`、`cua-windows`、`cua-mcp`、`app-cast`、`cua-animations`）：

- **出货形态**：`@deepseek-ai/dsh-cua-mcp` 是独立 **profile 模板**（`PROFILE_TEMPLATES['cua-mcp']`，`packages/util/official-bundles/src/bundles.ts`，不是可选 bundle）；旧可选包 `@deepseek-ai/dsh-cua-bundle` 已退役。Web/Desktop 内置通过 `packages/bundle/web-app/cua.patch.yml` 挂载：`ui-cua`（`@deepseek-ai/dsh-cua`）在 macOS/Windows 默认 `enabled: true`，并控制 `cua-macos` / `cua-windows`、`frame-forwarding`、`app-cast`、`cua-animations` 的激活。
- **工具与运行时**：原生 provider 默认 `agentPreset: 'ptc'`、`offerSkill: true`（自动注册 `computer-use` skill）。PTC preset 上的 Agent 获得原生 `cua` 工具，其余 Agent（含 Standard / Creator / Minimal / 无 preset，Chat preset 的白名单除外）通过独立的持久化 Node 环境获得预装全局 `cua` 对象的 `cua_run_code`，并向外发布 `ctx.cuaPrograms`（`release(agent)` / `screenshotRequestTarget(image)`，`packages/computer-use/cua/src/tool-registration.ts`）；窗口预览插件 `app-cast` 发布 `ctx.appCastOverlays`（`packages/computer-use/app-cast/src/index.ts`）供动画等叠加层订阅。
- **同意与 30 秒自动拒绝**：共享控制面 `ctx.cuaAccess` 负责应用与系统输入授权。在挂载了 `ui-cua` 的 profile 上，应用授权、系统输入授权与首次使用引导提示统一采用 `approvalTimeoutMs: 30_000`（`packages/computer-use/cua/src/config.ts`）：倒计时结束自动拒绝（返回 `APP_ACCESS_TIMED_OUT` / `SYSTEM_INPUT_APPROVAL_TIMED_OUT` 且不持久化拒绝，首次引导超时关闭且不保存，下次选应用再弹），用户在卡片内交互即经 Host 取消过期倒计时。完整机制、安静输入保护、held-input 纪律与 GPU 共享纹理链路见 [`05-computer-use-app-cast-and-shared-texture.md`](./05-computer-use-app-cast-and-shared-texture.md)。

## 人机交互与阻塞超时：userQuestions

`ctx.userQuestions` 的 Definition 与实现合并在 `UserQuestionService extends TypertRemoteService`（`packages/interaction/user-questions/src/index.ts`），面向模型的工具在 `tool-ask-user`，UI answerer 挂在 Agent-scoped waterfall `user-questions/request` 上。它同时支撑两种超时语义：

- **前台限时等待（`askTimed()`）**：用于定时 `ask_user_question`；前台倒计时到期转为 `{ pending: true, callId }` 返回模型，问题留在 `userQuestions` projection 的 `continued` 状态，后续用户通过 `@Remote answer()` 以 `user-question-reply` 消息 steer 回会话。
- **阻塞超时（`ask({ ..., timeoutMs })`）**：用于 CUA 授权等不得进入 `continued` 列表的阻塞请求（避免共享观察者代答）。由 `QuestionDeadline`（`packages/interaction/user-questions/src/question-deadline.ts`）持有 Host 侧计时器；Client 通过 `@Remote({ mode: 'stream' }) watchTimeout(agent, id, signal)` 观察剩余时长而不暂停倒计时，一旦用户交互即调用 `@Remote holdTimeout(agent, id)` 永久关闭超时并保持问题可答；未 hold 而到期时以 `UserQuestionError` code `ASK_TIMED_OUT` 拒绝。完整协议、竞态栅栏与各入口降级行为见 [`08-user-questions-and-blocking-timeouts.md`](../../tools-prompt-llm/08-user-questions-and-blocking-timeouts.md)。

## 语音输入：speechToText 与 speechController

`ctx.speechToText` 是实验性语音转写注册表 `SpeechToText extends Service`（`packages/experimental/speech-to-text/src/index.ts`），持有 volatile 配置 `defaultProvider`（可设 `'auto'` 跟随 `autoOrder`）与 `language`，通过 `register()` 接收具名 provider、经 `follow()` 广播就绪快照并通过 `configure()` 把用户偏好写回 profile。当前两家实现为云端 `speech-to-text-deepseek`（`deepseek-asr`）与本地 `speech-to-text-sensevoice`（`sensevoice-local`）。

对外出口是 `SpeechController extends TypertRemoteService`（`packages/experimental/api-speech-to-text/src/index.ts`，namespace `speech`，`ctx.speechController`），暴露 `catalog`、`follow`、`configure`、`prepare`、`cancelPreparation` 与 `transcribe`（校验 WAV 字节/时长上限后调 `speechToText.resolve()`，不激活 Agent 也不写入 Session 事件）。整套能力由可选 bundle `voice-input-bundle`（`packages/experimental/voice-input-bundle/cordis.patch.yml`）装配上述服务与前端 `client-ui-voice-input` 一同交付。

## 账号登录态：deepseekAccount

Definition 与实现收拢于具体服务 `DeepSeekAccount extends TypertRemoteService`（`packages/account/deepseek-account/src/index.ts`；原抽象分离包 `deepseek-account-platform` 与 `api/account-controller` 已撤除）：登录授权、`getPlatformSession`、账号态直接经 `@deepseek-ai/dsh-deepseek-account/remote` 暴露给 Web 与桌面 UI；推理解析侧 `llm-deepseek-account` 每次请求调共享解析器 `resolveDeepSeekAccountToken(ctx, connection.baseURL)`（`packages/llm/llm-deepseek-account/src/index.ts`），取不到即抛 `ACCOUNT_SIGN_IN_REQUIRED`、不落回 key；裸 key 仍走 `llm-deepseek-api-key` 独立行。listing 请求、缓存与 listed-catalog 解析仍在共享传输（`packages/llm/llm-deepseek/src/listing.ts`、`listing-cache.ts`、`listed-catalog.ts`）。`apps/desktop-host/src/platform-session.ts` 消费 `getPlatformSession`。凭据优先级、`ctx.authorization`、`ctx.deepseekAuth`、聊天导入与 7 家官方连接器的完整机制见 [`03-credentials-account-and-connectors.md`](../integration/03-credentials-account-and-connectors.md)。

## MCP resources 的独立面：mcpResources

Definition 是 `McpResourceRuntime`（`packages/mcp/mcp-resources/src/index.ts`，`inject = ['tools']`）。每个配置过的 MCP server 经 `register(server, provider)` 进 scope 层；provider 合同只有一个方法 `request()`，server 自己的连接插件拥有它。共享 tools 三个：`list_mcp_resources` / `list_mcp_resource_templates` / `read_mcp_resource`（`src/tools.ts`），由 scope 独立持有、不随单个 server 的挂载行消失（首个 provider 注册时创建，最后一个注销时拆除）；system prompt 侧加一段 `mcp-resource-servers` 点名可用 server。挂接方是 `mcp-client`：每个连上的 server 作为 provider 注册（`packages/mcp/mcp-client/src/server-context.ts`）。对照 [`02-external-ecosystem.md`](../integration/02-external-ecosystem.md)：桥面是 tools only，这个独立包把 resources 补成可按需 list/read 的面；prompts 仍然没有。

## Remote 服务样本：officeKit

Definition 即实现：`OfficeKit` 继承 `TypertRemoteService`（`packages/document/office-kit/src/index.ts`，`ctx.officeKit`；原 `office-to-pdf` 与 `apps/desktop-host/src/office*.ts` 已移除）——它仍是 [`02-new-seams-remote.md`](../core/02-new-seams-remote.md)「非三角色 seam：API Remote」形状的样本，不是三角色 seam。机制：按声明的原生目标引擎（否则回落 Node WASM）在 Host 上转换、重算与渲染 PDF/图像，`ConversionQueue` 按并发/队列/字节上限收纳转换任务，`OutputStore` 按 `session/disposed` 释放临时输出；无可用原生 kit 时仍正常注册，只在调用转换时返回 `OfficeKitError('unavailable')`。配合 `packages/document/tool-document/`（`document_convert`、`document_recalculate`、`document_render`）与 `packages/skill/skill-office/`；Client 侧 `ui-sidebar-documentpreview`（`packages/client/ui-sidebar-documentpreview/src/client/office/index.ts`）注入 `'remote.officeKit'` 调用，该 Remote 随 `packages/api/remotes/src/client/index.ts` 清单挂载。

## 交付物：present 工具 + workspace/changes 事件族

三个包、两个 durable 事件。`tool-present` 注册 `present` 工具（`inject = ['tools', 'fs', 'agents', 'workingDirectory']`，`packages/deliverables/tool-present/src/index.ts`）：模型用一次调用声明已存在的源文件为最终交付物，引用进 tool result 持久化（硬上限 Config `maxFiles` 默认 8）。同组另有 `deliverable-file-references` 提供可复用文件引用提取。

`workspace-changes`（`inject = ['subprocess', 'fs']`，`packages/deliverables/workspace-changes/src/index.ts`）提供 `ctx.workspaceChanges`（`ctx.provide`）。机制：turn 开始/结束各做一次 git working-tree 快照，围绕每次文件工具编辑再做 whole-file capture 覆盖 git 看不到的路径（工作区外临时根里的 scratch 文件与 gitlink 内容被排除，`src/recorder.ts`）；结算时 append `workspace/changes` 会话事件，**事件只带 turn 号**（事件类型声明 `src/types.ts`），行数摘要与逐文件对比留在 Host 侧，由 `workspaceChanges.summary()` / `diff()` 按事件 seq 在 Session 存续期内供读。不在 git 仓库里时退化为只列文件工具编辑；subagent 会话不记录（`eligible()`）。消费者是 Client 的 `ui-deliverables`（`packages/client/ui-deliverables/src/client/turn-deliverables.ts`、`changes-summary.ts`、`present-open.ts`）。Document 条件激活、交付物不注册消息投影的原因以及 `exec-host` 远端守护进程机制见 [`06-document-deliverables-and-exec-host.md`](./06-document-deliverables-and-exec-host.md)。

## 编排面：plugin_manager 与 config-editor

`packages/boot/plugin-manager/` 提供 `ctx.pluginManager` 服务（`src/index.ts` 的 `PluginManager`，方法走 `@Remote` 装饰器）——`listPlugins` / `listVersionExemptions` / `setVersionExemption(packageVersion, runtimeVersion, enabled, acceptRisk)`。运行时拒绝是**类型化的** `ManagementFailure`：`code` 由调用方 locale 字典渲染，`incompatible-version` 附上被当前 DSH 版本拒绝的包/运行时/peer 范围数组（`packages/boot/plugin-manager/src/failure.ts`）。豁免是显式接受风险的双字段 API：`set_version_exemption` 授予/撤销一个精确 `包名@版本` 的兼容豁免，授予必须 `acceptRisk: true`，保存后触发 live 重载评估。模型可见入口是 `plugin_manager` 工具（`src/tools.ts`），调用走 `ctx.approval` 审批——profile 变更跨会话持久、安装的 Host 代码在 workspace sandbox 之外运行，这两条写进 justification 文案。

`packages/boot/config-editor/` 提供 `ctx.configEditor`（`src/index.ts`），合同是 **validate-then-write**：`edit()` 在文件锁内先 `resolveConfig` 校验下一步配置、再把 profile patch 写成原子 YAML（等值于继承层时删除 override 行），`reconcileProfilePatches` 失败即回滚写前内容；整个过程经 `hmr.runExclusive` 与 Loader 热重载串行。编排面的组合与 boot 时序归 composition 专题，见 [`../plugin-system/composition/00-map.md`](../../plugin-system/composition/00-map.md)。

## Session 执行目录：workingDirectory 与 worktrees

`ctx.workingDirectory` 的 Definition 与唯一 Provider 都是 `WorkingDirectoryService`（`packages/session/working-directory/src/index.ts`，`inject = ['fs', 'sessionProjections']`；`systemPrompt` 依赖已剥离至独立上下文插件 `@deepseek-ai/dsh-working-directory-context`）。该服务注册 `workingDirectory`（`stateVersion: 3`）与 `workingDirectoryHost`（`stateVersion: 1`）两份 Session projection，仅由 Host 侧调用 `set()` / `ensure()` 变更并写入 `workspace-root/change` 事件（旧 `working-directory/change` 事件已弃用且读者忽略）；同时 `sandbox-policy` 直接读取 `ctx.workingDirectory.get(session)`，因此 **`workspace-root/change` 会同步移动 `workspace-write` 的沙箱写边界**，原始 Session header 的项目目录保持不变。消费者包括 `working-directory-context`、`sandbox-policy`、`tool-fs`、`tool-bash`、`tool-pwsh`、`subagent`、`sdk-jsonrpc-server`、`workspace-changes`、`tool-skill`、`agent-instructions`、`tool-lsp` 等（见 `docs/capability-seams.md`）。

`ctx.worktrees` 的 Definition 与唯一 Provider 都是 `WorktreeService`（`packages/experimental/worktree/src/index.ts`，`inject = ['workingDirectory', 'fs', 'subprocess', 'sandbox', 'sandboxPolicy', 'sessionProjections']`），默认将新建 worktree 放入目标仓库相对路径 `config.directory`（默认 `.agents` 下的 `worktrees` 目录），并在 Session 归档时回收干净的未引用 checkout。模型面是 `packages/experimental/tool-worktree/src/index.ts` 注册的两个工具 **`enter_worktree`** 与 **`exit_worktree`**（`inject = ['tools', 'worktrees']`）：`enter_worktree` 进入已有同名 worktree 或在缺失/指定 `from` 时调用 `ctx.worktrees.create()` 创建新分支与 checkout 并切换 Session 工作目录；`exit_worktree` 调用 `ctx.worktrees.exit()` 切回源 checkout（保留该 worktree 与分支）。作为可选 bundle `@deepseek-ai/dsh-experimental-tool-worktree` 出货（`packages/util/official-bundles/src/bundles.ts` 的 `OPTIONAL_BUNDLES`），纯 opt-in。

## core 服务：remoteAccess、pluginMarket、webApp、claudeCodeMods

`ctx.remoteAccess`：`RemoteAccessService extends TypertRemoteService`（`packages/api/remote-access/src/index.ts`）——按业务注册的 role-based policy 决定非 owner Peer 能调用哪些 Remote 方法，过滤 list 结果，并逐 Peer 推 access snapshot。消费者是 `api-gateway`、`api-session-controller`、`api-workspace-controller`。它是 core 而非 seam——只有一份实现，没有第二个可替换后端。持久化 ack `2026-10-13-user-rpc-principal`。

`ctx.pluginMarket`：`PluginMarket extends TypertRemoteService`（`packages/boot/plugin-market/src/index.ts`，`inject = ['pluginManager']`）——读取用户配置的市场索引，`@Remote` 方法 `listIndexes()` 等，安装动作仍归 plugin manager。消费者是 `client-ui-plugin-market` 与自身，随可选 bundle `plugin-market-bundle` 出货。

`ctx.webApp`：`@deepseek-ai/dsh-web-app` 在 Web 组合里 `ctx.provide('webApp', { getAdvertisedUrl })`（`packages/bundle/web-app/src/index.ts`）：有配置的 publicUrl 就用它，否则回落到 listener origin。`DSH_WEB_URL`、启动时打开的 URL 与 `harness-dev-context` 读同一份值；后者的两条 prompt section 因此能保持去值，见 [`../tools-prompt-llm/01-prompt-section-order-and-prefix-stability.md`](../../tools-prompt-llm/01-prompt-section-order-and-prefix-stability.md)。

`ctx.claudeCodeMods`：`ClaudeCodeMods extends TypertRemoteService`（`packages/experimental/claude-code-mods/src/index.ts`，`inject = ['workingDirectory']`）——加载 mods，把它们的 hook 链从 harness 扩展点抬起来，并通过自己的 Remote 画 prompt 上方的条带。今天没有别的包消费它（生成表 consumers 列为空）。

## 翻译面：translator 与 cotTranslation

`ctx.translator` 的 Definition 是 `Translator extends Service`（`packages/experimental/translator/src/index.ts`），解析 Google 或 Bing 请求，并把共享实验结果经当前 Session writer 保留。`ctx.cotTranslation` 的 Definition 是 `CotTranslationController`（`packages/experimental/client-ui-cot-translation/src/index.ts`），服务已保存的 reasoning 翻译、复用缓存结果，并对未缓存的非活动 Session 加入普通 Session activation。两条 role 都是 `service`（生成表），随可选 bundle `cot-translation-bundle` 出货（`packages/experimental/cot-translation-bundle/cordis.patch.yml` 插入 `translator` 与 `cot-translation` 两行，后者设置 `provider: bing` 与 `targetLanguage: auto`）。

## ctx.web 的 DeepSeek provider

`web-deepseek-api` 把 DeepSeek 的 Search 与 Fetch API 注册进同一个 `ctx.web` seam（`inject = ['web']`，`packages/web/web-deepseek-api/src/index.ts` 的 `registerSearchProvider` / `registerFetchProvider`），配置以 `*Billing`（`auto|account|api-key`）、`*BaseURL`、`*ApiKeyEnv` 区分（`Config`；旧 `baseURL`/`apiKeyEnv`/`apiKey` 已退场）。`ctx.web` 当前的三家 provider 为 **`web-search-deepseek`、`web-deepseek-api`、`web-fetch-http`**（`docs/capability-seams.md`；旧 `web-search-exa` 与 `web-search-perplexity` 已移除；DeepSeek 模型路由外默认检索优先级选中 `deepseek-search-api`，`packages/web/web/src/index.ts`），Consumer 仍只有一个 `tool-web`。它自带外发证据（`packages/web/web-deepseek-api/tests/egress.spec.ts`，见 [`01-egress-proxy.md`](../integration/01-egress-proxy.md)）。持久化 ack `2026-10-13-deepseek-search-thinking`。

## 源码入口

| 路径 | 一句话 |
|---|---|
| `packages/browser-use/browser-use/src/index.ts` | `ctx.browserUse` 独占注册位 |
| `packages/computer-use/computer-use/src/index.ts` | `ctx.computerUse` 独占注册位（同形状） |
| `packages/computer-use/cua/src/index.ts` | `ctx.cuaAccess` / `ctx.cuaPrograms` 共享运行时、30s 授权超时与 `ui-cua` 开关 |
| `packages/computer-use/app-cast/src/index.ts` | `ctx.appCastOverlays` 窗口预览叠加层注册面 |
| `packages/interaction/user-questions/src/index.ts` | `ctx.userQuestions`：限时前台等待与 `QuestionDeadline` 阻塞超时 |
| `packages/experimental/browser-use-runtime/src/mcp.ts` | 两个 MCP 浏览器 driver 共享的 per-Session 挂载 |
| `packages/experimental/speech-to-text/src/index.ts` | `ctx.speechToText` 注册表：具名 provider、写回 profile 的选择 |
| `packages/experimental/api-speech-to-text/src/index.ts` | `ctx.speechController` Remote 出口 |
| `packages/account/deepseek-account/src/index.ts` | `ctx.deepseekAccount` 具体 `TypertRemoteService`（直接暴露账号 Remote） |
| `packages/mcp/mcp-resources/src/index.ts` | `ctx.mcpResources` scope 注册 + 三个共享 tools |
| `packages/document/office-kit/src/index.ts` | `ctx.officeKit` Remote 服务、转换队列与输出缓存 |
| `packages/deliverables/workspace-changes/src/recorder.ts` | `workspace/changes` 事件的发射点 |
| `packages/boot/plugin-manager/src/failure.ts` | `ManagementFailure` 类型化拒绝 |
| `packages/boot/config-editor/src/index.ts` | profile patch 的 validate-then-write |
| `packages/session/working-directory/src/index.ts` | `ctx.workingDirectory`：`workspace-root/change` 与 Session 目录投影 |
| `packages/context/working-directory-context/src/index.ts` | 工作目录的 model-facing 运行时上下文注册 |
| `packages/experimental/worktree/src/index.ts` | `ctx.worktrees`：Git worktree 创建、进入、退出与归档回收 |
| `packages/experimental/tool-worktree/src/index.ts` | `enter_worktree` 与 `exit_worktree` 模型工具 |
| `packages/api/remote-access/src/index.ts` | `ctx.remoteAccess`：非 owner Peer 的方法级准入 |
| `packages/boot/plugin-market/src/index.ts` | `ctx.pluginMarket`：市场索引读取 |
| `packages/experimental/translator/src/index.ts` | `ctx.translator`：匿名端点或原生 Flash 的机器翻译 |
| `packages/experimental/client-ui-cot-translation/src/index.ts` | `ctx.cotTranslation`：reasoning 翻译及其缓存 |
| `packages/experimental/claude-code-mods/src/index.ts` | `ctx.claudeCodeMods`：Claude Code mods 作为插件运行 |
| `packages/bundle/web-app/src/index.ts` | `ctx.webApp`：Web GUI 对外地址 |
| `packages/web/web-deepseek-api/src/index.ts` | DeepSeek Search / Fetch：`ctx.web` 的 provider |
