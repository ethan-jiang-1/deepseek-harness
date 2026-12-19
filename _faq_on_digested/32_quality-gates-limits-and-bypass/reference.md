# Reference · 判定面、门禁网络与抑制治理的源码出处

本页汇总本专题涉及的主仓文档、门禁脚本、根级条令与历史决策记录。核验状态见 [核验基线登记](../00-baseline.md)。

指向当前内容的链接一律指向默认分支 `master`；指向不可变事件的链接使用 `commit/<sha>`、`pull/<n>` 或 `issues/<n>`。

---

## 一、证据与测试政策：一条通过能说明什么

| 主题 | 权威入口 |
|---|---|
| 测试分层（单测 / 覆盖率门禁 / 真模型 e2e / 期望输出 / 录制会话快照 / 浏览器快照） | [`docs/testing.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/testing.md) |
| 覆盖率必要但不充分；未覆盖的行优先当作待删除死代码 | 同上，`Tiers` 节的 Coverage gate 条目 |
| 「守卫只有在回归能打红它时才算守卫」与「先引入回归、看它变红、再撤回」 | 同上，`Test the real entry path` 节 |
| 「验证真实世界，别信自我汇报」 | 同上，`Verify the world, not the self-report` 节 |
| 真实入口、真实组合、发布产物冒烟与快照要求 | 同上，`When a snapshot test is required` 节 |
| 记录会话快照对回放与独立期望的所有权 | [`snapshots/AGENTS.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/snapshots/AGENTS.md) |

## 二、门禁登记、聚合与失败语义

| 主题 | 权威入口 |
|---|---|
| leaf 登记、mode 组合、依赖图、`allowFailure`、失败与跳过的聚合判定 | [`scripts/run-gates.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/run-gates.ts) |
| 本地检查点的延迟预算声明 | [`lefthook.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/lefthook.yml) |
| 脚本与门禁清单的所有权归代码；本地证据按改动面选择 | [`docs/development.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/development.md) · [`package.json`](https://github.com/deepseek-ai/deepseek-harness/blob/master/package.json) |
| 语料型门禁必须防空集合、并对改变检出边界的形态写测试 | [`scripts/AGENTS.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/AGENTS.md) |
| 以失败退出码为承诺的根级条令；「窄豁免优于全局禁用」 | [`AGENTS.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/AGENTS.md) |
| 按改动面选择最小可信证据的作业卡 | [`dsh-pre-push-checks`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/skills/dsh-pre-push-checks/SKILL.md) |
| 聚合器之外的接线：必需的合并策略作业与三档模式（关闭 / 只报告 / 阻断） | [`.github/AGENTS.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.github/AGENTS.md) · [`.github/workflows/pr-check-on-head-branch.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.github/workflows/pr-check-on-head-branch.yml) |
| 只在合并策略作业里跑的检查 | [`scripts/pre-merge-check.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/pre-merge-check.ts)（内含版本同步检查） |
| 只在发布工作流里跑的检查 | [`scripts/verify-npm-install-layout.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/verify-npm-install-layout.ts) |

## 三、抑制、基线与规则集完整性

| 主题 | 权威入口 |
|---|---|
| 规则集被按 profile 钉死（启用规则数 + 规范化规则集 SHA-256） | [`scripts/lint-rule-fingerprint.spec.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/lint-rule-fingerprint.spec.ts) |
| 类型注释抑制的最短描述长度；属性级禁用与替代建议 | [`.oxlintrc.json`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.oxlintrc.json) |
| `as unknown` 断言的基线计数棘轮 | [`scripts/verify-no-unknown-casts.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/verify-no-unknown-casts.ts) · [`scripts/baseline-inventory.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/baseline-inventory.ts) · [`scripts/no-unknown-casts.baseline.json`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/no-unknown-casts.baseline.json) |
| 克隆豁免区间的匹配形态（无结构化理由、无审计） | [`.jscpd.json`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.jscpd.json) |
| 覆盖率忽略注释的「必须带理由」只存在于注释与归档记录 | [`vitest.config.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/vitest.config.ts) · [`2026-06-11-quality-gates.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/archived/process/2026-06-11-quality-gates.md)（历史归档） |
| 未被使用的抑制只给 warning；一个 spec 显式断言它不让命令失败 | [`.oxlintrc.json`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.oxlintrc.json) · [`scripts/oxlint-contract.spec.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/oxlint-contract.spec.ts) |
| CI 工作流配置本身被一个 spec 断言不变量 | [`scripts/ci-workflow.spec.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/ci-workflow.spec.ts) |
| 空语料下安静通过的元数据检查 | [`scripts/verify-skill-invocation-metadata.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/verify-skill-invocation-metadata.ts) · [`.agents/skills/.gitignore`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/skills/.gitignore) |

## 四、工件与结构类门禁（判定面 ⑧ 的实例）

| 主题 | 权威入口 |
|---|---|
| Agent Note 的树形状、正文骨架、归档封印 | [`scripts/verify-agent-note-format.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/verify-agent-note-format.ts) · [`scripts/verify-archived-agent-notes.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/verify-archived-agent-notes.ts) · [`.agents/notes/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/README.md) |
| 文档词数预算与占用处理顺序 | [`scripts/verify-doc-budgets.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/verify-doc-budgets.ts) · [`scripts/doc-budgets.manifest.json`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/doc-budgets.manifest.json) |
| 文档代码块参与编译、类型块与源码等价 | `doc-typecheck` 命令 · [`scripts/verify-type-equiv.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/verify-type-equiv.ts) |
| 模糊术语拦截（具体用词纪律） | [`scripts/verify-concrete-terms.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/verify-concrete-terms.ts) |
| 界面文案的本地化归属 | [`scripts/verify-client-ui-i18n.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/verify-client-ui-i18n.ts) |
| 包 README 的三段合同与摘要预算 | `verify-package-readme-*` 系列 · [`scripts/verify-package-readme-summaries.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/verify-package-readme-summaries.ts) |

## 五、结构边界与产品可达性（判定面 ④ 的实例）

| 主题 | 权威入口 |
|---|---|
| 客户端目录级领域分层（只可依赖 `contract/`，只有装配点可跨域） | [`scripts/verify-client-domain-graph.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/verify-client-domain-graph.ts) |
| 包级依赖方向与工作区约束 | [`scripts/check-workspace-constraints.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/check-workspace-constraints.ts) |
| 非实验包必须被默认组合使用或显式登记角色与理由 | [`scripts/verify-product-use.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/verify-product-use.ts) · [`scripts/product-package-policy.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/product-package-policy.ts) |
| 发布产物与实验包的隔离 | [`scripts/verify-default-product-isolation.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/verify-default-product-isolation.ts) |
| 可选依赖导入的闭合性 | [`scripts/verify-optional-dependency-imports.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/verify-optional-dependency-imports.ts) |

## 六、环内为什么没有 lint：只剩行为闸

| 主题 | 权威入口 |
|---|---|
| 语言服务只提供四种只读操作；诊断被显式排除及其理由 | [`packages/lsp/lsp/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/lsp/lsp/README.md) |
| 模型可见的语言工具只做导航，不做诊断 | [`packages/lsp/tool-lsp/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/lsp/tool-lsp/README.md) |
| 编辑期的行为闸：读后写、版本失效，判的是操作许可而非语义 | [`packages/fs/fs-observation-policy/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/fs/fs-observation-policy/README.md) |
| 该行为闸在基础组合里默认关闭（可见于组合补丁的 `disabled: true`） | [`packages/bundle/base/cordis.patch.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/bundle/base/cordis.patch.yml) |
| 模型工具的管道、审批与超时（环内介入的一般形态） | [`docs/tool-execution-pipeline.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/tool-execution-pipeline.md) |

## 七、历史决策记录（不可变，作为依据引用）

| 决策 | 记录 |
|---|---|
| 以机械门禁取代散文约定；覆盖率与规则集的立法理由 | [`2026-06-11-quality-gates.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/archived/process/2026-06-11-quality-gates.md)（历史归档） |
| 本地 Git 钩子只保留低延迟检查 | [`2026-07-22-fast-local-git-hooks.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/archived/process/2026-07-22-fast-local-git-hooks.md)（历史归档） |
| 退役宽口径未使用代码检查：三个判据与未来同类检查的前提 | [`2026-08-19-remove-knip.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/archived/process/2026-08-19-remove-knip.md)（历史归档） |
| 覆盖率未覆盖位置的定位报告与「先当死代码看」 | [`2026-08-06-coverage-uncovered-locations.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/archived/process/2026-08-06-coverage-uncovered-locations.md)（历史归档） |
| 变异测试作为覆盖率的对应物（提案状态，未落地） | [`2026-06-11-mutation-testing.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/proposed/testing/2026-06-11-mutation-testing.md) |

## 八、事故复盘：门禁漏检的现场记录

| 复盘 | 与本专题的关系 |
|---|---|
| [0001](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/postmortem/0001-acp-default-export-drops-inject.md) | 单测全绿、覆盖率满分而真实入口未接线：判定面 ③ 的绿灯向上越界 |
| [0002](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/postmortem/0002-js-expression-disabled-filesystem-tools.md) | 刷新把错误录成新基准：判定面 ⑨ 的自证风险 |
| [0003](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/postmortem/0003-web-agent-gui-feedback-loop.md) | HTTP 200 被当成应用就绪；第一版回归测试复制了同一个错误：**检查本身会误报通过** |
| [0004](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/postmortem/0004-landlock-partial-notice-misclassified-child-failures.md) | 降级提示被误判为失败：检查的分类错误 |

## 九、评审型规则与例外批准

机械判不了的部分在这棵树上有专门形态，不是「随便写一段散文」。

| 主题 | 权威入口 |
|---|---|
| 评审型规则的形态：必须成立什么、评审据此判什么、边界、谁批准例外，并配正误两例 | [`docs/defensive-patterns/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/defensive-patterns/README.md) |
| 「找到接线」的教义：同时查 `package.json`、工作流与聚合器 | [`docs/defensive-patterns/package-surface.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/defensive-patterns/package-surface.md) |
| 唯一一条针对「放松检查」的成文要求：改动扫描或策略需域所有者确认并记录理由（仅靠人执行） | 同上 |
| 「一个两种情况下都通过的守卫什么都没守」 | [`docs/cookbook/responding-to-pr-review-on-a-stack.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/cookbook/responding-to-pr-review-on-a-stack.md) |
| 覆盖率忽略必须带真理由（包级指令里的成文处之一） | [`packages/client/AGENTS.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/client/AGENTS.md) |
| 「给重复定义加一条门禁并不消除它的维护成本」——加规则前该读的反面 | [`dsh-find-simplifications`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/skills/dsh-find-simplifications/SKILL.md) |

## 十、复核方法

规模类读数一律给出重算命令，见 [`03`](./03-dsh-gate-network-inventory-and-blind-spots.md#五本篇所有数字的复算命令授人以渔)。原则：**看到具体数字先问命令与基线**；方法稳定，数字不稳定。
