# 01 · 包名、Bundle 与配置迁移

## 包名与目录映射

| 旧包名（`0.2.1-rc.5`） | 新包名（`0.2.2-rc.5`） | 新仓库路径 | 说明 |
|---|---|---|---|
| `@deepseek-ai/dsh-experimental-agent-team` | `@deepseek-ai/dsh-agent-team` | [`packages/team/agent-team`](../../../packages/team/agent-team/package.json) | 领域服务 `ctx.agentTeams`、投影 `agentTeam`、持久化类型 |
| `@deepseek-ai/dsh-experimental-tool-agent-team` | `@deepseek-ai/dsh-tool-agent-team` | [`packages/team/tool-agent-team`](../../../packages/team/tool-agent-team/package.json) | 4 个条件任务工具与 `team:policy` 提示节 |
| `@deepseek-ai/dsh-experimental-client-ui-agent-team` | `@deepseek-ai/dsh-client-ui-agent-team` | [`packages/client/ui-agent-team`](../../../packages/client/ui-agent-team/package.json) | Web 开关、禁用确认与 Subagent 面板下方任务板 |
| `@deepseek-ai/dsh-experimental-agent-team-profile` | **已退役（列入 `RETIRED_BUNDLES`）** | 已删除 | 能力合并进 `dsh-base` 与 `dsh-web-app` |

### `package.json` 迁移要点

- 将上述 3 个包名去掉 `experimental-` 前缀。
- 如果你的插件此前只靠 `ctx.agentTeams` 建人或发消息，现在需要补充声明 `@deepseek-ai/dsh-subagent`（`peerDependencies` / `devDependencies`）并在 Cordis 插件 `inject` 中注入 `'subagents'`。
- 客户端类型导入改为：`import type { TeamProjection, TeamTaskView, TeamTaskId, TeamTaskStatus } from '@deepseek-ai/dsh-agent-team/client'`。

## `agent-team-profile` 退役与 `cordis.yml` 组合迁移

1. **官方默认组合已自带 Agent Teams**
   - [`@deepseek-ai/dsh-base`](../../../packages/bundle/base/cordis.patch.yml) 已默认挂载 `@deepseek-ai/dsh-agent-team`（`maxTasks: 256`）与 `@deepseek-ai/dsh-tool-agent-team`。
   - [`@deepseek-ai/dsh-web-app`](../../../packages/bundle/web-app/cordis.patch.yml) 已默认挂载 `@deepseek-ai/dsh-client-ui-agent-team`。
   - `@deepseek-ai/dsh-experimental-agent-team-profile` 列入 [`RETIRED_BUNDLES`](../../../packages/util/official-bundles/src/bundles.ts)，加载旧 profile 时由 `app-boot` 自动剥离。
2. **自定义组合（不叠加 `dsh-base` 时）必须保留 `subagent` 与控制工具**
   - 删除任何“为避免工具重名而禁用 `tool-subagent-control`”的旧 patch 行，否则模型无法创建队友、发消息、列举或等待：

```yaml
- id: subagent
  name: '@deepseek-ai/dsh-subagent'
- id: subagent-spawn-in-process
  name: '@deepseek-ai/dsh-subagent-spawn-in-process'
  config:
    providerName: spawn
- id: tool-subagent
  name: '@deepseek-ai/dsh-tool-subagent'
  config:
    provider: spawn
    toolName: subagent
- id: tool-subagent-control
  name: '@deepseek-ai/dsh-tool-subagent-control'
  config:
    interrupt: false
- id: agent-team
  name: '@deepseek-ai/dsh-agent-team'
  config:
    maxTasks: 256
    defaultEnabled: false
- id: tool-agent-team
  name: '@deepseek-ai/dsh-tool-agent-team'
```

## 被显式拒绝的旧配置键

在 `0.2.2-rc.5` 中，旧键不再被静默忽略，而是**在启动/初始化阶段显式报错**：

| 插件 | 被拒绝的旧键 | 行为 | 替代去处 |
|---|---|---|---|
| `agent-team` | `maxMembers` | 抛 `TEAM_INVALID_CONFIG` | 改用 `@deepseek-ai/dsh-subagent` 的 `maxActiveSubagents` |
| `agent-team` | `maxMessageBytes` | 抛 `TEAM_INVALID_CONFIG` | 成员消息走标准 `subagent` inbox，无独立字节限制项 |
| `agent-team` | `disposalTimeoutMs` | 抛 `TEAM_INVALID_CONFIG` | 生命周期销毁由 `@deepseek-ai/dsh-subagent` 统一管理 |
| `tool-agent-team` | `interrupt` | 抛 Error 阻断加载 | 迁至 `@deepseek-ai/dsh-tool-subagent-control` 的 `config.interrupt` |
| `tool-agent-team` | `freshProvider` | 抛 Error 阻断加载 | 迁至 `@deepseek-ai/dsh-tool-subagent` 的 `config.provider`（如 `spawn`） |
| `tool-agent-team` | `forkProvider` | 抛 Error 阻断加载 | 迁至 `@deepseek-ai/dsh-tool-subagent`（`toolName: subagent_fork`）的 `config.provider`（如 `fork`） |

### 保留与新增配置键

- `agent-team`：保留 `maxTasks`（正整数，默认 `256`）；新增 `defaultEnabled`（布尔，默认 `false`）。
- 设为 `defaultEnabled: true` 时，会在根 Session 的 `agent/created`（`source === 'startup'` 且 `origin !== 'subagent'`）且日志尚未记录 `team/mode` 时自动追加 `{ enabled: true }`；**不作用于 `resume` 恢复，也不作用于普通 `subagent_fork` 的子根**。
- `tool-agent-team`：现为零配置插件（`Config = z.object({})`）。

## 参考源码

- [packages/team/agent-team/package.json](../../../packages/team/agent-team/package.json) · [packages/team/tool-agent-team/package.json](../../../packages/team/tool-agent-team/package.json) · [packages/client/ui-agent-team/package.json](../../../packages/client/ui-agent-team/package.json)
- [packages/util/official-bundles/src/bundles.ts](../../../packages/util/official-bundles/src/bundles.ts)（`RETIRED_BUNDLES`）
- [packages/bundle/base/cordis.patch.yml](../../../packages/bundle/base/cordis.patch.yml) · [packages/bundle/web-app/cordis.patch.yml](../../../packages/bundle/web-app/cordis.patch.yml)
- [docs/config-catalog.zh.md](../../../docs/config-catalog.zh.md)
