# PTC 运行时（已删除的 Python 后端）

> **页名注记**：文件名沿用旧名 `code-runtime-python`；0.3.0 起 `ptc-runtime-python` 包已删除。本页改为**删除记录 + 现行 PTC 后端说明**；市面上仍然成立的是 [`packages/ptc-runtime/ptc-runtime-node`](../../packages/ptc-runtime/ptc-runtime-node/README.md) 与它的 Service Definition [`packages/ptc-runtime/ptc-runtime`](../../packages/ptc-runtime/ptc-runtime/README.md)。

## 为什么删掉 Python PTC

`ctx.ptcRuntime` 是语言无关的 seam：`PtcRuntime` 的 Service Definition 只描述运行一篇模型写的程序必须满足的合同（请求 → 程序 → 日志/JSON/结构化失败），不描述哪门语言。Python 后端曾是实验性「换 provider」样本，但维护成本高——CPython 子进程、POSIX rlimits/fd 3 协议、Windows 拒绝、独立的 bootstrap 脚本传输——而模型侧的 PTC 程序都留在实验阶段。0.3.0 直接移除：

- 删除 `packages/experimental/ptc-runtime-python/`（包、`py/` bootstrap、测试、快照）与所有 Python 专用的绑定 API。
- SDK/测试/组合里对 `@deepseek-ai/dsh-experimental-ptc-runtime-python` 的引用随之消失。
- 权威变更记录：[`python-ptc-removal`](../../docs/upgrade-guide/v0.2.2-rc.2/python-ptc-removal/guide.md)、[`ptc-bootstrap-protocol`](../../docs/upgrade-guide/v0.2.3-alpha.4/ptc-bootstrap-protocol/guide.md)（协议 3→5→6 的历次升级）。

## 现在的 PTC 后端

| 能力 | 包 |
|---|---|
| 抽象 seam | [`packages/ptc-runtime/ptc-runtime`](../../packages/ptc-runtime/ptc-runtime/README.md)（`ctx.ptcRuntime`） |
| 唯一 shipped 后端 | [`packages/ptc-runtime/ptc-runtime-node`](../../packages/ptc-runtime/ptc-runtime-node/README.md)（base 组合的 `ptc-runtime` 行，`packages/bundle/base/cordis.patch.yml`） |

Node 后端的现状（按包 README）：

- 默认 `persistent-in-memory` 模式为每个 Agent 保留一个 scoped REPL；`per-call` 每次起新 Node 进程跑 async function 体；`vm-script` 支持顶层 await 并可选按 Agent 保留上下文。
- 所有模式在进程启动时套用文件沙箱策略，返回捕获的日志、无损 JSON 或结构化失败。
- 截止时间、输出上限与 V8 堆限制约束执行；未确认的停止与一次性完成清理托管的进程范围；无法围栏时执行失败。

## 对自己的 Python 组合意味着什么

- 依赖 Python PTC 的 profile / 预设 / 快照都会在升级后报错（包不存在）——把它们删掉，或改用 Node PTC（把 `ptc-runtime` 行与 `tool-registry-ptc` 组合起来）。
- 自定义 persistent PTC provider 要报告 state loss（[`ptc-state-loss`](../../docs/upgrade-guide/v0.2.3-alpha.3/ptc-state-loss/guide.md)）；自定义 `launch.bootstrapPath` 的 Node PTC bootstrap 要升到协议 6。
- 面向外部插件作者的总结见 [`_misc/plugin-migration-0.2.2-to-0.3.0/02-tools-ptc-llm-and-exec-host.md`](../../_misc/plugin-migration-0.2.2-to-0.3.0/02-tools-ptc-llm-and-exec-host.md)。

## 源码核验入口

- 删除证据：`git log --oneline -S ptc-runtime-python -- packages/experimental`（历史）；当前树没有 `packages/experimental/ptc-runtime-python/`。
- 现行后端：[`ptc-runtime-node`](../../packages/ptc-runtime/ptc-runtime-node/README.md) 的 `src/` 与 `tests/`。
- 升级指南：`docs/upgrade-guide/v0.2.2-rc.2/python-ptc-removal/guide.md`。
