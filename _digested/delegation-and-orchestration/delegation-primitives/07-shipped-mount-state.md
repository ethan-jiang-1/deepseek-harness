# Shipped Mount State · shipped 组合里的默认开关

> 本页回答：**阶梯上每一级在 shipped 组合里是开箱即用，还是要显式打开？** 这是「充分利用 DSH」的第一手事实，也是判断“模型为什么看不见某个原语”的起点。

> 源码核验入口：`packages/bundle/base/cordis.patch.yml`、`packages/bundle/web-app/cordis.patch.yml`、`packages/util/official-bundles/src/bundles.ts`。

## 读完你能回答

- 每一级原语落在 base、optional、on-demand 还是 Web 直挂？
- 某个原语为什么不在 base，放进去会付什么代价？
- 不改代码的前提下，怎么把它打开？

## 心智模型

一句话：**「模型看不见」多数是档位问题，不是 bug。**

- 四档货架：base 是 `web` / `headless` / `sdk` / `sdk-preset` / `acp` 五个 profile 的共享层（`sdk-minimal` 与 `cua-mcp` 是两个不叠 base 的独立 profile，分别只加载 `@deepseek-ai/dsh-sdk-minimal` 与 `@deepseek-ai/dsh-cua-mcp`）；`OPTIONAL_BUNDLES` 要显式安装；`ON_DEMAND_BUNDLES` 由工具按需触发安装；schedule 与 `ui-agent-team` 直接挂在 Web 组合里。`packages/team/` 下的 `agent-team` 与 `tool-agent-team` 属于 released 组并在 `base` 中挂载（会话级 `team/mode` 默认关闭；历史独立包 `@deepseek-ai/dsh-experimental-agent-team-profile` 已列入 `RETIRED_BUNDLES`）。
- 档位只回答「默认开不开」，不回答「装着能不能用」——还要过 preset 行、provider 能力位与深度预算。
- 默认不装的东西通常有理由：ralph 的完成是 worker 自报，实验性能力没有稳定性承诺。

![三档货架：base 默认可见、optional 需显式安装、on-demand 按需触发，schedule 走 Web 组合直挂](./figures/mount-shelves.svg)

| 原语 | 默认状态 | 出处 |
|------|---------|------|
| `todo_write` | base 挂载，`allowParallelInProgress: true` | `packages/bundle/base/cordis.patch.yml`（`id: tool-todo`） |
| plan mode | base 挂载（`plan-mode` 行含 plan-mode 行为段注入） | `packages/bundle/base/cordis.patch.yml`（`id: plan-mode`） |
| `subagent` | base 挂载：`provider: spawn`、`toolName: subagent`；`tool-subagent-control`（含 `list_agents`、`send_message`、`wait_agent`）默认 `interrupt: false` | `packages/bundle/base/cordis.patch.yml`（`id: tool-subagent-control`、`id: tool-subagent`） |
| `subagent_fork` | base 挂载：`provider: fork`、`toolName: subagent_fork`；fork 不选模型，让 provider/model 与父级一致、继承历史仍符合 KV Cache 前缀复用条件（注释明说） | `packages/bundle/base/cordis.patch.yml`（`id: tool-subagent-fork`） |
| `workflow` | base 挂载，执行链 `workflow-ptc`（`provider: spawn`）→ `ptc-runtime-node` | `packages/bundle/base/cordis.patch.yml`（`id: ptc-runtime`、`id: workflow-ptc`、`id: tool-workflow`） |
| `agent-teams` | **base 挂载**（released 组 `packages/team/`）：挂载 `agent-team`（`maxTasks: 256`）+ `tool-agent-team`（`team/mode` 默认关闭）；Web 挂载 `ui-agent-team`。历史独立包 `@deepseek-ai/dsh-experimental-agent-team-profile` 列入 `RETIRED_BUNDLES` | `packages/bundle/base/cordis.patch.yml`（`id: agent-team`、`id: tool-agent-team`）、`packages/bundle/web-app/cordis.patch.yml`（`id: ui-agent-team`）、`packages/util/official-bundles/src/bundles.ts`（`RETIRED_BUNDLES`） |
| `ralph` | **不在 base**：由 optional bundle `packages/experimental/ralph-bundle/` 提供（`id: tool-ralph`，`subagentProvider: spawn`、`maxRounds: 64`），默认不装；理由是完成是 worker 自报而非独立评估 | `packages/experimental/ralph-bundle/cordis.patch.yml`（`id: tool-ralph`）、`packages/util/official-bundles/src/bundles.ts`（`OPTIONAL_BUNDLES`） |
| goal 三件套 + `/goal` | base 挂载（`goal`、`goal-round-driver`、`command-goal`、`tool-goal`） | `packages/bundle/base/cordis.patch.yml`（`id: goal`、`id: goal-round-driver`、`id: command-goal`、`id: tool-goal`） |
| jobs | base 挂载（`jobs-local` 服务 + `tool-jobs` 工具） | `packages/bundle/base/cordis.patch.yml`（`id: jobs`、`id: tool-jobs`） |
| `tool-worktree` | **不在 base**：`OPTIONAL_BUNDLES` 成员，按需给并行工作提供 `ctx.worktrees` 隔离目录 | `packages/util/official-bundles/src/bundles.ts`（`OPTIONAL_BUNDLES`）、`packages/experimental/tool-worktree/src/index.ts` |
| schedule | **不在 optional bundle**：服务与 UI 直接进 Web 组合（`id: schedule` 与 `id: ui-schedule`），模型工具由 Web preset 的 `tool-schedule` 行挂载（历史 `experimental/schedule-bundle` 列入 `RETIRED_BUNDLES`） | `packages/bundle/web-app/cordis.patch.yml`（`id: schedule`、`id: ui-schedule`）、`packages/bundle/web-app/presets/standard.patch.yml`（`id: tool-schedule`） |
| `auto-review` | 不在 base：experimental optional bundle（`OPTIONAL_BUNDLES` 成员） | `packages/util/official-bundles/src/bundles.ts`（`OPTIONAL_BUNDLES`） |
| `subagent_codex` / `subagent_claude_code` | 不在 base、也不在 `OPTIONAL_BUNDLES`：**按需安装档位** `ON_DEMAND_BUNDLES` 提供（进程外 provider 行，`maxDepth: provider-managed`） | `packages/util/official-bundles/src/bundles.ts`（`ON_DEMAND_BUNDLES`）、`packages/subagent/subagent-codex/cordis.patch.yml` |

> 组合会随版本变化；核验状态见维护清单，历史差异见 `_change_log/`。

## 怎么读这张表

1. **先看 base**：工具行在 `packages/bundle/base/cordis.patch.yml` 里 → 叠了 base 的五个 profile 默认挂载（`web` / `headless` / `sdk` / `sdk-preset` / `acp`）；独立 profile `sdk-minimal` 与 `cua-mcp` 不叠 base（`PROFILE_TEMPLATES`）；配置也在对应行。
2. **不在 base 再看 optional / Web**：`OPTIONAL_BUNDLES` 成员要显式安装；schedule 走 Web 组合的直接行，不在 optional 清单里。
3. **外部 provider 看 on-demand**：codex / claude-code 走 `ON_DEMAND_BUNDLES`，且行上 `maxDepth: provider-managed`。

这张表只回答“默认开不开”，不回答“装上后能不能用”：装了 bundle 仍受 preset 行、provider 能力位与深度预算约束（见 [`composition/01`](../preset-composition-and-contract-placement/01-channel-capability-differences-and-inheritance.md)、[`composition/06`](../preset-composition-and-contract-placement/06-depth-concurrency-and-capacity-limits.md)）。

## 常见误解

| 你以为 | 实际上 |
|---|---|
| ralph 在 base 里，只是默认关掉 | 它在 optional bundle，默认根本没装 |
| schedule 要额外装一个 bundle | 它直接进 Web 组合，不在 `OPTIONAL_BUNDLES` 清单里 |
| optional 与 on-demand 是一回事 | 两个机制：`OPTIONAL_BUNDLES` 显式安装，`ON_DEMAND_BUNDLES` 按需安装 |
| 工具行挂上了，模型就一定看得见 | 还要过 preset 作用域；能力面以 `request/header.tools` 为准 |

## 源码入口

| 路径 | 关注点 |
|------|--------|
| `packages/bundle/base/cordis.patch.yml` | base 组合里挂了哪些原语（含 `agent-team`、`tool-agent-team`、`tool-subagent-control` 等） |
| `packages/bundle/web-app/cordis.patch.yml` | Web 组合的 schedule / `ui-agent-team` / `subagent-model-selection-settings` 行 |
| `packages/util/official-bundles/src/bundles.ts` | `PROFILE_TEMPLATES`、`RETIRED_BUNDLES`、`OPTIONAL_BUNDLES` 与 `ON_DEMAND_BUNDLES` 清单 |
| `packages/experimental/ralph-bundle/cordis.patch.yml` | ralph 的可选 bundle 行（`id: tool-ralph`）与 `maxRounds` |
