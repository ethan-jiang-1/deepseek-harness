# export、包内目录与搜索过滤规则

> **为什么单独有这一页**：写浏览器插件包时，最顺手的习惯就是往 `src/client/index.ts`（即 `/client` 出口）多导几个 helper、组件或 store 给别的包复用了事——但在 Cordis 动态加载体系里，这么做会把两个本来可独立热插拔、独立构建优化的 feature 包偷偷焊死成强耦合，最后连卸载顺序和 tree-shaking 都失效。本页把「包对外允许露什么」「手写包根 `/client` 导入约束」「包内部如何按域拆分」与「内存列表搜索统一规则」收在同一页，改动客户端代码或加 export 前先对照即可避开返工。
>
> 核验入口：[`packages/client/AGENTS.md`](../../../../packages/client/AGENTS.md)（「Export discipline」、「Hand-written package roots」、「Directory regime」、「Search and filter」）、[`scripts/verify-client-domain-graph.ts`](../../../../scripts/verify-client-domain-graph.ts)、[`packages/util/text-search/README.md`](../../../../packages/util/text-search/README.md)。

## export 纪律（`/client` 入口）

UI 插件包的 `/client` 入口是它的公开浏览器 API，不是便利 barrel（`packages/client/AGENTS.md`）。三条包级规则：

1. **导出值不超出 Cordis 载入所需**：只导出 `apply` / `inject`（有 `Config` 时加 `Config`），加上被组件 type-only 消费的 store factory（`ReturnType<typeof createXXXStore>`），以及共享类型（owner data、注入值、合成 prop alias）。实现组件、纯 helper、常量与 store handle 留在包内；**新增任何值导出都要用户签字**而不是「有消费者就加」。`immediately: true` 动态插件包 `ui-slots`、`ui-primitives`、`ui-dockkit` 上的 `/client` 值导出是逐步收缩的历史例外，不是可效仿的先例。
2. **同包测试直接 import 内部**：包测试写相对 `../src/client/xxx.ts`（或 `./src/*` 子路径），**绝不为让测试编译而放宽公开 API**。
3. **feature plugin 之间严禁运行时值依赖**：feature plugin 不得 runtime-import 或 re-export 另一个 feature plugin 的值，也不得为了拿到它们而声明 `dsh.client.external`；跨包共享行为用 `import type`、注入的 Cordis service 与 slot，两者都不适合则升级裁决。共享运行时代码只放在窄静态 owner（`client/store` 或浏览器安全的 `packages/util/*` 包），不得继续塞进 `ui-slots` / `ui-primitives` / `ui-dockkit` 的值导出。例外边界：**feature plugin 可通过 `dsh.client.external` 请求 `packages/api/` 行**，transport 与生成 API assembly 亦保留各自的显式基础设施边。

## 手写包根的 `/client`-only 导入规则

`ui-slots`、`ui-primitives` 与 `ui-dockkit` 是 `immediately: true` 的动态插件包，使用手写的 Host 入口 `src/index.js`（空 `apply`，无 `src/index.ts`），并将根 `types` 指向 `lib/types/client/index.d.ts` 以维持外部消费者的类型兼容（`packages/client/AGENTS.md`）。

- **仓内代码必须统一经 `<package>/client` 导入及做声明合并**：`scripts/verify-client-packages.ts` 会直接拒绝仓内裸包根 import 与裸包根 `declare module`，因为仓内路径解析会命中空的 Host `src/index.js`。

## 包内目录制度

一个 UI feature = 一个 plugin package（`src/client/` 浏览器半边）；多域包在「其代码以后可能拆成独立包」的地方拆——`ui-conversation` 是范例：`contract/` 是**唯一**共享 API，各 domain 目录**永不 import 兄弟 domain**，`apply.ts` 是唯一的跨域组装点；注册一律在 `apply` 里经 `slots.register` 或 `slots.registerFactory` 完成，绝不用模块级副作用（`packages/client/AGENTS.md`）。

`scripts/verify-client-domain-graph.ts` 把这条落成可机检的三层模型：第 0 层 `contract/` 共享契约 API，第 1 层 `<domain>/` 与 service 实现，第 2 层 `apply.ts`/`index.ts` 组装点与 re-export 壳；`CONTRACT_DIRS` 只认 `contract`，`ASSEMBLY_FILES` 是 `apply.ts` / `index.ts` / `index.tsx`。兄弟 domain 间的 import 会以 `route shared API through contract/` 报 fail，顶层非组装文件 import 任何 domain 也报 fail。

## 搜索与过滤统一规则（`TextSearchIndex`）

所有内存列表搜索（包括为 Client 列表提供候选的 Host 端搜索，例如 `@` Session 候选）共用 [`TextSearchIndex`](../../../../packages/util/text-search/README.md) 的同一套规则，保证同一查询在不同列表里命中一致（`packages/client/AGENTS.md`）：

- **语言覆盖**：行按当前 locale 显示，但匹配读取本地化文本——`LocalizedText` 覆盖它携带的全部语言，经 `t()` 解析出的文本覆盖当前语言（与内部状态匹配禁止读本地化文本不同，用户查询面向显示文本）。
- **字段与匹配方式**：覆盖行上展示或用户可复制的名称、标题、标签、描述与 id；但跨源默认高亮菜单（如 `/` 命令菜单）只匹配名称与标签，避免某组的描述命中把 Enter 从另一组的名称命中抢走。名称、标题、标签与可读 id 支持子串及词首模糊子序列（如 `cpt` 命中 `compact`）；描述、prompt、路径与 UUID 等不透明 id 仅支持连续子串。匹配忽略大小写、全半角与变音符，空格分词须全部命中。
- **排序与 facet**：结果按「名称前缀 → 名称子串 → 名称模糊 → 文本子串」排序，同分保持原列表顺序；状态、分类、标签等 facet 筛选保持精确匹配。
- **独立索引例外**：自带专用索引的搜索保留各自 matcher——Session 内容搜索走 SQLite 全文字面词项，插件市场在 Host 端对其分页索引排序；侧边栏的标题、Workspace 与 id 过滤仍遵守 `TextSearchIndex` 规则，仅内容结果走全文索引。
