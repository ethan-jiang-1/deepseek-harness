# Host 派发与访问控制

> **为什么单独有这一页**：当客户端发出一个 `/api/<namespace>/<method>` 请求后，Host 到底按什么顺序找到插件方法、用哪套 schema 拦截脏参数、又在哪个时点校验非 owner 权限？如果不清清楚楚摆出 Host 这一端「自动发现注册 → 校验清单 → 参数验证 → 访问控制 → 解析 receiver Context → 执行派发」的固定顺序，新增 `@Remote` 方法后遇到 404、`gateway/definition-unavailable` 或权限误拒时根本无从定位卡在哪一站。本页跟完 Host 半边全流程（Client 半边见 [`02`](./02-client-remote-namespace-mounting-and-assembly.md)）。
>
> 核验入口：[`docs/api-gateway.md`](../../../../docs/api-gateway.md)、[`packages/api/gateway/src/index.ts`](../../../../packages/api/gateway/src/index.ts)、[`packages/typert/registry/README.md`](../../../../packages/typert/registry/README.md)、[`packages/typert/loader/README.md`](../../../../packages/typert/loader/README.md)、[`packages/api/remote-access/README.md`](../../../../packages/api/remote-access/README.md)。

![一次 Remote 调用的派发顺序](../figures/gateway-dispatch.svg)

**注册。** Loader 插件让每个在此组合中挂载的、带生成 export 的包自动把 Host 面反射与 schema 贡献给 registry，并在包或插件卸载时撤回；没有该 export 的包被静默跳过，所以把它加进任意组合都是安全的（`packages/typert/loader/README.md`）。`validateTypertManifest()` 是「build 产物 → 类型化 registry」的模块边界：manifest 必须指名导出它的包、face 为 `host`、持有 zod v4 schema 工厂（`create()`，首次读取时才 materialize），invocation descriptor 必须用严格 codec，任一失败都点名包与缺陷。注册按 entry 名记账、经 `ctx.typert.register()` 返回的精确 disposer 撤回，在途 import 晚于 owner 消失就丢弃（`packages/typert/loader/src/index.ts`）。它只发现 Host 面：Client 运行时由各装配点与自挂载插件显式 `$mount()` 完成。

**registry。** 一次 contribution 是一次原子且 fiber 拥有的提交：`register()` 先校验包面身份、schema 与 invocation descriptor，再用一个 Cordis effect 提交全部内容，重复身份在任何状态变更前于 owning operation 边界失败（`packages/typert/registry/README.md`、`packages/typert/registry/src/service.ts`）。`ctx.typert` 把当前环境 descriptor、显式选中的 Remote 贡献、lookup provider、scoped Context provider 与资源 kind 分开存放（`docs/subsystems/typert.md`），对应 `local` / `remotes` / `lookups` / `contexts` / `resources` 五个子 registry（其中 `typert.resources` 支持 `{ field }` 或 `{ resolve }` 函数）。消费侧读 schema 用 `get(key)` / `resolve(key)` / `list(filter?)`，读包反射用 `getPackage(name, face?)` / `listPackages(filter?)`，`toJSONSchema(key)` 不缓存地把活 Zod schema 投成 JSON Schema。

**Host 派发。** Connection 先解出自己的 carrier envelope，再调用 `ctx.typertGateway`；request 带精确命名的 wire 字段，carrier 的取消信号与调用代表的 `PeerScope` 单独传递，已释放的 Peer 在 `assertPeerLive` 被拒为 `gateway/peer-disposed`。Gateway 通过 `claimsEndpoint()`（`packages/api/gateway/src/index.ts`）只认领两段 endpoint 且有严格 descriptor 或活 SRC 标记的请求（加上内部 `REMOTE_EVENT_RESULT_ENDPOINT`），其余交回 404 / 其它 Fetch 路由（`docs/api-gateway.md`）。`resolveDescriptor()` 先查 `ctx.typert.local.get(endpoint)`；严格定义已被撤回（`hasSeen`）就抛 `gateway/definition-unavailable` 并禁止降级到 SRC，否则才走 `resolveSrcDescriptor()` 推断。

一次调用在 `prepareInvocation()`（`packages/api/gateway/src/index.ts`）中的准备顺序严格固定：

1. `assertPeerLive` 检查调用方 `PeerScope` 存活；
2. `resolveDescriptor` 解析严格或 SRC `InvocationDescriptor`；
3. `assertExactArguments` 与 `validateArguments` 校验 wire `args` 与 descriptor 完全一致；
4. **访问控制（非 owner Peer）**：在任何 lookup 或 Context 解析之前（确保被拒调用不激活冷对象），经 `callResources` 收集目标资源并调用 `ctx.remoteAccess.decide()`；拒绝即抛 `RemoteError('remote-access/denied', ...)`（访问控制策略与 list 过滤见 `packages/api/remote-access/README.md` 与 `docs/subsystems/typert.md`）；
5. `resolveReceiverContext` 解析 receiver Context，取出 `descriptor.service` 并经 `validateBinding` 校验绑定；
6. 按 `descriptor.parameters` 逐个 `resolveParameter`（JSON 值、lookup 按 id 解析回对象）；
7. 构造 `GatewayInvocation`（携带 `peer`、`signal` 与 `uplink()` 读口），若声明 `cancellation` 则在业务参数之后追加 `signal`；
8. 通过 `receiverContext.extend({ invocation }).get(descriptor.service)` 绑定调用态 `this.ctx.invocation`，取 `implementation ?? method` 交由 `invokePrepared()`（unary）或 `openStream()`（stream）执行。

通道约束与错误映射：`invokePrepared()` 拒绝 stream descriptor，`openStream()` 拒绝 unary descriptor，SRC 模式下 `srcDescriptor()` 亦拒绝非末尾的 `signal` 参数，均抛 `gateway/signature-invalid`。派发与边界失败一律走 `TypertGatewayError`（`packages/api/gateway/src/index.ts`），其 `gateway/*` 码属于共享 `RemoteError` 词汇，RPC adapter 把结构上可识别的 `RemoteError` 连同 `code` 与 `details` 原样透传，只把无法识别的异常折成 `gateway/internal`（完整错误码表见 `docs/subsystems/typert.md`）。

## 插件作者视角

四个最常见的症状，都在这条链上：

- **调用回 404。** Gateway 的 `claimsEndpoint()` 只认领两段 endpoint 且有严格 descriptor（或活 SRC 标记）的请求，其余交回 404 或别的 Fetch 路由（`docs/api-gateway.md`、`packages/api/gateway/src/index.ts`）。先查 endpoint 拼写与 descriptor 是否真的挂上，不要先怀疑网络。
- **`gateway/definition-unavailable`。** 严格定义已被撤回（`hasSeen`）时，`resolveDescriptor()` 拒绝降级到 SRC 推断——重新构建并重挂，而不是在调用侧加重试。
- **`gateway/signature-invalid`。** `invokePrepared()` 拒绝 stream descriptor、`openStream()` 拒绝 unary descriptor：声明 `mode: 'stream'` 就要用流式调用，两边的调用模式必须一致。
- **list 少了几行或返回 `remote-access/denied`。** 非 owner 调用在参数校验之后、任何 lookup 或 Context 解析之前先问 `ctx.remoteAccess.decide()`，list 结果经 `allows()` 过滤（`packages/api/remote-access/README.md`）——资源 kind 或 role 没登记，就会被拒绝或过滤掉行。
