# vendor 本地修改：产品踩在哪些补丁上

> **为什么单独有这一页**：`vendor/` 目录下是固定版本的 Cordis 源码拷贝，但 DSH 对它打了多处本地补丁——如果同步上游 Cordis 版本时漏掉哪怕一两处（比如 `Fiber.effect()` 的登记时机、patch 解析钩子或 volatile 配置行为），上层的 `--dump-config` 保真、HMR 热重载或会话隔离就会突然失灵。本页整理了 DSH 组合模型直接踩在哪些 `vendor/` 补丁之上，帮助维护者看清「升级或修改 vendor 时不能丢的承重假定」。
>
> 源码核验入口：[`vendor/README.md`](../../../vendor/README.md)「Local modifications」（以 `V1`–`V27` 编号登记的 20 条现行本地修改）及其列出的 vendored 文件。上游同步必须逐条重放或退役；本篇只解释 dsh 组合模型直接依赖的修改。

## 先登记 effect wrapper，再跑 setup

`Fiber.effect()`（`vendor/cordis/src/fiber.ts`）把 wrapper 推进 `_disposables` **之后**才 `_execute(runner)`。

setup 期间插件会再 `ctx.on` / `ctx.effect`。若此时有人开始卸（配置失败、父 fiber 卸、HMR），卸载快照必须已经包含这条正在 setup 的 effect，才能等到 setup 结束并把已经收集的 disposer 跑掉。

`state === UNLOADING` 时拒绝新 effect（`INACTIVE_EFFECT`）。`PENDING` / `LOADING` 仍允许：等 inject 的时候登记东西是合法的。

公开 disposer 单次；`effectInertia` 让外层能 join 已经开始的清理。HMR 与 Loader 的替换路径都假设「卸一条 fiber = 等到它的 effect 树安静」。

## 面向 `cordis-plugin-loader` 的树变更报告与解析保护

`vendor/include/src/index.ts` 与 `vendor/loader/src/config/` 上的组合契约：

- **非事务性激活与解析保护**：Include 验证顶层 entry 数组后才缓存解析内容，并记录刷新失败、在 ENOENT 且有 `initial` 时写入初始配置（`vendor/include/src/index.ts:139-153,246-283`）；Loader 的 `entry`/`group`/`tree` 变更走 eager、非事务实现，插件激活失败可能留下部分应用的树（事务性重载的退役记录见 [`../../_change_log/0008-0.1.5-rc.2-to-0.1.7-rc.1.md`](../../_change_log/0008-0.1.5-rc.2-to-0.1.7-rc.1.md)）。产品侧用户 `cordis.patch.yml` 写坏时，解析保护保住正在跑的树；`app-boot` 的 `reconcileProfilePatches`（由 `hmr` 插件调用）只对**本次新引入**的失活抛错（见 [`../plugin-system/composition/03-user-patch-hmr.md`](../../plugin-system/composition/03-user-patch-hmr.md)），但这是 hmr/app-boot 层的组合语义，不是 vendor Include 内置回滚。
- **`V25` Loader 生命周期适配**：混合更新（同时改 context 与 config）前，Loader 本地刷新依赖以免用过期 isolate 绑定激活；禁用 entry 的更新等待卸载完成；失败 fiber 修正输入或依赖后需显式 update。
- **`V26` 跨树移动**：`vendor/loader/src/config/tree.ts` 移植上游 [cordiverse/cordis#271](https://github.com/cordiverse/cordis/pull/271)：`EntryTree.update()` 把 entry 移入另一棵树的 group 时，该 entry 与同树成员把 store 注册一并迁到目标树（若目标树已占 id 则整体拒绝），分别触发源树删除与目标树创建，确保 Include journal 不会写残行。
- **`V27` 含冒号显式 id**：`EntryTree.ensureId()`（`vendor/loader/src/config/tree.ts:95-100`）接受含 `EntryTree.sep`（`:`）的显式 id（用于 `@deepseek-ai/dsh-creation-recommendations` 等生成的前缀行）；代价是 `resolve()` / `resolveGroup()` 无法按嵌套路径寻址它们。

## `V11` `applyEntryPatches` 导出 + insert 索引

两件产品合同（`vendor/include/src/index.ts:12,25`，实现见 `vendor/include/src/patch.ts:47-109`）：

1. dump-config **必须**调用 Include 自己的 `applyEntryPatches`，禁止再写一份 YAML patch；输入数组与插入行均克隆，调用方改不动原对象。
2. 同列表里后出现的 patch 必须能改到前面 insert 的行（`applyPatches` 在每条 insert 后调 `buildMap(clone)`）。见 [`03-loader-include-and-javascript-expression-timing.md`](./03-loader-include-and-javascript-expression-timing.md)。

`!!js` 方言作为 `entryListSchema` 一并导出，dump 才能把表达式原样打出来而不是先求值。

## `V9` watcher 就绪与 `ignoreInitial` 分工

主 watcher `ignoreInitial: true`（`vendor/hmr/src/index.ts:124`），先对 watch base 取 `realpath`、分类框架模块并挂监听后再报就绪，并同时用规范拼写与配置拼写比对 config 路径，确保 Windows 短名与符号链接下保住 Node 模块缓存身份；Include 变更监听在 `Include.refresh()` 拒绝时记录日志并保持运行树。**profile patch 的精确监视归产品侧 `packages/boot/hmr/src/watch-config.ts`**（其自身 `ignoreInitial: false`）。

## `V14` Include 持久化 journal 与失败保留

`vendor/include/src/index.ts` 将树侧 `commit(change)` 变更记入 `journal`（`vendor/include/src/journal.ts`），并在 `_drain()`（`:210-244`）中串行读取磁盘最新文件做 `reconcile` 与 `merge`（冲突以文件为准并报错；patch 拥有字段与插入行变更通过父 Include 路由）。瞬时 `EACCES`/`EBUSY`/`EPERM` rename 失败按有界退避重试；若仍有未落盘变更，`flush()` / `refresh()` / `stop()`（`:159-199`）重抛 `persistenceError`（`stop()` 同时停止子树），下一次成功 flush 清除错误。构造函数不自动注册 `ctx.hmr.watch()`，由产品 HMR 扫描 Include 的 `filename` 并调用 `refresh()`。

## `V15` 配置惰性求值与访问接口

rc.11 Core 持有原始 `Fiber.config`、`internal/config`、`internal/commit` 与 awaited `internal/update`；本地 `rawConfig`、`resolveConfig(candidate)` 与 `effectiveConfig` 保留 DSH 消费接口，inject 激活后才通过 `internal/config` 对 entry 根 fiber 插值 `!!js`（Group/Include 载体原样透传给子行，见 [`03`](./03-loader-include-and-javascript-expression-timing.md)），provider 替换时按新 ctx 重求。

`disabled: !!js` 由 `Entry._resolveDisabled`（`vendor/loader/src/config/entry.ts:88-95`）每次判定时对着 Loader ctx 求值，原始表达式节点留在 options 中原样写回。

## vendor 版本、Resolver 适配与本地修改索引

`vendor/cordis` 基于上游 **`4.0.0-rc.11`**（发版 `4.1.0`），`vendor/loader` 基于 **`1.0.0-rc.8`**，`vendor/include` 基于 **`1.1.1`**，`vendor/timer` 基于 **`1.1.4`**；各包发布版本以 [`vendor/README.md`](../../../vendor/README.md) 与各 `vendor/*/package.json` 为准（现行 `V1`–`V27` 共 20 条：`V8`/`V12`/`V13`/`V18`–`V21` 已退役；另有两项相对 rc.11 resolver 的适配）。

- **`V1` / `V2` / `V3` / `V4` / `V5` / `V7` / `V10` / `V17`**：去除 HMR YAML locale hook（`V1`）、生成包清单/tsconfig/tsdown 构建形态（`V2`/`V3`/`V5`）、显式 `.ts` 相对导入与 Node 原生类型擦除（`V4`/`V10`）、API 参考要求的全量 JSDoc 补全（`V7`），以及全部 `@deepseek-ai` 作用域重命名（`V17`，对应 `docs/rescope.md` 与 `pnpm run rescope-vendor --apply`）。
- **`V16`**：`cordis/package.json` 把 `src` 加进 `files`（cordis 声明 `"./src/*"` exports，tarball 缺 src 会发布指空文件的 export map；release 变更判定也读 `files`）。
- **`V22`**：volatile config（cosmokit + schemastery + cordis + loader 四处）：cosmokit 提供不可变引用与框架代持的 commit（`deepEqual` 把两个引用视为相等、数组逐位比较、URL 按 href 归一）；schemastery 增加 `.volatile()`、默认值/可选推断、引用感知 simplify；loader 的 `Entry.update` 对 active fiber 上的纯 volatile 变更走 `equalExceptVolatile`（`config/diff.ts`）+ `Entry._commitVolatile` 重解析并发出实例本地的 `loader/volatile-update`（`loader/src/index.ts` 声明），普通值变化仍走普通 remount。
- **`V23`**：`loader/src/config/entry.ts:49` 模块身份——保存每个 entry 的原始 import 结果（`moduleNamespace`），取在插件导出归一化**之前**；HMR 用它匹配 Node 已缓存的模块命名空间，并在成功重载后更新该字段（`loader/README.md` 记录这个字段）。
- **`V24`**：`timer/locale/{en,zh}.json` 显示元数据——Settings 插件清单用的中英文标题与描述；`timer/package.json` 导出并发布这两份 locale 资源。
- **`loader/src/resolve.ts` 两项 Resolver 适配**（[`vendor/README.md`](../../../vendor/README.md)「Resolver adaptations」）：内置 Node 模块改用默认导入以配合 Web shell 浏览器 externalize；先 `path.resolve()` 再查找包根目录，保证同包根配置与嵌套配置共享缓存的 `.cordis/resolve.mjs` 解析器（`vendor/loader/src/resolve.ts:1-75`）。

版本核对规则：[`vendor/README.md`](../../../vendor/README.md) manifest 的版本列（`1.8.1` / `3.18.0` / `4.0.0-rc.11` / `1.0.0-rc.8` / `1.1.1` / `1.0.0` / `1.1.4` / `1.0.15` / `1.0.0`）与各 `vendor/*/package.json`（`1.9.0` / `3.19.0` / `4.1.0` / `1.1.0` / `1.1.0` / `1.1.0` / `1.2.0` / `1.1.0` / `1.1.0`）**按设计就不同**：manifest 那一列记录的是 pinned 上游快照版本，`package.json` 的 `version` 是本仓的发布版本（`docs/rescope.md:25`；`scripts/release/families.ts` 的 vendor family 只 bump `vendor/*/package.json`）。不要把两列不一致读成漏同步。

## 上游同步要求

上游合入等价行为时，退役 [`vendor/README.md`](../../../vendor/README.md) 中对应的本地修改，并同步更新本页的产品依赖，同时按上述版本核对规则确认两列版本号。产品包不得绕过这些修改另写一套 Cordis 生命周期。
