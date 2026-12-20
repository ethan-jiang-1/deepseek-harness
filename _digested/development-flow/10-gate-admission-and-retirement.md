# 10 — 规则的准入与退役：判定面、阻塞权、调度内核与逃生舱

> **一句话定位**：一条门禁为什么能进来、失败时让不让合并停下来、它会被 Agent 从哪条近道绕过去、以及什么时候该体面删掉。
> [`05`](./05-writeback-loop.md) 讲经验落成哪几种载体，[`08`](./08-enforcement-sites.md) 讲谁在什么时候响；本页补齐中间缺失的首尾两端——**准入判据、调度与阻塞内核、出口逃生舱、环内边界与退役判据**。
> 判定面能力的逐项边界归 [`test-strategy/execution/04`](../test-strategy/execution/04-dsh-testing-anti-omission-mechanisms.md)；具名 leaf 清单归 [`system-overview/03`](../system-overview/03-quality-gates-and-performance-benchmarks.md)。本页不抄清单、不复制动态计数，只写架构决策、源码内核与失效面。

---

## 1. 先建立直觉：为什么「绿灯」不是「没坏」的证明

给仓库加检查时，最容易犯的错是把**“安检门绿了”读成“整套系统没 bug”**。任何自动化检查在写出来之前，证明力就已经被三件事钉死了：

1. **有没有可机读的结构表示**（AST、类型、依赖图、YAML 头，还是无形式语义的自然语言）；
2. **这条性质在原理上可不可判定**（语法/类型能算死；“异常有没有被静默吞掉”“模型会不会选错工具”受限于 Rice 定理，静态算不出）；
3. **裁判（Oracle）和被测者是不是同一套来源**（自己写代码、自己刷新快照、自己检查输出关键词，等同于自己给自己阅卷）。

因此，一条检查绿灯能说出的最强句子永远只是：**“在给定表示上，没有发现某类可检测的模式”**——而不是“正确”“安全”“够好”。DSH 主仓自己的两起“全绿翻车”复盘把这条边界钉得很死：

- **绕过真实入口导致全绿失真**（[`postmortem 0001`](../../docs/postmortem/0001-acp-default-export-drops-inject.md)）：单元覆盖率满分，但测试手调 `apply()` 绕开了 `Loader.unwrapExports`，上线后一句多写的 `export default apply` 直接丢掉 `inject` 声明导致崩溃；
- **裁判与被测同源导致把错录成对**（[`postmortem 0002`](../../docs/postmortem/0002-js-expression-disabled-filesystem-tools.md)）：`disabled: !!js` 误把对象当布尔真值禁用了全部文件工具，刷新快照时把 `UNKNOWN_TOOL` 报错顺手存成新基准。

对应到仓库政策就是两条硬铁律：[`docs/testing.md`](../../docs/testing.md) 要求**“验证真实世界，别信自我汇报”**（重新读取磁盘与外部状态，不探模型输出里的关键词）与**“覆盖率必要不充分”**。结论对准入只有一句话：**准入审的不是“加了多少条规则”，而是“新规则落在哪个判定面上，以及它的裁判够不够独立”。**

---

## 2. 准入机制：新检查在 DSH 里必须过哪四关

DSH 没有独立的“加规则审批单”，四条准入判据直接嵌在根条令、脚本规范与退役档案里。

![门禁准入、双平面阻塞与逃生舱不对称](./figures/gate-admission-and-bypass.svg)

### 2.1 第一关：必须落进三张接线网之一，否则等于没装

根 [`AGENTS.md`](../../AGENTS.md) 要求把可机械检查的不变量接进实际执行的顶层门禁，而不是只写进散文约定。排查“一条规则到底在哪生效”时，必须同时检查三张网（见 [`docs/defensive-patterns/package-surface.md`](../../docs/defensive-patterns/package-surface.md)）：

| 接线平面 | 触发时机与载体 | 不在聚合器里但照样在跑的实例 |
| --- | --- | --- |
| **集中调度器**（[`scripts/run-gates.ts`](../../scripts/run-gates.ts)） | 本地 `check:*` 与 CI 各命名 `Mode` | 绝大多数 `verify-*` 与生成目录 `--check` |
| **独立工作流作业**（[`.github/workflows/`](../../.github/workflows/)） | PR 分支保护与发版流水线 | [`pre-merge-check.ts`](../../scripts/pre-merge-check.ts)（内含 `verify-version-sync.ts`，由 `Policy` 在纯 Node 下跑）；[`verify-npm-install-layout.ts`](../../scripts/verify-npm-install-layout.ts)（发布流独占） |
| **本地 Git 钩子**（[`lefthook.yml`](../../lefthook.yml)） | `pre-commit` / `pre-merge-commit` / `pre-push` | 归档 Note 封印、`vendor/` 清单守卫、staged 空白与无类型推断 fast lint |

清单所有权归 [`package.json`](../../package.json)、调度器与工作流文件三处，[`docs/development.md`](../../docs/development.md) 明确不手抄清单，避免出现第二事实源。

### 2.2 第二关：必须证明“在该红的时候真的会红”（元测试模式）

[`AGENTS.md`](../../AGENTS.md) 要求**每条接受路径都要能拒绝一个无效样例**；[`docs/testing.md`](../../docs/testing.md) 将其落地为**“先故意引入回归、看门禁变红、再撤回”**的动作纪律。

在代码层面，硬核门禁都配了同目录 `.spec.ts`。最典型的是 [`scripts/oxlint-contract.spec.ts`](../../scripts/oxlint-contract.spec.ts)：它在系统临时目录里复制真实配置，主动写入含**悬空 Promise、超长行、重复函数、废弃 API 调用**的探针文件并调用真实 `oxlint` 二进制，断言退出码必为 `1`、命中的 `tsconfig`（Host vs Client）路径精确无误、输出包含预期规则名。**没经过失效反例自证的门禁，不算正式上线。**

### 2.3 第三关：不得重复更窄的既有检查（机械判不了的走评审卡）

1. **禁止冗余叠加**：从退役档案倒推出来的准入条件是**“新检查必须说出哪类失败是既有更窄检查盖不住的”**；说不出来，新增的不是保障而是例外清单维护面。
2. **机械判不了的规则有专门载体**：不是“写不进 linter 就随便留一段散文”，而是落进 [`docs/defensive-patterns/README.md`](../../docs/defensive-patterns/README.md) 的**评审型规则卡**——必须写明成立条件、评审判据、适用边界、**谁批准例外**，并附正误两例。其中专门写着一条靠人执行的约束：**改动扫描范围或策略本身，必须由域所有者确认并记录理由**。

### 2.4 第四关：语料型门禁必须防“空集合通过”

[`scripts/AGENTS.md`](../../scripts/AGENTS.md) 强制要求源码归属类检查“语法感知发现语料，并**防止语料为空或被收窄时安静通过**”。仓库里同时存在鲜明的正反对照：
- **正例**（[`scripts/baseline-inventory.ts`](../../scripts/baseline-inventory.ts) 的 `listInventorySources`，供 [`scripts/verify-no-unknown-casts.ts`](../../scripts/verify-no-unknown-casts.ts) 等 5 个共享 `runInventoryGate` 的存量棘轮门禁以及复用该扫描器的 [`scripts/verify-empty-catch.ts`](../../scripts/verify-empty-catch.ts) 共 6 个门禁共享；另 [`scripts/verify-css-selectors.ts`](../../scripts/verify-css-selectors.ts) 独立维护 `.css` 语料发现与基线）：扫描结束后显式校验 `packages/`、`apps/`、`scripts/`、`website/` 四大核心目录均至少命中文件，否则直接抛出错误拒绝退出 `0`。
- **反例**（[`scripts/verify-skill-invocation-metadata.ts`](../../scripts/verify-skill-invocation-metadata.ts)）：扫描 `.agents/skills/*/agents/openai.yaml`，但 [`.agents/skills/.gitignore`](../../.agents/skills/.gitignore) 恰好忽略了该文件；由于脚本缺少空语料守卫，干净工作树下会直接输出 `0 cross-product skill policy pair(s) aligned.` 并以退出码 **`0`** 结束。

---

## 3. 阻塞权与调度内核：为什么新检查默认不挡路，且「跳过」等价于失败

### 3.1 阻塞权由四项成本决定，并拆成两个独立平面

是否允许一条检查打红阻塞，不是拍脑袋看“违不违规”，而是四项成本的权衡：**误报消耗的人工成本、漏报引起的故障成本、规则本身维护成本、以及被消费方绕过的成本**。DSH 把这件事做成了两个互相解耦的开关，且都体现**“先观测、后卡死”**的成本分层：

| 控制平面 | 管什么边界 | 默认姿态 | 设计意图 |
| --- | --- | --- | --- |
| **聚合器 leaf 的 `allowFailure`** | 这一轮聚合退出码是否因该 leaf 变红 | 阻塞（`allowFailure: true` 仅用于观测档） | 保留失败可见，但不阻断无关平台观测 |
| **分支保护 `Policy` 变量**（`MERGE_POLICY_*`） | 必需工作流作业是否拦住 PR 合并 | **只报告（`report`）** | [`pre-merge-check.ts`](../../scripts/pre-merge-check.ts) 将缺失或未知值一律按 `report` 处理，新策略上线先收数据不误杀全队 |

在延迟成本上，[`lefthook.yml`](../../lefthook.yml) 首行声明本地钩子必须快（staged lint 关闭 `typeAware` 求速度），重型编译器程序并发数在 `run-gates.ts` 内受 `PROGRAM_MODE_CAP` 限制，全量组合只做显式入口。

### 3.2 硬核剖析：`scripts/run-gates.ts` 的调度防假绿机制

多门禁并发调度最隐蔽的漏洞有两个：**上游失败导致下游被跳过却未计入总失败**，以及 **fail-fast 中止时被杀子进程捕获信号后体面退出 `0`**。[`scripts/run-gates.ts`](../../scripts/run-gates.ts) 在内核层用四道设计彻底封死这两类假绿：

1. **图结构预检（`validateGateGraph`）**：开跑前先验证所有引用存在性，并用三色 DFS（`findDependencyCycle`）拦截任何环依赖；
2. **强弱依赖分离（`needs` vs `after`）**：`needs` 要求前驱必须 `passed`（前驱挂掉或跳过，本门禁直接标记 `skipped`）；`after` 仅表达排序，只等前驱 settle 即可启动；
3. **非观测档下 `skipped` 等价于 `failed`**：
   ```ts
   return results.some(
     result => result.gate.allowFailure !== true && (result.status === 'failed' || result.status === 'skipped'),
   ) ? 1 : 0
   ```
   这一行保证上游构建失败时，绝不会因为下游跳过而返回退出码 `0`；
4. **`aborted` 标记防信号伪装**：当 `failFast` 触发 `abort.abort()` 后，仍在收尾竞态窗口内退出的子进程哪怕捕获了信号并返回 `exitCode === 0`，只要 `settled.result.aborted === true`，调度器就强制把状态改写为 `skippedByFailFast()` 并丢弃残缺输出，绝不将其记为 `passed`。

![调度硬不变量、环内诊断排除与退役决策闭环](./figures/gate-scheduler-and-inloop.svg)

---

## 4. 逃生舱与绕过经济学：入口焊成钢板，出口却留着四扇门

当消费方是 Coding Agent 时，它没有社交羞耻，只优化标量 `exit code === 0`。如果修好根因需要改多处接口并补测试，而绕过检查只需贴一行忽略注释，规则的真实约束力就约等于 **`修复成本 ÷ 绕过成本`**。

DSH 在这一层的真实剖面呈现出极强的**入口/出口不对称**：

### 4.1 入口侧：两把锁把“修改规则本身”焊死了

1. **规则集规范化 SHA-256 指纹**（[`scripts/lint-rule-fingerprint.spec.ts`](../../scripts/lint-rule-fingerprint.spec.ts)）：读取 [`.oxlintrc.json`](../../.oxlintrc.json)，将 `source` / `example` / `test` 三个 profile 的启用规则按名字典序排列、严重度归一化、过滤 `off` 后计算 SHA-256 并与断言常量比对。改动任一被锁 override 里的规则级别或参数，测试立刻变红。
   - **必须看清的哈希边界**：`plugins`、`jsPlugins`、`ignorePatterns` 以及其余未入表的 override 不在该 SHA-256 覆盖范围内，所以“通过扩大 `ignorePatterns` 削弱检查”仍需评审把关。
2. **AST Token 哈希存量棘轮**（共享引擎 [`scripts/baseline-inventory.ts`](../../scripts/baseline-inventory.ts) 的 `runInventoryGate`，被 [`scripts/verify-no-unknown-casts.ts`](../../scripts/verify-no-unknown-casts.ts)、`verify-no-nested-ternary`、`verify-cordis-root`、`verify-no-new-deprecated-api-uses`、`verify-typed-errors` 共 5 个存量棘轮门禁复用；[`scripts/verify-empty-catch.ts`](../../scripts/verify-empty-catch.ts) 另复用其 `listInventorySources`；而 [`scripts/verify-css-selectors.ts`](../../scripts/verify-css-selectors.ts) 独立维护自己的 CSS 选择器基线）：
   ```ts
   export function syntaxFingerprint(node: ts.Node, source: ts.SourceFile): string {
     const tokens: string[] = []
     const visit = (child: ts.Node): void => {
       if (ts.isJSDoc(child)) return
       if (ts.isToken(child)) tokens.push(child.getText(source))
       else child.getChildren(source).forEach(visit)
     }
     visit(node)
     return createHash('sha256').update(JSON.stringify(tokens)).digest('hex')
   }
   ```
   相比“按行号记账”（加两行注释就全错位）或“全仓总计数”（删一处老债偷塞一处新债），它按 `file -> { [tokenSha256]: count }` 核销历史存量（同时用共享 `isInventorySource` 排除 `vendor/` 与 `.agents/notes/archived/`）：**允许格式化重构不误报，新增即红；老债消掉后遗留的过期配额在普通检查中会被容忍，并打印 `--prune` 提示命令（避免无关改动争用同一基线文件），显式运行 `--prune` 且无新增发现时才缩减基线，且没有任何命令能向基线新增配额。**（未 prune 前，同文件若重新引入完全相同的语法形式仍会命中该残余配额。）

### 4.2 出口侧：四族抑制标记的治理断层

| 抑制族 | 入口约束 | 出口审计现状 | 实际漏洞 |
| --- | --- | --- | --- |
| **`@ts-expect-error`** | `.oxlintrc.json` 配置 `minimumDescriptionLength` | **弱治理**：只校验字符下限 | 写凑字数的空泛说明即可过关，不检验原因是否真实 |
| **`oxlint-disable`** | 规则集被 SHA-256 锁死 | **零审计** | 新增任意数量行内/文件级禁用不阻断；连“未使用的禁用”也被 [`oxlint-contract.spec.ts`](../../scripts/oxlint-contract.spec.ts) 显式钉死为退出码 `0` |
| **`v8 ignore`** | 三处散文（已归档决策记录、`vitest.config.ts` 注释、`packages/client/AGENTS.md`）要求写“真理由” | **零审计** | 注释指向的测试政策并未收录该条，仓库内无任何解析器校验它 |
| **`jscpd:ignore-start`** | [`.jscpd.json`](../../.jscpd.json) 识别成对区间标记 | **零审计** | 无结构化理由字段、无区间行数上限，自由文本纯靠自觉 |

这就是目前明确存在的架构缺口：**入口不允许删规则，出口却允许无限制贴免检条**。

> **可证伪观察**：一旦树上出现任一脚本解析增量 diff 或全量源码、并对新增宽抑制或无理由抑制返回非零退出码，本节“出口零审计”结论即告作废。

---

## 5. 退役、环内隔离与度量空白

### 5.1 退役机制：把“现在为什么不做”写成判据，而非待办

规则只加不减最终会拖垮构建速度与信噪比。DSH 归档了一份完整的退役论证——[`2026-08-19-remove-knip.md`](../../.agents/notes/archived/process/2026-08-19-remove-knip.md)，提炼出三条可复用的退役判据：

1. **所覆盖的失败类已有更窄的确定检查接住**：宽口径工具覆盖的发布契约已被类型检查、可选依赖导入、运行时依赖闭合与产物校验切分覆盖；
2. **例外清单自身沦为维护负债**：静态导入图不理解清单驱动加载与 Host/Client 双编译面，迫使常规业务改动去维护一份失真的忽略清单；
3. **写出未来重装所需的更严前提**：明确未来同类检查必须原生理解清单驱动加载、生成产物与双编译面，且**不要求每个工作区配一份忽略清单**——用可检验的前提替代永不执行的待办。

### 5.2 编辑期（环内）为什么没有 Lint？

[`08`](./08-enforcement-sites.md) 的时机对照表里“编辑期”几乎空白，核心原因不在性能，而在产品边界与状态生命周期：

- **语言服务显式排除诊断**：[`packages/lsp/lsp/README.md`](../../packages/lsp/lsp/README.md) 明确 `ctx.lsp` 只提供跳转定义、查找引用、查找实现、悬浮文档四个只读操作；诊断被刻意排除，因为**诊断需要独立的新鲜度（何时失效）与累积规则（同位置多条怎么合并、编辑后哪条还算数）**。在这些问题解决前把诊断塞进模型上下文，只会把工具链的不确定性倒灌给模型。
- **编辑期只有行为许可闸，没有语义检查**：[`packages/fs/fs-observation-policy/README.md`](../../packages/fs/fs-observation-policy/README.md) 实现的是“未读不许改、文件变更后拒绝覆盖”的状态门禁，且在基础组合（`packages/bundle/base/cordis.patch.yml`）中默认处于 `disabled: true`。
- **判定实现其实分散在多处**：调度清单在 `scripts/`，但真正的拒绝逻辑分布在 `scripts/`（校验）、`benchmarks/`（预算断言）与部分 `packages/`（如 Typert 拒绝非法类型图、快照支持包拒绝不合规语料）之中。

### 5.3 度量盲区：「结果可见」≠「效力可追」

聚合器已经做到**结果可见**（区分 `passed`/`failed`/`skipped` 与 `NON-BLOCKING`），但整个仓库没有**效力账目**——没有人统计“过去一季度每条门禁分别拦截过多少真实缺陷、产生了多少误报、或触发了多少新增豁免”。前面看到 `verify-skill-invocation-metadata.ts` 能带着 `0 aligned` 长期返回 `0` 而无人察觉，根源正在于缺乏“分母曝光 + 命中计数”的效力追踪层。

---

## 6. 本章边界

- 不列具体 leaf 清单、不复制动态总数（抑制标记行计数、脚本数、自测比例等）：动态清单归 [`system-overview/03`](../system-overview/03-quality-gates-and-performance-benchmarks.md)，计数指标归 `harness-idea/claims.json`。
- 不复述每类检查的能力对照细节（归 [`test-strategy/execution/04`](../test-strategy/execution/04-dsh-testing-anti-omission-mechanisms.md)）或跳过语义总表（归 [`test-strategy/execution/07`](../test-strategy/execution/07-dsh-ci-gates-and-reliability.md)）。
- 不写面向外部项目的裁剪决策树（归 [`harness-idea/`](../harness-idea/00-map.md)）。

---

## 7. 源码核验入口

| 架构事实 / 内核逻辑 | 一手源码或规范入口 |
| --- | --- |
| 覆盖率必要不充分、先红后绿回归自证、验证真实世界 | [`docs/testing.md`](../../docs/testing.md) |
| 绕过真实 Loader 入口与快照自证的真实事故复盘 | [`postmortem 0001`](../../docs/postmortem/0001-acp-default-export-drops-inject.md)、[`postmortem 0002`](../../docs/postmortem/0002-js-expression-disabled-filesystem-tools.md) |
| 顶层强制门禁要求与窄豁免原则 | [`AGENTS.md`](../../AGENTS.md) |
| 语料门禁防空集合与检出边界测试要求 | [`scripts/AGENTS.md`](../../scripts/AGENTS.md) |
| DAG 图预检、`needs`/`after`、`allowFailure`、`skipped` 等价失败与 `aborted` 防伪装 | [`scripts/run-gates.ts`](../../scripts/run-gates.ts) |
| 本地毫秒/秒级钩子延迟分层与 staged 配置 | [`lefthook.yml`](../../lefthook.yml)、[`.oxlintrc.staged.json`](../../.oxlintrc.staged.json) |
| 规则集 SHA-256 指纹锁与沙盒元测试（含未用禁用退出码 0 契约） | [`scripts/lint-rule-fingerprint.spec.ts`](../../scripts/lint-rule-fingerprint.spec.ts)、[`scripts/oxlint-contract.spec.ts`](../../scripts/oxlint-contract.spec.ts) |
| AST token 哈希存量棘轮（`syntaxFingerprint` / `isInventorySource`）与 `as unknown` 基线 | [`scripts/baseline-inventory.ts`](../../scripts/baseline-inventory.ts)、[`scripts/verify-no-unknown-casts.ts`](../../scripts/verify-no-unknown-casts.ts)、[`scripts/no-unknown-casts.baseline.json`](../../scripts/no-unknown-casts.baseline.json) |
| 克隆豁免形态、注释抑制最短长度与覆盖率理由散文要求 | [`.jscpd.json`](../../.jscpd.json)、[`.oxlintrc.json`](../../.oxlintrc.json)、[`packages/client/AGENTS.md`](../../packages/client/AGENTS.md) |
| 空语料安静返回 0 的现场实例 | [`scripts/verify-skill-invocation-metadata.ts`](../../scripts/verify-skill-invocation-metadata.ts)、[`.agents/skills/.gitignore`](../../.agents/skills/.gitignore) |
| 评审型规则卡形态与“改动扫描策略须域所有者确认” | [`docs/defensive-patterns/README.md`](../../docs/defensive-patterns/README.md)、[`docs/defensive-patterns/package-surface.md`](../../docs/defensive-patterns/package-surface.md) |
| 分支保护三档 `Policy` 模式与纯 Node pre-merge 检查 | [`.github/AGENTS.md`](../../.github/AGENTS.md)、[`scripts/pre-merge-check.ts`](../../scripts/pre-merge-check.ts) |
| 环内诊断排除理由与默认关闭的编辑期读后写闸 | [`packages/lsp/lsp/README.md`](../../packages/lsp/lsp/README.md)、[`packages/fs/fs-observation-policy/README.md`](../../packages/fs/fs-observation-policy/README.md) |
| 退役三判据与重装前提示例 | [`2026-08-19-remove-knip.md`](../../.agents/notes/archived/process/2026-08-19-remove-knip.md)（历史归档） |
| 门禁网络立法理由 | [`2026-06-11-quality-gates.md`](../../.agents/notes/archived/process/2026-06-11-quality-gates.md)（历史归档） |
