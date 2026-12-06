# DSH 插件升级适配全景手册（`0.2.1` → `0.2.2`）

本目录面向**在 DSH `0.2.1`（具体对齐 `0.2.1-rc.5`）上开发过外部插件、自定义 profile/bundle、Client UI 扩展或编排脚本的作者**，集中整理升级到 `0.2.2`（`0.2.2-rc.5`）时**所有“原来存在的东西变了/删了/换行为”的破坏性变更**。

> **为什么需要这份手册**：`0.2.1` → `0.2.2`（`dsh-v0.2.1-rc.5` → `dsh-v0.2.2-rc.5`，跨度 4210 commits）不是常规补丁，而是一次“把实验期架构债务集中清掉、把扩展面正式定型”的跨代整理——包含 `343 → 374` 包重组（10 个包删除/迁出）、`99 → 110` `ctx` 服务扩展、101 篇升级指南覆盖的破坏性调整，以及 Node `>= 24.9.0` 底座升级。

## 零、值不值得升：架构收益、改造成本与存储单向性

| 评估维度 | 结论与实证依据 |
|---|---|
| **架构收益（优点）** | ① `agent-team` 毕业并合流标准具名 `subagent` 树，消除双套名册/邮箱与互斥 profile；② 工具改为 `{ when }` 步骤准入 + `ResolvedToolSet`，兼顾安全边界与 KV Cache 稳定，只读工具新增 `isConcurrencySafe` 并发执行；③ `SessionProjectionRegistry.register()` 句柄化、`snapshot()` 按需计算、`session.list` 剥离压力统计，消除竞态与列表冗余；④ `fs-observation-policy` 默认关闭、`apply_patch` 工具与 UI 就绪（默认预设仍 `applyPatch: false` 按需开启）、8 国语言内置、统一右键菜单、`tool-testkit` 补全插件测试基建 |
| **终端用户 UI / UX 收益** | 详见 [06 · 用户视角：UI 与 UX 升级全景](./06-user-experience-ui-and-ux.md)——**开箱即得**：划词引用与草稿恢复、全窗口免聚焦粘贴附件、原图平移/拖出、瞬时失败一键继续生成、文件树全局搜索（`Mod+P`）、侧栏/浮窗互通与防拖丢回弹、左栏吸顶与统一右键菜单（快捷键提示+秒开本机应用）、移动端抽屉与窄屏设置重排、普通会话一键开 Agent Team + 具名子代理、手动创建定时任务与一键清已结束任务、模型拖拽排序/重试策略/Gemini 协议/Search&Fetch 独立计费、Markdown 插件图文详情与 npm/Git 一键更新、Desktop 防启动白屏闪烁与 8 国语言；**按需开启**：PR 分层审阅与 Worktree 面板、DeepSeek 官网对话导入、公证版 macOS Computer Use、侧栏实时观看/接管 Agent 终端、「统计」耗时/缓存页签、个性化推荐卡片、Live Share |
| **改造成本（缺点）** | 跨度涉及包名、Cordis/Session 生命周期、`system-prompt/assemble`、Team/Subagent 唤醒语义、Client UI 插槽与多语言、Node `>= 24.9.0`（彻底放弃 Node 22），且多项默认值静默反转（见下文 P1 与各章） |
| **版本线现状** | `0.2.2` 线在仓库 tag 止步于 `dsh-v0.2.2-rc.5`（无 final `0.2.2` tag）；**持续迭代的新功能插件建议直接跨过这道坎**，短期求稳且不升宿主则可先停在 `0.2.1-rc.5` |
| **存储单向兼容性（关键）** | `SESSION_FORMAT_VERSION` 仍为 `4`：新版本可读取 `0.2.1` 旧日志；但新写入的 `team/mode`（[确认记录](../../docs/persistence-changes/2026-10-19-session-team-mode.zh.md)）、`subagent/catalog` v3（[确认记录](../../docs/persistence-changes/2026-11-02-subagent-catalog-names.zh.md)）、带 `ownerName` 的 `team/task`（[确认记录](../../docs/persistence-changes/2026-11-02-team-task-owner-names.zh.md)）**会被 `0.2.1` 旧进程拒绝**。共享同一 Session 存储目录的所有进程必须同步升级，不可混跑降级 |

## 一、按插件类型快速分诊（先看你会撞到哪几章）

| 你的插件属于哪一类 / 用到了什么 | 必读章节 | 最高频的“老接口踩坑点” |
|---|---|---|
| **所有插件 / 通用基座**（依赖 `cordis`、`session`、`agent`、`session-projection`、`app-boot`、模型选择、发布构建） | [01 · 运行基座、Cordis、Session 与组合清单](./01-runtime-cordis-session-and-bundles.md) | Node `>= 24.9.0`；`SessionProjectionRegistry.register()` 变异步句柄；`parentAgent`/`ownerAgent` 及树归属方法全删（迁入 `ctx.subagents`）；`session/created` 期间禁止写入且 `ctx.agents.get` 返回 `undefined`；`agent/request` 禁改模型/强度；`Session.append` 双重载；`app-boot` 列表迁至 `official-bundles` |
| **多代理协同**（`agent-team`、`subagent`、`preset`、创造模式 skill） | [02 · Agent Team 毕业与 Subagent 重构](./02-agent-team-and-subagent.md) · 孙目录 [agent-team/](./agent-team/00-index.md) | `experimental-agent-team*` 改名转正、`agent-team-profile` 退役；`ctx.agentTeams` 删除发信/建人/等待方法；`wait_agent` 不再被任务变更唤醒；`agent_id`/`target` → `agent`；内置默认关 `interrupt_agent`；创造模式 4 skill 合一为 `dsh-doc` |
| **工具 / PTC / LLM / 文件系统 / 审批** | [03 · 工具、PTC、LLM 与文件系统变更](./03-tools-ptc-llm-and-fs.md) | **`system-prompt/assemble` 不再携带 `tools`**（改用注册时 `{ when }`）；`dsh-tools` 拒绝 `mode`/`maxParallelSubCalls`（拆出 `tool-executor-native`/`ptc`）；`fs-observation-policy` 默认禁用；`new LlmError` 限制内置 code；`runtime-context` 文本加 `<system-reminder>`；`ApprovalService` 强依赖 `sessionProjections` |
| **Web Client / UI / 菜单 / 多语言 / Desktop 浮层** | [04 · Client UI、插槽、右键菜单与国际化](./04-client-ui-and-slots.md) | 内置注册 `ja/es/fr/de/ru/pt` 会与第三方语言包冲突；`useAnchoredPosition` 与 `Menu.getAnchorRect` 删除（改 CSS 锚定）；`ctx.menus` → `ctx.contextMenus`、`MenuTarget` → `ContextMenuTarget`；`ui-deepseek-model-label-1017` 删除；macOS 浮层需声明 `window-drag-regions` |
| **特定领域插件**（Web Search、Office、Schedule、Account、Forge、CUA、Terminal、SDK/Headless） | [05 · 特定领域包与 SDK/Headless 变更](./05-domain-plugins-and-sdks.md) | `web-search-exa/perplexity` 删除；`office-to-pdf` → `office-kit`；`schedule_update/delete` → `schedule_edit/view` + RRULE；`deepseek-account-platform` & `account-controller` 删除 → `deepseek-account`；`sdk-minimal` 强检查点 |
| **终端用户 / 产品体验评估**（不看底层破坏接口，只关心升级后界面好不好用、多了哪些交互与新功能） | [06 · 用户视角：UI 与 UX 升级全景](./06-user-experience-ui-and-ux.md) | 划词引用/免聚焦贴图/一键续写、文件树搜索与浮窗互通、窄屏移动端适配、统一右键菜单、Agent Team 转正与具名子代理、手动定时任务、模型与插件管理升级、Desktop 防白屏、8 国语言，以及 PR 审阅/官网对话导入/CUA/统计视图等可选新体验 |

---

## 二、一分钟全仓自检扫描命令

在**你自己的外部插件仓库根目录**下执行以下 grep/rg，把命中的位置直接对应到上面各章即可（命中为 0 的板块大概率无需改动）：

```sh
# 1. 已删除 / 已迁出 / 已退役的包名（01, 02, 05）
rg -n "dsh-experimental-(agent-team|tool-agent-team|client-ui-agent-team|agent-team-profile)|dsh-api-account-controller|dsh-deepseek-account-platform|dsh-office-to-pdf|dsh-web-search-(exa|perplexity)|ui-deepseek-model-label-1017"

# 2. Cordis / Agent / Session / Projection 高危接口变更（01）
rg -n "parentAgent|ownerAgent|isOwnedBy|agentRegistry\.roots|agent/request|installModelSelection|ModelSelectionRef|sessionProjections\.register|stateOf\(|cachedSnapshot|EntryTree|applyEntryPatches|ClientTimerService|PROFILE_TEMPLATES|OPTIONAL_BUNDLES|updatable"

# 3. Agent Team & Subagent 变更（02 & agent-team/）
rg -n "spawnTeammate|waitForChange|tryMembership|listMembers|drainChildren|listChildren|modelSelectionSettings|spawn_teammate|noProgress|agent_id|maxMembers|maxMessageBytes|disposalTimeoutMs|freshProvider|forkProvider|editing-cordis-compositions|cordis-plugin-development"

# 4. 工具 / Prompt / PTC / LLM / 文件系统变更（03）
rg -n "system-prompt/assemble|assembly\.tools|DSH_TOOLS_MODE|maxParallelSubCalls|CodeRunFailedError|ToolExecutionPipeline|executeToolBatch|new LlmError|fs-observation-policy|exit_plan_mode"

# 5. Client UI / 菜单 / 多语言变更（04）
rg -n "useAnchoredPosition|AnchoredPositionOptions|getAnchorRect|ctx\.menus|MenuTarget|useMenuTarget|contextMenuTrigger|menuPoint|addLanguage\(|ProcessActivity|TeamActionProps"

# 6. 特定领域包变更（05）
rg -n "officeToPdf|OfficeToPdf|schedule_update|schedule_delete|scheduleView|PlatformAccount|SandboxUnsupportedPolicyError|optional-terminal-(bash|pwsh)|TerminalBackendCleanupError"
```

---

## 三、按变更严重度分级（建议改造顺序）

1. **P0 · 启动即崩 / 编译失败（必改）**
   - 包名删除或改名（10 个删除/迁出包；`app-boot` 列表迁移；`office-to-pdf` / `deepseek-account-platform` 替换）。
   - 被框架在初始化阶段显式 `throw` 拒绝的配置键（`dsh-tools` 的 `mode`/`maxParallelSubCalls`；`agent-team` 的 `maxMembers`/`maxMessageBytes`/`disposalTimeoutMs`；`tool-agent-team` 的 `interrupt`/`freshProvider`/`forkProvider`）。
   - 启动重复注册冲突（第三方语言包注册 `ja/es/fr/de/ru/pt` 或内置字典）。
   - TypeScript 编译阻断（`parentAgent`/`ownerAgent`/`isOwnedBy`/`roots` 移除、`SessionProjectionRegistry.register()` 返回值、`Session.append` 重载、`new LlmError` 仅接受内置 code、`MenuTarget` → `ContextMenuTarget`、`useAnchoredPosition`/`getAnchorRect` 移除、`BundleInfo.updatable` → `update` 等）。
2. **P1 · 不报错但静默失效 / 逻辑错误（最危险，重点检查）**
   - `system-prompt/assemble` 中修改 `tools` 不再生效，读取 `assembly.tools` 为 `undefined`。
   - `session/created` 监听器内写入 Session 被拒绝、或读取 `ctx.agents.get(session.id)` 返回 `undefined`；`agent/request` 监听器尝试改模型/推理强度直接抛错。
   - `session.follow` 省略 `activate` 时不再自动激活冷普通 Agent。
   - `ctx.agentTeams` / `wait_agent` 语义变化：任务变更不再唤醒 `wait_agent`，也不再自动拉起空闲成员；`tool-subagent-control` 在 `dsh-base` 默认禁用 `interrupt_agent`。
   - `ctx.sessionProjections.snapshot(session, keys)` 不再顺带计算未请求的单元；`session.list` 不再带 `contextBreakdown` / `contextPressure`。
   - `fs-observation-policy` 默认禁用（`write`/`edit` 不再强制先读）；`web_search` 默认提供方与凭据字段变化。
3. **P2 · 仅影响部分测试夹具 / 可选 UI / 特定领域包（按需处理）**
   - 快照/回放夹具里的文本格式变化（`started subagent <name>`、`Agent <name> sent a message:`、`list_agents` 行格式、`<system-reminder>` 包裹、`exit_plan_mode` 默认隐藏）。
   - Node 运行时环境与 `engines.node` 升至 `>= 24.9.0`。

## 上游权威索引（给下游 Agent 的总入口）

本指南所有结论均对照仓库内一手源码与升级文档整理：
- 架构与规范总入口：[docs/architecture.zh.md](../../docs/architecture.zh.md) · [防御性模式总览](../../docs/defensive-patterns/README.zh.md) · [包接口契约规范](../../docs/defensive-patterns/package-surface.zh.md)
- 升级指南目录：[docs/upgrade-guide/](../../docs/upgrade-guide/)（`v0.2.1-alpha.2` ~ `v0.2.2-rc.4` 跨度内全部 101 篇）
- 自动生成的配置与工具字典：[配置字典 docs/config-catalog.zh.md](../../docs/config-catalog.zh.md) · [工具字典 docs/tool-catalog.zh.md](../../docs/tool-catalog.zh.md)
- 官方组合清单与默认层叠：[packages/util/official-bundles/src/bundles.ts](../../packages/util/official-bundles/src/bundles.ts) · [base/cordis.patch.yml](../../packages/bundle/base/cordis.patch.yml) · [web-app/cordis.patch.yml](../../packages/bundle/web-app/cordis.patch.yml)
- 持久化变更确认目录：[docs/persistence-changes/](../../docs/persistence-changes/)
