# 01b · Chat 模式：白名单硬截断本地与桌面工具，复刻纯净网页对话体验

[`chat.patch.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/bundle/web-app/presets/chat.patch.yml) 是五份内置预设里最轻的一份（仅 **41 行**，`order: 2`）。它面向的场景非常纯粹：**日常纯对话、写作润色、头脑风暴与联网查资料——不碰本地终端、不读写仓库文件、不触发桌面操控，让在 DSH 里聊天的体验贴近 DeepSeek 网页端。**

> **🔥 Chat vs Standard · 一眼差异高亮（`24 - 21 + 3 = 6` 顶层行）**
> - **🟢 独有新增（+3 行）**：① `tool-registry-native` 硬白名单 **`allow: [web_search, web_fetch]`**（连宿主层 `cua_run_code`、Team、MCP 工具统统截断）；② `optional-working-directory-context`（`required: false`，省去本地工作目录行）；③ [`latest-reminder`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/context/latest-reminder/README.md)（替代 `time-context`，每轮追加网页端格式 `<system-reminder>YYYY-MM-DD,星期X,,Web,中文</system-reminder>`）。
> - **🟡 彻底改写（~1 行）**：`persona` 换为一句中文人设 `该助手为DeepSeek，由深度求索公司创造。`，并打开 `complete: true` + `includeRuntimeContext: false`（清掉其他所有系统提示词段与 `harness-dev-context`）。
> - **🔴 砍掉（-21 顶层行 + 组内 `tool-result-pruner`）**：本地终端与文件/文档（6 行）、仓库规范/时间/技能（4 行）、长任务/定时/交互（7 行 + 裁剪器）、以及委派与宿主自扩展（4 行）。
> - **⚪ 仅保留（=2 行）**：`tool-web`（联网搜索 + 抓取网页）与基础压缩隔离组（`compaction-basic` + `/compact`）。

![Chat 模式 vs Standard 模式：逐项精确差异对照图](./figures/chat-vs-standard.svg)

---

## 一、两道保险锁死“绝不碰本地”：不挂本地工具 + 白名单硬截断

仅仅在 `chat.patch.yml` 里不写 `tool-bash` 和 `tool-fs`，还不足以保证模型只看到联网工具——因为 Host 平面上还可能挂载着会跨预设生效的工具（最典型的就是 macOS/Windows 默认开启的 `ui-cua` 注入的 `cua_run_code`，或者用户自己装在全局层的 MCP 工具和 Team 任务工具）。

所以 Chat 在自己作用域里显式挂入了一行带白名单的根工具注册表（源码见 [`packages/core/tool-registry-native/src/index.ts#L31-L44`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/core/tool-registry-native/src/index.ts#L31-L44)）：

```yaml
- id: tool-registry-native
  name: '@deepseek-ai/dsh-tool-registry-native'
  config:
    allow: [web_search, web_fetch]
```

它在当前预设 Scope 内调 `ctx.tools.setRoot(...)` 包装了 `get()` 与 `getAll()`：无论全局层或第三方扩展往外暴露了多少工具，在 Chat 会话里统统过不了 `allowed.has(name)` 这道门。最终发给模型的工具表**最多只有 2 项**（`web_search` 仍依赖搜索凭证就绪，未配置搜索凭证时仅剩 `web_fetch`）。需要强调：Preset 本身仍不是安全沙箱，Chat 不碰本地资源靠的是“不挂本地工具 + `allow` 白名单”的双保险，而放行的 `web_fetch` 依然照走底层公网校验与审批门。

---

## 二、为什么连 `cwd` 都藏起来，还要换上 `latest-reminder`？

对比同样开了 `complete: true` + `includeRuntimeContext: false` 的 [Minimal 模式](./03-minimal-mode.md)，Chat 在上下文裁剪上多做了两处贴合纯对话体验的细节：

1. **用 `optional-working-directory-context` 藏掉本地路径**：
   Host 层的 `working-directory-context` 默认 `required: true`，哪怕关了可选运行时上下文，系统依然会把 `Current working directory: "..."` 喂给模型（Minimal 需要它来跑终端命令）。Chat 专门追加 `required: false` 覆写，彻底省去本地目录提醒，避免纯聊天时模型老惦记着当前文件夹。
2. **用 `latest-reminder` 替代 `time-context`**：
   Standard 用 `dsh-time-context` 提供带时分秒与时区策略的工程时钟；Chat 换成 [`@deepseek-ai/dsh-latest-reminder`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/context/latest-reminder/README.md)，在每次用户发起或插话的步前通过 `agent/pre-step` 追加一条只增不改的 `<system-reminder>YYYY-MM-DD,星期X,,Web,中文</system-reminder>` 用户角色消息——既让模型知道今天日期与星期以支持联网检索时效性，又因为只追加在对话尾部而**绝不击穿前缀 KV-Cache**。

这套对外契约（一句中文人设、无 cwd、只暴露白名单联网工具与 `latest-reminder` 格式）由无密钥快照 [`apps/web/tests/chat-preset.snapshot.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/apps/web/tests/chat-preset.snapshot.ts) 全量锁死。

---

## 三、什么时候选 Chat？什么场景该切回 Standard？

- **最适合选 Chat**：单纯讨论方案、翻译润色、头脑风暴、查公开网页资料，或者希望在关闭 **Coding Tools** 开关后的轻量界面里快速开聊（Chat、Standard、Creator 在关闭 Coding Tools 时均保持可见）。
- **什么时候立刻切 Standard**：只要需要读本地文件、分析截图（Chat 连 `read_image` 也没有）、运行脚本、加载 `dsh-doc` / `office` 等技能，或拆解长任务（`/goal`、`/plan`、子智能体），请直接新建 [Standard 模式](./01-standard-mode.md) 会话。

---

[← 上一篇：01 · Standard 模式](./01-standard-mode.md) · [返回总览 `answer.md`](./answer.md) · [下一篇：02 · PTC 模式 →](./02-ptc-mode.md)
