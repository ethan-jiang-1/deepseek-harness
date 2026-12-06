# 04 · Client UI、插槽、右键菜单与国际化

如果你的插件包含浏览器前端代码（`client` 入口、React 组件、`ctx.slots`、`ctx.locale`、`ui-primitives`）或自定义了 Web/Desktop Client 组合，以下 6 项变化极易引发构建报错、运行期激活失败或样式/交互异常。

> **想看“终端用户能直观感受到的界面与交互改善”？** 本章仅记录插件开发者需要适配的破坏性接口变更；面向最终用户的 UI / UX 体验提升与新增实验能力，请直接阅读 [06 · 用户视角：UI 与 UX 升级全景](./06-user-experience-ui-and-ux.md)。

---

## 1. 内置 6 国语言：第三方语言包重复注册会直接启动失败

- **变化**（见 [built-in-japanese 升级指南](../../docs/upgrade-guide/v0.2.1-rc.2/built-in-japanese/guide.zh.md)）：
  - DSH 现已内置注册 **`ja`、`es`、`fr`、`de`、`ru`、`pt`**（加原有 `zh`/`en` 共 8 语言），以及 `common`、`settings.locale` 和内置 UI 插件字典。
  - **如果你的第三方语言包（或按旧 README 示例写的日语/法语插件）调用了 `ctx.locale.addLanguage('ja', ...)` 或覆盖内置命名空间字典，插件会因重复注册而直接加载失败！**
- **迁移**：
  - 删除第三方插件里对内置语言 id 的 `ctx.locale.addLanguage(...)` 调用和内置命名空间词条；只保留注册你**自己插件私有命名空间**的翻译。
  - 若提供的是方言变体（如 `fr-CA`），使用独立的 BCP 47 id。
  - 若你的插件要保持与官方多语元数据一致，注意 8 语言清单现为 `zh`、`en`、`ja`、`es`、`fr`、`de`、`ru`、`pt`。

---

## 2. JS 面板定位被移除，全面改用 CSS Anchor Positioning

- **变化**（见 [css-anchored-menus 升级指南](../../docs/upgrade-guide/v0.2.2-alpha.2/css-anchored-menus/guide.zh.md)）：
  - `@deepseek-ai/dsh-client-ui-primitives` **移除了 `useAnchoredPosition` 值导出和 `AnchoredPositionOptions` 类型导出**。
  - `Menu` 组件**移除了 `getAnchorRect` prop**，改为：
    - 绑定外部触发元素：`anchorRef`
    - 按鼠标/手势坐标打开：`anchorPoint: { x, y }`（直接传 `clientX`/`clientY` 或 `getBoundingClientRect()` 坐标，由 `Menu` 内部处理视口换算，不要再自己叠视觉视口偏移）。
- **迁移**：
  - 所有使用 `useAnchoredPosition` 的自定义浮层，改用标准 CSS `anchor-name` 与 `position-anchor` 定位。
  - 所有传 `Menu.getAnchorRect` 的调用改为 `anchorRef` 或 `anchorPoint`。

---

## 3. 右键菜单与文件动作服务重构（多处无别名改名）

涉及 `@deepseek-ai/dsh-client-ui-context-menu` 与 `@deepseek-ai/dsh-client-ui-file-actions` 的外部插件需要整体检查（见 [context-menu-services](../../docs/upgrade-guide/v0.2.1-rc.2/context-menu-services/guide.zh.md)、[context-menu-target](../../docs/upgrade-guide/v0.2.2-alpha.2/context-menu-target/guide.zh.md)、[session-header-menu](../../docs/upgrade-guide/v0.2.2-alpha.2/session-header-menu/guide.zh.md)）：

| 改前（`0.2.1`） | 改后（`0.2.2`） | 说明 |
|---|---|---|
| `ctx.menus` | **`ctx.contextMenus`** | 无兼容别名 |
| `MenuTarget` / `MenuTargetMap` | **`ContextMenuTarget`** / **`ContextMenuTargetMap`** | 从 `@deepseek-ai/dsh-client-ui-context-menu/client` 导入，无兼容别名 |
| 注入 `menuTarget` / `useMenuTarget` | **`contextMenuTarget`** / **`useContextMenuTarget`** | 工作区与侧栏注入名同步改名 |
| 菜单图标传 ReactNode / `symbol` | **`{ key, src? }` + `contextMenu.icon` keyed Slot** | 在 `ctx.contextMenus.register` 返回的操作中，`icon` 传 `{ key: 'my-plugin.action', src? }`，图标组件通过 `ctx.slots.inject('contextMenu.icon', ...)` 按 `key` 注册；视图不再包含 JSX 节点 |
| 独立工具包 `contextMenuTrigger` / `menuPoint` | **已删除** | 改用 `useContextMenu` 返回的 `getTriggerProps(target, handlers?)` |
| Slot `sidebar.workspaces.session.menu.item` / `sidebar.right.tab.menu.item` | 统一收敛到 **`contextMenu.content`** 与 `ctx.contextMenus.register` | 自定义 Slot 宿主不应再自己声明这两个旧 Slot；Session 内置菜单改为数据贡献，Slot priority 不再覆盖内置项 |
| 自定义 Client 组合缺少菜单/文件服务 | **必须补挂 `ui-context-menu` 与 `ui-file-actions`** | GUI 插件与 `session-log-export` 现硬注入 `contextMenus` / `fileActions` 等服务（默认 `dsh-web-app` 已内置） |

---

## 4. 其他 Client UI / 组件 / 窗口破坏性变化

1. **`ui-deepseek-model-label-1017` 包已删除**（[model-badge-package-removal](../../docs/upgrade-guide/v0.2.1-rc.2/model-badge-package-removal/guide.zh.md)）：
   - 该角标包已删除（改由 DeepSeek 模型列表直接下发角标）；如果插件或 patch 里引用了 `@deepseek-ai/dsh-client-ui-deepseek-model-label-1017`，必须删除。
2. **Chat `ProcessActivity` 新增 `context` 类别**（[chat-process-activity-context](../../docs/upgrade-guide/v0.2.2-alpha.3/chat-process-activity-context/guide.zh.md)）：
   - `ProcessActivity` 新增 `context` 枚举分支；表示“正在运行中的活动”改用新类型 `RunningProcessActivity`（对 `ProcessActivity` 做穷尽处理的代码需适配）。
3. **自定义图片工厂与 Markdown 图片委托需提供文件准备回调**（[file-drag-callbacks](../../docs/upgrade-guide/v0.2.1-rc.2/file-drag-callbacks/guide.zh.md)）：
   - 使用 `@deepseek-ai/dsh-client-ui-file-drag` 或自定义图片 Factory / Markdown 图片委托的扩展，必须提供文件准备回调。
4. **Web 文件下载 vs Desktop 另存为**（[web-file-downloads](../../docs/upgrade-guide/v0.2.1-rc.3/web-file-downloads/guide.zh.md)）：
   - 自定义文件动作菜单仅在 Desktop 提供“另存为”，Web 端应走浏览器下载。
5. **Session 导出弹窗迁到根 `shell.overlay`**（[session-header-menu](../../docs/upgrade-guide/v0.2.2-alpha.2/session-header-menu/guide.zh.md)）：
   - 使用 `SessionLogDownloadDialogProps` 的代码需改用根级 overlay props，不再依赖 Session Header props 与 `request` 注入。
6. **macOS 自定义浮层需声明 `window-drag-regions`**（[window-drag-regions](../../docs/upgrade-guide/v0.2.2-rc.1/window-drag-regions/guide.zh.md)）：
   - 在 Desktop 端依赖全局 `no-drag` 排除区域以便点击交互的自定义 Client 浮层（popover/modal/panel），现在必须显式声明自己的窗口可/不可拖拽区域。
7. **`agent-team` 客户端组件与 Slot 变更**：见 [agent-team 服务端与 UI 迁移](./agent-team/02-service-api-types-and-ui.md#web-client-导出与-ui-插槽)（`TeamActionProps` → `TeamBoardProps`，Slot 迁至 `conversation.session.header.actions.subagent.footer`，删除 `members` 投影）。

---

## 下游 Agent 必读源码与参考索引

- **Client 包参考与源码**：
  - [packages/client/ui-context-menu/README.zh.md](../../packages/client/ui-context-menu/README.zh.md) · [src/client/types.ts](../../packages/client/ui-context-menu/src/client/types.ts)
  - [packages/client/ui-primitives/README.zh.md](../../packages/client/ui-primitives/README.zh.md) · [packages/client/ui-file-actions/README.zh.md](../../packages/client/ui-file-actions/README.zh.md) · [packages/client/ui-model-selection/README.zh.md](../../packages/client/ui-model-selection/README.zh.md)
  - [防御性模式：client-components.zh.md](../../docs/defensive-patterns/client-components.zh.md) · [子系统 web-client.zh.md](../../docs/subsystems/web-client.zh.md) · [子系统 slots.zh.md](../../docs/subsystems/slots.zh.md)
- **相关升级指南**：
  - [built-in-japanese](../../docs/upgrade-guide/v0.2.1-rc.2/built-in-japanese/guide.zh.md) · [css-anchored-menus](../../docs/upgrade-guide/v0.2.2-alpha.2/css-anchored-menus/guide.zh.md) · [context-menu-services](../../docs/upgrade-guide/v0.2.1-rc.2/context-menu-services/guide.zh.md) · [context-menu-target](../../docs/upgrade-guide/v0.2.2-alpha.2/context-menu-target/guide.zh.md) · [session-header-menu](../../docs/upgrade-guide/v0.2.2-alpha.2/session-header-menu/guide.zh.md) · [model-badge-package-removal](../../docs/upgrade-guide/v0.2.1-rc.2/model-badge-package-removal/guide.zh.md) · [chat-process-activity-context](../../docs/upgrade-guide/v0.2.2-alpha.3/chat-process-activity-context/guide.zh.md) · [file-drag-callbacks](../../docs/upgrade-guide/v0.2.1-rc.2/file-drag-callbacks/guide.zh.md) · [web-file-downloads](../../docs/upgrade-guide/v0.2.1-rc.3/web-file-downloads/guide.zh.md) · [window-drag-regions](../../docs/upgrade-guide/v0.2.2-rc.1/window-drag-regions/guide.zh.md)
