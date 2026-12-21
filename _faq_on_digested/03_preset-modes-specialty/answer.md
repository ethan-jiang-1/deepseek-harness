# Answer 03 · 五个内置预设全解：定义位置、本质差异、Creator 懂 DSH 的真相与硬核底层

> **先用四句话把全篇讲透（由浅入深）**：
> 1. **同一辆底盘，换五套声明式上装**：Standard / Chat / PTC / Minimal / Creator 不是五套硬编码 Agent 引擎，而是跑在同一套宿主底座之上的 **五份 YAML 补丁**（唯一手写源在 [`packages/bundle/web-app/presets/`](https://github.com/deepseek-ai/deepseek-harness/tree/master/packages/bundle/web-app/presets)，另有一份自动生成的 SDK 同步副本），且内置 YAML **故意不写 `name`/`description`** 以走 8 语种字典。
> 2. **以 Standard（24 顶层行）为锚点，其余四模式一眼看穿**：**Chat** 砍掉 21 行并挂白名单 `[web_search, web_fetch]`；**PTC** 98% 逐字节相同，仅换根 `tool-registry-ptc` 把工具折进 `run_code`；**Minimal** 移出 21 行换上持久 PTY 终端做裸测；**Creator** 相对 Standard 只改了 **5 处极小差分**。
> 3. **最反直觉的 Creator 真相**：让 Agent 懂 DSH 的三件重装备（`cordis_inspect`、`dsh-doc`/`dsh-upgrade-plugin`、条件 `plugin_manager`）**Standard 本来就全配齐了**；Creator 真正胜在“减噪聚焦 + 背后四层渐进披露知识底座”（Host `harness-dev-context` + 17 篇技能参考/2 套模板 + 1.64 MB 编译期预生成 API/Slot 目录 + 审批落盘与后台造包工厂）。
> 4. **硬核底盘藏在四条源码不变量里**：`[EntryGroup.key] = true` 延迟 `!!js` 求值、`Generation` 多代引用计数实现热切不断老会话、`dsh-scope` 一张 `WeakMap` 驱动双向作用域链，以及挂载时扫描 `ctx.reflect.store` 的 `leakedServices()` 防泄露门禁。

![五个内置模式总览：共享同一套宿主底座，五份声明式补丁拼出五种性格](./figures/four-modes-overview.svg)

---

## 一、预设到底定义在哪？YAML 里写了什么、故意没写什么？

很多人第一次找 preset，会直接去 YAML 里搜 `"Creator mode"` 或 `"创造模式"`，结果什么都搜不到——因为 DSH 把**配置组装**和**界面展示名**刻意拆开了。

![Preset 定义全景：双份 YAML、Host/Preset 两平面分工与显示名路由](./figures/preset-anatomy-and-planes.svg)

### 1. 唯一手写事实源 + 一份自动生成的 SDK 同步副本

仓库里能搜到两处各 5 份 `*.patch.yml`，它们不是两套独立配置，而是**一主一从的生成关系**：

- **唯一手写事实源（Web / Desktop 消费）**：[`packages/bundle/web-app/presets/`](https://github.com/deepseek-ai/deepseek-harness/tree/master/packages/bundle/web-app/presets) 下的五份文件，由 [`packages/bundle/web-app/package.json`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/bundle/web-app/package.json#L52-L64) 的 `dsh.bundle.patch` 按顺序挂在 `cordis.patch.yml` 和 `cua.patch.yml` 之后：
  - [`standard.patch.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/bundle/web-app/presets/standard.patch.yml)（`order: 1`，136 行）
  - [`chat.patch.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/bundle/web-app/presets/chat.patch.yml)（`order: 2`，41 行，最短）
  - [`ptc.patch.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/bundle/web-app/presets/ptc.patch.yml)（`order: 3`，138 行）
  - [`minimal.patch.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/bundle/web-app/presets/minimal.patch.yml)（`order: 4`，78 行）
  - [`cordis.patch.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/bundle/web-app/presets/cordis.patch.yml)（`order: 5`，139 行，即 Creator 模式）
- **逐字节同步的生成副本（无界面 SDK 多模式消费）**：[`packages/bundle/sdk-preset/presets/`](https://github.com/deepseek-ai/deepseek-harness/tree/master/packages/bundle/sdk-preset/presets) 下的 5 份同名文件，由 [`scripts/gen-sdk-preset-patches.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/gen-sdk-preset-patches.ts) 生成（仅在首行加 `# Generated from ...` 注释，正文逐字一致），并由 CI 门禁 `pnpm run verify-sdk-preset-patches` 防止漂移。

### 2. 反直觉设计：YAML 支持写 `name`，但五份内置 YAML 故意都不写

打开预设声明插件 [`packages/preset/agent-preset/src/index.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset/src/index.ts#L12-L29)，它的真实配置 Schema 只有 5 个顶层字段：

```yaml
- insert:
    - id: preset-code-review              # Cordis Loader 行 ID（惯例 preset-<id>）
      name: '@deepseek-ai/dsh-agent-preset'
      config:
        id: code-review                   # 必填：会话日志与代码里使用的唯一标识
        name: Code Review                 # 可选：展示名（内置 5 份故意省略！）
        description: Read-only reviewer.  # 可选：一句话说明（内置 5 份故意省略！）
        order: 10                         # 可选：下拉框排序位次（内置占 1..5）
        plugins:                          # 必填：普通的 Cordis 插件行列表（可含 group/isolate/!!js）
          - id: persona
            name: '@deepseek-ai/dsh-persona'
            config:
              prefix: You are a code reviewer powered by {{model}}.
          - id: tool-fs
            name: '@deepseek-ai/dsh-tool-fs'
```

为什么内置的 5 份 YAML **全都只写 `id`、`order`、`plugins`，故意不写 `name` 和 `description`**？答案在共享折叠函数 [`packages/preset/agent-preset-registry/src/display.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/src/display.ts#L17-L51)：

- **未写 `name` 且 `id` 命中内置 5 键（`standard` / `chat` / `ptc` / `minimal` / `cordis`）**：`isBuiltInPreset()` 返回 `true`，前端界面按 8 国语言字典（[`locales.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/client/ui-agent-preset/src/client/locales.ts#L61-L141)）动态渲染名字与说明（例如 `cordis` 在中文里显示「创造模式」、英文里显示 `Creator mode`）；
- **一旦 YAML 里显式写了 `name`**：DSH 立刻认定这是**用户自定义或显式覆写的预设**——原样展示你写的 `name`/`description` 绝不擅自翻译，而且**不会**被通用设置里的 Coding Tools 开关隐藏。

### 3. Host Plane 先“腾位置”，Preset Plane 再“接管”

在加载五份预设 YAML 之前，[`packages/bundle/web-app/cordis.patch.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/bundle/web-app/cordis.patch.yml#L592-L714) 先做了一件关键动作：把 `dsh-base` 原本进程级挂载的 **22 行** Agent 面向插件（终端、文件、搜索、技能、目标、计划、压缩、子智能体、联网、`tool-plugin-manager` 等）全部**显式设为 `disabled: true`**（故意“禁用而不删除”，防止以后重排层序时悄悄复活；`sdk-preset` 侧还会再多禁用 `sdk-app` 挂载的 6 行，共 **28 行**），然后再启用 `agent-preset-registry`（`default: standard`）。

与此同时，**进程级共享服务一律留在 Host Plane**：`agent-loop`、`session`、`sandboxPolicy`、`approval`、`shell-env`、`tasks`、`goals`、`token-meter`、`subagents` 注册表底座、`skill` 注册表底座、`cordis-host-runner`、`harness-dev-context`、`office-kit` / `skill-office`、`ui-cua` 等——它们要么被宿主侧直接注入，要么写入进程级投影表，放在预设隔离域里会导致跨会话状态失真（设计依据见 [Host-plane 归属决策记录](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/implemented/architecture/2026-08-10-host-plane-ownership-after-presets.md)）。

---

## 二、根本差异横评：别只数工具个数，看这四条分水岭

把五个内置预设放在一起对比，表面上是工具数量不同，本质上它们在**四条结构性分水岭**上各走各路：

1. **工作对象分水岭**：处理用户的代码与文件（Standard / PTC / Minimal） vs 纯聊天与网页资料（Chat） vs **改造 DSH 宿主自身**（Creator）；
2. **工具调度范式分水岭**：逐次原生 JSON 工具调用（Standard / Minimal / Creator） vs 原生注册表硬白名单截断（Chat） vs **替换根注册表为 `run_code` + `.d.ts` 代码沙盒批量聚合**（PTC）；
3. **提示词控制权分水岭**：增量拼接满配栈，接收 `AGENTS.md` + `harness-dev-context` + 环境快照（Standard / PTC / Creator） vs `complete: true` + `includeRuntimeContext: false` 彻底清场（Chat 连工作目录行都设成 `required: false`，Minimal 保留必需 cwd）；
4. **终端与状态模型分水岭**：无终端（Chat） vs 无状态单次子进程 `bash`/`pwsh`（Standard / PTC / Creator） vs **跨步保留目录与环境变量的持久 PTY 终端 `isolate: terminals`**（Minimal）。

按 `order 1..5` 的全维度横向对照：

| 对比维度 | Standard（`standard`，order 1） | Chat（`chat`，order 2） | PTC（`ptc`，order 3） | Minimal（`minimal`，order 4） | Creator（`cordis`，order 5） |
|---|---|---|---|---|---|
| **一句话定位** | **绝大多数任务的默认起点**（改代码、排错、脚本批处理都够用） | **日常纯对话与联网查资料**（不碰本地文件、终端与桌面操控） | **批量读几十上百份文件/日志后做筛选、去重、统计、汇总** | **固定模型与工作区，测裸模型能力 vs Harness 加成** | **通过对话直接为 DSH 写插件、改 UI 或造新预设** |
| **YAML 长度** | 136 行 | **41 行**（最轻） | 138 行 | 78 行 | 139 行（与 Standard 仅 5 处实质差分） |
| **工具调度与冷启动表** | 原生调用；冷启动 **33** 项（无搜索 **32**；默认 `ui-cua` **+1 `cua_run_code`**；Desktop 主运行时 **+1 `load_workspace_dependencies`**）；按需披露 Plan/Document/Team/MCP | **`tool-registry-native` 硬白名单**：仅 `web_search`（凭证就绪时）+ `web_fetch`；连宿主层 `cua_run_code` 一并截断 | **替换根为 `tool-registry-ptc`**：发给模型的工具表**只剩 1 个 `run_code`**，其余转为提示词 `.d.ts` SDK；省略 `cordis_inspect` | 预设仅声明 **2 项**：持久 `bash`/`pwsh` + `read_image`（无 `tool-web`；macOS/Windows 默认开 `ui-cua` 时另注 `cua_run_code`） | 原生调用，与 Standard 几乎一致：**省略 `tool-document`**，保留只读 `cordis_inspect`、条件 `plugin_manager` 并**放开条件 `plugin_market`** |
| **系统提示词策略** | `{{model}}` 编码人设 + `AGENTS.md`（≤64KB）+ `harness-dev-context` + 时间/环境快照 | **`complete: true` 一句中文人设** + `includeRuntimeContext: false` + `working-directory-context`（`required: false`），屏蔽一切其他段落 | 同 Standard + 自动生成按字典序稳定的 `tools:ptc-only` 与 `.d.ts` SDK | **`complete: true` 一句英文人设** + `includeRuntimeContext: false`（不读 `AGENTS.md`、不接 `harness-dev-context`，保留必需 cwd） | Standard 人设末尾仅加 **1 句 53 字节** `"You help the user customize DeepSeek Harness itself."` + 其余满配段落 |
| **终端执行形态** | 单次独立子进程（`tool-bash` / `tool-pwsh`） | 无终端 | 同 Standard（经脚本 `tools.bash`/`tools.pwsh` 子调用） | **跨步保活的持久 PTY 终端**（`isolate: terminals`，超时 300s） | 同 Standard |
| **长任务、压缩与编排** | `/goal`、`/plan`、`todo_write`、定时调度、压缩 + 8192 字符裁剪、`subagent`×2 + `workflow` | **仅保留基础压缩**（自动 + `/compact`）与 `latest-reminder` | 同 Standard，但**显式禁用 `workflow-ptc` 与 `tool-workflow`**（避免与 `run_code` 重叠） | **仅保留基础压缩**（自动 + `/compact`），无目标/计划/待办/委派 | 同 Standard（`workflow` 可用） |
| **技能（Skills）** | 本地/全局技能 + 随包 **`dsh-doc`** 与 **`dsh-upgrade-plugin`** + 办公/推荐技能 | 无（不挂 `tool-skill`） | 同 Standard（同样挂载 `dsh-doc` 与 `dsh-upgrade-plugin`） | 无（不挂 `tool-skill`） | 同 Standard 挂 `dsh-doc` + `dsh-upgrade-plugin`，**显式排除** `[official-plugins, personalized-pages]` |
| **与 `ui-cua` 联动** | 宿主附加独立 `cua_run_code` + `computer-use` 技能 | **被白名单硬截断**，不可见 | 原生提供方声明 `agentPreset: ptc`，直接以 **`tools.cua`** 绑定进 `run_code` 持久运行时 | 宿主附加 `cua_run_code`（做纯净 2 工具实验需手动关 `ui-cua`） | 同 Standard（附加 `cua_run_code`） |

### 以 Standard 为锚点：其余四个模式逐一醒目对照（各配专属 Diff 图）

把 **`Standard`（`order: 1`，136 行，24 个顶层插件行）** 当作唯一基准锚点，另外四个模式各自到底动了哪几刀，下面按 `order 2..5` 逐一高亮标出并配 1 对 1 对照图（色码统一：**🟢 新增/放开 · 🟡 改写/替换 · 🔴 砍掉/禁用 · ⚪ 关键保留**）：

#### 1. Chat（`order: 2`，41 行，6 顶层行） vs Standard —— 一刀切为“纯网页对话 + 联网检索”

> **🔥 Chat vs Standard 核心差异（`24 - 21 + 3 = 6` 顶层行）**
> - **🟢 独有新增（+3 行）**：`tool-registry-native` 硬白名单 **`allow: [web_search, web_fetch]`**（连宿主 `cua_run_code`、Team、MCP 一并截断）· `optional-working-directory-context`（`required: false`，不暴露本地路径）· `latest-reminder`（网页端 `<system-reminder>YYYY-MM-DD,星期X,,Web,中文</system-reminder>`）。
> - **🟡 彻底改写（~1 行）**：`persona` 换为一句中文人设 + `complete: true` + `includeRuntimeContext: false`。
> - **🔴 砍掉（-21 顶层行 + 组内 `tool-result-pruner`）**：所有本地终端/文件/文档（6）、规范/时间/技能（4）、长任务/定时/交互（7 + 裁剪器）、委派与宿主自扩展（4）。
> - **⚪ 仅保留（=2 行）**：`tool-web` + 基础压缩（`compaction-basic` + `/compact`）。→ 详看 [`01b · Chat 模式详解`](./01b-chat-mode.md)

![Chat 模式 vs Standard 模式：逐项精确差异对照图](./figures/chat-vs-standard.svg)

#### 2. PTC（`order: 3`，138 行，24 顶层行） vs Standard —— YAML 98% 相同，仅改 3 类实质配置

> **🔥 PTC vs Standard 核心差异（`24 - 1 + 1 = 24` 顶层行，仅 3 类实质改动）**
> - **🟢 核心换根新增（+1 行）**：挂入 **`tool-registry-ptc`** 替换该 Scope 根注册表 → 工具表从 33+ 个 JSON 折叠为**唯一 1 个 `run_code`** + `.d.ts` SDK（`inspect(...values)` 回传汇总）；且开启 `ui-cua` 时直接把原生 **`tools.cua`** 绑定进 `run_code`。
> - **🟡 显式禁用防重叠（~2 组内子行）**：`delegation` 组内的 `workflow-ptc` 与 `tool-workflow` 改为 **`disabled: true`**。
> - **🔴 省略不挂（-1 行）**：去掉 `tool-cordis`（无 `cordis_inspect`）。
> - **⚪ 98% 原样保留**：人设、`AGENTS.md`、全部底层工具、`dsh-doc` 技能、条件 `plugin_manager`、3 个 `isolate` 组与 `subagent`×2 均逐字节一致。→ 详看 [`02 · PTC 模式详解`](./02-ptc-mode.md)

![PTC 模式 vs Standard 模式：逐项精确差异对照图](./figures/ptc-vs-standard.svg)

#### 3. Minimal（`order: 4`，78 行，4 顶层行） vs Standard —— 移出 21 行换持久 PTY 终端做 A/B 裸测

> **🔥 Minimal vs Standard 核心差异（`24 - 21 + 1 = 4` 顶层行：终端替换 2 行 + 净砍 19 行）**
> - **🟢 独有替换（+1 隔离组 / 5 子行）**：新增 **`persistent-shell`（`isolate: terminals`）**，用**跨步保活的持久 PTY 终端**（300s 超时，`cd`/`export` 存活）整体替代 Standard 的单次 `tool-bash` / `tool-pwsh`（2 行）。
> - **🟡 改写与收窄（~2 行）**：`persona` 改为一句英文 + `complete: true` + `includeRuntimeContext: false`（与 Chat 不同，**保留宿主必需 cwd**）；`tool-fs` 关闭 `read`/`write`/`edit`/`apply_patch`，**仅留 `readImage: true`**。
> - **🔴 净砍脚手架（-19 顶层行 + 组内 `tool-result-pruner`）**：`tool-fs-search`、`tool-document`、`tool-web`（无联网）、`tool-jobs`（4）+ 与 Chat 完全相同的规范/时间/技能（4）、长任务/定时/交互（7 + 裁剪器）、委派与宿主自扩展（4）。
> - **⚪ 保留底线（=1 行 + 沙箱）**：基础压缩（无 `tool-result-pruner`）+ 底层沙箱审批（做纯净 2 工具实验需手动关 `ui-cua`）。→ 详看 [`03 · Minimal 模式详解`](./03-minimal-mode.md)

![Minimal 模式 vs Standard 模式：逐项精确差异对照图](./figures/minimal-vs-standard.svg)

#### 4. Creator（`id: cordis`，`order: 5`，139 行，23 顶层行） vs Standard —— 重装备本就在 Standard，仅改 5 处聚焦造插件

> **🔥 Creator vs Standard 核心差异（`24 - 1 = 23` 顶层行，全量仅 5 处差分）**
> - **🟢 新增与放开（+3 处）**：`persona.prefix` 末尾**仅多 1 句 53 字节** `"You help the user customize DeepSeek Harness itself."`（由 [`creator-persona.e2e.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/apps/web/tests/creator-persona.e2e.ts#L39-L47) 锁死增量）· `tool-plugin-market` 改为条件启用 **`!!js "!ctx.get('profileContext')"`**（且软等可选市场包）· `id: cordis` 接通前端 3 处直达按钮（设置页、插件页、[`ui-entry-customization`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/client/ui-entry-customization/src/client/index.ts#L50) More 菜单）+ 后台造包工厂。
> - **🟡 技能反做减法（~1 处）**：`tool-skill` 新增 **`excludedSkills: [official-plugins, personalized-pages]`**，屏蔽日常消费推荐卡片，避免写插件时分心。
> - **🔴 省略不挂（-1 行）**：去掉 `tool-document`（Office 工具）。
> - **⚪ 共享核心重装备（并非 Creator 独有！）**：`cordis_inspect`、`dsh-doc`/`dsh-upgrade-plugin`、条件 `plugin_manager`、全部常规编码工具与 `workflow` 均与 Standard 共享。→ 详看 [`04 · Creator 模式深度拆解`](./04-creator-mode.md)

![Creator 模式内幕：相对 Standard 仅 5 处 YAML 差分 + 背后四层 DSH 知识栈](./figures/creator-diff-and-knowledge-stack.svg)

---

## 三、Creator 为什么对 DSH 如数家珍？四层渐进披露知识底座与后台工厂

看完上面第 4 张图就会发现一个反直觉事实：**Creator 在 YAML 里根本没塞几万字内部手册，也没独占神秘工具**——它之所以能精准查出活体 Service 签名、152 个前端 Slot、打包进 `app.asar` 的文档路径并把插件安全装进 profile，靠的是**平时几乎零开销、用时按需拉取的四层知识基础设施**（完整拆解见 [`04-creator-mode.md`](./04-creator-mode.md)）：

| 知识层 | 载体与源码落点 | 怎么喂给模型（为什么省 Token 又准确） |
|---|---|---|
| **L1 · Host 隐形助攻** | [`harness-dev-context`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/context/harness-dev-context/src/index.ts#L140-L190)（装在 `web-app` Host 层） | 自动向非 `complete: true` 预设注入当前 DSH checkout 路径、Web GUI URL 与客户端 HMR 前提；**刻意把易变的路径/URL 放进动态 runtime context 而非 system prompt 正文**，跨端口或切换目录不击穿 KV-Cache |
| **L2 · 随包按需技能** | [`@deepseek-ai/dsh-agent-preset/skills/`](https://github.com/deepseek-ai/deepseek-harness/tree/master/packages/preset/agent-preset/skills) | 首轮仅挂极短目录摘要；触发后再按需加载 **`dsh-doc`**（[`SKILL.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset/skills/dsh-doc/SKILL.md) 约 4.9KB，低于 8,192 字符裁剪线）+ **17 篇 `references/*.md`** + **2 套可拷贝模板**（`templates/decoration/` UI 插件 & `templates/mcp/` MCP 包），另配升级排障技能 **`dsh-upgrade-plugin`** |
| **L3 · 1.64 MB 编译期目录 + 活体探查** | [`cordis_inspect`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/extensions/tool-cordis/src/index.ts) ← `cordis-host-runner` & `cordis-client-runner` | 单一只读工具覆盖 **10 个 Provider**：**Host 侧 5 个**（`Service` 139 项 + `Event` 107 非内部项 ← **1.08 MB `api-catalog.ts`**，`Config` 活体 Loader Schema，`Runtime` 运行版本，`Tool` 当前工具表）+ **Client 侧 5 个**（`Slots` **152 个 UI 槽位契约** ← **475 KB `slot-catalog.ts`**，`Service` 8 项 + `Event` 4 项 ← **82 KB `api-catalog.ts`**，`Builtin` 5 个闭包符号，`Theme` 实时 Token） |
| **L4 · 审批落盘与回读验收** | [`plugin_manager`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/boot/plugin-manager/src/tools.ts#L86-L160) + `plugin_market` | 8 种持久化动作，**每次调用强制走 `danger-full-access` 单次审批**（不放宽会话权限），返回权威 `application`（`applied` / `restart-required` / `overridden` / `failed`）与 `nextStep`，安装后回到 `cordis_inspect` 验证真生效 |

**容易漏掉的隐藏联动（后台自动造包工厂）**：即便你在 **Standard** 会话里工作，只要点击了回答末尾的「创建个性化页面」推荐卡片，[`creation-recommendations`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/extensions/creation-recommendations/src/index.ts#L273-L325) 就会在后台以 `agentPreset: 'cordis'` + 结构化输出约束 `{ ready: boolean }` 拉起一个专门的 Creator 子智能体来生成并构建插件包，完成后由宿主 `validateGeneratedBundle()` 验收再安全安装到当前 profile。

---

## 四、你可能没考虑到的 5 个隐藏细节与硬边界

只读 YAML 很容易漏掉这五件事，但在实际开发、排查或发版时它们经常是关键坑点：

1. **三组最容易看串的命名**：
   - **`Agent preset` vs `Runtime profile`**：前者是**会话级**模式（`standard`/`chat`/`ptc`/`minimal`/`cordis`，同进程可并发多开），后者是**进程级**启动树（`web`/`headless`/`desktop`/`sdk-preset`，见 [`app-boot`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/boot/app-boot/README.md)）；
   - **`minimal` 预设 vs `sdk-minimal` profile**：前者是 Web/Desktop 里做 A/B 对照的极简会话模式，后者是给外部 JSON-RPC 嵌入的精简进程启动树，毫无包含关系；
   - **`Creator mode` vs `cordis`**：前者是界面展示名，后者才是配置与日志里的真实 ID（`id: cordis`）。
2. **Electron Desktop 的 `app.asar` 技能读取陷阱**：
   在打包后的桌面端，`@deepseek-ai/dsh-agent-preset/skills/` 与内置文档全部躺在 `app.asar` 归档里。原生 `ls`、`cat`、`cp`、`glob`/`grep` 工具以及系统 `PATH` 里的普通 `node` **都打不开 `app.asar`**！[`dsh-doc/references/locate-docs.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset/skills/dsh-doc/references/locate-docs.md#L23-L35) 明确约束 Agent：必须用 Host 的 `read` 工具直接读，或通过 `ELECTRON_RUN_AS_NODE=1 "$DSH_NODE_EXECUTABLE"` 做受限目录枚举。
3. **前端显隐两道门控与“只读查看 + 对话创建”**：
   - 关闭 **Developer tools** 会隐藏模式选择入口并清空未发出的暂存模式选择；
   - 关闭 **Coding Tools** 会隐藏内置的 `ptc` 和 `minimal`（见 [`requiresCodingTools`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/client/ui-agent-preset/src/client/settings-store.ts#L49-L55)），并把已保存的默认自动重置回 `standard`——但注意它只判断 `isBuiltInPreset(preset)`，**只要你的自定义预设写了 `name`，就不受这个隐藏影响**；
   - 设置页的预设查看器通过 `agentPresets.read` 渲染 YAML，**严格只读**；要新增或覆写预设，统一以安装新 bundle patch 的方式落入当前 profile，绝不原地篡改内置文件。
4. **Preset 绝对不是安全沙箱**：
   架构记录明文强调 *Presets do not provide a security sandbox*。在预设里删掉 `write` 工具，拦不住模型在 `bash` 里 `cat > file`；真正的读写边界和越权拦截永远归底层 `sandboxPolicy` 与 `approval` 审批门管。
5. **会话一旦在已记录预设下开聊即锁死，且“裸 Agent”静默无工具**：
   新建会话只能在首轮发送前切换预设（未记录预设的导入旧会话允许在续发前切一次），首轮一启动顶部模式标签即变为只读，保证提示词前缀与工具缓存稳定；另外，没有显式调用 `mount()` 或 `composeFrom()` 的裸 Agent 不会报错，只会看到一张空工具表（见 [Host-plane 归属记录](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/implemented/architecture/2026-08-10-host-plane-ownership-after-presets.md)）。

---

## 五、硬核速览：压轴的四条运行时源码不变量

如果你想不止于“会选、会配”，而是看懂 DSH 怎么把**声明式多预设 + 零中断热更新 + 零串台隔离**写得滴水不漏，下面四块源码精华都在压轴分篇 [`05 · 硬核底层：运行时源码全景解剖`](./05-hardcore-runtime-internals.md) 里有逐行拆解：

![硬核底层：EntryGroup 延迟求值、Generation 多代热切、Scope 双向链与防泄露审计](./figures/preset-runtime-internals.svg)

1. **`static readonly [EntryGroup.key] = true` 延迟 `!!js` 求值**（[`agent-preset/src/index.ts#L15`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset/src/index.ts#L15) + [`vendor/loader/src/index.ts#L129`](https://github.com/deepseek-ai/deepseek-harness/blob/master/vendor/loader/src/index.ts#L129)）：
   Loader 在处理 `internal/config` 时，只要检测到插件类挂了 `EntryGroup.key`，就直接原样放行 `config` 不做插值。因此预设 YAML 子列表里的 `!!js process.platform === 'win32'` 和 `!!js "!ctx.get('profileContext')"` 不会被过早求值，而是完好保存到内存 `PresetTree` 真正激活对应子行时才执行。
2. **`leakedServices()` 符号表防泄露门禁**（[`mount.ts#L69-L83`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/src/mount.ts#L69-L83)）：
   `mountPreset()` 挂载完子插件树后，会遍历 `ctx.reflect.store` 的全部自有 Symbol，用**对象身份**（`withinFiber`，刻意不用会跨 root 撞号的 `uid`）反查哪些服务是本预设子树发布的，再核对 `rootIsolate[impl.name] === key`——一旦发现某预设插件忘了包 `isolate` 组把服务泄露到了全局根域，立刻抛错 `Preset services require isolate realms` 拒绝挂载，彻底消灭静默串台。
3. **`Generation` 多代共存与引用计数热切**（[`agent-preset-registry/src/index.ts#L123-L194`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/src/index.ts#L123-L194)）：
   编辑预设触发热更新时，注册表把旧修订版标为 `retired = true` 并为新定义创建新 `Generation`（独立 `Scope` + `PresetTree`）。正在跑的老会话及通过 `composeFrom()` 派生的子智能体依然钉在旧修订版上（`users > 0`），新会话自动加入新修订版；直到最后一个老会话释放归零，`collect()` 才销毁旧子树。
4. **`dsh-scope` 双向链与 `agent-preset/locked` 日志状态机**（[`scope/src/index.ts#L39-L185`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/core/scope/src/index.ts#L39-L185) + [`session.ts#L43-L76`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/src/session.ts#L43-L76)）：
   一张 `WeakMap<ScopeKey, ScopeKey>` 同时支撑**注册视图向下继承**（Chat 的 `tool-registry-native` 白名单与 PTC 的 `tool-registry-ptc` 换根都在这一层就近覆盖）和**`scopeTarget()` 事件向上冒泡**；再配 `agentPresetSelectable` 三态投影（`unrecorded → recorded → started`）与按 `agent.id` 串行化的 `this.switches` Promise 队列，确保 `Model-visible ⟺ logged` 铁律且绝无并发切模式竞态。

---

## 继续阅读

| 你想细看哪一块 | 去哪篇看 |
|---|---|
| Standard 的冷启动 33/34/35 工具怎么分组？哪些按需披露，又为何挡住 `plugin_market`/`mcp_*`/`ralph`？（其余四模式的基准锚点） | [`01 · Standard 模式详解`](./01-standard-mode.md) |
| Chat 如何靠白名单 `allow: [web_search, web_fetch]` 截断本地与 CUA 工具、省略 cwd 并用 `latest-reminder` 复刻网页端对话？ | [`01b · Chat 模式详解`](./01b-chat-mode.md) |
| PTC 怎么靠 `tool-registry-ptc` 把几十次往返压成 1 次？`inspect(...values)`、持久内存运行时与子调用审批怎么配合？ | [`02 · PTC 模式详解`](./02-ptc-mode.md) |
| Minimal 的 `complete: true` 剥离有多彻底？持久 PTY 终端怎么接管跨步状态？怎么做纯净 2 工具 A/B 对照？ | [`03 · Minimal 模式详解`](./03-minimal-mode.md) |
| Creator 逐行 `diff` 细节、四层 DSH 知识基础设施（1.64MB 目录/`app.asar`/`harness-dev-context`）、后台造包工厂与 `danger-full-access` 审批闭环 | [`04 · Creator 模式深度拆解`](./04-creator-mode.md) |
| **硬核压轴**：`EntryGroup.key`、`PresetTree` + `leakedServices()`、`Generation` 热切、`dsh-scope` 双向链、`agent-preset/locked` 状态机与 Host/Preset 划分判据源码解剖 | [`05 · 硬核底层：运行时源码全景解剖`](./05-hardcore-runtime-internals.md) |
| 五份预设补丁、双份生成器、核心机制源码、测试快照与本地一键核验命令全清单 | [`reference.md`](./reference.md) |

> 核验状态见 [核验基线登记](../00-baseline.md)。
