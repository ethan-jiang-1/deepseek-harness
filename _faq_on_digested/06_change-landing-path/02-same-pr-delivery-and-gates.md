# 02 · 同一个 PR 交付什么，本地与远端门禁怎么接力把关？

进入编码和交付阶段后，DSH 的核心纪律只有一句话：**不搞“今天先合代码、明天补测试、下周再改文档”的分期付款，所有受影响的表面必须在同一个 PR 里一次性对齐。**

---

## 一、本地同一个 PR 里必须同步配齐什么？

1. **源码与当前合同同步落盘**
   改了包的行为或公开类型，必须在同一笔变更里更新该包的 `README.md` / `README.zh.md`（并用 `pnpm run verify-translation-pairing --write <file>` 重录双语分段哈希）、导出项的 JSDoc，以及对应的 [`docs/subsystems/`](https://github.com/deepseek-ai/deepseek-harness/tree/master/docs/subsystems) 页面。写法上严守“只写改完后的现行机制”，绝不在正式文档里留“以前是 X，本次改成了 Y”的施工痕迹。
2. **自动生成目录一律跑脚本刷新**
   像 [`docs/tool-catalog.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/tool-catalog.md)、[`docs/config-catalog.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/config-catalog.md)、[`docs/capability-seams.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/capability-seams.md) 等穷举清单全部从源码自动生成。改完代码跑生成器刷新，门禁会检查生成物与源码零差异。
3. **分层行为证据与“真红灯”核验**
   按照 [`docs/testing.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/testing.md) 的分层要求：产品可见插件要测真实的 Loader 组装（不能只测手搭的最小 mock）；凡是影响模型提示词、协议或人类界面可见输出的非琐碎改动，必须同步新增或更新无密钥录制会话快照（`snapshots/`）。
   更重要的是**测试必须真能抓回归**：验证测试有效性的标准动作是**“保留新写的测试、只临时回滚实现代码，亲眼看着测试跑红，再恢复实现”**。（如果直接对整笔提交跑 `git revert`，源码和新测试会被一起撤回，跑出来的全绿其实是假象。）
4. **`proposed/` 到 `implemented/` 的同提交改写**
   如果这笔工作之前立过 `proposed/` Agent Note，在功能落地的同一个 PR 里，必须把文件移进 `implemented/`，把 `Status:` 改为 `implemented`，并且**把未来式的 `## Proposal` 改写成现在式的 `## Decision`，把验收标准与风险折入 `## Consequences`，删掉施工计划只留实际交付的事实**。原封不动把提案拷过去会被 `verify-agent-note-format` 门禁直接拦下。后续如果重命名了包或改了默认配置，也必须在同一变更里维护这篇 Note；等哪天该决定已彻底常识化、不再有参考价值时，再按 [`dsh-archive-agent-notes`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/skills/dsh-archive-agent-notes/SKILL.md) 冻结进 `archived/`。

---

## 二、本地窄检查 vs 远端 GitHub Flow 接力

Push 是本地个人验证与远端团队协作的分水岭——两边跑的东西刻意不一样：

- **Push 之前（本地选最小匹配证据）**：按 [`dsh-pre-push-checks`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/skills/dsh-pre-push-checks/SKILL.md)，作者只针对当前 `git diff` 触达的面挑选最窄、最快的验证命令（外加 `lefthook.yml` 自动跑的 staged 格式检查和 `pre-push` 的 `typecheck`），几秒到一分钟内拿到反馈。
- **Push 之后（`.github/` 代码化接管协作）**：
  - **PR 模板强制把意图、范围与 AI 使用声明摆在台面上**：打开 [`.github/pull_request_template.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.github/pull_request_template.md)，固定分四节——`Motivation`（关联同仓 Issue，如 `Fixes #N` 或 `Refs #N`）、`Changes`（覆盖接口变更、行为变更、模块职责依赖与对外影响四项）、`Testing`（写清验证结论，并在 `<details><summary>Test design and entries</summary>` 内逐条把实跑证据塞进 `<details><summary>Proof</summary>` 折叠块，没跑的项如实标明）与 `AI Usage`（按 `dsh-pr-description` 填写分级、`AI-DECLARATION` 徽章与各阶段占比）。
  - **CI Workflow 按平台分流跑全量覆盖率与跨平台矩阵**：PR 触发三组 workflow——[`.github/workflows/ci.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.github/workflows/ci.yml) 的 **10 个必过 Linux 任务**（`publisher-isolated`、`node-24`、`node-24-coverage-report`、`node-24-lint`、`node-24-bench`、`node-24-build`、`node-24-typecheck-cross-check`、`node-24-consumers`、`node-24-web-snapshot`、`node-compat`）汇聚到 **`all-checks-passed`**（`all checks passed`）；Windows 矩阵拆入 [`.github/workflows/ci-windows.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.github/workflows/ci-windows.yml)，其 **5 个必过任务**（`windows-publisher`、`windows-build`、必过的 **`windows-coverage`**、`windows-coverage-report`、`windows-native-tests`）汇聚到 **`windows-checks-passed`**（`windows checks passed`）；Python 门禁拆入 [`.github/workflows/ci-python.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.github/workflows/ci-python.yml)，其 **2 个必过任务**（`python-sdk`、`python-runtime`）汇聚到 **`python-checks-passed`**（`python checks passed`）。真正的门禁逻辑集中在仓库自己的 [`scripts/run-gates.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/run-gates.ts)，GitHub Actions 只管调度、新 push 自动取消旧队列与最终汇总。
  - **元数据与原生审批策略也是代码**：标签分类（`kind/*`、`area/*`）、原生 Issue Type 与关联 Issue 由 `.github/issue-management/` 自动校验。合入审批（见 [`.github/review-ownership/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.github/review-ownership/README.md)）由受保护分支 ruleset 强制要求组织团队 `20755048`（唯一成员为机器账号 `deepseek-ai-harness`）的一条原生 GitHub `APPROVED` 评审：[`.github/workflows/weighted-approval-machine.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.github/workflows/weighted-approval-machine.yml) 结合 [`.github/review-ownership/approval-policy.json`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.github/review-ownership/approval-policy.json)、Git blame 所有权加权与作者历史积分评估是否达到 2 分且无未解 `CHANGES_REQUESTED`，并在 diff 命中 `productApprovalPaths` 的非注释改动时额外强制 **Product Approval**（需 `DSH_PRODUCT_APPROVAL_TEAM` 成员直接 `APPROVED`，`/delegate` 无法代过）；独立的评论触发工作流 [`.github/workflows/weighted-approval.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.github/workflows/weighted-approval.yml) 仅处理 `/delegate @username` 积分委托与审阅人清理。

---

## 三、合入前缺一不可的三种判断

走到最终 Merge 之前，DSH 把质量把关拆成了三件谁也替代不了谁的事：

| 把关维度 | 回答什么问题 | 谁来做 / 局限在哪 |
|---|---|---|
| **1. 自动化门禁（Automated Checks）** | 类型、单文件 100% 覆盖率、构建产物、双语配对、跨平台测试过没过？ | 本地定向命令 + 远端 `all-checks-passed`；**但它看不出设计歪没歪、需求理解对不对** |
| **2. 语义评审（Semantic Review）** | 实现、文档与测试证据真的对齐任务初衷吗？并发清理、日志可重建性、正反例够不够硬？有没有文档吹了牛但测试没断言的漏网之鱼？ | 掌握上下文的人类维护者或运行 [`dsh-code-review`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/skills/dsh-code-review/SKILL.md) 的 Agent（每次新 push 后必须对着最新 head 重看） |
| **3. 显式人类拍板（Explicit Authority）** | 计划批不批、高危操作放不放行、PR 最终允不允许合入主干？ | 人类拥有者（审批卡、PR Approve 与 Merge 按钮） |

当 `all-checks-passed` 变绿、Review 问题全部解决（或有理有据在技术上回应清楚）、PR 退出 Draft 状态并满足审批要求后，合入主干的就不再是一段孤零零的代码，而是一份**“后来人即使不翻聊天记录，光读源码、README、Note 和测试就能完全看懂来龙去脉”**的完整切片。
