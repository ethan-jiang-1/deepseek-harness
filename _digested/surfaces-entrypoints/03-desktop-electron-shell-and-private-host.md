# 桌面入口：Electron 壳 + 私有 Host

> **为什么单独有这一页**：看仓库结构时，很容易误以为桌面版不过是 CLI 顺带拉起 Electron 窗口、或者把 Web 前端单独塞进壳里重写了一套 UI。实际上，桌面版是**唯一绕开 `dsh` CLI 启动**的产品入口，内部仍然通过私有 Node 子进程复用完整 Web 应用与 `runProfile` 组合树——之所以把 `dsh --profile desktop` 封死、用 IPC 只管生命周期不管业务传输，是为了把认证、进程托管和升级打包边界彻底收口到 Electron 壳手里。本页用「三个常见误解（三个否定）」立住桌面入口的真实骨架。
>
> 核验入口：[`apps/desktop/README.md`](../../apps/desktop/README.md)、[`apps/desktop-host/src/index.ts`](../../apps/desktop-host/src/index.ts)。决策记录：[`2026-09-10-desktop-web-wrapper`](../../.agents/notes/implemented/architecture/2026-09-10-desktop-web-wrapper.md)（host 经共享 `runProfile` 起 web 应用）、[`2026-09-11-desktop-electron-node-runtime`](../../.agents/notes/archived/architecture/2026-09-11-desktop-electron-node-runtime.md)（Electron 即 Node 运行时，已归档）。

profile 归属、`loadProfileDirectory` + `runProfile` 装载方式、runtime 树与发布身份见 [`../runtime-profiles/06-desktop.md`](../runtime-profiles/06-desktop.md)；本页只写桌面作为入口的载体、认证与包装。

桌面是第 6 个产品入口，也是唯一不经 `dsh` CLI 启动的那个。它用 Electron 壳套住同一份 dsh Web UI：壳起一个 Electron Node 模式的私有 host 子进程，host 用 `@deepseek-ai/dsh-app-boot` 的 `loadProfileDirectory` 装载 `desktop` profile、经共享 `runProfile` 启动完整 web 应用（webserver 以 `--host 127.0.0.1 --port 0` 启动、端口由 OS 分配），渲染端从 `dsh-app://app/` 拿到的是同一个 Web client，页面内的应用请求由壳转发给这个已认证 Host。上游文档把它单列在 `docs/architecture.md:49-53` 的 `## Desktop application`，不在 `:41-47` 的 `## Application launch` 里；`:53` 原文「Desktop listens on an OS-assigned port by default; profile configuration can override it.」

## 三个否定

| 不是 | 证据 |
|------|------|
| 不是 `dsh --profile desktop` | `apps/cli/src/args.ts:83-87` 的 `rejectElectronProfile()` 用 `profile.toLowerCase() === 'desktop'` 拦下大小写变体，`:85` 直接 `program.error`（`profile "desktop" is managed exclusively by the Electron application`）。调用点在根命令 action（`:183`，覆盖 boot 与三类 dump）与 `plugin` 子命令（`:199`，仅当 `parseDshArgs` 未带 `manageDesktopProfile` 才拒——Desktop 自带 carrier 用它管理保留 profile 的插件，`apps/cli/src/args.ts:143-146`）。`desktop` 也不是 `PROFILE_TEMPLATES` 成员，`--from-default-profile desktop` 以「unknown default profile」被拒（`apps/cli/src/profile-boot.ts:117-122`，抛错 `:119-121`） |
| 不是 spawn `dsh --profile web` | 壳 spawn 的是私有 host 包入口 `node_modules/@deepseek-ai/dsh-desktop-host/lib/index.js`，参数依次为 runtimeDir、projectDir、primaryRuntime、pnpm 入口、node launcher 目录，另有 `--expose-internals`（开发态再加 `--inspect`）：`apps/desktop/src/host-process.ts:208-224`，`:223` 的 `stdio` 是 `['ignore', 'pipe', 'pipe', 'ipc']`——Node IPC 只承载生命周期与控制消息（ready / fatal / shutdown / quit-inspection / update-tasks / platform-session），不承载业务传输 |
| 不是把 Web app 打进壳 | [`apps/desktop/scripts/electron-builder-config.mjs`](../../apps/desktop/scripts/electron-builder-config.mjs) 的 `files`（`:142-158`）收壳自己的 `lib/*.js` / preload / `renderer/**/*` / `package.json`，**外加 `{ from: buildPaths.dsh, to: 'dsh' }` 的完整 dsh runtime 树**（含 `node_modules` 与 `dsh-web-frontend/dist`）；`extraResources`（`:160-165`）带 `runtime/`（离线 Python/pnpm 载荷）与 Windows 图标/tray 资源。壳直接从打包资源发 Web 静态文件（`apps/desktop/src/main.ts:802-806`） |

`apps/desktop` 与 `apps/desktop-host` 都是 `private: true` 且**没有** `bin`；`apps/desktop-host` 不发布 npm 产物，`files` 列 `lib/index.js` 与 `lib/cli.js`（bundled CLI 管理入口），由打包流程 pack 进签名 runtime 树——runtime 依赖树整体进 `app.asar/dsh`，前端 dist 由壳经 `dsh-app://app` 直接发出。

## 复用面

桌面换掉的是进程与传输载体，不是产品组合：

- 同一套 bundle：desktop profile 的组合与归属见 [`../runtime-profiles/06-desktop.md`](../runtime-profiles/06-desktop.md)；用户插件经共享 Web Plugin Manager 或 bundled CLI `dsh plugin --profile desktop` 追加（`apps/desktop/README.md:175`、`:138`）。
- 同一份前端产物：壳把 `resources.dsh/node_modules/@deepseek-ai/dsh-web-frontend/dist` 的静态文件挂在 `dsh-app://app` 下发出，并给 index 注入 `__DSH_BOOT_READY__` 等待 Host 的启动注入（`apps/desktop/src/main.ts:802-806`；`apps/desktop/src/web-document.ts:18-36`）。
- 同一套 HTTP 处理：`connection.createSharedFetchHandler('/api')`（`packages/client/connection/src/index.ts`），经 webserver 的 `/api` 路由服务。
- 同一套 client 模块分发：`/plugins/` 前缀由 host 的 modules 行经 webserver 发出，壳转发并改 `no-store`（`apps/desktop/src/web-document.ts:85,97-113`）。

与 web 的可见差异只在壳侧适配与条件启用的行：

- 目录选择共用 `directory-picker` auto 行，native 面的对话框由壳的窗口 IPC 承担（`apps/desktop/src/directory-picker.ts:10-30`）。
- 仅在 desktop 启用的四条行：[`packages/bundle/web-app/cordis.patch.yml`](../../packages/bundle/web-app/cordis.patch.yml) 中共有四条在非 desktop 时禁用的行——`desktop-product-telemetry`（`:39`）、`product-analytics`（`:51`）、按需依赖行 `workspace-dependencies`（`:303`，额外要求 `DSH_PRIMARY_RUNTIME` 非空）与沙箱 HTTP(S) Browser 侧栏 `ui-sidebar-browser`（`:321`）；另 `skill-office`（`:308-311`）的 `pythonEnvironment` 在 desktop + `DSH_PRIMARY_RUNTIME` 时切为 `'workspace-dependencies'`。没有应用私有的 patch 覆盖层——host 经共享 `runProfile` 起完整 web 应用（[`../runtime-profiles/06-desktop.md`](../runtime-profiles/06-desktop.md)）。

## 传输：`dsh-app://` + 认证 HTTP 转发

```
渲染进程 ──dsh-app://app/──→ Electron 主进程 protocol.handle
   静态 dist → 打包资源直读（index 等待 Host 启动注入）
   其余请求 → forwardWebRequest(认证 cookie) → http://127.0.0.1:<OS 分配端口>（host 子进程）
   WebSocket ws://127.0.0.1/* → onBeforeSendHeaders 只对主窗口附 cookie 与 origin 改写
生命周期/控制 ↔ Node IPC（ready / fatal / shutdown / quit-inspection / update-tasks / platform-session）
```

`dsh-app` 在 `apps/desktop/src/main.ts:189-199` 注册为 privileged scheme（常量在 `apps/desktop/src/ipc.ts:114`），带 `standard` / `secure` / `supportFetchAPI` / `corsEnabled` / `stream` / `codeCache`。`protocol.handle`（`apps/desktop/src/main.ts:797-813`）分两类：`dsh-app://shell` 的更新对话框与强制更新页是壳自有文档，从应用包的 `renderer/` 目录直读、不经过 Host（`apps/desktop/src/update-dialog.ts:43`、`apps/desktop/src/mandatory-update-window.ts:47`）；`dsh-app://app` 的静态资源直读打包 dist，其余请求转发到认证 Host。

认证就是 web 的 process-token + HMAC cookie：host 把 `ctx.connection.authenticatedUrl('http://127.0.0.1:<port>')` 报回壳（`apps/desktop-host/src/index.ts:135-136`），壳对它发一次 `GET` 完成 token 换 cookie（`apps/desktop/src/web-document.ts:43-50`），此后所有转发请求只附壳自己持有的 cookie；`set-cookie` 与连接级响应头不透传给页面（`apps/desktop/src/web-document.ts:78-82,110`）。秘钥持久化在凭据库的 `client-connection/browser-session` 记录（`packages/host/authentication-token/src/browser-auth.ts:14`），cookie 载荷绑定 authority、默认 30 天（`cookieMaxAgeDays`，`packages/client/connection/src/index.ts:115`、`:130`）、属性串 `HttpOnly; SameSite=Strict` 在 `packages/host/authentication-token/src/browser-auth.ts:138`，签发在 `:283`、`:343`。`/api` 准入先过 401/403（`packages/client/connection/src/index.ts`）。

渲染端经 `dsh-app://app` 走认证 HTTP/SSE/WebSocket，Gateway 走标准 `/api` 路径；Node IPC 只承载生命周期与控制（fatal 诊断截到 64×1024 字符，`apps/desktop-host/src/index.ts`；壳侧关闭升级是 10 s SIGTERM、再 5 s SIGKILL，`apps/desktop/src/host-process.ts`）。普通退出入口还先经 `quit-inspection` 问 Host 会不会打断工作（active tasks + 已排期提醒），会打断才弹退出确认（Host 侧 `apps/desktop-host/src/quit-inspection.ts`，壳侧确认框 `apps/desktop/src/quit-confirmation.ts`；请求侧 `apps/desktop/src/host-process.ts:289-293`）；macOS 关窗即隐藏、Windows 首次隐藏前需确认（`apps/desktop/README.md:74`、`:78`）。

## profile 与发布

profile 目录与锁、runtime 树、发布身份与开发命令见 [`../runtime-profiles/06-desktop.md`](../runtime-profiles/06-desktop.md)；本页只保留入口侧的载体、认证、窗口与更新呈现。

## 阅读顺序

1. [`apps/desktop/README.md`](../../apps/desktop/README.md)：Key technical decisions 表回答「为什么这么设计」，Installation ownership 与 Runtime and plugin activation 回答「profile 归谁、怎么装」。
2. `apps/desktop/src/host-process.ts`：壳怎么起子进程、怎么校验 IPC 事件、怎么升级关闭。
3. `apps/desktop-host/src/index.ts`：host 怎么装载 profile、怎么调 `runProfile`、怎么报 ready 与处理控制消息。
4. `apps/desktop/src/web-document.ts` + `apps/desktop/src/main.ts`：`dsh-app://` 协议、token 换 cookie、请求转发。
5. `.agents/notes/implemented/architecture/2026-09-10-desktop-web-wrapper.md`：共享 Web 应用决策；`.agents/notes/archived/architecture/2026-09-11-desktop-electron-node-runtime.md`：Electron 即 Node 运行时（已归档，只作历史）。
