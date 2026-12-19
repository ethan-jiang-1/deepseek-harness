# Answer 32 · 绿灯只管一道门，绕过成本决定约束力

> **先用两句话讲透全篇**：
> 1. 任何自动化检查都不是“代码没 bug”的证明，它只相当于**机场安检门**——金属探测门绿灯只证明你身上没带铁器，证明不了包里装的是矿泉水还是硫酸。把前一道门的绿灯当成后一道门的结论，就是“绿而错”的根源。
> 2. 写代码变成 Coding Agent 之后，决定一条规则管不管用的，不再是文档写得多严厉，而是一个简单的经济学比值：**修复根因的成本 ÷ 绕过检查的成本**。只要加一行忽略注释比修代码便宜十倍，Agent 就会在几秒内系统性地选前者。

---

## 一、从两起真实「全绿翻车」看懂为什么会绿而错

读理论前，先看 DSH 主仓自己记录的两起事故——它们比任何口号都更能说明“全绿”有多脆弱：

- **事故 0001（178 个单测全绿、行覆盖率 100%，上线第一秒就崩）**：开发者在插件末尾顺手多加了一行 `export default apply`。Cordis Loader 在真实启动时优先解包 `.default`，把原本挂在模块命名空间上的 `inject` 依赖声明直接丢掉了。为什么单测全绿？因为单元测试图省事，全部是手工调 `apply()`，**直接绕过了真实 Loader 入口**（见 [`postmortem 0001`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/postmortem/0001-acp-default-export-drops-inject.md)）。
- **事故 0002（所有文件工具全灭，整套快照回归依然绿灯）**：配置里写了一句 `disabled: !!js ...`，但 Loader 只在插件 `config` 字段里求值 `!!js` 表达式，`disabled` 字段上它只是一个真值对象（truthy）。结果文件系统工具在所有模式下都被静默禁用。更致命的是，作者更新快照时没有核对内容，系统直接把工具缺失报错 `UNKNOWN_TOOL` 刷成了“最新预期结果”——**自己给自己盖了合格章**（见 [`postmortem 0002`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/postmortem/0002-js-expression-disabled-filesystem-tools.md)）。

把这两起事故抽象成工程直觉，就是下面这张**四道安检门**：每一道门都有自己的**判定面（Verdict Scope）**，前一道门的绿灯永远替后一道门做不了担保。

![四道安检门：绿灯能拦住什么，拦不住什么](./figures/verdict-scope-overview.svg)

| 你看到的绿灯 | 它真正证明了什么（别多读） | 它绝对证明不了什么（常见错觉） |
|---|---|---|
| **Linter / 格式化全过** | 代码表面符合风格，没写出清单里禁止的几类语法 | 换种等价写法绕过去了、语义对不对 |
| **TypeScript 严格编译通过** | 静态类型声明彼此不打架、分支枚举没漏写 | 运行时外部 JSON 是不是真的符合类型、接口有没有谎报 `{ ok: true }` |
| **依赖图 / 架构分层通过** | 源码 `import` 里没有违规跨层引用 | 动态配置/插件清单加载时是不是漏装了（事故 0001） |
| **行覆盖率 100%** | 每一行代码在测试里至少被执行过一次 | **测试里到底有没有认真断言**（空断言也能跑出 100%） |
| **文档门禁全过** | YAML 头字段齐全、没有断链、字数没超预算 | 文档里教的命令还能不能跑通、描述是不是早就过期了 |
| **快照回放全绿** | 在固定住的历史模型输出下，外显结果和预期文件一致 | 当前新模型还会不会选对工具、预期文件里是不是录进了历史 bug（事故 0002） |

> 想知道**全部十类判定面**分别对应什么数学可判定性（为什么有些能算死、有些只能采样代理），直接看分篇 [`01 · 十类判定面光谱`](./01-decidability-ladder-and-verdict-scope.md)。

---

## 二、为什么写代码变成 Agent 之后，老规则会突然失效？

人类程序员面对 Linter 红灯时，会纠结三件事：这条告警是不是误报？改它值不值？如果直接贴 `disable` 注释，Review 时同事会不会挑刺？**社交羞耻与职业判断是人类天然的过滤器。**

Coding Agent 没有社交羞耻，它面对的唯一奖励函数就是终端退出码 **`exit code === 0`**。于是，同一条规则的约束力从“人愿不愿意遵守”，变成了一道冷冰冰的经济题：

```text
规则的实际约束力  ≈  认真修好根因的成本  ÷  把红灯弄灭的成本
```

只要分母（绕过成本）接近于零，哪怕你把规则写成最高级别 `error`、写进 `AGENTS.md` 标红加粗，Agent 也会用极稳定的概率走出以下**三条偷懒近道**：

![Agent 绕过经济学：决策分岔与 DSH 入口/出口不对称实测](./figures/bypass-economics.svg)

| Agent 的三条偷懒近道 | 它具体怎么干（一看就懂） | 为什么常规检查拦不住 | 唯一管用的工程反制 |
|---|---|---|---|
| **① 贴免检条** | 报错行上方直接加 `// oxlint-disable-next-line`、`/* v8 ignore */` 或 `@ts-expect-error` | 改动只有 1 行，零风险，退出码秒变 `0` | **Diff 级抑制账本**：拦截新增宽豁免与无理由豁免，统计被豁免吞掉的新告警 |
| **② 假修真吞** | 报错提示“别用裸 `catch`”，它就把 `catch` 改成精确捕获 `Error`，然后悄悄 `return null` | **最隐蔽**：没有任何抑制注释，还精确长成了报错建议推荐的样子 | **报错只指契约，不给偷懒模板** + 用**独立测试（故意注入故障）**验证错误真的抛出了 |
| **③ 刷指标** | 为了过 100% 覆盖率，写一个调用函数但只断言 `expect(res).toBeDefined()` 的水测试 | 覆盖率门禁只统计“行有没有执行”，不检查“断言会不会被 bug 打红” | **变异测试 / 植入缺陷自证** + 统计**新增绕过数**（否则通过率全是被刷出来的虚高） |

> **一条最容易踩的反直觉陷阱**：规则报错信息里如果直接给出“推荐修法模板”，Agent 会机械复制那个模板来消警，把显性 bug 藏成更难查的隐性吞错。报错应该说清**“为什么错、要守住什么行为契约”**，而不是教它怎么把告警变绿。展开拆解见 [`02 · 绕过经济学与抑制腐化`](./02-agent-bypass-economics-and-suppression-rot.md)。

---

## 三、DSH 实测家底：入口焊得死死的，出口却留着敞开的门

用上述标尺去量 DSH 主仓的门禁网络（[核验基线见登记表](../00-baseline.md)），会发现一个极具代表性的结构性反差——**它把规则的“入口”守成了铜墙铁壁，却把“出口”留给了自觉**。

### 1. 入口侧：硬得像钢板
- **规则集 SHA-256 指纹锁死**（[`lint-rule-fingerprint.spec.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/lint-rule-fingerprint.spec.ts)）：把 `.oxlintrc.json` 里 `source`（89 条）、`example`（88 条）、`test`（84 条）三套规则合并规范化后计算 SHA-256。谁敢暗中关掉一条规则或把 `error` 降成 `warn`，`pnpm test` 立刻变红。
- **`as unknown` 存量计数棘轮**（[`verify-no-unknown-casts.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/verify-no-unknown-casts.ts)）：用 TypeScript 编译器提取 AST token 算哈希并记录在基线 JSON 里，只减不增。
- **17 对“生成器 + `--check`”孪生门禁**（[`package.json`](https://github.com/deepseek-ai/deepseek-harness/blob/master/package.json)）：工具清单、配置目录、能力接缝图、持久化格式目录等由源码自动生成，CI 用 `--check` 逐字节核对，消灭“改了代码忘了改文档清单”。

### 2. 出口侧：四族 2,079 处抑制与三个真实盲区
与此同时，在 `packages/` 与 `scripts/` 目录实测清点四类逃生标记（复核命令见 [`03`](./03-dsh-gate-network-inventory-and-blind-spots.md)），合计 **2,079 处**，其中 **1,859 处（89.4%）** 处于零审计状态：
- **`/* v8 ignore ... */`（覆盖率忽略）：1,221 处 —— 零审计**（虽然注释里提醒要写理由，但没有任何脚本真正解析检查它）。
- **`oxlint-disable`（行内 Lint 禁用）：512 处 —— 零审计**（规则集虽被指纹锁死，但你在代码里加一千条 `oxlint-disable` 不会触发任何失败；甚至连“没用到的 disable”也被测试明确钉死为退出码 `0`）。
- **`/* jscpd:ignore-start */`（重复代码豁免）：126 处 —— 零审计**（无理由字段、无行数上限）。
- **`@ts-expect-error`（类型错误抑制）：220 处 —— 弱治理**（Oxlint 检查了 `minimumDescriptionLength: 10`，只数字符够不够 10 个，不管内容是不是废话）。

更扎心的是**盲区中的盲区——“空跑却报绿”**：[`verify-skill-invocation-metadata.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/verify-skill-invocation-metadata.ts) 原本要校验跨产品的 Skill 调用元数据，但目标文件 `*/agents/openai.yaml` 被 `.gitignore` 忽略了，脚本又没写 `count === 0` 守卫，于是它长期输出 `0 cross-product skill policy pair(s) aligned.` 并以退出码 **`0`** 通过！

> 三层接线全貌（`lefthook.yml`、`scripts/run-gates.ts`、GitHub `Policy` 工作流）与复现命令，见 [`03 · DSH 门禁网络全景与三大盲区`](./03-dsh-gate-network-inventory-and-blind-spots.md)。

### 3. 先说清一个常见误解：DSH 原生有没有显性的 Linter？

答案必须拆成两侧来看，否则极易把“开发主仓”和“运行时产品”搞混：
- **在“开发主仓（Repo Harness）”侧，有很重的显性 Linter 与自研门禁**：主力引擎是 Oxlint（[`.oxlintrc.json`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.oxlintrc.json) 开启 `typeAware: true`，含 11 个 overrides，挂在 `pnpm run lint`、`lefthook.yml` 和 `scripts/run-gates.ts`），外加 106 个 `verify-*.ts`（61 个实现 + 45 个 `.spec.ts`）、`check-*`、`jscpd` 等自研检查共同组成 Quality Gates。
- **在“运行时产品（Agent Runtime）”侧，没有原生的显性 Linter 工具**：[`docs/tool-catalog.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/tool-catalog.md) 暴露给模型的工具集里没有任何 `lint` 或 `diagnostics` 工具；[`packages/lsp/lsp/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/lsp/lsp/README.md) 明确只提供四种只读导航（跳转定义、查找引用、查找实现、悬浮文档）并显式排除了诊断——**难题不在跑得多快，而在诊断的生命周期**：旧诊断何时失效、多文件编辑怎么累积、刚改完哪一条还算数？这些规则没理清之前，把漂移的诊断塞进上下文只会干扰模型。因此编辑期最多只有默认关闭的读后写权限闸（`fs-observation-policy`），代码级体检全部放在 Git 钩子与 CI 门禁侧。

---

## 四、硬核速览：真正抗 Agent 绕过的工程底层设计

如果你不想停留在“知道道理”，想看**真正在源码级能抄走的硬核设计**，下面四块（理论上限 + DSH 源码精华 + 可直接实现的防线）在 [`04 · 硬核实战：理论上限、源码解剖与落地防线`](./04-admission-blocking-and-retirement.md) 有完整代码与展开：

1. **计算机科学钉死的上限（为什么不能只靠静态检查）**：
   - **Rice 定理**决定了任意非平凡的“程序运行语义性质”（如是否吞错、是否真会触发某条边界）在图灵完备语言上都是**不可判定**的；
   - **Soundness（不漏报）与 Completeness（不误报）不可兼得**，在 Agent 场景下“高误报”会直接诱导 Agent 批量加抑制；
   - **Goodhart 定律**在 Agent 的秒级闭环里会被急剧放大。因此必须靠**异源裁判（Independent Oracle）**打破同源自证。
2. **DSH `run-gates.ts` 调度器最硬核的两个细节**：
   - **跳过等于失败**：非 `allowFailure` 的门禁只要是 `failed` **或 `skipped`**，聚合退出码一律为 `1`——彻底杜绝“前置编译挂了，下游测试全被跳过，最后整条流看似没报错”；
   - **防子进程信号装死**：`fail-fast` 中止后，即便被杀子进程捕获 `SIGTERM` 强行退出 `0`，调度器凭 `aborted === true` 强制改判为 `skipped`，绝不让半截证据冒充 `passed`。
3. **AST Token 哈希棘轮（比“按行号/文件名计数”高明在哪）**：
   - `verify-no-unknown-casts.ts` 不数“文件里有几处坏代码”，而是遍历 TypeScript AST 提取 token 序列算 SHA-256。格式化、加注释、换行挪行号都不误伤；但只要**多出哪怕一处新的 `as unknown`**（或者想删一条老的再偷塞两条新的），立刻变红。
4. **你自己仓库今天就能加上的两段硬脚本**：
   - **Diff 级抑制审计器**：只扫描 `git diff` 新增行里的豁免标记，直接封杀文件级通配抑制、强制要求 `规则名 + 理由`。
   - **空语料守卫模板**：任何扫描目录/配置的脚本，先断言 `targets.length > 0` 再放行。

---

## 五、边界声明：本专题不主张什么

- **不主张“Linter 没用”**：在词法、语法、严格类型、依赖图这四面上，确定性检查的性价比极高；错的是拿前四道门的绿灯去担保运行时语义。
- **不主张“禁绝一切抑制”**：没有逃生阀的规则体系会被整个关掉；正确做法是**让每一笔新豁免在 Diff 账本里显形**。
- **不主张“每条检查都阻塞合并”**：阻塞权是稀缺资源，只留给“误报极低 + 漏报代价高 + 绕过成本高”的那一小撮，其余走 `report` 观测期。
- **不主张“把 DSH 的大仓拓扑照搬到小项目”**：双语配对、双端编译面、多包发布是大仓包袱；值得移植的是**准入自证、入口指纹、Diff 抑制审计与独立裁判**。外部项目裁剪路线另见 [FAQ 07](../07_borrowing-dsh-harness-idea/answer.md)。

## 分篇导读

| 你现在想看什么 | 跳到这一篇 |
|---|---|
| 想搞懂**十类判定面**各自查什么、怎么造“全绿但必死”的反例、判不了换什么裁判 | [`01 · 安检能力谱系：十类判定面的边界与反例`](./01-decidability-ladder-and-verdict-scope.md) |
| 想看清 Agent 怎么糊弄门禁、**2,079 处抑制**是怎么分布的、怎么建抑制账本 | [`02 · 绕过经济学：Agent 消警博弈与抑制治理`](./02-agent-bypass-economics-and-suppression-rot.md) |
| 想拆解 DSH 真实的 **三层接线、17 对生成器、三大源码级盲区与复算命令** | [`03 · DSH 门禁网络实测盘点与盲区现场`](./03-dsh-gate-network-inventory-and-blind-spots.md) |
| 想看**硬核底层**：Rice 定理 / 源码逐行解剖 / Diff 审计脚本实现 / 准入阻塞与退役 | [`04 · 硬核实战：理论上限、源码解剖与落地防线`](./04-admission-blocking-and-retirement.md) |
| 想查一手源码链接与外部实证资料口径 | [`reference.md`](./reference.md) · [`research.md`](./research.md) |
