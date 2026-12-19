# 认证与浏览器宿主

> **为什么单独有这一页**：开发态打开浏览器看到 401，或者对比 Web 与 Electron 桌面端时，常会疑惑「本地运行怎么还要认证？桌面端和 Web 端是不是共用同一条 token URL 换 Cookie 链？」——实际上 `ctx.connection` 把**传输来源围栏**与**凭据校验**拆开，凭据校验是 `ctx.connection.authentication` 双提供方能力缝隙：Web 走 `host-authentication-token` 的一次性启动 token 换签名 Cookie 链，桌面则由 `desktop-host` 挂载 `host-authentication-desktop` 验证 Electron 主进程经私有 IPC 传递的 `dsh-desktop-session=<secret>`。本页把两条认证路径与共享的准入边界说清。
>
> 核验入口：[`packages/client/connection/src/authentication.ts`](../../../../packages/client/connection/src/authentication.ts)、[`packages/client/connection/src/rpc-host.ts`](../../../../packages/client/connection/src/rpc-host.ts)、[`packages/host/authentication-token/src/index.ts`](../../../../packages/host/authentication-token/src/index.ts)、[`packages/host/authentication-token/src/browser-auth.ts`](../../../../packages/host/authentication-token/src/browser-auth.ts)、[`packages/host/authentication-desktop/src/index.ts`](../../../../packages/host/authentication-desktop/src/index.ts)、[`apps/desktop-host/src/index.ts`](../../../../apps/desktop-host/src/index.ts)、[`apps/desktop/src/web-document.ts`](../../../../apps/desktop/src/web-document.ts)、[`docs/capability-seams.md`](../../../../docs/capability-seams.md)。

## 共享准入面：`ctx.connection` 与 `ctx.connection.authentication`

`HostConnectionService`（`packages/client/connection/src/rpc-host.ts`）监听 `webserver/authorize` 并暴露 `admit(request)`，把准入分为严格的两步：

1. **来源围栏（Source Policy）**：`isTrustedRequest` 检查 `Host` / `Origin` 是否属于回环地址、监听器绑定地址或配置的 `trustedHosts`；不信任一律直接拒绝 **403**（与凭据无关）。若路由 `auth: 'anonymous'` 且通过来源检查则放行。
2. **凭据验证缝隙（`ctx.connection.authentication`）**：`ConnectionAuthentication`（`packages/client/connection/src/authentication.ts`）是一个可注册多个 `AuthenticationProvider` 的能力缝隙（`docs/capability-seams.md`）。`authenticate(request)` 按注册顺序逐个调用校验器，返回首个存活的 `PeerScope`；若无提供方接受，则按是否发生提供方内部异常分别返回 **401** 或 **503**。

该缝隙目前有两个官方实现提供方：

| 提供方包 | 适用宿主 | 凭据载体 | 签发与生命周期 |
|---|---|---|---|
| `@deepseek-ai/dsh-host-authentication-token` | Web（`dsh-web-app` 的 `authentication-token` 行） | 启动 URL `?token=<launchToken>` 换取 `dsh-auth-<sha256(authority)>` HMAC-SHA256 签名 Cookie（`v1` 浏览器、`v2` `/connect` API operator） | 签名密钥持久化在 `ctx.credentials` 的 `client-connection/browser-session`（`AUTH_RECORD_KEY`）；支持登录账本撤销（`TokenLogins`）与自动清理超过 `RETAINED_OTHER_COOKIES`（16 个）的旧端口 Cookie |
| `@deepseek-ai/dsh-host-authentication-desktop` | Desktop（由 `apps/desktop-host/src/index.ts` 动态挂载） | 私有 `Cookie: dsh-desktop-session=<secret>`（43 位 base64url） | Electron 主进程每次启动用 `DesktopParentAuthentication` 生成 32 字节随机密钥并经私有 Node IPC 发给 `desktop-host`（`receiveDesktopSecret`）；校验用 `timingSafeEqual`，返回独立 `owner` Peer |

## Web 路径：启动 token 换签名 Cookie

`host-authentication-token`（`packages/host/authentication-token/src/index.ts`、`browser-auth.ts`）注册三类钩子：

- **入口 URL 公告**：监听 `webserver/entry-url`，通过 `BrowserAuth.authenticatedUrl(baseUrl)` 把进程级 `launchToken` 拼进 query 并推入 `entries`；`packages/bundle/web-app/src/index.ts` 负责打印 `dsh web: <url>` 并在允许时唤起默认浏览器。
- **首页换票与 Cookie 签发**：拦截 `GET /?token=...`（`authorizeIndex`），验证 `launchToken` 后签发 `HttpOnly; SameSite=Strict`（TLS 下附 `Secure`）的 `dsh-auth-*` Cookie 并 `303` 重定向到干净的 `./`，避免 token 留在地址栏与 Referer 中；同主机多端口场景下顺手使超出 `RETAINED_OTHER_COOKIES` 的旧 Cookie 过期，防止请求头撑爆 Node 16 KiB 上限。
- **独立 API 连接**：注册匿名路由 `/connect`（`CONNECT_PATH`），用同一 `launchToken` 换取 `v2` API Cookie 并 `302` 重定向到 `./api/remote.mux`，为外部 API 客户端创建独立 `PeerScope`。

## Desktop 路径：私有 IPC 密钥 + 主进程代理注入

桌面端并不走 `authenticatedUrl` / `?token=` 换 Cookie，而是把凭据完全隔离在主进程与私有 Host 之间：

1. Electron 主进程通过 `DesktopParentAuthentication.deliver()` 在私有 Node IPC 上发送 `{ type: 'desktop-auth', secret }`（`apps/desktop/src/parent-authentication.ts`），`desktop-host` 的 `receiveDesktopSecret()` 收到后挂载 `DesktopAuthentication`（`@deepseek-ai/dsh-host-authentication-desktop`）。
2. `desktop-host` 自检 `ctx.connection.authentication.authenticate({ headers: { cookie: 'dsh-desktop-session=...' } })` 获得 `owner` Peer，收集 `ctx.webServer.collectIndexInjections(admission.peer)`，向主进程发送 `{ type: 'ready', url, injections }`——其中 `url` 是不带任何 query token 的明文 `http://127.0.0.1:<port>/`（`apps/desktop-host/src/index.ts`）。
3. 渲染器加载主进程 `dsh-app://app` 提供的本地文档。主进程在 `forwardWebRequest`（HTTP 请求）与 `session.defaultSession.webRequest.onBeforeSendHeaders`（`ws://127.0.0.1/*` / `wss://127.0.0.1/*` 升级）中剥离渲染器自带 Cookie、注入 `dsh-desktop-session=<secret>`，并在响应侧剥离 `set-cookie`（`WITHHELD_RESPONSE_HEADERS`），确保密钥永不进入浏览器 Cookie 罐（`apps/desktop/src/web-document.ts`、`apps/desktop/src/main.ts`）。
4. Host 启动就绪后，主进程还会调用 `removeLegacyHostCookies(session.defaultSession.cookies, ready.url)`（`apps/desktop/src/web-document.ts`），主动清除旧版本桌面端遗留在 Electron Cookie 罐中的全部 `dsh-auth-*` Cookie（因为 Cookie 不区分端口，遗留的随机端口 Cookie 会随每次同主机请求发送）。

## 插件作者视角

- **`authenticatedUrl` 是 Web 的登录凭据。** 它带着当前进程的启动 token；写进日志、贴进 issue 或转发给别人，等于交出登录能力。
- **401 / 403 各有归属。** 未通过 `Host`/`Origin` 来源围栏返回 403；通过来源检查但未持有效凭据（例如 Web 尚未换到 `dsh-auth-` Cookie，或桌面请求绕过主进程直接打回环端口）一律被 `admit()` / `webserver/authorize` 拒为 401（`packages/client/connection/src/rpc-host.ts`）。
- **业务插件只认 `PeerScope` 与 `ctx.remoteAccess`，不绑定具体认证提供方。** Web 与桌面在 `ctx.connection.authentication` 之下各自验证凭据、之上产出统一的 `owner` `PeerScope`；插件不要手读 `dsh-auth-*` 或 `dsh-desktop-session` Cookie，也不要假设桌面存在 `?token=` URL。
