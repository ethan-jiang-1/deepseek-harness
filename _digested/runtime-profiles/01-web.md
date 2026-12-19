# web — 浏览器 GUI

## 一句话

`dsh --profile web` 启动一个常驻 HTTP 服务，提供完整的浏览器 IDE（会话、聊天、文件、设置、工具栏、插件管理、原生 Computer Use 与 DeepSeek 聊天导入）。是 DSH 产品中最完整的宿主形态。

**为什么单独设这一形态**：与只跑单次任务的 `headless` 或纯 stdio 协议入口不同，`web` 在 `dsh-base` 之上整层叠出 `dsh-web-app`（UI 控制器、浏览器前端、设置卡片、插件管理器、原生 Computer Use 与预设开关），让同一套 agent runtime 既服务人类交互界面，又把 agent 工具的选择权从固定启动配置下放到每个会话的 `preset` 里——想改界面、设置表单或浏览器行为时，对照本页的叠层差异能第一时间定位它多装了什么、又关掉了 base 的哪些默认行。

## 怎么跑

```sh
dsh --profile web
dsh --profile web --port 8080          # 换端口
dsh --profile web --no-open            # 不自动打开浏览器
dsh --profile web --patch my.yml       # 叠加 patch
```

源码启动：`pnpm dsh --profile web`。发行 bin：`dsh web` 是 `--profile web` 的等价形式（`apps/cli/src/args.ts` 的 `HELP_EXAMPLES` 与 `parseDshArgs`）——解析器把首个非 flag、非 `plugin` 的 positional 直通为 `['--profile', ...argv]`，launcher 父选项与 app 参数按 Commander 常规规则归位。

## Bundle 组合

`PROFILE_TEMPLATES.web` = `['@deepseek-ai/dsh-base', '@deepseek-ai/dsh-web-app']`

| 层 | 从哪里来 | 作用 |
|----|---------|------|
| `dsh-base` | `packages/bundle/base/` | base-backed profile 共享的核心插件（LLM、session、tools、agent-loop、sandbox、subagent、goal、web 搜索等） |
| `dsh-web-app` | `packages/bundle/web-app/` | Web 特有层：`package.json` 的 `dsh.bundle.patch` 按顺序串联 `./cordis.patch.yml`、`./cua.patch.yml` 与 5 份 `./presets/*.patch.yml`（`standard`、`chat`、`ptc`、`minimal`、`cordis`） |

### `dsh-web-app` 的 override 行

| id | 做了什么 |
|----|---------|
| `system-prompt` | 设 persona prefix：`personaPrefix`（`You are a coding agent powered by the {{model}} model.`）。shipped 组合不设 `personaSuffix`；执行目录由 `ctx.workingDirectory` 与 `working-directory-context` 供给 |
| `session-query-sqlite` | 设 `:memory:` + `openAt: never`（按需才开 SQLite） |
| `typert-loader` | 配置 `packages: ['@deepseek-ai/dsh-file-reference']` |
| 22 条 agent-plane 行（`tool-plugin-manager`、`tool-bash`、`tool-pwsh`、`tool-jobs`、`tool-fs`、`tool-fs-search`、`skill-filesystem`、`tool-skill`、`command-goal`、`tool-goal`、`plan-mode`、`compaction-basic`、`command-compact`、`tool-result-pruner`、`tool-subagent-control`、`tool-subagent`、`tool-subagent-fork`、`workflow-ptc`、`tool-workflow`、`agent-instructions`、`tool-todo`、`tool-web`） | **disable** 由会话级 preset 接管的 model-facing 工具与提示行，避免在 Host 与 Preset 双重注册（对应服务/注册表本身仍留在 Host 平面）。`tool-web` 整行在 Host 平面 disable 后，由 `standard` / `chat` / `ptc` / `cordis` 四套预设各自挂载 `fetch: true, searchTimeoutMs: 60000`；**`minimal` 预设不挂载 `tool-web`** |
| `agent-preset-registry` | `disabled: false`，`config.default: standard` |

`tool-str-replace-editor` 不在 `web-app` 的 disable 名单中（它与 `base` 均不挂载该插件）。

`hmr` 不在上表：`web-app` 自身没有 `hmr` 行，其启用条件继承自 `dsh-base`（`disabled: !!js "!ctx.get('profileContext')"`，`packages/bundle/base/cordis.patch.yml`）；Web 的 client 侧热重载另由 `client-hmr` 行负责（`packages/bundle/web-app/cordis.patch.yml`）。

### 内建 Computer Use（`cua.patch.yml`）

`packages/bundle/web-app/cua.patch.yml` 在 `cordis.patch.yml` 之后直接挂载原生 Computer Use，无需用户额外安装可选 bundle：

- `ui-cua`（`@deepseek-ai/dsh-cua`）：在 macOS 与 Windows 上挂载（非 `darwin` / `win32` 整行 disabled）；其 `enabled` 配置项默认即为 `true`（`packages/computer-use/cua/src/index.ts`），可在 Plugins → Built-in plugin settings 或 profile patch 设为 `false` 关闭（见升级指南 [`cua-default-enabled`](../../docs/upgrade-guide/v0.3.0-rc.2/cua-default-enabled/guide.md)）。
- `cua-runtime`（`@deepseek-ai/dsh-cua/runtime-group`，`group: true`）：随 `cuaEnabled` 服务联动调谐的一组子行，包括：
  - `cua-provider-registry`（`@deepseek-ai/dsh-computer-use`）；
  - `cua-macos`（`@deepseek-ai/dsh-cua-macos`）与 `cua-windows`（`@deepseek-ai/dsh-cua-windows`）：按平台互斥挂载，均设 `agentPreset: ptc`（向 `ptc` 预设暴露原生 `cua`，向其他可用预设暴露 `cua_run_code`）；且 `offerSkill` 默认为 `true`（`CuaConfigFields`，`packages/computer-use/cua/src/config.ts`），存在 skill 注册表时自动提供内建 `computer-use` skill（见升级指南 [`computer-use-skill`](../../docs/upgrade-guide/v0.3.0-rc.2/computer-use-skill/guide.md)）；
  - `frame-forwarding`（`@deepseek-ai/dsh-frame-forwarding`）、`app-cast`（`@deepseek-ai/dsh-app-cast`）与 `cua-animations`（`@deepseek-ai/dsh-cua-animations`）：窗口预览帧转发、应用投屏与 CUA 动画。

### `dsh-web-app` 的 insert 行

权威目录是 [`packages/bundle/web-app/cordis.patch.yml`](../../packages/bundle/web-app/cordis.patch.yml) 本身（按行 id 检索；`ptc-runtime` 仍是 base 层行）。这里只给四层概念与带行为语义的关键行，不逐行抄清单：

**Layer 1 — 基础设施（host 服务与 Remote 控制器）**

- `desktop-product-telemetry` / `product-analytics`：desktop 专属，非 desktop profile 整行 disabled
- `subagent-model-selection-settings`：Host 持有的子代理默认子路由与路由授权配置，独立于所选预设
- `message-feedback` / `session-log-download`：消息反馈（`maxNoteBytes: 8192`）与 `/export` 导出命令及下载对话框
- `open-in-app` + `ui-open-in-app` + `ui-file-actions` + `ui-context-menu`：宿主侧 Session 菜单应用解析、文件右键/操作与浏览器半边
- `shared-texture`（`@deepseek-ai/dsh-shared-texture`）：渲染进程共享纹理桥（仅在 Desktop preload 暴露纹理时提供 `ctx.sharedTexture`）
- `session-controller` / `job-controller` / `terminal-controller` / `workspace-controller`：session、job、terminal、workspace 的 Remote 控制面（roster 搭 session 控制流）
- `workspace-files`：会话工作区内的有界读取、目录列举与 agent 写入变更流
- `schedule`：Schedule 服务主机行，随出厂组合直接挂载
- `ui-settings-account` / `ui-account-notifications` / `settings-controller`：Typert Remote 上的账户配置读写、账户通知栏与设置控制器，settings-domain provider 缺席时报可操作错误
- `mcp-manager` + `mcp-account`：共享 MCP server 舰队管理（`inject: [credentials]`）与 Plugins 页 MCP connector OAuth 账户段
- `cordis-host-runner`：Host inspect 注册表与进程全局 Host inspect providers，供各 preset 的 `tool-cordis` 行读取

**Layer 2 — 传输层**

- `web-startup`：解析命令行 flag 的普通 provider，`webserver` / `web-runtime` / `connection` 注入其 `webStartup` 服务
- `webserver`：HTTP 服务，host/port/tls 取自 `webStartup` provider、回退 `127.0.0.1:3080`，gzip，拒绝通配绑定
- `web-runtime`：前端 dist 分发、URL 打印，并提供 `ctx.webApp` 的 `getAdvertisedUrl()`
- `harness-dev-context`：给检视/扩展本 GUI 的 agent 提供无值 prompt section 与可选 runtime context
- `client-hmr`：client 插件热重载链，常挂、空闲直至重建 watcher 重写 client bundles
- `file-upload`：Raw Blob / ReadableStream 上传，独立于 Connection 的 RPC 与 generation 服务

**Layer 3 — Browser 插件罗盘**（`modules` 起、`ui-*` 为主；另有少量 host/双端行）

- `modules`：node 半边扫本树组装 `window.__DSH_BOOT__` 并 serve `/plugins/<id>/client.js`，同时是 host 行
- `connection` + `authentication-token`：web 传输两端（node 半边把 gateway 挂到 webserver 的 `/api` 下，浏览器半边是 fetch/SSE client）与 token/HMAC cookie 认证
- `resources`：协议 provider 汇成 `useResource` 的统一资源模型
- `ui-sidebar-right` + `ui-sidebar-documentpreview`：右栏停靠面与文档页（有界读 + Markdown/代码/HTML/PDF/Office 渲染）；`office-kit`、`workspace-dependencies`（仅 desktop 且存在非空 `DSH_PRIMARY_RUNTIME` 时启用）、`skill-office` 与 `workspace-changes` 位于罗盘 insert 块中
- `ui-sidebar-browser`：Web profile 需 opt in、Desktop 保留沙箱 HTTP(S) Browser 标签页，非 desktop 整行 disabled
- `ui-sidebar-files` / `ui-sidebar-terminal`：右栏工作区文件树页与终端页
- `ui-plugin-manager` + `ui-connector-account`：sidebar Plugins 页（经 `pluginManager` Remote 安装/启用/禁用/移除 profile bundles，同时承载官方插件的内置设置页，无 profile 宿主时自报不可用）与连接器账户段
- `ui-deliverables` + `deliverable-file-references` + `workspace-changes`：turn 尾部的 changed-files 卡与交付卡、工作区文件引用及按 git working-tree 快照记录每 turn 变更
- `action-cards` + `creation-recommendations` + `plugin-recommendations`（及各自 `client-ui-*` 行）：回答尾部的个性化页面与官方插件推荐卡片
- `ui-file-drag` / `message-quotes` / `ui-agent-team` / `ui-secret-mask` / `ui-schedule`：文件拖拽资源桥、消息引用、Agent Team 面板、已发送用户文本凭据掩码与 Schedule 任务页
- **`deepseek-chat-import`**（`@deepseek-ai/dsh-deepseek-chat-import`）：内建 DeepSeek 聊天记录导入（不再作为可选 bundle），挂出 owner-only 上传路由与 Settings → General 的导入入口，暂存目录设 `stagingDirectory: !!js dshHomePath('cache', 'deepseek-chat-import')`（见升级指南 [`deepseek-chat-import-bundle-retired`](../../docs/upgrade-guide/v0.2.3-alpha.4/deepseek-chat-import-bundle-retired/guide.md)）
- `ui-settings-shell` / `ui-settings-agent-loop` / `ui-settings-subagent` / `ui-settings-web-search`：官方配置页 companion 行，按 host-plane namespace 各注册一页进 Plugins 页
- `entry-customization`：左栏 / Conversation View / 右栏 guide 三处 More 菜单的 browse 与 Creator 草稿入口

**Layer 4 — Agent Presets**（`presets/*.patch.yml`，默认 `standard`）

`agent-preset-registry` 行（`default: standard`）托管 5 套随 bundle 携带的预设（preset 机制归 [`../plugin-system/composition/`](../plugin-system/composition/00-map.md)）：

| preset id | 顺序 | 工具面与上下文特征 |
|-----------|------|------------------|
| `standard`（默认） | 1 | 完整编码工具集（bash/pwsh、fs/fs-search、jobs、schedule、skill、goal、plan-mode、compaction、subagent/workflow、ask-user、todo、`tool-web` `fetch: true`、`tool-cordis`、present、document、plugin-manager） |
| **`chat`** | 2 | **收窄对话模式**（`presets/chat.patch.yml`）：`persona` 设 `complete: true, includeRuntimeContext: false`，挂 `optional-working-directory-context`（`required: false`，省略常规当前目录行）与 `latest-reminder`；通过 `tool-registry-native` 的 `allow: [web_search, web_fetch]` 叠加 `tool-web`（`fetch: true`），只放行联网检索与抓取——即便启用了 Computer Use 或其他 Host 插件，其工具在 Chat 中也会被拦截为 `UNKNOWN_TOOL`（见升级指南 [`chat-tools`](../../docs/upgrade-guide/v0.3.0-rc.2/chat-tools/guide.md)） |
| `ptc` | 3 | 用 `tool-registry-ptc` 把工具包装成代码执行环境，含 `tool-web`（`fetch: true`），禁用 `workflow-ptc` / `tool-workflow`；原生 CUA 向此预设提供原始 `cua` 对象 |
| `minimal` | 4 | `persona` 设 `complete: true, includeRuntimeContext: false`，只挂只开 `readImage` 的 `tool-fs` + 持久 shell（`persistent-bash` / `persistent-pwsh`）+ 基础 compaction；**不挂 `tool-web`** |
| `cordis`（Creator mode / 创造模式） | 5 | 面向扩展 DeepSeek Harness 自身的编码预设：含 `tool-cordis`、`tool-web`（`fetch: true`）、开启 `tool-plugin-market`（有 `profileContext` 时），`tool-skill` 排除 `official-plugins` 与 `personalized-pages` |

## 进程模型

```text
dsh --profile web
  → resolveProfileDir('web')
  → initProfile(dir, ['@deepseek-ai/dsh-base', '@deepseek-ai/dsh-web-app'])
  → loadProfile → 叠 dsh-base + dsh-web-app（cordis + cua + 5 presets）+ user patch + --patch
  → boot() → 启动 Loader 插件树
  → webserver 绑定端口，打印 URL
  → 等待 browser 连接、用户操作
  → 进程常驻，直到 SIGINT / SIGTERM
```

## 独特之处

- **默认开启运行时 patch 重载（HMR）与会话级预设**：在 shipped CLI 模板中，`web` 与 [`sdk-preset`](./07-sdk-preset.md) 一同默认开启 `hmr` 与 5 套会话级 `agent-preset`（`sdk-preset` 的预设声明即由 `web-app/presets/` 逐字生成）。`hmr` 串行协调 patch 与 bundle 清单变化，详见[用户 patch 的 HMR](../plugin-system/composition/03-user-patch-hmr.md)。自定义 launcher profile 与 `desktop` 同样默认开启。
- **CLI launcher profile 中唯一承载浏览器前端的形态**：browser 半边（`packages/client/`）通过 `window.__DSH_BOOT__` 初始化，经 `dsh.client` 插件罗盘构造核。Electron desktop 复用同一套 `dsh-web-app`（额外叠私有隐藏 bundle `dsh-desktop-host`），但它是应用自有 profile 而非 CLI launcher profile（[`06-desktop.md`](./06-desktop.md)）。
- **stdout 给用户**：可以装 logger、打印 URL、输出诊断信息。

## 源码入口

| 路径 | 角色 |
|------|------|
| `packages/bundle/web-app/cordis.patch.yml` | Web 特有主 patch 层（含内建 `deepseek-chat-import` 与 22 条 Host-plane 禁用行） |
| `packages/bundle/web-app/cua.patch.yml` | 内建 Computer Use 层（`ui-cua` 与 `cua-runtime` group） |
| `packages/bundle/web-app/presets/` | 5 套出厂 Agent Preset 声明（`standard`、`chat`、`ptc`、`minimal`、`cordis`） |
| `packages/bundle/web-app/src/startup.ts` | 命令行 flag 解析 |
| `packages/util/official-bundles/src/bundles.ts` | `PROFILE_TEMPLATES.web` 模板定义 |
| `packages/boot/app-boot/src/profile.ts` | launcher profile 装载与组合 |
| `apps/cli/src/bin.ts` | 产品 bin 分发 |
| `packages/client/` | 浏览器半边 |
| `packages/host/` | API gateway + HTTP |
| `_digested/plugin-system/composition/00-map.md` | 启动组合机制 |
| `_digested/surfaces-entrypoints/01-source-and-built-launchers-and-headless-output.md` | 启动面与入口契约 |
