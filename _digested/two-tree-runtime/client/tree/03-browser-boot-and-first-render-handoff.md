# 浏览器启动与首屏交接

> **为什么单独有这一页**：从用户在浏览器打开地址（或 Electron 壳打开内置页面）到屏幕上真正渲染出第一个 React 根插槽，中间隔着 Host HTML 注入、`__ModuleLoader__` 引导、动态插件预取和激活审计六道严谨的握手。只要其中一步顺序错位（比如 script 先于注入执行、或首屏必需包未激活），页面就会停在启动页或报致命错误。本页接在 Host 侧流水线（[`plugin-system/composition/05`](../../../plugin-system/composition/05-startup-window-and-first-screen-handoff.md)）之后，专注追踪**HTML 落到浏览器之后到第一次 `renderSlot('root')` 之前发生了什么**。
>
> 核验入口：[`docs/subsystems/web-client.md`](../../../../docs/subsystems/web-client.md) 的「Browser boot」、[`docs/subsystems/client-modules.md`](../../../../docs/subsystems/client-modules.md)、[`packages/client/web/README.md`](../../../../packages/client/web/README.md)、[`packages/client/web/src/`](../../../../packages/client/web/src/)（`boot.ts`、`boot-client.ts`、`mount.ts`、`seed.ts`、`platform.ts`）。

![浏览器启动六步](../figures/browser-boot.svg)

## 六步

| 步 | 谁做 | 事实 |
|----|------|------|
| ① 注入 | Host webserver（或桌面主进程 IPC） | Web 场景由 Host 写入 `window.__DSH_BOOT__`（组合出的 `WebBootGraph`）、装 `__ModuleLoader__` facade，并在 body 尾脚本 resolve `__DSH_BOOT_READY__`（`packages/host/webserver/src/injections.ts`）；注入在 parser-preloaded script 之前生效（`docs/subsystems/web-client.md`）。桌面场景由 `serveWebDocument` 注入 `__DSH_BOOT_READY__`，再经 `DESKTOP_IPC.boot` 用 `applyIndexInjections` 异步落位后 resolve。 |
| ② 等就绪 | `AppWebEntry.run` | `await __DSH_BOOT_READY__?.promise`；没有 `window.__ModuleLoader__` facade 直接抛 `web boot: window.__ModuleLoader__ bootstrap facade is missing`（`packages/client/web/src/boot.ts`）。 |
| ③ 建模块系统 | boot kernel | `moduleLoader.create({ boot: win.__DSH_BOOT__, staticModules: getStaticModules(), loadBundle?, resolveAsset? })`：`getStaticModules()` 仅播种 **3** 个壳内静态模块（`@deepseek-ai/cordis`、`zod`、`@deepseek-ai/dsh-client-store`），壳不含任何 React（`packages/client/web/src/seed.ts`、`apps/web/reject-react.ts`）；同时合并 `__DSH_TRANSPORT__.loadBundle` 与 `resolveAsset`（worker 预览页走此分支）。 |
| ④ 预取 | boot kernel | `prefetchImmediateTier` 仅预取 `immediately: true` 行（包含提供 React 19 / TanStack Virtual 的 `ui-react`，以及 `ui-slots`、`ui-primitives`、`ui-dockkit` 等阶段一基础设施行）；预取失败被吞掉，因为「预取只是提前启动 transport，Loader 的导入会重试并报这个 bundle 的错」（`packages/client/web/src/boot.ts`）。 |
| ⑤ 挂 Loader、建 entry | `bootClient` | `ctx.plugin(Loader)` → `loader.internal = modules` → `modules.entries.start(loader, manifest)` → `loader.await()` → `assertEntriesActive`（`packages/client/web/src/boot-client.ts`）。 |
| ⑥ 交接 | `mountClient` | 在挂载根容器前先安装 `installWindowDragRecall`（`packages/client/web/src/boot.ts`），再在 `ctx.inject(['uiRenderer'], ...)` 里调用 `uiRenderer.mount(container)`；`uiRenderer` 被替换会自动重新挂载（`packages/client/web/src/mount.ts`）。 |

## 失败面：画面为什么停在 boot page

`assertEntriesActive`（`packages/client/web/src/boot-client.ts`）依据全局必需列表 `requiredClientEntryNames`（覆盖 `client-modules`、`api-session-controller`、`ui-renderer`、`ui-layout`、`ui-session`、`ui-session-status`、`ui-chat`、`ui-sidebar`）检查所有未进入 `active` 的 entry，把每个异常归入三类：

- `import failed: <reason>`：模块系统记下的导入失败（或导出非插件而无法建 fiber）；
- `pending (waiting for services: a, b)`：它 `inject` 的服务当前无人提供；
- 其它状态直接打状态名（`loading` / `failed` 等，其中 `failed` 异步读出 fiber 记录的激活异常）。

只要有必需 entry（或其等待的上游依赖）未激活，审计一次抛出汇总错误并拒绝启动；若仅可选 entry 失败，则打印一条 console warning 后放行应用挂载。启动失败由 `AppWebEntry.run` 的 catch 收口：`console.error` 原始错误，若外部提供了 `onFailure`（如 Desktop 的原生恢复），则保留 loading 页并交由 carrier 呈现，否则由 framework-free 的 `BootPage.fail()` 在页内呈现错误（`packages/client/web/src/boot.ts`）。

## 两个不变量

**模块顺序 ≠ Cordis 激活。** `entries.start` 与 `immediately` 预取只保证每个 entry 的模块能被同步 `require` 物化；谁先 active 由 Cordis fiber 对 service 的 `inject` 等待决定（[`02-module-identity-external-imports-and-service-activation.md`](./02-module-identity-external-imports-and-service-activation.md)）。所以「entry 都在，但画面不对」通常不是启动顺序问题。

**基线由静态种子与阶段一行共同满足，且壳与 React 严格绝缘。** `getStaticModules()` 用 `satisfies Partial<Record<PlatformModule, DshClientModuleManifest>>` 只声明壳内 3 个静态模块，`apps/web/reject-react.ts` 保证壳永不引入 React，而 `ui-react`（经 `provides`）与 `ui-slots` / `ui-primitives` / `ui-dockkit`（各自作为 `immediately: true` 动态行）在阶段一补齐 `PLATFORM_MODULES` 的其余 8 项；静态门禁 `verify-client-packages` 保证三类供给方完整覆盖且无冲突（`packages/client/web/src/seed.ts`、`platform.ts`）。

## 插件作者视角

| 症状 | 先查 |
|---|---|
| 你的包完全没出现在启动列表 | manifest 里没有这一行：`dsh.client` 声明、bundle 的 patch 行、以及 `immediately` 是否写对（[`../rules/02-client-dependencies-build-environment-and-package-registration.md`](../rules/02-client-dependencies-build-environment-and-package-registration.md)） |
| `pending (waiting for services: …)` | `inject` 写了一个当前树里没人提供的服务；确认提供者在同一 profile，且没有被 gate 成 detached |
| `import failed: …` | bundle 路由、`rev`、裸 specifier 解析或缺失 `ui-react` / `immediately` 基线行；机制见 [`02-module-identity-external-imports-and-service-activation.md`](./02-module-identity-external-imports-and-service-activation.md) 与 `docs/subsystems/client-modules.md` |
| 画面停在 boot page | 先看 entry 名和失败原因；若 carrier 提供了 `onFailure`，boot page 不会画错误面板，去 carrier 的日志找 |
| 想在自己的 entry 里等别人 | 用 `inject`；不要在 `apply` 里轮询 `ctx.get(...)`——`ctx.get` 读全局服务表，绕过 fiber 的等待语义（[`../../framework/01-cordis-primitives-and-source-ownership.md`](../../framework/01-cordis-primitives-and-source-ownership.md)） |
