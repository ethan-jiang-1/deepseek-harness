# ACP 与 JSON-RPC 各自保证什么

> **为什么单独有这一页**：当外部程序（IDE、编辑器插件或 TypeScript/Python SDK）要通过标准输入/输出从进程外驱动 DSH 时，仓库同时提供 ACP 与 JSON-RPC 两套 stdio 协议入口。两者看似都在传 session 请求和流式更新，但面向的调用者与承诺相反：**ACP 按标准化代理协议只暴露已提交的语义更新，SDK JSON-RPC 则向下游敞开完整耐久事件流**。选错协议或按其中一套的假设去接另一套，会直接导致状态缺失或能力错配。本页专门把两条协议面对调用方的明确承诺逐条对齐。
>
> 源码核验入口：`packages/acp/acp/README.md`、`packages/sdk/server/README.md`。

两个都是进程外驱动 Harness runtime 的协议入口，可以挂在不同的插件组合上。它们复用 `ctx.agents` 和 session 语义，但输出保证相反：一个只把 committed 事实重新表达成标准语义更新，一个推送完整耐久流。

组合差异（bundle 行、工具面、stdout 归属）见 [`../runtime-profiles/03-sdk.md`](../runtime-profiles/03-sdk.md) 与 [`05-acp.md`](../runtime-profiles/05-acp.md)；本页只写对调用方的协议保证。

SDK 的请求面是 `initialize` / `session/prompt` / `session/resume` / `session/wait` / `session/working-directory` get 与 set / `shutdown`；ACP 的方法面与能力广告以 `packages/acp/acp/README.md` 为准。

## ACP：自动化适配器，不是 IDE

`dsh-acp` 在 stdio 上用 `createAcpAgentApp(...).onRequest(...).connect(stream)` 接线（`@agentclientprotocol/sdk`，版本见 `packages/acp/acp/package.json`；`packages/acp/acp/src/index.ts`，stdout/stdin 经 `ndJsonStream` 接线），驱动 `ctx.agents`。stdout 只给协议帧。它**不是** UI 集成，也不是 capability seam。

**保证：**

- `session/new`：新鲜 agent，绝对 `cwd`。非空 `additionalDirectories` 拒绝（`packages/acp/acp/src/index.ts:509-518`）；`mcpServers` 非空则**接受并验证**（`:209` 传入 `AcpSession.create`），配置错抛 `AcpMcpConfigError` → invalidParams（`:218`），`initialize` 广告 `mcpCapabilities: { http: true }`（`:187`，capabilities 块 `:183-192`）。
- `session/list` / `session/resume` / `session/close` / `session/set_config_option`：均已实现并注册（`packages/acp/acp/src/index.ts:384-388`）。`initialize` 的 `sessionCapabilities` 只广告 `close` / `list` / `resume`（`:189`）；`set_config_option` 由 `session/new` / `session/resume` 返回的 configOptions 与 `:388` 的注册体现，不是独立能力位。list 是确定性 newest-first 分页（`sessionListPageSize` 可配），按物理目录身份过滤 `cwd`，排除活跃与 `origin === 'subagent'`（允许带 `parentSession` 的 fork 会话，`:307-313`）；resume 校验同目录后才恢复持久 log，同样只排除 `origin === 'subagent'`（`:251`）；set_config_option 序列化更新广告的 `model` / `reasoning_effort`。
- `initialize`：仅当挂了 durable attachment store、且配置的精确 provider/model 声明了 image input 时，才广告图像 prompt；音频和 embedded context 恒为 false。
- `session/prompt`：按线序保留文本与受支持的 inline 图像；resource link 变成 `[resource_link name=… uri=…]`。整批图像先校验、再按最新精确 route 复核，然后在 user 事件之前全部 commit。inline base64 准入后丢弃，日志里只留 attachment 引用。每会话一个 in-flight。等到准入、整个 agent idle、以及有序输出投递。正常静默 → `end_turn`，token-limit → `max_tokens`；ACP 取消 / dispose / 未被准入的 turnless slot → `cancelled`。
- `session/cancel`：先中止尚未进 inbox 的 admission，不取消无关 agent 工作；prompt 一旦进 inbox，才取消该 agent 并等到所拥有区间静默。没有 in-flight prompt 时取消自主工作。请求级取消走 ACP 的 `$/cancel_request`：`@agentclientprotocol/sdk` 把 prompt 请求的 signal abort，落到同一个 `cancelPrompt`（`packages/acp/acp/src/session.ts:246-249`，README 的 `session/cancel` / `$/cancel_request` 行）。
- `session/update`：只投递 committed 事实的语义更新，保序、每会话串行化——已提交 `assistant/message` 里每个非空文本或图像块一个 `agent_message_chunk`、每个非空 reasoning 块一个 `agent_thought_chunk`、已提交 `tool/call` / `tool/result` 一对 `tool_call` / `tool_call_update`、可用时一条 `usage_update`（`packages/acp/acp/src/updates.ts:36`、`:54`、`:80`、`:98`），以及 model / reasoning_effort 的 `config_option_update`（`packages/acp/acp/src/session.ts:197`，由 `llm/adapters-updated` 触发，`index.ts:151-153`）。**assistant** 图像投递前再读并校验完整性；缺失或损坏会使这次 prompt 失败，而不是发占位符。tool/result 里的图像转换失败只记 warn 并丢弃该条 `tool_call_update` 的附加内容，不影响所选 turn 的结算（`session.ts:349-359`）。
- `session/request_permission`：带 tool call id 的、桥拥有的审批，一次性 allow/reject。客户端可自动答。
- 拆连接与 Cordis dispose 共用一份 teardown：先拒新 session/prompt，取消并排空 admission / agent 活动 / 有序输出，只排空本连接拥有的可续后代，flush persistence，再并行 dispose。别的前端共用 Context 时，它们的森林还在。

**故意不保证：**

- 删除、fork、`session/load`（transcript replay）。`session/resume` 恢复持久 log 但不重放旧 update。
- 音频、embedded resources、非空 `additionalDirectories`。图像仅 PNG / JPEG / WebP / GIF，且依赖 attachment store 与声明了 image input 的精确 route。
- 把逐 token 的 provider delta、retry attempt 或 DSH 展示面（plan、title、todo、terminal、编辑器导航）打到线上。线上只有 committed 事实的语义投影；实时 delta 另有 process-local 的 `agent/assistant-stream` 帧不落盘，走别的入口观察。
- prompt 级的 turn 结局。操作区间从 prompt 进入 inbox 起到 idle 与输出投递都静默；`max-tokens` 映射为 `max_tokens`（`packages/acp/acp/src/codec.ts:18-19`），其余终止原因按 `turnEndToStopReason` 映射；相关模型错误也在同一静默边界才拒 prompt。
- 编辑器导航、commands、modes、elicitation 等交互式 UI surfaces。

用它：父 harness 经 `dsh-subagent-acp` spawn；或任何只需要上述核心方法的 ACP 客户端。

## JSON-RPC SDK：耐久事实全推

`dsh-sdk-jsonrpc-server`：`inject: ['agents', 'workingDirectory']`。按 `sessionId` get-or-create 一个 agent。stdout 同样只给 JSON-RPC 帧。

**保证：**

- `session/prompt` **立刻**返回 `{ messageId }`（inbox 准入 id），不等 idle；`initialize` 之前的 prompt 被拒（`packages/sdk/server/src/server.ts:263`）。`session/query`（`packages/sdk/protocol/src/types.ts:99-114,213`、实现 `server.ts:289-332`）统一分派文本：匹配 slash command 时执行命令并返回 `{ kind: 'command', execution }`，并在其带动的模型/goal 活动收束时发送 `session.query.completed`（`types.ts:199-204`）；普通文本则委托 `prompt()` 返回 `{ kind: 'prompt', messageId }`。
- `initialize` 是就绪边界：处理前先 `ctx.get('loader')?.await()` 等整棵当前树结算，避免异步 sibling Loader 条目（如 MCP 工具发现）未完成时宣称 ready。
- `session/resume` 恢复一个持久 Session 并修复被打断的最后一轮，不重放旧事件；`session/wait` 等该 agent 与其受管后代都静默；`session/working-directory/get|set` 读写该 Session 的工作目录（`packages/sdk/protocol/src/types.ts:214-217`，实现 `server.ts:341-357`、`:366-383`、`:419-432`）。
- 同一 Context 内每条 `session/event` 都转成 `session.event`，每条 `agent/status` 都转成 `session.status`；`session/created` 的子 Session 发 `subagent.started`，`subagent/end` 只在 `local` 为 true 时发 `subagent.finished`（`packages/sdk/server/src/server.ts:164-207`）。订阅不按「是否由 SDK 创建」过滤。
- `initialize.maxTokens` 可变成该 SDK 创建的 agent 及其进程内后代的输出上限。
- `shutdown`：刷新响应，dispose 根 ctx，exit 0。

**故意不保证：**

- 把某条 prompt 对应到某条 `assistant/message` 或 `turn/end`。独立请求可以在同一 session 上继续排队。自动化区间由客户端自己定义和观察。
- 线上的 per-session close 或 prompt-cancel。SDK 创建的 agent 活到进程关机。
- 检查兄弟插件有没有 stdout logger——配错就会污染通道。
- 任意提供方的自动 mount：已登记的 adapter 能复用；唯一 fallback 是 `dsh-llm-deepseek-api-key`（`packages/sdk/server/src/server.ts:25`、`:233-236`），不是无 `apply` 的传输库 `dsh-llm-deepseek`。

子 agent 完成通知只在生命周期快照的 `local` 为 true 时转发。提供方名字、child id、耐久 lineage **不**构成 locality。

Python SDK（`python/sdk`）是同一 stdio JSON-RPC wire 的第二个官方客户端：它镜像 `packages/sdk/protocol` 的消息 shapes 而不 import TypeScript 包，并由 `python/sdk-runtime` 打包同版本的 `dsh` CLI、以 `--profile sdk` 启动。本页只讲 server 侧的投影，客户端形态见 [`python/sdk/README.md`](../../python/sdk/README.md)。

SDK 是无过滤透传层，线上词汇表由 session 格式决定（写者版本与事件词表的家：[`../session-and-loop/04-session-format-generations-and-migrations.md`](../session-and-loop/04-session-format-generations-and-migrations.md)）；本页只记它由 SDK 透传。

## 对照

| | ACP | JSON-RPC SDK |
|--|-----|----------------|
| 协议 | 标准 Agent Client Protocol | 自定义 JSON-RPC（`dsh-sdk-protocol`） |
| prompt 返回 | 等到 idle，带 `stopReason` | 立刻 `messageId` |
| 线上可见 | committed 事实的语义更新：文本 / 图像 / reasoning 块、通用 tool 生命周期、usage、配置更新 | Context 内每条 log 事件与 agent 状态 |
| 会话创建 | `session/new` 始终创建新 agent | 按 `sessionId` get-or-create |
| resume / fork | `session/resume`；无 fork | `session/resume`（持久恢复，不重放历史）；无 fork |
| 取消 | `session/cancel` 对准该 agent；`$/cancel_request` 取消该 prompt 请求 | 无 per-prompt cancel |
| 审批 | `approval/request` 转成 `session/request_permission`，一次性 allow/reject | 无协议级审批方法；审批仍由进程内 approval 插件处理 |
| 图像 | 批量准入、按最新 route 复核、提交后丢弃 inline base64；assistant 图投递前重读校验 | 按普通内容块 / attachment 引用随 session 事件透传，无准入与重读 |
| 典型消费者 | 另一个产品里的 subagent | 进程外 SDK / 脚本 |

两者都驱动 `ctx.agents`，都不在入口里实现 loop。差别是投影：ACP 只把 committed 事实重新表达成标准 ACP 语义更新，raw delta、retry attempt 与 DSH 展示面留在 session log，但在广告了图像能力时投递已提交的光栅图；SDK 把 log 当产品。
