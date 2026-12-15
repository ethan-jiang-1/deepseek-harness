# 05 · SDK、Headless、ACP 与编排脚本

这一章是**非 Web 产品面**：SDK profile、headless 运行、ACP 自动化、以及自定义编排脚本会碰到的接口变更。

---

## 1. SDK

- **新增 `cordis_inspect` 工具**：`sdk` profile 加了 cordis 运行时检查工具（`docs/upgrade-guide/v0.2.3-alpha.2/sdk-cordis-inspect/guide.md`）。
- **`cordis_inspect` 三合一**：`cordis_inspect_list` + `cordis_inspect_query` 合并为 `cordis_inspect`（`docs/upgrade-guide/v0.2.2-rc.3/cordis-inspect-tool/guide.md`）。
- **`cordis-inspect-providers-host-runner`**（`docs/upgrade-guide/v0.2.3-alpha.2/cordis-inspect-providers-host-runner/guide.md`）：`@deepseek-ai/dsh-tool-cordis/host` 入口删除；Host inspect provider 由 `cordis-host-runner` 注册。
- SDK 里的 `ctx.sessionData` 路径：fork/create 走 `ctx.sessionData`（见 01 §2），旧 `SessionStore` 重载没了（`docs/upgrade-guide/v0.2.2-rc.3/session-fork-source/guide.md`、`docs/upgrade-guide/v0.2.3-alpha.3/session-construction-data/guide.md`）。
- 新增 `dsh-sdk-preset`：`official-bundles` 里新增 `sdk-preset` profile（`dsh-base` + `dsh-sdk-app` + `dsh-sdk-preset`），`sdk` 与 `sdk-minimal` profile 不变（[bundles.ts](../../packages/util/official-bundles/src/bundles.ts)）。

---

## 2. Headless

- **`headless` profile 需要 agent preset registry 才能按 ID 恢复 Session**（`docs/upgrade-guide/v0.2.3-alpha.2/headless-session-preset/guide.md`）。
- **unrecorded-session-preset**（`docs/upgrade-guide/v0.2.3-alpha.4/unrecorded-session-preset/guide.md`）：没有记录的 agent preset 的 Session 在 Web/Desktop 第一次起 turn 时会记一个；**headless 一次性 runner 之后拒绝接管它**。
- `apply_patch` 默认 ON 同样影响 headless 的工具集（见 02 §2）。
- 快照/回放夹具：headless 的 tool set、`list_agents` 返回形状、时间上下文包裹文本都会变（见 03/02）。

---

## 3. ACP

- `packages/acp/` 仍存在（`acp` 应用与 `acp` 协议包），本轮**没有** ACP 领域的破坏性指南。
- ACP 作为 `acp` profile：`apply_patch` 默认 ON；`tool-fs`、`ts` 工具面随 02 变。
- 第三方 ACP 插件（例如 `dsh-bundle-cursor-acp`）不依赖 DSH 的 ACP 包；它依赖的 `dsh-llm` / `dsh-subprocess` 接口本轮未变（见 07）。

---

## 4. 编排脚本 / 自动化

- **组合：** 脚本若生成 `cordis.yml`：
  - 行名必须避开已删除包（见 00 §三 P0）；
  - `@deepseek-ai/dsh-session` 的行改 `-store`；
  - 完整 Web 组合补 `ui-slots` / `ui-primitives` / `ui-dockkit` 三行；
  - `cua-bundle`、`personalized-recommendations`、`deepseek-chat-import` 的 bundle 启用写法删掉（前两者退役、第三者变内置）。
- **持久化变更：**
  - 生成 Session 事件的脚本要按 16 份新 ack 检查（见 01 §7）；
  - 生成的日志不能给旧版本读。
- **`cordis.yml` / patch 解析：** Loader `1.0.0-rc.9` 起按 YAML 1.2 严格解析；脚本生成的畸形 entry 会被拒。
- **profile 包解析**：`bundle-row-package-selection` 改变「profile 里装同名包覆盖 bundle 行」的行为（见 01 §5）——编排脚本如果靠 overlay 覆盖官方行，要改成 disable + 按路径插入。
- **`dsh --profile <p> --dump-config`** 是核对的权威入口；派生值（如 `applyPatch`）**不会**出现在 dump 里。
- **CLI 入口**：`apps/cli/src/bin.ts` 的 `runCli` 公开签名未变（`RunCliOptions` 含 `packageManager`、`manageDesktopProfile`）。

---

## 5. 兼容性豁免与版本检查（脚本会用到）

```sh
# 列出某 profile 的豁免记录
dsh plugin --profile <name> version-exemptions

# 给一个精确的 包@版本 × 运行时 开豁免（有崩溃/数据丢失风险，需明确接受）
dsh plugin --profile <name> allow-version <pkg>@<ver> \
  --dsh-version <runtime> --accept-risk

# 撤销
dsh plugin --profile <name> revoke-version <pkg>@<ver> --dsh-version <runtime>
```

- 豁免写在 profile 的 `compatibility.json`；`--dsh-version` 必须是当前运行时版本（如 `0.3.0-rc.2`），升版后要重开。
- 安装命令（`add` / `install <specs>`）在 pnpm 运行前就按 registry 的 `engines` + `peerDependencies` 判定，不满足直接拒绝（`incompatible-version`）。
