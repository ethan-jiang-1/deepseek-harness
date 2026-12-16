# 03 · Client UI、槽与设置页

这一章覆盖 Web / Desktop 客户端面：React 19、Slot 组件标准 props、`ui-slots`/`ui-primitives`/`ui-dockkit` 变动态插件包、设置页与槽的重组、DOM 结构变化与主题。

---

## 1. React 19 客户端运行时（P0）

- **变化**（`docs/upgrade-guide/v0.2.3-alpha.2/react-19-client-runtime/guide.md`）：Web 与 Desktop 客户端从 **React 18.3** 升到 **React 19.3**；浏览器模块表下发 React 19；DSH 包对 `@types/react` 19.3 编译。**不再支持 React 18。**
- **症状**：从共享模块表 `require('react' | 'react/jsx-runtime' | 'react-dom' | 'react-dom/client')` 的客户端插件跑在 React 19 上；**打包了 React 18 副本的元素不会被渲染**；用了被移除 API 的在运行时直接抛错。
- **被移除 API（最常见）**：`ReactDOM.render`、`findDOMNode`、`unmountComponentAtNode`、`react-dom/test-utils`、字符串 ref、legacy context、函数组件上的 `defaultProps` / `propTypes`。ref 现在是普通 prop：读 `element.props.ref`（读 `element.ref` 会告警）。
- **TS 侧**：全局 `JSX` 命名空间没了；`useRef` 必须给参数；callback ref 不能返回非清理函数的值；`FC` 返回 `ReactNode | Promise<ReactNode>`。
- **迁移**：
  1. 插件 manifest 里 `react`/`react-dom` 设为 `^19.3.1`，`@types/react`、`@types/react-dom` 设 `~19.3`。
  2. **保持 `react`、`react/jsx-runtime`、`react-dom`、`react-dom/client` 为浏览器构建的 external**，去掉任何打包的 React 副本。
  3. 替换被移除 API：渲染走 `createRoot`，`act` 从 `react` 导入，ref 从 props 读，函数组件 props 用默认参数；跑 `npx types-react-codemod@latest preset-19 ./src` 后再手工替 `JSX.Element` → `React.JSX.Element`、`useRef<T>()` → `useRef<T>(undefined)`。
  4. 在 Web 里加载插件，看浏览器控制台无 React 错误/告警。

---

## 2. Slot 组件的标准 props：`useTheme` / `responsive` / `document`

- **变化**：每个 Slot 组件现在收到**必需**的 `useTheme` 标准 prop（`ui-theme` 在提供 `theme` 服务前把 `useTheme(selector, isEqual?)` 作为 `GlobalStandardProps` 成员发布到所有 Slot scope）。见 `docs/upgrade-guide/v0.2.3-alpha.2/theme-standard-prop/guide.md`。
- 同时还有 `docs/upgrade-guide/v0.2.3-alpha.2/responsive-standard-props/guide.md`：手工构造的 Web Client Slot props 必须提供 `responsive` 与 `document` hooks。
- 新增的完整标准 props 集合是：`useTheme`、`useMobile`、`useMediaQuery`、`useDocumentPortal`、`useDocumentViewport`（另加原有 `useSessions`/`useSessionRetainInfo`/`useSessionAccess`/`useWorkspaces`/`useWorkspaceAccess`/`useRemoteAccess`/`usePanelInfo`）。`useDocumentPortal` 的 `<Portal>` 把内容放到 `body > [data-document-portal]` 并保留来源 `data-plugin`；`useDocumentViewport` 返回 CSS 像素的 `{width,height}`；`useMobile()` 是 UA 分类、页面生命期内固定；`useMediaQuery` 会订阅 `matchMedia`。
- **迁移**：
  - 手工构造完整 `GlobalStandardProps` 的 TypeScript（含组件测试）要补 `useTheme`、`responsiveHooks()`、`themeHooks()`（来自 `@deepseek-ai/dsh-client-test-runtime`）。
- 插件自己的 `hooks.theme` 私有主题源删掉，保留 `'theme'` 注入，组件里读 `props.useTheme`；明暗分支看 `active.colorScheme`。
- `SlotTestRuntime` 用 `runtime.theme.set(themeSnapshot({ colorScheme: 'dark' }))` 换色；挂载生产 `ui-theme` 之前调 `runtime.releaseThemeSource()`。
- `pnpm run typecheck` 不再报缺 `useTheme` 即通过。
- 手工构造 props 的测试/组件还可从 `@deepseek-ai/dsh-client-test-runtime` 取 `themeHooks()`、`responsiveHooks(options?)`；`SlotTestRuntime` 默认提供 `uiResponsive` 替身，挂生产 `ui-responsive` 前调用 `releaseResponsiveSource()`。读取 `useMediaQuery`/`useMobile` 的插件要注入 `uiResponsive`；读取 `useTheme` 的插件要注入 `theme`。

---

## 3. `ui-slots` / `ui-primitives` / `ui-dockkit` 变动态插件包（P0）

- **变化**（`docs/upgrade-guide/v0.2.3-alpha.2/client-packages-dynamic-plugins/guide.md`）：这三个包（加上原有的 `ui-renderer`）现在是 **dynamic plugin package**（`immediately: true`）：
  - 推荐 specifier 是 **`<package>/client`**（`lib/client.js` 注册包模块）。
  - 在 Node 里包根是空的 Host 入口 `lib/index.js`（只有空 `apply`），**不再有 `__$dsh_client_module_manifest` 导出**。
  - **完整 Web 组合必须在 `cordis.yml` 里列出它们的行**（否则浏览器模块表里没有这些包）：

    ```yaml
    - id: ui-slots
      name: '@deepseek-ai/dsh-client-ui-slots'
    - id: ui-primitives
      name: '@deepseek-ai/dsh-client-ui-primitives'
    - id: ui-dockkit
      name: '@deepseek-ai/dsh-client-ui-dockkit'
    ```
- **兼容承诺**：TypeScript 仍允许从包根导入类型并 `declare module '<pkg>'`；浏览器侧 `require('<pkg>')` 与 `require('<pkg>/client')` 返回同一组导出（由 `packages/client/modules/tests/loader.client.spec.ts` 与 `apps/web/tests/client-package-specifiers.e2e.ts` 钉住）。
- **迁移**：新代码统一用 `/client`；Node 里跑浏览器代码的测试改为从 `/client` 导入；自定义 Web 组合补三行。
- **新 Web 组合还必须补的行**：`ui-react`（提供 React/ReactDOM/TanStack Virtual 模块 id；缺了浏览器报 `require("react/jsx-runtime") missed the module table`）；用到响应式/状态/认证的插件还必须有 `ui-responsive`、`ui-session-status`、`authentication-token`（或自定义认证 provider；路由默认 `auth: required`）。`ui-slots`/`ui-primitives`/`ui-dockkit` 是 `immediately: true` 的动态行，不能只靠 shell 静态表。
- **`ui-react` 的特殊承诺**：Web shell 自己不再打包 React；`ui-react` 是唯一用 `provides` 提供模块 id 的行。替换/重建该行后必须**整页刷新**，否则旧 bundle 仍持有旧 React 实例，新 bundle 报 `Cannot read properties of null (reading 'useState')`。

---

## 4. 设置页与槽的重组（P1）

1. **`settings.plugins.tab` 槽与两个包删除**（`docs/upgrade-guide/v0.2.2-rc.3/settings-section-plugins-page/guide.md`）：
   - `dsh-client-ui-settings-plugins`、`dsh-client-ui-settings-plugin-inventory` 删除；`Settings → Built-in plugins` 章节与 `settings.plugins.tab` 槽、`SettingsPluginsTabOwnerProps` 一起移除。
   - `Settings → Plugins` 打开 Plugins 页；插件设置页同时出现在 Plugins 页（bundle 行或 bundle 页上，若该行/bundle 自己没注册配置）。两个面都走 `settings.section.view` Factory。
   - **迁移**：从 profile 清单和 `cordis.yml` 行删掉两个包；把 `settings.plugins.tab` 的贡献改到 `settings.section` 页或 Plugins 页槽（如 `plugins.bundle.config`）；在 Plugins 页打开 bundle 确认设置页出现。
    - **本机影响**：`dshmarket` 与 `@quill507/dsh-auto-approval-llm` 的 `dsh.client.inject` 里还留着已删的包名（静默忽略），见 07。
    - **仍然存在但常被忽略的槽**：`plugins.tab` 仍在 Plugins 页（第三方可加自己的 Discover/市场 tab）；`settings.section`、`plugins.item`、`plugins.bundle.config`、`plugins.row.config`、`plugins.detail.badge` 是新的扩展面。注册 `settings.section` 的包名/模块名决定它能否被某个 bundle/row 认领并出现在 Plugins 页。
2. **General Settings 行改 group 槽**（`docs/upgrade-guide/v0.2.3-alpha.2/general-settings-group-slots/guide.md`）：内置行从 `settings.general.item` 迁到 group 自己的 item 槽（`settings.general.group.display.item`、`…group.interaction.item`、`…group.data.item`、`…group.updates.item`）。**替换内置行的第三方注册**要改目标槽并保留 row id 与 priority；**新增行**仍可留在 `settings.general.item`。
3. **Session 面板指示器**：`conversation.session.panel.indicator` 槽删除（`docs/upgrade-guide/v0.2.3-alpha.3/session-panel-indicator-removed/guide.md`）；靠 `session-panel-indicators` 自动变点的插件要自己画指示器（`docs/upgrade-guide/v0.2.3-alpha.2/session-panel-indicators/guide.md`）。
   - 另一个被删除的槽是 `conversation.session.header.actions.subagent.footer`（`docs/upgrade-guide/v0.2.2-rc.3/session-panel-entries/guide.md`）：Session header entries 已移入 Session panel；旧注册会静默不显示。
4. **`sessionActivities` → `sessionPanelActivities`**（`docs/upgrade-guide/v0.2.3-alpha.4/session-panel-activities-api/guide.md`），注册与 item 类型改，客户端入口不再重导出内部 panel/section 组件 props。
   - 新增的会话面板槽包括 `conversation.session.panel.section`、`.section.actions`、`.environment.row`、`.activity.icon`、`.activity.item.{status,details,content,actions}`；`conversation.session.panel.indicator` 删除。
5. **`className` 收紧**（`docs/upgrade-guide/v0.2.3-alpha.2/slot-class-name-props/guide.md`）：`contextMenu.button` Factory 与 `conversation.hero.brand.mark` 不再接受调用方 `className`；菜单按钮改接 `size`。
6. **`ui-models` → 统一 Remote**（`docs/upgrade-guide/v0.2.3-alpha.3/models-remote/guide.md`）：客户端与访问策略用 `models` Remote namespace 取模型目录与登录默认。
7. **`session-data` 包存在**：`dsh-client-ui-session-status` 成为独立包（`v0.2.2-rc.2` 起的 `docs/upgrade-guide/v0.2.2-rc.2/session-status-package/guide.md`），`useSessionStatus` 从 `@deepseek-ai/dsh-client-ui-session-status/client` 进。
   - 该插件还必须注入 `'uiSession.sessionStatus'` 并加载 `ui-session-status` 行；`SessionStatus`/`SessionStatusSnapshot`/`UseSessionStatus` 类型从新包 `/client` 导入，`completionFailed` 是新必填字段。

---

## 5. DOM 结构变化（影响选择器与布局断言）

以下三条**不改会悄悄排版错位**，做插件的遇到就按指南改选择器：

- **Factory 内容根**（`docs/upgrade-guide/v0.2.3-alpha.2/factory-content-roots/guide.md`）：Component Factory 的输出与调用方本地组件被 DOM 元素包裹 → 直子选择器/空选择器匹配的节点变了。
- **hoc 槽 children outlet**（`docs/upgrade-guide/v0.2.3-alpha.2/hoc-slot-children-outlet/guide.md`）：Web Client hoc 层转发 children 坐进 DOM 元素 → 直子/兄弟选择器变。
- **list item roots**（`docs/upgrade-guide/v0.2.3-alpha.2/list-item-roots/guide.md`）：list 槽输出进 item roots → 直子、兄弟关系、空态检测变。
- 另外 `conversation.session.panel.indicator` 删除（见上）。
- **HOC children outlet**：现在有 `[data-slot="key"]` + `[data-slot-children="key"]`，转发层/内层内容关系改变；内层层不渲染 children 时不挂 inner content。
- **样式归属**：`data-plugin` 标记内容提供者，`[data-slot-item]` 标记 list item；包样式可通过 `__unstable_enable_client_isolation: style` 套原生 `@scope`，stylesheet 节点是 `style[data-plugin][data-path]`（旧 `style[data-plugin-css]` 删除）。旧 CSS Modules 类名 hash 格式也变了（`<hash>_<local>`）。

---

## 6. 会话视图、Chat 与焦点

- **Conversation View 焦点按 kind 标记**（`docs/upgrade-guide/v0.2.3-alpha.2/conversation-focus-kinds/guide.md`）：焦点是带 kind 的值；View Definition 列它所接受的 kind，不再翻译 id。
- **Chat 节点呈现 hook**（`docs/upgrade-guide/v0.2.3-alpha.3/chat-node-presentation-hook/guide.md`）：chat node renderer 从 node 槽拿到 `usePresentation`，导出的 `PresentationInjected` 类型删除。
- **`retain-conversation-facet`**（`docs/upgrade-guide/v0.2.2-rc.3/session-retain-conversation-facet/guide.md`）：渲染 Session Conversation 的客户端插件要用 conversation facet 保留它。
- `ui-chat` / `ui-conversation` 的槽名在 0.3.0 仍存在（`conversation.input.right` 还在），但 `settings.plugins.tab` 没了。

---

## 7. 输入与交互小项

- 语音输入 bundle 的默认识别器从本地 SenseVoice 改为 **Automatic**（有 DeepSeek 账号或 API key 时走云端）（`docs/upgrade-guide/v0.2.3-alpha.2/voice-input-cloud-default/guide.md`）。
- `dsh-directory-picker-*` 合并/重组：GUI 组合不再通过组合包行来固定目录选择器（`docs/upgrade-guide/v0.2.3-alpha.3/directory-picker-composition/guide.md`）。
- `desktopFiles` Remote namespace 与新方法名；`nativeOpen` 选项移到 workspace-files（`docs/upgrade-guide/v0.2.3-alpha.3/desktop-files-remote/guide.md`）。
- `dsh-client-hmr` 删除 `GET /plugins/events` 与 `EVENTS_ENDPOINT`，改为认证的 `pluginEvents/follow` Remote 流（`docs/upgrade-guide/v0.2.2-rc.3/client-hmr-plugin-events-stream/guide.md`）。
  - 非 owner Peer（如 LiveShare viewer）要在 Remote 访问策略中授予 `pluginEvents/follow` 才能实时收 graph/rebuild；自定义壳层要改用 Connection + API Gateway 的 Remote 客户端，不再用 `__DSH_TRANSPORT__.fetch` 接管该流。
- **客户端同步配置**：Host 的顶层 `Volatile` Config 字段会下发到浏览器 graph row。Client 未导出 `Config` schema 时，`apply(ctx, config)` 现在收到 `SyncedConfig` 对象（可能是空对象，而不是 `undefined`）；字段要经 `get()/getSnapshot()+subscribe` 读取。Client 面仍导出自己的 `Config` schema 且 Host 有 volatile 字段时激活失败。类型在 `@deepseek-ai/dsh-client-config/types`。
- **Web 鉴权**：`WebServer.register/registerFallback/registerUpgrade` 默认 `auth: 'required'`；自定义公开路由/静态资源必须显式 `auth: 'anonymous'`，否则 401/503。`connection.requestRejection/admitConnection/authorizeIndex/authenticatedUrl/peer()` 删除；`cookieMaxAgeDays` 从 `connection.config` 移到 `authentication-token.config`（旧位置无效且不迁移）。自定义 Desktop shell/Host 要按私有 IPC + `authenticationCookie` 传递凭证。
- **HMR/发布身份**：页面只接受与启动 release 相同的 Host release；不匹配时停止应用 graph/rebuild，发布 `releaseChange`，必须刷新页面。`scripts`/`meta`/CSS 元数据来自构建产物，自建 bundle 必须按新 `clientBundle` preset 重建。
- 客户端插件元数据：自建浏览器 bundle 需要重建，静态清单要求变化（`docs/upgrade-guide/v0.2.2-rc.2/client-module-metadata/guide.md`）。

---

## 8. 主题与样式

- 主题标准 prop 见 §2；`data-theme` / 主题属性相关校验新增 `verify-theme-attributes`、`verify-css-selectors`（这些是 DSH 仓自己的门禁，不是插件运行时要求，但说明样式选择器的约定收紧了）。
- 自定义主题/样式时：`useTheme` 与 `themeSnapshot()` 是读主题的唯一标准入口；不要再注入私有 `hooks.theme`。
- 客户端资源：`ui-primitives` 不再导出 `rankByName`；`popupSelect` 命令不再接受 `searchMode`（`docs/upgrade-guide/v0.2.2-rc.2/shared-search-filter/guide.md`）。
