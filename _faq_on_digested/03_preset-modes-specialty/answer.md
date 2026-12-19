# Answer 03 · 五个内置模式：不改一行 Agent 循环，靠五份声明式补丁拼出五种性格

## 一句话结论

Web 与 Desktop 下拉框里的 **Standard / Chat / PTC / Minimal / Creator** 并不是各自硬编码的 Agent 引擎，而是跑在同一套宿主底座（同一个 Agent 循环、同一条权限审批与工具执行管道、同一份会话日志）之上的 **五份声明式会话预设补丁**（[`packages/bundle/web-app/presets/`](https://github.com/deepseek-ai/deepseek-harness/tree/master/packages/bundle/web-app/presets) 下的五份 `*.patch.yml`，按 `order 1..5` 排列）：

- **Standard（标准模式，`order: 1`，日常主力）**：在具备 `profileContext` 且搜索凭证就绪的 Web 组装下，冷启动暴露 **33 个原生工具 Schema**（`31 + glob/grep`；无搜索凭证时 **32** 个；macOS/Windows 默认开启 `ui-cua` 时追加 `cua_run_code` 共 **34** 个并附带 `computer-use` 内置技能；Desktop 配置 `DSH_PRIMARY_RUNTIME` 时再追加 `load_workspace_dependencies` 共 **35** 个），外加按需渐进披露的 `exit_plan_mode`、`document_*`、`team_task_*` 与 MCP 资源工具。含只读宿主探查 `cordis_inspect`、`apply_patch`（跟随 `edit`）、条件 `plugin_manager`、完整身份提示词、`dsh-doc` / `dsh-upgrade-plugin` 内置技能与仓库 `AGENTS.md`，同时刻意关掉 `plugin_market`、外部 `mcp_*` 与 `ralph` 自治循环。
- **Chat（简洁聊天，`order: 2`，纯对话与轻量检索）**：用 `complete: true` 与 `includeRuntimeContext: false` 换上简洁对话人设，并通过 `optional-working-directory-context`（`required: false`）省去日常工作目录提醒；用 `@deepseek-ai/dsh-tool-registry-native` 的硬白名单 `allow: [web_search, web_fetch]` 截断其余一切工具（包括本地 Shell、文件系统与默认开启的 `cua`/`cua_run_code`），只保留联网检索与基础压缩（`/compact`）。
- **PTC（程序化工具调用，`order: 3`，批量聚合利器）**：挂入根工具注册表 `@deepseek-ai/dsh-tool-registry-ptc`，把一摞工具折叠进唯一的 **`run_code`** 入口，其余工具转为提示词里的 `.d.ts` TypeScript SDK；模型写脚本循环调工具并通过 **`inspect(...values)`** 回传精炼汇总（返回值被丢弃），脚本内每次子调用依然逐个走完完整的权限审批与审计日志管道；开启 `ui-cua` 时直接以原生 `cua` 绑定进入 `run_code`。
- **Minimal（极简模式，`order: 4`，模型裸测基线）**：用 `complete: true` 清空预设指令栈，只留一句英文系统提示词与必需的当前工作目录提醒；预设本身仅声明 **2 个基础工具**（持久 PTY 终端 `bash`/`pwsh` + `read_image`，不含 `tool-web`）和基础上下文压缩（`/compact`），用于固定变量做“纯模型 + 终端”与完整 Harness 的 A/B 对照测试（在 macOS/Windows 做纯净 2 工具对照时需关闭默认开启的 `ui-cua`）。
- **Creator（创造模式，`order: 5`，自扩展工坊）**：预设 ID 为 `cordis`，在身份提示词中追加宿主定制意图，省略 `tool-document`，开放只读运行时探查 **`cordis_inspect`**、按 `profileContext` 条件启用的 `plugin_manager` 与 `plugin_market`（市场工具另需安装可选市场扩展包）、以及 `@deepseek-ai/dsh-agent-preset/skills` 下的两份内置技能 **`dsh-doc`**（含 17 篇 `references/`）与 **`dsh-upgrade-plugin`**（同时屏蔽 `official-plugins`、`personalized-pages` 推荐技能），让 Agent 通过对话直接为 DSH 写插件或创建自定义预设模式。

![五个内置模式总览：共享同一套宿主底座，五份声明式补丁在不同维度组装单个会话](./figures/four-modes-overview.svg)

---

## 一、先对号入座：五个模式怎么选？横向差在哪？

按 `packages/bundle/web-app/presets/*.patch.yml` 的 `order` 顺序横向对比五份声明的真实差异：

| 对比维度 | Standard（`standard`，order 1） | Chat（`chat`，order 2） | PTC（`ptc`，order 3） | Minimal（`minimal`，order 4） | Creator（`cordis`，order 5） |
|---|---|---|---|---|---|
| **日常选型一句话** | **绝大多数任务的默认起点**（改代码、查问题、写脚本批处理都够用） | **日常纯对话与联网查资料**（不碰本地终端、文件与桌面控制） | **读几十上百份文件/日志后做筛选、去重、统计、对账** | **固定模型与工作区，测模型裸能力 vs Harness 加成** | **让 Agent 帮写 DSH 插件、加侧栏界面或定制新模式** |
| **发给模型的工具表** | 冷启动 **33** 项（关 `ui-cua`、含搜索；无搜索 **32**；默认 `ui-cua` **+1 `cua_run_code`**；Desktop 主运行时 **+1 `load_workspace_dependencies`**）；另按需披露 Plan/Document/Team/MCP | **仅白名单 2 项**：`web_search`（凭证就绪时）+ `web_fetch`（硬截断 `cua`/`cua_run_code` 与所有本地工具） | **仅 1 个 `run_code`**（其余工具转为提示词 `.d.ts` SDK；省略 `cordis_inspect`；开启 `ui-cua` 时收原生 `cua` 绑定） | 预设基础 **2 项**：持久 `bash`/`pwsh` + `read_image`（无 `tool-web`；开启 `ui-cua` 时宿主另注 `cua_run_code`） | 与 Standard 近似：省 `tool-document`，含只读 `cordis_inspect` 与条件 `plugin_manager` / `plugin_market`（市场服务需可选包） |
| **系统提示词与指令** | `{{model}}` 编码人设 + `AGENTS.md`（≤64KB）+ 时间与完整环境快照 | **仅一句中文人设**（`complete: true` + `includeRuntimeContext: false` + `working-directory-context` `required: false`，不注 cwd） | 同 Standard + 自动生成的 `tools:ptc-only` 与 `.d.ts` SDK | **仅一句英文人设**（`complete: true` + `includeRuntimeContext: false`，不读 `AGENTS.md`，保留必需 cwd） | Standard 人设追加 `"You help the user customize DeepSeek Harness itself."` + `AGENTS.md` + 环境快照 |
| **终端执行形态** | 单次独立子进程（`tool-bash` / `tool-pwsh`） | 无终端 | 同 Standard（经 `tools.bash` / `tools.pwsh` 子调用） | **跨步保持目录与变量的持久 PTY 终端**（`isolate: terminals`） | 同 Standard |
| **长任务推进与压缩** | `/goal`、`/plan`、`todo_write`、定时调度、压缩与长输出裁剪全齐 | **仅保留基础压缩**（自动触发 + `/compact`）与 `latest-reminder` | 同 Standard | **仅保留基础压缩**（自动触发 + `/compact`），无目标/计划/待办/提问 | 同 Standard |
| **委派与工作流编排** | `subagent`×2 + 协作控制（关 `interrupt_agent`）+ `workflow` | 无 | `subagent`×2 与协作控制保留，**显式禁用 `workflow`**（避免与 `run_code` 重叠） | 无 | 同 Standard（`workflow` 可用） |
| **技能（Skills）** | 本地/全局技能 + 内置 **`dsh-doc`** 与 **`dsh-upgrade-plugin`**（开启 `ui-cua` 时另注 `computer-use`） | 无（不挂载 `tool-skill`） | 同 Standard（挂载 `@deepseek-ai/dsh-agent-preset/skills`，含 `dsh-doc` 与 `dsh-upgrade-plugin`） | 无（不挂载 `tool-skill`） | 同 Standard 挂 `dsh-doc`（17 篇 `references/`）与 `dsh-upgrade-plugin`，**显式排除** `official-plugins`、`personalized-pages` |

---

## 二、为什么五份 YAML 就能同进程并存还不串台？

之所以不需要在 Agent 循环里写满 `if (mode === 'ptc')`，靠的是 [`dsh-agent-preset-registry`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/README.md) 与 Cordis 作用域机制的三层配合（设计取舍详见 [声明式预设架构记录](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/archived/architecture/2026-09-18-declarative-agent-presets.md)）：

1. **预设只是普通的会话级插件组，不是进程级开关**
   每份模式在配置里只是一行 `@deepseek-ai/dsh-agent-preset` 插件声明，内部挂着自己的 `plugins` 子列表。新建任务时，注册表为该会话单独创建一个 Cordis `scope` 挂载对应预设，派生的子智能体自动继承同一修订版；而底层的模型连接、权限审批、会话落盘依然共享宿主服务。因此同一个 Web 或 Desktop 进程里完全可以一边跑着 Standard 改业务代码，另一边开着 Chat 查资料、开着 PTC 扫日志、开着 Creator 写插件，彼此工具表和提示词互不干扰。
2. **`isolate` 给有状态服务加了“独立房间锁”**
   补丁里反复出现的 `cordis:group` + `isolate: { planMode | compaction | workflowEngine | terminals }`，作用是给组内服务换上局部作用域标签（见 [`packages/core/scope/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/core/scope/README.md)）：组内插件正常协作，跨组彼此隐身。这保证了切进 `/plan` 计划模式、触发上下文压缩或改持久终端目录时，状态严格关在当前预设作用域里。
3. **界面显隐分层控制，自定义新模式只是一段普通 YAML**
   - 设置里的 **Developer tools（开发者工具）** 控制模式选择入口的整体显隐，关闭时自动清空未发出的暂存模式选择；
   - 通用设置里的 **Coding Tools** 关闭时，新任务选择菜单与设置页卡片列表只显示 `Standard`、`Chat`、`Creator` 与自定义预设，自动隐藏偏硬核的 `PTC` 与 `Minimal`（并将已保存的内置 `PTC`/`Minimal` 默认值重置回 `Standard`）。
   - 想做一套自己的“只读代码审查模式”，无需改任何宿主源码——往当前 profile 装一份声明了 `@deepseek-ai/dsh-agent-preset` 的补丁包即可（也可以直接在设置页点「让 Agent 帮我创建预设模式」拉起 Creator 会话代劳）：

```yaml
- insert:
    - id: preset-code-review
      name: '@deepseek-ai/dsh-agent-preset'
      config:
        id: code-review
        order: 10
        plugins:
          - id: persona
            name: '@deepseek-ai/dsh-persona'
            config:
              prefix: You are a code reviewer powered by {{model}}. Cite file paths and lines before suggesting edits.
          - id: tool-fs
            name: '@deepseek-ai/dsh-tool-fs'
          - id: tool-fs-search
            name: '@deepseek-ai/dsh-tool-fs-search'
```

---

## 三、三组容易看串的名字与两条硬边界

### 1. 先把三组撞车概念分清

| 容易混淆的一对 | 左边是什么 | 右边是什么 |
|---|---|---|
| **`Agent preset` vs `Runtime profile`** | **会话级模式**（如 `standard`、`chat`、`ptc`）：决定单个聊天任务的 Agent 拿什么工具与提示词，同进程可多开 | **进程级启动配置**（如 `web`、`headless`、`desktop`）：决定 `dsh` 进程启动时装载哪套宿主底座（见 [`app-boot`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/boot/app-boot/README.md)） |
| **`minimal` 预设 vs `sdk-minimal` profile** | Web/Desktop 里做 A/B 对照实验的极简会话模式 | 供外部程序通过 JSON-RPC 嵌入调用的精简进程启动树（`dsh --profile sdk-minimal`），两者毫无包含关系 |
| **`Creator mode` vs `cordis`** | 前端界面展示名（中文「创造模式」，英文 `Creator mode`） | 该模式在 YAML 与代码里的真实预设 ID（`id: cordis`）；而 `ptc` 则同时是预设 ID 与程序化工具呈现的简称 |

### 2. 两条不能想当然的边界

- **模式（Preset）绝对不是安全沙箱**：架构记录明确写明 *Presets do not provide a security sandbox*。在预设里撤掉 `write` 工具，拦不住模型在终端里用 `cat > file` 写文件；真正的读写范围与危险操作拦截，永远由底层的 `sandboxPolicy` 与 `approval` 审批门负责。
- **会话在已记录预设下发出首轮消息后不能中途换模式**：新建会话只允许在首轮对话开始前切换预设（未记录预设的历史导入会话也只允许在继续发送下一轮前切一次）；一旦在已记录预设下启动对话，顶部标题栏的模式标签就变为只读状态，保证会话期间提示词前缀与工具缓存稳定（见 [FAQ 10](../10_heavy-user-impressions-vs-mechanisms/answer.md)）。

---

## 继续阅读

| 你想细看哪个模式 | 去哪篇看 |
|---|---|
| Standard 的冷启动 33（含 CUA 34 / Desktop 35）工具怎么分组？哪些工具按需渐进披露，又为何把 `plugin_market`、`mcp_*`、`ralph` 挡在门外？ | [`01-standard-mode.md`](./01-standard-mode.md) |
| PTC 怎么靠 `tool-registry-ptc` 把几十次工具往返压成 1 次？`inspect(...values)`、持久内存运行时与子调用审批怎么配合？ | [`02-ptc-mode.md`](./02-ptc-mode.md) |
| Minimal 的 `complete: true` 屏蔽了多彻底？持久 PTY 终端怎么接管跨步状态？怎么做纯净的 2 工具 A/B 对照？ | [`03-minimal-mode.md`](./03-minimal-mode.md) |
| Creator 如何用只读 `cordis_inspect`、`!ctx.get('profileContext')` 条件开关与 `dsh-doc` / `dsh-upgrade-plugin` 跑通自扩展闭环？ | [`04-creator-mode.md`](./04-creator-mode.md) |
| 五份预设补丁、核心实现包、锁死契约的 e2e/快照测试路径与本地对比命令汇总 | [`reference.md`](./reference.md) |

> 核验状态见 [核验基线登记](../00-baseline.md)。
