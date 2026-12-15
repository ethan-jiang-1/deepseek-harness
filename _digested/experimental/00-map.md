# Experimental · 实验能力收编地

## 一句话

`packages/experimental/` 是**全部实验能力的收编地**。它的定义不是「未发布区」，而是：完整公开合同仍在评估、没有产品支持承诺。单独成专题的理由不是这些包彼此相似，而是它们共享同一条边界——**实验合同**：行为或 API 可变、能力可被撤下，但工程、安全、文档、测试与已发布数据的义务一条不减。包清单以组 README（[`packages/experimental/README.md`](../../packages/experimental/README.md)）为准，包数指标见 `harness-idea/claims.json` 的 `experimental-package-total`。

## 为什么单独成专题

根 `AGENTS.md` 的仓库布局行写 `experimental/  evaluated capabilities without a product-support commitment`，并把成熟度与出货彻底解耦：「…is independent of optional delivery; nonexperimental packages need product use or an explicit classification」（[AGENTS](../../AGENTS.md)，分类脚本 `scripts/product-package-policy.ts`）。

三个词的分工由组 README 定义（`packages/experimental/README.md#status`）：**Experimental**＝完整公开能力仍在评估、无支持承诺；**Optional**＝由用户显式选择；**Official**＝项目维护并列入插件页——三者互不蕴含，发布、默认安装与 GUI 露出都不决定成熟度。是否仍属 experimental 只看合同状态与包边界，不看安装便利性；而一旦能力毕业迁出（如 Agent Teams 从本组迁入 `packages/team/` 与 `packages/client/ui-agent-team`，旧 `agent-team-profile` 进入 `RETIRED_BUNDLES`），它就不再属于本组，[`02-agent-teams.md`](./02-agent-teams.md) 仅保留既有一级路径作历史跳转。

这份合同由政策和门禁执行：命名与发布政策、private 名单、三道隔离检查、以及反向的「非实验包必须有产品用途」检查都在 [`04-experimental-package-policy-and-isolation.md`](./04-experimental-package-policy-and-isolation.md)。一句话版本：新入组包记入 `EXPERIMENTAL_PACKAGE_NAME_EXCEPTIONS` 使用无前缀 `@deepseek-ai/dsh-*`（旧包暂留 `@deepseek-ai/dsh-experimental-*` 于 `LEGACY_PREFIXED_EXPERIMENTAL_PACKAGE_DIRECTORIES`），**全组 public**、非实验发布包不依赖实验包（仅 CLI `@deepseek-ai/dsh` 经豁免在 `dependencies` 中携带 `OPTIONAL_BUNDLES`）、shipped 组合默认不启用。

产品包对实验面的合同差异在**消化侧**同样成立：产品包的机制页对的是有 release 门禁、快照锚定和 catalog 生成撑着的公开合同，而实验合同本身允许在两次上游同步之间改名、重组甚至消失——所以本专题的行锚只保证对「最近核验」那个 commit 成立，漂移时按 `_coverage/` 矩阵整专题复核。

## 三条启用通道

1. **显式组合**：源码 checkout 内 `dsh plugin --profile <name> add ./packages/experimental/<pkg>`，或直接往 `cordis.yml` / patch 里 insert。
2. **可选 bundle（`OPTIONAL_BUNDLES`）**：随安装出货、默认关，Web 插件页（或 `plugin_manager` 工具）一键开关（清单迁至 `packages/util/official-bundles/src/bundles.ts`）。共 19 个成员：`timeline`、`office-frame-forwarding-bundle`、`session-search`、`ralph-bundle`、`terminal-bundle`、`badge-skill-bundle`、`session-titles-bundle`、`voice-input-bundle`、`read-aloud-bundle`、`cot-translation-bundle`、`auto-review`、`inspector-profile`、`liveshare`、`plugin-market-bundle`、`tool-worktree`、`forge-bundle`、`session-auto-resume`、`client-ui-connectors`、`client-ui-exec-host`。注意 `HIDDEN_BUNDLES`（`plugin-manager.ts`）包含 `desktop-host`、`cua-mcp`、`tool-worktree`、`client-ui-exec-host` 等，不暴露开关；`RETIRED_BUNDLES` 已退役 `schedule-bundle`、`agent-team-profile`、`personalized-recommendations`、`deepseek-chat-import`（0.3.0 起 web 组合内置），`cua-bundle` 也已退役。
3. **纯实验 Provider / 模块**：无任何 shipped 挂载，只在显式组合或专用构建里出现（如 `subagent-oar` / `tool-subagent-oar`、`hooks-*`、`webhook*`、`claude-code-mods`、`browser-use` / `computer-use` 各家 driver、`webworker-*`；`ptc-runtime-python` 在 0.3.0 已删除）。

注意 `ON_DEMAND_BUNDLES`（同在 `packages/util/official-bundles/src/bundles.ts`，现为 `subagent-claude-code` 与 `subagent-codex`）是**另一个档位**：按需安装的官方 bundle，两个包都在 `packages/subagent/`、不是实验包。

## 家族地图

| 家族 | 包 | 通道 |
|---|---|---|
| 个性化推荐与动作卡片 | action-cards（`ctx.actionCards`）、client-ui-action-cards、creation-recommendations、client-ui-creation-recommendations、plugin-recommendations（`ctx.pluginRecommendations`）、client-ui-plugin-recommendations、personalized-recommendations | opt（`personalized-recommendations` 全装） |
| 会话检索 | tool-session-query、session-search | opt（session-search 带出 sqlite 与工具） |
| DeepSeek 聊天导入 | deepseek-chat-import（`ctx.deepseekChatImport`） | opt |
| 会话标题 | session-title-all-prompts-llm、session-titles-bundle | opt（bundle 禁用首条 prompt provider 再插入） |
| 重复委派 | tool-ralph、ralph-bundle | opt（bundle 自带私有 workflow 引擎） |
| 持久终端 | tool-terminal、terminal-panel、terminal-bundle | opt（`HIDDEN_BUNDLES`，Web 插件页无开关；bundle 自组 `terminals` 隔离组） |
| 徽章技能 | skill-badge、badge-skill-bundle | opt（bundle 只插一行 skill provider） |
| hook 桥 | hook-protocol（线协议）、hooks-claude-code、hooks-codex | 显式组合 |
| webhook | webhook（`ctx.webhookRuntime`）、webhook-github | 显式组合 |
| 思维链翻译 | translator（`ctx.translator`）、client-ui-cot-translation（`ctx.cotTranslation`）、cot-translation-bundle | opt |
| 语音输入 | speech-to-text（`ctx.speechToText`）、speech-to-text-sensevoice、api-speech-to-text（`ctx.speechController`）、client-ui-voice-input、voice-input-bundle | opt |
| 插件市场 | plugin-market-bundle（带 `plugin-market` 与 Discover 页） | opt |
| LiveShare | liveshare（注入 `connection`，托管 viewer 页）、liveshare-protocol | opt |
| 性能统计 | client-ui-stats | 随 `inspector-profile` 带入或显式组合 |
| 自动审查 | auto-review | opt |
| 外部 OAR 子智能体 | subagent-oar（`ctx.subagents` provider）、tool-subagent-oar（`ctx.tools`） | 显式组合 |
| Claude Code mods | claude-code-mods（`ctx.claudeCodeMods`）、client-ui-claude-code-mods | 显式组合 |
| PTC 后端 | ptc-runtime-node（`ctx.ptcRuntime`；`ptc-runtime-python` 0.3.0 已删除） | 显式组合 |
| 桌面控制 CUA | cua（`ctx.cuaAccess`）、cua-macos（`ctx.computerUse`）、cua-mcp、app-cast、cua-animations、cua-windows、computer-use-cua-driver-mcp、computer-use-cua-driver-native（CUA 族 0.3.0 迁入 `packages/computer-use/`；`cua-bundle` 退役，CUA 变内置 profile 设置） | 显式组合（`cua-mcp` 是 `HIDDEN_BUNDLES`；其余 driver 显式组合） |
| 浏览器控制 | browser-use-playwright-mcp、browser-use-chrome-devtools-mcp、browser-use-stagehand-native、browser-use-runtime | 显式组合 |
| 工作树与 Forge | worktree（`ctx.worktrees`）、tool-worktree；forge（`ctx.forge`）、forge-github、forge-session（`ctx.forgeSession`）、client-ui-forge（`ctx.forgePanel`）、forge-bundle | opt（`tool-worktree` 为 `HIDDEN_BUNDLES`；`forge-bundle` 一并引入 worktree 与 Forge 全套） |
| 调试面 | inspector（`ctx.inspector`）、session-inspector、inspector-profile | opt（成员是 `inspector-profile`，一并开启 `session-inspector` 与 `client-ui-stats`；裸 `inspector` 不进 `OPTIONAL_BUNDLES`） |
| worker 预览 | webworker-packer、webworker-runtime | 显式组合（`apps/web` build:preview） |

（家族按能力域切，不按形状切：同一个 opt bundle 覆盖的包归为一族或紧邻列出；`webworker` 与 `inspector` 同属调试/预览工具面，`auto-review` 与已毕业的 Agent Teams 属协作/安全审视面。）

## 毕业路径

原型成熟后的去向是消化侧的预判，不是上游承诺——上游唯一的机制承诺是 promotion 规则本身：「Promotion moves a package to its product-role group and applies that group's naming rules; update affected imports and configuration rows atomically, then review its public contract, limitations, test evidence, release payload, runtime dependents, and named stable owner」（`packages/experimental/AGENTS.md`）。各家族的现况与按包形状的消化侧推演：

| 面 | 现况 / 预判去向 | 依据 |
|---|---|---|
| Agent Teams | **已毕业**：迁入 `packages/team/{agent-team,tool-agent-team}` 与 `packages/client/ui-agent-team`；`agent-team-profile` 已入 `RETIRED_BUNDLES` | 改用标准具名 subagent 委派与控制工具，并入 `dsh-base` / `dsh-web-app` 按每根会话 `team/mode` 启停（见 [`02-agent-teams.md`](./02-agent-teams.md)） |
| ptc-runtime-python | **已删除**（0.3.0 `python-ptc-removal`）；`packages/ptc-runtime/` 只留 `ptc-runtime` + `ptc-runtime-node` | 本轮移除 Python PTC 运行时 |
| 会话检索 / 持久终端 / ralph / 徽章 / 标题 | 各自产品组（session-query、terminal、workflow、skill、session） | 它们本来就是围绕这些能力域拆出的实验包，opt bundle 只是启用通道 |
| hook 桥 / webhook / subagent-oar / claude-code-mods | boot、subagent 或独立产品组 | 桥接面已经有稳定的线协议（`hook-protocol`）或接在现有 seam 上（`subagent-oar` 实现 `ctx.subagents`） |
| 插件市场 / 推荐与动作卡片 / chat-import / liveshare | `plugin-market-bundle` 随转正退场；其余进入 `client` / `api` / `session` 等产品组 | `util/plugin-market-index`、`boot/plugin-market` 与 `client/ui-plugin-market` 已在各自产品组内；新推荐卡片族包名已预先豁免前缀以保持升级路径 |
| 桌面 / 浏览器控制 | `computer-use/` 组已有产品组壳（CUA 族 0.3.0 已迁入；`cua-bundle` 退役） | `cua` 等包名已走豁免列表、无需改 npm 名 |
| worktree / forge | `packages/workspace/` 或独立产品组 | `ctx.worktrees` 与 `ctx.forge` 均为三角色齐备的 seam；`forge-bundle` 把 worktree 与 PR 面板捆在一起分发 |
| voice-input / auto-review / cot-translation | speech-to-text 定义与 sensevoice provider 分开晋升；auto-review 进 guard/feedback 一侧 | 家族形状与现有产品组的对应关系；无上游时间表 |

这些都是按包形状与依赖方向做的消化侧推演；上游没有为任何一条给出时间表或承诺，读完本章不要把它们当成 roadmap。

## 阅读路径

| 文件 | 内容 |
|------|------|
| [`01-code-runtime-python.md`](./01-code-runtime-python.md)（文件名沿用改名前旧名，正文按 `ptc-runtime-python` 重锚） | `ctx.ptcRuntime` 的 CPython 子进程后端：seam 合同、fd-3 帧协议、上限与失败行为 |
| [`02-agent-teams.md`](./02-agent-teams.md)（历史路径保留，能力已毕业至 `packages/team/`） | `ctx.agentTeams` 共享任务板、每根会话 `team/mode` 开关、4 个条件任务工具，以及标准具名 subagent 控制面的复用 |
| [`03-inspector.md`](./03-inspector.md) | Inspector 四个子目录、暴露面、CDP 连接方式与鉴权 |
| [`04-experimental-package-policy-and-isolation.md`](./04-experimental-package-policy-and-isolation.md) | 命名与发布政策、private 名单、三道隔离门禁、反向的产品用途检查 |

四页共同回答一个问题：public-by-default（private 名单为空）但合同随时会变的实验能力在 DSH 里长什么样、怎么挂进来、毕业时往哪走；其余家族以本页家族表为地图，机制页待有需要再补。

> 承重词按 [`canon/GLOSSARY.md`](../canon/GLOSSARY.md) 的 DSH 原文用；本页自己的分类与指标不是 DSH 的词。
