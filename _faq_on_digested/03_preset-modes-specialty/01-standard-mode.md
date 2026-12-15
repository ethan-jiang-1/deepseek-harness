# 01 · Standard 模式：给齐 32 个常规工具 Schema，同时把未闭环的高危能力关在门外

为什么“最普通的默认模式”值得单独拆开看？

因为 `standard` 不仅是注册表的部署默认值（`default: standard`）和关闭开发者模式选择器时的兜底入口，更是端到端组合测试 [`shipped-composition.e2e.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/apps/web/tests/shipped-composition.e2e.ts) 与 [`web-agent-presets.e2e.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/apps/cli/tests/web-agent-presets.e2e.ts) 逐项锁死的**产品基线契约**。看懂在完整 `profileContext` + `base` 底座下给了哪 32 个工具 Schema、又故意把哪些能力挡在门外，其余三个模式改了什么就一目了然了。

![Standard 模式的 32 个工具分组、三个 isolate 隔离组与刻意收起的高危能力](./figures/standard-catalog.svg)

---

## 一、32 个工具 Schema 按职责怎么分组？

打开 [`standard.patch.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/bundle/web-app/presets/standard.patch.yml) 对照组合测试断言（`EXPECTED_TOOLS` 30 项 + 内置 ripgrep 的 `glob`/`grep`），完整 Web 运行时发给模型的 **32 个工具 Schema** 按职责分成八组（0.3.0 起 `apply_patch` 默认跟随 `edit` 出现、`working_directory` 工具删除、`office_*` 改名 `document_*`、`cordis_inspect` 三合一）：

| 职责分组 | 暴露给模型的工具名 | 关键运行机制说明 |
|---|---|---|
| **1. 终端执行（1）** | `bash`（Windows 下自动切换为 `pwsh`） | **单次独立子进程**（one-shot）：每次调用拉起新进程，目录与临时环境变量不跨调用残留 |
| **2. 文件与搜索（7）** | `read` · `read_image` · `edit` · `write` · `apply_patch` · `glob` · `grep` | 文件读写与局部补丁（可选开启 `fs-observation-policy` 护栏，默认关）；`glob`/`grep` 直接调包内自带的 `@vscode/ripgrep`，不依赖用户机器是否装了 `rg` |
| **3. 后台任务（3）** | `job_list` · `job_output` · `job_kill` | 跟踪、读取或终止转入后台运行的长耗时命令与任务 |
| **4. 定时调度（4）** | `schedule_list` · `schedule_create` · `schedule_edit` · `schedule_view` | 在当前会话内设置基于 RFC 5545 `rrule` 的延时提醒或周期性跟进检查 |
| **5. 长任务推进（5）** | `create_goal` · `get_goal` · `update_goal` · `exit_plan_mode` · `todo_write` | 支撑 `/goal` 持久目标验收、`/plan` 方案审批卡片（`exit_plan_mode` 进计划态后渐进披露）与底栏实时进度条 |
| **6. 委派、协作与编排（11）** | `subagent` · `subagent_fork` · `list_agents` · `list_subagent_models` · `wait_agent` · `send_message` · `workflow` + 条件队伍工具 `team_task_{create,get,list,update}` | 派发独立或继承子智能体、查可用子模型与等待回收；`team_task_*` 来自 `base/cordis.patch.yml` 挂入的 `tool-agent-team`（`interrupt_agent` 默认通过 `interrupt: false` 关闭） |
| **7. 联网检索（2）** | `web_search` · `web_fetch` | 搜索公开网页，或在安全校验与审批约束下抓取指定 URL |
| **8. 技能、办公、交付与管理（4 + 文档工具）** | `skill` · `present` · `ask_user_question` · 条件 `plugin_manager`（Office 技能加载后另给 `document_convert` · `document_recalculate` · `document_render`） | 加载 `SKILL.md`（含内置 `dsh-doc`）、Office 文档转换/重算/渲染、交付物卡与提问；`plugin_manager` 带 `disabled: !!js "!ctx.get('profileContext')"` |

这份 32 工具清单在仓库里是硬契约：任何 PR 只要往默认 Web 组装里多塞或少挂一个工具，却没同步更新 `shipped-composition.e2e.ts` 里的 `EXPECTED_TOOLS` 与 `web-agent-presets.e2e.ts`，CI 当场报红。

---

## 二、哪些能力被刻意挡在默认门外？判据是什么？

仓库组合测试的注释专门点名：下面几组工具在 Standard 里缺席是**刻意的工程取舍（deliberate, not incidental）**，判据只有一条——**默认沙箱与权限管道能不能把它的风险闭环关住**：

1. **`plugin_market`**（关在门外）
   - `plugin_market` 扩展市场检索工具在 `standard.patch.yml` 末尾写死 `disabled: true`，而 `plugin_manager` 本身在正式 `profileContext` 下经 `danger-full-access` 单次审批保护后已允许按条件启用（`disabled: !!js "!ctx.get('profileContext')"`）；`plugin_market` 只在 [Creator 模式](./04-creator-mode.md) 中开放。
   - 注：0.3.0 起 `cordis_inspect`（三合一自 `cordis_inspect_list` + `cordis_inspect_query`）已进入 Standard 工具面（`tool-cordis` 行在 standard 与 creator 两份 preset 中都挂载），不再是 Standard 的门外项。
2. **`mcp_*` 外部工具（关在门外）**
   外部 MCP Server 在 `ctx.shell` 之外独立拉起子进程，默认终端沙箱覆盖不到它的行为边界，因此必须由用户知情后单独挂载配置。
3. **`ralph` 无人值守循环（关在门外）**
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
- **满配上下文输入**：`persona` 注入当前模型身份前缀（`You are a coding agent powered by the {{model}} model.`），`agent-instructions` 自动读取工作区 `AGENTS.md`（上限 64KB），外加 `time-context` 时间段与动态环境快照。这正是 [Minimal 模式](./03-minimal-mode.md) 做减法前的完整起点。

**选型提示**：日常写业务代码、排查 Bug、整理文档，甚至让 Agent 写个临时脚本批量改几十个文件，直接选 Standard 就够了。正如界面内置指南所提醒的——**“标准模式也能编写脚本、批量处理文件；PTC 改变的是工具调用方式，批量任务并不必须使用 PTC。”**
