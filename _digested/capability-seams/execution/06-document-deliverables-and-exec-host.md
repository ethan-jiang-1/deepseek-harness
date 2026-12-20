# 文档套件、回合交付物与 Exec-Host 远端守护进程

> **架构师视角**：执行面扩展不仅关乎「怎么跑一条 bash」，还关乎三条高频却最容易污染核心循环的横切面——**宿主机文档引擎（Office Kit）如何在不膨胀非文档任务的 Tool Schema 与不绕过工作区沙箱的前提下按需生效**；**回合产出（显式交付物 vs 被动工作区变更）如何在不影响模型消息历史与 KV Cache 的前提下呈现给用户**；以及**如何在不把整棵 Cordis 树静态切换到远端（`packages/ssh/`）的情况下，按会话或按调用把工具安全路由到可自举的远端守护进程（`exec-host`）**。

源码核验入口：`docs/subsystems/office-kit.md`、`docs/subsystems/deliverables.md`、`docs/subsystems/exec-host.md`、`packages/document/office-kit/README.md`、`packages/document/tool-document/src/index.ts`、`packages/skill/skill-office/README.md`、`packages/skill/tool-workspace-dependencies/README.md`、`packages/deliverables/tool-present/README.md`、`packages/deliverables/workspace-changes/README.md`、`packages/deliverables/deliverable-file-references/README.md`、`packages/core/tools/src/contracts.ts`、`packages/experimental/exec-host/README.md`、`packages/experimental/exec-host/src/protocol.ts`、`packages/experimental/exec-host-local/README.md`、`packages/experimental/exec-host-ssh/README.md`、`packages/experimental/exec-host-ssh-config/README.md`、`packages/experimental/tool-exec-host/README.md`、`packages/experimental/client-ui-exec-host/README.md`、`packages/fs/fs-exec-host/README.md`。

![文档套件（Office Kit）、交付物分轨与 Exec-Host 远端守护进程架构](./figures/exec-host-and-deliverables.svg)

## 一、文档套件与 Office Kit：按需激活的宿主机渲染与转换（Watchpoint W1）

### 共享 Host 引擎缝 `ctx.officeKit`

`@deepseek-ai/dsh-office-kit` 在 Node Host 上提供统一的 Office 渲染、转换与公式重算服务 `ctx.officeKit`，由 Web 预览（Remote `officeKit.render` / `officeKit.generation`）与模型侧文档工具共享同一套有界排队、并发槽位与内容哈希缓存：

| 方法 | 适用输入与职责 | 调度与存储边界 |
|---|---|---|
| `convert()` | DOC/DOCX/XLS/XLSX/PPT/PPTX → 完整 PDF（供 Web 文档预览与二进制 multipart 传输） | 支持 `foreground` / `background` 优先级；前台任务可抢占排队中的预热任务 |
| `renderImages()` | Office / OpenDocument / PDF 选定页、幻灯片或工作表区域 → PNG 图片列表 | 固定 `foreground` 优先级；按 `renderers`（默认 `office: [libreoffice]`、`pdf: [poppler, libreoffice]`）选定后端，Poppler 经 `ctx.subprocess` 管道喂入 `pdfinfo` / `pdftoppm -cropbox`，不占用 LibreOffice 槽位 |
| `convertTo()` | Word（pdf/docx/odt/txt）、Excel（pdf/xlsx/ods/csv）、PowerPoint（pdf/pptx/odp）格式转换 | 结果落盘至私有 `outputDirectory`（默认 `$DSH_HOME/office-kit/outputs`），按调用方所在子代理树的**根 Session** 分目录托管 |
| `recalculate()` | XLS/XLSX/ODS 工作簿全表公式重算并输出 XLSX/ODS（不校验业务逻辑） | 与 `convertTo()` 共享私有输出库与生命周期淘汰策略 |
| `discoverRuntime()` / `openDocument()` | 检测已安装 Kit 元数据 / 打开交互式原生编辑文档 | 刻意绕开批处理转换队列与缓存，避免长会话阻塞预览或工具调用 |

**核心架构不变量**：

- **零工作区直接写入与沙箱归属**：`ctx.officeKit` **从不**向用户工作区写文件，只把转换/重算产物存放在私有输出库（默认保留 `outputRetentionMs: 86400000` ms、总容量上限 `maxOutputStoreBytes: 512 MiB`，按根 Session 销毁或 LRU 回收），再由模型经 shell 拷贝至目标路径——从而把工作区写边界与提权审批完整留在 shell 沙箱内。
- **远端工作区防误用**：当文件系统后端无法读取 Host 本地路径（如 SSH 工作区，`ctx.fs.processPathFromHostPath(kit.outputDirectory) === undefined`）时，`document_convert` 与 `document_recalculate` 在转换前即以 `OFFICE_UNSUPPORTED_REMOTE_WORKSPACE` 失败；只返回图片附件的 `document_render` 仍可正常工作。
- **1 字节预读鉴权防止缓存越权**：`packages/document/tool-document/src/index.ts` 的 `authorizeContent()` 在进入 `ctx.officeKit` 前先调 `fs.readByteRange(target, { offset: 0, length: 1 })` 并二次 `stat` 比对 `version`，确保调用方无读取权限或文件刚被替换时绝不会命中 `ctx.officeKit` 的共享内容缓存。
- **确定性引擎解析与 ASAR 映射**：`office-kit` 通过自身 `import.meta.resolve('@deepseek-ai/libreoffice-kit')` 锚定平台原生引擎（如 `linux-<arch>-glibc`），对原生路径只把首段 `.asar` 映射为 `.asar.unpacked`（`packages/document/office-kit/src/locate.ts`）；既不扫描系统 LibreOffice，也不在运行期下载引擎；Kit 缺失时服务仍正常注册并在调用时以 `unavailable` 明确报错，指示模型勿擅自改用系统 `soffice` 或 `npx`。

### 为什么三件文档工具在加载 Office 技能前保持隐藏

非文档对话如果默认暴露 `document_render`、`document_convert`、`document_recalculate` 三套复杂 Schema，不仅白白消耗每轮前缀 Token，还容易诱导模型对普通文本文件误调文档转换。DSH 用**技能门控（Skill-Gated Activation）**解决这一张力（`packages/document/tool-document/src/index.ts` + `packages/skill/skill-office/README.md`）：

1. **初始仅付最小目录成本**：`@deepseek-ai/dsh-skill-office` 仅在技能目录暴露一行 `office` 摘要（不超过 50 tokens），`document_*` 三件工具注册在 `tool-document` 持有的私有 `AgentToolRegistry`（经 `ctx.tools.include()` 挂载）中，初始不向任何 Agent 开放；未激活前调用直接报 `UNKNOWN_TOOL`。
2. **三条激活路径**：
   - 模型调用 `skill`（含 PTC 嵌套调用）成功加载 `activationSkills`（默认 `['office']`）中的技能时，监听 `tools/result` 调用 `tools.set(agent, DOCUMENT_TOOL_NAMES)`；
   - 用户直接键入 `/office` 时，监听已提交的 `session/event`（`user/message` 且 `source.kind === 'skill-invocation'`）激活，于**下一个模型步骤**生效（因当前步工具声明在技能正文注入前已锁定）；
   - `agent/created`（以及插件热加载时的既有 Agent）检查最近一次公开 `requestHeader()?.tools`：若历史请求已声明过文档工具（兼容更名前记录的 `office_*` 名称），立即恢复注册。
3. **原生模式与 PTC 模式的恢复差异**：原生模式在 `requestHeader` 中记录完整工具声明，因此跨 `resume` / `fork` / compaction 自动保留激活态；而 PTC 模式的 `requestHeader` 只记录 `run_code`，恢复或分叉后内存中 Agent 集合丢失，`office` 的 `SKILL.md` 明确指引模型在工具缺失时重新加载 `office`。

### Desktop `DSH_PRIMARY_RUNTIME` 与 `load_workspace_dependencies`

Office 文档的精细读写依赖 Python 生态（`python-docx`、`openpyxl`、`python-pptx`、`pypdf` 等），而 `@deepseek-ai/dsh-skill-office` 通过 `pythonEnvironment` 配置项控制技能正文末尾附加的解释器指导段：

- **`pythonEnvironment: 'workspace-dependencies'`（默认）**：指引模型先调用 `@deepseek-ai/dsh-tool-workspace-dependencies` 提供的 `load_workspace_dependencies` 工具。Desktop 主进程将打包的 `primary-runtime/` 路径传入 Host 设为 `DSH_PRIMARY_RUNTIME`（Python SDK 同样支持由 `DSH_PRIMARY_RUNTIME` 覆盖或置空退出）；该工具校验 `runtime.json` 的平台、架构、Python/Node/pnpm 版本及同目录解释器相对软链（macOS/Linux 要求 `python`/`python3` 直接指向同目录常规版本化解释器如 `python3.12`），按是否配置 `root` 决定首次原子拷贝至 Harness home（Desktop）还是原地只读使用（容器/SDK），返回各解释器与 `site-packages` 的绝对路径，**不篡改进程 `PATH`**。
- **`pythonEnvironment: 'user'`**：用于未挂载 `dsh-tool-workspace-dependencies`（或 `DSH_PRIMARY_RUNTIME` 置空）的组合，指引模型直接使用项目或用户 `PATH` 上既有的 Python 并先验证库可导入，未经同意不全局安装包。

## 二、回合交付物与工作区变更分轨（Watchpoint W2）

`packages/deliverables/` 刻意将**「模型主动交付给用户的最终产物」**与**「系统自动观测的本轮工作区改动」**拆成两条互不混淆的通道，避免模型为了展示代码 diff 去滥调交付工具，也避免交付文件卡片被大量中间编辑文件淹没：

| 维度 | 显式交付（`tool-present` + `deliverable-file-references`） | 被动工作区变更（`workspace-changes`） |
|---|---|---|
| **包与入口** | `@deepseek-ai/dsh-tool-present` + `@deepseek-ai/dsh-deliverable-file-references` | `@deepseek-ai/dsh-workspace-changes`（提供 `ctx.workspaceChanges`） |
| **触发方式** | 模型显式调用 `present({ files })`（默认上限 `maxFiles: 8`，需常规文件、拒目录与末端符号链接，记绝对路径不拷贝字节）；子代理不能代父会话交付 | 自动监听顶层会话的 `turn/start`、`tools/pre-execute`、`fs/write-intent`/`edit-intent`/`delete-intent`、`agent/turn-stopping`、`turn/end`（跳过子代理与非本地 `exec.host` 调用） |
| **捕获机制与硬上限** | `deliverable-file-references` 注入静态段落（order `DELIVERABLE_FILE_REFERENCES` = 9000），要求文内绝对路径引用并禁止用 `present` 罗列改动源码；仅在最终成功 `tools/result` 写入事件 | **双轨快照**：① Git 临时对象目录（`GIT_OBJECT_DIRECTORY` + 只读 alternate 指向仓库对象，不碰仓库索引/refs，`timeoutMs: 3000`、`outputMaxBytes: 8 MiB`、`GIT_CONFIG_COUNT=0`），`tools/pre-execute` 等待基线入队完毕；② 文件工具修改前后的 SHA-1 全文件拷贝（覆盖被 `.gitignore` 忽略、仓库外及无 git 目录；单文件上限 `maxFileBytes: 2 MiB`，超限标 `oversized`；行级 diff 限时 `diffTimeoutMs: 100`，超时退化为 `coarse` 全文替换） |
| **持久事件与存活期** | 追加 `deliverables/presented: { turn, callId, files }`；路径持久留在会话日志中（但不拷贝文件内容，源文件后续修改或删除直接影响打开结果） | 日志只追加极简通知 `workspace/changes: { turn }`；完整摘要（`maxFiles: 500`）与按需 unified diff 仅由活期 Host 服务 `ctx.workspaceChanges.summary(sessionId, seq)` / `diff(sessionId, seq, index, signal)` 提供，**随 Session 销毁或 Host 重启消隐**（避免展示打不开 diff 的空壳卡片） |

### 为什么不通过 `registerMessageProjection` 改写模型消息历史

在 DSH 的会话架构中，`ctx.sessions.registerMessageProjection()`（配套 `SessionEventMap` 上的 `@messageProjection` 标记）专用于**会改变模型可见消息视图**的插件（例如图片卸载插件 `packages/compaction/compaction-image-offload/`）：它会在事件提交前校验投影决策、更新不可变消息列表并推进 `contentGeneration`，同时强制所有恢复、分叉与离线 `foldSurface` 读取器必须加载同一投影定义，否则直接拒绝读取。

`deliverables/presented` 与 `workspace/changes` 则刻意设计为**纯客户端读取的 log-only 事件**，**既不标记 `@messageProjection`，也不调用 `registerMessageProjection()`**：

1. **零模型上下文与 KV Cache 扰动**：两类事件从不进入发往 LLM 的消息序列，不会推进 `contentGeneration`，也不破坏前缀缓存复用。
2. **消费解耦与离线安全**：Headless、SDK 或未挂载交付物插件的离线读取器打开包含这两类事件的会话日志时，无需任何投影解释器即可无损还原对话历史。

## 三、Exec-Host 统一远端执行面与自举守护进程（Watchpoint W3 / W4）

### 与 `packages/ssh/` 的根本分界

DSH 存在两套面向远端机器的机制，但它们解决的是完全不同的拓扑问题（与 `packages/ssh/` 的对照参见 [`03-ssh-execution.md`](./03-ssh-execution.md)）：

| 维度 | `packages/ssh/`（静态整树替换） | `packages/experimental/exec-host*`（动态按主机路由） |
|---|---|---|
| **架构机制** | 用共享 `ctx.ssh` 连接**全局替换**组合中的 `ctx.fs`、`ctx.subprocess`、`ctx.sandbox` 三个既有 seam | **保留本地三个 seam 原封不动**；新增统一主机注册表 `ctx.execHosts` 与工具主机路由层 `ctx.tools.setHosts()` |
| **作用粒度** | 整棵 Host/profile 进程静态落在单一远端主机 | 同一 Host 可同时注册本地与多个 SSH 主机；Web UI（文件树、终端、Session 日志）留在本地，按 Session 或按调用切换工具执行落点 |
| **远端载荷与通信** | 在远端起最小 Cordis helper 进程 + 多路复用 Unix socket（每流 TLS-PSK） | 在远端运行无依赖单文件 `daemon-1.js serve --stdio`（协议 `{ major: 1, minor: 0 }`），通过 `node:v8` 帧传输自包含函数与 `host.origin` 反向回调 |
| **出货定位** | Opt-in 独立组合 | 实验性可选 bundle（`@deepseek-ai/dsh-client-ui-exec-host`，默认不在出货 profile 中启用） |

### 核心服务层、`daemon-1.js` 协议 1.0 与 SSH 引导链（Watchpoint W4）

1. **统一注册与函数执行层（`ctx.execHosts`，`@deepseek-ai/dsh-exec-host`）**：
   - Provider 注册 `{ handle, displayName }` 与 `ExecHostTransport`，变更后触发无载荷事件 `exec-hosts/change`。
   - `define(fn, { result, handlers })` 离线绑定自包含函数与宿主机反向回调方法名，按 `[source, methods]` 计算 SHA-256 并在每条连接上缓存定义；每次调用在守护进程的一个 **worker thread + 全新 `node:vm` 上下文**中运行（无 `require`/`import`/`process`），参数/返回值/回调数据按结构化克隆传输（`ExecHostValue`），消息超过 `maxFrameBytes`（默认 1 MiB）时自动拆片交织，单消息上限 `maxMessageBytes`（默认 64 MiB），每连接并发上限 `maxPending: 64`。
   - **单文件传输与隔离通道**：`ctx.execHosts.copy()` 供可信 Host 插件上传/下载单个常规文件（优先走 provider 原生 `scp`，否则复用独立于 RPC 的第二条认证 daemon 连接，64 KiB `stream` 帧 + 32 帧信用窗口，不占 `maxMessageBytes`，失败绝不自动重试）。
   - **不重放与停机确认**：发送前断连可重连一次，**已发送的运行绝不重放**；取消信号默认立即 reject，传入 `awaitStop: true` 时等待守护进程终止全部子进程组后以 `EXEC_HOST_RUN_STOPPED` 结算，连接先断则报 `EXEC_HOST_OUTCOME_UNKNOWN`。
2. **协议 `{ major: 1, minor: 0 }` 握手与远端 `daemon-1.js` 守护进程**：
   - 独立包导出 `@deepseek-ai/dsh-exec-host/daemon.js`，首行明文 banner（`// dsh-exec-host-daemon {"version", "protocol", "capabilities", "node"}`）允许 SSH provider **不执行远端文件**即校验协议与完整 SHA-256。
   - 每条连接以 `auth` 握手开场，交换 `protocol: { major: 1, minor: 0 }`、必需/支持能力列表与 `ExecHostCapabilities`（`platform`、`cwd`、规范 `home`、`sandbox` 能力）。双方要求 `major` 精确相等且满足全部必需能力，否则以 `EXEC_HOST_PROTOCOL_UNSUPPORTED` 断开；`minor` 仅追加新能力，未知字段互相忽略以保前向兼容。
   - `@deepseek-ai/dsh-exec-host-ssh` 默认将守护进程安装至远端 `~/.cache/dsh/daemon/daemon-<protocol major>.js`（即 **`~/.cache/dsh/daemon/daemon-1.js`**，可用 `daemonPath` 覆写），经 SSH stdin 上传至私有临时文件并在目录锁下通过硬链/原子替换发布，**无需 `scp`/SFTP**。
   - **绝不静默降级的不变量**：同 `major` 且能力完备的已装守护进程直接复用；同版本字节不一致或旧版本缺能力时原子替换；若遇到**不同 `major`**（含历史单整数协议如协议 3）或**更新版本却缺少必需能力**的守护进程，绝不覆写或降级，立即抛出 **`EXEC_HOST_DAEMON_UPGRADE_REQUIRED`**（写明双方版本、协议、缺失能力与绝对路径）并缓存该拒绝直到 provider 重载；非常规文件/软链/非法 banner 报 `EXEC_HOST_SSH_DAEMON_INCOMPATIBLE` 并保持原文件不动。OpenSSH 主机密钥全程强制 `StrictHostKeyChecking=yes`（信任记录写至 `$DSH_HOME/state/exec-host-ssh/known_hosts`，未知密钥需 `hostKeys` 指纹钉住或 `confirm` 回调确认，否则报 `EXEC_HOST_SSH_HOST_KEY_UNTRUSTED`）。
3. **托管 Node 运行时与 `bootstrap.*` 配置**：
   - **Node 引导（`node` 未设 vs `node: node`）**：`@deepseek-ai/dsh-exec-host-ssh`（及 `@deepseek-ai/dsh-exec-host-ssh-config` 的 `ssh.*`）在未配置 `node` 时，默认按目标 OS/架构在 `~/.cache/dsh/daemon/node/` 复用或引导托管 Node（默认 `bootstrap.node.version: '24.22.3'`，满足 `^24.22.3 || >=26.13.1`，内置多平台固定 SHA-256 校验表；先在目标端从 `bootstrap.node.sources` 下载，失败则回退到本机下载并经 SSH stdin 上传，也支持离线 `bootstrap.node.file`）。若希望直接使用目标机既有 `PATH` 上的 Node，显式设置 `node: node`（或绝对路径，不可与 `bootstrap.node.file` 同用）。
   - **ripgrep 引导（`bootstrap.ripgrep.*`）**：与托管 Node 统一收敛至 `bootstrap` 对象下（`bootstrap.ripgrep.sources`、`bootstrap.ripgrep.file`、`bootstrap.ripgrep.downloadTimeoutMs: 10000`、`bootstrap.ripgrep.setupTimeoutMs: 20000` 及共享 `bootstrap.downloadStallTimeoutMs: 5000`）。校验固定版本 `@vscode/ripgrep` tarball 的 `sha512` 与二进制 `rg` 的 SHA-256，安装至守护进程旁 `rg-<version>-<platform>-<arch>` 并经 `--ripgrep` 传入；安装失败时仅记录警告并无 `--ripgrep` 启动（此时远端 `glob`/`grep` 报 `SEARCH_FAILED`）。
4. **`ExecHostFiles`（`@deepseek-ai/dsh-fs-exec-host`）与远端沙箱遏制**：
   - `ExecHostFiles` 将与本地 `dsh-fs-local` 同一份 `@deepseek-ai/dsh-util-file-operations` 的 `fileOperation` 通过 `ctx.execHosts.define()` 送到目标机执行，保证行窗读取、版本令牌、原子写、CRLF 保留与 `FsError` 语义零漂移；目标键采用 `<handle>\0<realpath>`，隔离不同主机的 `fs/*` 观察与写入意图事件。
   - 每次写入与远端 `bash` 携带映射至目标机路径的 `SandboxExecutionPolicy`：`host.fs` 写守卫在所有平台对目标真实路径做实时拦截（拒绝报 `SANDBOX_DENIED` → `FS_SANDBOX_DENIED`，阻断 `..`/软链/硬链逃逸）；受限模式下的 `exec` 命令在 Linux 上用 `bwrap` 包装，若目标机无可用 runner，**立即以 `SANDBOX_UNAVAILABLE` 拒绝，绝不退回无沙箱执行**。

### 工具路由：`ToolDefinition.host`、`ToolCallParent` 与 `ctx.toolExecHosts` / `ctx.execHostOption`（Watchpoint W3）

为了让工具是否支持远端执行成为静态可审查、运行期失败闭合的显式契约，`packages/core/tools/src/contracts.ts` 定义了 `ToolDefinition.host`、`ToolHostTarget` 与 `ToolCallParent`：

| `ToolDefinition.host` 取值 | 路由与失败闭合语义 | 典型工具示例 |
|---|---|---|
| **省略（默认）** | **仅限本地主机**：若调用绑定了非本地 `ToolHostTarget`，在 `tools/pre-execute` 之前直接抛出 `HostUnsupportedError`（`HOST_UNSUPPORTED`），**绝不静默回退到本地** | 仅支持本地宿主的定制或平台工具 |
| `'bound'` | 跟随调用目标 `exec.host` 在远端执行；若未挂载 `ctx.execHosts` 服务，抛出 `HostUnavailableError`（`HOST_UNAVAILABLE`） | `read`、`read_image`、`write`、`edit`、`apply_patch`、`glob`、`grep`、`bash`、`run_code` |
| `'explicit'` | 在自身参数中显式接收主机名；主机样式不对其附加 `resolveHost`，调用永不绑定目标机器 | `change_host` |
| `'independent'` | 效果不依赖特定执行主机（或自行决定读取目标）；在任意主机选择下正常放行，不触发 `resolveHost` | `list_host`、`ask_user_question`、`todo_write`、计划/子代理/日程/作业管理类工具 |

整条路由链由三个协作角色串起：

1. **宿主侧选择服务与 UI（`ctx.toolExecHosts` + `ctx.execHostOption`）**：
   - `@deepseek-ai/dsh-tool-exec-host` 提供 `ctx.toolExecHosts`（`hosts()`、`selectionOf(session)`、`set(session, { host, cwd } | undefined)`、`allowHostSwitch`、`localAlias`）。
   - `@deepseek-ai/dsh-client-ui-exec-host` 组合 `exec-host`、`exec-host-ssh-config`（监听 `~/.ssh/config` 与受支持 `Include` 自动发现具体 `Host` 别名，不求值 `Match exec`）、`tool-exec-host`（默认 `allowHostSwitch: false`，隐藏 `list_host`/`change_host`，由人在 UI 中选主机）并提供 Typert Remote `ctx.execHostOption`（`state`、`listDirectories`、`setSelection`、`clearSelection`），挂入 New Session 选项与 Session 面板 Environment 行。
   - 无论用户经 `ctx.execHostOption` 还是模型经 `change_host` 切换，均由 `ctx.toolExecHosts` 统一校验远端目录并向会话日志追加 `workspace-root/change` `{ cwd, host: { id, cwd } }`（保持本地 `cwd` 原值不动，兼容旧读取器），由 `toolExecHost` / `workingDirectoryHost` 投影折叠；若该会话已使用过 worktree 插件，则任何切主机请求一律以 `HOST_SWITCH_AFTER_WORKTREE` 拒绝。
2. **注册表叠加层（`ExecHostToolRegistry` + `ctx.tools.setHosts()`）**：
   - 透明包裹当前作用域选中的根注册表（`native` 或 `ptc`，允许根延迟加载或独立重载），支持三种样式：`switch`（默认，附加 `resolveHost` 读取会话选择）、`parameter`（给 `'bound'` 工具加可选 `host` 参数）、`prefix`（生成 `<host>_<tool>` 副本，在 PTC 根上启动即拒绝）。派生条目保留 `origin` 引用，使 PTC 提示词段落仍能识别原始定义。
3. **根调用绑定与 PTC 嵌套继承（`ToolCallParent { token, host }`）**：
   - 准备阶段在参数冻结后、`tools/pre-execute` 之前，对根调用执行一次 `resolveHost(args, exec)` 固定不可变的 `exec.host: ToolHostTarget { id, cwd? }`，使策略、审批、工具体与结果观察者看到同一目标。
   - `run_code` 声明 `host: 'bound'`；其内部嵌套调用携带 `parent: ToolCallParent { token, host }`，**跳过 `resolveHost` 直接继承外层 `run_code` 的 `host`**——因此在 `run_code` 程序内调用 `change_host` 时，当前程序继续在原主机跑完，新选择从**下一次 `run_code` 调用**起生效。

## 源码入口速查

| 路径 | 角色 |
|---|---|
| `packages/document/office-kit/src/index.ts` | `ctx.officeKit` 共享队列、LibreOffice/Poppler 渲染、私有输出库与 Remote 接口 |
| `packages/document/office-kit/src/locate.ts` | Kit 锚定解析与 `.asar` → `.asar.unpacked` 路径映射 |
| `packages/document/tool-document/src/index.ts` | `AgentToolRegistry` 技能门控激活、1 字节预读鉴权与三件文档工具 |
| `packages/skill/skill-office/README.md` | `office` 渐进式技能与 `pythonEnvironment` 配置语义 |
| `packages/skill/tool-workspace-dependencies/README.md` | `DSH_PRIMARY_RUNTIME` 校验与 `load_workspace_dependencies` 工具 |
| `packages/deliverables/tool-present/src/types.ts` | `PresentedFile` 与 log-only `deliverables/presented` 事件声明 |
| `packages/deliverables/workspace-changes/src/types.ts` | `WorkspaceChangesSummary`、`WorkspaceFileDiff`、`ctx.workspaceChanges` 与 `workspace/changes` |
| `packages/deliverables/deliverable-file-references/README.md` | 静态文件链接与交付物分工指导段（order 9000） |
| `packages/core/tools/src/contracts.ts` | `ToolDefinition.host`、`ToolHostTarget`、`ToolCallParent`、`HostUnsupportedError` / `HostUnavailableError` |
| `packages/experimental/exec-host/src/index.ts` | `ctx.execHosts` 注册表、`define()`、`copy()`、`capabilities()` 与 `exec-hosts/change` |
| `packages/experimental/exec-host/src/protocol.ts` | 协议 `{ major: 1, minor: 0 }`、`node:v8` 帧分片与 `EXEC_HOST_DAEMON_UPGRADE_REQUIRED` |
| `packages/experimental/exec-host-local/README.md` | 本地受管 `daemon.js serve --stdio` Provider |
| `packages/experimental/exec-host-ssh/src/bootstrap/daemon.ts` | 远端 `~/.cache/dsh/daemon/daemon-1.js`、托管 Node 24 与 `bootstrap.ripgrep.*` 原子引导 |
| `packages/experimental/exec-host-ssh-config/README.md` | `~/.ssh/config` 与受支持 `Include` 热发现 |
| `packages/experimental/tool-exec-host/src/service.ts` | `ctx.toolExecHosts` 选择服务与 `workspace-root/change` 写入 |
| `packages/experimental/client-ui-exec-host/README.md` | `ctx.execHostOption` Remote、New Session 主机选择器与 Session 面板行 |
| `packages/fs/fs-exec-host/README.md` | `ExecHostFiles`（复用 `dsh-util-file-operations` + 远端路径沙箱守卫） |

> 承重词按 [`canon/GLOSSARY.md`](../../canon/GLOSSARY.md) 的 DSH 原文用；本页自己的分类与指标不是 DSH 的词。
