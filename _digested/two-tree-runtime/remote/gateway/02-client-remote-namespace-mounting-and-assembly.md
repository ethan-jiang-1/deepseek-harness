# 客户端 mount 与装配

> **为什么单独有这一页**：写了 `@Remote` 方法也在 Host 跑起来了，浏览器里 `ctx.remote.<namespace>` 却还是 `undefined` 或报 inject 错——这是插件开发最高频的困惑之一。原因在于 DSH 故意**不做运行期自动服务发现**，Client 侧到底暴露哪些远程方法完全由各包 `/remote` 子路径的显式 `$mount` 决定。本页对应 [`01`](./01-host-remote-dispatch-and-access-control.md) 的 Host 半边，讲清 Client 这一端如何把静态生成 descriptor 安装成受 fiber 生命期托管的具体 getter 方法，以及主装配包与自挂载插件的分工。
>
> 核验入口：[`docs/api-gateway.md`](../../../../docs/api-gateway.md)、[`packages/api/gateway/src/client/index.ts`](../../../../packages/api/gateway/src/client/index.ts)、[`packages/api/remotes/src/client/index.ts`](../../../../packages/api/remotes/src/client/index.ts)。

**Client 如何把 namespace 挂成 `ctx.remote.<namespace>`。** `ctx.remote` 只暴露被导入的 `/remote` 产物贡献的 namespace（`docs/subsystems/typert.md`）。`$mount(contribution)` 在调用者 fiber 里把「注册 descriptor 集」与「装具体方法」做成一次 owned 操作（`packages/api/gateway/src/client/index.ts`）：先把 contribution 注册进 `ctx.typert.remotes`，再按 `descriptor.namespace` 分组，为每组经 `ownerCtx.plugin()` 起一个 `remote.<namespace>` 子服务，并把该组方法在同一同步窗口内装上去。方法是服务上的具体 getter，不是 JavaScript `Proxy`，也没有 Host 业务 Service 类型进入 consumer。子服务名就是 `remote.${namespace}`，其生命周期覆盖它挂载的全部方法；卸载 Client contribution 会同时移除 descriptor 与具体方法、abort 在途调用，并让外部保留的旧方法句柄拒绝后续调用（`docs/api-gateway.md`）。直接与 scoped 调用分别出现在 `ctx.remote.<namespace>` 与 `agentCtx.remote.<namespace>`，依赖声明归实际调用方：只有真正读该 namespace 的业务包才在自己的 `inject` 里同时声明 `remote` 与 `remote.<namespace>`。

**主装配在一处，外加独立自挂载的产品与实验插件。** 浏览器端挂载 `/remote` 贡献分两条路径，两者共同决定「哪些 Host 方法对当前 Client 可见」（绝非运行时自动发现）：

1. **主装配聚合（`packages/api/remotes`）**：`packages/api/remotes/src/client/index.ts` 显式导入产品主线业务包的 `/remote` 子路径（数量由 [`harness-idea/claims.json`](../../../harness-idea/claims.json) 的 `remote-import-count` 指标机械核对，清单以源文件为准），循环 `await ctx.remote.$mount(contribution)` 并集中 re-export 声明合并与客户端安全载荷类型；卸载时按逆序展开，确保后挂载的命名空间先释放。
2. **自挂载插件（Self-mounting plugins）**：不依赖 `api-remotes` 聚合、在自身 Client 入口（`src/client/index.ts` 或 `src/client/mount.ts`）直接调用 `ctx.remote.$mount(...)` 挂载专属命名空间的独立插件，涵盖两类包：
   - **产品核心、基础设施与可选硬件能力包**：如 `packages/api/remote-access`、`packages/client/hmr`（自挂载 `pluginEvents`，确保图同步流不依赖 `api-remotes` 聚合可替换性）、`packages/client/remote-connection`、`packages/host/device-hub`、`packages/account/deepseek-chat-import`、`packages/computer-use/cua`、`packages/computer-use/app-cast`、`packages/shared-texture/frame-forwarding`。
   - **实验与可选 UI 扩展包（`packages/experimental/*`）**：凡自带 Host Remote 的可选实验包均在自身 Client 入口自挂载其 `/remote`（如 `liveshare`、`session-auto-resume`、`client-ui-connectors`、`client-ui-exec-host`、`client-ui-forge`、`client-ui-im-connector`、`client-ui-cot-translation`、`client-ui-voice-input`、`client-ui-read-aloud`、`client-ui-sidechat`、`client-ui-claude-code-mods`、`client-ui-office-frame-forwarding`），从而保持核心装配零实验依赖。

## 插件作者视角

四件事决定你的方法在浏览器侧**存不存在**：

- **没被 `$mount` 就等于不存在。** `ctx.remote` 只暴露被导入并挂载的 `/remote` 产物贡献的 namespace：主线产品能力进 `packages/api/remotes/src/client/index.ts`，独立/可选或基础设施插件则在自身 Client 入口显式调用 `ctx.remote.$mount(...)`。
- **inject 要写两个名字。** 真正读该 namespace 的包同时声明 `remote` 与 `remote.<namespace>`（`docs/api-gateway.md`）；只写前者，调用点可能是 `undefined`。
- **句柄有生命周期。** 卸载 Client contribution 会移除 descriptor 与具体方法、abort 在途调用，并让外部保留的旧方法句柄拒绝后续调用——不要把 `ctx.remote.x.y` 缓存到模块级变量。
- **子服务不是 Proxy。** 方法是服务上的具体 getter（`packages/api/gateway/src/client/index.ts`），所以类型来自生成的声明合并，而不是运行时反射。
