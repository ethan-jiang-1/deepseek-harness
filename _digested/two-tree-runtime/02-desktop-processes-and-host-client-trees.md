# 桌面：同一个形状的第三个落脚点

> **为什么单独有这一页**：读到 Electron 桌面端时，很多人会下意识以为它像传统桌面应用那样，把前端和 Node 逻辑揉在同一个应用架构里——甚至担心会冒出「第三套独立运行时」。实际上桌面端还是 Host 树 + Client 树这套双树形状，只是把「谁拉起进程、HTML 从哪提供、凭据怎么注入、原生纹理与窗口能力如何桥接」交给 Electron 壳和本地私有 Host 子进程。本页把桌面与纯 Web 的**同与异**压在三进程表里，避免把宿主形态当成架构分叉（具体进程与打包启动入口见 [`../surfaces-entrypoints/03-desktop-electron-shell-and-private-host.md`](../surfaces-entrypoints/03-desktop-electron-shell-and-private-host.md)）。
>
> 核验入口：[`docs/architecture.md`](../../docs/architecture.md)（「Desktop application」）、[`apps/desktop/README.md`](../../apps/desktop/README.md)、[`apps/desktop-host/src/index.ts`](../../apps/desktop-host/src/index.ts)、[`apps/desktop-host/cordis.patch.yml`](../../apps/desktop-host/cordis.patch.yml)、[`apps/desktop/src/project-manager.ts`](../../apps/desktop/src/project-manager.ts)、[`apps/desktop/src/web-document.ts`](../../apps/desktop/src/web-document.ts)、[`packages/host/authentication-desktop/src/index.ts`](../../packages/host/authentication-desktop/src/index.ts)。

![桌面的三个进程与两棵树](./figures/desktop-shape.svg)

## 三个进程各管什么

| 进程 | 角色 | 事实 |
|------|------|------|
| Electron 主进程 | 应用外壳与私密转发代理 | 以 Electron Node 模式启动私有 Desktop Host，掌握窗口、自定义协议 `dsh-app://app`、打包静态前端资源与 Node IPC 端点（`DesktopHostProcess`）；生成每次启动独有的 32 字节密钥经 IPC 发给 Host，并在 `forwardWebRequest` 与 WebSocket `onBeforeSendHeaders` 里附加 `dsh-desktop-session=<secret>` Cookie，同时调用 `removeLegacyHostCookies()` 清理历史 `dsh-auth-*` Cookie（`apps/desktop/src/main.ts`、`web-document.ts`、`parent-authentication.ts`） |
| `apps/desktop-host` | Host 树所在进程 | 经 `runProfile` 启动由 **3 个 bundle** 组成的 `desktop` profile（`@deepseek-ai/dsh-base`、`@deepseek-ai/dsh-web-app` 与私有隐藏 bundle `@deepseek-ai/dsh-desktop-host`；`--host 127.0.0.1 --port 0`，端口由 OS 分配）。挂载 `@deepseek-ai/dsh-host-authentication-desktop`（`DesktopAuthentication`）、`sharedTexture`（`apps/desktop-host/src/shared-texture.ts`）以及可选的 `desktopFrameReceiver` 服务；自检准入后收集 `ctx.webServer.collectIndexInjections(admission.peer)`，经 IPC 返回明文 `http://127.0.0.1:<port>/` 与 injections（`apps/desktop-host/src/index.ts`） |
| 渲染器 | Client 树所在文档 | 从主进程的 `dsh-app://app` 加载打包后的 `@deepseek-ai/dsh-web-frontend/dist` 资源（`serveWebDocument` 注入 `__DSH_BOOT_READY__`），经 `DESKTOP_IPC.boot` 拿齐 Host injections 与 `streamBaseUrl` 后激活 Client plugins；RPC 与 `/api/remote.mux` 仍由 Web 拥有，渲染器本身不持有宿主认证 Cookie（`apps/desktop/src/main.ts`、`web-document.ts`） |

## 与 Web 的四处差别

1. **组合是 3-bundle 元组，而非 Web 的 2-bundle**：Web profile 模板为 `['@deepseek-ai/dsh-base', '@deepseek-ai/dsh-web-app']`（`PROFILE_TEMPLATES.web`），桌面在 `apps/desktop/src/project-manager.ts` 定义 `DESKTOP_BUNDLES = [...WEB_PROFILE.bundles, '@deepseek-ai/dsh-desktop-host']`。`@deepseek-ai/dsh-desktop-host` 是 `private: true` 的隐藏 bundle（`apps/desktop-host/package.json` 声明 `dsh.bundle.patch: "./cordis.patch.yml"`），其 patch 插入 `remote-config`（`@deepseek-ai/dsh-remote-config`）。
2. **认证走 `ctx.connection.authentication` 双提供方缝隙的桌面实现，而非一次性 token URL**：`ctx.connection.authentication` 是可插拔认证缝隙（`docs/capability-seams.md`），Web 侧为 `@deepseek-ai/dsh-host-authentication-token`，桌面由 `desktop-host` 额外挂载 `@deepseek-ai/dsh-host-authentication-desktop` 验证主进程通过私有 IPC 递交的 `dsh-desktop-session=<secret>`（`timingSafeEqual`）并返回 `owner` Peer。Host 返回明文 `http://127.0.0.1:<port>/`（不调用 `authenticatedUrl`），主进程在转发 HTTP 请求（`forwardWebRequest`，同时剥离响应中的 `set-cookie`）与 WebSocket 升级（`onBeforeSendHeaders`）时注入该凭据，并主动调用 `removeLegacyHostCookies()` 清除旧版遗留的 `dsh-auth-*` Cookie（详见 [`remote/connection/02`](./remote/connection/02-browser-authentication-and-host-admission.md)）。
3. **启动注入、控制消息与 GPU 帧管线走 Node IPC + 原生桥**：boot injections、readiness、fatal error、shutdown、quit/update 任务检查、本地拖拽授权、platform-session 都在父子 Node IPC 上交换；同时主进程传入 `--frame-receiver-path` 并附加 `textures.channel`（`DesktopHostChannel`），`desktop-host` 提供 `desktopFrameReceiver` 服务并挂载 `apps/desktop-host/src/shared-texture.ts` 实现 Host 侧 `ctx.sharedTexture`（能力与适配器 LUID 查询走父子 IPC，GPU 帧提交经 `loadSharedTextureHop` 原生 addon 直连主进程 ingress；渲染器侧由 `dsh-web-app` 的 `shared-texture` 行经 preload 提供客户端 `ctx.sharedTexture`）。
4. **profile 是保留的 `$DSH_HOME/profiles/desktop`**，由桌面应用 `DesktopProjectManager` 初始化；普通 CLI 拒绝 `dsh --profile desktop`（`apps/cli/src/args.ts` 的 `rejectElectronProfile`），只有 Desktop 内置 CLI 在 `manageDesktopProfile = true` 时才管理该 profile。桌面与 npm CLI 共享产品数据，但 packages、激活与 lockfile 分开（`docs/architecture.md`）。

## 插件作者视角

- **桌面专属行是合法的**：例如 `ui-sidebar-browser`、`desktop-product-telemetry`、`product-analytics` 等行在 `packages/bundle/web-app/cordis.patch.yml` 中用 `disabled: !!js "ctx.get('profileContext')?.name !== 'desktop'"` 仅在 desktop 挂载。写这类行时要在注释与文档中明确标明仅桌面生效。
- **不要在插件里假设端口、协议或 `dsh-auth-*` Cookie**：桌面默认由 OS 分配回环端口、前端运行在 `dsh-app://app` 且凭据由主进程代注，不走 `?token=` 换 Cookie。浏览器插件一律发文档相对路径请求或走 Connection / Gateway；Host 侧需要对外通告地址时读 `ctx.webServer.getOrigin()` 或 `ctx.webApp.getAdvertisedUrl()`。
- **GPU 共享纹理消费方不碰原生句柄或 Electron IPC**：需要提交或展示实时窗口帧的插件（如 `frame-forwarding` / `app-cast`）只依赖 `ctx.sharedTexture` 能力缝隙（`@deepseek-ai/dsh-shared-texture`），底层 Mach port、Win32 句柄与 Electron preload 均被隔离在桌面宿主与该缝隙之内。
- **失败呈现可能被 carrier 接管**：桌面给 `AppWebEntry.run(onFailure)` 传入回调时，boot 失败不画失败页、保留 loading 页并交由桌面原生恢复流程处理（`packages/client/web/src/boot.ts`、`packages/client/web/README.md`）；排查启动失败应查看桌面主进程日志与 `DesktopHostFatalError` 诊断。
- **插件装在哪**：桌面用自己 profile 下的本地签名核心包集合与独立安装闭包；npm CLI 管 CLI 侧，Desktop bundled CLI 以 `manageDesktopProfile` 管理 desktop profile，两边的包与激活仍分开（`docs/architecture.md`、`apps/cli/src/args.ts`）。
