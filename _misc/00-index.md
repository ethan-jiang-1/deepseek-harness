# `_misc` · 杂项目录

> **维护宪章**：[`CORPUS-CHARTER.md`](./CORPUS-CHARTER.md)。改本目录前先读它——引用形态、版本号能写在哪、升级时改什么不改什么、以及为什么这些规则是强制而不是建议。它优先于任何单轮记录。

**本目录内容不重要。除非任务明确指定，不要读取本目录下的内容。**

例外：下列两个子目录与一页文档是**长期维护的参考**，涉及相关主题时应当主动查阅，而非当作一次性材料——
[`dsh-global-upgrade/`](./dsh-global-upgrade/00-index.md)（升级执行包）、
[`dsh-housekeeping/`](./dsh-housekeeping/00-index.md)（全局实例打扫与整理）与
[`dsh-global-launch.md`](./dsh-global-launch.md)（启动全局 DSH Web）。其余子目录仍按上一条处理；使命已结束的语料在 [`_archive/`](./_archive/00-index.md)，不在此层暴露。

本目录收纳低重要性的杂项，避免在项目其它位置新开目录：

| 子目录 | 内容 | 性质 |
|--------|------|------|
| [`_archive/`](./_archive/00-index.md) | 使命已结束的语料归档：`_references/`（外部文献冻结副本）、`_scratch/`（草稿本）、`_eval_harness/`（任意仓库体检评估方法）、`dimagent-oauth/`（DimAgent 插件运维） | 只进不出；内容按各自原性质保留，需用时按其自带索引取用（2026-12-22 归档） |
| [`dsh-global-launch.md`](./dsh-global-launch.md) | **怎么启动全局 DSH Web**：一条命令、URL/token 的来源、默认 host 与 port、provider 凭据在哪、启动失败对照表 | 长期维护的操作页；防止把全局版起成本仓库的源码版 |
| [`dsh-global-upgrade/`](./dsh-global-upgrade/00-index.md) | DSH 全局安装升级执行包（快照记录 `0.2.1-rc.2` → `0.2.1-rc.3`；通用脚本升级 `0.2.2+` 需 `Node ^24.22.3 || >=26.13.1`）：命令行升级与插件顺序、验收清单、回滚步骤、调研证据 | 供另一个 Agent 或人工照单执行；只走全局 npm 与 `dsh plugin`，不依赖本仓库 |
| [`dsh-housekeeping/`](./dsh-housekeeping/00-index.md) | 全局实例打扫与整理执行包：会话树瘦身的判定规则与命令块（双命名形态的坑、每组最新 + 21 天窗口的现行口径）、三代归档与旧备份的清理账本（2026-12-18）、事故与痛点记录（12-17 假死及其 12-21/22 复发验证、12-18 原生崩溃、升级中间态红灯、慢性加载慢）与应对方向 | 定期清扫窗口照单执行；账本与口径 2026-12-18 定稿 |
| [`plugin-migration-0.2.2-to-0.3.0/`](./plugin-migration-0.2.2-to-0.3.0/00-index.md) | DSH 插件升级适配与体验全景手册（`0.2.2` → `0.3.0`）：Session 拆包、工具注册表、执行宿主改名、React 19、Client UI/槽/设置页、领域新包（连接器/IM/语音/CUA/账号）、SDK/Headless，以及**本机已装插件兼容性核查**（`07`）与**可执行升级计划**（`08`） | 供外部 DSH 插件仓库对照适配 `0.2.2` → `0.3.0` 的接口/配置变更；也供本机 `~/.dsh/profiles/` 升级照单执行 |

当前、经核验的 DSH 机制解读在 [`../_digested/00-index.md`](../_digested/00-index.md)；跨材料二次研究在 [`../_faq_on_digested/00-index.md`](../_faq_on_digested/00-index.md)。

## 验证

修改本目录后运行：

```sh
node _misc/verify.mjs
```

最小卫生检查：严格 UTF-8、LF 与单个结尾换行、相对链接与锚点可解析（允许爬出到兄弟语料目录）。跳过规则按目录名匹配，随 `_archive/` 归档继续生效：`_archive/_scratch/` 不检查；`_archive/_references/` 是冻结存档，只做卫生检查、内容不改。

宿主门禁的预期红：`verify-doc-budgets` 在 0.3.0 起会全仓扫描 `AGENTS.md`，本地语料自带的 `_digested/AGENTS.md` 与 `_dsh_plugin_agent_ready_development/AGENTS.md` 不在上游 manifest 里，因此 `pnpm run test:docs` 的 doc budgets 一项对本地语料预期为红（产品树 `scripts/` 属 6 项例外之外，不能加 manifest entry）。另有仓库根的 `verify-repository-references` 拒绝维护文件里出现真实 commit 标识符，而 `_references/` 的冻结副本与相邻语料按各自引用规范保留提交号，因此该门禁对本目录预期为红；本目录的权威校验器是上面的 `verify.mjs`。
