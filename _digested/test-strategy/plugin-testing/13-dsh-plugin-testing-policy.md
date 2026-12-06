# 13-dsh-plugin-testing-policy.md: 插件测试政策

## 概念 (Concept)
DSH 插件测试不仅是业务校验，更是**生产环境集成验证**。插件作者必须遵循五级台阶模型，将导出守卫、行为 spec、生命周期、REAL composition 和组装转录串联起来。

![插件证据阶梯](./figures/plugin-evidence-ladder.svg)

## 背后思考 (Insight)
*   **发布即组装**：插件的生产环境行为（包括注入、装配）在非发布形态下往往是不可见的，必须通过 REAL composition 测试来显性化。
*   **导出即约束**：导出的类型形态是 Cordis 框架加载的关键契约，必须通过“导出守卫”强制保护。

## 工程实践推荐 (Practice)
*   **五级台阶**：从 L0（单测）到 L4（发布冒烟），严格遵循每一层的契约。
*   **严格遵循“五步走”**：导出形态守卫 → 行为 spec → 注册表生命周期 → REAL composition → 组装转录。

## 参考 (Reference)
*   [插件测试 playbook](./14-dsh-plugin-testing-playbook.md)
*   [插件仓契约](./15-dsh-plugin-testing-contract.md)

# 13 — 插件测试策略：政策对一个新插件的要求

> 本篇面向**插件作者**：DSH 出厂自带的包、`ctx` 服务与工具包数量以 [`plugin-system/inventory/`](../../plugin-system/inventory/00-map.md) 和 [`claims.json`](../../harness-idea/claims.json) 的指标为准（工具包数取 `docs/tool-catalog.md` 的 Tool Package Map 行数）；本篇实测另统计两个与测试面相关的数：以 named export 形态导出 `inject` 的包（口径：`packages/*/*/src/index.ts` 含 `export const inject`）、client `ui-*` 包（`packages/client/ui-*`，不含 `extensions/ui-cordis`）——它们全部按同一套测试要求受审。数量随版本变化，复测命令见 [`02`](../philosophy/02-dsh-testing-tiers-and-selection.md) 与 [`09`](../execution/09-dsh-testing-infrastructure.md)。[`plugin-system/inventory/`](../../plugin-system/inventory/00-map.md) 讲"货架上有什么、九形态 × 四 role 怎么分"；本篇讲"你写一个新插件，测试面怎么摆"。政策教义见 [01](../philosophy/01-dsh-testing-philosophy-and-doctrine.md)，分层与车道见 [02](../philosophy/02-dsh-testing-tiers-and-selection.md)。

## 先对齐五个名词（本篇自足，不依赖其他篇）

| 名词 | 一句话 |
|---|---|
| **DSH 插件** | 一个 npm 包。function 插件具名导出 `name` / `inject` / `Config` / `apply`，**不得有 default export**；service 插件 default-export 服务类。`inject` 声明要从 `ctx` 取哪些已有服务 |
| **Loader + cordis.yml** | 运行时按 YAML 把插件装进进程的装载器；`cordis.yml` 每行 `- name: 包名`，可有 `config:` 块。产品以 bundle/profile 预组装它 |
| **`ctx` 与 fiber** | 插件运行所在的上下文。`ctx.plugin()` 挂服务、`ctx.effect()`/`ctx.on()` 挂贡献；每个插件一条 fiber，**dispose 即撤销其全部贡献**（热插拔的机制基础） |
| **registry 贡献** | 插件向各注册表注册的东西：工具（`ToolRuntime`）、session 投影、命令、client UI slot……注册必须可撤销 |
| **脚本化模型** | 实现 `LlmAdapter`、按脚本吐 `StreamChunk` 的假模型（如 `MockAdapter`）——插件测试里唯一常见的 mock |

## 现象是什么：同一套要求，形态随插件类型变

`docs/testing.md` 的条款是通用的，但落到插件身上有固定形态：**导出形态守卫 → 行为 spec → 注册表生命周期 → REAL composition → 组装转录**，五个台阶逐级抬高入口真实性。跳过任何一级，都有对应的、已经发生过的事故或明文禁令。

**台阶与 [02](../philosophy/02-dsh-testing-tiers-and-selection.md) 七层的关系**：台阶不是新的层——台阶 1~3 都落在 **Unit 层**内（一个 spec 文件可以同时覆盖三阶）；台阶 4 落在 **Real-API e2e 车道**（`loader-composition.e2e.ts`，keyless、无模型调用）与 built-bin-smoke 门；台阶 5 就是 **Snapshot 层**。

![插件测试证据阶梯](./figures/plugin-evidence-ladder.svg)

## 台阶一：导出形态守卫（spec 级，成本最低）

function 插件以 named exports 发布 `name` / `inject` / `Config` / `apply` 且**不得有 default export**；service 类插件 default-export 服务类。可直接照抄的守卫（样板 `packages/lsp/tool-lsp/tests/load-path.spec.ts:14`）：

```ts
const loader = Object.create(Loader.prototype) as Loader
expect('default' in toolLsp).toBe(false)
const unwrapped = loader.unwrapExports(toolLsp) as Record<string, unknown>
expect(unwrapped).toBe(toolLsp)                        // round-trip：Loader 不丢命名空间
expect(unwrapped.name).toBe('tool-lsp')                // name / inject 穿过 unwrapExports 仍在
expect(unwrapped.inject).toEqual(['tools', 'lsp', 'systemPrompt', 'workingDirectory'])
```

为什么这么严：postmortem 0001 的 bug #1——一个多余的 `export default` 让 Loader 的 `unwrapExports` 解析到裸函数、丢弃整个模块命名空间，Loader smoke 依然绿。全仓 45 个 spec 含此断言；`packages/AGENTS.md` 把它固化为包层常驻条令（[06](../execution/06-dsh-testing-rules-ownership.md)）。

## 台阶二：行为 spec（进程内，真依赖只 stand-in 最外层包装）

**政策原文的投影**："keep everything downstream real"（[01](../philosophy/01-dsh-testing-philosophy-and-doctrine.md) 教义 4）。插件的样板写法（`packages/todo/tool-todo/tests/tool-todo.spec.ts`，头注释自述意图）：

```ts
async function setup(allowParallelInProgress: boolean): Promise<Context> {
  const ctx = new Context()
  await ctx.plugin(SystemPrompt)              // 真依赖服务
  await ctx.plugin(ToolRuntime)
  await ctx.plugin(SessionProjectionRegistry)
  await ctx.plugin(tool, { allowParallelInProgress })   // 被测插件本体
  return ctx
}
// 断言从注册后的真入口进，而不是直调插件导出的函数：
ctx.tools.execute({ signal, callId, name: 'todo_write', arguments: args, agent })
```

> "…with a fake parent Agent carrying a real `Session` — so the append the tool makes is observable on a genuine session log (**only the agent wrapper is a stand-in; the session and the tool are the shipping code**)."

要点：挂**真实的**依赖服务，只把 parent Agent 换成带真 Session 的假包装；断言 schema 形状、参数校验、错误结果、session log 副作用（`agent.session.snapshotEvents()` 找 `todo/write` 事件）。独有的配置行为单列 describe（tool-todo 的 `allowParallelInProgress` 一节）。

## 台阶三：注册表生命周期（HMR-safety 是强制模式）

"Every registry gets an HMR-safety test (dispose the contributing fiber, assert cleanup)"——全仓测试文件实测 67 处 / 56 个 spec·e2e 文件（不含 `lib/` 共 70 处）含 `(HMR safety)`。插件作者要证明：dispose 掉自己的 fiber，贡献消失，服务自身 built-in 不受影响。样板：`packages/todo/tool-todo/tests/projection.spec.ts`。

## 台阶四：REAL composition（两级，分工不同）

政策原文："Hand-built `ctx.plugin(...)` suites are insufficient"——手工 `ctx.plugin()` 拼出来的组装不算证据，要让**真的 Loader 读真的 cordis.yml**。两个级别：

1. **进程内真 Loader boot**（`*.spec.ts`）——证明 **Config 是真配置**。样板 `tool-todo/tests/loader-composition.spec.ts`（头注释："Proves `allowParallelInProgress` is real configurability and not a constant"），可抄骨架：

```ts
const ctx = new Context()
await ctx.plugin(Loader)
ctx.loader.builtins.include = Include
ctx.loader.internal = { version: 'v2', async import(specifier: string) {
  if (!modules.has(specifier)) throw new Error(`unexpected Loader import: ${specifier}`)
  return modules.get(specifier)          // 只放行白名单模块——boot 顺带钉住 import 面
} }
await ctx.loader.create({ name: 'cordis:include', config: { path: pathToFileURL(configPath).href } })
await ctx.loader.await()
```

   断言**两脸**：同一个 flag，模型可见的 description 措辞跟着变、接受的行为跟着变——这是 root `AGENTS.md` "no hardcoded tunables" 的测试投影：`DEFAULT_*` 常量或单测 hook 不构成可配置性证据。
2. **子进程 Loader smoke**（`*.e2e.ts` + `runLoaderSmoke`）——证明发布形态组装与可选性。样板 `packages/subagent/subagent-codex/tests/loader-composition.e2e.ts`：把 `PATH` 置空（"Loading the optional package must not probe or start a Codex binary"），断言 stdout 的完整 provider 拓扑 JSON。

两级都过了，才轮到台阶五。

## 台阶五：组装转录（model-visible 改动必须同 PR）

插件会改模型请求/转录的（新工具、新 system prompt 注入、新投影事件），同 PR 加或更新 keyless 录制场景（[10](../mechanisms/10-dsh-snapshot-machinery.md)）。插件在快照里的出现方式是 **patch**：`snapshots/session/*/cordis.snapshot.yml` 用 `disabled: true` 禁掉真实 provider、用场景 `config:` 覆盖本插件参数——真实插件、场景配置、回放模型流。

## 配套纪律（与台阶同交）

- **mock 白名单**：插件测试里唯一常见 mock 是脚本化模型（`MockAdapter`，跨包经源码平面相对导入复用）；网络/时钟才可 mock。with-key e2e 用共享 harness 挂全真栈（`packages/fs/tool-fs/tests/harness.ts` 挂 AgentLoop + LlmDeepSeek + LocalFileSystem + FsPolicy + ToolFs），harness 放 include 之外（[02](../philosophy/02-dsh-testing-tiers-and-selection.md)）。
- **face 命名**：`.host.spec`（全仓 135 个）与 `.client.spec.*`（945 个，含 `.ts` 与 `.tsx`）后缀决定该文件被哪个 tsc face program 类型检查（[02](../philosophy/02-dsh-testing-tiers-and-selection.md) "测试代码自身也过静态门"）；client 侧再加 `@vitest-environment jsdom` pragma。
- **无运行时 `./invariant` 入口**：插件不发布 `./invariant` companion 或注册表断言，运行时关系由静态类型、导出守卫与产品面测试守卫（背景见 [`docs/upgrade-guide/v0.2.0-rc.2/remove-runtime-invariants/guide.md`](../../../docs/upgrade-guide/v0.2.0-rc.2/remove-runtime-invariants/guide.md)）。
- **README 限制清单**：`verify-package-readme-limitations` 门要求插件 README 带已知限制节——mock 证明不了什么，要写下来（[09](../execution/09-dsh-testing-infrastructure.md)）。

## 为什么这么定（解释）

1. **台阶是按"事故成本"排的**。导出形态最便宜（一行断言）却挡住过最贵的事故（0001 生产炸裂）；REAL composition 最贵（boot 成本），所以放在行为 spec 之后只测"组装语义"（Config 与实例拓扑），不重复测行为。
2. **两级 REAL composition 分工 = 组装语义与发布形态分离**。进程内 boot 快、可断言上下文内部状态；子进程 smoke 慢、只断言可观测 stdout——它顺带成为 built-bin-smoke 门（17 文件清单，[07](../execution/07-dsh-ci-gates-and-reliability.md)）的一部分，在 CI 上用 built 产物再跑一遍。
3. **Config 的"两脸跟随"断言是插件特有的**。库的配置测试只验行为分支；插件的配置还会流到**模型可见面**（description、prompt），所以可配置性证据必须同时覆盖两脸。

## 源码锚点

- `packages/todo/tool-todo/tests/`——四件套全景（本篇与 [14](./14-dsh-plugin-testing-playbook.md) 的主样板）
- `packages/lsp/tool-lsp/tests/load-path.spec.ts:14`——导出形态守卫样板
- `packages/subagent/subagent-codex/tests/loader-composition.e2e.ts`——子进程 REAL composition 样板
- `packages/fs/tool-fs/tests/harness.ts`——with-key e2e 的全真栈 harness
- `packages/AGENTS.md` + `docs/testing.md` "Test the real entry path"——政策原文
- `docs/postmortem/0001-acp-default-export-drops-inject.md`——为什么台阶一存在

## 最小例证

1. **守卫可检索**：`grep -rn "expect('default' in" --include="*.spec.ts" .`——45 个文件。
2. **Config 两脸跟随可复现**：读 `tool-todo/tests/loader-composition.spec.ts` 两个 it——同一个 flag，断言 description 包含/不包含两种措辞、并行写被拒/放行。
3. **可选性可复现**：读 `subagent-codex/tests/loader-composition.e2e.ts` 的 `PATH: ''` 与断言 JSON。
