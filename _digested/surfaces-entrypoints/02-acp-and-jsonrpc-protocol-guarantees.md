# ACP 与 JSON-RPC 各自保证什么

> **为什么单独有这一页**：当外部程序（IDE、编辑器插件或 TypeScript/Python SDK）要通过标准输入/输出从进程外驱动 DSH 时，仓库同时提供 ACP 与 JSON-RPC 两套 stdio 协议入口。两者看似都在传 session 请求和流式更新，但面向的调用者与承诺相反：**ACP 按标准化代理协议只暴露已提交的语义更新，SDK JSON-RPC 则向下游敞开完整耐久事件流**。选错协议或按其中一套的假设去接另一套，会直接导致状态缺失或能力错配。本页专门把两条协议面对调用方的明确承诺逐条对齐。
>
> 源码核验入口：`packages/acp/acp/README.md`、`packages/sdk/server/README.md`、`packages/sdk/protocol/src/types.ts`、`packages/sdk/server/src/{server,user-questions}.ts`。

两个都是进程外驱动 Harness runtime 的协议入口，可以挂在不同的插件组合上。它们复用 `ctx.agents` 和 session 语义，但输出保证相反：一个只把 committed 事实重新表达成标准语义更新，一个推送完整耐久流。

组合差异（bundle 行、工具面、stdout 归属）见 [`../runtime-profiles/03-sdk.md`](../runtime-profiles/03-sdk.md)、[`07-sdk-preset.md`](../runtime-profiles/07-sdk-preset.md) 与 [`05-acp.md`](../runtime-profiles/05-acp.md)；本页只写对调用方的协议保证。

SDK 的客户端请求面（`HarnessSdkRequestMap`，`packages/sdk/protocol/src/types.ts`）是 `initialize` / `session/prompt` / `session/query` / `session/resume` / `session/wait` / `session/working-directory/get` 与 `session/working-directory/set` / `shutdown`；按握手能力开启的双向服务器请求包括 `approval/request`（`HarnessSdkClientRequestMap`）与 `user-question/ask`（`HarnessSdkHostRequestMap`）。ACP 的方法面与能力广告以 `packages/acp/acp/README.md` 为准。

## ACP：自动化适配器，不是 IDE

`dsh-acp` 在 stdio 上用 `createAcpAgentApp(...).onRequest(...).connect(stream)` 接线（`@agentclientprotocol/sdk`，版本见 `packages/acp/acp/package.json`；`packages/acp/acp/src/index.ts`，stdout/stdin 经 `ndJsonStream` 接线），驱动 `ctx.agents`。stdout 只给协议帧。它**不是** UI 集成，也不是 capability seam。

**保证：**

- `session/new`：新鲜 agent，绝对 `cwd`。非空 `additionalDirectories` 拒绝（`validateWorkspaceParams`，`packages/acp/acp/src/index.ts`）；`mcpServers` 非空则**接受并验证**（传入 `AcpSession.create`），配置错抛 `AcpMcpConfigError` → `invalidParams`，`initialize` 广告 `mcpCapabilities: { http: true }`。
- `session/list` / `session/resume` / `session/close` / `session/set_config_option`：均已实现并注册（`packages/acp/acp/src/index.ts`）。`initialize` 的 `sessionCapabilities` 只广告 `close` / `list` / `resume`；`set_config_option` 由 `session/new` / `session/resume` 返回的 `configOptions` 与注册表体现，不是独立能力位。`list` 是确定性 newest-first 分页（`sessionListPageSize` 可配），按物理目录身份过滤 `cwd`，排除活跃与 `origin === 'subagent'`（允许带 `parentSession` 的 fork 会话）；`resume` 校验同目录后才恢复持久 log，同样只排除 `origin === 'subagent'`；`set_config_option` 序列化更新广告的 `model` / `reasoning_effort`。
- `initialize`：仅当挂了 durable attachment store、且配置的精确 provider/model 声明了 image input 时（`supportsAcpImagePrompts`），才广告图像 prompt；音频和 embedded context 恒为 false。
- `session/prompt`：按线序保留文本与受支持的 inline 图像；resource link 变成 `[resource_link name=… uri=…]`。整批图像先校验、再按最新精确 route 复核，然后在 user 事件之前全部 commit。inline base64 准入后丢弃，日志里只留 attachment 引用。每会话一个 in-flight。等到准入、整个 agent idle、后代完成以及有序输出投递。正常静默 → `end_turn`，token-limit → `max_tokens`；ACP 取消 / dispose / 未被准入的 turnless slot → `cancelled`。
- `session/cancel`：先中止尚未进 inbox 的 admission，不取消无关 agent 工作；prompt 一旦进 inbox，才取消该 agent 并等到所拥有区间静默。没有 in-flight prompt 时取消自主工作。请求级取消走 ACP 的 `$/cancel_request`：`@agentclientprotocol/sdk` 把 prompt 请求的 signal abort，落到同一个取消路径（`packages/acp/acp/src/session.ts`）。
- `session/update`：只投递 committed 事实的语义更新，保序、每会话串行化——已提交 `assistant/message` 里每个非空文本或图像块一个 `agent_message_chunk`、每个非空 reasoning 块一个 `agent_thought_chunk`、已提交 `tool/call` / `tool/result` 一对 `tool_call` / `tool_call_update`、可用时一条 `usage_update`（`packages/acp/acp/src/updates.ts`），以及 model / reasoning_effort 的 `config_option_update`（`packages/acp/acp/src/session.ts`，由 `llm/adapters-updated` 触发）。**assistant** 图像投递前再读并校验完整性；缺失或损坏会使这次 prompt 失败，而不是发占位符。`tool/result` 里的图像转换失败只记 warn 并丢弃该条 `tool_call_update` 的附加内容，不影响所选 turn 的结算。
- `session/request_permission`：带 tool call id 的、桥拥有的审批，一次性 allow/reject。客户端可自动答。
- 拆连接与 Cordis dispose 共用一份 teardown：先拒新 `session/prompt`，取消并排空 admission / agent 活动 / 有序输出，只排空本连接拥有的可续后代，flush persistence，再并行 dispose。别的前端共用 Context 时，它们的森林还在。

**故意不保证：**

- 删除、fork、`session/load`（transcript replay）。`session/resume` 恢复持久 log 但不重放旧 update。
- 音频、embedded resources、非空 `additionalDirectories`。图像仅 PNG / JPEG / WebP / GIF，且依赖 attachment store 与声明了 image input 的精确 route。
- 把逐 token 的 provider delta、retry attempt 或 DSH 展示面（plan、title、todo、terminal、编辑器导航）打到线上。线上只有 committed 事实的语义投影；实时 delta 另有 process-local 的 `agent/assistant-stream` 帧不落盘，走别的入口观察。
- prompt 级的 turn 结局。操作区间从 prompt 进入 inbox 起到 idle 与输出投递都静默；`max-tokens` 映射为 `max_tokens`（`turnEndToStopReason`，`packages/acp/acp/src/codec.ts`），其余终止原因按同一映射转换；相关模型错误也在同一静默边界才拒 prompt。
- 编辑器导航、commands、modes、elicitation 等交互式 UI surfaces。

用它：父 harness 经 `dsh-subagent-acp` spawn；或任何只需要上述核心方法的 ACP 客户端。

## JSON-RPC SDK：耐久事实全推 + 可选双向控制

`dsh-sdk-jsonrpc-server`（`packages/sdk/server/src/index.ts`）：`inject: ['agents']`，工作目录服务按调用经 `ctx.get('workingDirectory')` 惰性读取（重载时不打断握手与会话）。按 `sessionId` get-or-create 一个 agent，当组合提供 `ctx.agentPresets`（如 `sdk-preset`）时自动按默认或日志记录挂载会话级预设。stdout 同样只给 JSON-RPC 帧。

**保证：**

- **`initialize` 就绪边界**：处理前先 `ctx.get('loader')?.await()` 等整棵当前树结算，路由校验后再等最多 `startupWaitMs`（例如 `mcpManager.whenSettled()`，等待配置中的 MCP server 完成首次连接尝试；超时后记 warn 并继续，晚到的 MCP 工具在后续请求加入）。`initialize.maxTokens` 成为该 SDK 创建的 agent 及其进程内后代的输出上限；`initialize.reasoningEffort` 经适配器校验后保存。
- **`session/prompt` 与 `session/query`**：`session/prompt` **立刻**返回 `{ messageId }`（inbox 准入 id），不等 idle；`initialize` 之前的请求被拒。`session/query`（`packages/sdk/protocol/src/types.ts`、`HarnessSdkJsonRpcServer.query`）统一分派文本与编码图：匹配官方内置斜杠命令（`/compact`、`/permission <preset>`、`/plan`、`/goal` 及其英文/中文别名）时执行命令并返回 `{ kind: 'command', execution }`，并在其带动的模型/goal 活动收束时发送 `session.query.completed`；普通文本则委托 `prompt()` 返回 `{ kind: 'prompt', messageId }`。两者均接受可选 IANA / UTC `timeZone`（非法显式值直接抛 `TypeError`；省略则按次采样进程时区）。
- **inline 图像准入（`SdkEncodedImageBlock`）**：`session/prompt` 与 `session/query` 均接受内联 base64 图像块（`{ type: 'image', data, mimeType: 'image/png' | 'image/jpeg' | 'image/webp' | 'image/gif', name? }`）。`durablePromptContent`（`packages/sdk/server/src/server.ts`）通过 `admitEncodedImages`（`@deepseek-ai/dsh-attachment`）校验解码并持久化进 `ctx.attachments`，再将图像块改写为 `{ type: 'image', attachment: ImageAttachmentRef }` 写入 user message（无 attachment store 时报错拒绝；`session/query` 还在路由前经 `queryContent` 与 `queryCommandImages` 校验结构并将随命令附带的编码图交给命令处理器）。出站 `session.event` 透传落盘后的事件（含 attachment 引用），不做像 ACP 那样出站重读转 base64。
- **协议级审批（`InitializeParams.approvalRequests`）**：客户端在 `initialize` 传入 `approvalRequests: true` 后，server 拦截所属 Agent 及其进程内受管后代（经 `ownsAgent` 调 `subagents.rootOf()` 判定，不认持久化 `parentSession`）的 `approval/request` waterfall，向客户端发起 `'approval/request'` RPC（参数 `ApprovalRequestParams`：`{ sessionId, toolName, callId?, reason? }`），只接受 `{ outcome: 'allowed-once' | 'rejected' | 'cancelled' }`（非法返回值、客户端错误或断链均 fail-closed 为 `unavailable`；未启用该开关或非自有 Agent 则经 `next()` 交回进程内 approval 链）。
- **协议级用户提问（`InitializeParams.capabilities.userQuestions`）**：客户端在 `initialize` 广告 `capabilities: { userQuestions: true }` 后，`SdkUserQuestionBridge`（`packages/sdk/server/src/user-questions.ts`）拦截该 server 拥有的 root Agent 的 `user-questions/request`，向客户端发起 `'user-question/ask'` RPC（`SdkUserQuestionRequest`：`{ requestId, sessionId, questions }`），严格校验每个 `question.id` 恰好返回一次答案或 `{ cancelled: true }`（转为 `ASK_CANCELLED`，dismissal 绝不视为批准）；工具取消或 server shutdown 时发 `'user-question.cancelled'` 通知并中止等待。未声明该能力或非自有 root Agent 时沿进程内 `user-questions` 链处理。
- **`session/resume` / `session/wait` / `session/working-directory/get|set`**：`session/resume` 恢复持久 Session 并修复被打断的最后一轮（可选 `permissionMode` 在执行前落盘权限预设，拒绝子代理与已打开会话，不重放历史事件）；`session/wait` 等该 agent 与其受管后代都静默，并将未闭合的 live `agent/error` 抛回调用方；`session/working-directory/get|set` 读写该 Session 的有效工作目录（`workspace-write` 边界随目录移动）。
- **耐久事实全推**：同一 Context 内每条 `session/event` 都转成 `session.event`，每条 `agent/status` 都转成 `session.status`；`session/created` 的子 Session 发 `subagent.started`，`subagent/end` 只在 `local` 为 true 时发 `subagent.finished`（`HarnessSdkJsonRpcServer`）。订阅不按「是否由 SDK 创建」过滤。
- **`shutdown`**：刷新响应，排空受管后代与挂起命令/提问/审批，dispose 根 ctx，exit 0。

**故意不保证：**

- 把某条 `session/prompt` 对应到某条 `assistant/message` 或 `turn/end`。独立请求可以在同一 session 上继续排队。自动化区间由客户端自己定义和观察。
- 线上的 per-session close 或 prompt-cancel。SDK 创建的 agent 活到进程关机（或受外部 HMR 卸载影响）。
- 检查兄弟插件有没有 stdout logger——配错就会污染通道。
- 任意提供方的自动 mount：已登记的 adapter 能复用；唯一 fallback 是在 `provider === 'deepseek-official'` 未注册时按需挂载 `DeepSeekAuth`（`@deepseek-ai/dsh-deepseek-auth`）与 `dsh-llm-deepseek-api-key`（`HarnessSdkJsonRpcServer.initialize`），不是无 `apply` 的传输库 `dsh-llm-deepseek`。

子 agent 完成通知只在生命周期快照的 `local` 为 true 时转发。提供方名字、child id、耐久 lineage **不**构成 locality。

Python SDK（`python/sdk`）是同一 stdio JSON-RPC wire 的第二个官方客户端：它镜像 `packages/sdk/protocol` 的消息结构而不 import TypeScript 包，并由 `python/sdk-runtime` 打包同版本的 `dsh` CLI、以 `--profile sdk` 启动（也支持选择 `sdk-preset` 或 `sdk-minimal`）。本页只讲 server 侧的投影，客户端形态见 [`python/sdk/README.md`](../../python/sdk/README.md)。

SDK 是无过滤透传层，线上词汇表由 session 格式决定（写者版本与事件词表的家：[`../session-and-loop/04-session-format-generations-and-migrations.md`](../session-and-loop/04-session-format-generations-and-migrations.md)）；本页只记它由 SDK 透传。

## 对照

| | ACP | JSON-RPC SDK |
|--|-----|----------------|
| 协议 | 标准 Agent Client Protocol | 自定义 JSON-RPC（`dsh-sdk-protocol`） |
| prompt / query 返回 | 等到 idle，带 `stopReason` | `session/prompt` 立刻返回 `messageId`；`session/query` 分派原生命令或 prompt |
| 线上可见 | committed 事实的语义更新：文本 / 图像 / reasoning 块、通用 tool 生命周期、usage、配置更新 | Context 内每条 log 事件与 agent 状态 |
| 会话创建 | `session/new` 始终创建新 agent | 按 `sessionId` get-or-create |
| resume / fork | `session/resume`；无 fork | `session/resume`（持久恢复，支持可选 `permissionMode`，不重放历史）；无 fork |
| 取消 | `session/cancel` 对准该 agent；`$/cancel_request` 取消该 prompt 请求 | 无 per-prompt cancel |
| 审批 | `approval/request` 转成 `session/request_permission`，一次性 allow/reject | `initialize.approvalRequests: true` 开启协议级 `'approval/request'` RPC（自有 Agent 及进程内受管后代，返回 `'allowed-once' \| 'rejected' \| 'cancelled'`，失败 fail-closed）；未开启时沿进程内 approval 链处理 |
| 用户提问 | 不支持 elicitation / 交互问答 | `initialize.capabilities.userQuestions: true` 开启 `'user-question/ask'` RPC 与 `'user-question.cancelled'` 通知（仅自有 root Agent，校验答案或 `{ cancelled: true }`） |
| 图像 | 批量准入、按最新 route 复核、提交后丢弃 inline base64；assistant 图投递前重读校验 | 入站校验并经 `admitEncodedImages` 将 inline base64（PNG / JPEG / WebP / GIF）准入 attachment store 转为引用；出站随 `session.event` 透传引用，不做重读转内联 |
| 典型消费者 | 另一个产品里的 subagent / 标准 ACP 客户端 | 进程外 TS / Python SDK / 脚本 |

两者都驱动 `ctx.agents`，都不在入口里实现 loop。差别是投影：ACP 只把 committed 事实重新表达成标准 ACP 语义更新，raw delta、retry attempt 与 DSH 展示面留在 session log，但在广告了图像能力时投递已提交的光栅图；SDK 把完整耐久 log 当产品，并通过显式握手能力开关向宿主开放审批与用户提问的双向协议桥。
