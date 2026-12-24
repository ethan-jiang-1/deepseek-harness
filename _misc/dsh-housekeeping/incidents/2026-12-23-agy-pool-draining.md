# 2026-12-23 · agy 池 draining 卡死（"ACP pool is draining" 压缩失败与模型目录为空）

## 现象

- DSH web 全局（3080）上使用 Antigravity/Gemini 模型时，轮次失败并显示 **"This turn failed ACP pool is draining"**；自动压缩（compaction）每 ~6 秒失败一次（某会话 13:40-14:12 共 **322 次、零成功**）。
- **模型目录为空**：`~/.dsh/agy-link/model-catalog.json` 的 `models: 0` → UI 的 Antigravity/Gemini 模型区卡在 "loading module"、无法加载模型。
- **已绑定的既有会话不受影响**：池中幸存进程持续服务（`streamGenerateContent` 正常流动）——只有"打开新会话"的操作（压缩、新建对话、目录刷新）被拒。

## 机制

`dsh-agy-link` 插件维护一个 Antigravity CLI（`agy acp`）进程池。池有背压保护：**"正在拆除（draining）"的进程数 ≥ max(4, maxProcesses×2)（默认阈值 8）时，一切打开新会话的请求直接抛 `ACP pool is draining`**（`dsh-agy-link/dist/index.js` 中 `this.draining.size >= Math.max(4,this.maxProcesses*2)` 处）。

本次故障链条：机器 fs 风暴（load 70-80，见洪水楔死系列）**杀死部分 agy 子进程** → 后续对同会话 key 的打开请求对"已死进程"调用 `requestExit` → 往 `draining` 集合塞条目，但进程已死、不会再有退出事件来清除 → **条目永久滞留（泄漏）** → 集合涨满 8 → 背压永久拒绝。推断依据：池 6 个日志文件中仅 2 个有活 OS 进程，而 draining 集合 ≥ 8 且数小时不降（`draining.delete` 仅挂在进程退出事件上——退出先于登记的条目无人清理）。压缩重试循环（每 6-25 秒一次新会话打开）加速泄漏积累。

## 诊断路径（未来 agent 照此排查）

```sh
# 1. 确认池背压抛错：在会话日志（zstd 压缩）里搜错误串
zstd -dc ~/.dsh/sessions/<组>/<会话>/session.v4.jsonl.zstd | grep -c "pool is draining"
# 2. 池进程存活核对：日志文件数 vs 活 OS 进程数（差异 = 泄漏证据）
ls -lt ~/.dsh/agy-link/logs/acp-*.log | head; ps -axo pid,etime,command | grep "local/bin/agy acp" | grep -v grep
# 3. 积压与事件循环健康（区分"池问题"与"洪水楔死"）
node ~/.dsh/dsh-inspect.mjs
```

## 处置

- **即时恢复**：重启全局 web（runbook 命令）——池是 web 进程内存态，随进程消亡清零，新池 draining = 0，压缩/目录立即恢复（12-23 实测：重启后新池按需拉起新进程，服务正常）。
- **根治（上游插件修复，未落地）
- **重建后复查（12-25 04:28）**：web 重启后池重建（新进程按需拉起）， draining 未复发；模型目录空的问题仍待上游桥接修复（见 upstream-reports 草稿）。**：`requestExit` 对已退出进程应直接清理条目而非入 `draining`；sweep 计时器应回收"进程已死"的滞留条目。插件源码不在本机 ai_dsh_* 检出中（经 dshmarket 安装），需上游处理。

## 与洪水楔死系列的关系

不同故障、同一土壤：洪水楔死是 `findLog` 全树遍历成本 × 轮询的 fs 队列洪水（缓解见 walk-memo + hinted fast-path，均为仓库正式提交）；本事件是 agy 池自身的生命周期泄漏。机器风暴同时放大两者——风暴期见到的"web 不可用"要先分清是哪一个（本事件仅影响 Antigravity/Gemini 的新会话操作；洪水楔死影响全部模型与页面响应）。
