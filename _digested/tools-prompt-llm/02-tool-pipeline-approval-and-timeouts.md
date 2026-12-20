# 工具管道、审批与 timeout

> **为什么单独有这一页**：一个工具写好 `execute` 注册进 `ctx.tools` 只是起点；真正上线时，权限拦截、人机审批、强制超时、以及对话中途动态加载工具都要同时插到一次调用的生命周期里。如果这些政策各自去包一层工具函数，或者审批把权限硬编码进工具源码，整套工具面立刻无法组合。本页讲清 DSH 如何用**三条固定顺序的 waterfall 钩子**、步级工具快照 `ToolStep` 与独立的 `approval`/`timeout` 插件把调用治理统一起来，并说明运行中新增工具时如何安全通知模型。
>
> 源码核验入口：`packages/core/tools/src/{events,step,contracts}.ts`、`packages/core/tool-registry-native/src/index.ts`、`packages/core/tool-registry-ptc/src/{ptc,runtime-types}.ts`、`packages/core/session-store/src/tool-history.ts`、`packages/guard/timeout-policy/`、`packages/interaction/user-approval/`、`packages/core/agent-loop/src/agent.ts` 的 `step()` / `buildRequest()`。

本篇分工：调用治理与中途工具面更新看本页；流式 chunk 如何沉淀为 settlement 归 [`05`](./05-streaming-chunks-and-attempt-settlement.md)，图像与文件如何进消息归 [`06`](./06-file-and-image-content-projection.md)。

## `tools/*` 调用管道、步级锁定与根注册表

```text
ToolStep.capture(ctx.tools, agent)   → 锁定本步声明的精确 ToolDefinition 集合
tool/call（log）
  tools/pre-execute     → PreToolDecision：allow | deny | ask
  tools/execute         → 真正 dispatch；timeout 包在这
  tools/post-execute    → 包装 / 替换结果
tool/result（log，surface）
```

三条都是 waterfall：调用 `next()` 委托内层；拥有政策结果的监听器可以直接返回决定、dispatch 结果或 post-decision。只做观察或包装的监听器必须委托。scope 过滤：agent-scoped 监听器只收到该 agent 的调用。

**步级锁定与嵌套父调用**：

- **`ToolStep`**（`packages/core/tools/src/step.ts`）：loop 在每步 prompt assembly 前调用 `ToolStep.capture(ctx.tools, agent)` 捕获当前根注册表向该 agent 声明的精确 `ToolDefinition` 集合（PTC 根同时锁定本步声明的程序绑定）。该步及其重试、工具批次和嵌套程序调用只执行 `toolStep.declares(definition)` 匹配的确切定义；模型流式响应期间的新增或替换顺延到下一步生效，若某已声明工具在 dispatch 前被移除或收回，未开始的调用以 `UNKNOWN_TOOL` 失败。
- **`ToolCallParent`**（`packages/core/tools/src/contracts.ts`）：`ToolExecutionInput.parent` 的类型为 `{ readonly token: ToolExecutionToken; readonly host: ToolHostTarget | undefined }`。PTC 根注册表为嵌套程序调用写入 `parent`：一方面通过不透明 `token` 关联外层程序执行而不暴露外层可变状态，另一方面让嵌套调用继承外层已解析的 `host` 目标（`undefined` 表示本地宿主）；同时它的存在区分了程序内调用与模型直调——`ctx.tools.execute()` 只跑模型直调，直调若命中仅在程序内提供的工具会在策略管道之前以 `UNKNOWN_TOOL` 失败。
- **`tool-registry-native` 的 `allow` 白名单**（`packages/core/tool-registry-native/src/index.ts`）：原生根注册表插件接受可选配置 `Config.allow?: string[] | undefined`。省略时开放全部可见工具，传空数组时屏蔽全部工具，传名称列表时只在 `get` / `getAll` 暴露白名单内的工具（例如 Chat preset `packages/bundle/web-app/presets/chat.patch.yml` 配置 `allow: [web_search, web_fetch]`，并由生成器同步镜像至 `packages/bundle/sdk-preset/presets/chat.patch.yml`）。

`pre-execute` 默认 inner 是 allow。`ask` 没有审批支持 → 否决。异步门必须看 `exec.signal`；注册表在它们结算后复核取消，但**不丢弃**它们的 promise。

审批本身是另一条 seam：`ctx.approval` + waterfall `approval/request`。审计事件 `approval/asked` / `approval/decided` / `approval/policy` 都是 **log-only**，不进 `deriveMessages`。模型从 runtime-context 快照和 tool result 得知结果，不从审批事件本身。缺 answerer fail-closed。

hooks（Claude Code / Codex 桥）把外部 permission 决策映射成 `pre-execute` 的 allow/deny/ask。人点的 slash command 走 `ctx.commands`，不进这条管道。

## 会话中途的工具面更新

工具注册表从 `{search}` 切换到 `{fetch}` 时，loop 先保存完整 header schema 与名称增删记录，再由目标路由投影 `tools` 和 `messages`。图中固定同一份完整声明历史比较三种输出；`startsSeries` 另由 loop 决定。

![工具注册变更、耐久记录与三种路由投影](./figures/tool-update-route-projection.svg)

`dsh-llm` 定义路由能力 `ToolUpdate = 'in-history' | 'addition-only'`，由 `LlmResolvedModelInfo` 声明（`packages/llm/llm/src/types.ts`）。每次模型请求的 `request/header` 基准确定后，只要工具列表相对基准有增删，loop 就在**所有路由**上无条件把增删写成一条 `developer/message`：source 为 `{ kind: 'tool-registry' }`，content 为 `tool-addition` / `tool-removal` 块，仅有新增时附带 `headerSeq`（`packages/core/agent-loop/src/agent.ts` 的 `buildRequest()`）。历史新增 schema 来自 `headerSeq` 指向的耐久 header，`Session.toolHistory()` 通过 `packages/core/session-store/src/tool-history.ts` 的 `toolHistoryStateDefinition`（`advanceToolHistory` / `snapshotToolHistory`）从已提交 header 与 developer 记录折叠这些定义。

共享 dispatch 调用 `projectToolUpdates`，同时投影工具声明与历史消息（`packages/llm/llm/src/content.ts`、`packages/llm/llm/src/index.ts`）：

- `in-history` 保留本声明序列的历史 schema，后续新增工具带 `deferLoading: true`，历史消息保留有效的 addition/removal。
- `addition-only` 只保留当前活跃工具的声明，新增定义仍可 deferred；历史消息过滤 removal 块。当前声明会移除失活工具。
- 未声明模式的 route 收到完整当前工具表、去掉 `deferLoading`，并过滤 developer 消息。

投影需要完整声明历史：缺少 `toolHistory`，或辅助请求前缀遗漏所需更新消息时，回退为当前工具声明并过滤 developer 消息。

DeepSeek wire 侧把保留的 developer 块序列化成 system-role 的 `tool_addition` / `tool_removal` tool 引用，`defer_loading` 声明按 schema 字段透传（`packages/llm/llm-deepseek/src/serialize.ts`）。内置唯一声明者 `deepseek-flash` 用 `addition-only`（`models.ts`，catalog Schemastery 校验在 `config.ts`）。tool 模式可被官方 listing 的 `api_capabilities.anthropic_messages.tool_update` 覆盖：`in-history` / `addition-only` 照收，省略保留内建，其他值按 `leading-only` 移除（`listed-catalog.ts`）。`llm-pi-ai` 侧则由 `conversationUpdates()`（`packages/llm/llm-pi-ai/src/models.ts`）在模型同时声明 `compat.supportsMidConvoSystemMessages` 与对应协议工具变更标志时推导 `toolUpdate`（`anthropic-messages` 的 `supportsMidConvoToolChanges` 得 `'in-history'`，`openai-completions` 的 `supportsMidConvoToolAdditions` 或 Responses 系列的 `supportsAdditionalTools` / `supportsToolSearch` 得 `'addition-only'`）。新声明序列（`startsSeries`）由 `agent/pre-step` 的 `PreStepDecision.startsRequestSeries`（`packages/core/agent/src/runtime-types.ts`）与 surface `contentGeneration` 变化决定（`packages/core/agent-loop/src/agent.ts` 的 `step()` / `buildRequest()`）；工具列表变化在 `buildRequest()` 中通过 `request/header`（`reason: 'change'`）与 `developer/message` 独立记录。

## timeout 挂在 `tools/execute`

`dsh-tool-call-timeout-policy`：读 `ctx.tools.get(name, agent)?.timeoutMs`。未声明则 `next()`。有则 `deadline(exec.signal, timeoutMs)`。超时返回模型可见的失败结果，不是抛给 loop 当基础设施错误。同一条 `tools/execute` 上还有 `dsh-session-checkpoint-policy`：先 flush 再进 tool body。`tools/post-execute` 上 `spill-policy` 处理超大文本。

`timeoutMs` 在 `defineTool` 时声明，必须是正有限数。这是 **tool 调用**预算。shell 的 foreground `timeoutMs` 是 **进程**预算。一次 bash 可能两边都有。

`tools/execute` 包装只许改 `exec.signal`，调用身份不可变。注册表在 body 前重新融合原来的 caller signal，替换不能摘掉取消。包装器仍须恢复自己的 signal 并达到 quiescence。

`tools/post-execute`：抛错的 tool 也作为 error 进入这条链。caller 取消在结算后只替换「已接受的成功结果」。

还有 `tools/ptc-dispatch-log`（`packages/core/tool-registry-ptc/src/runtime-types.ts`）：只改 `run_code` 子调度写入 log 的副本（spill 预览），程序已经拿到完整值，模型也看不见这段。事件名 `tool/ptc-dispatch-start` / `tool/ptc-dispatch`（`packages/core/tool-registry-ptc/src/ptc.ts`），sub-call id 为 `<parent>:ptc:<n>`，子调度产生的图像通过 `exec.deferContext` 转为 `{ kind: 'ptc-mode' }` 的 user message（细节归 [`06`](./06-file-and-image-content-projection.md)）。

**工具卡的 preparing 阶段**：`assistant/live-chunk` 的 `tool-call-delta` 帧在 `tool/call` 落 log 之前就把工具卡的 phase 置为 `preparing`（`packages/client/ui-chat/src/client/conversation-nodes/tool.ts`），Web 过程活动行同样显示准备态（同目录 `process-activity.ts`）；card 拿到的是「工具开始准备」的过程信号，不是执行结果。

## 关联机制的归属

- **流式 settlement 与实时帧**：一次模型 attempt 只提交一条内嵌 `stream` 的 settlement（`assistant/message` 或 log-only `assistant/attempt`），实时展示走 process-local 的 `agent/assistant-stream` 帧，见 [`05-streaming-chunks-and-attempt-settlement.md`](./05-streaming-chunks-and-attempt-settlement.md)；ACP / SDK 的对外流投影见 [`../surfaces-entrypoints/02-acp-and-jsonrpc-protocol-guarantees.md`](../surfaces-entrypoints/02-acp-and-jsonrpc-protocol-guarantees.md)。
- **内容块投影**：文件块与图像块由发送边界统一处理（文件转 handle 文本、图像按模态与预算投影），见 [`06-file-and-image-content-projection.md`](./06-file-and-image-content-projection.md)。
