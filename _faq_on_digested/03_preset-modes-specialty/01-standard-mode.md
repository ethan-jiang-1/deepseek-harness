# 01 · Standard 模式：冷启动给齐常规工具面，高危与按需能力各归其位

> **📍 本篇是其余四个模式的对照锚点（Baseline）**
> 其余四个内置预设本质上都是围绕 `standard.patch.yml`（136 行，`order: 1`）做加减法或换根改造：看懂 Standard 给了什么、挡了什么，再去看 **[Chat](./01b-chat-mode.md)**、**[PTC](./02-ptc-mode.md)**、**[Minimal](./03-minimal-mode.md)**、**[Creator](./04-creator-mode.md)** 各自顶部的「vs Standard 差异高亮与对照图」，一秒就能看透全局。

为什么“最普通的默认模式”值得单独拆开看？

因为 `standard` 不仅是注册表的部署默认值（`default: standard`）与关闭 Coding Tools 后的兜底选择，更是端到端组合测试 [`shipped-composition.e2e.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/apps/web/tests/shipped-composition.e2e.ts) 与 [`web-agent-presets.e2e.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/apps/cli/tests/web-agent-presets.e2e.ts) 逐项锁死的**产品基线契约**。看清它在冷启动阶段给了哪些工具、哪些工具在条件满足时按需披露、又刻意把哪些能力挡在门外，另外四个模式的加减法就一目了然。

![Standard 模式的冷启动工具分组、按需披露面、三个 isolate 隔离组与安全收口边界](./figures/standard-catalog.svg)

---

## 一、冷启动工具面与按需披露怎么拆清？

打开 [`standard.patch.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/bundle/web-app/presets/standard.patch.yml) 与 [`cua.patch.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/bundle/web-app/cua.patch.yml) 对照组合测试断言，可以把 Standard 暴露给模型的工具清清楚楚分成**冷启动基础清单**、**运行环境附加项**和**按需渐进披露**三层：

### 1. 基础冷启动工具（Web `profileContext`、关闭 `ui-cua` 且搜索凭证就绪：共 33 项）

对应 `web-agent-presets.e2e.ts` 锁死的 31 项固定清单加上自带 `@vscode/ripgrep` 的 `glob`/`grep`（若未配置搜索凭证，如 `shipped-composition.e2e.ts` 里的无凭证脚手架，`web_search` 不会出现在请求中，此时为 `30 + 2 = 32` 项）：

| 职责分组 | 冷启动暴露给模型的工具名 | 关键运行机制说明 |
|---|---|---|
| **1. 终端执行（1）** | `bash`（Windows 下自动切换为 `pwsh`） | **单次独立子进程**（one-shot）：每次调用拉起新进程，目录与临时环境变量不跨调用残留 |
| **2. 文件与搜索（7）** | `read` · `read_image` · `edit` · `write` · `apply_patch` · `glob` · `grep` | `apply_patch` 默认跟随 `edit: true` 启用；可选开启 `fs-observation-policy` 先读后改护栏（默认关）；`glob`/`grep` 使用包内自带的 `@vscode/ripgrep`，不依赖宿主机预先安装 `rg` |
| **3. 后台任务（3）** | `job_list` · `job_output` · `job_kill` | 跟踪、读取或终止转入后台运行的长耗时命令与任务 |
| **4. 定时调度（4）** | `schedule_list` · `schedule_create` · `schedule_edit` · `schedule_view` | 在当前会话内设置基于 RFC 5545 `rrule` 的延时提醒或周期性跟进检查 |
| **5. 长任务推进（4）** | `create_goal` · `get_goal` · `update_goal` · `todo_write` | 支撑 `/goal` 持久目标验收与底栏实时进度条 |
| **6. 委派与编排（7）** | `subagent` · `subagent_fork` · `list_agents` · `list_subagent_models` · `wait_agent` · `send_message` · `workflow` | 派发独立或继承子智能体、查询可用子模型、等待回收与脚本工作流编排（`interrupt_agent` 默认通过 `interrupt: false` 关闭） |
| **7. 联网检索（2）** | `web_fetch` · `web_search`（搜索凭证就绪时） | 抓取指定公网 URL 或检索公开网页；搜索提供方未就绪时仅保留 `web_fetch` |
| **8. 技能、探查、交付、提问与插件管理（5）** | `skill` · `cordis_inspect` · `present` · `ask_user_question` · `plugin_manager` | 加载 `SKILL.md`（含内置 `dsh-doc` 与 `dsh-upgrade-plugin`）；`cordis_inspect` 为只读运行时 API/Config/Tool/Client 探查；`plugin_manager` 带 `disabled: !!js "!ctx.get('profileContext')"`，仅在正式 profile 中启用 |

### 2. 运行环境附加项（真实桌面常见 34 或 35 项）

- **macOS / Windows 默认开启桌面操控（`ui-cua` 默认 `enabled: true`）→ +1 `cua_run_code`（共 34 项）**：`cua.patch.yml` 在 macOS/Windows 上默认挂载 `ui-cua` 与平台原生提供方，为非 `ptc` 预设（包括 Standard）注入独立的 `cua_run_code` 持久化桌面操控程序工具，并通过 `offerSkill: true` 默认注册内置 `computer-use` 运行时技能。
- **Desktop 携带打包主运行时（设置 `DSH_PRIMARY_RUNTIME`）→ +1 `load_workspace_dependencies`（共 35 项）**：`web-app/cordis.patch.yml` 在 Desktop profile 且存在 `DSH_PRIMARY_RUNTIME` 时启用 `@deepseek-ai/dsh-tool-workspace-dependencies`，向模型返回内置 Python/Node/pnpm 绝对路径供办公技能复用。

### 3. 动态渐进披露工具（不占冷启动清单）

下面四类工具在会话冷启动时**不会**塞进工具 Schema，仅在对应能力被激活后按需加入后续模型步，减少无关场景的上下文开销：

- **`exit_plan_mode`**：进入 `/plan` 计划模式后由 `plan-mode` 插件披露；
- **`document_render` / `document_convert` / `document_recalculate`**：成功加载 Office 技能（默认 `activationSkills: [office]`）后，由 `@deepseek-ai/dsh-tool-document` 从下一步起披露；
- **`team_task_create` / `team_task_list` / `team_task_get` / `team_task_update`**：虽在全局层注册，但仅在会话开启 Team 模式后向当前 Agent 暴露；
- **MCP 工具与资源工具（`*_mcp_resource*` 等）**：仅在用户配置并连接了外部 MCP Server 后按服务器暴露。

这份契约由 CI 严格守门：任何 PR 只要改动默认 Web 组装的工具清单却未同步更新 `shipped-composition.e2e.ts` 与 `web-agent-presets.e2e.ts`，测试当场报红。

---

## 二、哪些能力被刻意挡在默认门外？判据是什么？

`shipped-composition.e2e.ts` 的注释点明了核心取舍原则——**默认沙箱与权限审批管道能不能把风险闭环关住**：

1. **`plugin_market`（在 Standard 中写死 `disabled: true`）**
   扩展市场检索工具在 `standard.patch.yml` 末尾显式关闭，仅在 [Creator 模式](./04-creator-mode.md) 按条件开放（且需另行安装可选市场扩展包）。而 `plugin_manager` 本身在正式 `profileContext` 下每次执行都强制触发 `danger-full-access` 单次审批，因此允许按条件启用；只读探查工具 `cordis_inspect` 不执行任意脚本、不能改写宿主状态，同样安全纳入 Standard。
2. **外部 `mcp_*` 服务工具（默认不预装）**
   外部 MCP Server 在 `ctx.shell` 之外独立拉起子进程，默认终端沙箱覆盖不到它的行为边界，因此必须由用户知情后通过配置或扩展包单独挂载。
3. **`ralph` 无人值守自治循环（默认不预装）**
   多轮无人监督自主循环且依赖子任务自报完成状态，不适合放进日常交互默认模式；确有需要时单独安装按需扩展包 `ralph-bundle`。
4. **正向对照：为什么 `web_fetch` 反而允许默认上桌？**
   早期任意抓网页容易带来内网探测（SSRF）或数据外带风险；但当宿主补齐了**公网地址强制校验 + 一次性人工审批**后，模型自选目标 URL 的风险面形成了闭环，于是 `web_fetch` 正式进入默认工具集。

---

## 三、三个 `isolate` 隔离组与完整提示词输入

除了工具清单，Standard 还立下了另外两块默认基准：

- **三个作用域隔离组（防多会话串台）**：
  1. `planning`（`isolate: planMode`）：把 `/plan` 注入的那大段只读探索纪律关在当前预设作用域内，进出计划模式绝不污染同进程的其他会话；
  2. `compaction`（`isolate: compaction, toolResultPruner`）：独立托管自动/手动压缩（`/compact`）以及超长工具输出裁剪器（单次工具返回超过 `8,192` 字符时，自动保留开头 `4,096` 与结尾 `1,024` 字符）；
  3. `delegation`（`isolate: workflowEngine`）：让当前预设下的子智能体池与受沙箱约束的 `workflow-ptc` Node 脚本引擎在组内协同工作。
- **满配上下文输入**：`persona` 注入当前模型身份前缀（`You are a coding agent powered by the {{model}} model.`），`agent-instructions` 自动读取工作区 `AGENTS.md`（上限 64KB），外加 `time-context` 时间段、Host 层 `harness-dev-context`（checkout 路径与 Web GUI 动态上下文）及完整环境快照。这正是 [Chat 模式](./01b-chat-mode.md) 与 [Minimal 模式](./03-minimal-mode.md) 做减法前的完整起点。

**选型提示**：日常写业务代码、排查 Bug、整理文档，甚至让 Agent 写个临时脚本批量改几十个文件，直接选 Standard 就够了。正如界面内置指南所提醒的——**“标准模式也能编写脚本、批量处理文件；PTC 改变的是工具调用方式，批量任务并不必须使用 PTC。”**

---

[← 返回总览 `answer.md`](./answer.md) · [下一篇：01b · Chat 模式 →](./01b-chat-mode.md)
