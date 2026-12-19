# waterfall 与事件合同

> **为什么单独有这一页**：DSH 里几乎所有「可插拔政策」——审批拦不拦、工具执行怎么包装、请求错误要不要重试——都挂在 Cordis 的 `waterfall` 事件链上。新手写的中间件最常犯两类错：一是只为了打日志或改参数，却忘了调用 `next()` 把整条链路静默短路；二是搞混 `waterfall` 与 `serial` 的行为差异（比如拿 `agent/turn-stopping` 和 `agent/pre-step` 当成同一种语义）。本页先把 `waterfall` 的套娃算法和具体事件契约对照展开，写出安全的事件监听就不会盲猜。
>
> 源码核验入口：`vendor/cordis/src/events.ts` `EventsService.waterfall`、`packages/core/agent-loop/src/agent.ts`、`packages/core/agent/src/runtime-types.ts`。

## 框架算法

![waterfall 把监听器包在 inner 外面](./figures/waterfall-compose.svg)

精简后的实现就是：

```text
cbs   = 过滤后的监听器（登记顺序；prepend 的在更前面）
inner = 调用方传入的最后一个参数（内建行为）
dispatch = () => {
  cb = cbs.shift(); if (!cb) return inner()
  单次哨兵 next = () => dispatch()   // 同跳重复调 next() 抛 Error('next() called multiple times')
  return Reflect.apply(cb, thisArg, [...args, next])
}
```

所以：

1. **先登记的普通监听器更靠外**，后登记的更靠近 inner。`prepend: true` 再往外一层。
2. **不调用 `next()`，inner 也不跑。** 这是 veto，不是「我观察完了」。
3. **返回值是最外层监听器的返回值。** 想改结果：`return other`，或 `const r = next(); return wrap(r)`。调用 `next()` 却丢掉返回值，等于把下游的决定扔了。
4. **waterfall 自己不 await。** primer 表里 Awaited = No 指框架。监听器可以 `async`，那时返回 Promise，由**调用方** await。`agent/pre-step` 的 loop 就是 `await this.dispatch.waterfall(...)`。

`dispatch` 每一跳现地构造一个带单次哨兵的 `next` 并 `shift` 下一个 callback；同一监听器内重复调用 `next()` 会直接抛 `'next() called multiple times'`（`vendor/cordis/src/events.ts:246-261`），也不存在向后重入。

## 和 serial / emit 的差别

| | waterfall | serial | emit |
|--|-----------|--------|------|
| 监听器签名 | `(...args, next)` | `(...args)` | `(...args)` |
| 框架是否 await | 否 | 是，按序 | 否 |
| 怎么停下游 | 不调用 `next()` | 返回 `isBailed` 值 | 不停 |
| 内建行为 | 调用方传入的 inner `next` | 没有 | 没有 |

`isBailed(value)`：`value` 不是 `null` / `false` / `undefined` 就算 bail。serial 用这个提前结束。waterfall **不用** isBailed；停不停只看你调没调 `next()`。

`parallel` 是 `Promise.allSettled`，谁失败都收到，最后抛出 `AggregateError`。`bail` 是 serial 的同步版。

两条同样影响事件监听器的运行期契约（`vendor/README.md` **U4**，详见 `docs/upgrade-guide/v0.2.3-alpha.3/cordis-emit-error-isolation/guide.md` 与 `docs/upgrade-guide/v0.2.3-alpha.3/cordis-listener-removal-snapshot/guide.md`）：

- **`ctx.emit()` 错误隔离**：`ctx.emit()` 会依次跑完所有剩余监听器，若任一监听器同步抛出，最终汇总为一个 `AggregateError`（消息为 `one or more listeners of event "<name>" failed`，`.errors` 按监听器顺序保存各次抛出值），不再在首次抛出时短路后续监听器；若监听器返回 Promise 并 reject，其 rejection 由该监听器的 logger 以 error 级别记录，不会逃逸成进程级 `unhandledRejection`（`ctx.parallel()` 复用同一 `AggregateError` 构造）。
- **活跃派发期间的监听器移除即时生效**：`ctx.on()` 的 disposer 会把对应 hook 标记为 `removed`；同一派发尚未轮到的监听器一旦被注销（或其所属 fiber 卸载），`emit` / `parallel` / `serial` / `bail` / `waterfall` / `ctx.events.dispatch()` 都会直接跳过它（`waterfall` 链自动续传给下一个监听器，`internal/update` 亦委托给 `next`）。派发期间新注册的监听器仍等到下一次派发才生效。

## dsh：pre-step vs turn-stopping

![pre-step 是 waterfall，turn-stopping 是 serial](./figures/pre-step-chain.svg)

`Agent` 事件在 `dsh-agent` 里声明合并。loop 通过 `dispatch.waterfall` / `dispatch.serial` 发出去，`thisArg` 是 `scopeTarget(agent, agent)`，所以 scoped 监听器只接到自己的 agent。

### `agent/pre-step`

loop 的 `preStep()`：

1. `inbox.claim(target, position.turn)`、`this.model.current()`、`ToolStep.capture(this.loopCtx.tools, this)`（`packages/core/agent-loop/src/agent.ts`）
2. `systemPrompt.assemble({ ...assembleContextFor(this, signal), modelSelection: selection, toolSet })`
3. `waterfall('agent/pre-step', { messages: claimed, ...position, signal, modelSelection: selection }, inner)`

`inner` 默认通过 `this.runtimeContext.project(sections)` 投影 context，并返回 `{ kind: 'enter', messages: context === undefined ? claimed : [...claimed, context] }`。

监听器两种合法做法：

- 合作：改 `messages`（或等 `next()` 再包一层），然后 `return next()`。
- 决策：直接 `return { kind: 'reject' }`，不调 `next()`。模型请求不会发生。

loop 看到 `reject`，或**第一个 step** 的 enter 消息长度为 0：关掉一个不含 step 的持久 turn。`turn/start` 已经写入 log，最后仍有 `turn/end`，因此没有发起模型请求的尝试也可从日志重建。

只想观察、不拥有决策的监听器必须 `next()`。否则你把整条链（含 inner 的默认 enter）否决了。

### `agent/turn-stopping`

一轮已有结束原因、且 `inbox.nextStep` 为空时，loop 才 `serial('agent/turn-stopping', { turn, signal })`。

没有 `next`，监听器按登记顺序 await，声明返回 `Promise<void> | void`。监听器若调用 `agent.steer()`，驱动会在 serial 链结束后重读 `inbox.nextStep` 并继续下一 step；inbox 仍为空才写 `turn/end`。

不要依赖 Cordis `serial` 的通用 bail 返回值：该事件的公开返回类型是 void。把它写成 `async (_, next) => next()` 也会因没有 `next` 参数而出错。

### 同家族的 waterfall

这些才和 pre-step 同类：`agent/request`、`llm/stream`、`tools/pre-execute`、`tools/execute`、`tools/post-execute`。管道细节在 [`../tools-prompt-llm/00-map.md`](../../tools-prompt-llm/00-map.md)。

## 声明合同

新事件要在 JSDoc 写 `@mode`。生成目录会核对声明和派发点。模式写错，类型上还能编过，运行时则会用错方法（waterfall 当 emit 派，监听器多出来的 `next` 变成普通参数）。

`internal/update`、`internal/config`、`internal/get`、`internal/set` 也是 waterfall。Loader 的 `!!js` 插值就挂在 `internal/config` 上。
