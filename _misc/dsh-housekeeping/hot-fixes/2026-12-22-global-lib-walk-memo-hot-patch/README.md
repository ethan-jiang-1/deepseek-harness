# 2026-12-22 · 全局安装版 `session-persistence-jsonl` walk-memo 热补丁

- **目标与版本**：`~/.nvm/versions/node/v24.23.0/lib/node_modules/@deepseek-ai/dsh/node_modules/@deepseek-ai/dsh-session-persistence-jsonl/lib/index.js`，包版本 **0.3.0-rc.4**（全局 dsh 0.3.0-rc.4）。
- **改动内容**：整文件替换为仓库构建产物（含提交 `7303cb6406c` 的 walk-memo：并发 walk 合并 + 300ms absent 记忆）。新文件 sha256 前 16 位 `d407f61670ce884d`。
- **补丁原文**：本目录 [`patches/2026-12-22-global-lib-walk-memo.patch`](./patches/2026-12-22-global-lib-walk-memo.patch)（112 行 / 5.5KB，unified diff，a=备份原装 → b=现役补丁版）。语义：新增 `WALK_MEMO_TTL_MS=300`、`ABSENT_MEMO_MAX=4096` 两常量；`findLog` 拆为入口（同 id 并发查找加入同一 in-flight walk）+ `findLogAcrossProjects`（逐组探测，absent 写入记忆表）；`materialize` 末尾新增 `forgetWalkMemos` 调用（本进程自建会话立即失效记忆条目）。
- **机械验证**：正向排练（备份文件 + 本 patch = 现役文件）字节一致 OK；反向 `patch -R --dry-run` OK。
- **原因**：仓库落地不触及安装版；全局 web 轮询负载下每 ~40-50 分钟楔死一轮（12-22 实测六次）。仓库提交不升级不生效，热补丁让运行态立即受益。
- **安全证据**：① 与现役文件 diff 共 76 行，全部映射到 walk-memo 符号，无其他漂移；② 字节级 cmp 与仓库构建一致；③ **独立进程加载安装版路径冒烟 5/5**（absent / 实体化失效 / 缺席保持 / 在场保持 / 并发一致）；④ 该包 797 测试全过，新代码 100% 覆盖。
- **恢复（revert）**：二选一，然后按 [`../../../dsh-global-launch.md`](../../../dsh-global-launch.md) 第六节重启：
  ```sh
  # 方式一：备份文件拷回（绝对稳妥）
  cp <同目录>/index.js.hotfix-backup-20261222-pre-walk-memo <同目录>/index.js   # sha256 前 16 位 062bedf05da1c296

  # 方式二：机械回放（在 lib 目录内执行；补丁 label 为 a/lib/index.js b/lib/index.js）
  cd ~/.nvm/versions/node/v24.23.0/lib/node_modules/@deepseek-ai/dsh/node_modules/@deepseek-ai/dsh-session-persistence-jsonl/lib
  patch -R index.js < <本目录>/patches/2026-12-22-global-lib-walk-memo.patch
  ```
- **丢弃条件**：官方发布含 walk-memo 的版本后，正常升级全局包即整体覆盖本补丁（升级自带回原装语义，无需手工恢复）。
- **生效记录**：2026-12-22 ~13:00 重启生效。**整夜浸泡验证通过（12-23 01:35）**：连续运行 12h24m——经历了晚高峰（负载 38-52、22 条轮询连接）与深夜空闲两阶段；晚高峰积压均衡在 2-4 千（同步补丁前同负载 40 分钟即硬楔死、洪水峰值数万），深夜完全静止（积压 = 1，应答 14ms，无自驱动循环）。观察指标：`node ~/.dsh/dsh-inspect.mjs`；白天浏览器回归后的积压均衡值是下一项待观察数据。
