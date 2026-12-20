# Experimental · 实验能力收编地

## 一句话

`packages/experimental/` 是**全部实验能力的收编地**。它的定义不是「未发布区」，而是：完整公开合同仍在评估、没有产品支持承诺。单独成专题的理由不是这些包彼此相似，而是它们共享同一条边界——**实验合同**：行为或 API 可变、能力可被撤下，但工程、安全、文档、测试与已发布数据的义务一条不减。包清单以组 README（[`packages/experimental/README.md`](../../packages/experimental/README.md)）为准，包数指标见 `harness-idea/claims.json` 的 `experimental-package-total`。

## 为什么单独成专题

根 `AGENTS.md` 的仓库布局行写 `experimental/  evaluated capabilities without a product-support commitment`，并把成熟度与出货彻底解耦：「…is independent of optional delivery; nonexperimental packages need product use or an explicit classification」（[AGENTS](../../AGENTS.md)，分类脚本 `scripts/product-package-policy.ts`）。

三个词的分工由组 README 定义（`packages/experimental/README.md#status`）：**Experimental**＝完整公开能力仍在评估、无支持承诺；**Optional**＝由用户显式选择；**Official**＝项目维护并列入插件页——三者互不蕴含，发布、默认安装与 GUI 露出都不决定成熟度。是否仍属 experimental 只看合同状态与包边界，不看安装便利性；而一旦能力毕业迁出（如 Agent Teams 迁入 `packages/team/` 与 `packages/client/ui-agent-team`、原生 CUA 迁入 `packages/computer-use/`、个性化推荐与导入迁入各自产品组，原可选 bundle 进入 `RETIRED_BUNDLES`），它就不再属于本组，[`02-agent-teams.md`](./02-agent-teams.md) 仅保留既有一级路径作历史跳转。

这份合同由政策和门禁执行：命名与发布政策、private 名单、三道隔离检查、以及反向的「非实验包必须有产品用途」检查都在 [`04-experimental-package-policy-and-isolation.md`](./04-experimental-package-policy-and-isolation.md)。一句话版本：新入组包记入 `EXPERIMENTAL_PACKAGE_NAME_EXCEPTIONS` 使用无前缀 `@deepseek-ai/dsh-*`（旧包暂留 `@deepseek-ai/dsh-experimental-*` 于 `LEGACY_PREFIXED_EXPERIMENTAL_PACKAGE_DIRECTORIES`），**全组 public**、非实验发布包不依赖实验包（仅 CLI `@deepseek-ai/dsh` 经豁免在 `dependencies` 中携带 `OPTIONAL_BUNDLES`）、shipped 组合默认不启用。

产品包对实验面的合同差异在**消化侧**同样成立：产品包的机制页对的是有 release 门禁、快照锚定和 catalog 生成撑着的公开合同，而实验合同本身允许在两次上游同步之间改名、重组甚至消失——所以本专题的源码引用锚定在文件与符号名上，漂移时按 `_coverage/` 矩阵整专题复核。

## 三条启用通道

1. **显式组合**：源码 checkout 内 `dsh plugin --profile <name> add ./packages/experimental/<pkg>`，或直接往 `cordis.yml` / patch 里 insert。
2. **可选 bundle（`OPTIONAL_BUNDLES`）**：随安装出货、默认关，Web 插件页（或 `plugin_manager` 工具）一键开关（清单位于 `packages/util/official-bundles/src/bundles.ts`）。共 19 个成员：`timeline`、`office-frame-forwarding-bundle`、`session-search`、`ralph-bundle`、`terminal-bundle`、`badge-skill-bundle`、`session-titles-bundle`、`voice-input-bundle`、`read-aloud-bundle`、`cot-translation-bundle`、`auto-review`、`inspector-profile`、`liveshare`、`plugin-market-bundle`、`tool-worktree`、`forge-bundle`、`session-auto-resume`、`client-ui-connectors`、`client-ui-exec-host`。UI 分组规则定义在 `packages/util/official-bundles/src/plugin-manager.ts`：`EXTENSION_BUNDLES` 在主列表与 More 列表置顶，`MORE_BUNDLES`（含 `terminal-bundle`、`inspector-profile`、`timeline`、`office-frame-forwarding-bundle`、`session-auto-resume` 等）在启用前收入「More」列表，`DESKTOP_ONLY_BUNDLES`（`office-frame-forwarding-bundle`）仅在 Desktop 渲染器展示，`HIDDEN_BUNDLES`（内置 profile bundle 与 `cua-mcp`、`tool-worktree`、`client-ui-exec-host`）不暴露开关页；`RETIRED_BUNDLES` 已收录 `schedule-bundle`、`agent-team-profile`、`personalized-recommendations`、`deepseek-chat-import`，旧 `@deepseek-ai/dsh-cua-bundle` 亦已退役。
3. **纯实验 Provider / 模块**：无任何 shipped 挂载，只在显式组合或专用构建里出现（如 `im` 族、`exec-host` 核心与 SSH provider、`hooks-*`、`webhook*`、`subagent-oar` / `tool-subagent-oar`、`claude-code-mods`、`browser-use` / `computer-use` 实验 driver、`client-ui-sidechat`、`llm-mock`、`webworker-*`）。

注意 `ON_DEMAND_BUNDLES`（同在 `packages/util/official-bundles/src/bundles.ts`，现为 `subagent-claude-code` 与 `subagent-codex`）与 `CONNECTOR_BUNDLES`（官方连接器包）是**另一个档位**：按需安装的官方 bundle，包体位于各自产品组、不是实验包。

## 家族地图

下表覆盖 `packages/experimental/` 下全部 81 个实验包（41 个无前缀例外 + 40 个历史 `-experimental-` 前缀包，以 `scripts/experimental-package-policy.ts` 与 `packages/experimental/README.md` 为准）：

| 家族 | 包 | 通道 |
|---|---|---|
| 远程执行宿主（Exec Host） | `exec-host`（`ctx.execHosts`）、`exec-host-local`、`exec-host-ssh`、`exec-host-ssh-config`、`tool-exec-host`（`ctx.toolExecHosts`）、`client-ui-exec-host`（`ctx.execHostOption`） | opt（`client-ui-exec-host` 在 `OPTIONAL_BUNDLES` 且归 `HIDDEN_BUNDLES`；其余按组合挂载） |
| 即时通讯自动化（IM） | `im`（`ctx.im`）、`im-session-commands`、`im-telegram-store`、`im-connector`（`ctx.imConnector`）、`im-connector-lark`、`im-connector-qq`、`client-ui-im-connector`（`ctx.imConnectorController`）、`im-bundle` | 显式组合（`im-bundle` 装配 Lark / QQ 运行期机器人与指令；`im-telegram-store` 单独组合） |
| 工作树与代码托管（Worktree & Forge） | `worktree`（`ctx.worktrees`）、`sandbox-policy-git`、`tool-worktree`（`ctx.tools`）、`forge`（`ctx.forge`）、`forge-github`、`forge-gitlab`、`forge-session`（`ctx.forgeSession`）、`client-ui-forge`（`ctx.forgePanel`）、`forge-bundle` | opt（`tool-worktree` 归 `HIDDEN_BUNDLES`；`forge-bundle` 一并引入 worktree、GitHub/GitLab Forge 与面板；`sandbox-policy-git` 供 `worktree` 写 Git 目录） |
| 语音输入（Voice Input / STT） | `speech-to-text`（`ctx.speechToText`）、`speech-to-text-deepseek`、`speech-to-text-sensevoice`、`api-speech-to-text`（`ctx.speechController`）、`client-ui-voice-input`、`voice-input-bundle` | opt（`voice-input-bundle`，`EXTENSION_BUNDLES`） |
| 语音朗读（Read Aloud / TTS） | `text-to-speech`（`ctx.textToSpeech`）、`text-to-speech-deepseek`、`read-aloud`（`ctx.readAloud`）、`client-ui-read-aloud`、`read-aloud-bundle` | opt（`read-aloud-bundle`，`EXTENSION_BUNDLES`） |
| 会话检索 | `tool-session-query`、`session-search` | opt（`session-search`，`MORE_BUNDLES`，带出 SQLite 与查询工具） |
| 会话重启自动恢复 | `session-auto-resume`（`ctx.sessionAutoResume`） | opt（`MORE_BUNDLES`） |
| 会话标题 | `session-title-all-prompts-llm`、`session-titles-bundle` | opt（`session-titles-bundle`，`MORE_BUNDLES`，禁用首条 prompt provider 再插入） |
| 重复委派（Ralph） | `tool-ralph`、`ralph-bundle` | opt（`ralph-bundle`，`MORE_BUNDLES`，自带私有 workflow 引擎） |
| 持久终端 | `tool-terminal`、`terminal-panel`、`terminal-bundle` | opt（`terminal-bundle` 位于 `MORE_BUNDLES`，Web 插件页「More」列表可开关；自组 `terminals` 隔离组） |
| 任务时间线 | `timeline`（`ctx.timeline`） | opt（`MORE_BUNDLES`） |
| Desktop 原生 Office 预览 | `client-ui-office-frame-forwarding`（`ctx.officePreview`）、`office-frame-forwarding-bundle` | opt（`office-frame-forwarding-bundle`，`MORE_BUNDLES` 且 `DESKTOP_ONLY_BUNDLES`） |
| 徽章技能 | `skill-badge`、`badge-skill-bundle` | opt（`badge-skill-bundle`，`MORE_BUNDLES`，插入一行 skill provider） |
| 思维链翻译 | `translator`（`ctx.translator`）、`client-ui-cot-translation`（`ctx.cotTranslation`）、`cot-translation-bundle` | opt（`cot-translation-bundle`，`MORE_BUNDLES`） |
| 连接器与插件市场入口 | `client-ui-connectors`、`plugin-market-bundle`（带 `plugin-market` 与 Discover 页） | opt（均在 `OPTIONAL_BUNDLES`；`plugin-market-bundle` 在 `EXTENSION_BUNDLES`） |
| LiveShare | `liveshare`（注入 `connection`，托管 viewer 页）、`liveshare-protocol` | opt（`liveshare` 在 `OPTIONAL_BUNDLES`） |
| 自动审查 | `auto-review` | opt（`EXTENSION_BUNDLES`） |
| 侧栏分支对话 | `client-ui-sidechat`（`/side` 在右侧栏开启分支会话） | 显式组合 |
| hook 桥 | `hook-protocol`（线协议）、`hooks-claude-code`、`hooks-codex` | 显式组合 |
| webhook | `webhook`（`ctx.webhookRuntime`）、`webhook-github` | 显式组合 |
| 外部 OAR 子智能体 | `subagent-oar`（`ctx.subagents` provider）、`tool-subagent-oar`（`ctx.tools`） | 显式组合 |
| Claude Code mods | `claude-code-mods`（`ctx.claudeCodeMods`）、`client-ui-claude-code-mods` | 显式组合 |
| 桌面控制实验驱动 | `computer-use-cua-driver-mcp`（`ctx.computerUse`）、`computer-use-cua-driver-native`（`ctx.computerUse`） | 显式组合（注：正式原生 CUA 族位于产品组 `packages/computer-use/`） |
| 浏览器控制 | `browser-use-playwright-mcp`（`ctx.browserUse`）、`browser-use-chrome-devtools-mcp`（`ctx.browserUse`）、`browser-use-stagehand-native`（`ctx.browserUse`）、`browser-use-runtime` | 显式组合 |
| 调试与观测面 | `inspector`（`ctx.inspector`）、`session-inspector`、`client-ui-slot-inspector`、`client-ui-stats`、`inspector-profile` | opt（`inspector-profile` 位于 `MORE_BUNDLES`，一并开启 `inspector`、`session-inspector`、`client-ui-stats` 与 `client-ui-slot-inspector`） |
| 无密钥 Mock 模型路由 | `llm-mock` | 显式组合 |
| Worker 浏览器预览 | `webworker-packer`、`webworker-runtime` | 显式组合（`apps/web` `build:preview`） |

（家族按能力域切，不按形状切：同一个 opt bundle 覆盖的包归为一族或紧邻列出；`webworker` 与 `inspector` 同属调试/预览工具面，`auto-review` 属安全审视面。）

## 毕业路径

原型成熟后的去向是消化侧的预判，不是上游承诺——上游唯一的机制承诺是 promotion 规则本身：「Promotion moves a package to its product-role group and applies that group's naming rules; update affected imports and configuration rows atomically, then review its public contract, limitations, test evidence, release payload, runtime dependents, and named stable owner」（`packages/experimental/AGENTS.md`）。各家族的现况与按包形状的消化侧推演：

| 面 | 现况 / 预判去向 | 依据 |
|---|---|---|
| Agent Teams | **已毕业**：迁入 `packages/team/{agent-team,tool-agent-team}` 与 `packages/client/ui-agent-team`；`agent-team-profile` 已入 `RETIRED_BUNDLES` | 改用标准具名 subagent 委派与控制工具，并入 `dsh-base` / `dsh-web-app` 按每根会话 `team/mode` 启停（见 [`02-agent-teams.md`](./02-agent-teams.md)） |
| 原生 CUA / 个性化推荐 / Chat 导入 / Node PTC | **已毕业**：分别迁入 `packages/computer-use/`、`packages/extensions/`（`creation-recommendations`、`plugin-recommendations` 及 `packages/client/ui-{creation,plugin}-recommendations`）、`packages/account/deepseek-chat-import/` 与 `packages/ptc-runtime/ptc-runtime-node`；旧 bundle 入 `RETIRED_BUNDLES` 或已退役 | 均已转入对应产品组或内置 profile 组合；Python PTC 运行时 `ptc-runtime-python` 已删除（见 [`01-code-runtime-python.md`](./01-code-runtime-python.md)） |
| 远程执行宿主（Exec Host） / IM 自动化 | 独立产品组或执行/连接器产品组 | 均已形成完整的服务定义、provider 与 UI 闭环，且包名已在 `EXPERIMENTAL_PACKAGE_NAME_EXCEPTIONS` 中免前缀 |
| 会话检索与自动恢复 / 持久终端 / ralph / 时间线 / 徽章 / 标题 | 各自产品组（session-query、session、terminal、workflow、skill） | 围绕对应能力域拆出的实验包，opt bundle 只是启用通道 |
| hook 桥 / webhook / subagent-oar / claude-code-mods | boot、subagent 或独立产品组 | 桥接面已经有稳定的线协议（`hook-protocol`）或接在现有 seam 上（`subagent-oar` 实现 `ctx.subagents`） |
| 插件市场 / 连接器页签 / LiveShare / Sidechat / Office 预览 | `plugin-market-bundle` 随转正退场；其余进入 `client` / `api` / `document` 等产品组 | `util/plugin-market-index`、`boot/plugin-market` 与 `client/ui-plugin-market` 已在各自产品组内；`client-ui-connectors` 等无前缀包保持升级路径 |
| 桌面与浏览器实验驱动 | `packages/computer-use/` 与 `packages/browser-use/` 已有产品组壳 | 注册表 seam 已在产品组，实验 driver 待稳定后迁入 |
| worktree / forge | `packages/workspace/` 或独立产品组 | `ctx.worktrees` 与 `ctx.forge` 均为三角色齐备的 seam；`forge-bundle` 把 worktree 与变更请求面板捆在一起分发 |
| 语音输入与朗读 / auto-review / cot-translation | STT / TTS 定义与 provider 分开晋升；`auto-review` 进 guard/interaction 一侧 | 家族形状与现有产品组的对应关系；无上游时间表 |

这些都是按包形状与依赖方向做的消化侧推演；上游没有为任何一条给出时间表或承诺，读完本章不要把它们当成 roadmap。

## 阅读路径

| 文件 | 内容 |
|------|------|
| [`01-code-runtime-python.md`](./01-code-runtime-python.md)（历史路径保留，Python 后端已删除） | 已删除 Python PTC 后端的退场记录，以及现行唯一 shipped 后端 `ptc-runtime-node` 的能力边界与迁移口径 |
| [`02-agent-teams.md`](./02-agent-teams.md)（历史路径保留，能力已毕业至 `packages/team/`） | `ctx.agentTeams` 共享任务板、每根会话 `team/mode` 开关、4 个条件任务工具，以及标准具名 subagent 控制面的复用 |
| [`03-inspector.md`](./03-inspector.md) | Inspector 四个子目录、暴露面、CDP 连接方式与鉴权 |
| [`04-experimental-package-policy-and-isolation.md`](./04-experimental-package-policy-and-isolation.md) | 命名与发布政策、private 名单、三道隔离门禁、反向的产品用途检查 |

四页共同回答一个问题：public-by-default（private 名单为空）但合同随时会变的实验能力在 DSH 里长什么样、怎么挂进来、毕业时往哪走；其余家族以本页家族表为地图，机制页待有需要再补。

> 承重词按 [`canon/GLOSSARY.md`](../canon/GLOSSARY.md) 的 DSH 原文用；本页自己的分类与指标不是 DSH 的词。
