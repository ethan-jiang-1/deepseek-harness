# 模块身份：baseline、`external` 与激活顺序

> **为什么单独有这一页**：在浏览器动态加载体系里，新人最常踩的两颗雷都和「以为在写普通 ESM import」有关：要么在自己的插件里重复声明了 `react` 或 `@deepseek-ai/cordis` 被门禁打回，要么混淆了「模块什么时候同步物化（`external`）」与「Cordis 插件什么时候异步激活（`inject`）」两件事，结果一不小心写出模块依赖环被当场拒载。本页接在六层依赖之后，专门把**平台内置基线、`dsh.client.external` 边界、三类供给方形态以及模块顺序 vs Cordis 服务顺序的本质差别**一次讲清。
>
> 核验入口：[`docs/subsystems/client-modules.md`](../../../../docs/subsystems/client-modules.md)、[`packages/client/web/src/platform.ts`](../../../../packages/client/web/src/platform.ts)、[`packages/client/web/src/seed.ts`](../../../../packages/client/web/src/seed.ts)、[`apps/web/reject-react.ts`](../../../../apps/web/reject-react.ts)、[`packages/client/ui-react/tsdown.config.ts`](../../../../packages/client/ui-react/tsdown.config.ts)、[`packages/client/AGENTS.md`](../../../../packages/client/AGENTS.md)。

## `PLATFORM_MODULES` 基线与三层供给

客户端隐式基线集中在 [`packages/client/web/src/platform.ts`](../../../../packages/client/web/src/platform.ts) 的 `PLATFORM_MODULES`（共 11 个 specifier）与 `PRELOADED_CLIENT_EXTERNALS`（留给必须在 shell boot 前到达其 factory 的动态行，当前为空）。这 11 个基线模块并非全部由 shell 静态打包，而是按三层分摊供给：

| 供给层 | 包含的 `PLATFORM_MODULES` 条目 | 机制与约束 |
|---|---|---|
| **Shell 静态种子（3 项）** | `@deepseek-ai/cordis`、`zod`、`@deepseek-ai/dsh-client-store` | `packages/client/web/src/seed.ts` 的 `getStaticModules()` 仅播种这 3 项，类型收口为 `satisfies Partial<Record<PlatformModule, DshClientModuleManifest>>`（其中 `client-store` 以 `staticLinked` 构建并导出 `__$dsh_client_module_manifest`）。**Shell 不含任何 React**：`apps/web/reject-react.ts` 的 `rejectShellReact()` Vite 插件会在页面构建与 worker 构建中直接拒绝任何直接或间接的 `react` / `react-dom` 导入。 |
| **`ui-react` `provides` 供给（5 项，React 19.3）** | `react`、`react/jsx-runtime`、`react-dom`、`react-dom/client`、`@tanstack/react-virtual` | `@deepseek-ai/dsh-client-ui-react` 是 `immediately: true` 的动态插件包，在 `packages/client/ui-react/tsdown.config.ts` 中通过 `clientBundle(import.meta.dirname, ['lib/types/index.js'], { provides: { ... } })` 为每个 id 生成包内 chunk 并在入口注册中声明 `provides`；全仓客户端统一运行在 React 19.3（[`docs/upgrade-guide/v0.2.3-alpha.2/react-19-client-runtime/guide.md`](../../../../docs/upgrade-guide/v0.2.3-alpha.2/react-19-client-runtime/guide.md)）。组合可通过替换 `ui-react` 行替换 React 运行时。 |
| **`immediately: true` 动态插件行（3 项）** | `@deepseek-ai/dsh-client-ui-slots`、`@deepseek-ai/dsh-client-ui-primitives`、`@deepseek-ai/dsh-client-ui-dockkit` | 三者均是 `immediately: true` 的动态 Loader 插件包（不再是 shell 静态模块；[`docs/upgrade-guide/v0.2.3-alpha.2/client-packages-dynamic-plugins/guide.md`](../../../../docs/upgrade-guide/v0.2.3-alpha.2/client-packages-dynamic-plugins/guide.md)），在 `packages/bundle/web-app/cordis.patch.yml` 拥有各自的动态行并由 `lib/client.js` 按包名注册到模块表。它们的 Host 入口为手写空 `src/index.js`（无 `src/index.ts`），根 `types` 复用 `lib/types/client/index.d.ts`；**仓内代码必须一律经 `<package>/client` 导入与做声明合并**（`verify-client-packages` 拒绝仓内裸包根 import，因仓内根解析会命中空 Host `src/index.js`；浏览器模块表则会把 `<package>` 与 `<package>/client` 解析为同一份导出）。 |

baseline external 对每个动态 bundle 都是隐式的：**不要**在包 manifest 的 `dsh.client.external` 里重复任何 `PLATFORM_MODULES` 条目（`packages/client/AGENTS.md`）；`verify-client-packages` 会把重复声明直接判 fail 并要求删除（`scripts/verify-client-packages.ts`）。

## `dsh.client.external`、三种供给方形态与包内 chunk

`dsh.client.external` 不是 feature plugin 之间互相引用的依赖机制，主要保留给 infrastructure、transport 或 generated assembly；**feature plugin 仅允许经 `dsh.client.external` 请求 `packages/api/` 行**，不得借它获取另一个 feature plugin 的运行时值（`packages/client/AGENTS.md`）。请求 `<specifier>` 同时覆盖 `<specifier>/client`；`verify-client-packages` 拒绝非允许范围的运行时 external 请求，提示「只共享类型或调注入的 Cordis service」。沉默即私有副本：普通非基线第三方库可各自打包进自己的 bundle，只经 `import type` 到达的类型在编译期被擦除、不产生模块请求。

一个模块请求存在**三种供给方形态（Supplier forms）**（`packages/client/AGENTS.md`、`packages/client/modules/README.md`）：

1. **动态包行 id**：一个在当前 boot graph 中注册了自身的动态插件包（含 `ui-slots`/`ui-primitives`/`ui-dockkit` 及 `packages/api/*` 等动态行）。
2. **Shell 静态表 key**：`getStaticModules()` 提供的精确静态表 key（`@deepseek-ai/cordis`、`zod`、`@deepseek-ai/dsh-client-store`）。
3. **`immediately: true` bundle 入口注册中的 `provides` id**：仅限于 stage-one `immediately` 包且全仓目前只允许 `ui-react` 使用；feature plugin 永不提供 module id，也不存在 `dsh.client.provide` manifest 字段。

门禁的逐条校验清单（baseline 重复、空值、重复值、指向自己、无供给方、过期声明、同步环、手写包根裸导入）归 [`../rules/04-client-test-ladder-and-structural-gates.md`](../rules/04-client-test-ladder-and-structural-gates.md)。环被拒绝的根因在于模块请求是**同步**的：seam 是 `loader.internal = modules`，Cordis 经 `EntryTree.import` 到达插件代码，每个模块请求都必须在 Cordis 排到激活之前可同步满足；`client-modules` Node 半边按拓扑序编排，`ClientModuleSystem.import` / `prefetch` 递归注册动态 provider factory 后才让消费者物化。

**包内 chunk 规则**：源码 `import()` 会由 tsdown 拆出包内 chunk（preset 发射 `require.async("./client.<name>.js")`）。**同一包内的 chunk 之间可以有同步的互相 require**——其依赖记录在 chunk 注册的 `deps` 中，模块系统在执行前并发、传递地下载并注册整组 `deps`；被入口同步 require 的 chunk 会直接合入 `client.js` 并在入口之前注册。硬限制是：**chunk 不得反向 import 包入口，且 `deps` 永不跨包**（`packages/client/AGENTS.md`、`packages/client/modules/README.md`）。

## 模块顺序 ≠ Cordis 激活顺序

**模块顺序与 Cordis 激活不是一回事**，两者不可互换（`packages/client/AGENTS.md`）：

- **Cordis service `inject`**：单位是 service 名，时机是 runtime（fiber 等待），不满足则停在 `PENDING` 且无超时，任何提供该 service 的插件都可满足且可替换，允许成环。
- **Module graph `external`**：单位是 module specifier，时机是物化（交给 factory 的 `require` 是同步的、不能等），不满足当场抛错，只能由唯一 module 身份满足且不可替换，同步环被拒绝。

Browser boot 的口径一致：Cordis service injection 决定激活，module graph 顺序只决定同步 `require` 能否物化（`docs/subsystems/web-client.md`、`docs/subsystems/client-modules.md`）；`immediately` 只标 stage-one 预取屏障，`dsh.client.inject` 是信息性的包名边（preflight 展示、HMR diff），既不排 entry 激活也不排 `apply` 顺序。`packages/client/web` 本身不是 Loader entry，而是负责静态播种与驱动两阶段启动的壳；bundle 路由为 `GET/HEAD /plugins/??<package-a>/client.js,<package-b>/client.js&rev=<rev>`（同域另设 `/plugins/<package>/assets/<path>` 包资产路由），起始 URL 上限 3 KiB，未知或篡改的资源列表、缺失或过期 rev 一律 404 而不是回落到 SPA 的 HTML（`docs/subsystems/client-modules.md`）。

缓存修订同样只有唯一入口：`rebuilt(id)` 是变更后的 bundle 内容进入 graph 的唯一入口，它把 bundle 与当前 source map 一起重哈希，只有 rev 真变了才重组 graph 并通知；`onGraphChanged` 是 pull 模型（`docs/subsystems/client-modules.md`）。
