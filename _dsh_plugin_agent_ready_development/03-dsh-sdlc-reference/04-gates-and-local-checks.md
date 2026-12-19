# Reference 04 · Evidence routing（证据路由）

## 一句话

DSH 把可机械检查的规则接到会失败的顶层命令；push 前按 outgoing diff（待推送差异）选择最小可信证据，Pull Request CI 再运行远端矩阵。Focused evidence（聚焦证据）与 exhaustive CI（穷举式 CI）是先后两层，不是二选一。

> **外部借鉴切面**：可直接迁移「本地按待推送 diff 跑最窄相关检查（省时高反馈）+ 远端 PR CI 跑全量覆盖率与跨平台矩阵（兜底防漏）」的双层成本分工，以及「诚实报告实际运行过的命令，绝不宣称未跑过的套件已绿」的 Agent 汇报纪律；主仓内部的 `run-gates.ts` 分组拓扑与冻结归档 hook 无需原样照搬。

> Match evidence to the surface: focused behavior tests, model/user-output snapshots, `doc-sync` for docs, built smokes for published paths, and real-API e2e for providers.
>
> — DSH [根 `AGENTS.md` 的 “Run relevant checks locally”](https://github.com/deepseek-ai/deepseek-harness/blob/master/AGENTS.md#run-relevant-checks-locally)。这条 standing order 定义本地证据按改动面选择，而不是默认运行全部检查。

![从 outgoing diff 到本地证据、PR CI 与语义 review](./figures/evidence-routing.svg)

## 1. 检查逻辑与执行环境分属两边

| owner | 责任 |
|---|---|
| `package.json`、`scripts/run-gates.ts`、各 verifier/test | 定义检查逻辑、依赖、失败退出和聚合命令 |
| `dsh-pre-push-checks` | 根据真实 outgoing scope 选择 push 前相关证据 |
| `.github/workflows/ci.yml` | 定义 PR 触发、runner、权限、并发、缓存、job 依赖与结果聚合 |
| Git hooks（[`lefthook.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/lefthook.yml)） | pre-commit 修 staged lint 并查 whitespace/vendor metadata；pre-push 只跑 incremental typecheck；另有冻结层归档门禁（见下） |
| reviewer | 判断意图、设计、prose 和测试场景是否真的匹配；绿色检查不建立这些语义属性 |

`.github/` 因而是流程的一部分，但不是检查清单的唯一 owner。Workflow 调用 `check:ci:*`，具体 gate inventory 继续由仓库脚本维护。

**一个必须记住的例外：冻结层有一道自己的 git hook 门禁。** `lefthook.yml` 里除常规 job 外还注册了 `archived agent notes`，它同时挂在 `pre-commit` 与 `pre-merge-commit` 上：

```yaml
    - name: archived agent notes
      glob: '.agents/notes/archived/**'
      run: node_modules/.bin/tsx scripts/verify-archived-agent-notes.ts
```

它的语义与前一行那类「staged 修 lint」不同：

| 维度 | 内容 |
|---|---|
| 触发条件 | 只要 staged 命中 `.agents/notes/archived/**` 就跑 |
| 扫描范围 | **全量**，不是只查 staged：命令没传 `{staged_files}`，也没用 `--cached` |
| 失败后果 | 提交被拒（不是 CI 红灯，也不是「稍后再修」） |
| 基线 | 本地默认基线是 `HEAD`，CI 注入受信的 `DSH_ARCHIVE_BASE_REF`。注意 `pre-commit` 在 commit **之前**跑，此时 `HEAD` 仍是父提交，所以两者比的是同一个东西——改动前的提交，**不存在本地比 CI 宽这回事** |
| 为什么放在钩子里 | 归档 triplet 一旦封印就不能再编辑、翻译、移动或删除，改错无法在同一分支上用后续提交就地扶正——而测试、快照、构建都能重跑 |

两侧跑的是同一个脚本、同一套规则，只是时机不同：`doc-sync` 里的 `verify-archived-agent-notes` 是全仓检查，钩子里的那次是在改动发生的瞬间拒绝。

Skill、repository gate、GitHub workflow 和 semantic review 的一般职责分工由 [程序化记忆：Skills](../01-general-repo-harness/03-skills-as-procedural-memory.md) 统一说明；本页只保留 push 前与 PR CI 的精确证据路由。

## 2. 先解析 outgoing scope

`dsh-pre-push-checks` 先确认 checkout 和 branch，再验证 live PR base 或 stack parent，并运行：

```sh
pnpm --silent run change-scope --base <verified-base-ref>
```

报告区分 merge-base 以来的 committed paths 与当前 staged、unstaged、untracked paths。Base retarget 或 merge 后要重新解析 scope，因为组合后的 diff 可能触及新的行为；命令不会猜测或 fetch base。

## 3. 每种改动选择会抓住其 regression 的证据

| 改动面 | 本地相关证据 |
|---|---|
| package 或 script 行为 | owning Vitest file/test name；跨包共享行为再扩到相邻 package |
| docs、Agent Notes、catalog、doc-linked comments | `pnpm run doc-sync`；文档 workflow 要求时加 full lint |
| 非平凡的 model、protocol 或 human-visible 变化 | 同一 PR 必须新增或更新 keyless recorded-session scenario；非 session 驱动的 expected output 另跟 owning app/package/script 走 |
| manifest、public export、build config、worker/bin、built runtime | `build:artifacts` 产出后跑 `build:check`（或一次 `build` 同时做两步）、相关 hygiene 与 built-artifact smoke |
| real provider 或 agent behavior | 有 credentials 时运行对应 e2e target，绝不输出 secrets |

该表描述 DSH 主仓要求。产品可见插件还必须通过 Loader 与 app/process 的 non-unit real-composition 测试（独立插件仓的完整脚手架见 [插件门禁与 CI Harness](../02-dsh-plugin-harness/06-plugin-gate-and-ci-harness.md)）；普通示例、局部单测、真实 API e2e 与决定记录均不能自动替代非平凡模型、协议或用户可见变更的 recorded-session 场景。安装 smoke 证明发布产物可加载执行，真实 provider e2e 证明外部 API 交互；二者各有观察对象。

agent 看见的请求、可回放会话和外部世界各自固定什么、例外是什么、哪份原文拥有规则，由 [Reference 12](./12-agent-contract-evidence.md) 说明。本页只保留 outgoing diff 到命令的路由。

测试选择和 coverage 选择是两件事。Focused coverage 要同时指定 owning tests 与受影响 source include，并在该 source 范围继续满足 per-file 100%；不能用 `--passWithNoTests`、降低 threshold 或人为缩小 include 掩盖缺口。

本地不因“准备 commit/push”重复一个已经通过且未被新改动失效的检查，也不专门重跑 typecheck 去复制 pre-push hook。全库 rehearsal 只用于用户明确要求、CI 诊断或无法可信拆分的仓库级变更。

## 4. PR CI 承担穷举与平台信号

PR 的远端检查由三条按 `pull_request` 触发、并在同一 ref 出现新 head 时自动取消旧 run 的工作流协同承担，各自输出独立的 branch-protection 聚合结论（以下归纳证据类别，不展开逐步明细）：

- **`.github/workflows/ci.yml`（Linux 主矩阵 → `all checks passed`）**：聚合 10 项 blocking job——`publisher-isolated`（Linux/macOS 独立安装冒烟）、`node-24`（`node 24 / static` 静态门禁）、`node-24-coverage-report`（合并 2 分片 `node-24-coverage` 并校验穷举 per-file 100% 覆盖率）、`node-24-lint`（lint 与重复代码检查）、`node-24-bench`（2 阶段性能基准，`node-24-bench-report` 记账报告不阻塞聚合）、`node-24-build`（共享产物构建与廉价读取器）、`node-24-typecheck-cross-check`（另一 TypeScript 主版本交叉类型检查）、`node-24-consumers`（构建后快照与发布消费端门禁）、`node-24-web-snapshot`（2 分片浏览器 Web 快照），以及 `node-compat` 兼容矩阵（Node `24.22.3` 支持下限与 Node `26`）；
- **`.github/workflows/ci-python.yml`（Python 独立通道 → `python checks passed`）**：运行 `python-sdk` 与 release-shaped `python-runtime` 矩阵（PR 阻塞 Linux/Windows x64）；
- **`.github/workflows/ci-windows.yml`（Native Windows 通道 → `windows checks passed`）**：聚合 5 项 blocking job——`windows-publisher`（独立安装冒烟）、`windows-build`（阻塞 Windows 构建，内含 `continue-on-error` 非阻塞 observational gates 步骤）、`windows-coverage`（2 分片）与 `windows-coverage-report`（合并阈值校验，均属阻塞项），以及 `windows-native-tests`（Windows 原生 CUA/PowerShell/子进程测试）；Wine 化 Windows 校验与全平台 post-merge runner 留在 master-only 的 `ci-master.yml`；
- **Advisory 插件兼容通道（[`plugin-compat.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.github/workflows/plugin-compat.yml) 与 [`plugin-compat-publish.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.github/workflows/plugin-compat-publish.yml)）**：随 PR 运行声明与社区插件兼容性分析并经 `workflow_run` 回贴评论，属 advisory 观测信号，不进入上述三条阻塞聚合。

准确 job 与命令定义以 [`ci.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.github/workflows/ci.yml)、[`ci-python.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.github/workflows/ci-python.yml)、[`ci-windows.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.github/workflows/ci-windows.yml) 与 [`run-gates.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/run-gates.ts) 为准，专题不复制完整 gate inventory。`.github/AGENTS.md` 说明工作流拆分的触发边界，branch rules 同时配合 `Policy` 检查工作流（`pr-check-*.yml`）做差集与审批校验。

Secret-backed e2e 在独立 workflow 里运行；无 key 时的本地命令 self-skip，不应被描述为真实 provider 已验证。产品可见 GUI 变更还需要从 PR 的真实 server/model flow 录制 GIF，这份证据不由普通 unit test 或 mock fixture 替代。

## 5. 负例把规则接到真实接受路径

新增可机械检查的规则不止需要 verifier。顶层执行命令必须实际包含它，并且 changed acceptance path 至少有一个 invalid case 通过真实 runner 被拒绝。否则“存在一个脚本”和“CI 会阻止错误”之间没有证据链。

同一原则适用于测试：断言要在目标 regression 上失败；e2e 重跑命令或重读外部状态，而不是只信 agent 自述；published bin、Loader、worker、ACP bridge 和 subprocess 使用各自真实入口。

## 6. 失败后的状态

普通 push 前的相关检查失败就停止并修复，不能把 CI 当作试运行。环境特异性需要记录 exact command、failing test 和平台差异后才能成立。

`gh stack sync` 是唯一顺序例外：它把 fetch、cascade rebase 和 push 合成一步，无法在 publication 前插入验证。Sync 后立即对每个 rewritten layer 重算 scope、运行相关证据，并在全部通过前保持 PR unmerged；失败时保留 lease-protected heads，修复、验证再发布 correction。

## 7. 调度内核不变量、入口指纹锁与抑制出口边界

在理解了“跑哪些检查”之后，核实主仓门禁真正硬在哪里、边界漏在哪里，还需查看四组一手内核约束：

![DSH 调度器硬不变量、入口指纹与抑制出口不对称](./figures/gate-integrity-and-escapes.svg)

| 维度 | DSH 主仓现行机制 | 守住了什么 / 现行边界或缺口 | 一手源码入口 |
|---|---|---|---|
| **调度防假绿** | `validateGateGraph` 开跑前做三色 DFS 检环；区分 `needs`（前驱须 `passed`，否则 `skipped`）与 `after`（仅排序）；非 `allowFailure` 下 **`failed` 与 `skipped` 一律触发聚合退出码 `1`**；`fail-fast` 中止后若子进程捕获信号返回 `0`，凭 `aborted === true` 强制改判 `skipped` | 彻底堵死“上游构建失败导致下游跳过却看似整批通过”和“中止竞态窗口内子进程退出码伪装 `passed`”两类假绿 | [`scripts/run-gates.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/run-gates.ts) |
| **分级阻塞开关** | `allowFailure` 控制聚合器内部是否标红（仅观测档放开）；分支保护由 `.github/workflows/pr-check-*.yml` 读取仓库变量 `MERGE_POLICY_*` 控制三档（`off` / `report` / `block`） | [`pre-merge-check.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/pre-merge-check.ts) 将缺失或未知配置一律按 **`report`（只警告不拦合并）** 处理，体现“新规则先观测后卡死” | [`.github/AGENTS.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.github/AGENTS.md)、[`scripts/pre-merge-check.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/pre-merge-check.ts) |
| **规则入口双锁** | `lint-rule-fingerprint.spec.ts` 将 `.oxlintrc.json` 规范化后算 SHA-256 钉死规则配置；`oxlint-contract.spec.ts` 在隔离临时目录用探针文件实测打红；`verify-no-unknown-casts.ts`（共用 `baseline-inventory.ts`）用 AST token `syntaxFingerprint` 做基线计数棘轮（只减不增） | **入口边界**：规则集 SHA-256 只覆盖特定 override 内的规则严重度与选项，`plugins`、`jsPlugins` 与 `ignorePatterns` 不在哈希覆盖内，增删忽略范围仍靠评审 | [`scripts/lint-rule-fingerprint.spec.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/lint-rule-fingerprint.spec.ts)、[`scripts/oxlint-contract.spec.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/oxlint-contract.spec.ts)、[`scripts/verify-no-unknown-casts.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/verify-no-unknown-casts.ts) |
| **抑制出口与空语料缺口** | `.oxlintrc.json` 对 `@ts-expect-error` 要求 `minimumDescriptionLength`；`v8 ignore` 理由要求仅写在注释、归档笔记与 `packages/client/AGENTS.md` 散文中；`.jscpd.json` 识别克隆豁免区间；`verify-skill-invocation-metadata.ts` 检查跨产品 Skill 策略 | **出口断层**：`oxlint-disable`、`v8 ignore`、`jscpd:ignore-start` 尚无自动化解析审计（`oxlint-contract.spec.ts` 甚至钉死未用禁用返回退出码 `0`）；且因 `.agents/skills/.gitignore` 忽略 `*/agents/openai.yaml` 又缺少空语料守卫，`verify-skill-invocation-metadata.ts` 在干净工作树下输出 `0 cross-product skill policy pair(s) aligned.` 并返回 `0` | [`.oxlintrc.json`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.oxlintrc.json)、[`.jscpd.json`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.jscpd.json)、[`scripts/verify-skill-invocation-metadata.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/verify-skill-invocation-metadata.ts) |
| **退役与环内隔离** | 退役宽检查（Knip）留档三条判据：已有更窄实现覆盖、例外清单成负债、写清未来重装门槛；`dsh-tool-lsp` 显式排除诊断（需先解决新鲜度与累积规则），`dsh-fs-observation-policy` 仅做默认关闭的读后写操作闸 | **度量空白**：聚合器做到“结果可见”，但主仓尚未建立按规则统计拦截命中、真阳率与新增绕过数的效力账本 | [`2026-08-19-remove-knip.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/archived/process/2026-08-19-remove-knip.md)、[`packages/lsp/lsp/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/lsp/lsp/README.md) |

## 证据入口

- DSH [根 `AGENTS.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/AGENTS.md#run-relevant-checks-locally)：本地 relevant checks 与 CI exhaustive matrix 的职责分配。
- DSH [`dsh-pre-push-checks` skill](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/skills/dsh-pre-push-checks/SKILL.md)：怎样解析 outgoing scope 并选择最小可信证据。
- DSH [PR CI workflow](https://github.com/deepseek-ai/deepseek-harness/blob/master/.github/workflows/ci.yml)：远端 runner、job 依赖和 `all checks passed` 聚合。
- DSH [`.github/AGENTS.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.github/AGENTS.md)：PR Windows signals 中哪些计入 required 聚合，哪些留在 master-only workflow。
- DSH [gate scheduler](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/run-gates.ts)：顶层 gate 的命令、依赖与并行调度真源。
- DSH [测试策略](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/testing.md)：coverage、snapshot、真实入口和 negative control 的证据要求。
- DSH [Quality gates Agent Note](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/archived/process/2026-06-11-quality-gates.md)：为什么仓库优先把规则接成可执行检查。
