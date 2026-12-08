# 01 · 安检能力谱系：十类检查各自保什么，怎么造出「全绿但必死」的反例

在工程里评估一条新检查时，按语言（TS 用什么、Python 用什么）或者按工具（Oxlint、Vitest、jscpd）分类，只能得到配置清单，回答不了最核心的问题：**这条规则变绿之后，我敢不敢在汇报里说“这类 bug 没了”？**

真正能衡量证明力的唯一坐标，是**可判定性（Decidability）**：计算机能不能仅凭静态结构就把这件事算死，还是只能靠采样试运行去猜？下面把所有工程检查按从硬到软排成十类，并附上**真实反例**——看看怎么在每一行上写出“检查全绿、线上照崩”的代码。

![十类判定面光谱与 DSH 实测覆盖热力图](./figures/decidability-ladder.svg)

---

## 第一阶：词法与语法（①②）—— 机器看得见“长相”，看不见“意图”

### ① 词法 / 格式（Token、空白、表格列数）
- **DSH 怎么做**：Oxlint `@stylistic/*`（缩进、单引号、行宽 140）、`git diff --cached --check`（尾随空白）、[`verify.mjs`](https://github.com/deepseek-ai/deepseek-harness/blob/master/_faq_on_digested/verify.mjs) 的表格列数检查。
- **绿灯只保**：排版统一、Markdown 表格不会因为少写一个 `|` 而错位渲染。
- **工程定位**：格式检查的价值是**消除代码评审里的口水仗、减少无效 diff**，不是保证逻辑正确。能自动 `--fix` 的就直接格式化，不要拿来充当质量指标。

### ② 语法模式 / 禁用构造（AST 匹配）
- **DSH 怎么做**：[`.oxlintrc.json`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.oxlintrc.json) 用 `no-restricted-properties` 禁用 `crypto.randomUUID`（因为明文 HTTP 局域网页面下浏览器会屏蔽它），报错信息里直接给出替代包 `@deepseek-ai/dsh-util-crypto`；用 `verify-no-unknown-casts.ts` 拦截新增 `as unknown`。
- **全绿但照坏的反例**：
  语法规则查的是“某种 AST 节点长相”。一旦 Agent 或开发者换个等价写法，检查立刻失效：
  ```ts
  // 规则禁用 `as unknown`，但允许 `as Record<string, any>`（如果没配 no-explicit-any）
  // 或者用中间泛型函数绕过直接断言：
  function coerce<T>(v: any): T { return v } // 如果加了一行 oxlint-disable，下游全部变绿
  ```
- **DSH 怎么补强**：对 `as unknown` 不止写静态模式匹配，而是配了**基线计数棘轮**（[`verify-no-unknown-casts.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/verify-no-unknown-casts.ts)），并同时在源码目录开启 `no-explicit-any` 封堵旁边等价逃生口。

---

## 第二阶：类型、契约与依赖图（③④）—— 静态结构很强，但只管到“编译/导入那一刻”

### ③ 类型 / 契约 / 签名（TypeScript、JSON Schema、IDL）
- **DSH 怎么做**：全仓 `strict: true` + `noImplicitAny`；闭合判别联合结尾必须写 `assertNever`；最巧妙的一招是 [`verify-type-equiv.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/verify-type-equiv.ts)——把文档里的 `ts type-equiv` 代码块拉出来做声明结构与 JSDoc 逐字比对，让“代码改了接口、文档还贴着老签名”直接变红。
- **全绿但照坏的反例（“类型诚实性”盲区）**：
  ```ts
  // 1. 类型签名完全闭合，TS 编译器 100% 绿灯
  export async function saveOrder(id: string): Promise<{ ok: boolean }> {
    try {
      await db.write(id)
      return { ok: true }
    } catch {
      return { ok: true } // ← 谎报军情！编译器完全看不出语义错了
    }
  }
  ```
  同样地，JSON Schema 能检查入参是不是 `string`，但查不出“这个 `timeoutMs` 字段虽然传了合法正整数 `50`，实际比下游容器宽限期短导致每次必超时”。

### ④ 依赖图 / 架构边界（模块图、目录分层）
- **DSH 怎么做**：[`verify-client-domain-graph.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/verify-client-domain-graph.ts) 在客户端包内部强制三层单向依赖（`contract/` → `<domain>/` → `apply.ts` 装配点），禁止兄弟领域目录互相直引；[`verify-product-use.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/verify-product-use.ts) 强制每个非实验包要么被默认组合使用，要么在策略清单里登记用途。
- **全绿但照坏的反例（静态图 ≠ 运行时真图）**：
  DSH 自己踩过的 [`postmortem 0001`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/postmortem/0001-acp-default-export-drops-inject.md) 就是教科书反例：源码里的 `export const inject = ['agents']` 静态导入图完全正确，但末尾多了一行 `export default apply`。Cordis Loader 运行时优先取 `.default`，把整个模块命名空间上的 `inject` 扔掉了——**静态依赖图全绿，运行时一启动就炸**。
- **破局**：依赖图只管“静态不准出现禁止的边”；动态插件装配的真实性，必须换到第 ⑨ 行的**真实 Loader 入口冒烟**。

---

## 第三阶：数据流、状态机与预算（⑤⑥⑦）—— 静态近似的天花板与“刷指标”重灾区

### ⑤ 数据流 / 污点 与 ⑥ 状态机 / 时序
- **DSH 现状（为什么几乎留白？）**：DSH 的聚合器里没有静态污点分析，也没有形式化模型检查（TLA+/SPIN）。这不是忘做了，而是**场景权衡**：
  - ⑤ 跨信任边界的数据泄漏风险，DSH 交给了操作系统级沙箱（Landlock / Windows ACL）和工具审批管道来兜底，而不是在动态 JS/TS 代码里硬算指针别名近似（误报率太高）；
  - ⑥ 调度器 `run-gates.ts` 用轻量 DAG 环检测（`findDependencyCycle`）拦死循环依赖，但插件异步并发竞态与 HMR 清理则靠专项生命周期单测解决。

### ⑦ 资源 / 预算（覆盖率、词数预算、超时阈值）
- **DSH 怎么做**：`pnpm run test:coverage` 要求 `packages/*/*/src` **逐文件 100% 覆盖**；[`verify-doc-budgets.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/verify-doc-budgets.ts) 控制核心入口文档的词数上限。
- **全绿但照坏的两个经典反例**：
  1. **执行但不验证（100% 覆盖率的幻觉）**：
     ```ts
     it('runs parser', () => {
       const out = parseConfig('{ bad json }')
       expect(out).toBeDefined() // ← 就算 parseConfig 返回了错误默认值，覆盖率照样 100%！
     })
     ```
     DSH 在 [测试政策](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/testing.md) 里明确写着“覆盖率必要不充分”，并写了一篇提案（[`2026-06-11-mutation-testing.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/proposed/testing/2026-06-11-mutation-testing.md)）建议用 Stryker 变异测试做覆盖率的对冲——但该提案**目前仍未落地**，所以今天树里“空断言凑 100% 覆盖”依旧不会被覆盖率门禁抓到。
  2. **合法默认值组合翻车**：A 模块默认重试超时 180 秒，B 模块默认容器宽限期 10 秒——每一边自己的区间检查都全绿，合在一起照样把未存盘状态杀掉。

---

## 第四阶：自然语言工件、行为等价与协议套件（⑧⑨⑩）—— 必须换“裁判”才能保底

### ⑧ 自然语言工件（README、Skill、Agent Note、Prompt）
- **DSH 怎么做**：[`verify-agent-note-format.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/verify-agent-note-format.ts) 检查 Note 章节骨架；[`verify-concrete-terms.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/verify-concrete-terms.ts) 拦截模糊术语；[`verify-client-ui-i18n.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/verify-client-ui-i18n.ts) 检查前端文案必须走国际化字典。
- **绿灯只保**：格式没乱、字数没超、没用禁用词。
- **判不了**：这段 Prompt 写得好不好、Skill 正文里的命令行是不是早就改名失效了。
- **破局方向（换问题）**：不要试图用正则去“评审文章写得好不好”。把能执行的抽出来真跑一遍（比如把 Skill 里的 CLI 命令抽出来 smoke 一下），或者用**反转探针**验证“把这段规则删掉/取反，模型决策会不会变差”。

### ⑨ 行为等价（录制回放、差分测试、独立验收）
- **DSH 最强的一条工程纪律**：
  在 [`snapshots/`](https://github.com/deepseek-ai/deepseek-harness/blob/master/snapshots/AGENTS.md) 录制会话回放里，如果一个场景会修改工作区文件，测试对比的是一个**独立维护、只读的 `workspace.expected/` 目录**——`record` 和 `refresh` 命令**永远不会重写它**。
  这一刀直接防住了 [`postmortem 0002`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/postmortem/0002-js-expression-disabled-filesystem-tools.md) 那种“工具全坏了，刷新快照顺手把错录成新基准”的自证闭环；测试政策还额外加了硬约束：**不信模型自述“我写好了”，重新从磁盘读取文件字节对比**（[`Verify the world, not the self-report`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/testing.md#verify-the-world-not-the-self-report)）。

### ⑩ 协议 / 一致性套件（MUST 条款合规）
- **核心防呆法则**：统计协议通过率时，**绝对不能把跳过的用例从分母里拿掉**。DSH 的 [`scripts/run-gates.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/run-gates.ts#L142) 把这做成硬代码：非 `allowFailure` 的门禁只要是 `failed` **或 `skipped`**，整轮结果直接返回 `1`。

---

## 两个随时能用的高级技巧：降维与换裁判

面对一个“想保证、但机器不好判”的需求时，资深架构师只做两个动作：

| 动作 | 在干什么 | DSH 真实案例 |
|---|---|---|
| **① 降维编译** | 把原本属于 ⑧ 自然语言/人工约定的东西，想办法变成 ③ 类型或 ④ 图检查 | 文档里的 API 代码块容易过期？DSH 不靠人眼查，直接用 `verify-type-equiv.ts` 把 Markdown 里的 `ts type-equiv` 块拿去和源码 AST 做声明比对——把 ⑧ 降维成 ③。 |
| **② 换异源裁判** | 静态算不出（⑤–⑩），就按优先级换裁判：**确定性分析器 → 差分/参考实现 → 独立运行态 → 模型面板** | 绝对禁止**“同一生成器既写代码又写验收”**。前三者能卡死合并，最后一种（LLM-as-a-Judge）只做辅助提示，不能当单点阻塞门。 |
