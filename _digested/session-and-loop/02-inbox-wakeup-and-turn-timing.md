# Inbox、唤醒与 turn 时序

> **为什么单独有这一页**：表面上看，给 agent 发消息无非是「塞进队列等下一轮跑」；但在真实运行里，用户输入、后台子代理回传、`inject` 注入和 `RuntimeContext` 快照可能在任意时刻到达——如果把「唤醒下一轮」「插话当前轮」「静默注入材料」混成一条内存队列，或把 `pre-step` 拒绝与崩溃中止写混，就会丢消息、错 turn 边界，甚至把内存队列漏掉的输入带不进 fork/resume。本页单独拆解**默认驱动从入队认领到单次流式结算的完整时序**，帮你在写 hook、发 steer/inject 或追查“为什么这条消息没进本步/进了下一步”时有一张精确的状态钟。
>
> 源码核验入口：`packages/core/agent-loop/src/inbox.ts`（`Inbox` 契约由 `dsh-agent` 的 `runtime-types.ts` 导出）、`packages/core/agent/src/types.ts`（`InboxTarget` 与 `inbox` projection 键）、`packages/core/agent-loop/src/agent.ts` 的 `ReactLoopAgent`、`packages/core/agent-loop/src/runtime-context.ts` 的 `RuntimeContextProjection`、`packages/core/system-prompt/src/{index,admission,projection}.ts`、`packages/core/tools/src/step.ts` 的 `ToolStep`、`packages/core/agent-loop/src/assistant-stream.ts`；测试用 `dsh-agent-loop-testkit` 的结构化 stub。

![两个队列，三种入口](./figures/inbox-wake.svg)

## 两个队列，三种入口

`InboxTarget` 只有两个：`'next-turn'` 与 `'next-step'`。**队列是持久事实**——它是标准 `inbox` projection 对整份日志的折叠状态，不是内存里的临时列表；入队只是 append 一条 `agent/inbox/spliced` 事件，出队（claim）append `agent/inbox/claimed`。三件由此而来的事：

- **pre-splice 的 `session/event` 视图不存在**：要拿被删消息请监听 `agent/inbox/claimed` / `discarded`，不要依赖同步观察者里的旧列表。
- **种子（fork 继承前缀）里的 splice 会进子会话队列**：fork 出的 child inbox 含继承项，父项与自有项按序共存（`packages/core/agent-loop/tests/inbox.spec.ts` 的 "projects inherited inbox events in a forked session" 断言）。
- `claim(target, turn)`（**认领**：把消息从持久队列取出、准备进本次请求）：抽空 `next-step`；若 `target === 'next-turn'` 再取 `next-turn` 的头一条，逐条发 `agent/inbox/claimed`。loop 的 step 边界操作，不是插件扩展点。

`ReactLoopAgent.send(message, target, wakeup)` 三个公开入口：

| 方法 | target | wakeup | 典型用途 |
|------|--------|--------|----------|
| `followup` | `next-turn` | true | 人的下一条，开新 turn |
| `steer` | `next-step` | true | 本 turn 内插话，下一步带走 |
| `inject` | `next-step` | false | 文件变更、AGENTS.md、skill……等下一次获准请求 |

唤醒输入不能加入已经 abort 的活动：若 `wakeup &&` 当前非 idle 且 abort 已触发，target 改成 `next-turn`。这个分类在插入**之前**拍板，以免 splice 观察者里的可重入 cancel 把它改类。

idle 时 wakeup **一定**开 turn 边界，即使消息随后被清掉。只有 latch 住的重放会在队列不再持有 wake 时被抑制。维护中或已 abort 的驱动把 `wakeRequested` latch 住，收敛后再 `wakeDriver`。`runMaintenance` 期间 `status` 仍是 `idle`。`disposed` 原因不 latch，teardown 不等模型 turn。

runtime context **不是** `inject`。`RuntimeContextProjection.project()` 造一条 `UserMessage`（source 写 `kind: 'runtime-context'` 并携带 `form: 'snapshot', sections`，包裹在 `<system-reminder>` 中，`packages/core/agent-loop/src/runtime-context.ts` 的 `RuntimeContextProjection`），只在文本相对上次保留快照有变化时给出候选。它与 pre-step 的 enter 批次解耦：pre-step 下游只求值候选（`ReactLoopAgent.preStep()`），真正落盘由 `ReactLoopAgent.step()` 在每次 attempt 的 dispatch 前完成（`packages/core/agent-loop/src/agent.ts`）。`inject` 是插件往 `next-step` 塞材料、不唤醒；两者都会在获准后变成 `user/message`，入队路径不同。

`cancel({ keepInbox })`：默认 `inbox.clear()`（先 next-step 再 next-turn）。`keepInbox` 只 abort 活动，不记 canceled splice。

## 折叠细节与同队特例

`inbox` 投影的状态细胞由 `ctx.sessionData` 的 State Map 持有：`SessionStateRegistry.buildCell()`（`packages/core/session-data/src/state.ts`）折的是 `view.snapshotEvents()` 的整段内存日志，不是 `ownEvents()`——后者只是给普通消费者提供「本条会话自有后缀」的视图。live 通知（`agent/inbox/inserted` / `discarded`）在 `Session.append()` 返回、`sessionData` 状态细胞已更新之后发出；客户端视图帧再经 `ctx.sessionProjections` 的视图遍按批次水位发布（见 [`01-session-event-map.md`](./01-session-event-map.md)）。

迟到的问题回答也走同一条队列：timed `ask_user_question` 在前台等待超时先结算 `pending`（问题保持可答），用户随后的提交由 `dsh-user-questions` 的 answer RPC 构造一条 `user-question-reply` 消息 `steer` 进 `next-step`，claim 与获准后落 `user/message` 的路径和其它输入完全相同。

## `turn()` 里实际发生的事

1. `session.append('turn/start', { turn })` —— 在 claim 和 pre-step **之前**。所以拒绝也有打开的 turn。
2. `preStep()`（`packages/core/agent-loop/src/agent.ts`）：
   - 先 `inbox.claim(target, position.turn)`（消息已从 inbox 耐久删掉并派发 `agent/inbox/claimed`）；
   - 通过 `this.model.current()` 捕获本步不可变的 `modelSelection`（缺失 provider/model 时抛错）；
   - 调用 `ToolStep.capture(this.loopCtx.tools, this)`（`packages/core/tools/src/step.ts`）快照本步向模型声明的工具条目——本步的直接调用与 PTC 程序调用只能执行这些精确声明的条目，请求期间新增或替换的工具留待下一步生效，已声明但被撤回的工具对未开始调用报 `UNKNOWN_TOOL`；
   - 调用 `systemPrompt.assemble({ ...assembleContextFor(this, signal), modelSelection, toolStep })`；
   - 最后跑 `waterfall('agent/pre-step')`。runtime context 快照只在下游的 default 分支求值，inner 默认 `{ kind: 'enter', messages: claimed + context? }`；真正写进日志推迟到 `step()` 的 attempt。
3. `reject` → `turnEnds = { kind: 'blocked' }`，没有 step，也**没有** `user/message`。claimed 的条目不会回到 inbox。
4. 首次 step 且 `messages.length === 0`（唤醒消息被拿掉，或 enter 被改写成空）→ `completed`，仍无 step。
5. 否则先 append `step/start`，再进 `step()`；获准的消息不在 step 边界落盘，而是在 `step()` 的**首次 attempt 内**逐条 append `user/message`（`surfaceOp: 'append'`）并按序落位 runtime context 快照（`ReactLoopAgent.step()`）。
6. 工具还欠一次请求，或 `next-step` 又有货 → 下一 step 的 target 是 `next-step`。
7. 有结束原因且 `next-step` 为空时，`serial('agent/turn-stopping')`（没有 `next()`）；监听器可 `agent.steer()`，驱动随后重读 inbox，有新工作就继续下一 step。
8. 若在 `step/start` 之前发生取消或错误，`catch` 块在 `turn/end` 结算前调用 `inbox.returnClaims()` 把未被 `clear()` 丢弃的已认领消息归还到 `next-turn` 队头（会话崩溃恢复时则由 `initializeAgent()` 在 `session/created` 之后调用 `inbox.restoreInterrupted()` 归还中断 turn 遗留的未开步认领）。
9. `finally` 里 `turn/end`。loop **不等** turn 边界上的 flush；checkpoint 策略另挂。

`turn/end` 的 `interrupted` 只用于补写崩溃孤儿 turn，由 `interruptedTurnClosers()`（`packages/core/session/src/repair.ts`）统一生成：写侧由 `PersistedSessionDataService.openWrite()`（`packages/session/session-data-persisted/src/index.ts`，在 `agent-loop` resume 调用 `ctx.sessionData.open(id, { mode: 'write' })` 时触发）追加落盘；只读视图侧由 `PersistedSessionDataService.openRead()` 与 `readColdSessionLog()`（`packages/session-query/session-query/src/cold-read.ts`）在内存中合成、不写回存储。loop 在正常路径从不发这个标记。别和 `assistant/message.interrupted` 混：那是 loop 在取消时主动写的前缀定稿（见 `step()` 一节），不是 `turn/end` 的字段。v1→v2 迁移会在有界 legacy 重启模式下补写一条 interrupted 的 `turn/end`（[`2026-08-31-released-session-format-migrations`](../../.agents/notes/implemented/architecture/2026-08-31-released-session-format-migrations.md)），那是历史修复，不是 loop 行为。

## `step()` 与历史

一次 attempt 先经 `prepareRequest()` 解析配置并绑定适配器，再提交 `system/message` 与 `user/message`，最后调用 `buildRequest()` 写入 `request/header`（工具声明相对上一 header 有增删时追加 `developer/message`）、更新 `request/context` 并用 `session.deriveMessages()` 与 `session.toolHistory()` 构造冻结请求。`prepareRequest()` 中的 `'agent/request'` waterfall（`packages/core/agent/src/runtime-types.ts`、`ReactLoopAgent.prepareRequest()`）已标注 `@deprecated`（保留给存量监听器，不得新增；且禁止修改 `preStep` 已锁定的 `provider`、`model` 或 `reasoningEffort`，篡改直接抛错——模型与推理强度选择应使用 `agent.model.select()`，输出上限使用 `AgentOptions.maxTokens`）。

请求构造完成后，一次 attempt 的流是：

```text
llm.stream / preparedCall.stream（整个 for-await 包在 try/catch）
  每个 chunk → live.push(chunk)：进内存 accumulator / assembler + process-local 帧，不落盘
  signal.aborted 且 assembler 有已送达前缀 → live.settle + append assistant/message
    （interrupted: true，带内嵌 stream；未派发的 tool-call 不在），再 rethrow
  无可见前缀的取消 / 失败 / 流错误 → append log-only assistant/attempt（带内嵌 stream）
  assembler.finish
  error/aborted → waterfall agent/request-error；retry 则同一 step 再来，不新开 step
  否则 createAssistantMessage → assistant/message
    （surfaceOp append，带内嵌 stream；无 sourceEventSeqs）
  max-tokens → 该 step 结束，turn 上 sticky
  无 tool-call → completed
  有 → tools.execute({ ..., toolStep: decision.toolStep })；可往 next-step splice 上下文
```

每次 attempt 在 `live.push` 之前先通过 `systemPrompt.refreshContext()` + `RuntimeContextProjection.project()` 刷新 runtime context，再通过 `assembly.systemUpdates(!firstAttempt)` 提交所需的 `system/message` 写入，然后才发请求（`ReactLoopAgent.step()`）。attempt 内内存累积与 process-local 帧见 `packages/core/agent-loop/src/assistant-stream.ts` 的 `AssistantStreamAttempt`；结算点见 `packages/core/agent-loop/src/agent.ts` 的 `ReactLoopAgent.step()`。

请求头：`request/header` 在 dispatch 前写入，只承载 config、adapterDefaults 与 tools。活会话通过 `Session.requestHeader()`（读 `ctx.sessionData` 的 `requestHeader` 状态）重建当前配置与工具；离线场景对日志前缀里最后一条 `request/header` 的 payload 应用 `canonicalHeader()` 即可重建。system prompt 从当前有效的 `system/message` 节点取。`request/context` 只在路由、容量或 `systemPromptUpdate` 能力变时写，不参与 header 相等。

## `system/message` 与请求上下文

system prompt 承载在 surface 事件 `system/message { turn, step, message }`（`packages/core/session/src/types.ts` 的 `SessionEventMap['system/message']`）中。每个会话的首次提交会保留受保护的 surface 节点 0（即使当前没有非空指令也会写入空节点占位）；`request/header` 不含 `system`，`headerEquals()` 只比 config、adapterDefaults 与 tools（`packages/core/session-store/src/request-header.ts`）。

system prompt 的准入与重建由 `@deepseek-ai/dsh-system-prompt` 负责（`packages/core/agent-loop/src/runtime-context.ts` 只保留 `RuntimeContextProjection`）：

- **状态投影**：`sectionAdmissionsDefinition`（`packages/core/system-prompt/src/projection.ts`）注册为 host-only 投影 `systemSections`（`stateVersion: 4`），从日志折叠当前已提交的各节内容（`sections`）、是否处于整段替换模式（`complete`）以及是否需要重建（`needsRebuild`，在遇到 `compaction/summary` 或无 `source.sections` 的历史 `system/message` 时置为 `true`）。
- **增量准入与重建**：`SystemPrompt.systemUpdates()`（`packages/core/system-prompt/src/index.ts`）调用 `assembleSystemAdmission()`（`packages/core/system-prompt/src/admission.ts`）比对本次捕获的节与已提交状态：
  - **append 路径**：首次提交若为空则写空头节点 0；后续按节增量追加新增、内容变化（附替换提示）或已释放注册的退役通知（`retired`），不依赖 route 是否具备 `in-history` 能力；进出 `complete` 整段替换模式时追加带 `source.reset: true` 的整段替换消息。
  - **rebuild 路径**：当 `state.needsRebuild` 为 `true` 时，先将系统头之后每个非空 `system/message` 节点单点替换为空节点，最后将重建后的完整指令写回（或追加为）系统头节点 0 并带上 `source.reset: true`；同 step 内的 retry 仅在 `needsRebuild` 时写重建，否则不重复写入。

`request/context.systemPromptUpdate`（`packages/core/session/src/types.ts` 的 `RequestContext` 与 `packages/llm/llm/src/types.ts` 的 `SystemPromptUpdate`）记录 route 能力（`'in-history'` 表示该 route 按原生会话中段 `system` 消息保留后续增量补充或显式取代通告，而不是合并进顶层 `system` 字段），仅供适配器决定 wire 序列化形态，不控制 `system/message` 的准入分支（见 [`../tools-prompt-llm/04-in-history-system-prompt-updates.md`](../tools-prompt-llm/04-in-history-system-prompt-updates.md)）。

`turn()` 第一步先从 `next-turn` claim 一条排队消息并同步抽空 `next-step`（inject 的材料若此前已入 `next-step`，会和该条 `followup` 在**同一 step** 进入模型）；后续 step 只 claim `next-step`。
