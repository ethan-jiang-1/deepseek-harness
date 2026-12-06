# 02 · Agent Team 毕业转正与 Subagent 重构

这一章涵盖多代理协作体系在 `0.2.1` → `0.2.2` 的破坏性调整。其中 **Agent Teams 专题已拆入孙目录 [`agent-team/`](./agent-team/00-index.md)**，本页同时汇总所有**不限于 Team、直接影响 `subagent` 与预设技能的通用破坏性变更**。

---

## 一、Agent Teams 毕业转正专题（见孙目录）

Agent Teams 从 `packages/experimental/` 毕业为一级包组 `packages/team/` 并合流进标准具名 `subagent` 运行时：3 个包转正改名、`agent-team-profile` 退役，旧 `spawn_teammate` 与 Team 专属消息/名册/等待 API 全部移除，任务板与按 Session 开关能力保留。

完整对照见孙目录：
- [agent-team 专题总览](./agent-team/00-index.md)
- [01 · 包名、Bundle 与配置迁移](./agent-team/01-package-and-config.md)（含 6 个启动即报错的废弃配置键）
- [02 · 服务端 API、类型、事件与 UI](./agent-team/02-service-api-types-and-ui.md)（`ctx.agentTeams` → `ctx.subagents` 全映射与 `ui-agent-team` 插槽变更）
- [03 · 工具、Prompt 与运行时语义](./agent-team/03-tools-prompts-and-semantics.md)（`wait_agent` 不再被任务变更唤醒、`noProgress` 移除、具名参数等）

---

## 二、`ctx.subagents` 与 Subagent 工具的通用破坏性变更

即便你的插件之前**只用 `subagent`、没用 `agent-team`**，以下 6 项变化也会直接影响现有代码或脚本：

### 1. `SubagentActivationSpec` 移除嵌套 `request` 对象

- **变化**（[subagent-activation-options](../../docs/upgrade-guide/v0.2.1-rc.2/subagent-activation-options/guide.zh.md)）：`ctx.subagents.startActivation(spec)` 不再接受嵌套的 `spec.request` 对象，改为把 `prompt`、`parent` 等选项直接铺平在顶层 `SubagentActivationSpec` 上。

### 2. `ctx.subagents` 移除 3 个服务方法

- **变化**（[subagent-service-methods](../../docs/upgrade-guide/v0.2.1-rc.2/subagent-service-methods/guide.zh.md)）：
  - 移除 `drainChildren(parent, childIds)` → 保留 `startActivation()` 返回的 `activation` 并调用 `await activation.dispose()`（仅关整棵树时用 `drainDescendants([root])`）。
  - 移除 `listChildren(parentSessionId, signal?)` → 改用 `ctx.sessionQuery.observeSession(parentSessionId, { signal })` 读取 `subagentCatalog` 投影，或用 `listDescendants()` 递归发现整棵树。
  - 移除 `list()` → 已知 provider 名称改用 `getProvider(name)` 检查。

### 3. `subagent/catalog` v3 具名化与控制工具参数改名

- **变化**（[subagent-names](../../docs/upgrade-guide/v0.2.2-alpha.3/subagent-names/guide.zh.md)）：
  - 子代理默认拥有同级唯一短名与路径（根恒为 `lead`，后代如 `reviewer/checker`）；`SubagentActivation` 新增必需字段 `name: string`。
  - **`send_message` 与 `interrupt_agent` 的 `agent_id` 参数改名为 `agent`**（传入 `agent_id` 校验失败）。
  - **`list_agents` 无参数**（移除 `scope`），输出行格式变为 `{ name, status, description? }`（不再返回 `kind`/`id`/`label`/`parent`/`depth`/`reason`）。
  - 启动回执变为 `started subagent <name>`，消息署名变为 `Agent <name> sent a message:`。
  - 会话写入第 3 版 `subagent/catalog` 载荷，**旧版本进程无法读取新版本创建过 subagent 的会话**。

### 4. 内置配置默认关闭 `interrupt_agent`

- **变化**（[subagent-interrupt-default](../../docs/upgrade-guide/v0.2.2-rc.1/subagent-interrupt-default/guide.zh.md)）：`dsh-base` 与 Web 内置 `standard` / `cordis` / `ptc` preset 均对 `tool-subagent-control` 设置了 `config: { interrupt: false }`。如需在 `web`/`desktop` 恢复，不能改被禁用的顶层 `tool-subagent-control` 行，必须覆写对应 `preset-*` 声明内 `delegation` 组的子行（`headless`/`sdk`/`acp` 可直接改顶层）。

### 5. `reasoning_effort` 覆盖要求显式路由

- **变化**（[subagent-explicit-reasoning](../../docs/upgrade-guide/v0.2.2-alpha.2/subagent-explicit-reasoning/guide.zh.md)）：给 subagent 工具传 `reasoning_effort` 时，必须**同时传 `provider` 与 `model`**；单传 `reasoning_effort` 会直接报错；只传 `provider` + `model` 会使用该模型默认推理强度而非继承父级。

### 6. 普通 `subagent_fork` 隔离、用户控制寻址 & 模型选择配置项

- **普通 fork 隔离**（[independent-session-forks](../../docs/upgrade-guide/v0.2.1-rc.3/independent-session-forks/guide.zh.md)）：普通根级 fork 不再记录父子来源，不出现在 `subagent` 树中，也不继承 `team/mode`。
- **用户控制寻址**（[subagent-user-controls](../../docs/upgrade-guide/v0.2.1-rc.2/subagent-user-controls/guide.zh.md)）：Subagent 用户控制只按目标 Session id 寻址，中断端点改名，并以目标 Session 权限取代 `global` 权限。
- **工具配置与子出口精简**（[subagent-control-tools](../../docs/upgrade-guide/v0.2.1-rc.1/subagent-control-tools/guide.zh.md)）：`@deepseek-ai/dsh-tool-subagent` 将 `modelSelectionSettings` 改名为 `modelSelection`、新增 `modelDiscovery: true`、移除 `/list-models` 导出；`@deepseek-ai/dsh-tool-subagent-control` 移除 `/list-agents` 导出（控制工具现整体注册）。

---

## 三、创造模式（Creator）内置技能合并为 `dsh-doc`

- **变化**（[dsh-doc-skill](../../docs/upgrade-guide/v0.2.2-rc.1/dsh-doc-skill/guide.zh.md)）：
  - `@deepseek-ai/dsh-agent-preset` 原来提供的 4 个插件开发 skill（`cordis-plugin-development`、`editing-cordis-compositions`、`cordis-composition-reference`、`agent-experience`）**已删除**，合并为单一 skill **`dsh-doc`**（文档与模板移入 `skills/dsh-doc/references/` 和 `templates/`）。
  - 主仓源码内的 `.agents/skills/dsh-doc` 更名为 `dsh-doc-writing`。
  - 若项目目录（`.dsh/skills/` 或 `.agents/skills/`）中存在同名 `dsh-doc` 自定义 skill，会遮蔽随包提供的官方 `dsh-doc`。

---

## 下游 Agent 必读源码与参考索引

- **Subagent 包参考与源码**：
  - [packages/subagent/subagent/README.zh.md](../../packages/subagent/subagent/README.zh.md) · [源码 index.ts](../../packages/subagent/subagent/src/index.ts) · [types.ts](../../packages/subagent/subagent/src/types.ts) · [control-types.ts](../../packages/subagent/subagent/src/control-types.ts)
  - [packages/subagent/tool-subagent/README.zh.md](../../packages/subagent/tool-subagent/README.zh.md) · [packages/subagent/tool-subagent-control/README.zh.md](../../packages/subagent/tool-subagent-control/README.zh.md)
  - [子系统 subagent.zh.md](../../docs/subsystems/subagent.zh.md)
- **Preset 与 `dsh-doc` 技能参考**：
  - [dsh-doc 技能入口](../../packages/preset/agent-preset/skills/dsh-doc/SKILL.md) · [plugin-development.md](../../packages/preset/agent-preset/skills/dsh-doc/references/plugin-development.md) · [tool-design.md](../../packages/preset/agent-preset/skills/dsh-doc/references/tool-design.md)
- **Agent Teams 孙目录**：[./agent-team/00-index.md](./agent-team/00-index.md)
- **持久化变更记录**：[2026-11-02-subagent-catalog-names.zh.md](../../docs/persistence-changes/2026-11-02-subagent-catalog-names.zh.md)
