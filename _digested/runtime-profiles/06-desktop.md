# desktop — Electron 应用自有 profile

## 一句话

**为什么单独设这一形态**：Electron 桌面版跑的就是完整 Web 应用，却不能直接复用 `web` profile 或 CLI 启动路径——原因在于桌面需要把进程生命周期锁、OS 随机端口分配、主进程独占私钥认证、远程配置层与插件安装清单归由 Electron 壳独占托管，防止用户用 `dsh --profile desktop` 绕开锁文件并发写坏桌面配置。

`desktop` 是第 **6** 个 base-backed 组合（除 5 个 base-backed CLI 模板 `web` / `headless` / `sdk` / `sdk-preset` / `acp` 之外；`sdk-minimal` 与 `cua-mcp` 是 2 个不叠 `dsh-base` 的独立树），也是唯一的**应用自有 profile**：它不进 `PROFILE_TEMPLATES`、不走 `dsh` CLI、没有 `--profile desktop` 这条路。Electron 壳启动一个 Electron Node 模式的私有子进程（`apps/desktop-host/`，下称 host），先经私有 IPC 交换每次启动随机生成的 `dsh-desktop-session` 私钥，host 用 `loadProfileDirectory` 装载 `$DSH_HOME/profiles/desktop` 的 **3-bundle** 组合（`dsh-base` + `dsh-web-app` + 隐藏私有 bundle `dsh-desktop-host`），再经**共享的** `runProfile` 起完整的 web 应用（webserver 以 `--host 127.0.0.1 --port 0` 启动、端口由 OS 分配），挂载 `DesktopAuthentication` 并把普通 loopback URL 与启动注入经 Node IPC `ready` 报回壳进程（`apps/desktop-host/src/index.ts`）。壳窗口加载 `dsh-app://app/` 的打包 Web 入口，由主进程附带内存私钥把应用请求转发给这个已认证 Host。

## 归属：保留名 + 独占目录 + 3-Bundle 组合

- **profile 目录与锁**：`$DSH_HOME/profiles/desktop` 及其下的 `lock`（`apps/desktop/src/paths.ts`）。`DesktopProjectManager.withLock`（`apps/desktop/src/project-manager.ts`）持有该锁完成全部 profile 写事务，并回收陈旧进程留下的死锁文件。
- **3-Bundle 组合起点**：`DESKTOP_BUNDLES = [...WEB_PROFILE.bundles, DESKTOP_HOST_PACKAGE]` = `['@deepseek-ai/dsh-base', '@deepseek-ai/dsh-web-app', '@deepseek-ai/dsh-desktop-host']`（`apps/desktop/src/project-manager.ts`、`apps/desktop/src/core-package-set.ts`）。
  - 私有包 `@deepseek-ai/dsh-desktop-host`（`apps/desktop-host/package.json`，`private: true`）声明了 `"dsh": { "bundle": { "patch": "./cordis.patch.yml" } }`，其 [`apps/desktop-host/cordis.patch.yml`](../../apps/desktop-host/cordis.patch.yml) 向树中插入 `remote-config`（`@deepseek-ai/dsh-remote-config`，`disabled: false`）；
  - `@deepseek-ai/dsh-desktop-host` 被列入 `HIDDEN_BUNDLES`（`packages/util/official-bundles/src/plugin-manager.ts`），在 Plugins 页面隐藏，但宿主激活保持完整；
  - `createPluginProfile` 在初始化后还会检查已有 manifest，若缺失 `DESKTOP_HOST_PACKAGE` 则将其补回 `WEB_PROFILE.bundles` 之后，确保既有桌面 profile 保留该私有 bundle；用户插件由主窗口 Plugins 页经共享 Web Plugin Manager 追加进同一 manifest（`apps/desktop/README.md`）。
- **保留名拒绝**：CLI 的 boot / dump / `plugin` 入口拒绝 `desktop`（`rejectElectronProfile` 与 `manageDesktopProfile` 例外的入口证据见 [`../surfaces-entrypoints/03-desktop-electron-shell-and-private-host.md`](../surfaces-entrypoints/03-desktop-electron-shell-and-private-host.md)）；本页只记 profile 事实：`desktop` **不是** `PROFILE_TEMPLATES` 成员，`--from-default-profile desktop` 以 `unknown default profile` 被拒（`apps/cli/src/profile-boot.ts`）。

`docs/architecture.md` 的 `## Application launch` 将 shipped CLI profile 模板统一委托给 `dsh-official-bundles`，并在单独的 `## Desktop application` 节登记桌面归属，原文写明 `Desktop listens on an OS-assigned port by default; profile configuration can override it.`。

## 装载路径：`loadProfileDirectory` + 共享 `runProfile`

launcher profile 的路径是 `loadProfile` → home 发现 → `normalizeShippedProfile` → 层叠（`packages/boot/app-boot/src/profile.ts`）。desktop 走的是最后一段：

```ts
// apps/desktop-host/src/index.ts
process.env.DSH_PRIMARY_RUNTIME = process.argv[4] || join(runtimeDir, '..', 'runtime', 'primary-runtime')
const installAnchor = join(runtimeDir, 'node_modules', '@deepseek-ai', 'dsh', 'package.json')
const profile = loadProfileDirectory('dsh', projectDir, installAnchor)
reportSkippedBundles('dsh', profile)
const application = runProfile({
  environment: loadLayeredEnv('dsh'),
  profile: 'desktop',
  resolvedProfile: { profile, installAnchor },
  patchFiles: [],
  args: ['--no-open', '--host', '127.0.0.1', '--port', '0'],
  ...(pnpm === undefined ? {} : { packageManager: { ... } }),
})
```

`loadProfileDirectory(binName, dir, installAnchor)`（`packages/boot/app-boot/src/profile.ts`）接受一个**已初始化的绝对 profile 目录**：不经过 Harness home 发现、不做 shipped 归一化、不认 `PROFILE_TEMPLATES`；它只读该目录 manifest 的 `dsh.profile.bundles`，逐个把 bundle 解析成 patch 层，再读该目录自己的 `cordis.patch.yml` 作 user 层。bundle 的解析锚点是 `installAnchor` 优先、profile 目录其次（`resolveBundleDir`）：`dsh-base` / `dsh-web-app` / `dsh-desktop-host` 解析进签名 runtime 树，外部插件解析进 profile 自己 pnpm 装的 `node_modules`。

`runProfile`（`apps/cli/src/profile-boot.ts`）正是为这类应用自有 profile 留的口：desktop 传入自己的 `resolvedProfile`（`profile` 与 `installAnchor`）、`patchFiles: []`，并把打包 pnpm 与 Electron Node 模式可执行交给 `packageManager`（带 `ELECTRON_RUN_AS_NODE: '1'`），只作用于插件包操作。`composeProfile` 对应用自有 profile 不做模板初始化，只重写空根配置、直接用已装载的 profile。

desktop 与 CLI `web` 在 profile 组合侧的差异共有三处：

- **安装锚点不同**：CLI 用自身 `apps/cli` 的 `package.json`（`apps/cli/src/profile-boot.ts`），desktop 用签名 runtime 树里的 `node_modules/@deepseek-ai/dsh/package.json`（`apps/desktop-host/src/index.ts`）。同一 `loadProfileDirectory`，解析出的 bundle 位置不同。
- **第 3 个私有隐藏 bundle**：虽然 `runProfile` 传 `patchFiles: []`（不加启动期 `--patch` 文件），但 desktop profile 的 manifest 自带隐藏的 `@deepseek-ai/dsh-desktop-host` bundle，额外插入 `remote-config` 行；同时 `dsh-web-app` 中按 `profileContext?.name === 'desktop'` 条件启用的行（遥测、分析、主运行时依赖、沙箱 Browser 侧栏）也在 desktop 生效。
- **Host 启动后直挂的桌面原生能力与认证插件**：`apps/desktop-host/src/index.ts` 在 `application` 结算后直接挂载操作诊断、更新锁、退出巡检、`desktopFrameReceiver` 服务（来自 `--frame-receiver-path`）、`sharedTexture` 插件、平台会话发布器与 `DesktopAuthentication`。

## 进程模型

![桌面三进程拓扑](../two-tree-runtime/figures/desktop-shape.svg)

```text
Electron shell
  → 取进程级单实例锁（apps/desktop/src/single-instance.ts）
  → 立即加载 dsh-app://app/ 的打包 Web 入口（共享加载页，等 Host 启动注入）
  → 校验 runtime 描述符 / 准备 desktop profile（不跑 pnpm，确保 3-bundle 清单含 dsh-desktop-host）
  → spawn Electron Node 模式子进程 @deepseek-ai/dsh-desktop-host
     （--expose-internals；入参 runtimeDir, projectDir, primaryRuntime, [pnpm, nodeBin], [--frame-receiver-path <abs>]；stdio ['ignore','pipe','pipe','ipc']）
  → Host 安装 receiveDesktopSecret(process)，发送 IPC { type: 'starting', runId }
  → Shell 收到 starting 后经 DesktopParentAuthentication.deliver 发送私有 { type: 'desktop-auth', secret }
  → Host 收到私钥后设置 DSH_PRIMARY_RUNTIME，调 loadProfileDirectory + runProfile(profile 'desktop', patchFiles [], --no-open --host 127.0.0.1 --port 0)
     → installProxyFromEnvironment（共享路径，见「与出网代理」）
     → boot：dsh-base + dsh-web-app（含 cua + 5 presets + office-kit / workspace-dependencies / skill-office）+ dsh-desktop-host（remote-config）+ user patch + home patch
  → Host 挂载 installOperationDiagnostics / installDesktopUpdateTaskControl / installDesktopQuitInspection
     / desktopFrameReceiver（如有 --frame-receiver-path）/ sharedTexture / installPlatformSessionPublisher
     / DesktopAuthentication（校验 Cookie: dsh-desktop-session=<secret>）
  → Host 自检私钥、收集 admission.peer 的 index injections，发送 IPC { type: 'ready', url: 'http://127.0.0.1:<port>/', injections }
  → Shell 合成内存 cookie（readyCookie()）、调 removeLegacyHostCookies 清理历史 dsh-auth-* cookie → dsh-app://app 请求附私钥转发到 Host
```

壳侧准备不跑 pnpm：`applyRelease`（`apps/desktop/src/project-manager.ts`）只校验 `desktop-runtime.json` 描述符、迁移 profile 的 pnpm 设置、执行 `createPluginProfile`（经 `initProfile` 补齐缺失的 manifest / 空 user patch / pnpm workspace 文件并保留 `dsh-desktop-host`）并摘除旧 link 后端写下的 `.dsh-module-fallback` 投影（`removeLinkProjections`，`packages/boot/app-boot/src/profile.ts`）。

### Host 启动后直挂的桌面专属通道

除常规 Web 应用外，`apps/desktop-host/src/index.ts` 还承载以下桌面专属能力与控制 IPC：

- **启动握手与私钥认证**：`starting`（携带 `runId`）→ `desktop-auth`（32 字节 base64url 私钥）→ 挂载 `@deepseek-ai/dsh-host-authentication-desktop` → `ready`（普通 loopback URL + `injections`）；`plugin-operation` 持续向壳上报插件事务诊断记录（`installOperationDiagnostics`）。
- **GPU 共享纹理与帧接收器**：壳在启动参数传入绝对路径 `--frame-receiver-path <path>`（校验 `isAbsolute`），Host 注册 `ctx.provide('desktopFrameReceiver', { path: receiverPath })` 并挂载 `sharedTexture` 插件（`apps/desktop-host/src/shared-texture.ts`），在 macOS（`IOSurface`）与 Windows（NT handle）上通过原生 Node-API addon 向主进程传输 `frame-forwarding` 帧，IPC 仅走能力与适配器查询。
- **本地文件拖拽授权**：`file-drag-resource` 与 `file-drag-cancel` IPC（`localDragResource`，`apps/desktop-host/src/file-drag.ts`）通过已组合的 `ctx.fs` 与 `ctx.workspaceFiles` 验证 Session 作用域内的本地文件并计算 SHA-256 与大小，在不向渲染进程暴露宿主路径的前提下授权原生拖拽。
- **生命周期与更新控制**：`shutdown` / `shutdown-complete`、`fatal`、`quit-inspection`、`update-tasks`（`inspect` / `lock` / `unlock`）与 `platform-session`。断连即停：`process.once('disconnect', ...)` 与 `authentication.signal` 中止均触发幂等 `stop()`。详细入口契约单点见 [`../surfaces-entrypoints/03-desktop-electron-shell-and-private-host.md`](../surfaces-entrypoints/03-desktop-electron-shell-and-private-host.md)。

Office 组合由 `dsh-web-app` bundle 统一声明：`office-kit`、`workspace-dependencies`（仅在 `profileContext?.name === 'desktop'` 且存在非空 `DSH_PRIMARY_RUNTIME` 时启用，安装根 `$DSH_HOME/dsh-runtimes/dsh-primary-runtime`，源路径取自 host 启动前写入的 `process.env.DSH_PRIMARY_RUNTIME`）与 `skill-office`（`packages/bundle/web-app/cordis.patch.yml`）。

## 与 web profile 的关系

| 维度 | web | desktop |
|------|-----|---------|
| 是不是 launcher profile | 是（`PROFILE_TEMPLATES.web`） | 否；名字被 CLI 拒绝 |
| 谁装载 | `dsh` CLI：`loadProfile` → `runProfile` | host：`loadProfileDirectory` → 同一个 `runProfile`（`apps/cli/src/profile-boot.ts`） |
| bundle 组合 | `dsh-base` + `dsh-web-app`（2 个） | `dsh-base` + `dsh-web-app` + 隐藏 `dsh-desktop-host`（3 个，插入 `remote-config`） |
| profile 目录 | `$DSH_HOME/profiles/web` | `$DSH_HOME/profiles/desktop`（CLI 不可达，Electron 独占 + lock） |
| 端口 | `webserver` 绑 `127.0.0.1:3080`（`ctx.webStartup.port ?? 3080`） | 同一 `webserver` 行；host 以 `--host 127.0.0.1 --port 0` 启动，端口由 OS 分配后经 `ready` URL 交给壳；`webserver.config.port` patch 可覆盖 |
| 浏览器 | `web-startup` 解析 `--open`，`web-runtime` 打印 URL、可自动打开 | host 以 `--no-open` 启动；URL 走 IPC 交给壳，无浏览器启动 |
| 认证机制 | `authentication-token`（token URL 换 `dsh-auth-*` HMAC cookie） | `DesktopAuthentication`（IPC 私有 `dsh-desktop-session` 私钥 cookie，无 token 交换，启动时 `removeLegacyHostCookies` 清历史 `dsh-auth-*`） |
| 目录选择 | `directory-picker` auto 行按主机事实解析 native / browse | 同一行共享；native 面的对话框由壳的窗口 IPC 承担（`apps/desktop/src/directory-picker.ts`） |
| 运行时 patch 重载 | base bundle 的 `hmr` 行（有 `profileContext` 即挂载）监视 profile 与 home 两份 `cordis.patch.yml` 并 reconcile | 同左：desktop 也经 `runProfile`，`profileContext` 在场，同一 watcher 生效（机制见 [`../plugin-system/composition/03-user-patch-hmr.md`](../plugin-system/composition/03-user-patch-hmr.md)） |
| `agent-preset` | `agent-preset-registry`，`default: standard`（5 套预设） | 同左（同一 `dsh-web-app` bundle 层） |
| client 图 | `packages/client/` 经 `window.__DSH_BOOT__` 注入 | 同一套：静态 dist 由壳从打包资源直接发出，`/plugins/` bundle 经 `dsh-app://app` 转发到 Host |

## 发布、runtime 与开发

- **共享与隔离**：CLI 与桌面共享 `$DSH_HOME` 下的产品数据（会话、设置、凭据、工作区），但**不**共享可执行包、插件激活、lockfile 或 `node_modules`（`apps/desktop/README.md`）。壳进程另取进程级单实例锁（`apps/desktop/src/single-instance.ts`）。
- **生产 runtime**：签名应用自带一棵可搬迁树。打包期用本地签名包集（`desktop-packages.json` + `desktop-packages/*.tgz`，`apps/desktop/src/core-package-set.ts` 的 `verifyDesktopCorePackageSet`）物化出 `resources/app.asar/dsh`，再封 `desktop-runtime.json` 完整性描述符（`apps/desktop/src/runtime-tree.ts`）。启动时只校验描述符、准备 profile、摘除旧投影，**不跑 pnpm**（`apps/desktop/src/project-manager.ts`）。host 用 `installAnchor` 指向这棵树解析 `dsh-base` / `dsh-web-app` / `dsh-desktop-host`，外部插件装在 profile 自己的 `node_modules`。原生恢复可在 Host 起不来时调用 `disableAllPlugins()` 禁用第三方 bundle 并备份 profile patch（`packages/boot/app-boot/src/profile-sanitize.ts`）。
- **发布身份**：Electron 与 `@deepseek-ai/dsh`、`@deepseek-ai/dsh-desktop-host` 恒为同一精确版本，升级 dsh 就是一次桌面发布；签名更新单元 = 壳 + 匹配 dsh runtime + pnpm（`apps/desktop/README.md`）。安装/更新交接经 host 的 `update-tasks` inspect / lock / unlock：lock 拒新请求（503）、排空已准入请求后再查运行中的 agent 与 job（`apps/desktop-host/src/update-tasks.ts`）。生产 COS 发布目标是 macOS arm64 / x64 与 Windows x64；Linux x64 已有官方 `AppImage` 打包（`package:linux:x64`、`.github/workflows/linux-package.yml`），目前仅限 `test` 部署与 `nightly` 通道（`nightly-linux.yml`），生产 COS 尚未启用（`apps/desktop/packaging/README.md`）。
- **开发**：`pnpm run dev:desktop`（根 `package.json`）把 CLI 与私有 host 包连同 workspace 依赖投影进一次性 npm 工程（`apps/desktop/.desktop-build/development/project`）；未显式传 `DSH_HOME` 时**默认使用 `~/.dsh`**（若 `~/.dsh` 缺失或为空且 `apps/desktop/` 下的本地 `.desktop-dev/home` 非空，会将其迁入 `~/.dsh`；仅当两者均有数据或 `~/.dsh` 为符号链接时才保留本地目录）。Electron 浏览器用户数据位于 `apps/desktop/` 下的 `.desktop-dev/electron-user-data`，并行的隔离开发实例必须显式传 `DSH_HOME=/path/to/lab`。`pnpm run start:desktop` 跳过构建复用既有产物（`apps/desktop/README.md`、`apps/desktop/scripts/development-state.ts`）。

## 传输与认证

桌面不再走浏览器的 token URL 换 cookie，而是由 Electron 主进程通过私有 IPC 向 Host 投递单次启动私钥，Host 挂载 `@deepseek-ai/dsh-host-authentication-desktop` 校验 `dsh-desktop-session` Cookie，主进程清理遗留 `dsh-auth-*` cookie 后在 `dsh-app://app` 转发时附带内存私钥。完整传输与认证契约单点在 [`../surfaces-entrypoints/03-desktop-electron-shell-and-private-host.md`](../surfaces-entrypoints/03-desktop-electron-shell-and-private-host.md)；本页不重复。

## 与出网代理

desktop 与 CLI 同经 `runProfile`：第一个插件挂载前 `installProxyFromEnvironment`、shutdown 时还原（`apps/cli/src/profile-boot.ts`）；环境快照同样来自 `loadLayeredEnv('dsh')`，所以 `$DSH_HOME/.env` 里豁免的代理名对 desktop 与 CLI 生效路径一致。逐调用点证据见 [`capability-seams/integration/01-egress-proxy.md`](../capability-seams/integration/01-egress-proxy.md)。

## 源码入口

| 路径 | 角色 |
|------|------|
| `apps/desktop/` | Electron 壳：单实例锁、窗口、`dsh-app://` 协议、请求转发与私钥认证、profile 准备与原生恢复、更新 |
| `apps/desktop-host/` | Electron 私有的 Node 子进程入口兼隐藏 bundle：`loadProfileDirectory` + `runProfile` + `cordis.patch.yml`（`remote-config`）+ 原生通道（`private: true`，不随公开包发布） |
| `apps/desktop-host/cordis.patch.yml` | 私有 bundle patch：插入 `remote-config`（`@deepseek-ai/dsh-remote-config`） |
| `apps/desktop-host/src/index.ts` | 装载与启动序列全文：`starting` / `desktop-auth` / `ready` / `file-drag-*` / `desktopFrameReceiver` / `sharedTexture` / `DesktopAuthentication` |
| `apps/desktop-host/src/authentication.ts` | `receiveDesktopSecret`：私有 IPC 私钥接收器 |
| `apps/desktop-host/src/shared-texture.ts` | `sharedTexture` Host 半边服务与原生 hop addon 连接 |
| `apps/desktop-host/src/file-drag.ts` | `localDragResource`：Session 本地文件拖拽授权 |
| `packages/host/authentication-desktop/src/index.ts` | `DesktopAuthentication`：`dsh-desktop-session` 常量时间校验与 owner Peer |
| `apps/desktop/src/parent-authentication.ts` | `DesktopParentAuthentication`：主进程每启动随机私钥生成与投递 |
| `apps/desktop/src/host-process.ts` | 壳侧子进程生命周期：spawn、`--frame-receiver-path`、IPC 事件校验、超时升级 |
| `apps/desktop/src/paths.ts` | `$DSH_HOME/profiles/desktop` 与 lock |
| `apps/desktop/src/project-manager.ts` | `DESKTOP_BUNDLES`（3-bundle 清单）、`createPluginProfile`、原生恢复与写锁 |
| `apps/desktop/src/web-document.ts` | 打包静态资源、`removeLegacyHostCookies`、带私钥 `forwardWebRequest` |
| `packages/util/official-bundles/src/plugin-manager.ts` | `HIDDEN_BUNDLES`（隐藏 `@deepseek-ai/dsh-desktop-host`） |
| `packages/boot/app-boot/src/profile.ts` | `loadProfileDirectory`（应用自有 profile 的装载原语） |
| `apps/cli/src/profile-boot.ts` | 共享 `runProfile`：代理安装、组合、shutdown |
| `docs/architecture.md` | `## Application launch` 与 `## Desktop application` |

决策记录：[`2026-09-10-desktop-web-wrapper`](../../.agents/notes/implemented/architecture/2026-09-10-desktop-web-wrapper.md)（host 经 `runProfile` 起 web 应用）、[`2026-09-11-desktop-electron-node-runtime`](../../.agents/notes/archived/architecture/2026-09-11-desktop-electron-node-runtime.md)（Electron 即 Node 运行时，已归档）、[`2026-09-08-desktop-bundled-runtime-and-external-plugins`](../../.agents/notes/archived/architecture/2026-09-08-desktop-bundled-runtime-and-external-plugins.md)（捆绑 runtime 与外部插件分存）、[`2026-08-25-electron-desktop-packaging-and-updates`](../../.agents/notes/archived/architecture/2026-08-25-electron-desktop-packaging-and-updates.md)（发布身份、签名、更新资格）。
