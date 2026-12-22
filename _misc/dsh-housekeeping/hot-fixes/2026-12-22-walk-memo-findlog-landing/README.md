# 2026-12-22 · `session-persistence-jsonl` findLog walk-memo 落地（正式提交，非热补丁）

- **性质**：**正常仓库提交**，录入本台账是因为它是"为运行态救火"而做的 agent 代码改动，从运维视角应可查到。
- **目标与版本**：`packages/session/session-persistence-jsonl/`（src + 双语 README + 8 个行为测试），仓库树 `dsh-v0.3.0-rc.4` 同步后，包版本 **0.3.0-rc.4**。
- **改动内容**：提交 `7303cb6406c`——`findLog` 并发 walk 合并（同 id 并发查找共享一次遍历）+ 300ms absent 记忆（窗口内跳过已答"不存在"的项目组；本进程实体化立即清除；他进程创建的会话最多隐藏该窗口）。伴随提交 `707ba51b1ae` 更新三处 incident/runbook 记录。原型出自 `stash@{0}`。
- **原因**：[`../../incidents/2026-12-17-web-multi-client-stall.md`](../../incidents/2026-12-17-web-multi-client-stall.md) 根治项第一项——每条 web 轮询连接的每次轮询都全树遍历，20+ 连接即把事件循环打入 stat 回调洪水（12-22 实测 40 分钟楔死一轮）。
- **生效条件**：**仓库落地 ≠ 全局版生效**。全局 web 跑安装版，需等发版 + 升级全局包（`~/.nvm/versions/node/v24.23.0/lib/node_modules/@deepseek-ai/dsh`）后才起作用。
- **恢复（revert）**：`git revert 7303cb6406c`（纯仓库操作，运行态无痕迹）；原型副本仍在 `stash@{0}`。
- **丢弃条件**：不适用（正式改进，非临时补丁）。
