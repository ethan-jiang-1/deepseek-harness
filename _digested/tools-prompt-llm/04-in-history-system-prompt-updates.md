# in-history 提示词替换

> **为什么单独有这一页**：会中一旦改了 system prompt（例如切换模式或加载指令），最直接的做法是回到消息列表第 0 条原地覆盖——但原地改写 message 0 会直接打穿整个对话的前缀缓存，导致此前几万 token 的历史全部重算。不同 LLM route 对「历史消息里再出现一条 system 消息」能力不同：有的能直接认最后一条，有的只能读开头第 0 条。如果上层不区分模型能力直接硬追或硬改，就会出现行为错乱或白丢缓存。本页把这条**按 `systemPromptUpdate` 能力分路**的逻辑讲清楚，让你知道什么时候会改重写头、什么时候只追加尾巴。
>
> 源码核验入口：`packages/llm/llm/src/types.ts`、`packages/llm/llm/src/index.ts` 的 `normalizeModelInfo`、`packages/llm/llm-deepseek/src/models.ts` 的 catalog、`packages/core/agent-loop/src/runtime-context.ts:99-114`。

本篇写一条**按模型能力分路**的替换语义：同一次 prompt 变化，不 capable 的 route 要重写 message 0，capable 的 route 可以把新 prompt 追加在已缓存历史之后。

![同一次 prompt 变化，两条不同的替换语义](./figures/in-history-vs-replace.svg)

判据只有一条：**这条 route 把「任意位置的最后一条 system 消息」当作生效 prompt 吗？** 是 → `in-history`；否 → `replace`（重写 message 0）。

## 能力面

`dsh-llm` 定义能力 `SystemPromptUpdate = 'in-history'`（`packages/llm/llm/src/types.ts:440`），作为**可选兄弟字段**挂在 `LlmResolvedModelInfo`（`:454`，字段 `:462`）与 `PreparedLlmCall` 上（`packages/llm/llm/src/index.ts:184`，字段 `:194`，归一化在 `:793` 起的 `normalizeModelInfo`）。`normalizeModelInfo` 拒绝任何其他取值，抛 `LlmError` code `INVALID_MODEL_INFO`（`:825`-`:829`）。

**唯一内置声明者是 `deepseek-flash`**（`packages/llm/llm-deepseek/src/models.ts`；该模型同时声明了兄弟能力 `toolUpdate: 'addition-only'`，见 [`02-tool-pipeline-approval-and-timeouts.md`](./02-tool-pipeline-approval-and-timeouts.md)）。catalog 使用 Schemastery（`@deepseek-ai/schemastery`）的 `z.const('in-history')` 校验（`packages/llm/llm-deepseek/src/config.ts`，per-model 复核同文件）。**所有 `llm-pi-ai` route 都不声明**（`packages/llm/llm-pi-ai/src/` 全目录无 `systemPromptUpdate`），因此手工配置的 pi-ai route 一律保持「重写 message 0」的 replace 行为。部署可以用 `cordis.yml` 的 `models` 列表替换 catalog，从而显式声明该能力（`packages/llm/llm-deepseek/src/config.ts:81`、`:183`-`:186`）。跟随官方 listing 的 route 用 listing 的 `api_capabilities.anthropic_messages.system_prompt_update` 覆盖内建模式：省略或 `null` 保留内建值，`in-history` 采用 listing，其他值按 `leading-only` 移除内建模式（`packages/llm/llm-deepseek/src/listed-catalog.ts:59`-`:73`）。「唯一内置声明者」因此只约束内建 catalog；运行期实际声明集合还取决于当前 listing。

## 语义

该模型把对话**任意位置**的 `system` 消息读作完整有效 system prompt，最新一条覆盖前面的。所以变更后的 prompt 可以追加在已缓存历史**之后**，不必重写前缀——这正是 in-history 模式保住 KV 缓存的机械原因。

工具 schema 仍是缓存前缀的一部分，换工具集仍会失效。provider/model 换本身也不是 series start（见下）。

## decision rule

`SystemPromptProjection.project()` 的四条决策（与 note `.agents/notes/implemented/feature/2026-09-02-in-history-system-prompt-replacement.md` 的表、以及源码 `packages/core/agent-loop/src/runtime-context.ts:99-114` 对齐）：

| route 能力 | 前缀状态 | 操作 |
|---|---|---|
| 无 | 非空 rendering，任意前缀状态 | 为每个非空的后继 system node 记一次空替换，然后按需重写第一个 system node |
| `in-history` | 当前 request series 继续 | 在本步 `user/message` 之前 append 新 `system/message`；append 本身不需要 `request/header` |
| `in-history` | 新 series 开始 | 先给非空后继节点记空替换，再按需重写第一个节点；有效文本相同且无节点被清空时不发 node 操作，series 由 header 侧独立决定 |
| 任意 | rendering 为空 | 先给非空后继节点记空替换，再按需清空 head；没有任何 prompt 版本留在 derived messages |

`startsSeries` 为 true 的三种情况：`agent/pre-step` 决定声明 `startsRequestSeries`；surface `contentGeneration` 相对于上次请求动了（`packages/core/agent-loop/src/agent.ts:462,678-679`）；可见 tool schema 集变了——这条只在 route 未声明 `toolUpdate` 模式时成立（`packages/core/agent-loop/src/agent.ts:463`），声明了模式的 route 由历史更新机制接管工具面变化。**provider/model 换本身不是 series start**：目标 route capable 时变化走 append，而 route 换本来就已错过缓存，不必再归一化。

空渲染会清掉**所有**活动 system node，不只是最新的，否则更早的 prompt 会「复活」。dormant 的空尾节点既不提供有效文本，也不需要重复替换；空 head 且无活动后继节点就表示「无 prompt」。

## 落 log 与记账

`RequestContext.systemPromptUpdate` 作为 `request/context` 字段落 log，与 provider/model/contextWindow 并列，任一不同就写快照（`packages/core/agent-loop/src/agent.ts:728`）。

`dsh-token-meter` 把 surface 顺序上**最后一个非空** surviving system node 计入 `contextBreakdown.systemTokens`，其余（包括被取代的 prompt）计入 `messageTokens`；空 dormant 节点忽略（`packages/llm/token-meter/src/breakdown-projection.ts:118`-`:125`）。

`complete: true` 的 persona 只用渲染后的 prefix、忽略 suffix：`packages/preset/persona/src/index.ts:63-68` 把 `complete` 挂在 prefix section 上，assembly 之后只保留这一段，suffix section 因此被抑制。

## 限制与验证

**模型契约本身是「按供给记录」的**，不是源码分析能验证的：note 写明「The model contract is recorded as supplied」。验证路径是真实 API e2e `packages/llm/llm-deepseek/tests/adapter.e2e.ts`：`it.skipIf(!IN_HISTORY_MODEL).each([false, true])` 用 `DEEPSEEK_IN_HISTORY_MODEL` 指定的模型对**声明与未声明**两种能力状态各跑一轮三段对话——改写 prompt、追加为后继 system 消息、空 prompt 清空——断言回复内容按各自身份切换且历史不可变；缓存收益由模型契约侧记录，不在源码断言；变量未设时跳过。

多 vendor 中转下，route 无法声明该能力；代理若重写或重排 system 消息，会**静默**破坏替换语义。
