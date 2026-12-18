# DSH 全局实例 · 打扫与整理执行包

**定位**：全局安装版 DSH（`~/.dsh/`，端口 3080）的会话树清扫、归档清理、备份裁剪与验收。DSH 带病往前跑是可以接受的操作前提；本包负责把"堆积 → 卡顿"的循环定期打断。启动与假死处置见 [`../dsh-global-launch.md`](../dsh-global-launch.md)（其中第九节是 2026-12-17 假死事故的完整处置），升级见 [`../dsh-global-upgrade/00-index.md`](../dsh-global-upgrade/00-index.md)。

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

## 文件导航

- [`01-session-tree-cleanup.md`](./01-session-tree-cleanup.md)——会话树清扫手册：判定规则、双命名形态的坑、命令块、验收与不碰清单。
- [`02-incidents-and-remedies.md`](./02-incidents-and-remedies.md)——事故与痛点记录：现象、根因、应对方向（已做的与待做的）。

## 验证

本目录改动后照例运行 `node _misc/verify.mjs`；清扫动作本身的验收命令在 [`01`](./01-session-tree-cleanup.md) 内。
