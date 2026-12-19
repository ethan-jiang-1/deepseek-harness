# 测试阶梯与客户端结构门禁

> **为什么单独有这一页**：改了几行客户端 UI 或样式后，最纠结的是验证尺度——每改一行就跑整仓全套检查会慢到没法迭代，但只跑单测又可能漏掉前端包依赖边界、多语言未入字典、路由硬编码、高开销选择器或主题属性泄露，等到 CI 才全红。本页把客户端日常验证按代价排成三级阶梯，并点破六道专用客户端结构门禁各自真正在防什么，让你每次改动都能选到**刚好够覆盖影响面、又最省时间**的那一档检查。
>
> 核验入口：[`packages/client/AGENTS.md`](../../../../packages/client/AGENTS.md)（「Testing and local check ladder」）、[`docs/testing.md`](../../../../docs/testing.md)、[`scripts/run-gates.ts`](../../../../scripts/run-gates.ts)（`sharedHygieneGates`、`check-all`）。

## 测试阶梯

GUI 测试的三层结构与仓库级策略在 `docs/testing.md`。按改动面选最窄一级（`packages/client/AGENTS.md`）：

1. **每个 GUI 代码改动**：跑 `pnpm run test:gui`（秒级，无浏览器无服务器，是日常内循环）。
2. **任何可能改变组装后浏览器或可见 conversation/UI 输出的改动**（client 组件或文案、`apps/web`、Vite、`dsh-host-webserver`、connection/handler/stream）：额外跑 `DSH_SNAPSHOT=replay pnpm run test:web`，它会重建 frontend dist 再跑 browser smoke（无 `DEEPSEEK_API_KEY` 时 real-host case 自跳过）加 keyless 重放 e2e；`DSH_SNAPSHOT=refresh` 只在确认输出变化有意之后使用，`DSH_SNAPSHOT=record` 带 key 重录 fixture。
3. **PR 之前**：按 `.agents/skills/dsh-pre-push-checks/SKILL.md` 选择覆盖变更面的最窄检查集合，不盲跑全仓套件。

覆盖率与环境的硬规定：Client source 包在 per-file 100% coverage gate 内（`pnpm run test:coverage`），真的不可达防御分支用 `/* v8 ignore -- <reason> */` 写明理由，绝不用裸 ignore；组件 spec 用真实 props 或驱动的 fixture runtime 渲染并断言用户可见行为（不断言 class 名、hook 内部或 render 次数）；jsdom 环境来自 spec 第一行的 `// @vitest-environment jsdom` pragma，共享 config 保持 node-env；每一级只断言自己那层——数据层语义归 runtime 与 host 套件，组件 spec 覆盖呈现行为。若 `test:gui` 在未改动代码上红，既不静默修也不忽略，如实写入交接报告（`packages/client/AGENTS.md`）。

## 客户端结构门禁各拦什么

`scripts/run-gates.ts` 在静态/卫生门禁集合中编排了六道直接面向浏览器客户端的结构门禁：

| gate | 拦什么 | 什么时候红 |
|---|---|---|
| [`verify-client-packages`](../../../../scripts/verify-client-packages.ts) | 模块图与包声明：baseline 重复、空值/重复值、指向自己、无 supplier、无生产源码 import 的过期声明、同步 `dsh.client.external` 环、`ui-slots`/`ui-primitives`/`ui-dockkit` 手写包根的仓内裸导入，以及平台模块配置错位 | 新包 manifest 重复声明 `PLATFORM_MODULES`；feature 包请求非法 external；两个包互相请求成环；仓内写裸包根导入而非 `/client` |
| [`verify-client-domain-graph`](../../../../scripts/verify-client-domain-graph.ts) | 包内三层：`contract/` 是唯一共享 API，`<domain>/` 是实现，`apply.ts`/`index.ts` 是组装点；兄弟 domain 之间不得 import | 多域包里两个 domain 直接互相 import；顶层非组装文件 import 任意 domain |
| [`verify-client-ui-i18n`](../../../../scripts/verify-client-ui-i18n.ts) | 文案归属：产品可见字符串必须来自 typed locale 字典，经标准 `t` seat 或已本地化的 prop 到达组件 | 组件里硬编码中文或英文标签；非字典文件承载产品文案 |
| [`verify-client-route-resolution`](../../../../scripts/verify-client-route-resolution.ts) | 浏览器面文档相对路由：请求目标（`fetch`/构造器/动态 import/`src`/`href`）与静态生成的浏览器引用不得写死根绝对（`/api/...`）、协议相对（`//host/...`）或绝对应用 URL，也不得手读 `location` 重拼 base | 浏览器代码直接写 `fetch('/api/...')` 或 `new URL(..., location.origin)` 破坏子路径挂载能力 |
| [`verify-css-selectors`](../../../../scripts/verify-css-selectors.ts) | Chromium Blink 选择器分桶成本：拒绝无桶键且含 `:not()`/`:empty`/`:has()` 的主题复合选择器、无作用域全局通配符（`*`/`body *`）以及位于主题复合选择器之外的 `:has()` | 写了 `.row > :not(.nav)`、`body *` 或 `.row:has(.x) .child`（确需豁免须在规则上一行写 `css-selector-gate:` 理由注释） |
| [`verify-theme-attributes`](../../../../scripts/verify-theme-attributes.ts) | 主题属性封装：禁止 `packages/client/ui-*` 及声明 `dsh.client` 的实验包在 CSS/TS 中读写 `data-ds-dark-theme`、`data-ds-theme-source` 及其 `dataset` 拼写 | feature 插件直接查 `body[data-ds-dark-theme]`，而非使用 CSS `light-dark()` 或 `useTheme`/`ctx.theme` |

六道门禁的共同点：它们检查的是**包与包之间、文件与文件之间的结构不变量**，不启动浏览器也不跑业务运行时——因此都能秒级完成、适合放进开发内循环；运行时行为正确性仍由 `test:gui` 与 `test:web` 负责。
