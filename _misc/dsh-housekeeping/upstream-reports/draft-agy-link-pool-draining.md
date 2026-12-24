# 上游报告草稿 · dsh-agy-link 池 draining 泄漏（发布目标：amlyczz/dsh-agy-link issues）

> 状态：**仅本地记录，不对外发布**（用户裁定 12-24；上游 issues 已禁用，Discussions 保留通道但暂不使用）。原发布目标：插件仓库 issues
> 语言：中文（插件 README/中文文档为主）

---

**标题**：池 draining 集合泄漏：风暴杀死子进程后，"ACP pool is draining" 永久拒绝新会话（压缩失败 322 次 / 模型目录为空）

**环境**：dsh-agy-link **0.6.180**，macOS（Apple Silicon），dsh 0.3.0-rc.4，机器同时跑大规模测试战役（load 49-77）。

## 现象

- 会话压缩（compaction）连续失败：30 分钟内 **322 次**（每 ~6 秒重试），零成功，错误均为 **"ACP pool is draining"**
- Antigravity 模型目录为空（`model-catalog.json` models: 0）→ UI 模型选择器无法加载 Antigravity/Gemini 模型
- 既有绑定的会话不受影响（附着在幸存进程上继续工作）——只有"打开新会话"的操作全部被拒
- 持续 6+ 小时未自愈（draining 集合不下降）

## 机制分析（dist/index.js 代码路径 + 运行证据）

池的背压保护：`draining.size >= max(4, maxProcesses*2)`（默认阈值 8）时，`openSession` 直接抛 `ACP pool is draining`。

泄漏路径：机器 fs 风暴杀死部分 agy 子进程（进程消失）→ 后续对同会话 key 的 open 对"已死进程"调用 `requestExit` → 向 `draining` 集合塞入条目 → **进程已死，不会再有退出事件来触发 `draining.delete`** → 条目永久滞留。

运行证据：
- 池日志文件 6 个，但**仅 2 个有活 OS 进程**（其余 4 个进程已消失，日志不再增长）
- draining 集合 ≥ 8 持续数小时不降
- 压缩重试循环（每 6-25 秒一次新会话打开）持续踩泄漏条目，加速积累

## 恢复

重启宿主（web 进程）——池是宿主内存态，随进程消亡清零，新池立即恢复。但宿主重启成本高（token 轮换、全部浏览器需重新打开）。

## 建议

1. `requestExit` 对**已退出进程**直接清理条目（或跳过入队）
2. sweep 计时器回收"proc 已死"的滞留条目
3. （可选）draining 集合加上限告警日志，便于诊断

## 运行态现状（12-25）

- 宿主重启后池重建（新进程按需拉起），draining 未复发——重启即恢复，但战役期会再触发（机制未除）
- 完整事故记录：dsh 仓库 `_misc/dsh-housekeeping/incidents/2026-12-23-agy-pool-draining.md`（DSH 全局 web 侧的影响与缓解上下文）

## 复核信息

- 池日志：`~/.dsh/agy-link/logs/acp-*.log`（6 文件，4 个无主）
- 复现：机器 fs 风暴杀死 agy 子进程 + 会话打开重试即可复现
