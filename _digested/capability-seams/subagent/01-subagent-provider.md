# Subagent 受管 Activation 与产品 Provider

> [!IMPORTANT]
> 委派也是一条 seam：`dsh-tool-subagent` 只认识 `ctx.subagents` 这份合同。无论后端是进程内 child、fork 会话、ACP/JSON-RPC 驱动的进程，还是产品 CLI（Codex / Claude Code），对 Consumer 而言，其激活、控制与终止语义是统一的。

![Subagent Delegation Architecture](./figures/subagent-delegation.svg)

## 核心语义：受管 Activation

每次委派都调用 `ctx.subagents.startActivation`，成功后返回 `SubagentActivation`（携带 `childId`、`name` 与本地 child 可用的 `messageId` 等，`packages/subagent/subagent/src/types.ts` 的 `SubagentActivation`；`tool-subagent` 向模型返回 `{ kind: 'activation', name }`）。

### 委派路径分类 (Watchpoints)
*   **本地 child (`spawn` / `fork`)**：Provider 在 `SubagentProvider` 上声明 `readonly continuable?: true` 与 `readonly inheritsParentContext: boolean`（`packages/subagent/subagent/src/types.ts`），由 `SubagentManager`（`packages/subagent/subagent/src/manager.ts`）统一接管身份预留、历史选择（fork 路径异步调用 `parent.session.readEvents()` 截断至上一个 `turn/end`）、Agent 组合与创建、消息交付、冷恢复及释放（不调用 `provider.start()`），支持通过 `send_message` 继续对话（steer 它最近的 step 或开启新 turn）。
*   **外部 provider**：不声明 `continuable: true`，通过 `start(request)` 返回一次性 `SubagentRun`，完成通知带最终答案，不收后续消息。
*   **[Watchpoint] 委派失败**：如果 `maxDepth` 限制未满足，或者向未声明 `continuable: true` 的外部 provider 尝试 `send_message`，会触发对应的拒绝。

## 产品 Provider 挂载与解耦

产品 Provider（如 Codex / Claude Code）按 on-demand bundle 交付 (`ON_DEMAND_BUNDLES`)，不直接进入 Agent 核心。

*   **挂载逻辑**：插件安装后，在 host 平面注册一个 dormant 默认 provider，仅在需要时由 Bundle 动态激活。
*   **工具行**：安装 Bundle 后通过各自的 `cordis.patch.yml` 插入挂载 `@deepseek-ai/dsh-tool-subagent` 的 Cordis 行 (`tool-subagent-codex` / `tool-subagent-claude-code`)，工具仅决定「该 Agent 是否能发起该工具调用」，不负责 Provider 的加载、认证或配置。
*   **[Watchpoint] 安装/部署**：不要尝试把产品 Provider 插进每个 Agent 的 isolate realm。检查是否正确通过 `pnpm dsh` 挂载了所需的官方插件。

## 模型路由与 SDK

`SubagentProvider` 通过 `agentRouteDefaults` 配置默认路由，配合 `subagent-dsh-sdk` (`deepseek-official` 等) 明确模型预设。

> [!NOTE]
> 解析路径为：`agentRouteDefaults` 与逐调用 `agentOptions` 白名单 + `preflightChildLlmRoute`（未设默认路由时回落至兼容的父路由 `parentAgentOptionsForDelegation`，`packages/subagent/tool-subagent/src/index.ts`；显式指定 `reasoning_effort` 需同时提供 `provider` 与 `model`）。

## 源码入口与核验

| 路径 | 角色 |
|---|---|
| `packages/subagent/subagent/src/types.ts` | `SubagentProvider`（`continuable` / `inheritsParentContext` / `start`）与 `SubagentActivation` 合同 |
| `packages/subagent/subagent/src/manager.ts` | `SubagentManager`：本地可续写 child 生命周期与 fork `readEvents()` 读取 |
| `packages/subagent/tool-subagent/src/index.ts` | 模型侧委派工具装配、路由预检与 `startActivation` 调用点 |
| `packages/subagent/subagent/src/index.ts` | `SubagentRuntime`：`startActivation`、`sendMessage`、`@Remote('prompt')` 等 |
| `packages/subagent/subagent-dsh-sdk/src/index.ts` | DSH SDK 模型路由解析 |

> [!NOTE]
> 更多有关 Subagent 目录枚举与 Host 交互的详情，见 [`02-subagent-catalog.md`](./02-subagent-catalog.md)。
