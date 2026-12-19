# system prompt 作为 surface 节点

> **为什么单独有这一页**：多数 harness 把 system prompt 当成每个请求的隐式前缀参数或 header 字段，不进对话历史。但在 DSH 里，随着会话中途技能切换、模式切换或配置更新，system prompt 自己也在演化；如果不把生效的 system prompt 与其逐段变更写进事件日志，回放历史请求或审计「当时模型究竟看到了哪一版系统提示」时就会丢失证据。本页说明 system prompt 为什么被提升为一等 surface 事件（node 0 的 `system/message` 及后续按 section 归属的增量节点），以及它怎样和 `request/header` 分工，做到**既完整可重建，又不破坏旧对话历史**。
>
> 源码核验入口：`packages/core/session/src/types.ts` 的事件定义、`packages/core/session-store/src/{request-header,surface}.ts`、`packages/core/system-prompt/src/{index,admission,projection}.ts`、`packages/core/agent-loop/src/agent.ts` 的 `step()` / `buildRequest()`。

本篇说明渲染后的 system prompt 如何作为一等 surface 会话事件 `system/message` 存进日志（初始占住 surface node 0、后续以按 section 归属的增量节点追加，并仅在 compaction 后重建 head），以及对应的准入投影与前缀稳定性。

## 事件形状

`system/message` 的载荷镜像 `tool/result`，是 `{ turn, step, message }`（`packages/core/session/src/types.ts`）。`message` 是 `SystemMessage`（`role: 'system'`），每个 section 正文及其替换/退役通告各占一条已 trim 的 `TextBlock`，分隔符交由各 LLM adapter 决定。

`message.source` 是 `SystemPromptMessageSource`（`packages/llm/llm/src/message.ts`）：

- `kind: 'system-prompt'`
- `sections?: readonly SystemPromptSectionState[]`：每条记录携带稳定注册名 `name`、可选通告块索引 `noticeIndex`，以及判别状态 `state: 'active'`（含 `order` 与指向 `message.content` 的 `contentIndex`，即使文本为空也有索引）或 `state: 'retired'`（无 `contentIndex`）。缺少 `sections` 的整段消息（例如历史版本、迁移或导入数据，以及直接调用 `createSystemMessage(text)` 的占位消息）会被投影视为需要全量重建。
- `reset?: true`：标记该条消息全量取代先前已准入的 section 状态（用于 `complete` 模式切换或 compaction 后的 head 重建）；省略则作为增量 delta 合并。
- `complete?: true`：标记该条消息是自此向后的独占完整系统提示词。

surface 事件类型共五种：`system/message`、`developer/message`（动态工具更新的载体，见 [`02-tool-pipeline-approval-and-timeouts.md`](./02-tool-pipeline-approval-and-timeouts.md)）、`user/message`、`assistant/message`、`tool/result`（`packages/core/session/src/types.ts` 的 `SurfaceEventType` 闭集）。

空 `content` 表示「无 system prompt」。节点保留 surface 位置，`deriveEventMessage` 把它投影为 `null`，不产生 wire 消息（`packages/core/session/src/surface.ts` 的 `deriveEventMessage` 空 content 分支）；同一分支也让「只带 usage 的 max-tokens assistant message」不注入空 assistant turn。

提交时序：loop 在 `turn()` 中先跑 `preStep()`（捕获 `modelSelection` 与 `ToolStep`、调用 `systemPrompt.assemble()`、跑 `agent/pre-step`），获准后落 `step/start` 并进入 `step()`；在 `step()` 每次尝试里先跑 `prepareRequest()`（`agent/request` → `prepareCall()`）并刷新 runtime context——此阶段取消既不提交 system 也不提交 user；随后调用 `assembly.systemUpdates(!firstAttempt)` 依次追加 `system/message`，再提交本步接受的 `user/message`（`packages/core/agent-loop/src/agent.ts`），所以**日志顺序 = wire 顺序**。`buildRequest()` 不传顶层 `system` 字段，请求 = `header.config` + `session.deriveMessages()`（system 在最前）+ `header.tools`。「loop 构造的请求不带独立 `system`」由 `buildRequest()` 自身保证。

## `EpochHeader` 没有 `system` 字段

`canonicalHeader` 只规范化 `config` / `adapterDefaults` / `tools`（`packages/core/session-store/src/request-header.ts`），`headerEquals` 也只逐字段比这三样。任何试图读取 `header.system` 的消费者在**编译期就失败**，且 `validateSessionEventData`（`packages/core/session/src/surface.ts`）也在运行期拒绝携带 `header.system` 的事件。

`RequestHeaderReason` 是 `'initial' | 'resume' | 'change' | 'series'`（`packages/core/session/src/types.ts`）；`change` 只意味着 **config 或 tools** 变了——prompt 变化不写 `change`，它走自己的 `system/message` 节点。

wire 请求层面，各 adapter 按目标模型能力把 surface 里的多条 `system/message` 映射成不同线格式：

- **DeepSeek**（`packages/llm/llm-deepseek/src/serialize.ts` 的 `serialize()`）：路由声明 `systemPromptUpdate: 'in-history'` 时，位于历史消息之后的 `system` 节点缓存到 `systemUpdates` 并在紧邻的 `user` / `tool_result` 轮次之后作为原生 `{ role: 'system' }` 消息发出；未声明时，所有 `system` 节点合并进顶层 `system` 字段（`historySystem`）。
- **pi-ai**（`packages/llm/llm-pi-ai/src/context.ts` 的 `splitSystemPrompt()` 与 `appendSharedHistory()`）：开头的连续 `system` 节点（及一次性 `GenerateOptions.system`）拼入 pi-ai 的 `systemPrompt` 槽；历史中的后续非空 `system` 节点在 `supportsMidConvoSystemMessages` 为真时作为原生 `{ role: 'system' }` 消息保留在原位，否则转为包裹在 `<system-reminder>` 里的 `user` 消息。
- **`GenerateOptions.system`**（`packages/llm/llm/src/types.ts`）仅用于一次性直调，例如 title provider（`packages/session/session-title-llm/src/index.ts`）。

## 按 section 归属的准入：`SystemPrompt.systemUpdates()` 与 `systemSections` 投影

系统提示词的准入决策完全由 `SystemPrompt` 服务拥有（`packages/core/system-prompt/src/index.ts`），底层依赖两块协作组件：

- **Host 投影 `systemSections`**（`packages/core/system-prompt/src/projection.ts` 的 `sectionAdmissionsDefinition`，`stateVersion: 4`）：从 Session 日志折叠出当前已提交的有效 `sections`、是否处于 `complete` 模式，以及 `needsRebuild` 标志。**只有 `compaction/summary` 事件，或缺少 `source.sections` 的历史/导入 `system/message` 会把 `needsRebuild` 设为 `true`**；只有带 `reset: true` 的 `system/message` 才会把它清回 `false`。
- **纯规划器 `assembleSystemAdmission()`**（`packages/core/system-prompt/src/admission.ts`）：把本次 `assemble()` 捕获并插值/trim 后的 `RenderedSection[]` 与 `systemSections` 已提交状态做对比，产出 `{ kind: 'append', messages }` 或 `{ kind: 'rebuild', message }`。

**Session 侧准入完全不看 adapter 的 `systemPromptUpdate` 能力**，`SystemPrompt.systemUpdates(session, sections, retry)` 只有三条路径：

1. **普通增量追加（`kind: 'append'`）**：若 `session.surface.nodes` 为空且本次没有任何非空更新，仍追加一条空的 `system/message`（`content: []`, `sections: []`）占住 node 0。此后每次有 section 的正文或 `order` 改变，或已提交 section 的全部可见注册均已卸载（触发退役），只为变动项拼装一条按 section 归属的增量 `system/message`（正文更新默认附带替换通告或 `section.replacement`，全空正文附带撤回通告，退役附带 `section.retirement` 或默认退役通告；首次新增或仅改 `order` 不附通告），以 `surfaceOp: 'append'` 追加到日志尾，**绝不碰 head**。
2. **`complete: true` 切换（进入、变更或退出）**：同样走 `kind: 'append'`，由 `replaceSystemPrompt()` 产出一条带 `reset: true`（进入/维持 complete 时附 `complete: true`）与前瞻性 supersession 文本的 `system/message`；退出 complete 时把当前全部普通活跃 section 重新写入，早期 `system/message` 保留原位不动。
3. **Compaction 后的 head 重建（`kind: 'rebuild'`）**：当 `state.needsRebuild === true` 时，在下一次获准的模型尝试（包括同一 step 内的 `retry = true`；普通无重建需求的 retry 直接返回空数组）读取 `session.surface.systemNodes`：先把 head 之后每一个非空后继 system 节点逐个用空 `system/message` 原地替换（`surfaceOp: { op: 'replace', startSeq: seq, endSeq: seq }`），**最后**用 `rebuildSystemPrompt()` 产出的无通告、带 `reset: true` 的完整 `system/message` 替换 node 0（若尚无 head 则 `append`）。最后才写 head 保证中途取消或失败时 `needsRebuild` 依然保持 `true`，跨进程重启后仍能完成收敛；闲置 compaction 则在下次模型尝试前保持旧展示不变。

## node 0 保护

`assertSystemHeadRewrite`（`packages/core/session-store/src/surface.ts`）规定：替换范围覆盖 surface node 0、而 node 0 是 `system/message` 时，除非替换者本身也是恰好覆盖该节点的 `system/message`，否则拒绝。

后面的 system node 没有这层保护，compaction 可以遮蔽它们。`compaction-basic` 的 `selectCompactableRange` 锚在第一个非 system 节点（`packages/compaction/compaction-basic/src/region.ts`，`systemHead` 判定后跳过 node 0），所以 node 0 永不被 compaction 遮蔽，摘要输入仍以有效 head 开头。

## 「稳定前缀」怎样成立

**Session 侧永远增量追加（仅 compaction 后重建 head），Adapter 侧按路由能力决定 wire 表示；两者共同决定请求前缀是否稳定。**

- **Session 侧不变式**：路由切换、进程 resume、显式 `startsRequestSeries` 和工具 schema 变更都**不会**归拢或重写 node 0。普通增量 `system/message` 的 `append` 不改动 `session.surface.contentGeneration`，因此不会单独触发新的 `request/header`。`buildRequest()`（`packages/core/agent-loop/src/agent.ts`）中的 `startsSeries` 严格为 `startsRequestSeries || this.requestSurfaceGeneration !== surfaceGeneration`（仅在显式请求序列起点、compaction 替换、head 重建或 image-offload 等推进 `contentGeneration` 的事件后为真）。
- **Wire 侧保前缀与例外**：KV cache 命中最终取决于发到提供方的 wire 字节前缀。采用原生 in-history `system` 消息或 pi-ai `<system-reminder>` 转换的路由能完整保留先前消息前缀；只有把所有历史 `system` 节点合并进顶层 `system` 字段的 adapter 才会改写前缀（详述见 [`04-in-history-system-prompt-updates.md`](./04-in-history-system-prompt-updates.md)）。

`complete: true` 的 section 在 assembly 中同样先跑完 waterfall（好让 tools / contexts / variables 被解析），然后恢复成唯一 prompt section；多于一个有效 complete 时 assembly 抛错（`packages/core/system-prompt/src/index.ts` 的 `PromptSection` 与 `assemble()`）。顺序与前缀细节见 [`01-prompt-section-order-and-prefix-stability.md`](./01-prompt-section-order-and-prefix-stability.md)。
