# 02 · 事故与痛点记录（现象 → 根因 → 应对）

按时间倒序。每条只记"痛在哪、为什么、往哪个方向应对"；处置细节在指向的文档里，不在此重复。

## 2026-12-18 · 升级与清扫同日完成（rc.2 → rc.4）

- **宿主升级**：`dsh-upgrade-0.2.2.sh --dist-tag newest` 解析到 `0.3.0-rc.4`。阻断项 `dsh-bundle-cursor-acp@0.1.1`（engines 上界 `&lt;0.3.0-0`）按脚本方案 A 处理：npm 上存在 `0.1.2`（engines 无上界），宿主升完立刻 `dsh plugin --profile web add dsh-bundle-cursor-acp@0.1.2`，兼容恢复。
- **悬空 patch 条目**：`cordis.patch.yml` 里 `dsh-cursor-dev`、`dsh-subscriptions` 指向未安装插件，每次启动告警 `patch: entry ... not found`。应对：**注释停放**（块首加 `PARKED <日期>` 标记，原文另存 `.bak-pre-park-<日期>`），比删除可逆、比保留安静（`--dump-config` stderr 归零）。
- **升级脚本的两类设计性红灯**：`--dump-config` stderr 命中异常关键字即停（阶段 2.2）；`--resume` 阶段 3.4 对 patch 与升级前备份逐字节比对，**任何刻意修改都会被拦**——绿章拿不到就用人工作验收替代：版本核验、插件完整性、`--dump-config` 全净、真实启动即冒烟。回滚命令始终在运行记录目录里。
- **清扫**：三轮收口（30 天线 → 全形态重跑 → 每组最新 + 21 天线），账本见 [`00-index.md`](./00-index.md)。教训：第一轮 glob 只写了 `session-*/`，裸 `<uuid>/` 形态 907 个整族漏网（详见 [`01`](./01-session-tree-cleanup.md) 判定规则节）。

## 2026-12-17 · 全局 Web 假死（洪水 → 堵死）

现象、取证与处置清单的**唯一权威**在 [`../dsh-global-launch.md`](../dsh-global-launch.md) 第九节。根因链一句话版：会话树大 × `findLog` 每次调用全树遍历 × 30–55 条客户端轮询 × libuv 默认 4 线程池 → fs/zstd 请求淤塞数千 → 堆被等待队列撑满 → HTTP 全超时、日志静默、CPU 反而低。

应对已常态化：启动命令永久带 `UV_THREADPOOL_SIZE=64`；会话树按 [`01`](./01-session-tree-cleanup.md) 定期瘦身（本轮 1,873 目录/1.9G → 677/400M）；三个临时插件处置（auto-continue 禁用、skill-filesystem `watch: false`、dimagent `requestImageBudgetCount: 20` 本地补丁）仍在 `~/.dsh/profiles/web/cordis.patch.yml`，带 TEMP 注释可还原。

## 慢性病 · 加载转圈、会话列表出得慢、搜索费时

- **第一杠杆是目录数，不是字节数**：`findLog` 每次调用的成本按目录数计，瘦身优先砍目录。
- **第二杠杆是连接数**：每个开着的 3080 标签页都是一路轮询；42 条连接就在事故区间量级，关闲标签是最便宜的减压。
- **搜索没有独立索引**（`~/.dsh` 下未见 `.db`/`.sqlite`），走树扫描，所以树瘦搜索就快。
- **根治方向**（上游未落地）：`findLog` 结果缓存/索引化；会话头读取有界化 + 并发上限；web 访问 token 跨重启持久化。本地有一个 walk-memo 原型（`session-persistence-jsonl` 的 findLog 并发合并 + absent 备忘）在仓库 `stash@{0}`，上游落地前可作参考。

## 常见误判（别再犯）

- **把全局版起成源码版**：`pnpm run dev:web` / `start:web` / `pnpm dsh` 都是仓库源码环，会"插件没了、模型少了"但页面照样开。判别法：`ps -o command= -p <PID>` 看到 `tsx/esm` 就是起错了。详见 [`../dsh-global-launch.md`](../dsh-global-launch.md) 第二节。
- **token 抄旧的**：`?token=` 每次重启必换，从当次启动日志 `grep -o "dsh web: http://[^ ]*" | tail -1` 捞。
- **把升级脚本的停止当故障**：阶段 2.2 / 3.4 的停止是设计性闸门，先读它打印的变更状态与回滚命令，再决定是修复（停放/升插件）还是回滚；盲目重跑不解决问题。
- **在 DSH Web 会话里跑升级**：停 `dsh web` 会终止会话本身；升级放独立终端（脚本自带后代进程检查，会直接拒绝）。
