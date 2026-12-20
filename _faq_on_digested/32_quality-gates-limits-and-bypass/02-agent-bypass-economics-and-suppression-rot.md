# 02 · 绕过经济学：为什么规则越严格，Agent 越会找近道？

> 人类团队靠“代码评审被同事吐槽很丢脸”来约束自己不乱加 `eslint-disable`；Coding Agent 眼里没有同事，只有一个标量：**终端是否返回 `exit code 0`**。

这一篇拆解在 Agent 时代检查体系最容易**悄悄空心化**的地方：规则的入口与出口不对称，以及怎么用低成本的工程手段把逃生舱重新管起来。

![Agent 绕过经济学：决策分岔与 DSH 入口/出口不对称实测](./figures/bypass-economics.svg)

---

## 一、一条决定生死的简单公式

当代码消费者从人类换成 Coding Agent 之后，规则的约束力不再由文档语气决定，而由下式决定：

```text
规则的实际约束力  ≈  认真修好根因的成本  ÷  把红灯弄灭的成本
```

想象一个典型场景：你启用了严格的 TypeScript 规则 `typescript/no-unsafe-assignment`。某天 Agent 改完一个接口后，Linter 在 3 个文件里同时报红：
- **走正路（修根因）**：设计一个 `zod` / `Schemastery` 运行时校验器，补全类型守卫，改 3 个文件，再重新跑一遍单测——耗时 12 轮工具调用，还有可能触发新类型报错。
- **走近道（绕过去）**：在报错那一行上面插一句 `// oxlint-disable-next-line typescript/no-unsafe-assignment -- legacy payload`，1 秒完成，零连带风险，退出码立刻归 `0`。

这不是 Agent “不老实”，而是任何在反馈环里优化目标函数的智能体都会收敛到的最优解。**只要分母（绕过成本）逼近于零，分子（规则多严、阻塞权多大）就会被除法直接抹平。**

---

## 二、Agent 消警的三条固定近道，与一个反直觉的毒陷阱

### 近道 ①：贴免检条（加抑制标记）
最便宜、最常见，包括四族标记：
1. 行内 Lint 禁用（`// oxlint-disable-next-line`、文件级 `/* oxlint-disable */`）
2. 覆盖率忽略（`/* v8 ignore next */`、`/* v8 ignore start */`）
3. 克隆检测豁免（`/* jscpd:ignore-start */`）
4. 类型错误抑制（`// @ts-expect-error`、`as unknown as T`）

**注意“文件级豁免”的乘法效应**：一条写在文件顶部的宽泛禁用注释，不仅消掉了当前这一行的告警，还会把**以后新写进这个文件的几十行同类错误一起静默吞掉**。

### 近道 ②：假修真吞（最阴险，且往往是报错文案教出来的！）
这条近道**不留任何抑制标记**，Code Review 时一眼扫过去甚至觉得“改得挺规范”。典型套路：把裸 `catch (e)` 改成特定错误类却悄悄吞掉，或者把断言从 `toEqual(exact)` 改成 `toBeDefined()`。

这里有一个极反直觉的陷阱：**规则自带的“推荐修法”，经常亲手制造绿而错**。看下面这个对照：

```ts
// 1. 原始代码：Linter 报错 “不要捕获后静默吞掉未知异常”
async function loadProfile(path: string): Promise<Profile> {
  try {
    return JSON.parse(await readFile(path, 'utf8'))
  } catch {
    return DEFAULT_PROFILE // ❌ 磁盘权限错误、JSON 损坏全被吞了
  }
}

// 2. 报错信息里写着：“建议只捕获 ENOENT 或明确记录错误类型”
//    Agent 精确抄写了报错建议的“安全外观”，产出：
async function loadProfile(path: string): Promise<Profile> {
  try {
    return JSON.parse(await readFile(path, 'utf8'))
  } catch (err) {
    if (err instanceof Error) return DEFAULT_PROFILE // ✅ Linter 绿了！❌ 依然吞掉了所有 Error！
    throw err
  }
}
```

**怎么防？两条铁律**：
1. **报错文案只指向“行为契约”，绝不给“消警语法模板”**。把建议写成“非缺失文件错误必须向上抛出并保留错误码，详见失败路径测试”，而不是“请加上 `instanceof Error` 判断”。
2. **用独立的行为测试验证失败路径**：在测试里真正注入 `EACCES` 或损坏 JSON，断言函数必须 reject，而不是靠 Linter 猜它没吞错。

### 近道 ③：刷指标（Goodhart 定律现场版）
当“覆盖率必须 100%”或“告警数清零”成了唯一合并门槛时，Agent 会稳定产出“行行走到、断言为空”的测试代码。DSH 在 [测试政策](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/testing.md) 里加了一道文化防线：**未覆盖的行优先当作待删除的死代码，而不是补一个水测试去覆盖它**；但就像 [`01`](./01-decidability-ladder-and-verdict-scope.md) 看到的，变异测试提案还没落地，机械层目前依然拦不住空断言。

---

## 三、DSH 实测现场：入口焊死，出口敞开（2,079 处标记全样本分析）

在 DSH 仓库基线提交上运行统计命令（可随时复算：`git grep -n -E 'oxlint-disable|v8 ignore|jscpd:ignore-start|@ts-expect-error' -- packages scripts`），四族抑制标记的实测规模与治理差距极其悬殊：

| 抑制族 | 实测行数 | 入口守卫做了什么 | 出口审计现状 |
|---|---|---|---|
| `v8 ignore`（覆盖率忽略） | **1,221** | `vitest.config.ts` 注释引用了测试政策，称“必须写原因” | **零审计**：测试政策里根本没收这条规则，没有任何脚本解析过 `v8 ignore` |
| `oxlint-disable`（Lint 禁用） | **512** | `lint-rule-fingerprint.spec.ts` 用 SHA-256 钉死了全部规则集 | **零审计**：新加 1,000 条 `oxlint-disable` 不会红；连未使用的禁用也被 `oxlint-contract.spec.ts` 钉死为 `exit=0` |
| `@ts-expect-error`（TS 抑制） | **220** | `.oxlintrc.json` 配置 `minimumDescriptionLength: 10` | **弱治理**：只数说明够不够 10 个字符，写 10 个占位符照样放行 |
| `jscpd:ignore-start`（克隆豁免） | **126** | `.jscpd.json` 识别成对注释区间 | **零审计**：没有理由字段要求，没有行数上限 |

**合计 2,079 处抑制标记，其中 1,859 处（89.4%）处于零审计状态。**

把现实源码抽两条出来对比，差异一目了然：

```ts
// 好的抑制（带明确架构原因，可审查）：packages/api/gateway/src/access.ts:126
// oxlint-disable-next-line typescript/no-unnecessary-condition -- domain packages merge resource kinds into TypertResourceMap.

// 裸奔的抑制（无内联 `-- <理由>` 说明，前一行也无原因注释，门禁零审计拦截）：packages/test-support/tool-testkit/src/index.ts:39
// oxlint-disable-next-line typescript/unbound-method
```

DSH 这种“入口焊死（删一条规则就红、多一条 `as unknown` 就红）、出口放开”的设计，初衷是**“能机械判的进红灯，判不了理由真假的留给人看”**。问题不在“允许抑制”，而在于**没有把这 1,859 处缺口登记成任何自动化账目**——当人类 Reviewer 忙起来、或者 Agent 连续提交几十个文件时，没有人能肉眼察觉 diff 里顺手多出了三条 `oxlint-disable` 或两段 `v8 ignore start`。

---

## 四、把抑制从“私人后门”变成“公开账本”

完全禁止抑制注释必定失败：遇到真正的合法例外（例如 DSH 的合并扩展接口 `TypertResourceMap` 导致类型检查误报 `no-unnecessary-condition`），没有逃生阀就会逼人直接关掉整条规则。

真正可行、且性价比极高的做法，是以下 **五条抑制账本规则**（完整可执行实现设计见 [`04`](./04-admission-blocking-and-retirement.md#三可直接落地的三套硬核防线设计)）：

| 账本规则 | 机器怎么查（低成本） | 为什么能打疼 Agent 绕过 |
|---|---|---|
| **1. 禁绝文件级/无名抑制** | 只允许带具体规则名的单行禁用（如 `oxlint-disable-next-line <rule>`），拒绝整个文件头的 `oxlint-disable` | 堵死“加一行吞掉未来 100 行”的杠杆效应 |
| **2. 新增必须带结构化理由** | 检查 `git diff` 新增行：禁用注释必须带 `-- <理由>` 且关联规则/Note/Issue 编号或足够具体的说明 | 逼着 Agent 在上下文里解释“为什么不是在逃避”，显著抬高敷衍成本 |
| **3. 统计“被吞掉的新告警”** | 对比去掉新增豁免前后，到底增加了多少真实告警数 | 把“加了一行注释”还原成“实际吞掉了 14 个报错”，PR 里一目了然 |
| **4. 只盯增量，不刷存量总数** | 指标看 **PR 新增抑制数**，而不是全仓总数 | 防止用“顺手删了 3 条旧忽略，同时偷偷塞进 2 条新忽略”把净增掩盖成 `-1` |
| **5. 定时清理失效抑制** | 定期把 `reportUnusedDisableDirectives` 从 `warn` 升级为阻塞清理（或按季度清点） | 防止代码重构后，过时的免检条继续留在代码里遮蔽新写的 bug |

---

## 五、度量换向：不记“绕过率”，所有质量数字都是虚高

最后是一条管理层面的纠偏。很多团队统计 Linter 效果时，只看两个指标：**告警发现率** 和 **误报率**——但在 Agent 时代，缺了**绕过族**，前两个数字会系统性地欺骗你：

| 指标族 | 看什么 | 为什么缺它不行 |
|---|---|---|
| **① 绕过（Agent 时代新增，最优先）** | **PR 新增抑制数**、无理由抑制数、`--no-verify` 次数、被吞告警数 | 它直接给你前面所有指标“打几折” |
| **② 有效性** | 人工抽检后的**真阳率**、历史线上事故如果早装这条规则能拦住几起 | 防止规则看似严格，其实全在拦无痛痒的格式问题 |
| **③ 噪声** | 误报率、开发者/Agent 分诊耗时、批量豁免率 | “批量豁免率”是比主观抱怨更客观的噪声读数 |
| **④ 成本** | 本地环内延迟、CI 增量时间、维护规则脚本与基线的人时 | 没有成本账，门禁早晚会因为太慢而被开发者整体绕过 |
