# 客户端热更新与模块缓存

> **为什么单独有这一页**：不仅开发态改完几行 `packages/client/` 组件能在不刷新整页的情况下热替换，线上运行的 Web / Desktop 页面在用户启用或禁用插件、或修改同步配置（synced plugin configuration）时，同样依赖同一条图同步链路。它不是标准 Vite HMR，而是通过认证的 Typert Remote 流把 Host 图变化与 bundle 重建同步到浏览器 Cordis 树。如果不知道 `pluginEvents/follow` 三类帧、自挂载命名空间以及 `rebuilt()` 修订规则，一旦热更新不生效或配置不同步就无从排查。本页把这条横跨 Node 与浏览器的客户端图同步与热更新链路讲清。
>
> 核验入口：[`packages/client/hmr/README.md`](../../../../packages/client/hmr/README.md)、[`packages/client/hmr/src/index.ts`](../../../../packages/client/hmr/src/index.ts)、[`packages/client/hmr/src/plugin-events.ts`](../../../../packages/client/hmr/src/plugin-events.ts)、[`packages/client/hmr/src/client/index.ts`](../../../../packages/client/hmr/src/client/index.ts)、[`packages/client/hmr/src/types.ts`](../../../../packages/client/hmr/src/types.ts)、[`packages/client/modules/README.md`](../../../../packages/client/modules/README.md)。

## 定位：出货 Web 始终挂载，开发期附加 watcher

出货的 Web 组合（`packages/bundle/web-app/cordis.patch.yml` 的 `client-hmr` 行）**始终挂载** `@deepseek-ai/dsh-client-hmr`：常规运行下它负责把插件启停引起的图变更与同步插件配置（`.volatile()` Config 投影）实时送到已打开页面；开发期运行 `pnpm run dev:web`（或 `--no-serve` 附加 watcher）时，构建 watcher 重写客户端 bundle 并在全部包内 chunk 落盘后重戳 `lib/client.js`，同一条链路顺带完成代码热替换（`packages/client/hmr/README.md`）。

## 两半与认证流 `pluginEvents/follow`

| 组成 | 文件 | 职责 |
|---|---|---|
| Host 轮询与入口 | `packages/client/hmr/src/index.ts` | 对当前图内每个包的 stamped entry artifact 做单定时器 stat-poll（`pollIntervalMs` 默认 `500`，只比对 `mtimeMs`/`ctimeMs`/`size`），变化时调 `ctx.clientModules.rebuilt(id)`；同时挂载 `PluginEvents` 服务 |
| Host Remote 服务 | `packages/client/hmr/src/plugin-events.ts` | `PluginEvents`（继承 `TypertRemoteService`，namespace `'pluginEvents'`）提供 `@Remote({ mode: 'stream' }) follow(signal)`。每代流启动前先挂监听再读基线，按调用方 `principal` 调用 `ctx.clientModules.graphFor(follower.principal)`（仅 owner 拿到配置的 synced 值，非 owner Peer 如 LiveShare 访客只拿 schema 默认值） |
| Client 自挂载与消费 | `packages/client/hmr/src/client/index.ts` | 浏览器半边通过 `await ctx.remote.$mount(pluginEventsRemote)` **自挂载** `pluginEvents` 命名空间（不依赖 `api-remotes` 聚合包），在 `ctx.remoteAccess.whenAccess('pluginEvents/follow', ...)` 允许期间经 `RemoteSnapshotStream` + `ctx.remote.$stream` 订阅流；Host 重载导致的 `gateway/invocation-unavailable` / `gateway/service-unavailable` 与服务端结束均映射为 `gateway/carrier-lost` 触发重连，收到的帧交由 `ctx.modules.entries.sync()` / `reload()` 串行处理 |
| 共享帧类型 | `packages/client/hmr/src/types.ts` | 定义三类帧 `PluginsEventFrame`：`baseline`（每代流开头的完整 `WebBootGraph`，含各行 synced configuration 与 Host `release`）、`graph`（结构或 synced 配置变化后的完整图增量）、`rebuilt`（单个重建的 `{ id, rev }`） |

## 一次 swap 的顺序与级联

1. `rebuilt` 帧到达后，entry controller 使旧模块缓存失效，并在**旧 fiber 仍在服务**时预取该条目的单资源脚本（`packages/client/hmr/README.md`）。
2. 删除注册表里的旧运行时，等待旧 fiber 及其异步 effect 排空，清理 entry 引用并移除归属样式表。
3. 模块系统先物化新导出，再调用 `entry.refresh()` 经 Loader 重新挂载——这样 import 失败会直接进入页面诊断，而不只是被 Loader 吞进日志；新样式表在旧 effect 结束后注入。
4. **级联不用 HMR 记账**：Cordis fiber 的 activation epoch 拼着所依赖 service provider 的 `uid`，provider 的 fiber 一换，所有依赖方由 Cordis 自己级联重载。
5. **支持自重载**：`client-hmr` 自身也是图内条目；当 `rebuilt` 命中自身时，在途替换在旧 bundle 闭包中完成，新 bundle 的 `apply` 开启一条新的 `pluginEvents/follow` 通道。
6. 成功后 UI 立即生效——代价是被替换插件内部的 React state 会重置，而 Session、Workspace 与 Connection 层状态保持存活。

## 缓存修订与 Host release 边界

`rebuilt(id)` 是完成构建的 bundle 进入模块图的唯一入口：mtime、ctime 与 size 未变时不读文件内容、不改修订号，Host 重启在产物未变时保留相同 `rev`，因此流重连不会无谓替换浏览器插件（`packages/client/hmr/README.md`、`docs/subsystems/client-modules.md`）。`onRebuilt` 只在 `rev` 真变时触发，`onGraphChanged` 是 pull 模型。

**Host release 保护**：每个图都携带 Host 发布标识 `release`（`version` + 构建期写入的 `commit`）。页面只在该标识与启动时一致的情况下应用 `graph` 与 `rebuilt` 帧；若连接的 Host 切换到另一发布版本，页面保持现有插件运行、不套用新图，而是发布 `ctx.modules.entries.releaseChange` 提示整页刷新（`packages/client/modules/README.md`）。

## 失败策略

下载失败时**旧插件继续运行**；一旦旧 fiber 已经拆掉，import 或激活失败**不会**回滚到上一份 bundle，错误会出现在 Plugins 页面的页面级同步提示中，并提供 **Retry this page** 按最新图重试（即使 `rev` 未变），不影响其它健康插件。由于流运行在 Connection 与 API Gateway 之上，若替换这两者本身失败，页面将停止接收图变化直到整页刷新（`packages/client/hmr/README.md`）。

## 插件作者视角

- **热替换会重置组件内 React state**：用户草稿等跨重载需保活的状态不要只放组件 local state。
- **`apply` 必须严格可重入**：依赖方会随 provider 级联重载，一切注册必须挂在 `ctx.effect()` / `ctx.on()` 下自动撤销。
- **synced 配置变更不触发 remount**：只改动 `.volatile()` 同步字段时，由 `graph` 帧驱动更新对应 `SyncedConfigRef`，插件不会卸载重载（`packages/client/modules/README.md`）。
- **改了模块身份（`dsh.client.external`、包名、`./client` 导出）需重启 Host 或刷新页面**（[`../rules/02-client-dependencies-build-environment-and-package-registration.md`](../rules/02-client-dependencies-build-environment-and-package-registration.md)）。
