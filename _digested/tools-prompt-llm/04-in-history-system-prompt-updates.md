# in-history 系统提示词更新与 Wire 表示

> **为什么单独有这一页**：会中一旦改了某个系统指令（例如切换模式、加载插件说明或更新 persona），最粗暴的做法是回到消息列表第 0 条原地覆盖——但原地改写 node 0 会直接打穿整个对话的前缀缓存，让此前几万 token 的历史全部重算。DSH 把这件事**彻底拆成两层**：Session 日志侧**永远**按 section 归属增量追加（仅在 compaction 后统一重建 head），不受目标模型能力左右；而 `SystemPromptUpdate = 'in-history'` 能力声明只在 **LLM Adapter 的 Wire 序列化层**起作用，决定后续 `system` 节点是原生透传、转成 `<system-reminder>`，还是合并回顶层 `system` 字段。本页把这两层的边界、路由声明面与记账规则讲清楚。
>
> 源码核验入口：`packages/core/system-prompt/src/{index,admission,projection}.ts`、`packages/llm/llm/src/{types,index}.ts`、`packages/llm/llm-deepseek/src/{models,config,listed-catalog,serialize}.ts`、`packages/llm/llm-pi-ai/src/{models,context,adapter}.ts`、`packages/llm/token-meter/src/breakdown-projection.ts`。

本篇写清两层分工：Session 侧由 `SystemPrompt.systemUpdates()` 无条件输出按 section 归属的增量更新（只在 compaction 后重建 head），Adapter 侧再依据绑定路由的 `systemPromptUpdate` 能力选择 wire 编码。

![Session 侧增量准入与 Adapter 侧三种 Wire 表示](./figures/in-history-vs-replace.svg)

核心判据：**Session 侧不再按模型能力决定是否重写 node 0**；`systemPromptUpdate = 'in-history'` 只回答一个问题——「目标路由能否在对话历史任意位置原生接收 `system` 角色消息？」

## 能力面

`dsh-llm` 定义能力 `SystemPromptUpdate = 'in-history'`（`packages/llm/llm/src/types.ts`），作为**可选兄弟字段**挂在 `LlmResolvedModelInfo` 与 `PreparedLlmCall` 上（`packages/llm/llm/src/index.ts` 的 `PreparedLlmCall` 与 `normalizeModelInfo`）。`normalizeModelInfo` 拒绝任何其他取值，抛 `LlmError` code `INVALID_MODEL_INFO`。

两套官方 adapter 的声明方式：

- **`llm-deepseek`**：内置 catalog 中唯一声明者是 `deepseek-flash`（`packages/llm/llm-deepseek/src/models.ts` 的 `DEFAULT_MODELS`；该模型同时声明了兄弟能力 `toolUpdate: 'addition-only'`，见 [`02-tool-pipeline-approval-and-timeouts.md`](./02-tool-pipeline-approval-and-timeouts.md)）。catalog 使用 Schemastery（`@deepseek-ai/schemastery`）的 `z.const('in-history')` 校验（`packages/llm/llm-deepseek/src/config.ts` 的 `catalogModelFields`）。部署可通过 `cordis.yml` 的 `models` 列表覆盖；跟随官方 listing 的 route 用 listing 的 `api_capabilities.anthropic_messages.system_prompt_update` 覆盖内建模式：省略或 `null` 保留内建值，`in-history` 采用 listing，其他值按 `leading-only` 移除内建模式（`packages/llm/llm-deepseek/src/listed-catalog.ts` 的 `listed()`）。
- **`llm-pi-ai`**：`conversationUpdates(model)`（`packages/llm/llm-pi-ai/src/models.ts`）读取已安装目录或路由 `compat` 配置上的 `supportsMidConvoSystemMessages` 标志（`packages/llm/llm-pi-ai/src/catalog.ts` 的 `PiAiCompatProfile`）。该标志为 `true` 时，adapter 向 `LlmResolvedModelInfo` 声明 `systemPromptUpdate: 'in-history'`（并按协议标志同时推导 `toolUpdate`）；缺省或为 `false` 时不声明。

## 两层决策规则

关于这套机制如何从早期「按路由能力门控的整段替换」演进为当前「按 section 归属的增量准入 + 仅 compaction 重建」的架构背景，见历史归档记录 `.agents/notes/archived/feature/2026-09-02-in-history-system-prompt-replacement.md`（历史）。当前运行时的决策严格分两层执行：

### 第一层：Session 侧准入（`assembleSystemAdmission()` + `SystemPrompt.systemUpdates()`）

与绑定路由是否声明 `systemPromptUpdate` 完全无关，所有路由在 Session 日志中记录完全一致的 `system/message` 轨迹：

| Session 投影状态与变更类型 | `SystemPrompt.systemUpdates()` 的日志动作 |
|---|---|
| 首次提交（surface 为空） | 追加初始 `system/message` 占住 node 0；即便全部 section 为空也写空 head（`content: []`, `sections: []`） |
| 普通 section 新增、文本/顺序变更或退役 | 仅对变动项 `append` 一条按 `source.sections` 归属的增量 `system/message`（文本更新/清空/退役附通告块；新增或仅改 `order` 不附通告），**不碰 head** |
| `complete: true` 进入、变更或退出 | `append` 一条带 `reset: true`（进入/维持 complete 时附 `complete: true`）与前瞻性 supersession 文本的 `system/message`；早期消息保留原位 |
| `state.needsRebuild === true`（`compaction/summary` 后，或旧版/导入无 `source.sections` 的 `system/message`） | 扫描 `session.surface.systemNodes`，先把 head 之后每个非空后继节点替换为空 `system/message`，**最后**用无通告、带 `reset: true` 的完整 `system/message` 替换 node 0（retry 也会执行） |
| 路由切换、resume、显式 `startsRequestSeries`、工具 schema 变更 | **不触发** head 重建；已有 system 节点保持原位 |

`agent.ts` 的 `buildRequest()` 中，`startsSeries` 严格由 `startsRequestSeries || this.requestSurfaceGeneration !== surfaceGeneration` 决定（`packages/core/agent-loop/src/agent.ts`）；工具 schema 增删在 `buildRequest()` 中单独追加 `developer/message`（`tool-addition` / `tool-removal`），不引起 system head 归拢。

### 第二层：Adapter 侧 Wire 序列化（按绑定 `preparedCall` / 模型能力分路）

| Adapter 与模型能力 | 后续 `system/message` 在 Wire 上的表示 | 对前缀 KV Cache 的影响 |
|---|---|---|
| `llm-deepseek` 声明 `systemPromptUpdate: 'in-history'` | `serialize()` 把历史中的后续 `system` 节点排在紧邻的 `user` / `tool_result` 轮次之后，以原生 `{ role: 'system' }` 发出 | 保留先前消息前缀 |
| `llm-deepseek` 未声明 `in-history` | `serialize()` 把所有历史 `system` 节点拼接到顶层 `system` 字段（`historySystem`） | 顶层 `system` 改写，前缀缓存失效 |
| `llm-pi-ai` 启用 `compat.supportsMidConvoSystemMessages` | `toPiContext()` 按历史原位发送原生 `{ role: 'system', content, timestamp: 0 }` 消息 | 保留先前消息前缀 |
| `llm-pi-ai` 未启用 `supportsMidConvoSystemMessages` | `toPiContext()` 把每条非空后续 `system` 节点转为包裹在 `<system-reminder>` 中的 `user` 消息（转义闭合标签） | 保留先前消息前缀，但用户角色不获得原生 system 权限 |

## 落 log 与记账

- **`request/context`**：`RequestContext.systemPromptUpdate` 与 `provider` / `model` / `contextWindow` 并列落 log，任一字段相对上一次快照变化时由 `buildRequest()` 追加一条 `request/context`（`packages/core/agent-loop/src/agent.ts`）。实际线格式始终由当前绑定的 `preparedCall` 决定，而不回读上一条 `request/context`。
- **Token 记账**：`dsh-token-meter` 的 `contextBreakdownProjectionDefinition`（`packages/llm/token-meter/src/breakdown-projection.ts`，`stateVersion: 7`）把 surface 上**每一条存活的 `system/message` 节点**（包括 node 0 与所有尚未被 compaction 遮蔽或重建清空的增量 `system/message`）合计入 `contextBreakdown.systemTokens`，其余存活节点计入 `messageTokens`；空节点按 0 token 计。
- **`complete: true` 的 persona**：`packages/preset/persona/src/index.ts` 的 `apply()` 将 `complete: config.complete ?? false` 挂在 `PERSONA_PREFIX_SECTION` 上；`SystemPrompt.assemble()` 跑完 waterfall 后仅保留该 complete section，因此 `PERSONA_SUFFIX_SECTION` 与其他所有 section 均被抑制。

## 限制与验证

**模型契约本身仍需实测验证**，元数据声明不能替代真实端点行为。验证路径是真实 API e2e `packages/llm/llm-deepseek/tests/adapter.e2e.ts`：`it.skipIf(!IN_HISTORY_MODEL).each([false, true])` 用 `DEEPSEEK_IN_HISTORY_MODEL` 指定的模型对声明与未声明两种能力状态各跑一轮对话——验证初始指令、历史内追加更新与清空后的响应行为且不改写历史；变量未设时跳过。

多 vendor 中转代理若重写或重排 `system` 消息，会静默破坏指令顺序或前缀复用；不具备原生 mid-convo `system` 支持的 pi-ai 路由退化为 `<system-reminder>` 用户消息，也不具备原生 system 角色优先级。
