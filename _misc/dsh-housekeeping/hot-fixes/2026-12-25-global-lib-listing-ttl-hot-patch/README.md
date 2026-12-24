# 2026-12-25 · 全局安装版 `session-persistence-jsonl` 清单 TTL 热补丁（三补丁合体）

- **目标与版本**：`~/.nvm/versions/node/v24.23.0/lib/node_modules/@deepseek-ai/dsh/node_modules/@deepseek-ai/dsh-session-persistence-jsonl/lib/index.js`，包版本 **0.3.0-rc.4**（全局 dsh 0.3.0-rc.4）。
- **改动内容**：整文件替换为仓库新构建产物 = 上一轮热补丁（walk-memo + hinted，sha256 前 16 位 `d407f61670ce884d`）叠加**清单 TTL 缓存**（提交 `3714a54d6b7`：`findLogHints` 表、`listGenerations` 结果 5 秒复用、实体化立即失效、Config 字段 `listingCacheTtlMs`）。新文件 sha256 前 16 位 `1ce7963da3d35af3`。
- **补丁原文**：本目录 [`patches/2026-12-25-global-lib-listing-ttl.patch`](./patches/2026-12-25-global-lib-listing-ttl.patch)（141 行，unified diff，a=上一轮热补丁版 → b=现役三补丁版）。
- **机械验证**：正向排练（备份 + patch = 现役文件）字节一致 OK；反向 `patch -R --dry-run` OK。
- **原因**：清单全树遍历是洪水自持循环的主力驱动（每次 UI 列表刷新/重试 = 数千 fs ops，见 [`../incidents/2026-12-24-listing-traversal-self-flood.md`](../../incidents/2026-12-24-listing-traversal-self-flood.md)）；TTL 缓存使重试与刷新在窗口内零遍历，循环从机制上熄火。
- **安全证据**：① diff 27 行全部映射到 TTL 符号，无其他漂移（安装版已含 walk-memo + hinted，故 diff 不含其符号——链条连续性证明）；② 字节级 cmp 与仓库构建一致；③ 独立进程加载安装版路径冒烟：首次清单 / TTL 命中一致 / 实体化失效 3/3 OK（过期重建由仓库单测覆盖）；④ 该包 24 文件 800 测试全过。
- **恢复（revert）**：
  ```sh
  cp <同目录>/index.js.hotfix-backup-20261223-pre-hinted <同目录>/index.js   # sha256 前 16 位 d407f61670ce884d（= walk-memo + hinted 版）
  # 再按 dsh-global-launch.md 第六节重启
  # 或机械回放：cd <lib 目录> && patch -R index.js < 本目录 patches/ 下的补丁文件
  ```
- **丢弃条件**：官方发布含清单 TTL 缓存（或等价的清单有界化/索引化）的版本后，正常升级全局包即整体覆盖（无需手工恢复）。
- **生效记录**：2026-12-25 03:20 重启生效（PID 9534）。生效后积压 0、应答毫秒级、堆 694MB；当晚战役（nice 19 降权中）期间待持续观察——**TTL 首次战役期实测**：关注积压是否维持在低位（对比仅 walk-memo+hinted 时的 2-4 千均衡与 9 分钟楔死案例）。首战定案（03:42，生效后 17 分钟）：战役 load 60 满负荷下积压 5,893 → **1**、应答 4.9ms、堆回落 1.3GB——**TTL 缓存实战有效**，自持循环被机制性掐断。
