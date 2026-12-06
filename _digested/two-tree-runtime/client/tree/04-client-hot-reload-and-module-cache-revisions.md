# 客户端热更新与模块缓存

> **为什么单独有这一页**：平时改完几行 `packages/client/` 的 TSX 组件，浏览器甚至不用整页刷新就能热替换进去——这并不是直接套用标准 Vite HMR，因为这里的插件由 Host 动态分发并挂载在 Cordis 客户端树上。如果不知道 Node 侧轮询与 SSE 推送怎么和浏览器侧的 `rebuilt()`、内容哈希与缓存修订衔接，一旦热更新没生效或缓存卡旧版本，就根本无从下手排查。本页把这条横跨 Node 与浏览器的客户端 HMR 链路分成两半讲清。
>
> 核验入口：[`docs/subsystems/client-modules.md`](../../../../docs/subsystems/client-modules.md) 的模块注册表一节、[`packages/client/hmr/README.md`](../../../../packages/client/hmr/README.md)、[`packages/client/hmr/src/`](../../../../packages/client/hmr/src/)（`index.ts` / `client/index.ts` / `events.ts`）。

## 两半

| 半边 | 文件 | 做什么 |
|------|------|--------|
| Node 半边 | `packages/client/hmr/src/index.ts` | 对每个包的 stamped entry artifact 做 stat-poll（`pollIntervalMs` 默认 `500`），把既有图变化与重建通知经 `/plugins/events` 的 SSE 通道发给页面 |
| 浏览器半边 | `src/client/index.ts` | 订阅 SSE（shell 提供 `__DSH_TRANSPORT__.fetch` 时走它），收到 `rebuilt` 帧后驱动一次 swap |
| 共享帧 | `src/events.ts` | `graph` / `rebuilt` 两类帧与 endpoint 常量 |

## 一次 swap 的顺序

1. `rebuilt` 帧到达，controller 让旧模块失效，并在**旧 fiber 仍在服务**时预取该条目的单资源脚本。
2. 删掉注册表里的旧记录，重新 import。
3. 级联不用 HMR 记账：fiber 的 activation epoch 拼着它依赖的 service provider 的 uid，provider 的 fiber 一换，依赖方由 Cordis 自己重载。
4. 成功后改动立即生效、插件继续工作——代价是被替换插件里的 React state 会丢（`packages/client/hmr/README.md` 的「What a reload does」）。

## 缓存修订只有一个入口

`rebuilt(id)` 是「一份完成的 bundle 产物」进入图的唯一入口；mtime、ctime 与大小都没变就保留原图、不读 bundle。`onRebuilt` 只在 rev 真变时触发，`onGraphChanged` 是 pull 模型——listener 收到通知后自己重读 `graph`（`docs/subsystems/client-modules.md:170-202`、`:122`，生成自 `packages/client/modules/src/index.ts`）。

## 失败策略

下载失败时**旧插件继续跑**；一旦旧 fiber 已被拆掉，import 或激活失败**不会**回滚到上一份 bundle，失败直接显现在界面上。这条和 Cordis 的「卸载即撤销」一致：没有回头路，只有重试。

## 插件作者视角

- 被热替换会丢 React state：别把「用户正在编辑的草稿」只放在组件 local state 里。
- 你的 apply 必须可重入：依赖方随 provider 级联重载，注册要么走 `ctx.effect()` 自动撤销，要么会重复叠加。
- `pollIntervalMs` 只在开发期的 watch 链里有意义；生产构建不走这条链。
- 改了模块身份（`dsh.client.external`、包名、`./client` 导出）不是热更新能救的，要重启（[`../rules/02-client-dependencies-build-environment-and-package-registration.md`](../rules/02-client-dependencies-build-environment-and-package-registration.md)）。
