# 08 · 升级执行计划（先做这个，再动手）

本页是可照做的**执行顺序**与**回滚**。它覆盖两类升级对象：**A. 本机全局 DSH（`~/.dsh/profiles/` 与 npm 全局包）**、**B. 本仓库 `ethan` 分支的产品树与四套语料**。先读 [00-index](./00-index.md) 的评估与 [07](./07-local-plugin-compatibility.md) 的本机插件清单。

> 原则：**先读后动；每一步有可检查的成功判据与回滚点；不跨步推进。**
> 目标版本：`dsh-v0.3.0-rc.2`（`3c8592f5417a5cb74e52832ac656260f3a3b58ee`）；起点：`dsh-v0.2.2-rc.5`（`9c2670d3bce5275e0d1610272958121af87787bb`）。

> **2026-12-16 复扫注**：本机全局 DSH 与 web profile 已经升级到 `0.3.0-rc.2`（见 [07](./07-local-plugin-compatibility.md)）。本页 A 部分保留为“从 0.2.2 起步/回滚/另一台机器”的可执行顺序；**已升级环境不要重新执行 A1–A5**，直接按 [10 · 迁移质量验证手册](./10-migration-test-playbook.md) 验收，并用 [09](./09-source-diff-audit.md) 解释发现的差异。

---

## A. 本机全局 DSH（`~/.dsh`）

### A0. 前置（当天可回滚）

- [ ] 记录现状：`dsh --version`、`node --version`（需 `24.22.3+` 或 `26.13.1+`）、`ls ~/.dsh/profiles`。
- [ ] 备份 profile 目录（至少 `web/` 与 `deckline/`，**不要备份 node_modules**——太大；备份 `package.json`、`cordis.patch.yml`、`compatibility.json`、lock 文件）：

```sh
BK=~/.dsh/profiles-backup-$(date +%Y%m%d-%H%M%S); mkdir -p "$BK"
for p in web deckline; do
  mkdir -p "$BK/$p"
  cp -a ~/.dsh/profiles/$p/{package.json,cordis.patch.yml,compatibility.json} "$BK/$p/" 2>/dev/null
  cp -a ~/.dsh/profiles/$p/{pnpm-lock.yaml,package-lock.json} "$BK/$p/" 2>/dev/null
done
echo "$BK"
```

- [ ] 备份全局 DSH 包：`cp -a $(npm root -g)/@deepseek-ai/dsh "$BK/dsh-global-0.2.2-rc.5"`（或记下安装来源以便 `npm i -g @deepseek-ai/dsh@0.2.2-rc.5` 还原；**本项目语境里该包是 nvm 下全局 npm 安装的**）。
- [ ] Web GUI 若在跑，先停止；记下它当前 URL。

### A1. 升插件（**先升插件，后升 DSH**——顺序不能反）

> 理由：0.3.0 的启动预检在组合前执行；先升 DSH 会让旧插件被禁用，倒过来先升插件则旧 DSH 仍兼容（新版插件声明 `>=0.3.0-rc.1`，旧 DSH 会拒绝安装——**若先升插件被拒，则改为「先 DSH 后插件并接受中间态」**，见 A3 的兜底）。

优先直接改 `~/.dsh/profiles/web/package.json` 的依赖版本再 `pnpm install`（在 profile 目录下；或按本机既有方式）：

| 插件 | 目标版本 |
|---|---|
| `dsh-better-sidebar` | `0.35.1`（声明 `>=0.3.0-rc.1 <0.4.0`） |
| `dsh-client-auto-continue` | `0.24.0`（`>=0.3.0-rc.1 <0.4.0-0`） |
| `dshmarket` | `1.88.2`（peer 含 `0.3.0-alpha.1`） |
| `dsh-agy-link` | `0.6.170` 或留 `0.6.155`（都行；`appendPluginRecord` 降级见 07 §3.1） |
| `dsh-bundle-cursor-acp` | 无新版，留 `0.1.1` |
| `@arcships/dsh-dim-oauth`、`@quill507/dsh-auto-approval-llm` | 无新版，留着 |

- [ ] 成功判据：`~/.dsh/profiles/web/node_modules/<pkg>/package.json` 的版本对上；`pnpm install` 退出 0。
- [ ] 回滚：从 `$BK/<p>` 拷回 `package.json` + lock 再 `pnpm install`。

### A2. 修 web profile 的 bundle 列表

- [ ] 从 `~/.dsh/profiles/web/package.json` 的 `dsh.profile.bundles` **删掉 `@deepseek-ai/dsh-cua-bundle`**（0.3.0 已退役，CUA 变内置设置）。
- [ ] 复核其它 bundle 行在 0.3.0 仍存在（`@deepseek-ai/dsh-experimental-inspector-profile` 仍在；`@deepseek-ai/dsh-base`/`dsh-web-app` 是随版本走的）。
- [ ] 成功判据：`dsh --profile web --dump-config` 能跑完、无 `disabling profile plugin row` 以外的报错。
- [ ] 回滚：拷回 `$BK/web/package.json`。

### A3. 升级 DSH 运行时

```sh
npm i -g @deepseek-ai/dsh@0.3.0-rc.2
dsh --version           # 期望 0.3.0-rc.2
```

- [ ] 成功判据：`dsh --version` 输出 `0.3.0-rc.2`；`node --version` 满足 `^24.22.3 || >=26.13.1`。
- [ ] 兜底：若 A1 时新版插件因 `engines.dsh` 被旧 DSH 拒装，就先做 A3 再回 A1。
- [ ] 回滚：`npm i -g @deepseek-ai/dsh@0.2.2-rc.5`。

### A4. 第一次启动 + 预检核对

```sh
dsh web 2>&1 | tee /tmp/dsh-web-030.log   # 或本机启动方式（见 _misc/dsh-global-launch.md）
grep -n "disabling profile plugin row" /tmp/dsh-web-030.log || echo "no row disabled"
```

- [ ] **成功判据**：没有 `disabling profile plugin row` 行；Web 能打开。
- [ ] 如果出现 `disabling profile plugin row <id>: <range>`：按下表处理（每一条都是**预检**判定，不是崩溃）：

| 行 | 处理 |
|---|---|
| `better-sidebar` / `auto-continue` / `market` 被禁 | 版本没升对，回 A1 |
| `llm-cursor-acp`（`dsh-bundle-cursor-acp`） | `dsh plugin --profile web allow-version dsh-bundle-cursor-acp@0.1.1 --dsh-version 0.3.0-rc.2 --accept-risk`，重启再看 |
| `deckline` | 见 A5 |

### A5. deckline profile

- [ ] 两种做法选一：
  - **(推荐)** 在本机 `/Users/bowhead/dsh-deck-studio/plugin/deck-studio/package.json` 把 `engines.dsh` 从 `>=0.1.7-0 <0.3.0` 改为 `>=0.1.7-0 <0.4.0-0`（或 `>=0.2.1-rc.2 <0.4.0-0` 与 npm 0.2.29 声明对齐），deckline profile 里该包是 `link:` 本地路径，改完重启即可；这是**你自己的插件**，改前 commit 一下便于回滚。
  - **(次选)** `dsh plugin --profile deckline allow-version dsh-plugin-deck-studio@0.2.4 --dsh-version 0.3.0-rc.2 --accept-risk`，暂不改源码。
- [ ] 成功判据：deckline profile 启动无 `disabling profile plugin row`，Deckline 面板出现。

### A6. 功能核对（逐项，别只看启动）

| 看什么 | 在哪 | 期望 |
|---|---|---|
| 右侧栏 | Web 右侧 | 出现（better-sidebar 0.35.1） |
| Plugins 页设置 tab | Plugins 页 | 出现（dshmarket 1.88.2 应已迁 `settings.section`；旧版会丢） |
| auto-continue 菜单 | 对话输入/菜单 | 出现 |
| auto-approval 设置页 | 设置 → 插件设置 | 出现（旧 inject 静默忽略，若丢是已知风险） |
| Cursor ACP | 设置 → Cursor ACP 模型 + 输入框右 quota 药丸 | 出现（豁免后） |
| agy-link 模型 | 模型列表 | 出现；看日志是否 `translation records unavailable` |
| CUA | profile 设置 | 不再有 bundle 行；内置设置可用 |
| 持久化 | 打开旧会话 | 旧历史能读（格式仍 4） |

- [ ] 任一项丢失：先查 stderr 与浏览器控制台，再回 07 §3 的判定；**不要**同时改多个插件排障。

### A6.5 迁移后深度验收（已升级环境从这里开始）

按 [10](./10-migration-test-playbook.md) 的六层清单执行：包/清单/静态 → 启动/装配 → 服务/API 行为 → 模型可见行为 → Session/持久化 → Web/Client/UI；再跑 [10 §五](./10-migration-test-playbook.md#五本机-profile-的专项核对2026-12-16-快照) 的本地插件专项。重点至少覆盖：

- [ ] 自定义 Web 路由/Fallback/Upgrade 的 `auth` 与 Cookie 迁移；
- [ ] `ctx.tools.register` 不再传 `{ when }`、`ctx.tools` 有可用 root；
- [ ] system-prompt 累计更新、`PromptAssembly.systemUpdates`、旧 Session 的 `working-directory/change`；
- [ ] PTC 默认 persistent/scoped REPL 与 `inspect` 输出；
- [ ] 旧 Session 打开/继续/压缩/fork，以及新事件被旧 reader 拒绝的行为；
- [ ] `compatibility.json` 中的豁免（cursor-acp）与残留静默降级（agy-link 写记录、旧 `dsh.client.inject`）。

### A7. 失败回滚（整体）

```sh
npm i -g @deepseek-ai/dsh@0.2.2-rc.5
# 还原两个 profile 的 package.json / lock / patch / compatibility
cp -a "$BK/web/"* ~/.dsh/profiles/web/
cp -a "$BK/deckline/"* ~/.dsh/profiles/deckline/
cd ~/.dsh/profiles/web && pnpm install   # 或本机既有安装方式
```

> 数据风险：0.3.0 写入的新事件（16 份 ack）**旧 0.2.2 读不了**，尤其是没有 `ignorable` 标记的 `workspace-root/change`。升级后如果又回滚，**升级期间产生的新会话**可能不可读；回滚前先备份 `~/.dsh/sessions/`。共享 Session 目录的多个进程不要混跑 `0.2.2` 与 `0.3.0`；opt-in SQLite 存储升级后旧版打不开。

---

## B. 本仓库（`ethan` 分支：产品树 + 四套语料）

> 机械步骤与验收命令以 [`_digested/_change_log/00-index.md`](../../_digested/_change_log/00-index.md) 的「同步操作手册」为准（**不要 merge**）；计划与落点见 [`0017-0.2.2-rc.5-to-0.3.0-rc.2-plan.md`](../../_digested/_change_log/0017-0.2.2-rc.5-to-0.3.0-rc.2-plan.md)。这里只列顺序与判据。

### B0. 前置

- [ ] 读 `00-index.md` 手册：`git fetch upstream --tags`；确认 `dsh-v0.3.0-rc.2` 存在。
- [ ] Node `24.22.3+`（本机 `v24.23.0` 合格）；`pnpm@11.28.5`。
- [ ] 备份 6 项例外（见手册第 2 步）；`git status` 干净（当前 HEAD `3d018650cd9`）。
- [ ] 记住**第 6 项例外** `scripts/verify-repository-references.{ts,spec.ts}` 要在新版上游脚本上**重基**，不能整文件 checkout。

### B1. Stage 0 · 对齐产品树

- [ ] `git read-tree -u --reset dsh-v0.3.0-rc.2`；回填 5 个本地目录；重基第 6 项。
- [ ] `pnpm run clean && pnpm install`。
- [ ] **内容级验收**（手册给出的两条：tag 树 vs index 树、集合 `comm`）必须为空。
- [ ] 回滚：`git read-tree -u --reset dsh-v0.2.2-rc.5` 后回填；或 `git reset --hard <备份点>`。

### B2. Stage 1 · 语料 1 `_digested/`

- [ ] `catalog.json` 的 `baseline` 改 `0.3.0-rc.2`；全部页面 `needs-recheck`；`claims.json` 指标更新（443 包 / 139 ctx / 41 seam / Notes 190·2653 / spec 2462·e2e 470·snapshot 531 / Node 范围 / vendor rc.12）。
- [ ] `node _digested/ref-sweep.mjs _digested --quotes` 建命中清单（预期集中：notes 归档、`dsh-session` 拆包）。
- [ ] 按 [0017 计划 §三 3.1](../../_digested/_change_log/0017-0.2.2-rc.5-to-0.3.0-rc.2-plan.md) 的 12 项落点逐条改；SVG 重绘后 `rsvg-convert` 看图。
- [ ] `node _digested/render-indexes.mjs` + `node _digested/verify.mjs` 绿。

### B3. Stage 2 · 其余三套语料

- [ ] `_faq_on_digested/`：`00-baseline.md`、硬数字、Node 脚本、`dsh-session-store`、React 19（按 0017 §三 3.2）。
- [ ] `_dsh_plugin_agent_ready_development/`：基线只进 `_coverage/00-corpus-maintenance.md`；卷二插件契约同步（0017 §三 3.3）。
- [ ] `_misc/`：`00-index.md` 加本手册条目；`dsh-global-upgrade` 脚本的 Node 守卫改新范围并加 0.3.0 插件前置（0017 §三 3.4）。

### B4. Stage 3 · 收口

- [ ] 写 `_digested/_change_log/0017-0.2.2-rc.5-to-0.3.0-rc.2.md`（照 0016 收口页结构；本页的「执行状态」改成已完成项）。
- [ ] 全套门禁（0017 §七）：五份 `verify.mjs`、`render-indexes --check`、`ref-sweep --quotes`、`verify-repository-references` + 它的 spec、`pnpm run test:docs`、`git diff --cached --check`。

---

## C. 顺序总表

```
A0 备份 → A1 升插件 → A2 改 bundle 列表 → A3 升 DSH → A4 启动+预检 → A5 deckline → A6 功能核对 → A7(需要时) 回滚
B0 前置 → B1 产品树 → B2 语料1 → B3 语料2/3/4 → B4 收口
```

A 与 B **互不依赖**：A 改 `~/.dsh/profiles/`；B 改这个仓库。可以先 A 后 B，或只做其中一边。

---

## D. 不做什么（防误操作）

- **不要**把 `~/.dsh/profiles/` 里的插件写进本仓库或反过来；两者是不同作用域。
- **不要**在 B 里 merge upstream；只用 `read-tree` + 重基（00-index 有原因）。
- **不要**升级时同时改多个插件排障；一次只动一个变量。
- **不要**把 URL 里的人 `blob/master/` 改成 `blob/dsh-v0.3.0-rc.2/`（CORPUS-CHARTER 规则，仍适用）。
- **不要**默认给第三方插件开 `allow-version`——豁免有崩溃/数据丢失风险，要逐条明确接受（本页只对 3 个精确对给出）。
