# Loader、Include 与 `!!js` 插值

> **为什么单独有这一页**：看 `packages/bundle/*/cordis.patch.yml` 时，会反复见到 `!!js` 条件表达式和各种通过 `id` / `$insert` 打进前一层列表的补丁语法。如果在不理解底层的环境下写补丁，就会疑惑为什么 `!!js` 里只读得到环境变量、或者为什么在同一个补丁文件里想追加完一行立刻修改它必须遵循特定位置约定。本页专门拆解 `vendor/loader` 与 `vendor/include` 的解析求值规则，让你写/读 profile patch 时心里有确定依据。
>
> 源码核验入口：`vendor/loader/src/index.ts`、`vendor/loader/src/config/entry.ts`、`vendor/loader/src/config/utils.ts`、`vendor/include/src/index.ts`。

## YAML 里的 `!!js` 变成什么

Include 把 `!!js expr` 收成 `{ __jsExpr: "expr" }`（`isJsExpr`）。Loader 的 `evaluate` 执行表达式：

```text
with (ctx) { return eval(expr) }
```

`with (ctx)` 让表达式直接按名字访问传入 `ctx` 上的服务和 Loader 属性，但不隔离 Node 全局；表达式仍可访问 `process`、`Buffer` 和 `globalThis`。`!!js` 是在宿主进程中执行的受信配置代码，不是安全沙箱。

## 两处求值，两个 ctx

![!!js 在 config 与 disabled 上时机不同](./figures/js-eval-timing.svg)

### `config`：等 inject 齐，对着插件 ctx

fiber `execute()` 里调用 `this.resolveConfig(this.config)`（`vendor/cordis/src/fiber.ts:255`、`:676-679`）：

1. `fiber.context.waterfall('internal/config', fiber, () => config)`
2. `EventsService` 默认监听器（`vendor/cordis/src/events.ts:156-159`）再调用 `resolveConfig(fiber.runtime, config)`（`fiber.ts:50-62`）用插件的 `Config` schema 验证

Loader 在 `internal/config` 上挂了全局监听器：先 `next()` 拿到下游结果，再按分支决定是否插值——`vendor/loader/src/index.ts:104-110`：没有 entry，或本 fiber 是 entry 根 fiber 的行内子插件（`fiber.parent.fiber?.entry === fiber.entry`）时**原样返回**；插件带 `EntryGroup.key`（Group、Include）时也**原样返回**；只有 entry 根 fiber 自己才 `interpolate(fiber.ctx, config)`。这里的 `fiber` 是插件 **Fiber**，`fiber.ctx` 是**这个插件**的 context。inject 已经激活，所以表达式可以写 `ctx.tools` 这类服务名。

**Tree carrier 例外。** 插件若带 `EntryGroup.key`（Group、Include），监听器原样返回 config，不 interpolate。它们的 config 是「别人的行」：entry 列表、patch 列表。那些行里的 `!!js` 属于**目标行自己的 fiber**，现在求值会用错 ctx，也会把表达式提前吃掉。

这就是 [`vendor/README.md`](../../../vendor/README.md) 中 **P7**（Configuration access across Core, Loader, Include and HMR）维护的延迟求值语义：原始 config 留在 fiber 上，inject 齐了才 resolve。provider 被换掉时按新 ctx 再求一次。

### `disabled`：每次 mount 判定，对着 Loader ctx

`Entry.disabled`（`vendor/loader/src/config/entry.ts:76-85`）通过 `_resolveDisabled(options)` 检查：若 `options.disabled` 是 js 节点，则调用 `this.evaluate(options.disabled.__jsExpr)`（`:91-99`）。`Entry.ctx` 是 `loader.ctx.extend({ [Entry.key]: this })`，**不是**插件 fiber 的 ctx。

每次看「要不要 init / 要不要卸」都会再求一次。原始节点留在 `options` 里，写回文件仍是 `!!js`，不会被存成 `true`/`false`。

`id`、`name`、`inject`、`group` 都是字面量。环境要选插件，用 overlay、patch，或 `disabled: !!js`，不要发明第二个可插值的 metadata 字段。

父 entry 的 disabled 会向上传播；group 行本身视为 enabled（它只是容器）。

## patch：insert 之后立刻建索引

![先 insert 的行后面必须打得中](./figures/insert-then-patch.svg)

`applyEntryPatches(data, patches, warn)`（`vendor/include/src/index.ts:12` 导出 `vendor/include/src/patch.ts:47-109`，`boot` / `composeEntries` / `renderConfigDump` 共用；始终深克隆返回结果）：

- 非 insert：按 `id` 找行，把其余字段**整份写上**（`config` 替换，不是深合并）。
- insert：推进目标 group 的 `config` 数组，或顶层列表；然后 **`buildMap(clone)`**（`vendor/include/src/patch.ts:82`），让同一列表里后面的 patch 能打到这些新 id。

没有第二步，dsh 的组合模型会断：`dsh-base` insert 出一堆行，profile / home / `--patch` 按 id 改它们——全在同一层 Include 的兄弟 patch 列表里。上游若只在循环开始前建一次 map，新行是隐形的。

命中失败只 warn、跳过，不会抛。dump-config 把「patch 打不中」打到 stderr。要 fail loud 的是「列出的 bundle 根本不是 bundle」，那是 `loadProfile` 的事，不是 patch 函数的事。

**不跨 include 边界。** 外层列表改不了子 Include 文件里的 id。这就是为什么用户 overlay 必须叠在同一 Include 上，而不是再套一层文件却指望 id 穿透。

## Include 的 journal 对账与持久化

Include 的激活没有事务性重放：`vendor/loader/src/config/entry.ts` 的 detached `Entry.init()` 由完成观察者处理两种结局，fiber 保留激活错误供显式审计。写入持久化则采用 **同步 journal + 异步对账写队列**：`EntryTree.commit(change)`（`vendor/include/src/index.ts`）在每次树侧变更或 `internal/commit` 保存时同步把增量记入 `journal`（`vendor/include/src/journal.ts`）并唤醒单循环 `_drain()`；`_read()` 与 `_write()` 通过 `reconcile` 按磁盘最新文件对账（冲突字段以文件为准并报错，patch 拥有字段与插入行路由给父 Include），`_writeText` 对瞬时 `EACCES`/`EBUSY`/`EPERM` rename 失败做有界重试，`flush()` / `refresh()` / `stop()` 会在尚有未落盘变更时拒绝并返回 `persistenceError`（`vendor/README.md` **P6**）。HMR 的模块替换与配置刷新由产品侧 `packages/boot/hmr` 的操作队列串行（见 [`../plugin-system/composition/03-user-patch-hmr.md`](../../plugin-system/composition/03-user-patch-hmr.md)）。

## 和 composition 专题的分工

profile / bundle 层顺序、`$DSH_HOME` 布局在 [`../plugin-system/composition/00-map.md`](../../plugin-system/composition/00-map.md)；`boot()` 时序和 dump 保真在 [`../plugin-system/composition/01-boot-sequence.md`](../../plugin-system/composition/01-boot-sequence.md)、[`../plugin-system/composition/02-dump-and-boot-fidelity.md`](../../plugin-system/composition/02-dump-and-boot-fidelity.md)。本篇只回答：那几层 patch **为什么能叠在同一套算法上**，以及 `!!js` 何时变成值。
