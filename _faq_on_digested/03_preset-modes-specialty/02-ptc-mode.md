# 02 · PTC 模式：把一摞工具折叠进 run_code 代码沙盒，但子调用仍走完整审批审计管道

> **🔥 PTC vs Standard · 一眼差异高亮（`24 - 1 + 1 = 24` 顶层行，YAML 98% 逐字节一致，实质仅 3 类改动）**
> - **🟢 核心换根新增（+1 行）**：挂入 `@deepseek-ai/dsh-tool-registry-ptc` 替换当前 Scope 的根工具注册表 → 发给模型的工具表从 33+ 个 JSON Schema 折叠为**唯一 1 个 `run_code`**，其余工具按字典序转为系统提示词 `.d.ts` SDK，靠 `inspect(...values)` 回传汇总；且在 macOS/Windows 开启 `ui-cua` 时，直接把原生 **`tools.cua`** 绑定进 `run_code` 持久 Node 运行时（不再挂独立 `cua_run_code`）。
> - **🟡 显式禁用防重叠（~2 组内子行）**：`delegation` 组内的 `workflow-ptc` 与 `tool-workflow` 改为 **`disabled: true`**（`workflow` 本身也是 PTC 脚本引擎，禁用避免双入口重叠）。
> - **🔴 省略不挂（-1 行）**：去掉 `tool-cordis`（无只读运行时探查工具 `cordis_inspect`）。
> - **⚪ 其余 98% 原样保留**：人设、`AGENTS.md`、全部文件/搜索/终端/后台/定时/联网/办公/`dsh-doc`+`dsh-upgrade-plugin` 技能、条件 `plugin_manager`、3 个 `isolate` 隔离组与 `subagent`×2 全部与 Standard 逐字节一致。

![静态配置差分：PTC 模式 vs Standard 模式逐项精确对照](./figures/ptc-vs-standard.svg)

PTC 是 **Programmatic Tool Calling（程序化工具调用）** 的缩写。它的出发点来自大模型工程实践里的一个鲜明反差（详见 [PTC 设计记录](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/implemented/feature/2026-06-15-ptc.md) 与 Cloudflare [Code Mode](https://blog.cloudflare.com/code-mode/) 的同源观察）：

- **常规原生调用**：每调一次工具都要经历一次完整的模型请求往返，而且**每一次中间工具返回的原始大文本都会整份塞进聊天历史**；
- **大模型的真实强项**：相比一轮轮手搓 JSON 工具调用轨迹，模型写 TypeScript 循环、`if/else` 过滤和异常处理的训练量要大得多。

看一个最直观的例子——假设你要检查 `configs/` 下 50 个 JSON 文件里哪些漏掉了 `"version"` 字段：

- 在常规模式下，如果逐个调 `read`，模型要来回往返几十轮，50 份完整文件内容全堆在上下文里占地方；
- 切到 **PTC 模式**后，模型只发一次 `run_code` 工具调用，交出短短几行 TypeScript 并用 **`inspect(...)`** 展示精炼汇总：

```ts
const { paths } = await tools.glob({ pattern: 'configs/*.json' })
const missing: string[] = []
for (const file of paths) {
  const result = await tools.read({ file_path: file })
  if (!result.lines.some((line) => line.text.includes('"version"'))) missing.push(file)
}
inspect({ checked: paths.length, missing })
```

50 份配置文件的原文在受沙箱约束的 Node 进程内存里读完即弃，**最终回到模型上下文窗口的，只有 `inspect(...)` 输出的 `{ checked, missing }` 这一小段干净汇总**（`run_code` 会丢弃函数返回值与末行表达式值，只把 `inspect(...values)` 显式展示的内容送回上下文）。

![运行时机制：PTC 模式一次 run_code 调用的完整往返与安全审批链路](./figures/ptc-roundtrip.svg)

---

## 一、预设里到底改了哪几处？模型眼里看到了什么？

对比 `standard.patch.yml`，[`ptc.patch.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/bundle/web-app/presets/ptc.patch.yml) 改变调用形态的核心配置是把当前预设作用域的根工具注册表切换为 `@deepseek-ai/dsh-tool-registry-ptc`：

```yaml
- id: tool-registry-ptc
  name: '@deepseek-ai/dsh-tool-registry-ptc'
```

默认情况下，全局或原生预设由 `@deepseek-ai/dsh-tool-registry-native` 提供原生工具调用；在 `ptc` 预设 `scope` 上挂载 `@deepseek-ai/dsh-tool-registry-ptc`（见 [`tool-registry-ptc` README](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/core/tool-registry-ptc/README.md)）后，带来五点关键机制：

1. **发给模型的工具列表只剩 1 个 `run_code`**：必填参数是 `{ code, description }`（运行时支持时另接受 `timeoutMs` 与按需提权字段）。其他工具都作为程序内绑定暴露，若模型绕过 `run_code` 直接调用绑定名，会在管道入口被拒并报 `UNKNOWN_TOOL`。
2. **其余工具变成系统提示词里的 `.d.ts` SDK**：原本的 `read`、`edit`、`apply_patch`、`glob`、`grep`、`bash`/`pwsh`、`subagent`、`web_search`、`todo_write`、`document_*`（加载 Office 技能后）与条件启用的 `plugin_manager`（`!ctx.get('profileContext')`）都在，并同样挂载了 `@deepseek-ai/dsh-agent-preset/skills`（含 `dsh-doc` 与 `dsh-upgrade-plugin`）；只是不再逐个发送 JSON Schema，而是按**字典序稳定排列**生成一份 `tools:sdk` TypeScript 声明与 `tools:ptc-only` 规则段落，保证提示词前缀稳定以命中模型缓存。
3. **与桌面操控（`ui-cua`）的专属协作**：在 macOS/Windows 开启 `ui-cua` 时，平台提供方（`cua-macos` / `cua-windows`）默认声明 `agentPreset: ptc`——因此 PTC 会话不会额外挂出一个独立的 `cua_run_code` 工具，而是直接把原始 **`cua`** 作为 `tools.cua` 绑定进 `run_code`，由脚本通过 `connectCua(() => tools.cua)` 复用会话的持久 Node 运行时保留应用与窗口句柄。
4. **挂载时即刻验真（Fail loud at mount）**：启用 `ptc` 要求宿主挂载 `language: 'typescript'` 的 `ctx.ptcRuntime`（默认由 [`dsh-ptc-runtime-node`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/ptc-runtime/ptc-runtime-node/README.md) 提供）；若宿主缺少兼容运行时或运行时卸载，PTC 绝不静默回退成原生模式，而是直接报错（启动拒绝或 `TOOL_REGISTRY_UNAVAILABLE`）。
5. **同进程多模式互不干扰**：因为根工具注册表按作用域就近生效，同一进程里开 PTC 会话完全不会影响隔壁正在跑的 Standard 或 Chat 会话。

---

## 二、写进代码循环里的子调用，还会受权限审批和日志约束吗？

很多人第一次见 `run_code` 会担心：“让模型写代码调工具，是不是就把权限审批和审计日志绕过去了？”

答案是：**一处都没绕过，脚本里的每一次 `await tools.xxx()` 走的依然是宿主的完整工具管道。** 这套机制由 [`ptc-round.e2e.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/apps/web/tests/ptc-round.e2e.ts) 与 [`ptc-escalation.e2e.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/apps/web/tests/ptc-escalation.e2e.ts) 端到端锁死：

- **受沙箱约束的 Node 运行时 + 逐次过完整管道**：`dsh-ptc-runtime-node` 默认以 **`persistent-in-memory`（scoped REPL）** 模式为每个活跃 Agent 保留独立的受沙箱 Node 进程（跨 `run_code` 调用保留顶层变量绑定；也可配置为每次新建进程的 `per-call` 或 `vm-script` 模式），清空程序可见环境变量，并通过独立控制管道把 `tools.xxx(args)` 发回宿主。每一次子调用都原封不动走完 `tools/pre-execute → 单调拦截守卫 guards → tools/execute → post-execute → result`。
- **越权写文件照常拦截并弹窗审批**：在只读沙箱下如果脚本直接写文件，会当场收到拒绝；脚本必须像原生调用一样显式传入 `sandbox_permissions` 与申请理由触发审批（单次提权在独立的临时环境中执行，不污染常驻变量），在用户点同意之前磁盘上绝不会落下一字节。会话权限模式或工作目录根一旦变更，旧进程立即失效并清理。
- **审计日志全留痕，但只给前端看、不塞爆模型历史**：每次子调用都会在会话日志里成对写入 `tool/ptc-dispatch-start` 与 `tool/ptc-dispatch` 事件（子调用 ID 形如 `<parent>:ptc:<n>`），保存完整入参与渲染结果。Web 界面靠它们渲染可展开的嵌套子调用行，但回放给模型时自动跳过中间明细，只保留 `run_code` 通过 `inspect(...)` 展示的结果。
- **有界并发、防死循环与图片对象适配**：只读工具支持 `Promise.all` 并行提速（默认 `maxParallelSubCalls = 10`），写操作与互斥工具按顺序独占执行；同时按时长预算限制总子调用次数（默认 `maxSubCallsPerMinute = 1024`，默认 2 分钟超时上限 2,048 次调用）以防死循环。`read_image` 与 CUA 截图在脚本里返回带路径与尺寸的 `Image` 对象，传入 `inspect(...)` 即可连同文本一并送达模型，其余工具产出的图片则按规则附带为额外上下文。

---

## 三、与 Standard 的工具取舍与选型建议

翻看 `ptc.patch.yml`，除了把根工具注册表切换为 `tool-registry-ptc` 外，另外两处刻意取舍的原因如下：

- **显式禁用 `workflow-ptc` 与 `tool-workflow`（`disabled: true`）**：`workflow` 工具本身就是把模型写的编排脚本放进 PTC 运行时执行（见 [`workflow-ptc` README](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/workflow/workflow-ptc/README.md)），与 PTC 模式主入口 `run_code` 能力高度重叠，禁用可避免模型在两套相似脚本入口之间纠结。
- **未挂载 `tool-cordis`（无 `cordis_inspect`），保留 `tool-document` 与条件 `tool-plugin-manager`**（`tool-plugin-market` 仍为 `disabled: true`）：如需探查宿主 API 或检索市场，请直接切到 Standard 或 Creator。

**选型建议与真实代价**：

- **最划算的场景**：需要对大批文件、接口或日志做**重复检查、容错跳过、去重、分组统计、汇总出表**，或需要长时间保留桌面窗口对象的 Computer Use 多步操作——中间数据全留在脚本内存里消化，既省往返轮数又省上下文 token。
- **需要留意的边界**：
  1. 提示词里常驻一份完整 `.d.ts` SDK 声明本身有固定前缀开销，如果只是改一两个文件，用 Standard 直接调工具更轻快；
  2. 脚本内部等待人工审批或慢速工具时，等待时间会计入当次 `run_code` 的总时长预算（默认 120,000 ms，上限 600,000 ms）；
  3. 内存变量属于进程内尽力保留（不落盘持久化），进程重启、会话恢复/分叉、权限切换或超时中止都会清空常驻状态，需按宿主注入的提醒重新建立句柄。

---

[← 上一篇：01b · Chat 模式](./01b-chat-mode.md) · [返回总览 `answer.md`](./answer.md) · [下一篇：03 · Minimal 模式 →](./03-minimal-mode.md)
