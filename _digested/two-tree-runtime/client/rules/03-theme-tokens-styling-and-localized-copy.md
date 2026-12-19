# 样式与本地化

> **为什么单独有这一页**：UI 开发里「顺手写个 `#fff` 颜色值」或「直接在 JSX 里拼一段英文提示词，甚至拿提示词文本做状态分支判断」看似省事，一旦放到几十个动态客户端插件与中英双语切换环境下，立刻变成明暗主题断裂和 `verify-client-ui-i18n` 提交红灯的源头。本页把视觉 token、CSS Modules 与组件库约束、字符串归属权以及「只在确实溢出时才给 tooltip」这几条极易踩中的样式/文案规矩收在同一页，改 UI 前对照一下即可避开返工。
>
> 核验入口：[`docs/web-styling.md`](../../../../docs/web-styling.md)、[`packages/client/AGENTS.md`](../../../../packages/client/AGENTS.md)（「Styling and localization」）、[`scripts/verify-client-ui-i18n.ts`](../../../../scripts/verify-client-ui-i18n.ts)、[`scripts/verify-css-selectors.ts`](../../../../scripts/verify-css-selectors.ts)、[`scripts/verify-theme-attributes.ts`](../../../../scripts/verify-theme-attributes.ts)。

## 样式、主题与选择器约束

[`docs/web-styling.md`](../../../../docs/web-styling.md) 是样式权威（`packages/client/AGENTS.md`）：`ui-theme` 拥有 `--dsw-*` 静态刻度、语义 alias、typography、motion、gradient、shadow、scrollbar 与明暗偏好，`ui-layout` 把解析后的 theme snapshot 应用到 document，feature 包只消费语义 alias 且不得定义第二套全局主题。全局样式表住在 `ui-theme/src/styles/`，组件样式以 CSS Modules 与其组件同处；组件可以在值属于该组件布局/呈现契约时定义局部 custom property，但共享颜色、typography、elevation、motion 属于 theme 包。菜单类控件（含自定义 listbox，显式列名的 schedule 容器除外）使用 `Menu` / `MenuSurface` 保持共享透明与模糊质感；UI 交互与响应式布局判断另遵循 `.agents/skills/dsh-client-ui-ux/SKILL.md` 与 `.agents/skills/dsh-responsive-ui/SKILL.md`。

feature 组件统一使用 `--dsw-alias-*` 语义 token，不复制静态 palette 值、不写字面颜色、不引外部组件库、不上 Tailwind（`docs/web-styling.md`、`packages/client/AGENTS.md`）。两条专设静态门禁把样式边界变成机检红线（详见 [`04-client-test-ladder-and-structural-gates.md`](./04-client-test-ladder-and-structural-gates.md)）：

- **主题属性隔离（`verify-theme-attributes`）**：`ui-layout` 主题呈现器用 `body[data-ds-dark-theme]` 与 `html[data-ds-theme-source]` 标记当前主题；feature 插件严禁在 CSS 或 TS 中读写这两个属性或其 `dataset` 拼写，明暗配色差异用 CSS `light-dark()` 配合主题变量表达，其余逻辑差异经 `useTheme` / `ctx.theme` 读取。
- **CSS 选择器分桶（`verify-css-selectors`）**：禁止写出落入 Chromium Blink 通用桶的高开销选择器（如无桶键的 `:not()`/`:empty`/`:has()`、全局通配符 `*`/`body *` 或主题之外的 `:has()`）。

## 本地化与拷贝归属

本地化规则要求每个产品可见字符串——文本、可访问名、tooltip、placeholder、状态/单位 formatter、primitive chrome——都住在 typed locale dictionary，经标准 `t` seat 或已本地化的 prop 到达组件；Cordis-free primitive 要求完整的 label props 且自身不持有 fallback copy；user/model/wire 数据与 code token 原样保留；内部匹配用 discriminant 或稳定 id，绝不用本地化文本（`packages/client/AGENTS.md`）。英文产品文案（含插件标题）采用 sentence case。

门禁 `pnpm run verify-client-ui-i18n` 强制源码归属：只有 locale 字典源文件可以拥有译文（`locale.ts`、`locales.ts` 或路径含 `/locales/` 的文件视为 locale owner 而跳过），扫描覆盖 JSX 文本与承载 copy 的属性，并在发现扫描文件数低于下限时直接抛错以防扫描范围被意外收窄（`scripts/verify-client-ui-i18n.ts`）。

**tooltip 只在真需要时出现**是这条本地化纪律的一个反向推论：字符串住在字典里，不代表它总该被渲染。Session header 的 View tab 就是例子（`packages/client/ui-conversation/src/client/skeleton/ConversationSession.tsx` 的 `labelNeedsTooltip` 与 `ViewTabLabel`，配合 `ConversationRoot.module.css` 的 `.tabLabel`）：tab 标签单元宽 88px、溢出用省略号，于是 `labelNeedsTooltip()` 事前逐字符累加 13px（全角）或 7px（其他），超过 88px 才启用 `Tooltip`。More 按钮的 tooltip 恒用 `session.moreViews`，不把当前 View 名拼进按钮文案（菜单行用 `active` 标当前项，`packages/client/ui-conversation/README.md`）。两头合起来是同一句纪律：**能看到完整文本的地方就不该再给一个重复它的 tooltip，能由结构表达的当前态就不该撑出第二份文案**。
