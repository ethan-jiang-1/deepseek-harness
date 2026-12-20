# `_dsh_plugin_agent_ready_development` 语料证据与维护说明

> 复核日期：2026-12-19。现行源码与文档核验基线：release tag `dsh-v0.3.0-rc.4`（tag commit `22a53e17f6b4c38096bfa655da76c46f2f9887b3`）。本页记录核验范围、结构约束和重审路径，不复制教学正文。核验基线只标明本轮对着哪个版本核实，不代表永久兼容承诺。

当前引用政策：**链接不带版本**。目录外引用一律指向 DSH 仓库的 `master` 分支，使一条引用在各轮同步之间保持同一 URL，版本升级不产生语料 diff；核验版本仅登记在本页，不写进每条 URL 或其他正文页。历史证据用 release tag、PR、日期与准确提交标题定位，不在维护文件中写 Git commit 标识。这一政策在 0013 轮生效：此前链接钉在 release tag 上，每轮同步产生约 320 行纯 URL 替换，而那些目标文件在相邻 tag 之间多数逐字节相同，版本号在链接里不承载信息。配对清单仍证明 DSH 主仓的发现与排除机制，但本地新增排除项不是发布版本事实。语料自身不继承 DSH 主仓的配对制度。

历史基线勘误：2026-09-16 与 09-23 条目分别对应 `dsh-v0.1.5-rc.1` 与 `dsh-v0.1.5-rc.2`；曾误写为 `dsh-v0.1.7-rc.1` 的基线标识已在 0008 轮复原。以下历史条目保留各轮版本与结果，不充当当前状态。

## 1. 专题定位

`_dsh_plugin_agent_ready_development/` 是以 DSH 固定版本一手来源为依据的三卷互补语料：`01-general-repo-harness/` 提炼不依赖 DSH 代码的通用 Agent-Friendly Repository 工程学，`02-dsh-plugin-harness/` 沉淀独立 DSH 插件仓库的专属开发模型与实战 Harness，`03-dsh-sdlc-reference/` 提供 DSH 主仓原生研发流程的精确条款与一手证据字典。它不声称 DSH 正式采用一套名为 Spec-driven Development 的方法；三卷均独立依据 DSH 源码、文档、规则、Skills、workflow 和 git 历史，不依赖其它研究语料。

根落地页 `00-index.md` 是独立语料的介绍、三卷目录树、三类外部读者的速通与完整落地处方、五条底层认知跃迁、十六项可抽取工程实践总索引与维护入口。`01-general-repo-harness/`（`01`–`12`）覆盖零历史 agent 参与回路、知识归属与双轨目录、Skills 程序性记忆、改动爆炸半径四级阶梯、可执行反馈与八类门禁、动态运行时四面镜、能力边界与语义盲区、仓库分类学、可扩展平台与多仓协同可读性、通用新仓四件套蓝图、长周期防规格漂移与决策新陈代谢，以及存量老仓库（Brownfield Repo）10 项体检打分表与三阶段指纹棘轮改造实战；`02-dsh-plugin-harness/`（`00`–`08`）覆盖插件能力一页选型路由与四层工程结构、Day-1 单包 Host Bundle 样板与安装脚本安全边界、插件核心心智词对（根 `ctx` vs `agent.ctx`、`Tool / Command / Skill`、`Typert @Remote`、`Volatile<T>`）、DSH 会话压缩与存活矩阵、三种插件仓库拓扑（含外部仓 `window.__ModuleLoader__.load` lazy-CJS 客户端打包模板与 `TypertRemoteService` 跨端 RPC）、Cordis 六条防御契约与 `Model Experience` 预算、独立插件仓双面 `verify-plugin.mjs` 门禁与无密钥会话回放 CI、12+ 个宿主可注入底座服务货架与五大扩展原语配方，以及 8 大高频故障 1 分钟排障速查表与 Postmortem `0001`–`0004` 插件视角深度复盘；`03-dsh-sdlc-reference/`（`01`–`12`）按研发全生命周期六阶段串联并逐题提供 Agent Note、Issue/PR、`Plan`、门禁路由、散文标准、评审、堆叠 PR、Web seam 历史样本、意图入口、加权批准、多通道发布与契约证据的精确参考，且全系 12 篇均配有顶层外部借鉴切面导读。迁移到独立研究问答语料的历史案例不再作为本语料的前置卷。

每个目录都有落地页：卷目录用 `00-map.md`，其余目录用 `00-index.md`。根 `AGENTS.md` 拥有全语料三卷互斥准入红线与高信噪比写作常设约束；三个主题卷的 `00-map.md` 专职担任本卷边界守门契约（适配场景、准入/禁入红线、随 DSH 版本更迭重锤时的防跑偏三问与直接内容清单），各自的 `00-index.md` 拥有面向已进卷读者的完整选型路由和阅读地图；图示目录的 `00-index.md` 还标明每张 SVG 的正文 owner。

专题所需的教学上下文、图与维护说明都在本目录内；目录外引用只指向 DSH `master` 分支的源码、文档、规则、Skills 与 Agent Notes，不依赖其它研究语料。本页拥有语料的层级、证据范围、`.github/` 纳入原则、独立发行约束、图文分工与重审入口；这些是研究语料自身的维护信息，不写入或修改 DSH 的 Agent Notes。

## 2. 已核验来源

- Agent Note 规则、implemented/archive 子树规则、quality-gates 决定与 archive skill；
- root、packages、docs、`.github` 的 `AGENTS.md`；
- architecture、glossary、Cordis primer、extension cookbooks、package READMEs 与生成 catalogs；
- Issue/PR templates、`issue-management/policy.mjs`、config 与 policy tests；
- `issue-policy.yml`、`issue-lifecycle.yml`、`ci.yml`、real-provider e2e、docs/release workflow 的触发边界，以及 Dependabot config；
- Plan subsystem、package README、implementation 和 coding preset；
- 固定基线中 `.agents/skills/` 的 23 个 repository development Skills（其中 20 个以 `dsh-` 命名，含 `dsh-doc-writing`、`dsh-cua-macos-signing`、`dsh-pr-description`、`dsh-public-content-check`、`dsh-session-projection`，且 `agent-experience/SKILL.md` 为指向 `packages/preset/agent-preset/skills/dsh-doc/references/tool-design.md` 的薄入口文档），涵盖决策新陈代谢、文档/PR 规范、客户端体验/环境、故障恢复与评审交付五组；
- `packages/skill/{skill,skill-filesystem,tool-skill}` 的 runtime Skill registry、provider discovery 与 model-facing loading；
- `packages/extensions/tool-cordis`、`cordis-host-runner` 源码、生成 tool catalog 与 package trust stance；
- `scripts/run-gates.ts`、testing policy 和相关 process Agent Notes；
- Web capability seam 的四个历史 commit 与当前 Agent Note；
- 2026-09-24 轮新增：`CONTRIBUTING.md`、`.github/review-ownership/**`（README、`approval-policy.json`、`check-approval.mjs`、`blame-ownership.mjs`、`blame-production.py`）、`scripts/release/**`、`native/system/docs/release.md`、`python/development.md` 的发布节、`apps/desktop/README.md` 的 Release versions 与 Windows EV signing 节、`docs/session-format-status.md`、`docs/persistence-changes/releases/`、`docs/postmortem/`，以及发布/预览/评审 workflows（`release`、`release-publish`、`release-vendor`、`release-vendor-publish`、`node-addon-system-release`、`python-release`、`docs-pages`、`build-preview-cloudflare`、`weighted-approval`、`weighted-approval-review-event`、`ci-master`、`sandbox`、`e2e`）；
- 2026-09-24 轮新增：git 历史证据——22 个 `dsh-v*` tag 序列、相邻 tag 的 commit 区间、merge 与 squash 并存的落地形态、`rel/dsh-0.1.7-rc.1` → PR #5073 → tag `dsh-v0.1.7-rc.1` 所指 release commit 的发布样本。
- 2026-09-24 深挖轮新增：`.agents/notes/AGENTS.md` 的 supersession check 常设指令、no-index Agent Note（`archived/process/2026-07-19-remove-generated-agent-note-index.md`，0011 轮复核该 triplet 已归档）、`.agents/notes/README.md` 的 “Alternatives considered — mandatory” 与 “Layout and naming” 两节；基线四类 Note 目录英文计数复核（implemented 972、archived 1279、rejected 28、proposed 39，六个 class 目录齐全；0009 独立反查勘误：前三数实为 en+zh 合计口径，rc.1 英文实测 486、639、14，proposed 39 为英文口径无误）、AGENTS.md 总数 22、`.agents/skills/` 14 个目录（12 个 `dsh-` 前缀）复核；语料全部 92 个唯一钉版路径、28 个锚点、29 条带出处引文经脚本 + 人工逐字回对。
- 2026-09-24 第四段新增：`packages/README.md`（分组表、release expectations、依赖方向）、`packages/AGENTS.md`、`snapshots/AGENTS.md`（session fixture 放置与世代规则）、`vendor/README.md`（vendoring manifest 与本地修改日志）、`scripts/doc-budgets.manifest.json` 与 `scripts/translation-pairing.manifest.json`、`docs/cordis-tutorial/index.md` 与 `07-into-the-harness.md`、`docs/user/develop/{basic,framework,practice}/**`（basic 的 index/config/tool/publish 与 framework、practice 各页开篇）、根 `README.md` 的 Run 节、`.github/AGENTS.md`、`docs/subsystems/README.md`；`package.json` 的 `gen:*`/`verify:*-catalog` 命令族清点。
- 2026-10-18 轮新增（上下文纪律页）：`native-development-model/03-context-and-drift.md` 及其图 `figures/context-discipline-layers.svg`。来源：`docs/architecture.md` 的 Session log 节、`docs/subsystems/compaction.md`、`docs/AGENTS.md` 的文档层级/slop/预算三节、`docs/i18n/README.md`、`packages/compaction/{compaction,compaction-basic}/README.md`、`packages/plan/plan-mode/README.md`、`packages/goal/{goal,tool-goal}/README.md` 与 `goal-round-driver/{README.md,src/prompt.ts}`、`packages/todo/tool-todo/{README.md,src/types.ts}`、`packages/skill/tool-skill/README.md`、`packages/experimental/{session-search,tool-session-query}/README.md`、`packages/subagent/subagent-{fork,spawn}-in-process/README.md`、`.agents/notes/{AGENTS.md,README.md,implemented/AGENTS.md,archived/AGENTS.md}`、`.agents/notes/rejected/architecture/2026-06-16-typed-event-schemas.md`、`.agents/notes/archived/process/2026-10-14-experimental-dependency-policy.md`、`.agents/notes/archived/simplification/2026-08-30-jsonl-only-session-persistence.md`、`.agents/notes/archived/architecture/2026-07-28-dsh-native-typescript-source-launch.md`、`.agents/notes/archived/process/2026-07-19-require-agent-notes-for-non-trivial-changes.md`、`scripts/{doc-budgets.manifest.json,verify-upgrade-guides.ts,archived-agent-notes.ts}`；历史样本按日期、PR（#3339、#3906、#4442、#3548）与准确提交标题定位。验证：`node verify.mjs` 通过（36 Markdown、2 scripts、27 SVG）；`node verify.test.mjs` 通过（1 个接受用例 + 8 个负例）；新图经无头浏览器渲染并人工看图，确认无溢出与重叠。引用政策与证据分级不变。
- 2026-10-18 复核轮（第三轮 review 修正）：`native-development-model/03` §1 的「写入门槛」断言补上内容与 owner 指针——只有代码、测试与现有文档表达不了的长期取舍才写 Note、机械与局部改动豁免，写入条件由 `sdlc-reference/01` 拥有；`sdlc-reference/01` 归档段的「只追加新三元组的哈希」改为「新封存文件各自的哈希」（manifest 按文件记条目，对照 `scripts/archived-agent-notes.ts`）。验证：`node verify.mjs`（36 Markdown、2 scripts、27 SVG）与 `node verify.test.mjs`（1 接受 + 8 负例）重跑通过。

【0008 复核：本条挂账已关闭】上游已把该 note 整篇重写为 "Cordis runtime inspection and runner isolation"，与两工具现状对齐；工具面在 0.1.7 线收敛为 `cordis_inspect_list`/`cordis_inspect_query` 两只读工具，持久安装走 plugin_manager。下文为 0007 时的原文记录：implemented Agent Note [`2026-07-08-self-referential-cordis-toolset`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/archived/feature/2026-07-08-self-referential-cordis-toolset.md) 仍用 `cordis_inspect` / `cordis_mount` / `cordis_unmount` 三个工具的旧词汇描述动态 Plugin，而 [`tool-cordis` source](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/extensions/tool-cordis/src/index.ts)、生成 [`tool catalog`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/tool-catalog.md#deepseek-aidsh-tool-cordis) 与 package README 在 0.1.5 线曾列出七个工具。`repo-harness/06` 已按 0.1.7 线改述为两工具。

## 3. 结构与叙事约束

1. 三卷互补但独立且按 `01` → `02` → `03` 编号自明：`01-general-repo-harness/` 拥有跨语言通用仓库入口、工具、门禁与防漂移机制；`02-dsh-plugin-harness/` 拥有独立 DSH 插件仓的拓扑、Cordis 契约与专属验证门禁；`03-dsh-sdlc-reference/` 拥有 DSH 主仓变更主线的精确条件、状态与例外。任何一卷都不要求先读另一卷，也不把迁移到问答语料的历史案例当作前置知识。
2. 重要术语在新手层首次出现时同时给出英文名称和中文解释；后文保留仓库与 GitHub 中可搜索的英文名称。
3. 主链不把 Issue、proposed Note 和 Plan Mode 画成统一必经顺序；三者是条件入口，承载持久决定理由的变更的共同义务是 owning Agent Note（机械/局部编辑豁免，与上游收窄后的标准一致）。
4. `.github/` 是远端执行面，而非只在 Issue 小节中出现：模板、trusted policy、Project lifecycle、PR CI、自动依赖 PR 和相邻发布 workflow 各自标明职责。
5. Plan Mode 与 sandbox/approval policy 分离；`plan/mode` 只保存 `{ active }`，计划正文不属于该 event。
6. 本地 relevant evidence 与 PR CI matrix 分离；repository scripts 拥有检查逻辑，workflow 拥有触发、runner、权限、并发和聚合。
7. Semantic review 不被描述成人类独占动作。`dsh-code-review` 可由人或 agent 执行；human-review policy 约束的是人类作者 PR 的 metadata 适用范围。
8. Web seam 案例只证明 commit tree 中的 proposal、delivery bundle 和 implemented record，不证明 Issue、Plan、review、local commands 或 GitHub checks。
9. 本页拥有独立研究语料的发行边界：这些文件不是 bilingual product docs 或 website source，不创建 pairing sidecar 或站点投影。
10. 专题不引用其它研究语料，也不从其它语料加载校验逻辑；引用 DSH 时先在正文讲清结论，再用 blockquote 摘录关键原文，并标明 DSH 中的具体 owner 与可核对事实。
11. `03-dsh-sdlc-reference/` 独立定义 DSH 主仓变更流的条件、状态与例外，不依赖迁出的 Tutorial；`01-general-repo-harness/` 独立回答仓库怎样帮助 coding agent 理解、修改和验证系统。各卷通过可选内部链接协作，不复制对方拥有的详细事实。
12. Development Harness 从一个 fresh-agent 场景起步，再引入 legibility、procedural memory、paved road 与 inspectability；抽象术语不能成为新读者的前置条件。
13. `.agents/skills/` 的 repository development Skills 与 `packages/skill/` 的 runtime Skill capability 分开说明；相似的按需知识思想不能被误写成共享同一 registry 或调用机制。
14. Skills 拥有情境化工作流程，`AGENTS.md` 拥有 standing orders，repository gates 拥有确定性检查，`.github/` workflows 拥有远端调度，Agent Notes 拥有决定理由，current docs/source 拥有当前行为。
15. 每个目录必须有落地页（`00-index.md` 或 `00-map.md`，不用 `README.md`——仓库的 bilingual pairing 门禁把任意 `README.md` 当产品文档语料）；落地页负责目录导航，不复制 `00-index.md` 的教学叙事或本页的维护细节。

## 4. 图示

现有 SVG 分属 [通用仓库 Harness 图示清单](../01-general-repo-harness/figures/00-index.md)、[DSH 插件仓 Harness 图示清单](../02-dsh-plugin-harness/figures/00-index.md) 和 [DSH SDLC 参考图示清单](../03-dsh-sdlc-reference/figures/00-index.md)；各清单拥有文件名与正文映射。主题 Markdown 不跨目录引用图，根入口与 `_coverage/` 不拥有图。正文引用图后继续提供可搜索的机制与来源。每张 SVG 还提供与 `viewBox` 一致的固有尺寸，以及由 `role="img"`、`aria-labelledby="title desc"`、`title` 和 `desc` 组成的无障碍元数据。

## 5. 重审触发路径

以下路径在上游同步中变化时，将对应章节与图列为“需复核”，再检查它们：

- `.agents/notes/**`、`.agents/skills/**`；
- `.github/AGENTS.md`、`.github/ISSUE_TEMPLATE/**`、`.github/pull_request_template.md`、`.github/issue-management/**`、`.github/workflows/{ci,issue-policy,issue-lifecycle,e2e}.yml`、`.github/dependabot.yml`；
- `packages/plan/plan-mode/**`、`docs/subsystems/{plan,sandbox,approval}.md`、`packages/preset/agent-preset/**`、`packages/preset/agent-preset-registry/**`、`packages/bundle/web-app/presets/**`（0.1.7 线起 preset 重设计：旧 `packages/preset/agent-presets/**` 已删）；
- `packages/skill/{skill,skill-filesystem,tool-skill}/**`；
- `packages/extensions/{tool-cordis,cordis-host-runner}/**`；
- `AGENTS.md`、`packages/AGENTS.md`、`docs/{AGENTS,architecture,glossary,cordis-primer,testing}.md`、`docs/cookbook/**`；
- 2026-09-24 轮新增触发路径：`CONTRIBUTING.md`、`.github/review-ownership/**`、`scripts/release/**`、`.github/workflows/{release,release-publish,release-vendor,release-vendor-publish,node-addon-system-release,python-release,docs-pages,build-preview-cloudflare,weighted-approval,weighted-approval-review-event,ci-master,sandbox,e2e}.yml`、`apps/desktop/README.md`、`native/system/docs/release.md`、`docs/session-format-status.md`、`docs/persistence-changes/releases/**`、`.agents/notes/implemented/process/2026-08-10-npm-release-sequences.md` 与同目录的 approval 系列笔记；
- `scripts/run-gates.ts` 与专题引用的 generated catalog owners；
- 2026-09-24 深挖轮新增触发路径：`packages/README.md`、`packages/AGENTS.md`、`snapshots/AGENTS.md`、`vendor/README.md`、`scripts/{doc-budgets,translation-pairing}.manifest.json`、`docs/cordis-tutorial/**`、`docs/user/develop/**`、根 `README.md` 的 Run 节；
- 2026-10-18 轮新增触发路径：`docs/defensive-patterns/**`、`docs/upgrade-guide/**`、`packages/experimental/README.md`、`docs/cli-help.md`、`scripts/gen-cli-help.ts`、`scripts/product-package-policy.ts`、`apps/desktop/windows-signing/**`；
- 2026-10-18 轮新增触发路径（上下文纪律页）：`packages/compaction/**`、`packages/plan/plan-mode/**`、`packages/goal/**`、`packages/todo/tool-todo/**`、`packages/skill/tool-skill/**`、`packages/experimental/{session-search,tool-session-query}/**`、`packages/subagent/subagent-{fork,spawn}-in-process/**`、`docs/i18n/README.md`、`scripts/doc-budgets.manifest.json`、`scripts/verify-upgrade-guides.ts`；
- 2026-11-14 轮新增触发路径（双受众劈分、老仓棘轮改造、宿主服务货架、全栈客户端打包与跨端 RPC、Cordis 防御契约、插件门禁与四大事故复盘）：`scripts/verify-*.ts`（尤其是 `verify-no-unknown-casts.ts`、`verify-package-dependencies.ts`、`doc-typecheck.ts`、`verify-export-jsdoc.ts`、`verify-concrete-terms.ts`、`verify-cordis-config.ts`、`verify-package-readme-model-experience.ts`、`archived-agent-notes.ts`、`baseline-inventory.ts`）、`.agents/notes/archived/process/2026-09-19-no-unknown-casts.md`、`docs/postmortem/{0001-acp-default-export-drops-inject,0002-js-expression-disabled-filesystem-tools,0003-web-agent-gui-feedback-loop,0004-landlock-partial-notice-misclassified-child-failures}.md`、`docs/cookbook/{extension-cookbook,adding-a-package,adding-a-tool,adding-a-remote-api,adding-a-settings-card,adding-a-plugin-preview}.md`、`docs/capability-seams.md`、`docs/subsystems/commands.md`、`packages/client/{tsdown.client.ts,modules/README.md,web/src/platform.ts}`、`packages/preset/agent-preset/skills/dsh-doc/**`、`.agents/skills/{cordis-styling-nitpicking,dsh-archive-agent-notes,dsh-pr-description,dsh-public-content-check,dsh-trim-cot-leakage}/SKILL.md`、`packages/test-support/{agent-loop-testkit,client-runtime,llm-replay,loader-smoke,session-snapshot,tool-testkit}/**`；
- 2026-12-06 轮及 2026-12-19 轮新增触发路径（根工具注册表、Session 拆包与 `sessionData`、阻塞超时问答、多工作流 CI / 原生批准 / Linux Desktop 发布）：`packages/core/{tool-registry-native,tool-registry-ptc,session-store,session-data}/**`、`packages/session/session-data-persisted/**`、`packages/context/working-directory-context/**`、`packages/interaction/user-questions/**`、`packages/jobs/jobs/**`、`docs/core-guidelines/**`、`.github/workflows/{ci-python,ci-windows,desktop-publish,desktop-rollout,macos-package,macos-intel-package,windows-package,linux-package,pr-check-on-head-branch,pr-check-after-approve,pr-check-on-base-branch,weighted-approval-machine,weighted-approval-review-event,plugin-compat,plugin-compat-publish}.yml`、`packages/preset/agent-preset/skills/dsh-doc/references/{tool-design,plugin-details}.md`；
- Web seam Agent Note 或专题引用的四个历史 commit 被重新解释时。

Release-only workflow 的内部 job 变化不自动触发整篇复核；只有它改变专题描述的触发边界、required evidence 或 daily PR flow 时才进入范围。

## 6. 验证

- 独立发行只需 Node：在语料目录运行 `node verify.mjs`；验证规则变更再运行 `node verify.test.mjs` 与 `node --check verify.mjs`、`node --check verify.test.mjs`。校验器与负例测试覆盖外部链接白名单、入库页面双向清单、图示归属与文本越界估算、表格列数一致性、正文轮次/基线/动态计数防回流、兄弟宪章哈希比对与文件结尾规则。
- 在 DSH checkout 内维护时，附加运行宿主链接、单行段落折行、引文逐字回对与 `git diff --check`；这些宿主检查不是独立发行依赖。按 [`CORPUS-CHARTER.md`](../CORPUS-CHARTER.md)，目录外内容链接指向 `master`，不可变已发生事件使用 `/commit/`、`/pull/`、`/issues/`、`/discussions/` 永久链接。
- 修改 SVG 后必须将受影响文件渲染为位图并逐张通过看图工具做视觉验收，同时通过 `verify.mjs` 的 XML、尺寸与文本容器边界检查；未用看图工具确认时明确记录限制。
- Repository-level 完整文档校验为 `pnpm run doc-sync`。检查失败时区分语料内缺陷、目录外已有违规、构建前提与工具链问题，记录 exact command 与错误；不得把目录级通过写成全库绿色证据，也不能把命中本语料的报错全部称为目录外问题。

## 7. 入库页面清单（双向锁）

下表按 [`CORPUS-CHARTER.md`](../CORPUS-CHARTER.md) §4 与 §7 登记本语料全部入库 Markdown 页面，`verify.mjs` 强制下表与磁盘文件树双向一一对应：

| 页面路径 | role | verifiedAt | status |
|---|---|---|---|
| `00-index.md` | map | 2026-12-19 | reverified |
| `AGENTS.md` | governance | 2026-12-19 | reverified |
| `CORPUS-CHARTER.md` | governance | 2026-12-19 | reverified |
| `_coverage/00-index.md` | map | 2026-12-19 | reverified |
| `_coverage/00-corpus-maintenance.md` | governance | 2026-12-19 | reverified |
| `01-general-repo-harness/00-map.md` | map | 2026-12-19 | reverified |
| `01-general-repo-harness/00-index.md` | map | 2026-12-19 | reverified |
| `01-general-repo-harness/01-follow-a-fresh-agent.md` | mechanism | 2026-12-19 | reverified |
| `01-general-repo-harness/02-legibility-and-ownership.md` | mechanism | 2026-12-19 | reverified |
| `01-general-repo-harness/03-skills-as-procedural-memory.md` | mechanism | 2026-12-19 | reverified |
| `01-general-repo-harness/04-paved-road-and-participation.md` | mechanism | 2026-12-19 | reverified |
| `01-general-repo-harness/05-executable-feedback.md` | mechanism | 2026-12-19 | reverified |
| `01-general-repo-harness/06-runtime-inspection.md` | mechanism | 2026-12-19 | reverified |
| `01-general-repo-harness/07-boundaries-and-costs.md` | mechanism | 2026-12-19 | reverified |
| `01-general-repo-harness/08-repository-taxonomy.md` | mechanism | 2026-12-19 | reverified |
| `01-general-repo-harness/09-platform-and-multi-repo-legibility.md` | mechanism | 2026-12-19 | reverified |
| `01-general-repo-harness/10-agent-ready-repo-blueprint.md` | playbook | 2026-12-19 | reverified |
| `01-general-repo-harness/11-spec-drift-and-decision-metabolism.md` | mechanism | 2026-12-19 | reverified |
| `01-general-repo-harness/12-brownfield-repo-migration.md` | playbook | 2026-12-19 | reverified |
| `01-general-repo-harness/figures/00-index.md` | map | 2026-12-19 | reverified |
| `02-dsh-plugin-harness/00-map.md` | map | 2026-12-19 | reverified |
| `02-dsh-plugin-harness/00-index.md` | map | 2026-12-19 | reverified |
| `02-dsh-plugin-harness/01-new-plugin-repository.md` | playbook | 2026-12-19 | reverified |
| `02-dsh-plugin-harness/02-terms-and-mental-models.md` | mechanism | 2026-12-19 | reverified |
| `02-dsh-plugin-harness/03-context-and-drift.md` | mechanism | 2026-12-19 | reverified |
| `02-dsh-plugin-harness/04-plugin-repo-topologies.md` | playbook | 2026-12-19 | reverified |
| `02-dsh-plugin-harness/05-cordis-contracts-and-model-experience.md` | mechanism | 2026-12-19 | reverified |
| `02-dsh-plugin-harness/06-plugin-gate-and-ci-harness.md` | playbook | 2026-12-19 | reverified |
| `02-dsh-plugin-harness/07-extension-recipes-and-host-services.md` | playbook | 2026-12-19 | reverified |
| `02-dsh-plugin-harness/08-troubleshooting-and-postmortems.md` | playbook | 2026-12-19 | reverified |
| `02-dsh-plugin-harness/figures/00-index.md` | map | 2026-12-19 | reverified |
| `03-dsh-sdlc-reference/00-map.md` | map | 2026-12-19 | reverified |
| `03-dsh-sdlc-reference/00-index.md` | map | 2026-12-19 | reverified |
| `03-dsh-sdlc-reference/01-agent-note-lifecycle.md` | mechanism | 2026-12-19 | reverified |
| `03-dsh-sdlc-reference/02-issue-pr-lifecycle.md` | mechanism | 2026-12-19 | reverified |
| `03-dsh-sdlc-reference/03-plan-and-sandbox.md` | mechanism | 2026-12-19 | reverified |
| `03-dsh-sdlc-reference/04-gates-and-local-checks.md` | mechanism | 2026-12-19 | reverified |
| `03-dsh-sdlc-reference/05-prose-doc-standards.md` | mechanism | 2026-12-19 | reverified |
| `03-dsh-sdlc-reference/06-review-and-human-role.md` | mechanism | 2026-12-19 | reverified |
| `03-dsh-sdlc-reference/07-push-merge-stacked-prs.md` | mechanism | 2026-12-19 | reverified |
| `03-dsh-sdlc-reference/08-example-web-seam.md` | mechanism | 2026-12-19 | reverified |
| `03-dsh-sdlc-reference/09-intake-and-work-items.md` | mechanism | 2026-12-19 | reverified |
| `03-dsh-sdlc-reference/10-approval-gate.md` | mechanism | 2026-12-19 | reverified |
| `03-dsh-sdlc-reference/11-release-sequences-and-publish-lanes.md` | mechanism | 2026-12-19 | reverified |
| `03-dsh-sdlc-reference/12-agent-contract-evidence.md` | mechanism | 2026-12-19 | reverified |
| `03-dsh-sdlc-reference/figures/00-index.md` | map | 2026-12-19 | reverified |

2026-08-24 的 repository-level 复核没有建立绿色 `doc-sync` 结果：`corepack pnpm run doc-sync` 完成 28 项中的 25 项，`doc-typecheck` 缺少 `lib/types/{index,invariant,startup}.js` 构建入口，documentation build 命中 host Corepack 的 `ERR_VM_DYNAMIC_IMPORT_CALLBACK_MISSING`，translation pairing 因仓库 scope 包含本语料而拒绝 8 个 README。前两项需要目录外构建或工具链修复；pairing exclusion 由目录外的 `scripts/translation-pairing.manifest.json` 拥有。目录级检查通过不能替代这三项 repository-level 结果。

2026-09-05 的 rc.1（`dsh-v0.1.2-rc.1`）复核：全部目录外 DSH 引用 URL re-pin 到 rc.1；机制扫描（invariant 空 companion 废除、subagent report 工具删除、schedule 非 seam、apiproxy 删除、profile 组合变薄层、agent preset 改名 ptc、session header 去 seedLength）在本语料正文无命中，证据正文无需修订。目录级 verify 通过。

2026-09-16 的 0.1.5-rc.1（`dsh-v0.1.5-rc.1`）re-pin 与逐条复核：118 处目录外 DSH 引用 URL（约 57 个唯一 URL）从 `dsh-v0.1.2-rc.1` 改钉到 `dsh-v0.1.5-rc.1`（17 个内容文件，另同步 `verify.mjs` 的钉版正则和两处正文中的 commit 说明）。旧基线列出的 58 个钉版路径逐一用 `git cat-file -e` 在该 commit 复核：57 个仍然存在，1 个已不存在（`.agents/skills/dsh-doc-site-sync/SKILL.md`，内容早先并入 `dsh-doc`），改后 57 个路径全部存在。目录级 verify 通过（32 Markdown、1 scripts、15 SVG）；11 个带 fragment 的钉版 URL 的锚点、以及全部 blockquote 引文都对照该 commit 重新核对。上一轮预告的四项处理结果：

1. `.github/ISSUE_TEMPLATE/` 确认只剩 `Bug / Feature / Task` 三种模板且 `config.yml` 关闭空白 Issue，折叠的验收与测试证据区已删除 → 改写 `sdlc-reference/02` §1；§2 的 policy 条件逐条比对 `policy.mjs` 后仍然成立。
2. `.agents/notes/` 归档确认发生：implemented note（不含 `README.md`/`AGENTS.md`）从 644 篇降到 291 篇，archived 从 170 篇升到 628 篇，其中 445 篇按同名路径从 implemented 迁到 archived。语料钉版的 5 个 implemented note（`quality-gates`、`uniform-agent-note-format`、`web-capability-seam`、`self-referential-cordis-toolset`、`native-github-stacks-and-optional-rebases`）与 1 个 archived note（`incremental-pr-base-retargeting`）在该 commit 都仍在原位置，无需改路径；预告中的 `quality-gates`、`native-stacks`、`self-referential-cordis-toolset` 迁移并未发生。
3. `.github/AGENTS.md` 平台矩阵确认反转：native Windows build 与 native tests 计入 PR 的 `all checks passed`（`ci.yml` 的 `needs` 含 `windows-build`、`windows-native-tests`），Wine 只在 master-only 的 `ci-master.yml` 用 hosted Linux 运行 → 改写 `sdlc-reference/04` §4 与证据入口，并同步 `figures/evidence-routing.svg` 的 Windows 方框文字。
4. `docs/` 清单：本轮跨度新增 `session-format-status.md`、`subsystems/client-resources.md`、`subsystems/sidebar-right.md`、`user/guide/network-proxy.md` 与 `cookbook/adding-a-session-format-version.md`，没有删除任何 `docs/` 文件（apiproxy 面的删除属于更早的跨度）；新增文件都不是 generated catalog，`repo-harness/06` 的 catalog 清单与 `docs/cookbook/extension-cookbook.md` 的索引范围仍然成立，无需改写。

逐条复核另外发现并修正的问题：

1. `.agents/skills/dsh-doc-site-sync` 在旧基线就已不存在（内容早先并入 `dsh-doc`）→ `sdlc-reference/05` 的正文与证据入口改指 `dsh-doc`；`repo-harness/03` 的 Skills 表同步补正为 12 个仓库 Skills（新增 `dsh-ci-test-reliability`、`dsh-speed-up-perf`，移除不存在的项）。
2. `packages/extensions/tool-cordis/README.md#trust-stance` 锚点在新旧两个 commit 都不存在，信任边界现在住在 “Boundaries to plan around” 一节 → `repo-harness/06` 与 `07` 改锚。
3. invariant companion 规则：`packages/AGENTS.md` 早已规定空 companion 会被 `verify-package-invariants` 拒绝，语料仍写“允许说明理由的空 installer” → 修正 `sdlc-reference/06`、`repo-harness/02`、`repo-harness/05`；2026-09-05 条目中“invariant 空 companion 废除在本语料正文无命中”的判断有误。
4. `sdlc-reference/03` 的 plan 引文在旧基线也不是原文（含义相近但措辞不同，且归属文件不对）→ 改引 `docs/subsystems/plan.md` 的原文；同页 `foldPlanMode()` 只是测试内 helper，已改述为 `ctx.planMode` 经可选注册的 `plan` projection unit 读取。
5. 维护页 §5 的重审触发路径 `apps/cli/config/agent-presets/**` 在旧基线已不存在 → 改为 `packages/preset/agent-presets/**`。

复核后未改动的部分：`sdlc-reference/02` 的 policy 函数与 workflow/Dependabot 事实、`sdlc-reference/04` 的 `change-scope`、hook 与证据路由表、`sdlc-reference/07` 的 stack 流程、`repo-harness/01`、`04`、`06` 的机制清单、`sdlc-reference/08` 的四个历史 commit 与现行 Note 结构，以及 `sdlc-tutorial/` 全篇，都与 `dsh-v0.1.7-rc.1` 一致。

本轮只做语料级验证：`node _dsh_plugin_agent_ready_development/verify.mjs` 通过（32 Markdown、1 scripts、15 SVG），`npx tsx scripts/verify-md-wrap.ts`、`npx tsx scripts/verify-md-links.ts` 与 `git diff --check` 也都通过，且语料中没有任何 URL 仍钉在旧 commit。完整 `doc-sync` 未在本轮重跑，2026-08-24 条目记录的目录外阻断仍然适用。

2026-09-16 的 0.1.5-rc.2（`dsh-v0.1.5-rc.2`）re-pin：本语料的固定基线从 `dsh-v0.1.5-rc.1` 推进到 0.1.5 的最后一个 RC `dsh-v0.1.5-rc.2`，118 处目录外 DSH 引用 URL（约 57 个唯一 URL）全部改钉（17 个内容文件，另同步 `verify.mjs` 的钉版正则、`repo-harness/00-index.md` 的 baseline 声明与本页基线行）。钉版路径与锚点**逐一**在 rc.2 用 `git cat-file -e` / 标题比对复核：57 个唯一路径全部存在，11 个带 fragment 的锚点全部解析到 rc.2 的标题或 HTML id。rc.2 相对 rc.1 只有 4 个提交、1 个内容提交（feedback 提交对称化 + `ui-deliverables`/`ui-primitives` 细化），未触及本语料引用的任何文件，因此正文机制陈述无需修订。目录级 verify 通过。（0008 复核复原注记：本条基线标识在 0008 轮的机械 re-pin 中被误替换为 0.1.7-rc.1；实际基线是 `dsh-v0.1.5-rc.2` 所指的 release tag，已按 git tag 证据复原。0013 轮起历史条目不再记录 Git commit 标识。）

**pairing exclusion 落地（同批）**：2026-08-24 条目记录的最后一项目录外阻断——translation pairing 因仓库 scope 覆盖「每个非 vendor README」而拒绝本语料的 8 个 `README.md`（另外两个研究语料没有 README，所以只有本语料命中）——已按该条目预告的方式关闭：`scripts/translation-pairing.manifest.json` 的 `excluded` 增加目录项 `"_dsh_plugin_agent_ready_development/"`（尾斜杠是路径边界），本语料整体退出双语配对 scope。此后 `npx tsx scripts/run-gates.ts doc-quick` **16 项全绿**（此前 15 通过 1 失败），`verify-translation-pairing` 报 789 对全部一致。2026-08-24 条目余下的两项（`doc-typecheck` 缺少构建入口、documentation build 的 host Corepack `ERR_VM_DYNAMIC_IMPORT_CALLBACK_MISSING`）仍需目录外构建或工具链修复，本语料无法自行关闭。

## 2026-09-23 的 0.1.7-rc.1（`dsh-v0.1.7-rc.1`）re-pin：整树照搬口径首次执行

本语料的固定基线从 `dsh-v0.1.5-rc.2` 推进到 `dsh-v0.1.7-rc.1`（0.1.6 线未出 RC 即跳线；0.1.7-rc.1 为当前最后一个 RC）。自本卷起同步口径为**整树照搬**：产品源码完全等于 upstream tag，本地只保留四个语料目录；332 个 ethan-only 产品文件随同步退役（含 0007 的五处上游文档修复——全部被上游自行吸收，及本地 frontend-static no-store 修复——登记为上游候选缺口）。

66 个唯一目录外 DSH 引用 URL（115 处文本出现）全部改钉到 `dsh-v0.1.7-rc.1`，钉版路径与锚点逐条用 `git cat-file` / 标题比对复核：63 条直接通过；3 条按 rc.1 现实改写——`tool-cordis/src/prompt.ts`（#4745 删除，查询纪律改由工具描述自述，改钉 `src/index.ts`）、`agent-presets/presets/ptc/agent.cordis.yml`（preset 重设计，改钉 `packages/bundle/web-app/presets/ptc.patch.yml`）、tool-cordis README 的 `boundaries-to-plan-around` 锚点（节已删，改钉 `known-limitations-and-deferred-work`）。`verify.mjs` 钉版正则与 `repo-harness/00-index.md` 基线声明同步。目录级 verify 通过。（0008 独立复核注记：本轮改钉只更新了 URL 与三处机制改写，正文若干「当前事实」陈述未同步——Agent Note 收窄标准、tier 表 Persistence history 行、skills 清单（新增 `dsh-client-ui-ux`、`agent-experience`）、preset 触发路径、`repo-harness/06` 的七工具残留段——已在本轮独立复核中补正，见各页 0008 复核注记。）

## 2026-09-24 的主链两端补齐（intake 与 release），基线不变

本轮不 re-pin：基线仍是 `dsh-v0.1.7-rc.1`（`dsh-v0.1.7-rc.1`），产品源码未被触及，全部新增页面只引用既有基线内容与该仓库 git 历史。动因是复核确认旧语料把 SDD 主链挖窄了：`sdlc-reference/02` §6 自己声明 release workflows「不属于每次代码变更的 Issue → PR 主链」，SDLC Tutorial 把 GitHub Flow 讲成通用协作流，且从未出现 merge 的真实批准门禁。本轮以四组一手证据补齐：

1. **意图入口（新 `09`）**：`CONTRIBUTING.md` 明确「cannot accept external pull requests at the moment」、外部反馈走 GitHub Discussions；`config.yml` 的 `blank_issues_enabled: false`；Bug/Feature/Task 三模板与 semantic issue templates note 的收敛决定；`issue-management/config.json` 的完整状态机与 event-directed review commands note；label taxonomy note 的 kind/area/Type/source 分工；proposed Note 池（39 篇英文提案）、FIXME/TODO/XXX 与 postmortem 作为非 Issue 意图载体。
2. **批准门禁（新 `10`）**：`.github/review-ownership/` 的加权批准体系——`approval-policy.json`（2 分门槛、六位 2 分评审人）、blame 归属加权公式与生产代码定义、作者信用封顶 1.1、pending/success/error 状态机、`/delegate` 转移与收回、default-branch 信任边界；旧语料只讲了 metadata policy，从未讲过 branch rules 实际要求的 `weighted approval` commit status。
3. **发布上线（新 `11`）**：npm release sequences note + `scripts/release/**` + 发布 workflows 的完整链路——三条 release family、本地 bump 经 `rel/*` PR 落库（样本：`rel/dsh-0.1.7-rc.1` → #5073 → `dsh-v0.1.7-rc.1`）、人工 tag、无凭据 rehearsal 常开、publish 为 manual dispatch + `npm-publish` environment、registry 三态、docs/Python/native/Desktop 各 lane、无 CHANGELOG（由 `docs/persistence-changes/releases/` 与 Agent Notes 承载）、发布后 Session record 更新义务。
4. **git 历史轨迹（支撑 `10` §5 与 `11` §2）**：在可复核窗口内（本地 checkout 为 shallow，master 线可见约 2026-07-30 之后；22 个 tag 全部可见）确认——merge commit 是主导落地形态（约 33% 的 commit 为 merge，PR merge 标题带 PR 号），squash 为少数；PR commit 数中位数 3、众数 1（0009 独立反查重测：众数 2、单 commit 约 19%，旧读为该轮样本口径误差）；分支命名是类型前缀（`feat/`、`fix/`、`rel/`）与执行者命名空间（`worktree/`、`codex/`、`turtle/`、`ihsiang/`）并存并常带日期后缀；release tag 直接打在 release PR 的 merge commit 上，距前一个 feature merge 约 19–41 分钟（0010 轮重测：23m48s/40m34s/19m27s；0009 轮的 24–41 读数不可复现）。两个端到端案例：semantic issue templates（note 直接诞生于 implemented/，note+模板+policy+测试同一 commit（提交标题 `refactor: simplify issue templates and policy`），经 PR #3529 merge 落库，首个包含 tag `dsh-v0.1.3-alpha.2`）；conversation build groups（PR #4758 内 proposed-intro docs commit → 实现 commits → 独立的 implemented 移动 commit，同 PR 异 commit）。语料维护 commit 在 fork 本地分支直接提交、不经 upstream PR pipeline（fork 与 upstream 仅以周期性 sync merge 连接）。
5. **根 README 声明改写**：按用户要求写明「语料的全部理解只从 DSH GitHub 仓库一手挖出」，并把钉版表述改为「本轮尊敬的版本，随上游版本演进不断 re-pin」，不是永久前提；历轮记录仍由本页承载。

同轮修正的旧偏差记录：`sdlc-reference/02` §6 与 `sdlc-reference/00-index` 补充指向 `09`–`11` 的导航，`sdlc-reference/06` §1 补充指向 `10` 的加权批准门禁；`sdlc-reference/10` §5 按 git 历史证据把 merge 形态改述为「merge commit 主导、squash 少数」，并补 PR 规模分布与分支命名两类前缀。新增页面全部引用钉版 URL，锚点按标题或既有 `<a id>` 核对；`09` 初稿误写的 `#the-two-dimensions` 锚点已改为 `#decision`。本轮运行 `node _dsh_plugin_agent_ready_development/verify.mjs` 通过（35 Markdown、1 script、15 SVG），未重跑 repository-level `doc-sync`（2026-08-24 条目的目录外阻断仍然适用）。

## 2026-09-24 的目录更名与语料自查

同日第二段工作，基线仍为 `dsh-v0.1.7-rc.1` 不变：

1. **目录更名**：`foundations/` → `sdlc-tutorial/`、`advanced-sdd-flow/` → `sdlc-reference/`、`development-harness/` → `repo-harness/`。动因是用户指出三个视角从目录名看不出来：旧名"foundations vs advanced"看不出是同一条流程的两种深度，"advanced-sdd-flow"也不再准确（该卷现已覆盖 intake → release 全程），"development-harness"易读成产品功能而非仓库视角。新名把关系写进名字：`sdlc-tutorial` 与 `sdlc-reference` 是同一条变更主线的 tutorial/reference 两层，`repo-harness` 是另一个视角（仓库作为开发 Harness）。`verify.mjs` 的 figures 归属表、全部交叉链接、图示 README 与本页同步改写；正文术语保留 "Development Harness"（DSH 语境已建立），`repo-harness/README` 说明目录名与术语的对应。全文清扫了依赖旧目录名的措辞（“高级参考”→“参考”等）。
2. **README 定位重写**：根 `README.md` 新增「目录：每个子目录为什么存在，什么时候改它」表（定位 + 改动时机），三个主题目录与 `_coverage` 的 README 各自写明本层定位、不拥有什么与相邻目录分工；图示 README 保留既有归属表。
3. **多维度自查发现并修正**：`repo-harness/06` 证据入口残留「三个 inspect 与四个 lifecycle tools」旧事实（与正文两工具表述矛盾）→ 改为两个只读工具；`repo-harness/06` 工具描述引文与源码原文不符 → 改引 `src/index.ts` 真实 description；`repo-harness/06` “像 bash access 一样对待”与“vm 隔离归属 Tool Cordis”两句基于旧 note → 按改写后的 note 修正为“vm 只防意外全局污染、注入服务仍有真实权限、`tool-cordis` 本身只读”；`repo-harness/07` 引文 `bash-equivalent trust` 在改写后的 note 中已不存在 → 换为现行原文 "The vm prevents accidental global pollution; …"，`07` §4 同步；`repo-harness/01` 拼接引文（`docs/AGENTS.md` 名义下混排两个来源）→ 改为 `.agents/notes/README.md` "When to write one" 的逐字原文。教训记录：0008 轮对 note 改写的复核只到了正文事实层，没有逐条回对“引文 blockquote 是否仍逐字存在”，本轮已补齐；后续 re-pin 应把“引文逐字回对”列入固定动作。
4. **复查轮（应用户要求按初始标准再过一遍）**：对 `09`/`10`/`11` 全部事实断言重对一手源码——新核验通过的引文与数据：label taxonomy 总规则、`.agents/notes/AGENTS.md` RFC 句、postmortem 定位句、skill description 的 "Use …" 模式、`AGENTS.md` 文件总数 22（root + 21 子树）、`families.ts` 版本一致断言、三组相邻 tag 的 commit 数（4/3/156）。据证据修正四处措辞：`09` 的 skill description 概括从 `"Use when …"` 放宽为 `以 "Use …" 开头`、“约 20 个子树”改为 21；`10` §1 补全 workflow 的两个 PR 检查（publisher job 与 commit status）并把 branch rules 约束改述准确（只要求 commit status、expected source 为 GitHub Actions、防同名 context 冒充），§1 归因跳过条件改为 README 原文口径（评审人分数加作者信用达门槛或存在 blocking review，删去无出处的“作者是 2 分评审人”）；`11` §2 “前一个 feature merge”改为“前一个 merge commit”。同轮把 `sdlc-reference/` 十一个页面标题与互链的旧前缀 "Advanced NN" 统一改为 "Reference NN"，与新目录名一致。第三遍整页通读 `09`/`10`/`11` 并做标点扫描：修正 `10` 半角括号与“其standing decision”缺空格、`09` 三处措辞（“SDLC Tutorial 中 GitHub Flow”“事件”、area 禁止清单补全至状态/人/团队）、`11` 引文后重复句点，并把 `10` 的 PR 规模样本明确为“最近 100 个 PR merge”；`verify.mjs` 在目录名 sed 改动后 `node --check` 通过。
5. **根 README 新增宗旨节**：按用户要求在「三个视角」之前加入「宗旨：为什么选 DSH 的开发体系做研究对象」，说清三层理由——DSH 是被实践长期使用的优秀 coding-agent harness（作榜样解剖而非教条转述）；它自举（用自己的体系开发自己，git/CI/notes/发布证据可互相印证）；它既能开发传统程序也能开发智能体、产物可能是另一个 harness，递归场景的整理难度即学习价值。

## 2026-09-24 的第三段：.agents/notes 深挖复核与引文逐字回对清扫

同日第三段工作，基线仍为 `dsh-v0.1.7-rc.1` 不变。动因是用户复核指出 `.agents/notes` 这一块的精髓没有抓全（抓了大部分），且各子目录“各司其职”的叙述有发挥空间。本轮做四件事：

1. **机械同步审计**：自写脚本（未入库）对语料全部钉版引用做三层校验——92 个唯一路径全部在基线 `git cat-file -e` 存在；28 个带锚点 URL 全部解析（标题 slug 或 `<a id>`，`#L<n>` 行号未越界）；29 条带出处 blockquote 按 `[...]`/`…` 省略切分并空白归一后逐字回对。目录级 `verify.mjs` 结构检查同步通过。
2. **引文偏差修正**：逐条人工判定 10 处未过引文。两处拼接改掉——`sdlc-reference/02` 曾把 `rules.mjs` 的 JSDoc 首句与函数体 return 表达式拼成一句（改为只引 JSDoc 原句，函数体留给下节代码块）；`sdlc-reference/09` 曾把 CONTRIBUTING 正文与相邻 bullet 用「—」连接（改为显式 `[...]`）。四处标点/格式偏移恢复逐字——quality-gates 句尾 `:` 被改成 `.`、dsh-code-review 在 `over style;` 处截断改句号（现引到句尾 “list of nits”）、tool-cordis 引文自加的反引号删除、architecture.md 引文把代码块压成行内代码（改为引文内 fence）。两处注释续行拼接（weighted-approval.yml 的 `#` 注释、bump.ts 的 JSDoc ` * ` 续行）与两处渲染形引用（源文件内链接/加粗在引文中 de-markdown）判定为逐字等价，保留不改；此判定口径记为本页后续 re-pin 的固定动作。
3. **旧创建标准残留清理**：0008 收窄后的「持久决定理由」标准此前只改了正文，图与本页结构约束漏改。本轮清理——`agent-note-lifecycle.svg` 副标题「每个非平凡变更要覆盖一个 decision owner」、`change-control-map.svg` 两处「每个非平凡变更必须（有）」、`fresh-agent-loop.svg` 步骤 4 把 owning Note 无条件列入交付组合（补「持久理由」限定）、本页结构约束 #3 的「非平凡变更的共同义务」，全部改为收窄后口径；`sdlc-tutorial/02` 的「源码表达不了」补全为 README 原文的 code, tests, and existing documentation 三主体。教训同 0008：正文修正必须连带检索图内文字与本页结构约束里的同款表述。
4. **`.agents/notes` 精髓补全**：语料此前抓全了生命周期、路径编码与格式 gate，漏了四条系统级设计。(a) 强制备选的存在目的——“A decision recorded without what it beat invites re-litigation — the failure Agent Notes exist to prevent”，且备选只能记录不能编造；(b) 路径树即工作清单——刻意不设集中 `INDEX.md`（历史生成索引已被移除并由 no-index Note 拥有理由），交叉引用只用相对 Markdown 链接、可机械检查、跨 lifecycle 移动后存活；(c) `.agents/notes/AGENTS.md` 常设指令——每新增一篇 Note 都触发 supersession check，完整取代要收敛的 implemented triplet 在同一个 PR 内归档；(d) archived 不是第四种状态——`Status:` 只有三种且与目录互相校验，归档保留 `Status: implemented`、只在其下插 `Archived:` 行，只有 implemented Note 能进入。(a)(b) 的引文与说明进入 `sdlc-reference/01`（§2 补路径树即清单段、§4 补反重提讼目的段），(c) 进入该页 §6，(a)(b) 同时以短引文与索引策略对比进入 `repo-harness/02`（负知识节 + 生成目录节），(d) 改写该页 §3 标题（「四个状态」→「三个 lifecycle 状态与一个冻结存放地」）与表后说明，并同步 `agent-note-lifecycle.svg` 的 desc。证据入口补 `.agents/notes/AGENTS.md` 与 no-index Note 两条。

## 2026-09-24 的第四段：结构盲区检查与分类学、插件作者入口两篇新页

同日第四段工作，基线仍为 `dsh-v0.1.7-rc.1` 不变。动因是用户提出两点：一怕语料既有的三视角结构本身限制了捕捉——装不进 tutorial/reference/repo-harness 框架的 DSH 信号可能从一开始就没进语料；二想抓 DSH 分类体系的 ground rules（哪个目录放什么、静态还是动态），因为读者的典型用途是开发 DSH 插件，插件仓库与 DSH 本体沿用同一套分类词汇时 coding agent 的信噪比最高。

1. **盲区判定**：反向扫基线原树的规则 owner 文件后确认盲区属实——语料三视角全部对准“DSH 开发自身”，两块真实信号落在框外：(a) DSH 为插件作者维护的完整文档 tier（`docs/cordis-tutorial/` 七讲 keyless 可运行教程 + `docs/user/develop/{basic,framework,practice}` 三层指南 + bundle/profile 打包模型），语料零覆盖；(b) 仓库自身的分类系统（`packages/README.md` 的分组与 release expectations、`snapshots/AGENTS.md` 的证据放置规则、`vendor/README.md` 的所有权边界与修改日志、生成/混合/录制内容的机器边界、预算与双语配对清单），语料只在“生成目录降低查询成本”一处部分触及。另核实基线无 `examples/`（上游已退役，工作树残留为未跟踪 node_modules），语料不涉。
2. **新增 `repo-harness/08-repository-taxonomy.md`**：顶层分区各辖其职表、包“恰好属于一个组”与 product/support/experimental 发布期望、依赖方向规则、内容的五种维护形态（手写 / 生成+freshness / 混合 cordis-surface 与 type-equiv / 录制 snapshots 与 archived / 投影 website）加预算与双语两个仪表、`snapshots/` 只收 session 回放的放置规则、vendor 作为所有权边界（owned 而非 depended，分叉逐条留痕）。
3. **新增 `repo-harness/09-plugin-author-entry.md`**：cordis-tutorial（audience 是 agent developers、scratch 可运行、末讲接入真实 tools service）与 user/develop 两条线的分界（`cordis.yml` 加载 + Web UI 驱动）、插件最小定义（导出 `apply` 的 TS 模块，DSH 自身包同为此种插件）、bundle/profile 二分（“Nothing is both”）与 plugin → bundle → profile 发布链；§4 为标注的语料归纳——插件仓库对齐词汇的收益与继承边界（DSH 不要求插件仓库复制 AGENTS.md/Notes/gates）。
4. **导航与定位同步**：`repo-harness/00-index` 阅读路径表加两行，`repo-harness/README` 内容表改 01–09，根 README 宗旨节补一段“读者典型用途是开发 DSH 插件”的定位并指向新两篇。两篇新页均无图（页不强制配图，`verify.mjs` 不要求）。
5. **验证**：`node _dsh_plugin_agent_ready_development/verify.mjs` 通过（37 Markdown、1 scripts、15 SVG），钉版审计脚本对新增 URL 全过（路径与锚点，含 `#package-groups`、`#release-expectations`、`#dependencies`、`#what-is-a-plugin`、`#two-concepts-two-manifests`、`#local-modifications`），新页全部 blockquote 逐字回对；`npx tsx scripts/verify-md-links.ts`、`npx tsx scripts/verify-md-wrap.ts` 与 `git diff --check` 通过。

## 2026-09-24 的第五段：分类学与插件作者两页补图

同日第五段工作，基线不变。动因是用户指出两篇新页（`repo-harness/08`、`09`）缺一目了然的图示，且点出真正要画的复杂性是三个结构的并存：DSH 本体结构、插件开发所依赖的组合结构、插件自身的结构。

1. **新增 `repo-harness/figures/content-maintenance-forms.svg`（08 页）**：五列展示手写 / 混合 / 生成+freshness / 录制 / 投影五种维护形态（各含例子与机器边界，副标题声明“从左到右机器参与度递增”）；下方 “docs/ 分区剖面” 四个 chip + website chip 与上方五列垂直对齐，承载“形态由 owner 与 gate 决定、不由目录名决定——docs/ 一个目录住四种形态”的核心洞见；底部条收束三条放置规则（分组表、snapshots/AGENTS.md、vendor 修改日志）。列序按机器参与度排（混合居第二），08 页正文表格保持手写/生成/混合/录制/投影原序未改——图讲频谱、表讲逐类边界，两序并存有意为之。
2. **新增 `repo-harness/figures/plugin-three-structures.svg`（09 页）**：三面板画三个结构——DSH 仓库（词汇与机制 owner，含 packages/apps/docs/.agents/.github·vendor 迷你树）、插件仓库（hello-plugin/ 的 package.json dsh.bundle、cordis.patch.yml、src 插件模块）、运行时组合（$DSH_HOME/profiles 的 dsh.profile、bundle 层叠加、挂进 ctx）；顶部流程条（词汇与教程 → dsh plugin add → bundle 进入 profile）、面板间裸箭头、底部虚线回环箭头（挂回同一棵运行时插件树）与 coding agent 双仓库视角条（含继承边界）。初稿流程标签放在 30px 面板间隙中导致溢出，改为顶部流程条承载全部流程语义。
3. **几何自检**：自写宽度估算脚本（CJK≈字号、ASCII≈0.6×字号）检查全部新图文本是否溢出所在容器与画布，两图均通过并用 `rsvg-convert` 渲染成功；同一脚本对第三段改过的三张图复核，被标记项均为存量版式或旋转文本误报（本段未触及），不翻修。
4. **同步**：`repo-harness/figures/00-index.md` 登记两张新图的正文 owner；本页 §4 图示计数 15 → 17。`node _dsh_plugin_agent_ready_development/verify.mjs` 通过（37 Markdown、1 scripts、17 SVG），`npx tsx scripts/verify-md-links.ts`、`npx tsx scripts/verify-md-wrap.ts`、`git diff --check` 通过。

## 2026-09-30 的 0.2.0-rc.2（`dsh-v0.2.0-rc.2`）re-pin：0.2.0 线首轮对齐

本语料的固定基线从 `dsh-v0.1.7-rc.1` 的源码树推进到本地同步提交 `sync(upstream): 整树照搬 dsh-v0.2.0-rc.2（0009 卷）`，整树照搬口径不变。113 个唯一目录外 DSH 引用路径（130 个唯一 URL、243 处文本出现；0009 独立反查按本页「唯一 URL 数」口径勘误）当时全部固定到该本地同步提交；0013 轮才改成真正的 release tag，并核对配对清单的唯一差异。钉版路径与锚点逐条用 `git cat-file -e` / 标题 slug 比对复核：113 条路径全部存在，29 个锚点（含 1 个 `#L32` 行号锚）全部解析到 rc.2 的标题或文件行。`verify.mjs` 钉版正则、`repo-harness/00-index.md` 基线声明与本页基线行同步。目录级 verify 通过。

机制改写（正文按 rc.2 现实逐条核实）：

1. **Skills 计数与符号链接**：`.agents/skills/` 从 14 个目录（12 个 `dsh-` 前缀）变为 15 个（13 个），新增 `dsh-create-upgrade-guide`（对应根 `AGENTS.md` 新增的升级指南常设指令）；`agent-experience/SKILL.md` 从普通文件改为指向 `packages/preset/agent-preset/skills/agent-experience/SKILL.md` 的符号链接。`repo-harness/03` 分组表、`sdlc-reference/09` 与本页 §2 同步。
2. **README.i18n.yaml 格式变更**：上游把根 README 的配对记录从整文件 blob hash 改为按标题分节的双语 hash（每节 `en`/`zh` 两值）。`sdlc-tutorial/01` 的证据表加注——主例提交（PR #5004 的交付提交）当时仍是整文件 hash，正文描述对该提交仍然成立。
3. **字数上限**：根 `AGENTS.md` 的 doc budget 从 1,950 提到 1,960（`docs/AGENTS.md` 与 `scripts/doc-budgets.manifest.json` 同步）；`_misc/_eval_harness/02` 的例证卡随之改数（该目录钉版声明同步改到 rc.2）。
4. **tag 计数**：`dsh-v*` tag 从 22 个增到 25 个（`dsh-v0.1.7-rc.2`、`dsh-v0.2.0-rc.1`、`dsh-v0.2.0-rc.2`）；`sdlc-reference/11` §2 的「截至基线」计数加注更新，历史样本 commit 不改。

核对后未改动的部分：`tool-cordis` 在 rc.2 仍只注册 `cordis_inspect_list`/`cordis_inspect_query` 两个只读工具；`packages/plan/plan-mode` 只删去 `exit_plan_mode` 描述中的一句措辞（审批时序与「完整计划作为 tool input」的机制陈述不受影响）；`packages/client/ui-settings-models/README.md` 的变更（DeepSeek Account 行、preview notice 措辞、凭据保存细节）不触碰 tutorial 主例断言的选择器行为；`packages/README.md` 新增 `telemetry/` 组并改 `schedule/` 描述，语料只引用其分组/发布期望/依赖规则原文（三节未变）；`docs/subsystems/approval.md` 新增可选 `displayReason` 字段，不推翻 `sdlc-reference/03`/`10` 的任何断言；`scripts/run-gates.ts` 新增 `ci-unit` 聚合、移除 coverage timeout 传参，`sdlc-reference/04` 未复制 gate inventory（明示以脚本为真源），无需改写；`.agents/notes/{implemented,archived,rejected,proposed}` 英文计数变为约 1050/1282/28/78，本页 2026-09-24 深挖轮条目作为该轮历史记录保留原数。AGENTS.md 子树计数（21）不变。

## 2026-09-30 的 0009 独立反查（按维度重测）

re-pin 轮之后另做一轮**按维度**的独立反查（全量引用反查、实体正向覆盖、硬数字重测、口径一致性四线并行）。本语料修复：`sdlc-reference/11` 的版本基线（`0.1.7-rc.1` → `0.2.0-rc.2`，re-pin 漏网）与 release 间隔口径（约 24–41 分钟）；`sdlc-reference/10` 与本页 `:120` 的 PR merge 样本读数（众数 2、单 commit 约五分之一，最近 100 个 PR merge 重测）；`sdlc-tutorial/02` 的 Note 类别数（六）；`sdlc-tutorial/03`、`04` 与 `sdlc-reference/04` 的 PR CI job 结构（9 必需 + 不进聚合的 `windows-coverage`；observational gates 是 required Windows build job 内 step）；`sdlc-reference/09` 的 Skill description 前缀表述（实测 9/15 以 "Use" 开头）；`repo-harness/08` 的 pairing manifest 归属（与门禁发现范围逻辑共同定义）；`_misc/_eval_harness/00-index.md` 的例证钉版与 `_eval_harness/02` 的 npm-publish job 口径（每条发布序列一个）；本页 `:30` 加 en+zh 合计口径勘误、`:120` 间隔与 `:165` 唯一 URL 数（130）口径统一。钉版纪律复核：113 条钉版路径全量 `git cat-file -e` 全部存在，29 个锚点全解析，内容一致性抽查 5/5 逐字吻合。

## 2026-10-08 的 Note 判据

`sdlc-reference/01-agent-note-lifecycle.md` 把「什么会成为一篇 Note」写成开头判据：代码、测试和现有文档都解释不了的持久决定理由才写；机械或局部编辑不写；同一决定更新已有 owner。写完之后的留下、归档、合并后删除分成三条结局。完全取代并吸收独有内容后删除旧三件套；符合归档条件的才冻结。`figures/agent-note-lifecycle.svg` 改为先画三个出口，再画状态，最后画这三条结局。原生开发模型第 3 步和 Development Harness 的知识归属页各留一句入口，不复制本页的表。

## 2026-10-08 的文件名

`sdlc-reference/11-release.md` 改名为 `sdlc-reference/11-release-sequences-and-publish-lanes.md`，与同卷其它页一样在编号后写明主题。正文未改。历史账本里的旧文件名仍指当时核对的那一页。

## 2026-10-08 的 0014 轮：agent 契约证据页

基线仍是 `dsh-v0.2.0-rc.2`。`sdlc-reference/12-agent-contract-evidence.md` 拥有 agent 侧三件资产的条件、例外和原文位置：看见的请求、可回放会话、外部世界。同页用 `figures/agent-contract-evidence.svg` 把每件资产指到权威文件，文末表保留可搜索的同一映射。同页另写测试怎样推动这笔变更，并在「三种情况」里用白话分开改行为、修 bug、新守卫：前两种不必先看见红，新守卫必须亲眼看红再撤；未覆盖行经常是待删除代码，变异测试仍是 proposed。推动顺序由图 `figures/test-drives-the-change.svg` 拥有示意，三种红灯由图 `figures/three-red-cases.svg` 拥有示意，三件资产仍由图 `figures/agent-contract-evidence.svg` 拥有。随后把阅读顺序改成先资产、后推动、再冒烟与完成判断，并删掉与三张图重复的第二份步骤清单；覆盖率变红不再算进三种情况。Reference 04 继续只拥有命令路由；原生开发模型第 5 步和 Development Harness 的可执行反馈页各加一条入口，不复制本页的条件。

本轮不新增 DSH Agent Note：页面归纳的是现行 testing policy、architecture、snapshots 规则和 agent-loop invariant，不改变 DSH 运行时或主仓持久决定。

## 2026-10-07 的 0013 轮：独立发行与一致性修复

本轮依据系统性复核修复三卷，不引入 OpenSpec、跨 feature 排期或第二套主仓制度。根入口说明读者、复制范围、Node 前提、阅读顺序及校验能力；三个卷入口各自解释必需概念，另外两卷仅供可选深入阅读。正文区分运行时事实、DSH 主仓要求、独立插件仓建议与仓库自定治理，删除对迁出 Tutorial 的当前依赖。

修正范围：合法 provider 等待可以持续 `PENDING`，已可判定错误仍须尽早失败；sandbox 只约束 filesystem effects，approval 由调用方显式请求并在未获一次许可时 fail closed；主仓非平凡模型、协议或用户可见变化必须同 PR 新增或更新 recorded-session，真实组合和普通示例不能自动替代；bundle 链限定自动启用配置层；owner 按事实/行为/人的语境使用。图示同步修正文义、五卡重叠、Loader 悬空连线和 provider 证据归类；总览页删除重复 owner 图。

引用不再放宽宿主门禁：现行外链转为 release tag `dsh-v0.2.0-rc.2`，历史样本保留 release tag、PR 或准确日期/标题。区分真正 release tag 与旧本地同步树。286 处现行引用、109 个不同目标路径均存在，Markdown 标题锚点已核对；唯一来源内容差异为配对清单的本地研究排除项，不影响正文对配对机制的说明。Web seam 的历史样本单独注明获取历史对象的条件，不能用不可取得的历史冒充已复核的现行来源。

实际验证：

- `node verify.mjs` 通过：34 Markdown、2 scripts、23 SVG；两脚本的 `node --check` 通过，`git diff --check` 通过。
- `node verify.test.mjs` 通过：完整语料副本从目录外执行成功；8 个 invalid case 经真实 verifier 拒绝（4 种错误 ref、跨卷 SVG、越界链接、缺失锚点、缺失结尾换行）。测试只用 Node 内置模块，不依赖宿主仓库。
- 23 张 SVG 全部通过 XML、viewBox/尺寸及 `rsvg-convert` 渲染；修正图另外检查卡片间距、连接坐标与保守文字宽度。未进行视觉验收，不能用成功渲染宣称布局已由看图确认。
- `pnpm run test:docs`：19 passed / 2 failed；`pnpm run doc-sync`：41 passed / 2 failed。Markdown links/wrap、translation pairing、文档构建与 doc-typecheck 通过。两失败均为 `verify-repository-references`、`verify-concrete-terms`，实际失败项位于目录外的其它研究语料；本语料引用冲突已消除，没有修改全库门禁或无关研究目录。全库文档检查仍未绿色，不得将目录级通过替代该结论。

本轮不新增 DSH Agent Note：修复教学解释和语料自己的验证，不改变 DSH 运行时或主仓持久决定。历史维护条目保留各轮事实；0012 中 owner 图删除和待验证状态的误记已在其条目注明本轮实际结果。

## 2026-10-01 的 0012 轮：原生开发模型图解与术语入口

基线不变，继续面向新建独立 DSH 插件仓补强入口页。

1. **图解入口**：`native-development-model/` 新增开发闭环、owner/证据、证据路由、新仓起步、插件生命周期、Plugin → Bundle → Profile 分层和交付判断角色七张 SVG；图示只表达关系与流程，具体条件仍由正文和固定版本的一手来源拥有。每张图均由本卷 `figures/README.md` 登记，`verify.mjs` 将图归属限制在本卷 figures 目录。
2. **术语入口**：新增 `02-terms-and-mental-models.md`，按运行时、组合分发、变更组织、验证判断四组解释 Plugin、Context、Loader、inject、effect/disposer、HMR、owner、Agent Note、Plan、goal、bundle、profile、oracle、real composition、snapshot、CI、semantic review 等词，说明常见误解并链接固定版本 DSH 一手来源。
3. **入口导航**：native model README、总览页和新仓起步页均明确链接术语页；根 README 与维护说明改正“原生开发模型当前不使用图示”的旧描述。总览页新增 Plugin/bundle/profile 与 acceptance-roles 图；当时仍重复使用 owner 图，实际删除在 0013 轮完成。
4. **验证**：当时目录 verifier 通过。该条目未收录随后执行的 Markdown links/wrap、翻译配对与 `git diff --check` 结果；本次以 0013 轮的实际结果作为当前证据，不将旧记录中的待检查项写成绿色验收。本轮不新增 Agent Note：内容是现有 DSH 机制的教学归纳，不是新的 DSH 持久决定。

## 2026-09-30 的 0011 轮：语料更名与 sdlc-tutorial 迁出

基线不变，仅动目录结构与引用，不改任何对 DSH 一手来源的事实断言。

1. **语料更名**：`_agent_ready_development/` → `_dsh_plugin_agent_ready_development/`。旧名描述对象模糊（“agent ready”未说明面向哪类仓库），新名写清定位：面向新建独立 DSH 插件仓的 agent-ready 语料。根 `README.md`、引用扫描脚本的 `CORPORA`、`scripts/translation-pairing.manifest.json` 与全部跨语料引用同步；其余语料目录下的旧路径引用已清扫（本目录的 `verify.mjs` 禁止正文点名兄弟语料目录，故本节不写其目录名；改名后的跨语料引用见各自仓库）。
2. **`sdlc-tutorial/` 迁出**：该卷的 01–05 与图示迁入 FAQ 语料的 `17_dsh-native-development-process/`（与本轮同时新增），以贯穿案例（PR #5004 的交付提交）与三条立场为正文主线，不再作为本语料的第四卷；本语料保留 `native-development-model/`、`sdlc-reference/`、`repo-harness/` 三卷。`verify.mjs` 的 `owningFiguresDirectory` 删去 `sdlc-tutorial` 分支（该目录已不存在）。
3. **引用修正**：FAQ 07 的 `research.md` 两处 tutorial 出处改指 FAQ 17（02 页与 answer.md），评估语料 README 的“教程与立场”与来源表同步改指 FAQ 17。本页与各卷正文中记录历史轮次的 `sdlc-tutorial/NN` 字样保留原样——它们描述当时状态，不改写成现在时。

## 2026-09-30 的 0010 轮（变更账本＋无引文钉专项）

同基线换角轮（目标 `goal-9417a210`；方法与全语料修复清单记于同轮的另一份语料账本，此处只留本语料结论）。本语料修复：`sdlc-reference/11` 的 release 间隔回归 **19–41 分钟**（重测 23m48s/40m34s/19m27s，0009 轮的「24–41」与「19 来自 release-commit 端点」归因均不可复现）与本页 `:120` 同步。核对后未改动：PR CI job 结构（`ci.yml` 定义 11 个 job＝needs 9＋不进聚合的 windows-coverage＋聚合 all-checks-passed，与 `sdlc-tutorial/03:65-67`、`sdlc-reference/04:53-62` 逐字对账）；run-gates 18 mode 与 `run-gates.ts:19-37` 行钉；skills 15 目录/13 dsh- 前缀/9 个以 Use 开头（agent-experience 为 symlink）；plugin-manager 簇（OPTIONAL_BUNDLES 四包 `profile.ts:213-218`、Web 页一键开关、plugin-manager 行 Config 8 字段）；`repo-harness/03` 等无引文钉抽查全中。落点决策：0009 跨度新增的 `verify-upgrade-guides.ts`、`lane-test-budget.spec.ts`、`persistence-schema-snapshot.spec.ts` 三个文件按问题驱动口径均不追（语料零断言依赖；verify-upgrade-guides 已由 `repo-harness/03:33` 的 skill 落点覆盖，可选在 `sdlc-reference/11` 补一句指路，非义务）。方法论发现：无引文的行号区间钉（`path:N-M`）是 ref-sweep 盲区，本轮约 60 处漂移全靠人工实证重锚，后续每轮须保持承重钉抽样实证。

## 2026-10-18 的 0.2.1-rc.2（`dsh-v0.2.1-rc.2`）re-pin：runtime invariant 退役与 0.2.1 线对齐

本语料的固定基线从 `dsh-v0.2.0-rc.2` 推进到 `dsh-v0.2.1-rc.2`（跨度 1925 个 commit、8431 个文件）。本语料 118 个唯一目录外 DSH 引用路径（158 个唯一 URL、350 处文本出现）全部改钉；`verify.mjs` 的钉版正则、`repo-harness/00-index.md` 的基线声明、`sdlc-reference/12` 与 `sdlc-reference/figures/agent-contract-evidence.svg` 的基线文字同步。`_misc/_references/00-index.md` 按冻结政策只更新基线行（正文与外部文章不动）。

钉版复核：118 个目标路径逐条 `git cat-file -e` 复核，106 条直接通过；12 条按新基线改写——10 个 `.agents/notes/implemented/<class>/<name>.md` 已随跨度归档，同名改钉 `.agents/notes/archived/<class>/<name>.md`（`2026-06-11-quality-gates`、`2026-07-05-uniform-agent-note-format`、`2026-07-08-self-referential-cordis-toolset`、`2026-07-19-remove-generated-agent-note-index`、`2026-09-03-semantic-issue-templates-and-policy`、`2026-09-06-master-only-platform-ci`、`2026-09-11-production-blame-approval-weight`、`2026-09-15-pr-approval-delegation`、`2026-09-16-author-approval-credit`、`2026-09-16-sandbox-same-mode`）；`docs/defensive-patterns.md` 从单页变为目录，改钉 `docs/defensive-patterns/README.md`；`packages/core/agent-loop/src/invariant.ts` 随机制退役删除，不是路径继任问题。47 个带 fragment 的钉版 URL 的锚点在 `dsh-v0.2.1-rc.2` 全部解析（含 1 个 `#L32` 行号锚）。

机制改写：

1. **运行时 invariant 机制整族退役**（权威：upgrade guide `docs/upgrade-guide/v0.2.0-rc.2/remove-runtime-invariants/guide.md`）。删除 `@deepseek-ai/dsh-invariants` 包、各包 `./invariant` 子路径与测试、`ctx.invariants` 服务、`verify-package-invariants` 与 `verify-built-package-invariants` 门禁、`sdk-minimal` 的五条 invariant 行，以及 `INVARIANT` 编码的 listener rethrow 路径；根 `AGENTS.md` 与 `packages/AGENTS.md` 的相关条令整条移除，新树 `/invariant` 路径数为 0。语料在 14 个正文页与 6 张图上改写或删除现行表述：`repo-harness/{00-index,01,02,03,04,05,07,08}`、`sdlc-reference/{00-index,04,06,12}`、`native-development-model/{00-index,02}`，图同步指 `figures/feedback-layers.svg`（删去第 5 层并重编号）、`participation-ladder.svg`、`fresh-agent-loop.svg`、`figures/evidence-routing.svg`、`change-control-map.svg`、`agent-contract-evidence.svg`。`repo-harness/05` 拥有退役口径与升级指南落点，`sdlc-reference/12` 的引文换成 `docs/architecture.md` 现行原文。

2. **Skills 计数**：`.agents/skills/` 从 15 个目录（13 个 `dsh-` 前缀）变为 19 个（16 个），新增 `cordis-styling-nitpicking`、`dsh-error-handling`、`dsh-official-plugin-artwork`、`dsh-responsive-ui` 四个 Skill；`agent-experience/SKILL.md` 仍是指向 agent-preset 包的符号链接。`repo-harness/03` 的任务分组由四组改为五组，本页 §2 同步。

3. **`.agents/notes/` 大批归档**：英文 Note（不含 `README.md`/`AGENTS.md`）中 implemented 由 526 篇降至 293 篇（294 会把 `implemented/CLAUDE.md` 这个指向 `AGENTS.md` 的符号链接算进去），archived 由 641 篇升至 924 篇。`sdlc-reference/01` 的“不设集中索引”引文在跨度内被上游改写，已换成 `.agents/notes/README.md` 现行原文，no-index Note 的落点改述为已归档的历史记录；proposed 英文提案由 39 篇增至 42 篇（`sdlc-reference/09`）。

4. **`docs/AGENTS.md` tier 表**：新增 `defensive-patterns/` 行（review 执行的规则按 artifact 分页），生成 reference 行新增 `cli-help`；`repo-harness/06` 登记 `docs/cli-help.md` 这一新生成目录。`repo-harness/08` 的 “Release expectations” 引文整段换新（experimental 状态与发布、安装、可选交付无关；非 experimental runtime 包需产品用途或显式分类），并登记 `packages/experimental/README.md#status` 的 experimental / optional / official 三分。

5. **包分组**：`packages/hooks/`、`packages/webhook/`、`packages/runtime-diagnostics/` 三组解散，`packages/experimental/` 收编全部可选包；按深度精确口径（`^packages/[^/]+/[^/]+/package\.json$`），包总数 316 → 342、组数 55 → 52、experimental 包 21 → 47。

6. **根 `AGENTS.md`**：`pnpm run build` 拆成 `build:artifacts` + `build:check`（`sdlc-reference/04` 的改动面表同步）；新增 dsh-error-handling 与 official plugin artwork 两条条令；defensive patterns 入口改为 `docs/defensive-patterns/README.md`；Windows packaging/signing 入口改为 `apps/desktop/windows-signing/README.md`（`sdlc-reference/11` 两处改锚）。

7. **tag 计数**：`dsh-v*` tag 从 25 个增到 32 个（新增 `dsh-v0.2.1-alpha.1`…`alpha.5`、`dsh-v0.2.1-rc.1`、`dsh-v0.2.1-rc.2`）；`sdlc-reference/11` 的「截至基线」计数同步。

8. **落地页改名收尾**：本语料起落地页不再用 `README.md`（仓库 bilingual pairing 门禁把任意 `README.md` 当产品文档语料），卷目录用 `00-map.md`、其余目录用 `00-index.md`。本页 §1 与结构约束 #15、根 `00-index.md`、两个卷的 `00-map.md`、`native-development-model/figures/00-index.md` 的主入口与 `verify.test.mjs` 的负例文件路径同步改指；`verify.test.mjs` 9 个 case 全部通过。

9. **`_misc` 例证基线**：`_misc/_eval_harness/` 的 DSH 例证从上一轮本地同步（`dsh-v0.2.0-rc.2` 卷）的树推进到 `dsh-v0.2.1-rc.2` 的 release commit，随改的两处读数为例证卡的字数上限（≤1,960 → ≤2,080 词）与工作流计数（20 → 25）；`_misc/_references/00-index.md` 只更新基线行。

核对后未改动的部分：`docs/persistence-changes/releases/` 仍是 26 个 release 页；AGENTS.md 总数仍是 22（根加 21 个子树；`snapshots/**/workspace/` 内的同名 fixture 不计）；`run-gates.ts` 仍是 18 个 mode；`SESSION_FORMAT_VERSION` 仍是 4；vendor cordis 仍是 `4.0.0-rc.7`；`tool-cordis` 仍只注册 `cordis_inspect_list`/`cordis_inspect_query` 两个只读工具；`snapshots/AGENTS.md`、`.github/` policy、`scripts/release/**`、review-ownership 与各发布 lane 的机制陈述逐条复核后仍成立。

验证：`node _dsh_plugin_agent_ready_development/verify.mjs` 通过（35 Markdown、2 scripts、26 SVG）；`node _dsh_plugin_agent_ready_development/verify.test.mjs` 通过（1 个接受 case、8 个拒绝 case）；`node _misc/verify.mjs` 通过；外部引用反查对本语料报 0 处路径失效、0 处行号越界、0 处引文漂移。repository-level `doc-sync` 未重跑，2026-08-24 条目记录的目录外阻断仍然适用。

## 2026-11-02 的内容补强：安装判定、patch 语义与两类插件树

基线不变（`dsh-v0.2.1-rc.5`）。本轮不 re-pin，只把一手来源已核实、但本语料尚未承接的插件作者内容补进正文：

1. `native-development-model/01` §2/§5：补 `dsh plugin remove` 的数据留存边界；补“先建一个有表面的 profile”与 `--from-default-profile` 的替换语义，避免在 base-only profile 上把“没有界面”误判成插件失败。
2. `native-development-model/02` 的 PENDING/Patch/Config 三节：补三段式诊断顺序；补 id 命中整份替换 `config`、`insert` 加新行、没有 `dsh.bundle` 的包不会成为层；补配置五层与 `Config.volatile()` 的设置面。
3. `repo-harness/09` §3/§5：补安装的授权面（构建脚本、git `prepare` 放行、版本豁免不授权脚本）；新增 Host 插件与 Client 插件的加载路径区分，明确本卷前面的 `cordis.yml` 路径只覆盖 Host 插件。
4. `repo-harness/04`：补 Preset 与 Profile 的层级区别。

核对后未改动的部分：三卷的 owner/证据/评审主线、`sdlc-reference/` 的主仓制度、图示与既有引用政策不变；新增外链全部指向 DSH `master` 的一手文档或源码。

验证：`node verify.mjs` 通过（37 Markdown、2 scripts、27 SVG）；`node verify.test.mjs` 通过（1 个接受 case + 10 个拒绝 case，新增一条兄弟语料引用负例）。共享宪章从内容页的兄弟语料扫描中豁免，内容页的禁令不变。

## 2026-11-09 委派/编排断言对齐审计

基线不变（`dsh-v0.2.1-rc.5`）。动因：同一基线上另一份研究语料重做了委派与编排专题的入门层与口径，需要确认本语料是否含会与之冲突的机制断言。

方法：全文检索 `subagent`、`workflow`、`ralph`、`goal`、`委派`、`并行`、`depth`；命中的正文逐段读。结论：

1. 本语料里的 `workflow` 全部是 GitHub Actions 语义（`.github/workflows/**`、policy workflow、release workflow），不含委派原语的机制陈述；三卷没有 `subagent`/`ralph` 的专节。
2. 涉及 goal 与 fork/spawn 的四处陈述与对齐后的口径一致，未改正文：`native-development-model/02` 的「Goal 服务保存状态；何时续轮由其他 consumer/driver 决定」与「`complete` 是目标状态，不是独立完成认证」；`native-development-model/03` 的「fork 拿父级已完成 turn 的一次性快照，spawn 从空会话开始」与「resume 或 fork 之后要显式 rearm」。
3. 本语料不登记委派深度、终态词表或通道能力矩阵，因此没有需要跟随「workflow 分支计数但不设闸」口径的段落。

验证：`node _dsh_plugin_agent_ready_development/verify.mjs` 通过；本语料的外部引用反查报 0 路径失效、0 行号越界、0 引文漂移。

## 2026-11-10 委派/编排专题二轮复核

基线不变（`dsh-v0.2.1-rc.5`）。动因：2026-11-09 的审计早于委派与编排专题当日后续的源码复核（13:48–18:24）；这些复核改了 `blocked` 的机械门槛、Team 消息持久化、child preset 范围、`interrupt_agent` 的后端差异与终态词表，需要按这些增量重查本语料是否仍成立。

方法：全文检索 `blocked`、`complete`、`rearm`、`preset`、`agentPreset`、`interrupt`、`run_in_background`、`settle`、`终态`、`tool description`、`README`、`request/header`、`实际工具面`；命中的正文逐段读，再回 DSH 一手来源核对。结论：

1. 本语料没有 Team、`interrupt_agent`、`run_in_background`、委派终态词表或通道能力矩阵的对应陈述；这些修正不改变正文。
2. `native-development-model/02` 的 Tool 定义补一句：工具 `description` 是模型看到的选择策略；包 README 与 JSDoc 是仓库内文档，不会自动进入模型请求。依据 `docs/cookbook/adding-a-tool.md` 的 The minimal shape 节（注释 “what the model sees”）与 `docs/architecture.md` 的 Turn flow 节（请求装配只列 prompt sections + tool schemas）。
3. `native-development-model/02` 的 goal 定义补上持久相位与 `blocked` 的区分：相位有 `active`、`paused`、`blocked`、`complete`；`blocked` 是停止续跑的另一种相位，不是完成，可在剩余轮预算内 `resume`。原句「`complete` 是目标状态，不是独立完成认证」保留。依据 `packages/goal/goal/README.md` 的 Drive the lifecycle 节与 `docs/subsystems/goal.md`。
4. `native-development-model/02` 的「Goal 服务保存状态；何时续轮由其他 consumer/driver 决定」、`native-development-model/03` 的 fork/spawn 上下文边界与 resume/fork 后 rearm 的表述仍成立；child preset 范围与模型路由不在本语料范围内。
5. 本语料的「真实组合 / 逐层证据」表述与委派专题的证据分层一致：Loader 加载不等于行为成立，模型请求、持久状态或用户可见结果才是行为证据；未改正文。

核对后未改动的部分：三卷的 owner/证据/评审主线、`sdlc-reference/` 的主仓制度、图示与既有引用政策不变。

验证：`node _dsh_plugin_agent_ready_development/verify.mjs` 通过（37 Markdown、2 scripts、27 SVG）；`node _dsh_plugin_agent_ready_development/verify.test.mjs` 通过（11 个 case）。新增的三条外链（`packages/goal/goal/README.md#drive-the-lifecycle`、`docs/cookbook/adding-a-tool.md#the-minimal-shape`、`docs/architecture.md#turn-flow`）已按本地 rc.5 树核对路径与锚点；未重跑全量外部引用反查。

## 2026-11-14 的双受众升级：Agent-Friendly Repo 蓝图、独立插件仓实战样板与正文去考古化

基线不变（`dsh-v0.2.1-rc.5`）。动因：从真实使用者视角系统审阅整套语料后，明确读者集中于两类人群——**不写 DSH 代码但借鉴 Agent-Friendly Repo / Development Harness 思想的团队架构师**，以及**新建独立 DSH 插件仓并落地轻量开发 Harness 的插件作者**。原有三卷骨架与一手事实扎实，但存在四处使用体验断层：根入口缺少高维第一性洞察与双受众分流表；`repo-harness` 未把散落在 `scripts/verify-*.ts`、`adding-a-package.md`、`defensive-patterns`、`Model Experience` 里的防 Agent 写腐化武器库抽成可迁移模式，也缺少总装蓝图与裁剪阶梯；`native-development-model/01` 停在文字清单，缺可直接复制的目录骨架、`package.json` 依赖镜像、真实 `Loader` 组装测试与 `pnpm pack` 冒烟样板；十余篇面向读者的正文残留内部复核轮次编号与易随版本漂移的动态计数。

本轮在不打乱既有三卷目录结构、不破坏任何存量文件名与章节锚点的前提下完成五组升级：

1. **顶层思想提炼与双轨路由（`00-index.md`、`sdlc-reference/00-index.md`、`repo-harness/{00-map,00-index}.md`）**：根落地页新增「干活主力变成 Agent、人类只握方向盘」的五条底层洞察、十项可迁移工程实践总表（问题场景 → DSH 原生机制 → 通用迁移套路 → 章节入口）与双受众阅读路线（路线 A 纯思想借鉴 vs 路线 B 独立 DSH 插件开发）；`sdlc-reference/00-index.md` 的 12 篇参考目录补上「外部借鉴定位」列（`通用高价值迁移` / `插件仓按需裁剪` / `仅主仓治理样本`），消除非 DSH 读者误把主仓专属重武器当成通用必选项的困惑。
2. **Agent-Friendly Repo 核心武器库与收官蓝图（`repo-harness/05`、`08`、新 `10-agent-ready-repo-blueprint.md` 及新图 `figures/human-steering-and-gates.svg`）**：`repo-harness/05` 新增专治 coding agent 八类高频恶习的机械门禁模式表（棘轮防退化基线锁、模块依赖拓扑锁、文档代码块编译与类型同构锁、导出契约与禁用空泛词锁、配置与声明闭包锁、穷举生成目录新鲜度锁、常驻文档词数预算锁、封存归档防篡改锁）；`repo-harness/08` 新增防代码腐化的三道模块契约防线（`adding-a-package.md` 的 16 类职责后缀与禁 `utils/helpers/common`、内部静态类型信任与边界显式 `resolve(request): Spec` 及提交点才改共享状态、包级 `Model Experience` 预算与 `agent-experience` 按需披露）；新增第 10 章总装蓝图，收束人类不可下放的四个方向控制面、Tier 1/2/3 规模裁剪阶梯、通用根 `AGENTS.md` 起步骨架与零第三方依赖的 Node `scripts/verify.mjs` 最小门禁骨架，并在 `repo-harness/02`、`03` 补交叉指针。
3. **独立 DSH 插件仓最后一公里实战样板（`native-development-model/01`、`02`、`repo-harness/09`）**：`native-development-model/01` 补齐单包 bundle 目录树、带 `dsh.bundle`/`engines.dsh`/`peerDependencies` 与 `devDependencies` 同版本镜像的 `package.json` 样板、Function Plugin（禁 `export default`，锚定事故复盘 `0001-acp-default-export-drops-inject.md`）与 Service Plugin 代码骨架、仅依赖公开包（`@deepseek-ai/cordis`、`@deepseek-ai/dsh-system-prompt`、`@deepseek-ai/dsh-tools`、`vitest`）的真实 `Loader` + `Include` + `fiber.dispose()` HMR 清理测试样板、`pnpm pack` → `--from-default-profile` → `dsh plugin add` → `--dump-config` → `remove` 五步本地冒烟命令链，以及 40 行独立插件仓 `AGENTS.md` 起步模板。
4. **正文去考古化与引文逐字精修（14 篇正文）**：将散落在 `00-index.md`、`repo-harness/{01,03,06,07}`、`sdlc-reference/{00-index,02,03,05,10,11}`、`native-development-model/03` 中的内部轮次注记（`0008/0009/0010/0011 复核`、`rc.5 轮复核`、正文基线头）与易漂移的实时计数全部收敛回本维护账本，正文改写为耐腐化的定性契约陈述；同步把 `native-development-model/{00-index,03}` 两处历史分号截断引文及 `repo-harness/10` 新引文核对恢复为 100% 逐字原文。
5. **自包含校验器升级（`verify.mjs`、`verify.test.mjs`）**：按共享宪章 `CORPUS-CHARTER.md` §4 允许 `/commit/`、`/pull/`、`/issues/`、`/discussions/` 四类不可变事件永久链接；新增 GFM 表格列数一致性检查、面向读者的正文轮次/基线注记防回流检查，以及宿主多语料并存时共享宪章 `CORPUS-CHARTER.md` 的 SHA-256 一致性校验。

验证：

- `node --check _dsh_plugin_agent_ready_development/verify.mjs` 与 `node --check _dsh_plugin_agent_ready_development/verify.test.mjs` 通过。
- `node _dsh_plugin_agent_ready_development/verify.mjs` 通过：38 Markdown、2 scripts、28 SVG。
- `node _dsh_plugin_agent_ready_development/verify.test.mjs` 通过：16 个自包含正负例全部通过（含新增的不可变事件链接正例，以及表格列数错位、正文轮次注记回流、正文基线头回流、兄弟宪章哈希不一致四个负例）。
- 新图 `repo-harness/figures/human-steering-and-gates.svg` 经 `rsvg-convert` 渲染为 2× PNG 并通过看图工具逐项视觉验收，确认容器留白、中英混排字距、双向箭头与底部闭环条无裁切、无重叠。
- 全量源码反查与排版门禁通过：对全部 38 个 Markdown 文件对照本地 `dsh-v0.2.1-rc.5` 树逐条核验 467 处目录外 DSH URL 与 116 个 `#fragment`/`#L<n>` 锚点（0 失效）、72 处带出处 blockquote 逐字比对（0 漂移）、AST 单物理行段落折行检查（0 违规）、禁用词与错误组织名扫描（0 违规），以及 `git diff --check -- _dsh_plugin_agent_ready_development` 通过。

## 2026-11-14（二阶段）结构彻底劈分、四篇新专章、全量 32 张 SVG 视觉整修与双向清单门禁

基线不变（`dsh-v0.2.1-rc.5`）。动因：一阶段完成后继续按“全文件零死角覆盖 + 结构彻底劈分 + 全量配图逐张渲染挑刺”的高标准推进，解决原先卷一与卷二边界缠绕、独立 DSH 插件仓工程深度偏薄、存量 SVG 文字越界/穿字/误译以及部分章节残留动态硬数字的问题。

本阶段完成五项结构级升级：

1. **卷一（`repo-harness/`，扩至 11 篇）彻底去插件细节化并新增防漂移专章**：将 `Preset`/`Profile` 等 DSH 插件机制迁回卷二；重写 `01`（通用零历史 Agent 六步回路）、`04`（通用 L0–L3 改动爆炸半径阶梯与单一撤销协议）、`06`（动态可观测四面镜）、`07`（删去重复迁移表，深挖机器门禁查不到的 6 类语义盲区与 Harness 经济学）、`09`（平台生态入口可读性设计），扩充 `10` 为开箱即用的新仓四件套模板（`AGENTS.md` + `scripts/verify.mjs` + 轻量决策记录模板 + 通用任务 `SKILL.md` 模板）；新增 `11-spec-drift-and-decision-metabolism.md` 与配图 `figures/anti-drift-metabolism.svg`，系统拆解高频 Agent 迭代下的四种老化死法、事实原地覆盖、推理残渣（CoT Leakage）清洗与决定取代/归档新陈代谢。
2. **卷二（`native-development-model/`，从 4 篇扩编至 `00`–`06` 共 7 篇）重装升级为独立插件仓实战手册**：`01` 聚焦 Day-1 最小单包 Host Bundle 快速通关；`02` 收编 `Preset vs Profile` 分界与一行自检；`03` 聚焦 DSH 会话日志、Compaction 遮蔽、`resume/fork/spawn` 存活矩阵与 `SessionEventMap` 义务；新增 `04-plugin-repo-topologies.md`（单包 Host / Host+Client 双树双编译器面 / Capability Seam 多包三种标准拓扑与五层配置 `Config.volatile()`）、`05-cordis-contracts-and-model-experience.md`（Cordis 六条防坑铁律、Waterfall `next()`、静默排空卸载与 `Model Experience` 注意力预算）、`06-plugin-gate-and-ci-harness.md`（零依赖 `scripts/verify-plugin.mjs` 完整模板、带 `PENDING` 诊断的 Loader/HMR 测试、基于 `ScriptedLlmAdapter` 与独立 `workspace.expected/` 的无密钥会话回放、插件仓 GitHub Actions `ci.yml` 与两份插件专属 `SKILL.md`），并新增三张配套架构图。
3. **卷三（`sdlc-reference/`，全量 12 篇逐页精审）去漂移与外部借鉴切面补齐**：清除 `01` 与 `09` 中易随主仓演进腐化的实时计数（Note 各状态篇数、子树 `AGENTS.md` 数、Skills 目录数、rescoped 包硬编码数字），为 `02`、`07`、`08`、`09`、`10`、`11` 补齐「主仓专属参数 vs 可迁移工程不变量」切面提示，更新三卷精确互链。
4. **全量 32 张 SVG 逐张渲染 PNG 与视觉精修**：修复 14 张存量 SVG 的容器越界、连线穿字、双向重叠箭头与机械误译（含修正 `three-red-cases.svg` 中对 `dead code` 的字面错译为“待删除的死代码”，修复两卷 `evidence-routing.svg` 的穿字竖线与窄卡文字溢出等），绘制 4 张新架构 SVG，并将全部 32 张 SVG 经 `rsvg-convert` 渲染为 PNG 后逐张目视确认零越界、零穿字、零重叠、零误译。
5. **维护清单双向锁与 `verify.mjs` 强化**：在本页 §7 建立全部 42 个入库 Markdown 页面的双向清单（`role` / `verifiedAt` / `status`）；升级 `verify.mjs` 强制文件树与 §7 清单双向一致、静态估算全部 SVG `<text>` 相对外包 `<rect>` 与 `viewBox` 的边界防越界、拦截误译与会话视角残留及硬编码动态计数回流，并在 `verify.test.mjs` 补齐对应正负例。

验证：

- `node --check _dsh_plugin_agent_ready_development/verify.mjs` 与 `node --check _dsh_plugin_agent_ready_development/verify.test.mjs` 通过。
- `node _dsh_plugin_agent_ready_development/verify.mjs` 通过：42 Markdown、2 scripts、32 SVG。
- `node _dsh_plugin_agent_ready_development/verify.test.mjs` 通过：全部自包含正负例通过。
- 全量 32 张 SVG 均经 `rsvg-convert` 渲染 PNG 并逐张通过看图工具完成视觉验收。
- 全量源码反查与排版门禁通过：42 个 Markdown 文件对照本地 `dsh-v0.2.1-rc.5` 树逐条核验全部目录外 DSH URL 与 `#fragment`/`#L<n>` 锚点（0 失效）、全部带出处英文 blockquote 逐字比对（0 漂移）、AST 单物理行段落折行检查（0 违规）、禁用词扫描（0 违规），以及 `git diff --check -- _dsh_plugin_agent_ready_development` 通过。

## 2026-11-14（三阶段）三卷目录重命名与共享维护宪章结构对齐

基线不变（`dsh-v0.2.1-rc.5`）。动因：二阶段完成内容劈分后，存量目录名仍残留历史演进包袱——`native-development-model/` 未体现独立插件仓主语且易与原生模块或主仓流程混淆，文件系统字母序与逻辑卷序倒挂，`CORPUS-CHARTER.md` §6 的事实归属表也尚未收录本语料的三卷边界。

本轮变更：

1. **三卷子目录重命名**：`repo-harness/` → `01-general-repo-harness/`（跨语言通用 Agent-Friendly 仓库工程学），`native-development-model/` → `02-dsh-plugin-harness/`（独立 DSH 插件仓开发与专属 Harness 实战），`sdlc-reference/` → `03-dsh-sdlc-reference/`（DSH 主仓原生 SDLC 条款与一手证据参考字典）。历史记录段落中的旧目录名按宪章 §3 保留当时读数，现行导航、内部互链、§7 入库页面双向清单、`verify.mjs` 的 `owningFiguresDirectory` 与 `verify.test.mjs` 全部切换至新路径。
2. **根入口与共享宪章更新**：`00-index.md` 增补顶层自明目录树并同步全部入口链接；`CORPUS-CHARTER.md` 在 §2、§6、§7 补齐 `_coverage/00-corpus-maintenance.md` 维护账本、`01-general-repo-harness/`、`02-dsh-plugin-harness/`、`03-dsh-sdlc-reference/` 三个事实归属家以及 `governance` 页面角色，并按宪章哈希一致性规则同步四份语料的 `CORPUS-CHARTER.md` 副本及外部入站链接。

## 2026-11-14（四阶段）三卷边界深审归位、源码硬核缺口补完与对外认知脚手架

基线不变（`dsh-v0.2.1-rc.5`）。动因：三卷目录改名并钉死定位后，重新以零上下文外部读者与真实独立插件仓开发视角通读全部正文并交叉比对 DSH 一手 `docs/cookbook/`、`docs/postmortem/0001`–`0004`、`docs/capability-seams.md`、`docs/subsystems/commands.md` 与 `packages/client/tsdown.client.ts`，清理跨卷历史残留、补齐外部全栈插件构建与通信硬核断层，并搭齐对外落地脚手架：

1. **跨卷边界归位与对外叙事反转（`01/09` 重塑、`01/{06,08}` 调序、`02/01` 收编）**：将原 `01-general-repo-harness/09-plugin-author-entry.md` 中纯属 DSH 插件分发与安装的细节（`dsh.bundle` vs `dsh.profile` 的 `Nothing is both` 互斥、`engines.dsh` 对等依赖回退、`dsh plugin add` 安装期仅放行 `prepare` 脚本的安全边界，以及 `plugin-three-structures.svg`）完整迁回 `02-dsh-plugin-harness/01-new-plugin-repository.md`，并同步修正宿主工作区外部入站链接；卷一第 `09` 章改名为 `09-platform-and-multi-repo-legibility.md` 并重绘 `multi-repo-platform-legibility.svg`，提炼跨语言平台底座仓赋能下游扩展仓的四条通用准则；将 `01/06` 与 `01/08` 调整为先给 Python / Go / Web 全栈 / 通用 Monorepo 对标实现、再列 DSH 标本证据的对外视角。
2. **卷一新增存量老仓库（Brownfield Repo）渐进改造实战（`01/12-brownfield-repo-migration.md` + `brownfield-ratchet-migration.svg`）**：面向持有数万行历史包袱的外部团队，提供 10 项仓库 Agent 友好度体检评分表、Day 1（150 行导航止血）→ Week 1（单调指纹棘轮锁债）→ Month 1（从高频返工评论提炼 `SKILL.md` 与首条真入口回放）不停工演练、仅开放 `--prune` 无一键刷新后门的零依赖 `scripts/ratchet-check.mjs` 完整源码，以及锚定 `2026-09-19-no-unknown-casts.md` 的 DSH 原生棘轮实证。
3. **卷二补齐宿主现成服务货架、五大扩展配方与全栈客户端打包/RPC 闭环（新 `02/07`、升级 `02/{00,02,04,06}` + `plugin-extension-decision-tree.svg`）**：`02/00-index.md` 增设一页式「需求 → 扩展原语 → 拓扑 → 最窄证据」选型总表，`02/02` 补齐 `根 ctx vs 会话 agent.ctx`、`Tool vs Command vs Skill`、`presentResult vs presentationMeta`、`Typert @Remote`、`Volatile<T>` 词对；新建 `02/07-extension-recipes-and-host-services.md`，完整对齐 `docs/capability-seams.md` 梳理 12+ 个可注入宿主底座服务（`fs`/`shell`/`subprocess`/`jobs`/`approval`/`sandboxPolicy`/`spillStore` 等），并给出生产级 `defineTool`（无损 JSON 直通 PTC `await tools.<name>`、CLI `presentResult` 与 Web `presentationMeta` + `tool.call.toolview` 双轨真相、`ctx.jobs.start` 信号交接、Session V4 `MessageSourceMap` 声明合并）、五层工具钩子、`ctx.commands` 斜杠命令、`systemPrompt.section()` 与协议桥接配方；在 `02/04` 补齐外部独立仓构建 `lib/client.js` 必需的 `tsdown.config.ts`（`window.__ModuleLoader__.load` lazy-CJS 闭包、`PLATFORM_MODULES` 共享基线与裸包名根行挂载硬约束）、`TypertRemoteService` + `@Remote` + `RemoteErrorDetailsMap` 五步跨端通信、`Volatile<T>`（`.get()` + `.role('secret')`）及第三方插件无 `BUNDLE_PREVIEWS` 接口边界，并在 `02/06` 的 `verify-plugin.mjs` 中新增 `dsh.client` 双面产物校验。
4. **卷二新增排障与四大真实事故复盘专章（`02/08`）+ 卷三与根入口全面搭桥（`03/00-index.md`、`03/{01,03,04,05,06,12}`、`00-index.md`）**：新建 `02/08-troubleshooting-and-postmortems.md`，提供 8 大高频插件症状 1 分钟排障速查表，并从插件作者防复发视角深度拆解 DSH 全部四份官方 Postmortem（`0001` 默认导出吞 `inject` 与 `ctx.get()` 可选依赖、`0002` YAML 动态求值边界与快照盲刷吞 `UNKNOWN_TOOL`、`0003` 裸 Vite 缺 `__DSH_BOOT__` 白屏与错端口假验收、`0004` 子进程非零退出码与沙箱良性前缀误拼）；在 `03/00-index.md` 增设研发全生命周期六阶段串联表，并为其余 6 篇尚缺导读框的参考页补齐 `> **外部借鉴切面**`（至此卷三 12 篇全覆盖）；在根 `00-index.md` 升级三类外部读者速通与完整落地处方及十六项工程实践总索引。

5. **源码级逐行反查、全量代码块 `tsc` 实测编译与三层防跑偏定位约束体系落地（根 `AGENTS.md`、三卷 `00-map.md` 契约化、`verify.mjs` 边界门禁）**：逐条回对 `packages/fs/fs`、`packages/session/working-directory`、`packages/jobs/jobs`、`packages/core/agent`、`packages/experimental/client-ui-cot-translation`、`vendor/cordis` 与 `vendor/loader` 真实 TypeScript 签名并驱动 `ts.createProgram` 对全库 `ts` 代码块执行严格类型检查，修正 `02/07` 中 `ctx.workingDirectory.ensure()` + `ctx.fs.resolve()/writeText()/processPath()` 与 `ctx.jobs.start({ owner: exec.agent?.session.id })`、`02/06` 中 `createUserMessage(...)` 包装及 `assertAllEntriesActive` 对 `const enum FiberState` 与 `entry.fiber?.inject` / `entry.options.group` 的真实读取、`02/05` 静默排空片段自包含类型声明、`02/04` 外部全栈插件客户端先 `await ctx.remote.$mount(remote)` 再进入 `remote.<ns>` 子作用域的自挂载协议、`02/{02,08}` 跨章 `§` 节号锚点绑定，以及 `02/01`、`02/00-index.md` 与 `plugin-repo-topologies.svg` 的字段命名对齐；同时新建根级 `AGENTS.md`、将 `01/02/03` 各自的 `00-map.md` 升级为包含「适配场景、准入与禁入边界、随 DSH 版本更迭重锤防跑偏三问」的卷级边界契约，并在 `verify.mjs` 与 `verify.test.mjs` 中新增根 `AGENTS.md`（含「拒绝四平八稳」高信噪比铁律）、三卷 `00-map.md` 存在性与边界章节、卷一零插件实现泄漏与卷三 `> **外部借鉴切面**：` 强制门禁。

验证：`node _dsh_plugin_agent_ready_development/verify.mjs`（46 Markdown、2 scripts、35 SVG）、`node _dsh_plugin_agent_ready_development/verify.test.mjs`、全库 `ts`/`js`/`json` 代码块 `tsc` + `node --check` + `JSON.parse` 实测、宿主工作区入站链接校验、全量引文/外链锚点/单行段落/禁词反查与 `git diff --check` 全部通过；新增与修改的 4 张 SVG 全部经 `rsvg-convert` 渲染 PNG 并通过看图工具完成视觉验收。

## 2026-12-06 的 `dsh-v0.2.2-rc.5` 同步对齐

固定源码核验基线从 `dsh-v0.2.1-rc.5` 推进至 `dsh-v0.2.2-rc.5`（tag commit `9c2670d3bce5275e0d1610272958121af87787bb`）：

1. **运行要求与工具/执行器拆分（`00-index.md`、`02/01`、`02/06`、`02/07`）**：更新 Node 运行要求为 `>=24.9`；在 `02/01` 样板同步依赖范围（`cordis ^4.1.0`、`cordis-plugin-{include,loader} ^1.1.0`、`schemastery ^3.19.0`、`typescript ^6.0.3`、`vitest ^4.1.11`、增补 `@deepseek-ai/dsh-tool-executor-native`），将 `context.tools.execute(...)` 与 `ScriptedLlmAdapter` 样板升级为 `ToolBatchInput`/`ToolBatchResult` 并挂载 `NativeToolExecutor`；在 `02/07` 明确 `ctx.jobs.start()` 的 `run(handle): JobHooks` 同步签名与控制器挂载要求。
2. **Skills 目录更名与指针变化（`01/01`、`01/03`、`01/08`、`02/05`、`03/01`、`03/05`）**：将 `dsh-doc` 全部更新为 `dsh-doc-writing`（含断链修复），记录 `agent-experience/SKILL.md` 由符号链接改为指向 `packages/preset/agent-preset/skills/dsh-doc/references/tool-design.md` 的薄入口，并在 `01/03` 纳入新增的 `dsh-pr-description`、`dsh-session-projection`、`dsh-cua-macos-signing`。
3. **客户端静态资源、详情预览与 `BUNDLE_PREVIEWS` 退役（`02/00-map`、`02/04`）**：删除已退役的 `BUNDLE_PREVIEWS` 断言与旧引文，切换为统一的 `meta.detail`（`docs/DETAIL.md` + `docs/preview.svg`）自包含契约并补充 `src/client/assets/*` → `lib/assets/*` 与 `require.asset(...)` 规则。
4. **SDLC、Plan Mode、PR 模板、CI 与 Desktop 发布工作流（`03/02`–`06`、`03/09`–`11`、`evidence-routing.svg`、`github-event-flow.svg`）**：更新 `dsh-plan-mode` 必选 `ctx.sessionProjections` 与 `exit_plan_mode` `{ when }` 渐进披露；更新 `.github/pull_request_template.md` 为含 `AI Usage` 的四节模板；更新 `ci.yml`（6 job → `all checks passed`）、`ci-python.yml`（`python checks passed`）与 `ci-windows.yml`（`windows checks passed`）三分架构及 `Policy` 三件套（`pr-check-*.yml`），并同步重绘两张流程图；修正 `weighted-approval.yml#L33` 行锚、`release-publish.yml` 默认 tag 校验参数与 Desktop 五条手动 GitHub Actions 打包发布工作流。

验证：`node _dsh_plugin_agent_ready_development/verify.mjs`、`node --test _dsh_plugin_agent_ready_development/verify.test.mjs`、修改 SVG `rsvg-convert` 渲染看图验收及全量外链锚点核对全部通过。

## 2026-12-15 的 `dsh-v0.3.0-rc.2` 同步对齐

固定源码核验基线从 `dsh-v0.2.2-rc.5` 推进至 `dsh-v0.3.0-rc.2`（tag commit `3c8592f5417a5cb74e52832ac656260f3a3b58ee`）：

1. **运行要求与 Node 下限（`00-index.md`、`03/04`）**：Node 运行要求更新为 `^24.22.3 || >=26.13.1`（24 线抬到 24.22.3、26 线要求 26.13.1）；`node-compat` 兼容矩阵基线同步。
2. **Session 拆包与工具注册表改名（`02/03`、`02/06`、`02/07`）**：`@deepseek-ai/dsh-session` 不再提供 `ctx.sessions`（改由 `@deepseek-ai/dsh-session-store` 提供），文中「由 `@deepseek-ai/dsh-session` 管理」改指 `-store`，示例里 `SessionStore` 改从 `-store` 导入、`SessionId` 仍从 `-session` 作类型导入；`dsh-tool-executor-native` 改名 `dsh-tool-registry-native`（root tool registry），示例与依赖范围同步。
3. **验证**：`node _dsh_plugin_agent_ready_development/verify.mjs`（46 Markdown、2 scripts、37 SVG）通过；`verify.test.mjs` 通过。

## 2026-12-19 的 `dsh-v0.3.0-rc.4` 全量深度对齐、门禁硬化与代码实测

固定源码核验基线从 `dsh-v0.3.0-rc.2` 推进至 `dsh-v0.3.0-rc.4`（tag commit `22a53e17f6b4c38096bfa655da76c46f2f9887b3`），全量复核全部 46 篇 Markdown、全部英文引文、全部 37 张 SVG 与卷二全部 TypeScript 样板代码：

1. **卷一（`01-general-repo-harness/`）**：`00-map.md` SVG 计数更正为 13 张；`02`/`06` 删去不存在的已提交图文档 `module-graph.md`/`event-producer-consumer.md` 并统一 `cordis_inspect` 单一自省工具；`03` 补入第 23 个技能 `dsh-public-content-check`；`07`/`08` 修正预算归属、`apps/` 入口、`vendor/README.md` 引文与 16 类角色后缀；`11` 替换已删拒绝样本并修正归档 Note 称谓；`12` 与 `brownfield-ratchet-migration.svg` 还原真实棘轮语义（常规检查容忍陈旧基线并提示 `--prune`，避免无关 PR 冲突）；同步修正 `runtime-queries.svg`、`content-maintenance-forms.svg`、`knowledge-owners.svg`。
2. **卷二（`02-dsh-plugin-harness/`）**：修复 `06` 回放样板与 `01` Loader 测试缺少 `PersistedSessionDataService`（`ctx.sessionData`）导致的运行时 `PENDING` 崩溃；修复 `04` `Volatile<T>` 样板缺少 `@deepseek-ai/cordis-plugin-loader` 类型导入的 `TS2345` 编译失败，重写过时的 `data-plugin-css` 协议为 `tsdown.client.ts` 延迟 `meta: () => ({ stylesheets })` + `ui-renderer` `@scope` 机制，补齐 `SyncedConfig<Config>` 与 `stripClientSuffix`；升级 `01` vendor 依赖范围（`cordis ^4.2.0`、`schemastery ^3.20.0`、`include`/`loader ^1.2.0`）；在 `07` 补齐 `ctx.sessionData`、`dsh-working-directory-context`、`ctx.userQuestions` 阻塞超时、异步 `sessionProjections.register()` 与 stopped-units、`defineTool.host`/`AgentToolRegistry` 与 `acp` `inject` 的 `'llm'`；还原 `03`/`04` 三处漂移英文引文并同步 `plugin-extension-decision-tree.svg` 与 `acceptance-roles.svg`。全卷 12 段 TypeScript 样板经严格 `tsc --noEmit` 零报错，`06` 回放栈经 `tsx/esm` 实跑通过。
3. **卷三（`03-dsh-sdlc-reference/`）**：`10-approval-gate.md` 按现行原生 GitHub `APPROVED` review（team `20755048`、`weighted-approval-machine.yml`、`weighted-approval-review-event.yml`、Product Approval 门禁、8 位 2 分评审人、`@turtle2099` 0.2 信用）整篇重写并同步 `00-index`/`06`/`12` 与 `agent-contract-evidence.svg`；`03` 与 `plan-vs-enforcement.svg` 移除已删 `{ when }` 改为 `AgentToolRegistry` + `plan:policy`/`plan:status` 双节；`04` 与 `evidence-routing.svg` 更新 `ci.yml` 10 blocking job、`ci-windows.yml` `windows-coverage` 转 blocking、Node `24.22.3 / 26` 与 `plugin-compat.yml`；`07` 还原 `AGENTS.md` 默认 `rerere` rebase 口径；`01` 修正第 5 个硬编码归档排除文件为 `scripts/baseline-inventory.ts`；`05` 补 `docs/core-guidelines/` 层；`08` 与 `web-seam-history.svg` 修正已归档 Web seam Note 称谓；`09` 补全 4 项 PR `Changes`；`11` 更新 `release-publish.yml` 拆分输入、`python-release.yml` `dsh-v*` tag 与 `linux-package.yml`；`12` 补 `ci-python.yml` 链接；`00-map.md` SVG 计数更正为 11 张。
4. **门禁硬化与验证**：`verify.mjs` 新增同仓外链路径/锚点校验、§5 触发路径核验、§7 `verifiedAt` 与头复核日期一致性校验、`00-map.md` SVG 计数校验、版本叙事防回流与 SVG 退役词拦截；`verify.test.mjs` 补齐对应负例回归。`node _dsh_plugin_agent_ready_development/verify.mjs`（同仓 + 脱仓）、`node --test _dsh_plugin_agent_ready_development/verify.test.mjs`、全部 10 张改动 SVG 的 `rsvg-convert` 渲染看图验收与 `git diff --check` 全绿。

## 2026-12-20 的全量 SVG 白底视觉规范统一

在不改动产品源码与已核验 `dsh-v0.3.0-rc.4` 事实的前提下，将本语料全部 **37 张 SVG** 统一收口到直角纯白 `#ffffff` 画布标准：`verify.mjs` 新增 `checkSvgVisualStandard()` 强制纯白直角背景、`font-size >= 10`、CJK 字体栈与禁用 `<foreignObject>`/`<script>`；17 张非白底/圆角图转为纯白直角底，`feedback-layers.svg` 与 `participation-ladder.svg` 中 `< 10px` 字号调升至 `10px` 并微调胶囊高度。全量 37/37 张 PNG 四角与边缘像素均校验为 `RGBA(255,255,255,255)`，`verify.mjs`、`verify.test.mjs`（35/35）与 `git diff --check` 全绿。
