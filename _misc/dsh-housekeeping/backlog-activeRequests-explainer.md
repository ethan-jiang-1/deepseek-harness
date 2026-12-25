# 积压（activeRequests）说明：它是什么、为什么涨、数字怎么读

**定位**：全局 web 假死诊断的核心指标说明。`activeRequests` 是 Node.js libuv 的**在途文件操作计数**——本文解释它到底统计什么、每一条是什么、为什么涨、怎么解读数字。日常测量与假死处置手册见 [`dsh-global-launch.md`](../dsh-global-launch.md) 第九节。

## 一、它统计的是什么

web 进程的每一次文件操作（stat / readdir / readFile）分两步：

1. **磁盘执行**：操作交给 libuv 的线程池（本机 64 线程，`UV_THREADPOOL_SIZE=64`），由线程并行执行
2. **主线程确认**：磁盘完成后，操作的回执（结果 + 后续逻辑）必须回到 Node 的**主线程**逐条以 JavaScript 处理

`process._getActiveRequests()` 统计的是：**已发起、其主线程确认尚未完成**的操作数。每一条就是一个小的记账结构（操作结果 + 等待者的 promise 链），**不含任何用户数据**——会话内容、对话记录都在磁盘上，与这个计数无关。

## 二、它们从哪来

浏览器每次轮询/拉取会话数据，web 就发起一轮文件操作：

- `findLog`：定位会话日志（经 walk-memo + hinted 定点解析后 = 1-2 ops/次）
- `listArtifacts`（会话清单）：全树遍历（readdir 20 组 + 全部会话目录 + 逐文件 stat ≈ 数千 ops/次）
- 日志追加/读取

流入速率 = 连接数 × 轮询频率 × 每次请求的 ops 数。

## 三、为什么会积压

主线程（单线程）逐条处理回执，消化速率约每秒数百条。**流入 > 消化 → 无界队列单调上涨**：

- 战役期（load 40-80）：磁盘饱和，每个操作完成时间 ×10 → 消化速率暴跌 → 积压暴涨
- 平静期：磁盘空闲，消化 > 流入 → 积压排空

**积压条数 = 流入与消化速率差的累积**。队列无上限（libuv 来者不拒）——这是结构性边界，靠缓解栈压制。

## 四、怎么解读数字（本机实测标定，12-24/25 全天数据）

| activeRequests | 状态 | 应答延迟 |
| --- | --- | --- |
| 0-100 | 健康（空闲或轻度轮询） | 毫秒级 |
| 2,000-4,000 | 战役波峰（消化中） | 亚秒~秒级 |
| >10,000 | 洪水积压（流入>消化，持续爬升） | 秒级 |
| >70,000 | 接近楔死区（历史楔死均在此量级终结或更糟） | 8 秒超时 |

堆内存与积压同向上涨（每笔回执持有内存）：积压 6-7 万时堆 ~4GB 触 V8 默认上限 → OOM 崩溃（见 [`incidents/2026-12-24-web-heap-oom.md`](./incidents/2026-12-24-web-heap-oom.md)）。堆上限已提至 8GB（`NODE_OPTIONS`，12-24 起）。

## 五、怎么测

```sh
node ~/.dsh/dsh-inspect.mjs   # 输出 activeRequests / heap / rss / eventLoopLag
```

（脚本经 web 的 inspector 9230 端口问进程，只读无副作用。）

## 六、异常时的处置顺序

1. 先看机器负载与战役（`uptime`；load >40 = 战役重载段，磁盘饱和）—— 战役是放大器：同样的流入，饱和磁盘下消化速率 ×0.1
2. 积压在涨且战役在跑 → 关闭浏览器 DSH 标签（断流入源）→ 排空 → 重开
3. 排空后战役又灌满 → 清单 TTL 缓存提案（proposed/）落地可断循环
4. 堆 >6GB 持续 → 预防性重启（不等 OOM，见 incidents/2026-12-24-web-heap-oom）

## 关联文档

- 假死处置主手册：[`dsh-global-launch.md`](../dsh-global-launch.md) 第九节
- 洪水机制定性：[`incidents/2026-12-24-listing-traversal-self-flood.md`](./incidents/2026-12-24-listing-traversal-self-flood.md)
- 堆 OOM：[`incidents/2026-12-24-web-heap-oom.md`](./incidents/2026-12-24-web-heap-oom.md)
- 洪水复发系列：[`incidents/2026-12-21-flood-wedge-recurrence.md`](./incidents/2026-12-21-flood-wedge-recurrence.md)
- agy 池卡死：[`incidents/2026-12-23-agy-pool-draining.md`](./incidents/2026-12-23-agy-pool-draining.md)
