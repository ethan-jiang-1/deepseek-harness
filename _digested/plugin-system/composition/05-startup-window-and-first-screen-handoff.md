# 启动窗口与首屏交接

## 一句话

一次 `dsh --profile <name>` 是六段固定流水线：**launcher 准备 → profile 解析 → 叠层 → 准入 → 挂树 → 结算与就绪**，之后才由 app 面接管首屏。插件代码从第 5 段才出现，所以「启动时做点什么」不是找钩子，而是**认准自己落在哪一段**：每段能做的事不同，做错位置的代码不会报错，只会被静默丢弃或让整棵树起不来。

## 六段流水线

![启动流水线与作者窗口](./figures/05-startup-pipeline.svg)

| 段 | 谁执行 | 产物 | 插件在这段能做什么 |
|---|---|---|---|
| 1 launcher 准备 | `runProfile` | 进程环境、代理、profile 目录、根配置 | 不能。此时还没有 `ctx` |
| 2 profile 解析 | `loadProfile` / `loadProfileDirectory` | 有序 bundle 列表 + 层文件路径 | 不能，但**你的 bundle 名在这一段被解析** |
| 3 叠层 | `composeEntries` → `applyEntryPatches` | 一份展平的 entry 列表 | 只能通过 patch 文件参与：插入行、改默认值 |
| 4 准入 | bundle 级 + 行级 | 被跳过的 bundle、被 detached 的行 | 不能，但你的 `engines.dsh` 在这一段决定生死 |
| 5 挂树 | Loader + fiber | `ctx` 服务、监听器、子插件 | **能**：`apply` 从这里开始运行 |
| 6 结算与就绪 | `auditStartupEntries` → `appReady` | 失败诊断、就绪信号 | **能**：在 `appReady` 之后做首屏/会话/workspace |

两个入口函数：`runProfile`（`apps/cli/src/profile-boot.ts`）与 `boot`（`packages/boot/app-boot/src/index.ts`）。前者管第 1–3 段与进程生命周期，后者管第 4–6 段。

## 叠层的三个硬事实

1. **根配置文件每次启动都被重写成空列表。** `apps/cli/src/profile-boot.ts` 的 `PROFILE_ROOT_CONFIG` 在 `prepareProfile` 与 `composeProfile` 两次写盘——确保根层永远从空列表叠起，避免历史版本残余或外部改动导致下次启动重复挂载（现行 Include 通过 `commit(change)` 将变更写入 parent Include/journal，根 Include 的父树是内存 Loader，不再把整棵展开树回写 `cordis.yml`）。
2. **层序固定，且只展平一次**：bundle patches（按 `dsh.profile.bundles` 顺序）→ profile patch → home patch → `--patch`。后层压前层。
3. **`insert` 加行，裸 `id` 是 override target**。打不中目标的 patch 只 warn，bundle 仍在 roster 里——「装了但没生效」最常见的成因。

## 两道准入与挂树失败

这两段的机制正文在 [`04-startup.md`](../lifecycle/04-startup.md)，这里只记对「窗口」的影响：

- **bundle 级失败 = 整包跳过**，选择不变，记入 `skippedBundles`。作者看不到自己的行，也不会有运行时错误。
- **行级只有兼容冲突才被拒**（`denial` 在 `packages/boot/app-boot/src/compatibility-preflight.ts` 的 `prepareProfileEntries`），其它失败留给 Loader 诊断；`prepareProfilePatches` 在空根之上应用组合后的插入 patch。
- **optional 行失败只是警告，required 行失败停止启动**；`apply()` 返回 Promise 之外的游离异步是**致命**，与 entry id 无关。

## 就绪：`appReady` 是分界线

`appReady` 由 launcher 经 `provideCmdline({ ready })` 提供（`packages/boot/cmdline/src/index.ts`），`runProfile` 在根 fiber `ACTIVE` 且 loader 在场时提交。它是两件事的门槛：

- HMR 拿不到它就抛 `Profile HMR requires application readiness`，不挂 watcher（`packages/boot/hmr/src/index.ts`）。
- app 面（如首屏、欢迎页）把它当作「树已经稳定」的信号。

**它不保证任何具体 optional 行已激活**——只保证结算已经做完。

## 首屏交接：五步，每步都有失败信号

![首屏交接五步](./figures/05-first-screen-chain.svg)

| 步 | 谁做 | 机制 | 失败信号 |
|---|---|---|---|
| 1 打印入口 | `web-app` + `authentication-token` | `announceReady`（`packages/bundle/web-app/src/index.ts`）发出 `webserver/entry-url`，由 `packages/host/authentication-token/src/index.ts` 调用 `BrowserAuth.authenticatedUrl`（`packages/host/authentication-token/src/browser-auth.ts`）把 launch token 拼进 URL 后打印 | 没有 token 的请求下面一步就 401 |
| 2 token 换 cookie | `connection` 的 `authorizeIndex` | `BrowserAuth.authorizeIndex`（`packages/host/authentication-token/src/browser-auth.ts`）：单 token、GET、路径 `/`、authority 合法 → **303 + `set-cookie: dsh-auth-<authority>`** | token 错/多值 → 401（校验未就绪 → 503） |
| 3 发 HTML | `frontend-static` + `webserver` | HTTP 回退路由先过 `connection` 认证（`packages/host/frontend-static/src/index.ts`），再经 `WebServer.renderIndex`（`packages/host/webserver/src/index.ts`）：先渲染结构化注入行，再跑原始 tap | 缺路径 404、越界 403、非 GET/HEAD 405 |
| 4 注入启动图 | `client-modules` | `bootInjections`（`packages/client/modules/src/index.ts`）把 entry 图写成 `global` 注入行 `globalThis.__DSH_BOOT__`（行种类 `IndexInjection` 见 `packages/host/webserver/src/injections.ts`） | client 侧直接报 `window.__DSH_BOOT__ is missing or not an object` |
| 5 client 两段式启动 | `dsh-client-web` | `AppWebEntry.run()` 与 `moduleLoader.create`（`packages/client/web/src/boot.ts`、`packages/client/web/README.md`）：模块段 → 插件段 → **每个 entry 激活后**才把 DOM 交给 UI 渲染器；浏览器侧的六步与失败面见 [`../../two-tree-runtime/client/tree/03-browser-boot-and-first-render-handoff.md`](../../two-tree-runtime/client/tree/03-browser-boot-and-first-render-handoff.md) | 任一 entry 导入失败或停在非活跃态 → 聚合错误，**整页停在 boot page** |

这条链的设计判断值得记住：**认证在 HTML 之前**，所以未认证请求拿不到任何页面骨架；**注入在渲染之中**，所以插件贡献的是结构化行而不是字符串拼接；**挂 UI 在全部 entry 激活之后**，所以「半个界面」不会出现——失败是全页可见的，不是静默缺失。

## 实测（隔离 `DSH_HOME`）

四个观测点（基于隔离 `DSH_HOME` 的本地工作树启动实测）：

| 观测 | 命令 | 结果 |
|---|---|---|
| 入口打印 | `pnpm dsh web --no-open --port 0` | `dsh web: http://127.0.0.1:53014/?token=…` |
| 未带 token | `curl -o /dev/null -w '%{http_code}' http://127.0.0.1:<port>/` | **401** |
| 带 token | `curl -D - -o /dev/null '<token url>'` | **303 See Other**、`location: ./`、`set-cookie: dsh-auth-<authority>=v1.…` |
| 带 cookie 抓 index | `curl -H 'Cookie: dsh-auth-…' http://127.0.0.1:<port>/` | **200**（37887 字节），`globalThis["__DSH_BOOT__"]` 出现 1 次（`__DSH_BOOT_READY__` 只在 worker 预览 carrier 注入，常规 web index 不含） |

另有一条与叠层有关：连续两次 `--dump-config` 的**输出与文件树零差异**，根 `cordis.yml` 的内容始终是注释加 `[]`——印证「每次启动重写为空列表」不是为了省事，而是为了让 Loader 的写回不累积。

## 四个窗口：作者真正能插入的地方

![作者四窗](./figures/05-author-windows.svg)

| 窗口 | 位置 | 能做 | 不能做 | 阻塞 readiness？ |
|---|---|---|---|---|
| **A 启动前** | `runProfile` 的 `prepare` | 装代理、快照环境、provide 启动上下文（`profileContext`、命令行） | 跑插件；读 Loader | 是（抛错即起不来） |
| **B 组合期** | 叠层与准入 | 用 patch 插入自己的行、改默认值、声明 `engines.dsh` | 改变已启用成员（要重启）；在运行时决定层 | 是（坏配置起不来） |
| **C 挂树期** | `apply(ctx, config)` | 注册服务/工具/监听、起子插件、`ctx.effect` 管生命周期 | 假定兄弟 optional 行已激活（顺序由 `inject` 决定，不是数组下标） | 否（optional 警告）/ 是（required） |
| **D 就绪后** | `appReady` 之后 | 首屏准备、workspace/session、一次性初始化 | 从宿主强选 UI；改 bundle 成员；绕过 token | 否，但做错会让用户看到空首屏 |

窗口 C 与 D 的分界是**本页最实用的一条**：想在启动时「主动做事」的代码几乎都该落在 D，因为落在 C 会拖慢就绪，而且拿不到「树已经稳定」这个前提。

## 硬限制（附失败信号）

| 想做的事 | 为什么不行 | 你会看到什么 |
|---|---|---|
| 在 launcher 里跑插件逻辑 | 那时没有 `ctx`，树还没挂 | 代码根本不执行，或 `ctx` 为 undefined |
| 用 home patch 给没装的包供行 | home 层能覆盖、不能供货 | `warning: N entry did not activate` + `ERR_MODULE_NOT_FOUND`，服务照常起 |
| 绕过 token 直接访问 | 认证在 HTML 之前 | 401；或 303 后没有 cookie，页面白屏 |
| 从宿主强选 UI 上的 session | 选中在 Client，Host 只 create/attach | 建了 session，界面仍是旧的那个 |
| 改 bundle 成员后期待即时生效 | 默认会热更新；仅包移动或模块比对失败时提示 restart required | 不是「永远旧组合」：按结果热重载或提示重启 |

## 反例：这样写会坏

| 写法 | 会看到什么 | 属于 |
|---|---|---|
| patch 里只写 `- id: my-row`，期待新增一行 | `--dump-config` 报 `patch: entry "my-row" not found`；bundle 仍在 roster，启动后行不存在、插件不跑 | 源码语义（`applyEntryPatches`） |
| 替换 `web-startup` 只解析自己关心的 flag | **不报错**：`--public-url` 被静默忽略，boot 仍打印 `http://127.0.0.1:…`；缺的是 TLS 与对外广告，不是"少个功能" | 实测验证 |
| 在 `apply` 里做长初始化后再准备首屏 | readiness 被推迟；HMR 侧拿不到 `appReady` 会抛 `Profile HMR requires application readiness` | 源码守卫（`packages/boot/hmr/src/index.ts`） |
| 未带 token 直接访问首页 | **401**，不是页面 | 实测验证 |

## 自证配方

```sh
# 1. 只看层，不启动
dsh --profile <name> --dump-config | sed -n '/== /p'

# 2. 真启动，看 stderr 有没有失活与跳过
DSH_HOME=$(mktemp -d) dsh --profile <name> --no-open --port 0 2>&1 | head -40

# 3. 首屏链：未带 token 应 401；带 token 应 303 并落 cookie
curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:<port>/
curl -s -D - -o /dev/null 'http://127.0.0.1:<port>/?token=<token>' | head -12

# 4. 注入是否到达：抓 index，找 __DSH_BOOT__
curl -s -b '<cookie>' http://127.0.0.1:<port>/ | grep -o '__DSH_BOOT__' | head -1
```

失败先看哪里：**层对不对看 dump；行活没活看 stderr；首屏看 401/303/注入标记**。三者顺序固定，别跳步。

## 本页的边界

层序与 patch 语义归 [`00-map.md`](./00-map.md)，patch 算法实现归 [`../../two-tree-runtime/framework/03-loader-include-and-javascript-expression-timing.md`](../../two-tree-runtime/framework/03-loader-include-and-javascript-expression-timing.md)，运行时重载归 [`03-user-patch-hmr.md`](./03-user-patch-hmr.md)；准入与失败矩阵归 [`../lifecycle/04-startup.md`](../lifecycle/04-startup.md)；首启与产品初始化归 [`../lifecycle/08-first-run-initialization.md`](../lifecycle/08-first-run-initialization.md)。本页只回答「什么时候能做什么」。
