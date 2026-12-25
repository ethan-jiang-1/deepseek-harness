# 核验基线登记

本页是本语料**唯一**的基线家（`CORPUS-CHARTER.md` §2）。各篇正文不再声明「当前基线」，统一链回本页。

判据很简单：同一基线的声明数应为 1。第 2 份起就是维护负债——每轮同步都会多一处要改，而且必然漂移成不一致。

## 当前基线

| 项 | 值 |
|---|---|
| `baseline` | `dsh-v0.3.0-rc.4`（tag commit `22a53e17f6b4c38096bfa655da76c46f2f9887b3`） |
| 登记日期 | 2026-12-19 |
| 含义 | 本轮全量重写与复核时产品树的检出口。各篇具体核验状态、角色分类（`CORPUS-CHARTER.md` §4/§7）与外部/本机时点快照说明见下表 |

## 各篇核验状态

`role` 取值：`map` / `mechanism` / `playbook` / `experiment` / `analysis` / `governance`；`status` 取值：`reverified`（已按当前 `baseline` 工作树逐条复核源码、SVG 与文档路径）、`carried`（沿用早期实测读数，仅做结构整理）、`unrecorded`（未登记核验点）。

| 篇 | `role` | `verifiedAt` 时的基线 | `status` | 说明 |
|---|---|---|---|---|
| 01 目录组织 | `map` | `dsh-v0.3.0-rc.4` | reverified | 2026-12-19 全量复核：6 个 `apps/`、443 包 / 56 组 / 52 双面、7 `PROFILE_TEMPLATES` + Desktop、19 可选 / 7 连接器 Bundle、5 预设、移除已退役落盘图文档并更新 5 张 SVG |
| 02 hooks 对比 | `mechanism` | `dsh-v0.3.0-rc.4` | reverified | 2026-12-19 全量复核：7 CLI Profile + Desktop、`ToolExecutionInput.arguments`、`PreToolDecision.cancel` 与 `agent/created` 串行语义 |
| 03 preset 模式 | `mechanism` | `dsh-v0.3.0-rc.4` | reverified | 2026-12-21 深度扩充与复核：补齐双份预设 YAML（`web-app` 事实源 + `sdk-preset` 生成副本）、`display.ts` 无 `name` 路由 8 语种字典与 Host 22 行移交；以 Standard 为锚点补齐 Chat/PTC/Minimal/Creator 醒目差异高亮与 4 套 `vs Standard` 精细 Diff 图（新增 `01b-chat-mode.md` 及 `chat/ptc/minimal-vs-standard.svg`）；揭露 Creator 四层知识栈与 `05-hardcore-runtime-internals.md` 源码解剖（共 11 张白底 SVG） |
| 04 根入口文档 | `mechanism` | `dsh-v0.3.0-rc.4` | reverified | 2026-12-19 全量复核：`doc-budgets.manifest.json` 22 份上限（`AGENTS.md` 2,000 词等）、移除已退役落盘图文档、双根用户全局链与压缩/剪枝路径及 SVG 同步 |
| 06 变更落位 | `playbook` | `dsh-v0.3.0-rc.4` | reverified | 2026-12-19 全量复核：`ci.yml` 10 阻断任务、`ci-windows` 阻断 `windows-coverage`、原生 GitHub `APPROVED` 审查与 Product Approval 门禁 |
| 07 借鉴 DSH | `playbook` | `dsh-v0.3.0-rc.4` | reverified | 2026-12-19 全量复核：22 份预算文档、每链 `maxBytes`、4 节 PR 模板、链接与 SVG 对齐 |
| 08 插件 seam | `analysis` | `dsh-v0.3.0-rc.4` | reverified | 2026-12-19 全量复核：140 `ctx`（67 `core` + 42 `seam` + 30 `service` + 1 `bundle`）、42 seam 四档（18/9/11/4）、`ctx.goals`/`ctx.planMode` 归属 `core`、`web-search-deepseek` 在 `base` 挂载、清除 `_digested/` 引用与 SVG 同步 |
| 10 重度用户体感 | `analysis` | `dsh-v0.3.0-rc.4` | reverified | 2026-12-19 全量复核：单一 `cordis_inspect`、`AgentToolRegistry` 渐进披露、Computer Use 毕业并默认开启、`sessionPersistence(8)`、`fs-observation-policy` 默认关闭及 SVG 同步 |
| 11 原生开发闭环 | `playbook` | `dsh-v0.3.0-rc.4` | reverified | 2026-12-19 全量复核：20 套 `dsh-*` / 共 23 个仓库技能、`adding-a-tool` 与 `ToolStep`/`AgentToolRegistry`/Web 卡片规范及 SVG 同步 |
| 13 专家插件仓 | `playbook` | `dsh-v0.3.0-rc.4` | reverified | 2026-12-19 全量复核：443 包规模、`@deepseek-ai/cordis ^4.2.0`、`settings` 复用插件 `id` 与 5 个内置预设 ID |
| 20 Agent Note 质量 | `playbook` | `dsh-v0.3.0-rc.4` | reverified | 2026-12-19 全量复核：20 套 `dsh-*` / 共 23 个技能、修复两篇已归档 sandbox note 路径与现行 `implemented/` 配对示例 |
| 21 录制会话快照 | `playbook` | `dsh-v0.3.0-rc.4` | reverified | 2026-12-19 全量复核：厘清 390 个 `snapshot.yml` 场景目录（`session 246 / sdk 48 / acp 9 / web 87`，内含 142 个 `cordis.snapshot.yml` 叠层，共 2,344 文件 / 15.10 MiB） |
| 22 规格漂移 | `analysis` | `dsh-v0.3.0-rc.4` | reverified | 2026-12-19 全量复核：17 对 `gen-*/verify-*` + 3 个按需 `gen-*`（共 20）、移除不存在的校验脚本、`docs/AGENTS.md` 无手抄上限、`AGENTS.md` 2,000 词及 SVG 同步 |
| 23 发布物形态 | `playbook` | `dsh-v0.3.0-rc.4` | reverified | 2026-12-19 全量复核：6 个 `apps/`（含 `desktop-publisher`）、默认开启 `ui-cua`、19/2/7 官方 Bundle 分层与 Node `^24.22.3 \|\| >=26.13.1`（含 SVG） |
| 24 插件发布与数据 | `playbook` | `dsh-v0.3.0-rc.4` | reverified | 2026-12-19 全量复核：`ctx.sessionData`、`ctx.sessionProjections` 异步注册与两阶段发布/stopped-unit 隔离、SQLite v3 持久化、`^4.2.0` 与 prerelease semver 规则 |
| 25 Workspace | `mechanism` | `dsh-v0.3.0-rc.4` | reverified | 2026-12-19 全量复核并纠正安全边界倒置：`working_directory` 工具已删除；主机 `ctx.workingDirectory.set()` 写 `workspace-root/change` 且同步移动 `workspace-write` 沙箱、文件树与变更摘要，而 `SessionHeader.cwd` 与侧栏归属仍锚定原项目（含 2 张 SVG） |
| 26 定制工作台发行 | `playbook` | `dsh-v0.3.0-rc.4` | reverified | 2026-12-19 全量复核：同步 `workspace-root/change` 安全边界、修正 `0.0.0.0` 通配符绑定拒绝与 `sessionIds` 字段、Node `^24.22.3 \|\| >=26.13.1` 与 7 模板（含 SVG） |
| 27 运行时编排 | `playbook` | `dsh-v0.3.0-rc.4` | reverified | 2026-12-19 全量复核：5 种内置预设、`packages/team/` 毕业、`tool-subagent` 无 `cwd` 与返回 `<name>`、`dsh-workflow-ptc` 沙箱化 PTC Node 子进程（含 3 张 SVG） |
| 28 探针工作法 | `playbook` | `dsh-v0.3.0-rc.4` | reverified | 2026-12-19 全量复核：`minimal-preset` 2 工具清单与 33 行 `ui.expected.md` 实录、各快照行数及 SVG 同步 |
| 29 keyless 边界 | `mechanism` | `dsh-v0.3.0-rc.4` | reverified | 2026-12-19 全量复核：`docs/testing.md`、`llm-replay`、假 Key 约定与五档证据边界均与当前源码一致 |
| 30 Schemastery 与质量实践 | `mechanism` | `dsh-v0.3.0-rc.4` | reverified | 2026-12-19 全量复核：`vendor/schemastery` `3.20.1`、修复越界 `AGENTS.md#L99` 与 `run-gates.ts` 行号锚点（历史考证日志保留原采样标注） |
| 31 Preset 长期质量 | `playbook` | `dsh-v0.3.0-rc.4` | reverified | 2026-12-19 全量复核：修复 `persona/src/index.ts#L23-L67` 等锚点、补充 `chat` 预设组合说明、清除正文会话视角措辞（外仓 `ai_dsh_company` 采样与执行日志保留原采样日期） |
| 32 质量门禁边界与防绕过 | `analysis` | `dsh-v0.3.0-rc.4` | reverified | 2026-12-19 全量复核并重算实测指标：2,079 抑制（1,221 v8 / 512 oxlint / 220 ts-expect-error / 126 jscpd；1,859 零审计 = 89.4%）、106 `verify-*.ts`（61+45）、24 `run-gates` 模式、11 `.oxlintrc` 覆盖、17 生成对、41 工作流、23 技能、修复本地 `../verify.mjs` 链接与 2 张 SVG |
| 33 前沿 Swarm 立场与多形态 | `analysis` | `dsh-v0.3.0-rc.4` | reverified | 2026-12-25 新建并重构为前浅后深 4 篇 + 4 张白底 SVG：60 秒选型决策树、4 个多 Agent 分镜剧本与 5 条避坑铁律、四角色八形态（含 `dsh-sdk`/`claude-code`/`codex`/`acp`/`oar` 外部 Provider 与 `ssh`/`exec-host`/`im`/`webhook`）、五维源码硬核拆解（`maxActiveSubagents=8`、Checkpoint v7、`worktree`+`sandbox-policy-git`、`auto-review`、`hook-protocol`、`session-auto-resume`）与 7 大真缺口 |

## 版本号能写在哪

- **本页**：写当前基线，唯一一处。
- **正文引用历史 commit 作为证据**：可以，但必须明确作为历史事件（如历史提交、已归档决策记录），不得写成当前基线。
- **正文引用外部文档或本机抽样的当日读数**：可以，明确标出采样日期，不冒充仓库基线。
- **链接 URL**：一律 `blob/master/` 或 `tree/master/`；不把 tag / SHA 写进内容地址。事件与讨论永久链接（`commit/`、`pull/`、`issues/`、`discussions/`）可固定编号或 SHA。

## 版本升级时改什么

| 动作 | 做不做 |
|---|---|
| 改本页的 `baseline` 一处 | 做 |
| 逐条复核受影响结论 | **做**（这是升级的实质工作） |
| 改各篇正文里的基线副本 | 不做（不应存在） |
| 改链接里的 tag 或 SHA | 不做（链接指向 `master`） |
| 把「换了一批 URL」记成「复核完成」 | 不做（改 URL 不等于复核） |
