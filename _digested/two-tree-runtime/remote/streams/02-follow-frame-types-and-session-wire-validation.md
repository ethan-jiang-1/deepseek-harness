# 三类帧与 wire 校验

> **为什么单独有这一页**：在浏览器端添加一种新的 `session` 事件或顶层信封字段时，客户端并不是宽容放行，而是会在接收边界直接拒收抛错。原因在于 `follow` 通道只下发**三类规定帧**，并且客户端横着一道严格 fail-closed 的逐字段白名单 `assertSessionWireEvent`——任何未显式放行的顶层字段都会立即抛出 `has unexpected field …` 错误（从不静默裁切或规范化字段）。本页拆开这三类帧与 wire 校验，让你明确在扩展会话事件时客户端入口还差哪一步同步。
>
> 核验入口：[`packages/api/session-controller/`](../../../../packages/api/session-controller/README.md)、[`packages/api/remotes/src/remote-events.ts`](../../../../packages/api/remotes/src/remote-events.ts)（Host 事件转发白名单）。

## 三类帧

客户端 `follow` 读到的帧有三类，`packages/api/session-controller/src/types.ts` 的 `SessionFollowFrame` 是它们的并集：

| 帧 | 来源 | 说明 |
|----|------|------|
| 开窗快照 | durable log | 含可选 `assistantStream` 基线（`SessionAssistantStreamBaseline`） |
| durable event | durable log | 逐条 session 事件，gap-free |
| `assistant-stream` | 进程内 | 仅当 `SessionFollowRequest` 请求位 `assistantStream: true` 时追加；不是 log 的第二个副本 |

客户端在 `packages/api/session-controller/src/client/transport.ts` 的 `SessionEventStream.follow()` 中显式 opt-in `assistantStream: true`。host 侧累积器是 `packages/api/session-controller/src/assistant-stream.ts`：「Process-local assistant state retained for reconnecting Web followers」。每次接受的 revision 物化一份不可变重连基线（同文件的 `EMPTY_BASELINE` 与 `snapshot()`），客户端在 `packages/api/session-controller/src/client/sessions/session.ts` 以 `replace(entries, assistantStream)` 合并。它承担的是「重连时把正在流式输出的 assistant attempt 接回来」，不是把 raw chunk 补进 durable log。

客户端对 wire 事件另有一层严格的逐字段白名单校验：`assertSessionWireEvent()`（`packages/api/session-controller/src/client/session-wire-event.ts`）先遍历事件顶层键，只放行 `type/seq/time/data/ignorable/surfaceOp/sourceEventSeqs`（遇到任何未知顶层键立即抛出 `has unexpected field …`），再跑 `validateSurfaceMetadata` 与 `validateSessionEventData`，**不**静默裁切、重写或规范化 wire 字段，也不在这里做范围或来源存在性检查（那需要 durable log，属 Host）。三个调用点都在 `packages/api/session-controller/src/client/transport.ts`：`SessionEventStream.follow()` 的开窗快照、同方法的实时 live 事件帧，以及 `SessionEventStream.readPage()` 的历史分页。
