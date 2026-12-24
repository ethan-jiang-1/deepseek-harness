# 2026-12-23 · 全局安装版 `session-persistence-jsonl` hinted fast-path 热补丁

- **目标与版本**：`~/.nvm/versions/node/v24.23.0/lib/node_modules/@deepseek-ai/dsh/node_modules/@deepseek-ai/dsh-session-persistence-jsonl/lib/index.js`，包版本 **0.3.0-rc.4**（全局 dsh 0.3.0-rc.4）。本文件在 12-22 已含 walk-memo 热补丁（见 [`2026-12-22-global-lib-walk-memo-hot-patch/`](./2026-12-22-global-lib-walk-memo-hot-patch/README.md)），本次在其上叠加 hinted fast-path（提交 `56053fdf410`）。
- **改动内容**：整文件替换为仓库新构建产物（walk-memo + hinted fast-path）。新文件 sha256 前 16 位 `caad1c7891aae3ad`；补丁前备份 sha256 前 16 位 `d407f61670ce884d`（= walk-memo 版，即上一轮热补丁产物，链条连续）。
- **补丁原文**：[`patches/2026-12-23-global-lib-hinted-fast-path.patch`](./patches/2026-12-23-global-lib-hinted-fast-path.patch)（28 行，unified diff，a=上一轮热补丁版 → b=本次版）。语义：新增 `findLogHints` 表（列表遍历 + 实体化双路登记 id→项目组）、`findLogWithHint` 定点探测（1-2 ops）、miss 回退全树。
- **机械验证**：diff 28 行全部映射到 hinted 符号（安装版已含 walk-memo，故 diff 不含其符号——链条连续性证明）；正向排练（备份+patch=现役）字节一致；反向 dry-run OK。
- **安全证据**：与 walk-memo 热补丁同流程——① 安装版路径独立进程冒烟 5/5（absent/实体化/提示命中/并发一致/缺席保持）；② 该包 24 文件 800 测试全过，新代码 100% scoped 覆盖；③ 语义：纯读路径、miss 即回退现状、提示命中跳过的跨组重复扫描由列表遍历哨兵保留（该哨兵为本就存在的既有代码）。
- **恢复（revert）**：
  ```sh
  cp <同目录>/index.js.hotfix-backup-20261223-pre-hinted <同目录>/index.js   # sha256 前 16 位 d407f61670ce884d
  # 再按 dsh-global-launch.md 第六节重启
  ```
- **丢弃条件**：官方发布含 hinted fast-path 的版本后，正常升级全局包即整体覆盖（无需手工恢复）。
- **补丁原文**：[`patches/2026-12-23-global-lib-hinted-fast-path.patch`](./patches/2026-12-23-global-lib-hinted-fast-path.patch)（83 行 / unified diff，a=上一轮热补丁版 → b=本次版）。语义：新增 `findLogHints` 表（列表遍历 + 实体化双路登记 id→项目组）、`findLogWithHint` 定点探测（1-2 ops）、miss 回退全树。
- **机械验证**：正向排练（备份 + patch = 现役文件）字节一致 OK；反向 `patch -R --dry-run` OK。即：`patch lib/index.js < 该文件` 可从上一轮热补丁版重现现役；`patch -R lib/index.js < 该文件` 可回到上一轮版。
- **生效记录**：2026-12-23 ~20:53 重启生效（PID 13959）。生效时机恰逢新一轮 ai_dsh_* 战役（负载 49）——即 hinted 补丁的首次风暴期实战：积压 12、应答 0.5-2.5s（整机竞争下）。观察终局（12-24 07:34）：累计运行 **10h40m**，历经晚间波次（load 52）+ 通宵战役（load 31-41），最终积压 70,254、HTTP 000 硬楔死收场（接近历史纪录 78,299）；全程零数据损坏、零人工干预。寿命为补丁前同负载（40-50 分钟）的 **~15 倍**。
- **被取代（12-25 03:15）**：walk-memo + hinted + **清单 TTL** 三补丁版热补丁进全局，本条目的 hinted-only 版退役（备份保留，回滚路径不变）。三补丁 = 本条目叠加清单 TTL 缓存，见 [`2026-12-23-hinted-findlog-fast-path/`](../2026-12-23-hinted-findlog-fast-path/README.md) 与 [`2026-12-24-listing-traversal-self-flood.md`](../incidents/2026-12-24-listing-traversal-self-flood.md)。
