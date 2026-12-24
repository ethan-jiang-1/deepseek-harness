# Hot-fixes · 热补丁台账

**定位**：所有"绕过正常发版流程"的代码级改动的台账——安装版产物手补、插件本地补丁、运行态数据结构调整，以及 agent 在仓库里做的临时性代码改动。作用：让"代码真的被动过"有据可查，revert 时有路可走。

**不在台账范围**：正常仓库提交（git 历史即记录）——但如果该提交属于"为运行态救火而做"的性质，也在这里留一行指针，便于从运维视角找到它。

## 结构约定

**每个条目一个子目录，自包含全部内容**：`YYYY-MM-DD-<目标>-<内容>/README.md`（目标与版本 / 改动内容 / 补丁原文位置 / 机械验证 / 原因 / 恢复步骤 / 丢弃条件），补丁 diff 等工件放同目录内（如 `patches/`）。看一个子目录，就能看懂一个条目的全部并完成回滚。指针性质条目（如已按正规流程提交的仓库改动）同样用子目录，只是内部没有补丁工件。

## 现行补丁

| 日期 | 目标 | 版本 | 状态 | 条目 |
| --- | --- | --- | --- | --- |
| 2026-12-22 | `@arcships/dsh-dim-oauth` 安装版产物 | 0.2.2 | 生效中，上游未修 | [`2026-12-22-dim-oauth-request-image-budget/`](./2026-12-22-dim-oauth-request-image-budget/README.md) |
| 2026-12-22 | `~/.dsh/sessions/` 组级归档（运行态数据） | 全局 dsh 0.3.0-rc.4 | 生效中，可逆 | [`2026-12-22-sessions-archive-group-reduction/`](./2026-12-22-sessions-archive-group-reduction/README.md) |
| 2026-12-22 | 全局安装版 `session-persistence-jsonl/lib/index.js`（walk-memo 热补丁） | 0.3.0-rc.4 | 生效中，升级覆盖 | [`2026-12-22-global-lib-walk-memo-hot-patch/`](./2026-12-22-global-lib-walk-memo-hot-patch/README.md) |
| 2026-12-22 | `deepseek-harness` 仓库 `session-persistence-jsonl`（正式提交，非热补丁） | 仓库 rc.4 树 | 已落地 `7303cb6406c`，待发版生效 | [`2026-12-22-walk-memo-findlog-landing/`](./2026-12-22-walk-memo-findlog-landing/README.md) |
| 2026-12-23 | 全局安装版 `session-persistence-jsonl/lib/index.js`（walk-memo + hinted fast-path 热补丁） | 0.3.0-rc.4 | 生效中，升级覆盖 | [`2026-12-23-global-lib-hinted-fast-path-hot-patch/`](./2026-12-23-global-lib-hinted-fast-path-hot-patch/README.md) |
| 2026-12-23 | `deepseek-harness` 仓库 `session-persistence-jsonl`（正式提交，非热补丁） | 仓库 rc.4 树 | 已落地 `56053fdf410`（提示定点解析，叠加密信效），待发版生效；全局热补丁已执行（见上行） | [`2026-12-23-hinted-findlog-fast-path/`](./2026-12-23-hinted-findlog-fast-path/README.md) |
| 2026-12-25 | 全局安装版 `session-persistence-jsonl/lib/index.js`（walk-memo + hinted + **清单 TTL** 三补丁热补丁） | 0.3.0-rc.4 | 生效中，升级覆盖 | [`2026-12-23-global-lib-hinted-fast-path-hot-patch/`](./2026-12-23-global-lib-hinted-fast-path-hot-patch/README.md) 同目录后续条目 |
