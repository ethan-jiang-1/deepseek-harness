# `_misc` · 杂项目录

> **维护宪章**：[`CORPUS-CHARTER.md`](./CORPUS-CHARTER.md)。改本目录前先读它——引用形态、版本号能写在哪、升级时改什么不改什么、以及为什么这些规则是强制而不是建议。它优先于任何单轮记录。

**本目录内容不重要。除非任务明确指定，不要读取本目录下的内容。**

例外：下列两个子目录与一页文档是**长期维护的参考**，涉及相关主题时应当主动查阅，而非当作一次性材料——
[`dsh-global-upgrade/`](./dsh-global-upgrade/00-index.md)（升级执行包）、
[`dimagent-oauth/`](./dimagent-oauth/00-index.md)（DimAgent 插件运维）、
[`dsh-housekeeping/`](./dsh-housekeeping/00-index.md)（全局实例打扫与整理）与
[`dsh-global-launch.md`](./dsh-global-launch.md)（启动全局 DSH Web）。其余子目录仍按上一条处理。

本目录收纳低重要性的杂项，避免在项目其它位置新开目录：

| 子目录 | 内容 | 性质 |
|--------|------|------|
| [`_references/`](./_references/00-index.md) | 项目启动时收集的外部架构分析文章副本 | 冻结存档，仅按需查阅 |
| [`_scratch/`](./_scratch/00-index.md) | 草稿本：在本项目内落盘的临时输出与草稿 | 可丢弃，git 不跟踪内容 |
| [`_eval_harness/`](./_eval_harness/00-index.md) | 给任何仓库做体检的评估方法：开发 Harness（仓库对 agent 的可参与性）与运行时 Harness（agent 产品本身的运行时）；每套分**粗粒度**（先过一遍）与**细粒度**（按需深挖） | 自包含、可直接使用；评估依据与职责见其 `00-index.md` |
| [`dsh-global-launch.md`](./dsh-global-launch.md) | **怎么启动全局 DSH Web**：一条命令、URL/token 的来源、默认 host 与 port、provider 凭据在哪、启动失败对照表 | 长期维护的操作页；防止把全局版起成本仓库的源码版 |
| [`dsh-global-upgrade/`](./dsh-global-upgrade/00-index.md) | DSH 全局安装升级执行包（快照记录 `0.2.1-rc.2` → `0.2.1-rc.3`；通用脚本升级 `0.2.2+` 需 `Node ^24.22.3 || >=26.13.1`）：命令行升级与插件顺序、验收清单、回滚步骤、调研证据 | 供另一个 Agent 或人工照单执行；只走全局 npm 与 `dsh plugin`，不依赖本仓库 |
| [`dsh-housekeeping/`](./dsh-housekeeping/00-index.md) | 全局实例打扫与整理执行包：会话树瘦身的判定规则与命令块（双命名形态的坑、每组最新 + 21 天窗口的现行口径）、三代归档与旧备份的清理账本（2026-12-18）、事故与痛点记录（12-17 假死、升级中间态红灯、慢性加载慢）与应对方向 | 定期清扫窗口照单执行；账本与口径 2026-12-18 定稿 |
| [`dimagent-oauth/`](./dimagent-oauth/00-index.md) | `@arcships/dsh-dim-oauth` 的长期使用经验：接入排查、UA 白名单机制、日常操作手册、模型清单、速查事实 | 长期维护的 vendor 参考；**操作手册部分是日常主入口** |
| [`plugin-migration-0.2.1-to-0.2.2/`](./plugin-migration-0.2.1-to-0.2.2/00-index.md) | DSH 插件升级适配与体验全景手册（`0.2.1` → `0.2.2`）：既包含 Cordis/Session/Projection、Agent Team 毕业与 Subagent、条件工具与 PTC/LLM/FS、Client UI/菜单/多语言、各领域包的全部破坏性变化与自检命令，也包含面向终端用户的 UI / UX 改善与新增可选体验全景（`06`） | 供外部 DSH 插件仓库对照适配 `0.2.1` → `0.2.2` 的接口/配置变更，以及产品与终端用户评估升级后的 UI/UX 收益 |
| [`plugin-migration-0.2.2-to-0.3.0/`](./plugin-migration-0.2.2-to-0.3.0/00-index.md) | DSH 插件升级适配与体验全景手册（`0.2.2` → `0.3.0`）：Session 拆包、工具注册表、执行宿主改名、React 19、Client UI/槽/设置页、领域新包（连接器/IM/语音/CUA/账号）、SDK/Headless，以及**本机已装插件兼容性核查**（`07`）与**可执行升级计划**（`08`） | 供外部 DSH 插件仓库对照适配 `0.2.2` → `0.3.0` 的接口/配置变更；也供本机 `~/.dsh/profiles/` 升级照单执行 |

当前、经核验的 DSH 机制解读在 [`../_digested/00-index.md`](../_digested/00-index.md)；跨材料二次研究在 [`../_faq_on_digested/00-index.md`](../_faq_on_digested/00-index.md)。

## 验证

修改本目录后运行：

```sh
node _misc/verify.mjs
```

最小卫生检查：严格 UTF-8、LF 与单个结尾换行、相对链接与锚点可解析（允许爬出到兄弟语料目录）。`_scratch/` 不检查；`_references/` 是冻结存档，只做卫生检查、内容不改。

宿主门禁的预期红：`verify-doc-budgets` 在 0.3.0 起会全仓扫描 `AGENTS.md`，本地语料自带的 `_digested/AGENTS.md` 与 `_dsh_plugin_agent_ready_development/AGENTS.md` 不在上游 manifest 里，因此 `pnpm run test:docs` 的 doc budgets 一项对本地语料预期为红（产品树 `scripts/` 属 6 项例外之外，不能加 manifest entry）。另有仓库根的 `verify-repository-references` 拒绝维护文件里出现真实 commit 标识符，而 `_references/` 的冻结副本与相邻语料按各自引用规范保留提交号，因此该门禁对本目录预期为红；本目录的权威校验器是上面的 `verify.mjs`。
