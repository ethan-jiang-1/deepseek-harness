# Reference 10 · Approval gate（加权批准与合并门槛）

## 一句话

一个 PR 能不能合，由三层互补门禁共同回答：issue-management policy 校验进入 review 的人类 PR 的 metadata（Reference 02）；branch ruleset `27532727` 要求团队 `20755048`（唯一成员 `deepseek-ai-harness`，用户 ID `359032549`）出具原生 GitHub `APPROVED` 审查，由 [`weighted-approval-machine.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.github/workflows/weighted-approval-machine.yml) 在加权批准分数达到 2 分、无有效 `CHANGES_REQUESTED` 且满足 diff-aware 的 **Product Approval** 门禁时提交（本页）；semantic review 由人或 agent 按 `dsh-code-review` 判断语义（Reference 06）。独立工作流 [`weighted-approval.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.github/workflows/weighted-approval.yml) 只负责执行 `/delegate` 委托的旧审查撤回与 review request 调解，并在确认撤回后触发机器重评。

> **外部借鉴切面**：本页记录多维护者大型仓库如何用默认分支可信工作流、原生机器团队审查、`git blame` 生产代码归属权重、按路径触发的 Product Approval 与 `/delegate` 委托构建防篡改合并门槛（`pull_request_target` 绝不检出或执行 PR 代码、读写凭据按阶段拆成独立短时 App token 与受保护环境 PAT 是高价值 GitHub Actions 安全范式）；独立插件仓或中小型仓库无需复制这套积分制。

> On branches covered by ruleset `27532727`, GitHub requires one approval from team `20755048` for all files. Its only member, `deepseek-ai-harness`, approves ready PRs when the weighted score reaches two points, no eligible reviewer has an outstanding change request, and the diff-aware Product Approval requirement holds.
>
> — DSH [`.github/review-ownership/README.md` 的 Summary](https://github.com/deepseek-ai/deepseek-harness/blob/master/.github/review-ownership/README.md#summary)。合并放行由受规则集强制的原生机器审查承担，而不是 commit status 或 check run（ruleset `20925054` 不要求 `weighted approval` commit status，两套加权工作流也不发布任何 commit status 或 decision check run）。

## 1. 加权评分规则

评分参数住在 [`approval-policy.json`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.github/review-ownership/approval-policy.json)：`requiredPoints: 2`、`defaultPoints: 1`，八位评审人（`07akioni`、`CreatixChu`、`imccyu`、`LegGasai`、`tianyicui`、`tianyicui-bot`、`turtle1999`、`turtle2099`）各 2 分。基础规则：

| 事实 | 规则 |
|---|---|
| 谁的批准算数 | 当前在仓库具备 `write` 或 `admin` 权限的评审人给出的有效 `APPROVED`；PR 作者、审批 App bot（`dsh-weighted-approval[bot]`）与机器账号（`deepseek-ai-harness`）均不贡献评审人积分 |
| 2 分评审人 | `approval-policy.json` 点名的八位；其权重不受归属影响 |
| 1 分批准的加权 | `min(2, 1 + 4 × ownedLines / totalLines)`——按当前 base 与评估 head 的 merge base 处的 `git blame`，把被修改或删除的旧生产代码行归属记到评审人头上（0%、12.5%、≥25% 归属分别对应 1、1.5、2 分，封顶 2；无计入行则不加权） |
| 生产代码定义 | `packages/`、`apps/`、`python/`、`native/` 下含 `src/` 的受支持源码文件，以及 `apps/desktop/renderer/`、`packages/experimental/code-runtime-python/py/`、`python/sdk-runtime/runtime-bootstrap.mjs` 与 `packages/experimental/webworker-packer/bin.js`；排除新增行、空行、注释、文档、测试、fixtures、snapshots、vendor、生成文件与构建产物 |
| 作者信用 | `min(100, mergedPRCount) × 11 / 1000`（100 个已合并 PR 封顶 1.1 分），按不可变 account ID 统计本仓库历史、不计当前 PR；**例外：`@turtle2099` 固定获得 `0.2` 分**。作者信用不能单独满足 2 分门槛，也不能委托 |

评分用未舍入值加 `1e-12` 容差判定；当评审人积分已满足门槛，或 PR 处于 draft、存在有效 `CHANGES_REQUESTED` 时，跳过历史查询与 blame 归因。使用 Pygments lexer 区分注释与字符串的分类器位于 [`blame-production.py`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.github/review-ownership/blame-production.py)，按旧路径归因，改名或移动文件不能把旧行移出分母。任何有效评审人的 `CHANGES_REQUESTED` 都会阻止机器批准，无论当前总分是否达到 2 分；`DISMISSED` 清空该评审人的既有决定，pending 或 comment-only 审查不替代其既有决定。

## 2. Product Approval 门禁（Diff-aware）

除了 2 分加权门槛与无 blocking review，[`approval-policy.json`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.github/review-ownership/approval-policy.json) 的 `productApprovalPaths` 声明了一组有序路径 glob（支持 `*`、`?`、`**` 与前导 `!` 排除，覆盖 `apps/desktop/src/**/*`、`packages/*/*/locale/**/*` 以及 `packages/*/*/src/**/*.{js,mjs,cjs,ts,tsx,yaml,yml,svg,md,css}`，并排除 `!packages/core/**/*`、`!packages/test-support/**/*`、`!packages/typert/**/*`）。具备审批资格的 Product Approver 成员列表通过仓库变量 `DSH_PRODUCT_APPROVAL_TEAM` 指定的组织团队名，经 `GET /orgs/{org}/teams/{team_slug}/members` 动态读取：未设置该变量时门禁关闭；而 slug 非法、缺少 `members: read` 令牌、团队不可读或成员为空时，评估显式失败并撤回过期机器批准（fail closed）。

在 `DSH_PRODUCT_APPROVAL_TEAM` 启用时，[`product-approval.mjs`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.github/review-ownership/product-approval.mjs) 对 ready PR 的改动路径做匹配，并执行严格的注释/空白豁免边界：

- **唯一豁免路径**：对非 JSX 的 JS/TS 常规文件（`.js`、`.mjs`、`.cjs`、`.ts`、`.mts`、`.cts`）做原地修改（文件模式保持 `100644` 或 `100755` 不变），且相对 merge base 的 diff 仅改动注释（`//`、`/* */`、`/** */`）与空白字符时，不触发 Product Approval；
- **Fail-closed 范围**：TypeScript 三斜线指令（`/// <reference ... />`、`/// <amd-module ... />`、`/// <amd-dependency ... />`）、`.tsx`/`.jsx`、非脚本文件、新增、删除、重命名、权限模式变更、符号链接、二进制文件、非法 UTF-8 或未闭合词法结构一律 fail closed，要求 Product Approval；
- **放行条件与不可委托性**：一旦命中任意非注释豁免文件，PR 必须获得至少一位该团队成员（且具备当前 `write` 或 `admin` 权限）的**直接有效 `APPROVED` 审查**。PR 作者不能自批，**`/delegate` 不能满足 Product Approval**（对外存在有效委托的团队成员不计为直接批准）。若已有团队成员直接批准，发布器跳过 Git diff 拉取；否则用 `--filter=blob:none` 在隔离临时裸仓拉取 base 与 head、单批预取缺失的候选脚本 blob 并在结束后清理临时目录。缺少 Product Approval 时，`deepseek-ai-harness` 暂扣或撤回批准，`dsh-weighted-approval[bot]` 在状态评论中列出命中的文件（最多 20 条并附超出数量）。

## 3. 原生机器审查、状态评论与 advisory 覆盖提示

[`weighted-approval-machine.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.github/workflows/weighted-approval-machine.yml) 监听 `pull_request_target`（`opened`、`synchronize`、`reopened`、`ready_for_review`、`converted_to_draft`，以及仅限 base 分支变更的 `edited`）、正文或编辑前正文含 `/delegate` 的 `issue_comment`（排除 `dsh-weighted-approval[bot]` 用户 ID `345756341` 自身评论）、经零权限 [`weighted-approval-review-event.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.github/workflows/weighted-approval-review-event.yml)（`pull_request_review` 的 `submitted`/`dismissed`）通过 `workflow_run` 转交的审查事件、来自默认分支的 `workflow_dispatch`（传 `pull_number` 用于手动重评恢复），以及 `weighted-approval.yml` 在确认撤回委托旧审查后的 `workflow_call`。生产环境设置 `DSH_APPROVAL_REVIEW_SCOPE=all`（未设置则关闭原生发布，填十进制 PR 号则只作用于该 PR）。

同一工作流对每个非 draft 评估先运行独立的只读 `review_coverage` job：检出默认分支解析目标 PR，再稀疏检出该 PR head 的 `README.md` 以读取 Git 历史，调用 `deepseek-harness/deepseek-harness-check@master` 的 `review` 模式（显式 `publish-check-run: 'false'`），向 `evaluate` job 输出单行 `review_result`（含 `schemaVersion`、`complete`、`markdown`）及解析到的 `head_sha`。`review_coverage` 不持有 PAT、环境 secret 或任何写令牌；该结果纯属 **advisory**——从不改变积分、阻塞项或机器批准决定，且其失败不会跳过 `evaluate`（`if: !cancelled()`）。`evaluate` 仅在 `head_sha` 与当前评估 PR head 一致时接受该结果，防御性剥离 `@` 提及并将渲染 Markdown 插入状态评论；缺失、head 失配或格式异常则标注为 unavailable。独立的 [`pr-check-after-approve.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.github/workflows/pr-check-after-approve.yml) 只保留 `Policy / Approve Check`（按 `MERGE_POLICY_HEAD_DIFF` 执行 `head-diff` 模式），不发布 `Policy / Reviewer Check`。

机器发布器 [`publish-approval.mjs`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.github/review-ownership/publish-approval.mjs) 按三类评估结果更新 PR 表面：

| 评估状态 | PR 上的实际输出 |
|---|---|
| Ready 且全部策略满足 | 忽略 `COMMENTED`/`PENDING`；若最新决定性机器审查已是带标记的 `APPROVED` 且指向当前 head 或正文一致，则不重复提交；否则以 `deepseek-ai-harness` 对当前 head 提交含分数明细的 `APPROVED`。advisory 覆盖未完成时创建或更新状态评论，覆盖完成或 unavailable 时删除该评论 |
| Ready 但分数不足、被阻塞或缺少 Product Approval | 撤回 `deepseek-ai-harness` 既有带标记批准；`dsh-weighted-approval[bot]`（用户 ID `345756341`，首行标记 `<!-- weighted-approval -->`）创建或更新状态评论，列出分数、缺口、阻塞/未决审查、命中的 Product Approval 文件与 advisory 评审覆盖提示 |
| Draft | 撤回 `deepseek-ai-harness` 既有带标记批准，并删除状态评论 |

由于两套生效 ruleset 均不因 push 自动撤回旧批准，核验一个 PR 是否真过关时必须同时确认：① `weighted-approval-machine` 已成功评估当前 head；② 用户 ID `359032549`（`deepseek-ai-harness`）的最新决定性审查是带标记的 `APPROVED`（不要用总批准数或旧状态评论代替）。受覆盖分支严禁使用机器账号提 PR——GitHub 禁止自批，且其它账号无法满足团队 `20755048` 要求。漏评或评估失败恢复时，先排除故障再从默认分支手动 dispatch `weighted-approval-machine.yml` 并传入 `pull_number`。

## 4. `/delegate`：积分转移与独立委托工作流

> Post `/delegate @username` as the entire text of a PR conversation comment. Both participants need write or admin permission; neither may be the PR author or a publisher account. Your points count only while the recipient has an effective approval.
>
> — DSH [`.github/review-ownership/README.md` 的 Delegating points](https://github.com/deepseek-ai/deepseek-harness/blob/master/.github/review-ownership/README.md#delegating-points)。

委托规则要点：命令必须是 PR 会话评论的全部文本（引号、审查正文与行内评论均不算）；双方均须具备 `write` 或 `admin` 权限，且都不是 PR 作者或发布账号。同一发送者按评论创建时间由最新有效命令胜出；编辑后的命令仅在 GitHub 标识原作者为最后编辑者时生效，删除最新命令可恢复更早一条。发送者此后提交的任何审查（包括 comment-only 审查与行内 “Add single comment”）都会收回积分，撤回该审查不会恢复旧委托（需重发命令）。接收者的批准被撤回或改为 `CHANGES_REQUESTED` 时委托积分停计，但委托关系保留至其下一次有效批准；发送 `/delegate @自己` 可主动取消。委托不可传递（仅转移自身权重），作者信用不可委托，**不能满足 Product Approval**，且其他评审人的 `CHANGES_REQUESTED` 仍阻塞合并。

[`weighted-approval.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.github/workflows/weighted-approval.yml) 专职在 ready PR 上运行 [`check-approval.mjs`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.github/review-ownership/check-approval.mjs) 调解委托（**不计算也不发布批准分数**）：撤回发送者被委托取代的既有 `APPROVED`/`CHANGES_REQUESTED` 审查，并向尚未批准或未被请求的接收者发起 review request；撤回失败时停止新增请求，而只要至少一次撤回已确认（`outputs.dismissed == 'true'`），即使后续步骤失败也会经 `workflow_call` 调用 `weighted-approval-machine.yml` 触发机器重评（仅显式按名转发 `DSH_APPROVAL_BOT_TOKEN` 与 `DSH_APPROVAL_APP_PRIVATE_KEY`，严禁 `secrets: inherit`）。

## 5. 信任边界与凭据隔离

> Both weighted workflows execute policy from the trusted default branch and declare `permissions: {}`. The evaluation job never checks out pull-request code.
>
> — DSH [`.github/review-ownership/README.md` 的 Security](https://github.com/deepseek-ai/deepseek-harness/blob/master/.github/review-ownership/README.md#security)。

两套加权工作流（`weighted-approval-machine.yml` 与 `weighted-approval.yml`）全部声明 `permissions: {}`，从不读取或回退到默认 `github.token`，所有关键 action 步骤锁定 commit SHA，凭据按最小权限物理切分：

- **只读 App 安装令牌（`contents: read`、`pull-requests: read`）**：在检出默认分支前签发并强制非空校验，用于检出受信任的默认分支策略、安装依赖与全部仓库只读 API/Git 拉取（`review_coverage` job 同样只持此只读令牌，对 PR head 仅稀疏检出 `README.md` 读历史而不执行任何 PR 代码）；
- **团队成员只读 App 令牌（`members: read`）**：仅当 `DSH_PRODUCT_APPROVAL_TEAM` 非空时单独签发，只用于读取团队成员列表，评估前即从 `process.env` 删除并从子进程环境剥离；
- **独立写评论/委托 App 令牌（仅 `pull-requests: write`）**：用于委托撤回/请求或状态评论写入，写评论前同时校验同次签发的 `COMMENT_TOKEN` 与 `COMMENT_APP_SLUG`（拒绝 `dsh-weighted-approval` 之外的任何 slug），并按 Bot 用户 ID `345756341` 与首行标记识别自有评论；两套工作流均不申请 `statuses: write` 或 `checks: write`；
- **机器用户 PAT（`DSH_APPROVAL_BOT_TOKEN`）**：仅存放在受保护的 `weighted-approval` environment 中（部署规则锁定只允许 `master`、无 tag 规则、关闭管理员绕过），仅由 `weighted-approval-machine.yml` 的 `evaluate` job 使用，首次写审查前经 `/user` 核验账号 ID 与 login，绝不用于普通读操作或回退到 job token；
- **零权限事件中继**：[`weighted-approval-review-event.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.github/workflows/weighted-approval-review-event.yml) 权限为空，仅通过 `run-name` 传递十进制 PR 号，消费端拒绝非法标题或无法解析到当前 PR 的编号。

评分、委托、作者信用、原生机器审查迁移、状态检查退役及评论内评审覆盖的历史决策记录均已封存为归档 Agent Note（仅作历史参考，非现行规范权威）：[production blame approval weight](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/archived/process/2026-09-11-production-blame-approval-weight.md)、[PR approval delegation](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/archived/process/2026-09-15-pr-approval-delegation.md)、[author approval credit](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/archived/process/2026-09-16-author-approval-credit.md)、[weighted approval as review](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/archived/process/2026-11-18-weighted-approval-as-review.md)、[retire weighted approval checks](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/archived/process/2026-12-03-retire-weighted-approval-checks.md) 与 [review coverage in weighted approval](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/archived/process/2026-12-08-review-coverage-in-weighted-approval.md)。

## 6. merge 在历史上呈现的形态

在可复核的 git 历史窗口内（2026-07-30 起的产品提交样本），产品变更的主落地形态是 **GitHub merge commit**：约三分之一的 commit 是 merge，PR merge 标题携带 PR 号（例如 `dsh-v0.1.7-rc.1` "Merge pull request #5073 from deepseek-harness/rel/dsh-0.1.7-rc.1"）。次要形态是自定义标题的 2 父 merge（PR #5061 的交付提交 "fix(plugins): deny incompatible bundles … (#5061)"）与少数 squash 成单 commit 的落地。PR 大小分布很宽：在 2026-09 采样的连续 100 个 PR merge 中，commit 数中位数为 3、众数为 2（约五分之一的 PR 是单 commit），大 PR 可达数十个 commit。分支命名并存两类前缀：类型前缀（`feat/`、`fix/`、`rel/`）与执行者命名空间（`worktree/`、`codex/`、`turtle/`、`ihsiang/`），常带日期后缀（`fix/preset-ui-20260921`）。分支改写与依赖式 PR 栈的落地纪律见 [Reference 07](./07-push-merge-stacked-prs.md)。

## 7. 三道门禁各管什么

| 门禁 | 回答 | 不回答 |
|---|---|---|
| issue-management policy（Reference 02） | 进入 review 的人类 PR 的 Issue 引用、kind/area/priority 元数据是否合规 | 批准分数、Product Approval、语义质量 |
| weighted approval（本页） | 具备写权限的评审人是否累计出 2 分批准、无 blocking review、且在触及产品路径时具备直接的 Product Approval（由团队 `20755048` 成员 `deepseek-ai-harness` 以原生 `APPROVED` 审查落实） | 实现是否正确、意图是否合理 |
| semantic review（Reference 06） | 实现、文档、证据是否真的符合意图与决定 | 替代运行检查或用户决定 |

三道都过，PR 才是 GitHub 眼中可 merge 的状态；任何一道失败，作者继续在同一分支修正并 push。

## 证据入口

- DSH [`.github/review-ownership/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.github/review-ownership/README.md)：ruleset `27532727` 机器团队审查、加权评分、Product Approval、`/delegate`、advisory 评审覆盖、安全与恢复的权威说明。
- DSH [`approval-policy.json`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.github/review-ownership/approval-policy.json)：分数门槛、八位 2 分评审人名单与 `productApprovalPaths` 路径规则。
- DSH [`weighted-approval-machine.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.github/workflows/weighted-approval-machine.yml)、[`weighted-approval.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.github/workflows/weighted-approval.yml) 与 [`weighted-approval-review-event.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.github/workflows/weighted-approval-review-event.yml)：原生机器审查与 advisory 覆盖、委托调解、事件中继及凭据隔离。
- DSH [`publish-approval.mjs`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.github/review-ownership/publish-approval.mjs)、[`product-approval.mjs`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.github/review-ownership/product-approval.mjs)、[`check-approval.mjs`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.github/review-ownership/check-approval.mjs) 与 [`blame-production.py`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.github/review-ownership/blame-production.py)：机器发布器、Product Approval 分类器、委托调解与生产代码行归因实现。
- DSH [`dsh-code-review` skill](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/skills/dsh-code-review/SKILL.md)：语义评审层的工作方式。
- DSH 已归档历史决策记录（冻结快照，非现行权威）：[production blame](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/archived/process/2026-09-11-production-blame-approval-weight.md)、[delegation](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/archived/process/2026-09-15-pr-approval-delegation.md)、[author credit](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/archived/process/2026-09-16-author-approval-credit.md)、[machine review](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/archived/process/2026-11-18-weighted-approval-as-review.md)、[retire checks](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/archived/process/2026-12-03-retire-weighted-approval-checks.md)、[review coverage](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/archived/process/2026-12-08-review-coverage-in-weighted-approval.md)。
