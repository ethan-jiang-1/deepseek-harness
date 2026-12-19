# 03 · DSH 门禁网络实测盘点：三层接线、五种脚本形态与三大盲区现场

前面的原理和经济学，如果落不到真实的代码仓库结构上，就很容易变成空谈。这一篇把 DSH 主仓的整套检查网络拆开：它到底在哪里触发、有哪几种写法、哪些地方硬得惊人、又有哪些**拿命令行当场就能复现的真漏洞**。

![DSH 门禁网络三层接线与三大实测盲区拓扑](./figures/dsh-gate-topology.svg)

---

## 一、接线不在一处：查门禁必须同时看三张网

很多新人排查“为什么 PR 跑了一个没在 `run-gates.ts` 里见过的检查”时，只看一个入口。DSH 自己的 [包表面防御规范](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/defensive-patterns/package-surface.md) 明确提醒：要找全一条规则到底在哪生效，必须同时查三处：

1. **本地 Git 钩子（[`lefthook.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/lefthook.yml)）**：
   - `pre-commit` 只看暂存区（`{staged_files}`），追求**亚秒到秒级**响应：用无类型推断的 [`.oxlintrc.staged.json`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.oxlintrc.staged.json) 自动修复格式、检查归档 Agent Note 不可篡改（`verify-archived-agent-notes.ts`）、检查 `vendor/` 清单、检查尾部空白（`git diff --cached --check`）。
   - `pre-push` 只跑增量 `pnpm run typecheck`。
   - **设计原则**：首行注释直白写着——本地检查点必须快，穷举矩阵全部留给远端 CI。
2. **集中 DAG 调度器（[`scripts/run-gates.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/run-gates.ts)）**：
   - 统一调度 **24 个命名 Mode**（`ci-primary`、`ci-linux-primary`、`ci-static`、`ci-coverage`、`hygiene`、`doc-sync`、`doc-quick` 等）。
   - 把“谁先跑、谁失败算整个流失败、并行上限是多少”收归代码，[`docs/development.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/development.md) 不手抄清单（单一事实源）。
3. **GitHub `Policy` 合并策略与发布工作流（[`.github/AGENTS.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.github/AGENTS.md)，共 41 个工作流文件）**：
   - **不在 `run-gates.ts` 里，但卡着合并和发布**：例如 `Policy / Pre-Merge Check` 在纯 Node（无预装依赖）下运行 [`scripts/pre-merge-check.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/pre-merge-check.ts)，校验版本同步、冻结锁文件安装、升级指南目录，并构建 Host/Client 契约；发布流独占 `verify-npm-install-layout.ts`。
   - 它的核心开关机制是**渐进式三档变量**（`MERGE_POLICY_MASTER_DIFF` / `PRE_MERGE` / `HEAD_DIFF`），支持 `off` / `report` / `block`，且**缺失或未知配置一律按 `report`（只警告不阻断）处理**，保证新策略默认不误杀全队合并。

---

## 二、网络里的五种脚本形态：哪些真正有威力？

在 `scripts/` 里实测清点，检查脚本并不是铁板一块，而是混着五种强弱迥异的形态：

| 形态 | 实测数量 / 代表 | 它到底判什么 | 工程含金量 |
|---|---|---|---|
| **① 独立校验脚本**（`verify-*.ts` 实现） | **61 个实现**（另有 45 个同目录 `.spec.ts`，共计 106 个 `verify-*.ts`） | 领域图层、工作区约束、文档词数、双语配对等 | 取决于判定面（图检查极强，文本字段较弱） |
| **② 生成器 + `--check` 孪生** | **17 对**（`package.json` 含 `gen-* --check`） | 重新从源码推导目录/清单，与已提交文件逐字节比对 | **极高**：直接把“手写清单必过期”变成不可能 |
| **③ 独立体检脚本**（`check-*.ts/.sh/.py`） | **4 个** | 文件命名规范、工作区约束、`vendor/` 清单、macOS 部署目标 | 高（聚焦单一硬不变量） |
| **④ 流程政策测试** | **3 个**（`test:approval-policy`、`test:issue-management`、`test:stale-pull-requests`） | 检验 `.github/` 下的加权审批策略、Issue 管理与过期 PR 提醒规则是否仍符合成文规定 | 高，把治理流程本身代码化 |
| **⑤ 证据车道** | 单测、覆盖率、`snapshots`、性能基准、产物冒烟 | 真实执行代码并比对产出 | 决定行为正确性（但部分如性能基准刻意只作观测提醒） |

### 最值得学习的亮点：用测试守住“检查配置自己”
DSH 很清楚“如果谁把 Linter 配置改松了，所有代码检查等于白搭”，所以在四处专门写了**守卫门禁自身的测试（Meta-tests）**：
- [`lint-rule-fingerprint.spec.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/lint-rule-fingerprint.spec.ts)：把 `.oxlintrc.json` 规范化后算 SHA-256 指纹，钉死 11 个 overrides 与三套 profile 的启用规则数（`source: 89`、`example: 88`、`test: 84`）。
- [`oxlint-contract.spec.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/oxlint-contract.spec.ts)：在临时目录复制真实配置、写入故意写错的探针文件，验证 Oxlint 真的能匹配到正确的 Host/Client `tsconfig` 并打出预期报错。
- [`ci-workflow.spec.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/ci-workflow.spec.ts)：解析 `.github/workflows` YAML，拦截 runner 标签、并发组、缓存路径等结构性漂移。
- [`verify-no-unknown-casts.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/verify-no-unknown-casts.ts)：基线棘轮锁死历史 `as unknown` 存量。

---

## 三、按对象分七大家族：同一组全绿 ≠ 强度一样

`run-gates.ts` 按**被检查的对象**把 leaf 分成七大类，但注意——**对象家族和可判定性是两条完全正交的轴**：

| 对象家族 | 典型检查 | 实际落在哪几行判定面（对照 [`01`](./01-decidability-ladder-and-verdict-scope.md)） |
|---|---|---|
| **生成目录** | 工具目录、配置目录、服务目录、能力接缝图 | ① 字节一致 + ④ 图结构（单源派生） |
| **包与合同** | `verify-export-jsdoc`、`verify-type-equiv`、可选依赖闭合 | ③ 类型契约与源码一致性 |
| **产品可达性** | `verify-product-use`、`verify-default-product-isolation` | ④ 依赖图与发布隔离 |
| **文档** | 断链、锚点、词数预算、双语配对、禁用词 | ① 格式 + ⑦ 预算 + ⑧ 工件结构（**强度横跨三档**） |
| **客户端界面** | `verify-client-domain-graph`、`verify-client-ui-i18n` | ④ 领域分层 + ③ 文案字典归属 |
| **会话与持久化** | 格式目录、持久化类型变更确认、事件词表 | ③ 契约 + 版本演进检查 |
| **Agent Note 治理** | Note 树骨架、归档防篡改哈希 | ⑧ 结构 + ① 哈希封存 |

> 读门禁日志时务必记住：**文档组“全部通过”，里面既包含“100% 算死的断链检查”，也包含“只查了字数没查对错的词数预算”**——聚合绿灯总结的是对象，不是证明强度。

---

## 四、三个可直接复现的真实盲区

下面三个盲区不是猜测，在当前仓库可以直接通过读源码或跑命令看到现场：

### 盲区 ①：空语料安静通过（实测 `0 aligned, exit=0`）
看 [`scripts/verify-skill-invocation-metadata.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/verify-skill-invocation-metadata.ts#L31-L38) 的核心发现逻辑：

```ts
function skillDirectories(root: string): string[] {
  const skillsRoot = resolve(root, '.agents/skills')
  if (!existsSync(skillsRoot)) return []
  return readdirSync(skillsRoot, { withFileTypes: true })
    .filter(entry => entry.isDirectory() && existsSync(resolve(skillsRoot, entry.name, 'agents/openai.yaml')))
    .map(entry => entry.name)
    .sort()
}
```

而仓库里的 [`.agents/skills/.gitignore`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/skills/.gitignore) 只有一行：

```gitignore
*/agents/openai.yaml
```

因为 `openai.yaml` 被忽略了，干净检出树里根本没有这个文件；脚本又**没有写“目录为空就报错”的守卫**，于是实跑结果是：

```sh
$ pnpm exec tsx scripts/verify-skill-invocation-metadata.ts
verify-skill-invocation-metadata: 0 cross-product skill policy pair(s) aligned.
# exit code: 0
```

虽然 [`scripts/AGENTS.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/AGENTS.md) 明确写着“Source-ownership gates must guard against an empty or narrowed corpus”（例如公共基线库 [`scripts/baseline-inventory.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/baseline-inventory.ts#L100-L104) 就对 `packages/`、`apps/`、`scripts/`、`website/` 4 大目录做了存在性守卫），但这条纪律**没有推广到所有语料检查**。

### 盲区 ②：只查 YAML 壳子，不查正文里的命令还能不能跑
同一份 `verify-skill-invocation-metadata.ts` 只检查 `SKILL.md` frontmatter 的 `disable-model-invocation`、`user-invocable` 这几个布尔字段，**完全不读正文**。在全仓 **23 个 `.agents/skills/` 目录**（含 20 个 `dsh-*` 技能）里，有 **13 个**都在正文里给出了具体的 `pnpm` 或 `verify-*` 操作命令——如果某个脚本改了名或删了参数，元数据检查照样稳稳亮绿灯。

### 盲区 ③：有“结果汇总”，没有“效力账本”
`run-gates.ts` 已经做到了极好的结果透明（区分 `passed`、`failed`、`skipped` 与 `NON-BLOCKING`），但全仓没有任何记录回答：**“过去三个月里，这 61 个 `verify-*` 校验实现（连同 45 个自测共 106 个脚本文件）各自真正拦住过几次 Bug？”** 没有这个账本，类似盲区 ① 这种空跑了半年的检查，就永远混在绿灯阵列里没人清理；同时“故意做成非判定提醒”的性能基准（`benchmarks/`）也混在同一个绿灯界面里，容易被下游读者误读成“性能全面合格”。

---

## 五、本篇所有数字的复算命令（授人以渔）

规模数字会随代码演进变化，复核时请以以下命令在目标 commit `B` 上重算为准：

```sh
# 1. verify-* 脚本总数与同目录单测数量
git ls-tree -r --name-only $B scripts/ | grep -cE '^scripts/verify-[^/]*\.ts$'
git ls-tree -r --name-only $B scripts/ | grep -cE '^scripts/verify-[^/]*\.spec\.ts$'

# 2. 独立体检脚本（排除 .spec.ts）
git ls-tree -r --name-only $B scripts/ | grep -E '^scripts/check-[^/]*\.(ts|sh|py)$' | grep -v '\.spec\.ts$'

# 3. 生成器 + --check 孪生数量
git show $B:package.json | grep -c 'gen-.*--check'

# 4. 四族抑制标记行计数（packages 与 scripts 范围）
git grep -n -E 'oxlint-disable|v8 ignore|jscpd:ignore-start|@ts-expect-error' $B -- packages scripts

# 5. Skill 目录数
git ls-tree -d --name-only $B .agents/skills/ | wc -l
```
