# 03 · Minimal 模式：清空预设指令只留一句提示词和持久终端，专做对照实验基线

> **🔥 Minimal vs Standard · 一眼差异高亮（`24 - 21 + 1 = 4` 顶层行：持久终端替换 2 行 + 净砍 19 行）**
> - **🟢 独有替换（+1 隔离组 / 5 子行）**：新增 `persistent-shell`（`isolate: terminals`），把 Standard 的**无状态单次子进程** `tool-bash` / `tool-pwsh`（2 行）整体替换为**跨步保活的持久 PTY 终端**（`cd` 与环境变量跨轮存活，超时 300s）。
> - **🟡 彻底改写与收窄（~2 行）**：① `persona` 改为一句英文 `You are a helpful software engineer assistant.` + `complete: true` + `includeRuntimeContext: false`（但未覆写宿主 `working-directory-context`，所以**保留必需 cwd**）；② `tool-fs` 把 `read`/`write`/`edit`（连带 `apply_patch`）全设为 `false`，**仅留 `readImage: true`**。
> - **🔴 净砍脚手架（-19 顶层行 + 组内 `tool-result-pruner`）**：`tool-fs-search`、`tool-document`、`tool-web`（无联网）、`tool-jobs`（4 行）+ 与 Chat 完全相同的规范/时间/技能（4 行）、长任务/定时/交互（7 行 + 裁剪器）、委派与宿主自扩展（4 行）。
> - **⚪ 保留底线（=1 行 + 沙箱）**：基础压缩隔离组（`compaction-basic` + `/compact`，无 `tool-result-pruner`）与底层沙箱审批；因不设工具白名单，macOS/Windows 默认开 `ui-cua` 时仍会由宿主附加 `cua_run_code`。

![静态配置差分：Minimal 模式 vs Standard 模式逐项精确对照](./figures/minimal-vs-standard.svg)

[`minimal.patch.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/bundle/web-app/presets/minimal.patch.yml) 是面向编码对照实验的一份极简声明（仅次于纯聊天预设 `chat.patch.yml` 的长度）。它存在的目的非常纯粹：**把 DSH 平时给模型配齐的工程脚手架（角色指令、仓库 `AGENTS.md`、三十多个专用工具、计划与子智能体、联网工具）几乎全部卸掉，看“同一个模型 + 一句基础提示词 + 一个持久终端”的裸表现到底如何。**

[`apps/web/tests/minimal-preset.snapshot.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/apps/web/tests/minimal-preset.snapshot.ts) 与 [`apps/cli/tests/web-agent-presets.e2e.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/apps/cli/tests/web-agent-presets.e2e.ts) 在关闭 `ui-cua` 的纯净测试基线下把它的对外契约钉死为：

```yaml
# 发给模型的完整系统提示词（一字不差）：
prompt: "You are a helpful software engineer assistant."

# 预设声明的全部基础工具（仅 2 个，Windows 下 bash 自动换为 pwsh；无 tool-web）：
tools: ["bash", "read_image"]

# /goal 命令不可用，但保留基础上下文压缩（自动压缩 + /compact）
```

> **提示（macOS / Windows 默认开启桌面操控时）**：由于宿主层的 `ui-cua` 默认 `enabled: true` 且会为非 `ptc` 预设的 Agent 动态挂载 `cua_run_code`，在 macOS/Windows 日常界面里直接开 Minimal 时，工具表里还会出现宿主层附加的 `cua_run_code`；若要复现纯净 2 工具 RL/A-B 对照实验，请在设置或 profile 补丁中关闭 `ui-cua`（`enabled: false`）。

![运行时机制：Minimal 模式的提示词剥离哨兵实证、持久终端状态保持与对照实验用法](./figures/minimal-strip.svg)

---

## 一、`complete: true` 把提示词栈剥得有多干净？

Minimal 最核心的机制不在删工具，而在 `dsh-persona` 那三行配置（实现见 [`packages/preset/persona/src/index.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/persona/src/index.ts)）：

```yaml
- id: persona
  name: '@deepseek-ai/dsh-persona'
  config:
    prefix: You are a helpful software engineer assistant.
    complete: true
    includeRuntimeContext: false
```

这两枚布尔开关配合预设列表的减法，一口气清掉了三层常规上下文输入：

1. **`complete: true` 一句话独占系统提示词，排斥一切其他段落**
   在常规模式下，系统提示词是由部署人设前缀、内置工具与工作流指南、插件扩展段落以及人设后缀按顺序拼接而成的。一旦开启 `complete: true`，这句 `prefix` 就直接成为最终系统提示词全文，其余所有段落统统被屏蔽。为了防止未来有人破坏这条约束，`minimal-preset.snapshot.ts` 专门在测试前向全局注册了一段 `"THIS TEXT MUST NOT REACH THE MODEL."` 哨兵文本，然后断言模型实际收到的系统提示词依然只有那一句 `"You are a helpful software engineer assistant."`。
2. **不挂载 `agent-instructions`，仓库 `AGENTS.md` 不进上下文**
   即便当前工作区根目录躺着写满规矩的 `AGENTS.md`，Minimal 模式也不会自动去读它，模型要了解项目规范只能自己跑命令去看。
3. **`includeRuntimeContext: false` 屏蔽可选动态环境快照，但保留必需的 cwd 提醒**
   它会调用 `ctx.systemPrompt.suppressRuntimeContext()`（见 [`system-prompt` README](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/core/system-prompt/README.md)），关掉平台、系统等所有可选的动态环境信息；与 `chat` 预设不同，Minimal **没有**覆盖宿主层的 `working-directory-context`（其 `required` 保持默认的 `true`），因此当前工作目录提醒（`Current working directory: "..."`）仍作为最小必需上下文保留。注意工具的 JSON Schema 独立于提示词段落，保留的 2 个基础工具定义照常发给模型。

---

## 二、为什么把终端换成“持久”的？上下文压缩和沙箱还在吗？

把 `read` / `edit` / `write` / `apply_patch` / `glob` / `grep`、后台作业、技能、计划模式、待办清单、子智能体和 `tool-web` 联网工具全拿掉之后，Minimal 做了两处关键安排保证基础任务能跑完：

1. **用持久 PTY 终端接管跨步状态（`isolate: terminals`）**
   Standard 模式的 `bash` 是单次无状态的（每次命令启动新进程），因为跨步记忆有 `todo_write`、`/goal` 等专用设施兜着；Minimal 把这些外围辅助全拆了，改挂一套放在 `isolate: terminals` 隔离组里的持久 PTY 终端（`dsh-terminal` + `dsh-terminal-bash` + `dsh-tool-bash-persistent`，超时 `300,000 ms`；Windows 下底层的 `dsh-terminal-bash` 通过 `shellDialect: pwsh` 切换方言并配 `dsh-tool-pwsh-persistent`，暴露工具名 `pwsh`）。文件工具组只保留 `readImage: true`（`read`/`write`/`edit` 全部 `false`，`applyPatch` 随 `edit` 一并关闭）。
   快照测试直接验证了跨步存活：第 1 次调 `bash` 执行 `cd persistent-state && export DSH_MINIMAL_STATE=PERSISTED`，第 2 次调 `bash` 直接读回 `PERSISTED:{{cwd}}/persistent-state`——工作目录和环境变量一直活着。
2. **保留基础上下文压缩，且安全沙箱与审批寸步不让**
   Minimal 依然挂载了独立的 `isolate: compaction` 组（`compaction-basic` + `/compact` 命令）：当终端输出把上下文顶到阈值时会自动压缩早期历史，Agent 空闲时也可以手动输入 `/compact` 压缩（录制快照有完整用例覆盖手动与压力自动压缩）。同时，没有了 `edit` 工具的“先读后改”防呆，不代表脱离了安全管控——持久终端里执行的每一条命令依然照走 `ctx.tools` 管道、文件沙箱与越权审批。

---

## 三、什么时候选 Minimal？别踩什么误区？

- **正确用法：做干净的 A/B 对照实验（或强化学习对齐基线）**
  想评估某个新模型到底强了多少，或者验证你在 `AGENTS.md` / 自定义技能里写的规则究竟有没有正收益，最准的办法就是按照官方指南说的：**把模型、权限设置、任务提示词、工作区起始状态（以及是否启用 `ui-cua`）全部固定住**，分别用 Standard 和 Minimal 各跑一遍同一个修 Bug 任务，直接对比两边的完成情况、终端折腾次数和最终代码改动。
- **最常见的误区：以为“极简模式 = 新手简单模式”**
  恰恰相反！界面指南专门提醒：**“缺少管理长任务的内置辅助能力；工具少，不代表对新手更容易。”** 遇到跨多文件的复杂重构时，没有搜索工具防刷屏、没有待办进度条、没有先读后改保护，模型但凡跑一条输出过猛的终端命令就容易迷失方向。纯问答和轻度查资料请选 **[Chat 模式](./01b-chat-mode.md)**，日常编码干活请老老实实用 **[Standard 模式](./01-standard-mode.md)**。

---

[← 上一篇：02 · PTC 模式](./02-ptc-mode.md) · [返回总览 `answer.md`](./answer.md) · [下一篇：04 · Creator 模式 →](./04-creator-mode.md)
