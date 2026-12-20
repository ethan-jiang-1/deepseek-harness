# 一条会话事件穿过两棵树

> **为什么单独有这一页**：双树架构把所有职责拆进了几十个独立页面（Host、wire 帧、transport、Session、Definition、slot）。如果分开读每个模块，脑子里很难串起「服务端追加一条日志，到底靠哪几跳才真的变成屏幕上一行字、中途哪一跳掉了会静默没画面」。本页充当整组双树章节的**端到端走线索引**：拿着一条具体的 `assistant/message` 从头走到尾，先让你看见 7 个必经节点和 6 个最容易悄无声息丢消息的断层，后面再去对应子页深挖机械细节。
>
> 核验入口：[`packages/api/session-controller/src/web/controller.ts`](../../packages/api/session-controller/src/web/controller.ts) 与 [`history/listener.ts`](../../packages/api/session-controller/src/history/listener.ts)（follow 订阅与历史缓冲）、[`packages/api/session-controller/src/types.ts`](../../packages/api/session-controller/src/types.ts)（`SessionFollowFrame`）、[`packages/api/session-controller/src/client/session-wire-event.ts`](../../packages/api/session-controller/src/client/session-wire-event.ts)（wire 白名单）、[`packages/client/ui-conversation/`](../../packages/client/ui-conversation/README.md)（Definition 装配）。

![一条会话事件的七跳](./figures/event-trace.svg)

## 七跳

| 跳 | 位置 | 事实 |
|----|------|------|
| 1 append | Host `Session.append` | 之后 `emit('session/event', session, event)`——log 事件经这次 emit 到达监听器（[`remote/streams/01`](./remote/streams/01-session-follow-and-host-event-forwarding.md)） |
| 2 follow 订阅 | `WebController.follow`（`packages/api/session-controller/src/web/controller.ts`）与 `EventListener`（`history/listener.ts`） | 开窗快照 + 按序事件帧；同包 `SessionController`（`index.ts`）的同名 `session/event` 订阅只对用户消息派生 `api-session/activity`，**不转发事件体** |
| 3 帧 | `SessionFollowFrame`（`types.ts`） | 开窗快照 / durable event / `assistant-stream` 三类；帧形状见 [`remote/streams/02`](./remote/streams/02-follow-frame-types-and-session-wire-validation.md) |
| 4 wire 校验 | `assertSessionWireEvent`（`client/session-wire-event.ts`） | 严格允许 `type/seq/time/data/ignorable/surfaceOp/sourceEventSeqs` 七个顶层键并校验事件局部元数据，不改写也不静默剥离字段，遇到任何未知顶层键直接抛错（`has unexpected field …`）拒收整帧/整页；三个调用点位于 `SessionEventStream.follow`（snapshot 记录与 live event）和 `SessionEventStream.readPage`（`client/transport.ts`） |
| 5 窗口 | `Session`（`packages/api/session-controller/src/client/sessions/session.ts`） | 一个 generation 整段 replace，live 事件按 seq append（[`client/state/03`](./client/state/03-session-event-windows-and-reconnect-generations.md)） |
| 6 Definition | `ConversationNodeDefinition.match` / `update` | 每个已注册 Definition 全量施加，匹配到才进 State；`update` 必须能按逻辑 seq 确定性重放（[`client/view/02`](./client/view/02-conversation-node-definitions-and-incremental-rendering.md)） |
| 7 渲染 | keyed `conversation.chat.node` renderer | 注册者拿到自己 kind 的每个节点；没有 renderer 就没有画面（[`client/view/01`](./client/view/01-slot-registration-and-derived-component-props.md)） |

## 六个会丢东西的地方

1. **没成为 durable session event**：刷新与重放都看不到它——「model-visible ⟺ logged」的反面。
2. **进了 follow 却携带 wire 白名单外的顶层字段**：`assertSessionWireEvent` 严格失败闭合（fail-loud），绝不静默裁字段，而是立即抛错（`has unexpected field …`）令当前帧/分页乃至事件流直接失败。
3. **generation 替换时身份没保住**：React 整段重挂、输入态与滚动位置一起丢。
4. **Definition 的 `match` 不认它**：事件在窗口里，但不进任何节点，界面上什么都没有。
5. **`visibility` 用错**：该消失的节点留在可见流里，或该保留的被抹掉。
6. **slot 没有 renderer 注册**：节点算出来了，但没有位置画它。

## 插件作者视角

要新增一种「Chat 里看得见」的东西，顺着七跳**反着**查：先确认 Host 侧真的有这条 session event，再确认载荷放在 `data` 内而不向事件信封引入 wire 白名单外的顶层字段，再写 Definition，最后才写 renderer。只写 renderer 不产生事件，等于没有数据源；只产生事件不注册 Definition，等于数据到了没人渲染；两者都有了却带了未知顶层字段，wire 校验会直接抛错拒收整帧并打断事件流。
