# 更新与启停：变化怎么落到运行中的树

## 一句话

运行期的程序化改组合只有两条路，而且它们写**不同文件**、有**不同优先级后果**：改 bundle 选择写 `package.json` 的有序列表，改单行开关写 `cordis.patch.yml` 的 `disabled`。把两者混为一谈，是插件管理面最容易出错的地方。第三条路是手改这两个文件，它不产生新的语义——只是由 HMR 或下一次启动把文件兑现。

## 行级启停：只改一个字段

`setPluginEnabled`（`packages/boot/plugin-manager/src/index.ts`）改的是单个 entry 行，规则三条：

1. 在 profile 的 `cordis.patch.yml` 里定位**最后一条匹配**的 override。匹配用 entry id，加上任何模块名断言。
2. 只改 `disabled` 这一个字段。
3. 如果一条 override 只剩 `id` 与 `disabled`，而 bundle 层加剩余 patch 已经给出用户想要的状态，**这条 override 会被删掉**，也不再追加。

第 3 条决定了这个文件的性质：`cordis.patch.yml` 只记录「与 bundle 层之间的偏离」。用户把一个出厂开启的行关掉，文件里出现一条 override；再打开回去，override 消失，文件回到干净状态。

比较时**排除 home 层与命令行 patch**——它们排在 profile patch 之后，优先级更高，不参与「profile 该记录什么」的判定。

## bundle 级启停：改的是顺序

bundle 开关（`setBundleEnabled`，`packages/boot/plugin-manager/src/index.ts`）改的是 `package.json` 里 `dsh.profile.bundles` 的**有序**列表：

- **关掉只取消选择，不删依赖。** 包还在，随时可以再打开。
- **打开是追加到末尾。** 于是它会排在已有 bundle 之后，**可能改变配置优先级**——同一个 entry id 被两层都配置时，后者的整份替换生效。
- 安装一个新 bundle 默认就是启用，同样追加到末尾。

这条「追加即降级」是 bundle 开关唯一的非直觉后果。它不出现在任何 UI 的显式提示里，只在行为上成立。

## 更新：先移除，再安装（含失败回装）

没有「就地热升级」。显式更新入口 `updateBundle(name, version, options)`（`packages/boot/plugin-manager/src/index.ts`；是否允许更新由 `BundleInfo.update?: 'registry' | 'git'` 标出）把一次更新拆成**两段独立 profile 操作**（先按当前选择移除旧包，再安装带 `expected: { name, version }` 校验的目标包；包名或版本不符会在加载前以 `unexpected-package` 拒绝）：

| 情形 | 结果 |
|------|------|
| 有 HMR，包在运行中 | 先 `removeBundle`（插件先停），再 `installBundle`（校验 `expected`，选择保留）；成功后落到 `dsh.profile.bundles` **末尾** |
| 无 HMR，包已跑过 | 跳过移除直接覆盖安装，报告 `restart-required` |
| 移除后新版本安装/校验/激活失败或取消 | 若新包已进 `enable` 阶段则先移除它，再按精确版本或原 Git spec **无取消重装旧版本**并随 `{ result, restore }` 返回 |
| 旧版本重装本身失败（如离线、需新 build 审批） | 包停留在未安装或待修状态 |

对手动「移除后重装」而言，仍没有事务回滚；只有在显式调用 `updateBundle` 且启用 HMR 时，才会在新版本失败后尽力按精确旧版重装。而在安装新包前，若是 Git 更新则会先做只读连通性检查，不可达则根本不动已装版本。

`installBundle` 里那条 HMR 特判就是必须先移除的原因：装了 `hmr` 时，同名包已存在会直接判 `already-installed`（`packages/boot/plugin-manager/src/index.ts` 的注释「With HMR, an installed package is removed before another version is installed, so its plugins stop first」）；没有 HMR 就没有这条限制，代价是需要重启。

![运行期三层同步](./figures/06-three-sync.svg)

## 一条串行队列

运行期的写入不并发。模块热替换与 profile 配置重载共用同一条串行队列 `runExclusive`（`packages/boot/hmr/src/index.ts`），文件监视统一走 `watchConfig`（同一队列，重复路径抛错，watcher 失败只记日志不致命）。

插件管理器的写路径从这条队列过（`packages/boot/plugin-manager/src/index.ts` 的 `change()`），配置编辑器也一样（`packages/boot/config-editor/src/index.ts` 的 `edit()`）。**包操作在队列之外**——pnpm 是长任务，把它塞进配置队列会让热更新停摆。

于是运行期有三层同步，其中配置写入同时受 profile 写锁与 HMR 队列约束：

| 层 | 机制 | 谁在里面 |
|----|------|----------|
| 包操作 | profile 写锁（`lockWaitMs` 默认 120000ms） | 安装、移除、pnpm |
| 配置写入 | `hmr.runExclusive` 串行队列；配置编辑器与行开关另取 profile 写锁（默认 2s） | 配置编辑器、行开关、patch 重载、模块热替换 |
| 树内变更 | effect 撤销与 fiber 重载 | 插件自己的注册与监听 |

## 配置重载的失败策略

`recomposeProfile`（`packages/boot/app-boot/src/index.ts` 内，HMR经 `hmr.reconcileProfile` 调用）的原则是**只对新引入的失败大声**：

- 本次刷新**新引入**的失活条目 → 抛错。
- 启动时就存在的失败 → 逐条 warning，返回给调用方，不打断进程。
- 在 `entry.update()` 被调用前，解析、组合或预检失败不会应用候选；调用前临时停下的行会尝试恢复。进入 `entry.update()` 后，Loader 开始应用新配置；若 update 或随后的激活检查失败，调用方可能收到错误，但机制不承诺把整棵树、磁盘文件或插件外部副作用全局回滚。状态细分见 [`composition/03`](../composition/03-user-patch-hmr.md)。

成功后 `emit('app-boot/config-reload')`，事件不带 diff 也不带解析后的配置。机制细节见 [`composition/03`](../composition/03-user-patch-hmr.md)。

## startup-only 面的限制

`headless`、`sdk`、`acp` 在 `dsh-base` 之上显式把 `hmr` 行设为 `disabled: true`（[`00-map`](./00-map.md) 的分叉表）；`sdk-preset` 则在 `dsh-sdk-app` 之上重新恢复了 `hmr` 的实时重载（`!ctx.get('profileContext')`），并与 Web 一样挂载全部 5 个 shipped preset，不属于 startup-only 面。此外，两个不叠 `dsh-base` 的独立（standalone）profile——`sdk-minimal`（`@deepseek-ai/dsh-sdk-minimal`）与 `cua-mcp`（`@deepseek-ai/dsh-cua-mcp`）——组合树里根本没有 `hmr` 行，同样按启动期生效运行。

在这些不运行 `hmr` 的面上：

- 改配置只在下一次启动生效。
- 移除正在运行的包不被允许——它撑起了当前进程；要用 `dsh plugin` 在进程外改。
- 更新一律需要重启。

这不是缺陷，而是这类 startup-only / 独立表面的有意边界：一次启动对应固定的单次任务或 stdio 协议服务，不维护运行期树热重载。

## 本页的边界

「变化之后树里发生了什么」是 Cordis 的 effect 语义，见 [`two-tree-runtime/framework/01`](../../two-tree-runtime/framework/01-cordis-primitives-and-source-ownership.md)。本页只管「谁写的、写到哪、什么时候生效」。

下一段：[`07-卸载与数据留存.md`](./07-uninstallation-and-retention.md)。
