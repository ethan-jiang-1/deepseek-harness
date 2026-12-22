# 2026-12-22 · 全局安装版 `session-persistence-jsonl` walk-memo 热补丁

- **目标与版本**：`~/.nvm/versions/node/v24.23.0/lib/node_modules/@deepseek-ai/dsh/node_modules/@deepseek-ai/dsh-session-persistence-jsonl/lib/index.js`，包版本 **0.3.0-rc.4**（全局 dsh 0.3.0-rc.4）。
- **改动内容**：整文件替换为仓库构建产物（含提交 `7303cb6406c` 的 walk-memo：并发 walk 合并 + 300ms absent 记忆）。新文件 sha256 前 16 位 `d407f61670ce884d`。
- **原因**：仓库落地不触及安装版；全局 web 轮询负载下每 ~40-50 分钟楔死一轮（12-22 实测六次）。仓库提交不升级不生效，热补丁让运行态立即受益。
- **安全证据**：① 与现役文件 diff 共 76 行，全部映射到 walk-memo 符号，无其他漂移；② 字节级 cmp 与仓库构建一致；③ **独立进程加载安装版路径冒烟 5/5**（absent/实体化失效/缺席保持/在场保持/并发一致）；④ 该包 797 测试全过，新代码 100% 覆盖。
- **恢复（revert）**：
  ```sh
  cp <同目录>/index.js.hotfix-backup-20261222-pre-walk-memo <同目录>/index.js   # sha256 前 16 位 062bedf05da1c296
  # 再按 dsh-global-launch.md 第六节重启
  ```
- **丢弃条件**：官方发布含 walk-memo 的版本后，正常升级全局包即整体覆盖本补丁（升级自带回原装语义，无需手工恢复）。
- **生效记录**：2026-12-22 ~13:00 重启生效（PID 见启动任务）；观察指标：`node ~/.dsh/dsh-inspect.mjs` 的 activeRequests 应在持续轮询下保持低位、不再周期性冲高。
