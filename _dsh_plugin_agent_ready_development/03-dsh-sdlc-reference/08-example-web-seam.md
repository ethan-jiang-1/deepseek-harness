# Reference 08 · Historical evidence（历史证据）的边界

## 一句话

Web capability seam（Web 能力 seam）的 git 历史直接证明了“提案 → 代码/文档/测试交付 + implemented 记录”这一核心段；它没有仓库内证据证明对应 Issue、Plan Mode、GitHub review 或当时运行的 checks，不能被当作现行全流程的完整样本。

> **外部借鉴切面**：代码库考古时，Git 提交树只能证明「哪些源码、文档、测试与决策记录在同一原子切片落地」，不能反推当时的 Issue 讨论、会话计划、评审线程或历史门禁规则；核验现行规范永远以 `HEAD` 的权威 owner 与可执行校验器为准。

> The model-facing API must stay stable while backends change. [...] Providers do not register tools. Providers register capabilities.
>
> — DSH Web capability seam Agent Note 的 [“Problem”](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/archived/architecture/2026-06-24-web-capability-seam.md#problem) 与 [“Decision”](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/archived/architecture/2026-06-24-web-capability-seam.md#decision)。这两句给出案例真正拥有的设计问题和已交付决定；git 历史只用来核对它在各 commit 中处于什么状态。

![Web seam 历史记录从 proposal 到 Agent Note 迁移的四个 commit](./figures/web-seam-history.svg)

## 1. 四个 commit 各自提供什么证据

| 提交日期与准确标题（样本标记） | 可观察变更 | 能证明 |
|---|---|---|
| 2026-06-25 13:59:34 +08:00 · `docs: propose web capability seam`（提案） | 新增 proposed Web seam RFC，并登记 proposed 索引 | 实现前存在一份仓库内提案 |
| 2026-06-25 15:04:12 +08:00 · `Add web capability seam: ctx.web, search/fetch providers, web tools`（交付） | RFC 移到 implemented；新增 `packages/web/**`、tests、README，并更新 architecture/package map | 代码、当前文档、行为测试和 implemented 记录在同一 commit 交付 |
| 2026-07-05 22:58:25 +08:00 · `docs(rfc): define and enforce a uniform RFC format; adopt it across the corpus`（格式统一） | 统一 RFC 格式，把 `Proposal/Tests/Risks` 改成 `Decision/Testing/Consequences` | 现行 implemented skeleton 的正文改写发生在独立格式变更中 |
| 2026-07-19 22:50:49 +08:00 · `Rename RFCs to Agent Notes`（迁移） | `docs/rfc/**` 迁到 `.agents/notes/**` 并改名 Agent Note | 当前记录路径和术语来自后续 corpus migration |

## 2. 实现 commit 还不符合现行 Note 格式

`交付样本` 确实把 proposed RFC 移到 implemented 并将 status 改为 implemented，但正文仍保留：

```text
## Proposal
## Tests
## Migration plan
## Risks
```

`格式统一样本` 才把它改写成 implemented 记录的现在式 skeleton。现行 `verify-agent-note-format` 会拒绝只移动路径和 status 的做法；这个历史差异说明案例不能反推“当时已经执行现行规则”。当前规则应从 `.agents/notes/README.md` 和 verifier 读取。

## 3. 核心交付段的文件证据

`交付样本` 同时包含：

- `packages/web/web` 的 capability definition 与 tests；
- Exa、Perplexity 和 local fetch providers 的 source、README 与 tests/e2e；
- model-facing `tool-web` consumer 的 source、README、integration/load-path/tool tests；
- `docs/architecture.md` 与 `packages/README.md` 更新；
- proposed RFC 到 implemented RFC 的 move。

这组文件足以支持“交付 bundle 同时更新实现、当前文档、行为证据和决定记录”，但不能证明每一种现行 required evidence 都已经存在。例如现行 product-visible snapshot 义务、Agent Note triplet 和格式 gate 是别处拥有的当前规则。

## 4. 明确缺失的证据

| 流程问题 | 这个 git 样本能否回答 |
|---|---|
| 是否有 Issue 固定验收 | 不能；Issue 不在 repository git tree |
| 是否使用 Plan Mode | 不能；没有相关 session log |
| 是否经过 GitHub semantic review | 不能；review thread 不在 commit tree |
| push 前运行了哪些命令 | 不能；commit 不记录本地 command evidence |
| 哪些 CI jobs 通过 | 不能；需要对应 GitHub run 状态 |
| 是否完成代码、README、architecture、tests 和 decision record 的共同交付 | 能；同一 commit tree 可核对 |
| Web seam 的原始设计决策记录落点在哪里 | 能；已封存的归档 Agent Note 路径可核对（当前行为由 `docs/subsystems/web.md`、`docs/capability-seams.md` 与 `packages/web/` 拥有） |

## 5. 归档历史记录与现行权威的分界

该决策记录现位于冻结归档路径 [`.agents/notes/archived/architecture/2026-06-24-web-capability-seam.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/archived/architecture/2026-06-24-web-capability-seam.md)，保留 `Agent Note` 标题、`Status: implemented`、`Archived:` 归档日期，以及 `Decision`、`Testing`、`Alternatives considered` 和 `Consequences`。按 [Reference 01](./01-agent-note-lifecycle.md) 的归档规则，它是**永久冻结的历史决策快照，不再作为当前行为的权威来源**；Web seam 的现行架构、契约与实现分别由 [`docs/subsystems/web.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/subsystems/web.md)、[`docs/capability-seams.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/capability-seams.md) 与 [`packages/web/`](https://github.com/deepseek-ai/deepseek-harness/tree/master/packages/web) 拥有，旧 commit 只用于解释这份历史记录怎样走到归档前的位置。

## 怎样复核历史样本

复核者需要含上述历史对象的 DSH checkout；只有 release tree 或浅克隆不保证这些对象存在。按表中的准确标题和带时区时间定位提交，确认唯一匹配后检查该提交的文件树、diff 与父提交；不要用相近标题替代。检查重点分别是 proposal 文件、同笔交付的源码/README/tests、implemented 正文格式，以及目录迁移。

含完整 Git 历史的仓库检出可逐一核对这四个历史对象的时间、标题与对应文件；独立源码快照或浅克隆不携带这些历史 Git 对象。无法取得对应历史时，四个样本应视为待复核，现行机制仍以 DSH `master` 分支的一手来源为准。

## 证据入口

- DSH [已归档的 Web seam Agent Note](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/archived/architecture/2026-06-24-web-capability-seam.md)：冻结的历史决策记录（原始三角色职责、provider selection 和稳定 tool schema 决定；非当前行为权威）。
- DSH [Web Access 子系统参考](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/subsystems/web.md) 与 [Capability Seams 图谱](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/capability-seams.md)：Web capability seam 的现行公开契约与服务关系。
- DSH [Agent Note 规则](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/README.md)：当前 lifecycle、归档冻结语义与 implemented 正文格式，用来解释历史文件为什么不能充当现行规范。
- DSH [Web packages](https://github.com/deepseek-ai/deepseek-harness/tree/master/packages/web)：Definition、Providers、Consumer、README 与 tests 的当前源码落点。
