# 谁拥有一份状态

> **为什么单独有这一页**：浏览器端写功能最容易出事故的地方，就是状态放错层——有人把服务端同步下来的会话列表放进 UI store，有人在 React 组件内部自己 `useSyncExternalStore` 或镜像一份 local state，结果断线重连后两份数据打架、热更新时订阅漏清理、甚至刷新后状态彻底错位。本页是整个 `state/` 小节的总约束前提：用三条清晰的 layering red line 和跨层铁律定死「业务对象、交互 store 与纯 React 视图各自只准管什么」，先立住边界再看后面的会话、workspace 与资源模型，写 UI 状态才不会乱层。
>
> 核验入口：[`docs/subsystems/web-client.md`](../../../../docs/subsystems/web-client.md)（「Layers and ownership」与「Client models」）、[`packages/client/AGENTS.md`](../../../../packages/client/AGENTS.md)（「Slot, reactive, and component discipline」与「Layering red lines」）、[`packages/api/session-controller/src/client/sessions/notifier.ts`](../../../../packages/api/session-controller/src/client/sessions/notifier.ts)。

![一份状态住哪：三个问题定层](../figures/state-ownership.svg)

## 三条 layering red line 与跨层红线

三条分层边界先定层（`docs/subsystems/web-client.md`、`docs/defensive-patterns/client-components.md`、`packages/client/AGENTS.md`）：

- **数据对象层 React-free**：`client/connection` 拥有 transport generation，`api/session-controller/client` 拥有 `ClientSessions` → `SessionManager` → `Session`，`api/workspace-controller/client` 拥有 Workspace 状态，`client/store` 拥有 snapshot-store 引擎（`defineStore`、`createSnapshotStore`、`shallowEqual`），store 产物是没有 hook 成员的裸 observable source。
- **渲染机械层（`ui-renderer`，动态插件）**承担全部 ctx-to-React 集成：slot renderer/outlet、`SessionProvider`、`useSyncExternalStore` adapter；每个 hook 在 binding site 由裸 source 合成，生产业务代码不带 `ui-renderer` 值依赖。
- **呈现组件层（各插件包 `src/client/`，pure props）**是可整批重写的耗材，业务逻辑不得渗进去。

跨层的四条不可谈判（`packages/client/AGENTS.md` 的「Layering red lines」）：

1. **业务数据住在对象层，永远不住 store**：entry 声明的 store 只装共享的查看/交互状态（selection、draft、panel 宽度），sessions、frames、connections 留在对象层。
2. **`rpcId` 严格双向**：initiator mint、responder echo，mint 只发生在 `client/connection`。
3. **notifier 发布纪律**：`notifyNow` 仅用于用户手势的直接回显；结构性更新使用 microtask 批处理的 `markDirty`；**实时 Assistant 流式 chunk 只通过 Session event feed 发布，绝不标记 Session 快照为 dirty**（`packages/client/AGENTS.md`、`packages/api/session-controller/src/client/sessions/notifier.ts`）。
4. **web 层是纯展示**：纯视觉信息不进 session log，tool card 在 Client 从原始 call/result 事件与持久化结果元数据派生，未知或畸形 tool 数据回落到通用形态，而任何新的 **model-visible** 输入仍按仓库级规则需要一条 session event。

## 插件作者视角

加一个值之前先问三句，答案唯一：**它会跟着重启重建吗**（耐久 → 对象层，不进 store）；**多个 entry 要共享它吗**（是 → 声明 store 或走 framework hook）；**它只属于某个组件的一次渲染吗**（是 → local state）。

三个已经付过代价的反例：把 sessions/frames/connections 放进 entry 的 store；在组件里 `useSyncExternalStore` 或手接 `subscribe`；把外部快照镜像进 local state 或第二个 store（`packages/client/AGENTS.md`、`docs/defensive-patterns/client-components.md`）。
