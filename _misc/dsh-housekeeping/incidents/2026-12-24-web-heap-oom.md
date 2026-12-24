# 2026-12-24 · 全局 Web V8 堆 OOM 崩溃（洪水积压的新终局形态）

## 现象

- 第 7 号实例（walk-memo + hinted fast-path 双热补丁生效中）于 12-24 **13:46 猝死**，寿命 5h32m。输出尾部为 V8 崩溃实录：
  ```text
  Mark-Compact 4084.7 (4107.5) -> 4080.7 (4108.0) MB ... allocation failure
  FATAL ERROR: Ineffective mark-compacts near heap limit Allocation failed - JavaScript heap out of memory
  ```
- 死前状态：积压 69,701（逼近历史纪录 78,299）、应答 2s（仍在服务）、堆 4.1GB。死亡前后机器处于**史上最重战役**（load 15 分钟均值 52.8，四大 ai_dsh_* 项目同跑）。
- 机器侧佐证：13:02 系统级 jetsam 压力日志（Chrome/iCal/iterm2 等多进程被标记内存压力）；`JetsamEvent-2026-12-24-125228.ips` 留档。

## 根因

- 洪水积压的每笔回执都持有内存（头部对象、promise 链）→ **堆随积压单调上涨**。
- 本机 Node 默认 V8 堆上限 ~4.1GB：积压 69.7k 时堆触顶，Mark-Compact 反复无效 → `FATAL ERROR` abort。
- 这是洪水楔死系列的**新终局形态**：既往实例楔死后被人工终止，未活到堆触顶；本例在持续洪水中活到了天花板。**堆 OOM 与"队列无界"同根**——队列无界（结构边界）+ 每笔回执持内存 = 积压即内存积压。

## 处置

- **已做（启动参数级缓解，零代码改动）**：`NODE_OPTIONS=--max-old-space-size=8192` 加入重启标准命令（[`../dsh-global-launch.md`](../dsh-global-launch.md) 第一节），堆上限 4GB → 8GB。
- **首次实战救场（12-24 14:07-14:27，重启后 19-38 分钟）**：新实例遭遇同级洪水（积压冲至 77,578），堆涨至 **4,801 MB——越过旧死亡点 4.1GB 后存活**；战役退潮后 20 分钟内积压 77.6k → 34.4k（~2,150/分钟，hinted 加速的排空）、堆回落 3.2GB、应答 5.9s → 2.3s。旧天花板下同场景必死。
- **恢复（revert）**：从启动命令中移除 `NODE_OPTIONS=--max-old-space-size=8192` 即回默认 4.1GB 上限（不建议；除非 32GB 机器出现内存挤占）。
- **丢弃条件**：会话存储迁移 SQLite 后端（id 查询变 B-tree 查找，洪水源头消失）后自然失去意义。

## 状态

- 缓解生效（实证一次救场）。**天花板不是根治**：若战役持续数小时以上，堆仍可能涨到 8GB——真正的根治是队列有界化/负载卸载 + 会话头读取有界化（结构项，与洪水楔死系列共用的根治清单）。观察指标：`node ~/.dsh/dsh-inspect.mjs` 的 heapUsed_MB 长期 >6GB 时应主动重启换新实例（预防性），不必等 OOM。
