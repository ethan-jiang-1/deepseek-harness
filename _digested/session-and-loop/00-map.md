# Session and loop · 会话与驱动

## 一句话

**Session log 是模型请求的可重建来源。** `agent-loop` 是执行驱动，实现 `Agent` 接口。模型可见面由 `session log` 中的特定事件投影而成（模型可见 ⟺ 已记录）。

## 心智模型

![一轮 turn 的事件骨架](./figures/turn-step.svg)

核心状态流转机制，详见 [`CONCEPT_INDEX.md`](../CONCEPT_INDEX.md) 对 `turn`、`step`、`surface` 的定义。

### 三条不变量
1. **模型可见 ⟺ 已记录**: `deriveMessages()` 从有序 `surface` 投影，所有 `request/header` 决策与 `system/message` 准入必须持久化。
2. **拒绝即事实**: `pre-step` 的拒绝、或 `turn` 被截断，皆作为持久事件记入 log，确保回放一致。
3. **只读的 State Map 与 Projection 机制**: 会话状态由 `ctx.sessionData` 的 State Map 从日志 fold 而出，客户端视图经 `ctx.sessionProjections` 派生与发布，`Client` 树的 `store` 严禁存放任何非投影业务事实。

## 架构职责分层

| 层级 | 职责 | 核心组件 |
|---|---|---|
| **会话数据与持久化 (Data & Persistence)** | 仅追加事件流、`ctx.sessionData` 数据与 State Map、JSONL（默认）与 SQLite（可选）后端、世代迁移 | `packages/core/session/`、`packages/core/session-store/`、`packages/core/session-data/`、`packages/session/` |
| **驱动器 (Driver)** | `Agent` 接口与活注册表、`AgentLoop` / `ReactLoopAgent` turn/step 推进 | `packages/core/agent/`、`packages/core/agent-loop/` |
| **投影 (Projection)** | 视图发布、停止单元隔离与快照/缓存读取 | `packages/session/session-projection/`、`packages/session/session-projection-cache/` |

## 阅读路径

按你的关注维度，从以下专题深入：

| 关注维度 | 阅读入口 |
|---|---|
| 会话日志结构与重建 | [`01-session-event-map.md`](./01-session-event-map.md) |
| 运行时推进机制 (Turn/Step) | [`02-inbox-wakeup-and-turn-timing.md`](./02-inbox-wakeup-and-turn-timing.md) |
| loop 的扩展与定制 | [`03-agent-loop-replacement-and-compatibility.md`](./03-agent-loop-replacement-and-compatibility.md) |
| 持久化与世代迁移 | [`04-session-format-generations-and-migrations.md`](./04-session-format-generations-and-migrations.md) |

---
> 承重词按 `canon/GLOSSARY.md` 的 DSH 原文用；本页自己的分类与指标不是 DSH 的词。

## 按问题找

| 你的问题 | 去哪 |
|---|---|
| 事件有哪些、哪些进模型历史、未知类型怎么拒 | [`01`](./01-session-event-map.md) |
| followup / steer / inject 差在哪、turn 内部时序 | [`02`](./02-inbox-wakeup-and-turn-timing.md) |
| 换一个 loop 要满足什么 | [`03`](./03-agent-loop-replacement-and-compatibility.md) |
| 旧 session 文件打不开 / 格式世代怎么迁移 | [`04`](./04-session-format-generations-and-migrations.md) 的读方向四语义 |
| idle 之后谁在推进、goal 为什么自动续轮 | [`../agent-loop/00-map.md`](../agent-loop/00-map.md) |
| scope / preset 祖先层怎么过滤工具 | [`docs/subsystems/scope.md`](../../docs/subsystems/scope.md) + [`../plugin-system/composition/`](../plugin-system/composition/00-map.md) + [`../delegation-and-orchestration/preset-composition-and-contract-placement/01`](../delegation-and-orchestration/preset-composition-and-contract-placement/01-channel-capability-differences-and-inheritance.md) |

## 源码入口

| 路径 | `ctx` key | 角色 |
|------|-----------|------|
| `packages/core/session/` | （库，无 `apply`） | 事件/信封/surface 类型、`Session` 与 `SessionStore` 接口、纯校验与崩溃修复函数 |
| `packages/core/session-store/` | `ctx.sessions` | 内存 store 与 `Session` 类（从 `SessionData` 构造，注册 `requestHeader` / `requestContext` / `toolHistory` 状态） |
| `packages/core/session-data/` | `ctx.sessionData`（抽象 seam） | `SessionDataService`、读写数据接口、State Map（`SessionStateRegistry`）与 fork 创建 |
| `packages/session/session-data-persisted/` | `ctx.sessionData`（默认提供者） | `PersistedSessionDataService`：桥接 `ctx.sessionPersistence` 与 `ctx.sessionProjectionCache` |
| `packages/core/agent/` | `ctx.agents` | `Agent` 接口、`AgentFactory`、活注册表、`agent/*` 事件与 initiator 边界 |
| `packages/core/agent-loop/` | `ctx.agentLoop` | 默认驱动（注册唯一 `AgentFactory`，经 `ctx.agents` 暴露创建/恢复） |
| `packages/core/scope/` | （库） | per-agent 注册原语 |
| `packages/preset/` | | 从 preset `cordis.yml` 组合 |
| `packages/session/` | 持久化与投影包组 | JSONL（默认）与 SQLite（可选）后端、projection、projection-cache、title、格式包组与世代迁移 |
| `packages/session/working-directory/` | `ctx.workingDirectory` | 每个 Session 的持久工作目录：仅由 Host 经 `ctx.workingDirectory.set()` 移动并写入 `workspace-root/change`（模型无切目录工具；`workspace-write` 沙箱边界、Files 树与变更摘要随之联动），`workingDirectory` / `workingDirectoryHost` projection 折叠状态（见 [`docs/subsystems/working-directory.md`](../../docs/subsystems/working-directory.md) 与 [`docs/persistence-changes/2026-11-13-workspace-root-change.md`](../../docs/persistence-changes/2026-11-13-workspace-root-change.md)） |
| `packages/context/working-directory-context/` | （上下文插件） | 请求前经 `ctx.workingDirectory.ensure()` 校验/恢复目录，并在 runtime-context 快照注入 `Current working directory: "<path>".`（不进入 system prompt） |
| [`docs/agent-lifecycle.md`](../../docs/agent-lifecycle.md) | | 官方时序图 |
| [`docs/subsystems/session.md`](../../docs/subsystems/session.md) | | session 语义 |
| [`docs/subsystems/scope.md`](../../docs/subsystems/scope.md) | | scope 语义 |
| [`docs/subsystems/core.md`](../../docs/subsystems/core.md) | | Agent handle、取消与恢复 |

## 机制级正文

| 文件 | 内容 |
|------|------|
| [`01-session-event-map.md`](./01-session-event-map.md) | 信封、surface 五类、required-on-read 与 ignorable |
| [`02-inbox-wakeup-and-turn-timing.md`](./02-inbox-wakeup-and-turn-timing.md) | followup / steer / inject；claim；拒绝仍关 turn；settlement 与 `system/message` |
| [`03-agent-loop-replacement-and-compatibility.md`](./03-agent-loop-replacement-and-compatibility.md) | `AgentFactory`、日志与事件义务、默认组合替换点 |
| [`04-session-format-generations-and-migrations.md`](./04-session-format-generations-and-migrations.md) | 世代、相邻迁移链、权威与门禁、读方向与读准备/写发布 |

下一专题：[`../agent-loop/00-map.md`](../agent-loop/00-map.md)（idle 之后谁在推进）、[`../capability-seams/00-map.md`](../capability-seams/00-map.md) 或 [`../tools-prompt-llm/00-map.md`](../tools-prompt-llm/00-map.md)。

> 承重词按 [`canon/GLOSSARY.md`](../canon/GLOSSARY.md) 的 DSH 原文用；本页自己的分类与指标不是 DSH 的词。
