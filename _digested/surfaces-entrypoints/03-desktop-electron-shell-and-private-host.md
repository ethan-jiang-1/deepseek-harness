# 桌面入口：Electron 壳 + 私有 Host

> **为什么单独有这一页**：看仓库结构时，很容易误以为桌面版不过是 CLI 顺带拉起 Electron 窗口、或者把 Web 前端单独塞进壳里重写了一套 UI。实际上，桌面版是**唯一绕开 `dsh` CLI 启动**的产品入口，内部仍然通过私有 Node 子进程复用完整 Web 应用与 `runProfile` 组合树——之所以把 `dsh --profile desktop` 封死、用 IPC 只管生命周期/私钥握手与桌面原生控制而不管业务传输，是为了把认证、进程托管和升级打包边界彻底收口到 Electron 壳手里。本页用「三个常见误解（三个否定）」立住桌面入口的真实骨架。
>
> 核验入口：[`apps/desktop/README.md`](../../apps/desktop/README.md)、[`apps/desktop-host/src/index.ts`](../../apps/desktop-host/src/index.ts)、[`packages/host/authentication-desktop/src/index.ts`](../../packages/host/authentication-desktop/src/index.ts)。决策记录：[`2026-09-10-desktop-web-wrapper`](../../.agents/notes/implemented/architecture/2026-09-10-desktop-web-wrapper.md)（host 经共享 `runProfile` 起 web 应用）、[`2026-09-11-desktop-electron-node-runtime`](../../.agents/notes/archived/architecture/2026-09-11-desktop-electron-node-runtime.md)（Electron 即 Node 运行时，已归档）。

profile 归属、3-bundle 组合、`loadProfileDirectory` + `runProfile` 装载方式、runtime 树与发布身份见 [`../runtime-profiles/06-desktop.md`](../runtime-profiles/06-desktop.md)；本页只写桌面作为入口的载体、认证与包装。

桌面是唯一不经 `dsh` CLI 启动的产品入口。它用 Electron 壳套住同一份 dsh Web UI：壳起一个 Electron Node 模式的私有 host 子进程，先通过私有 IPC 交接本次启动随机生成的 `dsh-desktop-session` 私钥；host 用 `@deepseek-ai/dsh-app-boot` 的 `loadProfileDirectory` 装载 `desktop` profile 的 **3-bundle** 组合（`dsh-base` + `dsh-web-app` + 隐藏私有 bundle `dsh-desktop-host`）、经共享 `runProfile` 启动完整 web 应用（webserver 以 `--host 127.0.0.1 --port 0` 启动、端口由 OS 分配）并挂载 `DesktopAuthentication`；渲染端从 `dsh-app://app/` 拿到的是同一个 Web client，页面内的应用请求由壳主进程附带内存私钥转发给这个已认证 Host。上游文档把它单列在 `docs/architecture.md` 的 `## Desktop application`，不在 `## Application launch` 里，并明写 `Desktop listens on an OS-assigned port by default; profile configuration can override it.`。

## 三个否定

| 不是 | 证据 |
|------|------|
| 不是 `dsh --profile desktop` | `apps/cli/src/args.ts` 的 `rejectElectronProfile()` 用 `profile.toLowerCase() === 'desktop'` 拦下大小写变体，直接 `program.error`（`profile "desktop" is managed exclusively by the Electron application`）。调用点在根命令 action（覆盖 boot 与三类 dump）与 `plugin` 子命令（仅当 `parseDshArgs` 未带 `manageDesktopProfile` 才拒——Desktop 自带 carrier 用它管理保留 profile 的插件）。`desktop` 也不是 `PROFILE_TEMPLATES` 成员，`--from-default-profile desktop` 以 `unknown default profile` 被拒（`apps/cli/src/profile-boot.ts`） |
| 不是 spawn `dsh --profile web` | 壳的 `DesktopHostProcess.start()`（`apps/desktop/src/host-process.ts`）spawn 的是私有 host 包入口 `node_modules/@deepseek-ai/dsh-desktop-host/lib/index.js`，参数依次为 `runtimeDir`、`projectDir`、`primaryRuntime`、可选 `[pnpm, nodeBin]`、可选 `['--frame-receiver-path', frameReceiverPath]`，另有 `--expose-internals`（开发态再加 `--inspect=127.0.0.1:<port>`）；`stdio` 是 `['ignore', 'pipe', 'pipe', 'ipc']`——Node IPC 只承载生命周期、私钥握手与控制消息（`starting` / `desktop-auth` / `ready` / `fatal` / `shutdown` / `shutdown-complete` / `quit-inspection` / `update-tasks` / `platform-session` / `plugin-operation` / `file-drag-resource` / `file-drag-cancel` 及 `DesktopHostChannel` 共享纹理控制查询），不承载业务 RPC 传输 |
| 不是把 Web app 另写一套塞进壳 | [`apps/desktop/scripts/electron-builder-config.mjs`](../../apps/desktop/scripts/electron-builder-config.mjs) 的 `files` 收壳自己的 `lib/main.js` / `lib/operation-report-worker.js` / preloads / 原生共享纹理 addon / `renderer/**/*` / `package.json`，**外加 `{ from: buildPaths.dsh, to: 'dsh' }` 的完整 dsh runtime 树**（含 `dsh/node_modules` 与 `dsh-web-frontend/dist`）；`extraResources` 带 `runtime/`（离线 Python/pnpm 载荷）与 Windows 图标/tray 资源。壳直接从打包资源发 Web 静态文件（`apps/desktop/src/main.ts` 调 `serveWebDocument`） |

`apps/desktop` 与 `apps/desktop-host` 都是 `private: true` 且**没有** `bin`；`apps/desktop-host` 不发布公开 npm 产物，`files` 列 `lib/index.js`、`lib/cli.js`（bundled CLI 管理入口）与 `cordis.patch.yml`（私有隐藏 bundle patch），由打包流程 pack 进签名 runtime 树——runtime 依赖树整体进 `app.asar/dsh`，前端 dist 由壳经 `dsh-app://app` 直接发出。

## 复用面与桌面扩展点

桌面换掉的是进程与传输载体，并在组合中以隐藏 bundle 挂入桌面远程配置：

- **3-bundle 组合**：`DESKTOP_BUNDLES = ['@deepseek-ai/dsh-base', '@deepseek-ai/dsh-web-app', '@deepseek-ai/dsh-desktop-host']`（`apps/desktop/src/project-manager.ts`）。前两个 bundle 与 `web` 完全同源，第 3 个私有隐藏 bundle `@deepseek-ai/dsh-desktop-host`（列入 `HIDDEN_BUNDLES`，`packages/util/official-bundles/src/plugin-manager.ts`）通过 [`apps/desktop-host/cordis.patch.yml`](../../apps/desktop-host/cordis.patch.yml) 插入 `remote-config`（`@deepseek-ai/dsh-remote-config`，`disabled: false`）；用户插件经共享 Web Plugin Manager 或 bundled CLI `dsh plugin --profile desktop` 追加（`apps/desktop/README.md`）。
- **同一份前端产物**：壳把 `resources.dsh/node_modules/@deepseek-ai/dsh-web-frontend/dist` 的静态文件挂在 `dsh-app://app` 下发出，由 `serveWebDocument`（`apps/desktop/src/web-document.ts`）给 `index.html` 注入 `globalThis.__DSH_BOOT_READY__ = Promise.withResolvers()` 等待 Host 的启动注入。
- **同一套 HTTP 处理**：`connection.createSharedFetchHandler('/api')`（`packages/client/connection/src/index.ts`），经 webserver 的 `/api` 路由服务。
- **同一套 client 模块分发**：`/plugins/` 前缀由 host 的 `modules` 行经 webserver 发出，壳的 `forwardWebRequest`（`apps/desktop/src/web-document.ts`）转发并将 `cache-control` 改为 `no-store`（避免每次启动新 revision 堆积 Chromium 磁盘缓存）。

与 `web` 的可见差异落在壳侧适配、`dsh-desktop-host` 隐藏 bundle 与条件启用的行：

- 目录选择共用 `directory-picker` auto 行，native 面的对话框由壳的窗口 IPC 承担（`apps/desktop/src/directory-picker.ts`）。
- [`packages/bundle/web-app/cordis.patch.yml`](../../packages/bundle/web-app/cordis.patch.yml) 中共有四条在非 desktop 时禁用的行——`desktop-product-telemetry`、`product-analytics`、按需依赖行 `workspace-dependencies`（额外要求 `DSH_PRIMARY_RUNTIME` 非空）与沙箱 HTTP(S) Browser 侧栏 `ui-sidebar-browser`；另 `skill-office` 的 `pythonEnvironment` 在 desktop 且 `DSH_PRIMARY_RUNTIME` 非空时切为 `'workspace-dependencies'`。
- Host 进程启动后直挂 `desktopFrameReceiver`（来自 `--frame-receiver-path`）、`sharedTexture`（GPU 共享纹理原生通道，供 `frame-forwarding` 使用）与 `file-drag-resource` / `file-drag-cancel` 拖拽授权（`apps/desktop-host/src/index.ts`）。

## 传输：`dsh-app://` + 私钥认证 HTTP 转发

```text
启动握手（私有 Node IPC）
  Host ──{ type: 'starting', runId }──→ Electron 主进程
  Host ←─{ type: 'desktop-auth', secret }── Electron 主进程（DesktopParentAuthentication 生成 32B base64url）
  Host 挂载 DesktopAuthentication（校验 Cookie: dsh-desktop-session=<secret>）并自检 owner Peer
  Host ──{ type: 'ready', url: 'http://127.0.0.1:<OS 分配端口>/', injections }──→ Electron 主进程
  Electron 主进程：readyCookie() 合成内存 Cookie + removeLegacyHostCookies 清理遗留 dsh-auth-*

业务流量
  渲染进程 ──dsh-app://app/──→ Electron 主进程 protocol.handle
     静态 dist → serveWebDocument 打包资源直读（index 等待 Host 启动注入）
     其余请求 → forwardWebRequest(host, 'dsh-desktop-session=<secret>') → http://127.0.0.1:<OS 分配端口>
     WebSocket ws://127.0.0.1/* → onBeforeSendHeaders 仅对主窗口校验 origin 并附私钥 Cookie
  生命周期/控制 ↔ Node IPC（starting / desktop-auth / ready / fatal / shutdown / shutdown-complete / quit-inspection / update-tasks / platform-session / plugin-operation / file-drag-*）
```

`dsh-app` 在 `apps/desktop/src/main.ts` 注册为 privileged scheme（常量 `SCHEME = 'dsh-app'` 在 `apps/desktop/src/ipc.ts`），带 `standard` / `secure` / `supportFetchAPI` / `corsEnabled` / `stream` / `codeCache`。`protocol.handle` 分两类：`dsh-app://shell` 的更新对话框与强制更新页是壳自有文档，从应用包的 `renderer/` 目录直读、不经过 Host（`apps/desktop/src/update-dialog.ts`、`apps/desktop/src/mandatory-update-window.ts`）；`dsh-app://app` 的静态资源直读打包 dist，其余请求经 `forwardWebRequest` 转发到认证 Host。

**私钥认证（不再走浏览器的 token URL 换 cookie）**：

1. Electron 主进程的 `DesktopParentAuthentication`（`apps/desktop/src/parent-authentication.ts`）为每个 Host 子进程在内存中随机生成 32 字节 `base64url` 私钥（43 字符），在收到 Host 的 `starting` 事件后经私有 IPC 发送 `{ type: 'desktop-auth', secret }`；
2. Host 的 `receiveDesktopSecret`（`apps/desktop-host/src/authentication.ts`）在发送 `starting` 前就已挂好监听，校验格式且只接受一次投递（重复或畸形投递直接报错；等待期间收到 `shutdown` 则回 `shutdown-complete` 并以 0 退出）；
3. `runProfile` 启动后，Host 挂载 `@deepseek-ai/dsh-host-authentication-desktop`（`packages/host/authentication-desktop/src/index.ts`），创建一个 `principal: { kind: 'owner' }` 的专属 `Peer`，向 `ctx.connection.authentication` 注册校验器，用 `timingSafeEqual` 校验请求头中的 `dsh-desktop-session=<secret>`；
4. Host 以该私钥自检拿到 `admission.peer` 并收集 `ctx.webServer.collectIndexInjections(admission.peer)`，向壳发出 `{ type: 'ready', url, injections }`（`url` 是普通 loopback 地址 `http://127.0.0.1:<port>/`，不含任何 token）；
5. 壳主进程通过 `readyCookie()` 在本地拼出 `dsh-desktop-session=<secret>`（绝不写入 Chromium cookie jar，渲染进程永不可见），同时对 `session.defaultSession.cookies` 调用 `removeLegacyHostCookies`（`apps/desktop/src/web-document.ts`）清除旧版本留在 `127.0.0.1` 的 `dsh-auth-*` cookie（cookie 忽略端口，否则旧 cookie 会随每次请求外发）；此后 `forwardWebRequest` 先校验 `origin` 仅允许 `dsh-app://app`、剥离入站 `host`/`origin`/`cookie`/`sec-fetch-site` 后附带主进程持有的 `dsh-desktop-session` cookie，并在响应中剥离 `WITHHELD_RESPONSE_HEADERS`（含 `set-cookie` 与所有 hop-by-hop 连接头）。

渲染端经 `dsh-app://app` 走认证 HTTP / SSE / WebSocket，Gateway 走标准 `/api` 路径；Node IPC 只承载生命周期、认证握手与桌面控制（stderr 诊断缓冲上限 `MAX_HOST_DIAGNOSTIC_CHARS = 64 * 1024`，`apps/desktop/src/host-process.ts`；壳侧 `stop()` 关闭升级是先发 `shutdown` 等 10 s、超时 `SIGTERM` 等 5 s、再 `SIGKILL` 等 5 s）。普通退出入口先经 `quit-inspection`（超时 `QUIT_INSPECTION_DEADLINE_MS = 2_000` ms）问 Host 会不会打断工作（`activeTasks` + `scheduledTasks`），会打断或超时未知才弹退出确认（Host 侧 `apps/desktop-host/src/quit-inspection.ts`，壳侧 `apps/desktop/src/quit-confirmation.ts`）；macOS 关窗即隐藏、Windows 首次隐藏前需确认（`apps/desktop/README.md`）。

## profile 与发布

profile 目录与锁、runtime 树、发布身份与开发命令见 [`../runtime-profiles/06-desktop.md`](../runtime-profiles/06-desktop.md)；本页只保留入口侧的载体、认证、窗口与更新呈现。

## 阅读顺序

1. [`apps/desktop/README.md`](../../apps/desktop/README.md)：Key technical decisions 表回答「为什么这么设计」，Installation ownership 与 Runtime and plugin activation 回答「profile 归谁、怎么装」。
2. `apps/desktop/src/host-process.ts` + `apps/desktop/src/parent-authentication.ts`：壳怎么起子进程、怎么投递私钥、怎么校验 IPC 事件与升级关闭。
3. `apps/desktop-host/src/index.ts` + `apps/desktop-host/src/authentication.ts` + `packages/host/authentication-desktop/src/index.ts`：host 怎么收私钥、装载 3-bundle profile、调 `runProfile`、挂载 `DesktopAuthentication` 与报 `ready`。
4. `apps/desktop/src/web-document.ts` + `apps/desktop/src/main.ts`：`dsh-app://` 协议、`removeLegacyHostCookies`、私钥请求转发。
5. `.agents/notes/implemented/architecture/2026-09-10-desktop-web-wrapper.md`：共享 Web 应用决策；`.agents/notes/archived/architecture/2026-09-11-desktop-electron-node-runtime.md`：Electron 即 Node 运行时（已归档，只作历史）。
