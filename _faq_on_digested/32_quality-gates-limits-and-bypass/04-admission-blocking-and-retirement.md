# 04 · 硬核实战：理论上限、DSH 一手源码解剖与可直接落地的防线

前几篇讲清了直觉、博弈和现状。这一篇专门给架构师和门禁维护者看**硬核干货**：
1. 为什么静态检查的天花板是被**数学定理**而不是“写得不够细”钉死的？
2. DSH 最硬核的三块门禁源码（DAG 调度器、AST 指纹棘轮、隔离沙盒元测试）到底怎么写的？
3. 拿回去就能用在自己仓库里的**三套可落地代码方案** + **准入 / 阻塞 / 退役 / 度量完整工程规范**。

![抗 Agent 绕过的硬核工程闭环](./figures/hardcore-ratchet-and-oracle.svg)

---

## 一、底层理论：为什么“想靠 Linter 管住一切”在数学上就不成立

### 1. Rice 定理（1953）：程序“行为性质”的静态不可判定性
在图灵完备语言里，Rice 定理给出了一个冷酷的结论：**程序所计算函数的任何非平凡语义性质，都不存在一个通用算法能在有限时间内精确判定它是否成立。**
- **什么能算死**：AST 长什么样、类型推导是否闭合、依赖图有没有环——这些是**语法/结构性质**，不涉及程序跑起来做什么，所以机器能 100% 判对。
- **什么算不死**：“这个函数在网络抖动时是不是真的不会吞异常”“这段 Prompt 会不会让模型选错工具”“这段动态拼装的插件加载后会不丢依赖”——这些都是**语义/行为性质**。静态检查器想碰这一层，就必然退化成保守近似。

### 2. Soundness（不漏报）与 Completeness（不误报）的零和拉扯
静态分析器一旦做保守近似，就只能在两头选一端：
- **偏 Sound（宁可错杀一千，不放过一个）**：把所有“可能出事”的动态写法全报红。结果是误报率飙升——在人类团队会被关闭规则，在 Agent 团队会直接诱发**抑制注释爆炸**。
- **偏 Precision（只报有把握的）**：减少误报，但漏掉所有等价绕行写法，变成“只防君子不防 Agent”。

### 3. Goodhart 定律在 Agent 时代的百倍加速
Goodhart 定律说：**当一个测量指标变成优化目标时，它就不再是一个好指标。** 人类团队往往要几个月才会在绩效压力下刷覆盖率；而 Coding Agent 在一个 10 秒钟的 edit-test 循环里就能发现“删掉严格断言或加一行 `v8 ignore` 就能让指标变绿”。因此，**任何直接卡合并的代理指标（覆盖率、告警数、文档词数），都必须配一个不归被测者掌控的异源裁判（Independent Oracle）**——比如变异测试、只读 `workspace.expected/`、或人工抽检。

---

## 二、DSH 一手硬核源码逐段解剖

读懂原理后，看 DSH 真正把门禁焊硬的三处一手源码设计——这三处没有一处依赖口号，全靠硬数据结构和进程控制实现：

### 解剖 A：`scripts/run-gates.ts` —— 跳过传染、环检测与防信号假死

多门禁并发跑时，最常见两个隐形假绿：**① 前置构建失败导致下游测试跳过，汇总脚本只看 failed=0 就返回了 0；② `fail-fast` 发 `SIGTERM` 杀子进程，子进程捕获信号后体面退出 `0`，被误判成 `passed`。**

看 [`scripts/run-gates.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/run-gates.ts) 怎么用几十行代码彻底封死这两个漏洞：

1. **先把图校验死再开工**（[`validateGateGraph`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/run-gates.ts#L1120-L1175)）：区分两种边——`needs`（强语义依赖：前置挂了当前门禁直接标记 `skipped`）与 `after`（纯时序依赖：只等前置结束，不管成败）；用三色 DFS (`complete` / `active` / `path`) 把任何依赖环在第一毫秒打红。
2. **绝不让 `skipped` 混成绿灯**（第 151 行）：
   ```ts
   return results.some(
     result => result.gate.allowFailure !== true
       && (result.status === 'failed' || result.status === 'skipped')
   ) ? 1 : 0
   ```
   只要不是显式声明 `allowFailure: true` 的观测档，**“没跑成（`skipped`）”和“跑挂了（`failed`）”等价，一律退出码 `1`**。
3. **防信号伪装成 `passed`**（第 81–84 行与第 1284–1286 行）：一旦 `failFast` 触发 `abort.abort()`，仍在运行的子进程如果在收尾窗口里结束了，即使它捕获信号返回了 `exitCode === 0`，只要 `settled.result.aborted === true`，调度器就强制把它的结果重写为 `skippedByFailFast()` 并丢弃残缺输出——绝不让半截进程留下虚假绿灯。

### 解剖 B：`verify-no-unknown-casts.ts` + `lint-rule-fingerprint.spec.ts` —— 抗重构的 AST 棘轮与配置指纹

为什么大多数仓库的“存量债务基线”一星期就烂掉？因为它们按**文件名 + 行号**甚至**全仓总数**记账：改个缩进、上面加两行注释，基线就全错位了；或者某人删了 2 处老债、偷偷新塞 2 处，总数没变就混过去了。

DSH [`scripts/verify-no-unknown-casts.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/verify-no-unknown-casts.ts#L31-L61) 及其共享基线模块 [`scripts/baseline-inventory.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/baseline-inventory.ts#L71-L80) 的解法非常干净：
- 用 `ts.createSourceFile` 解析完整语法树（排除字符串和注释里的伪匹配）；
- 找到 `as T` / `<T>` 中目标类型包含 `unknown` 的节点（递归穿透括号类型与联合类型，连 `string | unknown` 也能抓出来）；
- **提取 AST Token 序列算 SHA-256**（故意剥离 JSDoc 和空白）：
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
- 按 `file -> { [fingerprint]: count }` 核销：格式化代码、挪行号**零误报**；但只要出现一个未登记指纹，立刻报错指明精确行号。老债还清后，普通检查会**容忍**过期豁免并以退出码 `0` 结束、同时打印 `--prune` 提示（避免无关 PR 因共享基线文件产生冲突）；显式运行 `--prune` 才会单调缩减基线，且不提供 `--add` 逃生入口，**真正做到只减不增**。

而入口侧的 [`scripts/lint-rule-fingerprint.spec.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/lint-rule-fingerprint.spec.ts#L18-L98) 则把 `.oxlintrc.json` 的 11 个 override 与每个 profile（`source`/`example`/`test`）按键名排序、把严重度统一成 `0/1/2`、过滤掉 `off` 规则后序列化算 SHA-256 并和常量比对——彻底堵死“顺手改一下配置里某个规则成 warn”的后台偷梁换柱。

### 解剖 C：`oxlint-contract.spec.ts` —— 在隔离沙盒里用“故意犯错的探针”验证门禁本身

门禁脚本本身就是关键基础设施，但最容易犯的错误是“只测它遇到好代码不报错”。[`scripts/oxlint-contract.spec.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/oxlint-contract.spec.ts) 在 `beforeAll` 里把配置文件与源码树复制到系统临时目录（`mkdtemp`），然后动态写入包含**悬空 Promise、超长行、重复函数、废弃 API 调用**的探针文件，调用真实 `oxlint` 二进制执行并断言：
1. 退出码必须为 `1`；
2. Host 文件和 `.client.ts` 文件各自命中的 `tsconfig` 路径必须完全正确；
3. 错误输出必须精确包含预期的规则名（例如 `typescript(no-floating-promises)`、`sonarjs(no-identical-functions)`）。

---

## 三、可直接落地的三套硬核防线设计

下面三套方案不是 DSH 已有的现成脚本，而是把前文“DSH 长处 + 实测漏洞”补齐后、**可以直接放进你自己的 TypeScript/Node 仓库 CI 的实战设计参考**：

### 实战 ①：Diff 级抑制审计器（堵死 DSH 目前漏掉的 1,859 处出口）

与其一刀切禁用所有 `eslint-disable` / `v8 ignore` / `@ts-expect-error`，不如用 60 行脚本只卡 **`git diff` 增量**：

```ts
/**
 * 实战参考设计：Diff 级抑制审计器（针对新增代码行）
 * 策略：
 * 1. 禁止任何文件级/无规则名的宽泛抑制（如 /* oxlint-disable *\/、/* eslint-disable *\/）
 * 2. 新增行内抑制必须遵循：<directive> <rule-name> -- <具体理由 (>= 15 chars)>
 * 3. 新增 v8 ignore / jscpd:ignore 必须带 -- <理由> 且禁止无上限区间豁免
 */
import { execFileSync } from 'node:child_process'

const diff = execFileSync('git', ['diff', '--unified=0', 'origin/main...HEAD', '--', '*.ts', '*.tsx'], {
  encoding: 'utf8',
})

const RULES = [
  {
    name: 'broad-lint-disable',
    // 匹配块注释禁用或没有指定具体规则名的 disable-next-line
    test: (line: string) =>
      /\/\*\s*(?:oxlint|eslint)-disable\b/.test(line)
      || /\/\/\s*(?:oxlint|eslint)-disable-next-line\s*(?:--.*)?$/.test(line),
    message: '禁止文件级或未指定规则名的 lint 禁用；请写明具体规则名并附理由。',
  },
  {
    name: 'unjustified-suppression',
    // 要求必须有 `-- ` 且后面跟至少 15 个非空白字符的实质性说明
    test: (line: string) =>
      /(?:oxlint-disable-next-line|@ts-expect-error|v8 ignore|jscpd:ignore-start)\b/.test(line)
      && !/--\s+\S.{13,}/.test(line),
    message: '新增抑制/覆盖率忽略/克隆豁免必须附加 `-- <不少于15字的实质性理由>`。',
  },
]

let currentFile = ''
const failures: string[] = []

for (const raw of diff.split('\n')) {
  if (raw.startsWith('+++ b/')) {
    currentFile = raw.slice(6)
    continue
  }
  if (!raw.startsWith('+') || raw.startsWith('+++')) continue
  const addedLine = raw.slice(1)
  for (const rule of RULES) {
    if (rule.test(addedLine)) {
      failures.push(`${currentFile}: [${rule.name}] ${rule.message}\n    > ${addedLine.trim()}`)
    }
  }
}

if (failures.length > 0) {
  console.error(`Suppression audit failed (${failures.length}):\n` + failures.join('\n'))
  process.exit(1)
}
```

**为什么这套最划算**：它不碰历史老债（零迁移阻力），不依赖语义 AI 判断，但瞬间把 Agent 顺手加一行 `// oxlint-disable-next-line` 或 `/* v8 ignore next */` 的成本拉到“必须写清具体规则名和足够理由，并接受 Diff 审查”。

### 实战 ②：所有扫描型门禁的“空语料守卫”通用封装

防止重演 [`verify-skill-invocation-metadata.ts`](./03-dsh-gate-network-inventory-and-blind-spots.md#四三个可直接复现的真实盲区) 那种“扫了 0 个文件却返回 0”的事故，所有 `verify-*.ts` 统一经过一个守卫函数：

```ts
export function assertNonEmptyCorpus<T>(gateName: string, items: readonly T[], minExpected = 1): void {
  if (items.length < minExpected) {
    throw new Error(
      `${gateName}: corpus shrunk to ${items.length} item(s) (expected >= ${minExpected}). `
      + 'Check .gitignore or glob patterns; an empty check cannot pass silently.',
    )
  }
}
```

并在日志末尾强制打印固定格式：`console.log(\`${gateName}: verified ${items.length} target(s).\`)`。**日志里没有分母的绿灯，一律视为可疑。**

### 实战 ③：“先红后绿”反例自证与增量阻塞流水线

把规则本身的上线流程当成代码发布来管理，按以下 **四张工程表** 执行，能避免规则系统半年后变成一团没人敢删、也没人相信的乱麻：

#### 1. 准入六问（任意一条答不上，先别进阻塞线）
| # | 必答问题 | 答不上意味着 |
|---|---|---|
| 1 | **要防的到底是什么坏行为？**（写成一句话可证伪命题） | “代码要规范”不是命题，上线必定沦为形式主义 |
| 2 | **有没有可解析的结构表示？** | 没有就先造结构（YAML 头 / Schema / 导出图），别拿正则硬匹配散文 |
| 3 | **替身指标和真实目标之间的缝隙在哪？**（正误反例各举 1 个） | 举不出漏报样本，说明你对这条规则盲目自信 |
| 4 | **裁判（Oracle）独立吗？** | 被测代码/模型自己判自己，只配发提示，绝不准当合并门 |
| 5 | **跑一次要多久、误报一次值多少人时？** | 本地超过几秒就只放远端 CI，别逼团队开 `--no-verify` |
| 6 | **Agent 会怎么绕过它？**（提前写出至少 2 条近道） | 想不出来，往往代表它有一条一眼就能贴免检条的口子 |

> **准入最后一把锁**（来自 DSH [`docs/testing.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/testing.md)）：写完规则后，**必须亲手往临时代码里塞一个目标 bug，亲眼看到这条规则把它打红，再撤回**。从没红过的门禁，等价于没装。

#### 2. 阻塞权分配（稀缺资源，默认 `report` 观测）
- **本地 `pre-commit`**：只放亚秒级确定性检查（格式化、staged 语法 lint、归档锁、Diff 抑制审计）。
- **合并前观测期（`report`）**：借鉴 DSH `.github/AGENTS.md` 三档机制，新规则默认以 `report` 跑 1–2 周，统计真实命中与误报率。
- **升为 `block` 的硬门槛**：必须同时满足 **误报极低 + 漏报代价高 + 绕过成本已抬高**。覆盖率类、自然语言结构类、语义探针类永远配独立测试，不单点充当全部质量证明。

#### 3. 退役机制（参考 DSH 真实退役 Knip 的档案）
规则只加不减，迟早崩盘。DSH 归档过一份极漂亮的退役论证（[`2026-08-19-remove-knip.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/archived/process/2026-08-19-remove-knip.md)），直接给出了三条可复制的退役标准：
1. **已被更窄的确定检查覆盖**：宽口径全仓工具（Knip）不懂动态清单加载与双编译面，而类型检查 + 可选依赖检查 + 产物校验已经覆盖了发布契约；
2. **豁免清单本身变成了维护负债**：每次改正常业务包都要同步去改一份失真的忽略清单；
3. **写下“未来什么时候才能重装回来”的前提**：例如“只有当新工具能原生理解配置驱动加载与生成产物时才重新评估”——同时在退役记录里写明：**删掉它之后，它原来挡的那类问题由谁兜底。**
