# Agent Team 毕业与迁移专题（`0.2.1-rc.5` → `0.2.2-rc.5`）

本孙目录专门展开 **Agent Teams 从 `packages/experimental/` 毕业转正为 `packages/team/` 并合流到标准具名 `subagent` 运行时** 的全部技术细节。

> **核心结论**：Agent Teams 没有被放弃，而是**毕业转正**并做了一次职责收敛——把「成员创建、名册、消息、中断、等待」全部交还给 [`@deepseek-ai/dsh-subagent`](../../../packages/subagent/subagent/README.md)，`agent-team` 只保留**共享任务板（`team_task_*` + `ctx.agentTeams`）**与**按根 Session 持久化的开关（`team/mode`）**。

## 专题分篇

| 文件 | 覆盖范围 |
|---|---|
| [01 · 包名、Bundle 与配置迁移](./01-package-and-config.md) | 3 个转正包名、`agent-team-profile` 退役、自定义组合挂载顺序、6 个被显式拒绝的旧配置键、`defaultEnabled` |
| [02 · 服务端 API、类型、事件与 UI](./02-service-api-types-and-ui.md) | `ctx.agentTeams` 删改与 `ctx.subagents` 替代对照、`TeamTaskView.ownerName`、`TeamProjection` 去掉 `members`、`SessionEventMap`、`TeamError`、`ui-agent-team` Slot/Props |
| [03 · 工具、Prompt 与运行时语义](./03-tools-prompts-and-semantics.md) | 工具从 9 个减为 4 个、入参/出参改名、**任务变更不再唤醒 `wait_agent`**、默认关闭 `interrupt_agent`、跨分支直连、SDK `session/resume` 限制 |

## 架构对照速览

| 维度 | `0.2.1-rc.5` 实验版（旧） | `0.2.2-rc.5` 毕业版（新） |
|---|---|---|
| **包路径与位置** | `packages/experimental/{agent-team,tool-agent-team,client-ui-agent-team,agent-team-profile}` | `packages/team/{agent-team,tool-agent-team}` + `packages/client/ui-agent-team`（`agent-team-profile` 入 `RETIRED_BUNDLES`） |
| **出货与启停** | 挂互斥 profile 即启用并覆写控制工具 | `dsh-base` / `dsh-web-app` 默认自带；新根 Session 默认关闭，经 `team/mode` 按会话切换 |
| **协作范围** | 扁平两层（Lead + 直属 teammates） | 任意深度：同一根 Session 下整棵 `subagent` 树共享同一任务板 |
| **身份与名册** | 自建 `roster` 与 `team/member` 事件 | 复用 `subagent/catalog` v3 路径名（`lead`、`reviewer/checker`） |
| **消息与唤醒** | 独立 `team/message/*` 邮箱；`wait_agent` 监听团队变化（含 `noProgress`） | 复用 `subagent` inbox；`wait_agent` 只等调用者自己的下一条 inbox 输入 |

## 下游 Agent 必读源码与参考索引

- **子系统与包参考**：
  - [docs/subsystems/agent-team.zh.md](../../../docs/subsystems/agent-team.zh.md) · [docs/subsystems/subagent.zh.md](../../../docs/subsystems/subagent.zh.md)
  - [packages/team/README.zh.md](../../../packages/team/README.zh.md) · [agent-team/README.zh.md](../../../packages/team/agent-team/README.zh.md) · [tool-agent-team/README.zh.md](../../../packages/team/tool-agent-team/README.zh.md) · [ui-agent-team/README.zh.md](../../../packages/client/ui-agent-team/README.zh.md)
  - [tool-subagent/README.zh.md](../../../packages/subagent/tool-subagent/README.zh.md) · [tool-subagent-control/README.zh.md](../../../packages/subagent/tool-subagent-control/README.zh.md)
- **官方升级指南与持久化确认**：
  - [session-team-mode](../../../docs/upgrade-guide/v0.2.1-rc.2/session-team-mode/guide.zh.md) · [agent-team-subagents](../../../docs/upgrade-guide/v0.2.1-rc.2/agent-team-subagents/guide.zh.md) · [inbox-only-agent-wait](../../../docs/upgrade-guide/v0.2.1-rc.3/inbox-only-agent-wait/guide.zh.md) · [team-mode-menu](../../../docs/upgrade-guide/v0.2.1-rc.3/team-mode-menu/guide.zh.md) · [team-projection](../../../docs/upgrade-guide/v0.2.1-rc.3/team-projection/guide.zh.md) · [subagent-names](../../../docs/upgrade-guide/v0.2.2-alpha.3/subagent-names/guide.zh.md) · [subagent-interrupt-default](../../../docs/upgrade-guide/v0.2.2-rc.1/subagent-interrupt-default/guide.zh.md)
  - [持久化变更：session-team-mode](../../../docs/persistence-changes/2026-10-19-session-team-mode.zh.md) · [team-task-owner-names](../../../docs/persistence-changes/2026-11-02-team-task-owner-names.zh.md)

返回上一级：[DSH 插件升级适配全景手册](../00-index.md) · [Subagent 通用重构与其它相关变更](../02-agent-team-and-subagent.md)
