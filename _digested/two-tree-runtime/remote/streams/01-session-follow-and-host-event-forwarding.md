# 一条 emit，两条出站链路

> **为什么单独有这一页**：看到 Host 既有 `Session.follow` 流、又有跨进程的 Cordis 事件转发，新手常会疑惑：**新加了一种 Host 事件后，浏览器到底走哪条通道收到它？难道同一事件会在两处重复推送吗？** 事实上两者职责完全不重叠：会话内持久化事件的连续视图走 `follow` 流，跨 Session 的非持久化通知事件才走严格静态白名单转发。分清这条岔路口，才不会把本该进 session log 的状态错塞进事件白名单，或反过来在事件白名单里漏加订阅。
>
> 核验入口：[`packages/api/session-controller/`](../../../../packages/api/session-controller/README.md)、[`packages/api/remotes/src/remote-events.ts`](../../../../packages/api/remotes/src/remote-events.ts)（Host 事件转发白名单）。

## emit 之后：两条链路

![session 事件从 append 走到浏览器 slots](../figures/session-mux.svg)

运行时：`Session.append` 之后 Cordis `emit('session/event', session, event)`。这不是 log 事件本身——catalog 写明 log 事件经这一次 emit 到达监听器。

同一条 emit 有两条互不相同的出站链路：

- **session 事件 → 浏览器**：`packages/api/session-controller/` 的 `follow` Remote stream 在 `packages/api/session-controller/src/web/controller.ts:32-77`（与 `history/listener.ts:17-98`）订阅 `session/event`，把开窗快照与按序事件帧交给客户端。同一包 `packages/api/session-controller/src/index.ts:243-246` 的同名订阅只做 selection 记账与 `api-session/activity` 派生（`:245`），**不转发事件体**。
- **Host 侧非 session 事件 → 浏览器**：`packages/api/remotes/` 的转发循环按白名单 `API_REMOTE_FORWARDED_EVENTS` 转发 `api-session/*`、`approval/request`、`user-questions/request`、`cordis/*`、`settings/document-updated` 等。

白名单里**没有** `session/event`——浏览器拿 session 事件从来不靠它。

浏览器半边（`packages/client/`）订阅读这些帧，slots / `ConversationNodeDefinition` 渲染。client **没有**另一份 append-only log。刷新 / 重连从持久化再 hydrate，仍然是同一条 session 的事件。

Host 把每一个已登记的 settings namespace 交给 Web；插件自己登记 Host schema 与浏览器卡片。事件转发白名单集中在 `packages/api/remotes/src/remote-events.ts:27-59`（逐条清单以该文件为准，计数由 [`harness-idea/claims.json`](../../../harness-idea/claims.json) 的 `forwarded-event-count` 指标机械核对；`goal/activation-changed` 在 `:40`，`mode: 'emit'`）；`packages/api/session-controller/src/remote-events.ts` 的同名文件只是 5 个 `api-session/*` 事件的 `TypertRemoteEventSelection` 模块扩充声明，不是白名单。含图的 Web prompt 经 `ctx.attachments.admitPromptContent(...)`（`packages/api/session-controller/src/commands.ts:362`）走到 attachment capability 内部（`packages/attachment/attachment/src/index.ts:135` 的 `admitPromptContent`，图像批交给 `packages/attachment/attachment/src/admission.ts` 的 `admitEncodedImages`），session-controller 保留图像模态检查与 `session/attachment-invalid` 映射。历史分页按 `sourceEventSeqs` 取分组起点，避免大 transcript 上的调用栈溢出。
