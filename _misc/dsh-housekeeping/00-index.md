# DSH 全局实例 · 打扫与整理执行包

**定位**：全局安装版 DSH（`~/.dsh/`，端口 3080）的会话树清扫、归档清理、备份裁剪与验收。DSH 带病往前跑是可以接受的操作前提；本包负责把"堆积 → 卡顿"的循环定期打断。启动与假死处置见 [`../dsh-global-launch.md`](../dsh-global-launch.md)（其中第九节是 2026-12-17 假死事故的完整处置），升级见 [`../dsh-global-upgrade/00-index.md`](../dsh-global-upgrade/00-index.md)。热补丁/临时补丁台账见 [`hot-fixes/README.md`](./hot-fixes/README.md)。 积压（activeRequests）指标说明见 [`backlog-activeRequests-explainer.md`](./backlog-activeRequests-explainer.md)。

## 现行口径（2026-12-18 定稿）

- **保留策略**：每个 workspace（`~/.dsh/sessions/` 下的组目录）保留**目录内文件 mtime 最新的 1 个会话**；此外 **21 天内有过写入的全部保留**；其余删除。删除即删除：**不归档、不另存备份**（2026-12-18 用户裁定，替代旧的"30 天线 + mv 进 sessions-archive + MANIFEST 记账"口径）。
- **归档位**：`~/.dsh/sessions-archive/` 保留空目录，供未来某轮改走"先归档再删"路线时使用；历史三代归档（`sessions-archive`、`sessions-archived-before-2026-11-11`、`sessions-archived-60d`，合计约 3.8G）已于 2026-12-18 清空/删除。
- **不碰清单**：21 天内有写入的会话；`~/.dsh/attachments/`（约 1.4G，附件被保留会话引用，引用映射未建之前不清理）；`~/.dsh/profiles/` 与凭据；在跑的服务（清扫不必重启，被删会话在客户端下一次轮询时消失，属预期）。
- **升级备份**：`~/.dsh/backups/` 只保留最近一次升级的 `pre-upgrade-*` 目录（当前是 rc.4 升级前的 `pre-upgrade-20261218-101702-36358`，它是 `dsh-upgrade-0.2.2.sh --rollback` 的路径），更旧的批次随清扫轮删除。

## 2026-12-18 清扫账本（本轮成果）

| 项 | 前 | 后 |
|---|---|---|
| 活跃会话目录 | 1,873 个 / 1.9G | 677 个 / 400M |
| 三代归档 | 约 3.8G | 0（空目录保留） |
| `~/.dsh/backups` | 20 项（rc3 时代批次、旧 patch 备份） | 仅最近一次升级备份 |
| `profiles-backup-20261215` | 1.3G | 已删 |
| `~/.dsh` 总占用 | 约 8.5G | 3.9G |

当前实例：`@deepseek-ai/dsh@0.3.0-rc.4`，7 个插件全部兼容（cursor-acp 已升 0.1.2），启动命令必须带 `UV_THREADPOOL_SIZE=64`。

## 出了事怎么丢进来

1. 复制 [`incidents/_template.md`](./incidents/_template.md) 为 `incidents/YYYY-MM-DD-<slug>.md`。
2. 填四节：**现象 / 根因 / 应对 / 状态**。不追求完整——先丢进来，根因可以后补。
3. 可选：在本文件"事件索引"加一行。命名保持 `YYYY-MM-DD-<slug>.md`，按日期排序即时间线。

## 事件索引

- [`incidents/2026-12-18-upgrade-config-archaeology.md`](./incidents/2026-12-18-upgrade-config-archaeology.md)——考古：从已删备份名反推的 2026-09-13 → 12-18 升级/配置/归档完整时间线。
- [`incidents/2026-12-17-web-multi-client-stall.md`](./incidents/2026-12-17-web-multi-client-stall.md)——多客户端假死（洪水 → 堵死；7689 积压）；缓解已常态化，根治方向未落地。
- [`incidents/2026-12-18-web-native-crash-node22.md`](./incidents/2026-12-18-web-native-crash-node22.md)——3080 原生崩溃空门两天；`which dsh` 与 `node -v` 分属不同 nvm 前缀的启动陷阱。
- [`incidents/2026-12-21-flood-wedge-recurrence.md`](./incidents/2026-12-21-flood-wedge-recurrence.md)——12-21/22 两连楔（积压 78,299 / 39,927；复发周期 22.5h → 6.7h）：64 线程只推迟不根治，缓解常态化后的首次证伪。
- [`incidents/2026-12-18-rc4-upgrade-red-lights.md`](./incidents/2026-12-18-rc4-upgrade-red-lights.md)——升级中间态的两类设计性红灯（dump-config 关键字闸、resume 配置比对闸）与处理流程。
- [`incidents/2026-12-18-session-tree-cleanup.md`](./incidents/2026-12-18-session-tree-cleanup.md)——会话树清扫三轮收口 + 双命名形态漏网教训。
- [`incidents/2026-10-25-rc3-upgrade-package-birth.md`](./incidents/2026-10-25-rc3-upgrade-package-birth.md)——一日八跑升级、`latest` 落后 `next` 的发现，升级执行包由此诞生。

## 文件导航

- [`01-session-tree-cleanup.md`](./01-session-tree-cleanup.md)——会话树清扫手册：判定规则、双命名形态的坑、命令块、验收与不碰清单。
- `incidents/`——事件投放区（模板 + 按日期一事件一文件）。

## 常见误判（别再犯）

- **把全局版起成源码版**：`pnpm run dev:web` / `start:web` / `pnpm dsh` 都是仓库源码环，会"插件没了、模型少了"但页面照样开。判别法：`ps -o command= -p <PID>` 看到 `tsx/esm` 就是起错了。详见 [`../dsh-global-launch.md`](../dsh-global-launch.md) 第二节。
- **token 抄旧的**：`?token=` 每次重启必换，从当次启动日志 `grep -o "dsh web: http://[^ ]*" | tail -1` 捞。
- **把升级脚本的停止当故障**：阶段 2.2 / 3.4 的停止是设计性闸门，先读它打印的变更状态与回滚命令，再决定是修复（停放/升插件）还是回滚；盲目重跑不解决问题（实例见 [`incidents/2026-12-18-rc4-upgrade-red-lights.md`](./incidents/2026-12-18-rc4-upgrade-red-lights.md)）。
- **在 DSH Web 会话里跑升级**：停 `dsh web` 会终止会话本身；升级放独立终端（脚本自带后代进程检查，会直接拒绝）。

## 验证

本目录改动后照例运行 `node _misc/verify.mjs`；清扫动作本身的验收命令在 [`01`](./01-session-tree-cleanup.md) 内。
