# 打包：bundle 与 profile 的二分

## 一句话

交付单位是 **bundle**，不是「插件包」。一个 npm 包要成为可交付的插件，必须在 `package.json` 里用 `dsh.bundle` 声明自己贡献哪一层配置；没有这声明的包在 CLI 通道（`dsh plugin`）会装成普通依赖并警告；应用内通道（Plugins 页 / `plugin_manager`）以 `not-bundle` 拒绝并回滚 `package.json` 与 lockfile。

「Nothing is both」是产品文档的原话（`docs/user/develop/basic/publish.md`）：bundle 回答「这个包贡献什么」，profile 回答「这台机器上的这次启动由哪些 bundle 按什么顺序组成」。这是**角色分工，不是 JSON 层面的排他**——一个 `package.json` 理论上可以同时写两个键，但 DSH 只从 profile 目录读 `dsh.profile`、只从依赖里读 `dsh.bundle`，两个角色不会互相替代。作者不该发布 profile，用户也不该手写 profile manifest。

## 两个 manifest，两个问题

![bundle 与 profile 的二分](./figures/bundle-vs-profile.svg)

| 清单 | 键 | 回答的问题 | 类型真源 |
|------|----|------------|----------|
| bundle | `dsh.bundle.patch` | 这个包贡献哪一层配置？ | `packages/util/package-manifest/src/types.ts:75` |
| profile | `dsh.profile.bundles` | 这台机器上的这次启动由哪些 bundle 按什么顺序组成？ | `packages/util/package-manifest/src/types.ts:83` |

`patch` 是 `string | string[]`：一个文件，或一份**有序**文件列表，逐个相对包根解析，作为一个层顺次应用（`types.ts:75`；同接口另有筛选宿主的 `platforms` `:73` 与决定默认展示的 `listedByDefault` `:77`）。文档给的例子是两个文件合成一层（`base.patch.yml` 加 `web.patch.yml`）；层内顺序由声明给出，不靠目录遍历。

`bundles` 是**有序**名字列表，用安装后的包名（`types.ts:83`）。顺序即层顺序，后面改顺序会改配置优先级，见 [`06-update-and-stop.md`](./06-update-and-stop.md)。

`dsh` 键下还有第三个角色 `dsh.client`（`types.ts:87-100`），声明客户端模块的平台、注入、`immediately` 与非基线 `external`（`:99`）。它不改变上面的二分：客户端包仍是包，仍然通过某个 bundle 的行进入组合。

## 准入声明写在哪

每个包的 `engines` 里可以声明 `dsh` 范围（`packages/util/package-manifest/src/types.ts:61`）。安装与启动都用它做准入，判定在 `packages/boot/app-boot/src/plugin-compatibility.ts:87` 的 `evaluatePluginCompatibility`，**不导入插件代码**就能得出结果。

规则只有三条，但都容易踩：

1. **自带的 `engines.dsh` 独占判定**，此时完全不看 `peerDependencies`（`:57-61`）。
2. 没有 `engines.dsh` 时，逐个检查名字为 `@deepseek-ai/dsh` 或 `@deepseek-ai/dsh-*` 的 peer 范围（`:62`–`:73`）。peer 上的 `workspace:^` / `workspace:~` / `workspace:*` 视为等于当前运行时版本。
3. **空串与非法范围一律算不满足**；`engines.dsh` 里写 `workspace:` 也非法（`:51`–`:53`）。预发布版本参与匹配。

`engines.dsh` 是唯一的范围声明，没有第二个放宽写法。运行期的精确豁免走 `compatibility.json`（[`03-installation.md`](./03-installation.md)），那是「拒绝之后的人工例外」，不是让插件自己声明更宽的适用范围。

## 三种交付形态，三种信任代价

同一个包可以走三条路到达用户，区别不在包内容，而在**谁能批准它执行代码**：

| 形态 | 安装期发生什么 | 构建批准 | 适合 |
|------|----------------|----------|------|
| npm 预构建 | 解包 | 发布物已构建，通常不需要 | `lib/` 在 `pnpm publish` 时已构建 |
| tarball（`pnpm pack`） | 解包 | 同上 | 不分发到 registry |
| git 地址 | **取源码**，再跑 `prepare` | 用户必须在 `allowBuilds` 里放行 | 内部分发、带构建步骤的包 |

构建批准不是 git 通道专属：pnpm ≥10 对**任何**声明了构建脚本的依赖都要一行 `allowBuilds` 决定，只是 git 通道必然有 `prepare`，所以必然命中。`plugin_manager` 把未决的脚本以 `pendingBuilds` 暴露出来，批准后写进 profile 的 `pnpm-workspace.yaml`（`packages/boot/plugin-manager/src/build-approval.ts`）。

git 这条路的两个前提是一对：

- **作者**必须提供自包含的 `prepare` 脚本，从 `src/` 直接产出发布入口，不能假设存在同仓 monorepo 检出或 dev-only 上下文。
- **用户**必须显式允许构建。pnpm ≥10 会拒绝运行 git 依赖的 `prepare`，第一次 `add` 失败，`dsh` 指出去 profile 的 `pnpm-workspace.yaml` 补 `allowBuilds` 再重跑。

这个允许是「安装期在本机执行该包代码」的授权，**不属于任何 sandbox 的范围**。所以配套建议是钉 commit（`github:you/hello-plugin#<sha>`），或干脆发预构建产物绕开这条路。插件管理器的构建批准是同一条边界的另一个入口，见 [`03-installation.md`](./03-installation.md)。

## 身份与命名

产品的包名是 `@deepseek-ai/dsh-<name>`。实验身份的命名策略则是为了避免毕业重命名：**所有新设实验包均省略 `experimental-` 前缀**，登记在按目录映射的无前缀例外表（`scripts/experimental-package-policy.ts:8`–`:30` 的 21 条 `EXPERIMENTAL_PACKAGE_NAME_EXCEPTIONS`），使未来迁出实验区时 npm 包名保持不变；旧前缀 `@deepseek-ai/dsh-experimental-`（`EXPERIMENTAL_PACKAGE_NAME_PREFIX`）仅保留给历史遗留包清单（`:36`–`:79` 的 42 条 `LEGACY_PREFIXED_EXPERIMENTAL_PACKAGE_DIRECTORIES`，且不再增长），二者共同由判据函数 `isExperimentalPackageName`（`:87`–`:89`）识别。实验身份与「是否随装出货」相互独立，见 [`experimental/00-map.md`](../../experimental/00-map.md)。

官方插件的图标走 [`dsh-official-plugin-artwork`](../../../.agents/skills/dsh-official-plugin-artwork/SKILL.md)，属于打包面的一部分，但不在本页展开。

## 本页的边界

仓库自己的发布序列（版本号顺序、发布通道、制品集合）是另一套流程，不属于插件生命周期；需要时看 [`_dsh_plugin_agent_ready_development/03-dsh-sdlc-reference/11-release-sequences-and-publish-lanes.md`](../../../_dsh_plugin_agent_ready_development/03-dsh-sdlc-reference/11-release-sequences-and-publish-lanes.md)。本页只写到「包作为交付单位成立」为止。

下一段：[`02-distribution.md`](./02-distribution.md)。
