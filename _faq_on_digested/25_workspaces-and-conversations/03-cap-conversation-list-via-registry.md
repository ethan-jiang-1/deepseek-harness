# 03 · 压制实战：把每个工作区的对话列表压回「最近 N 条」，并修复「列表里有、点开找不到」的幽灵行

[02](./02-diagnosing-and-cleaning-up-sessions.md) 讲清了未分组会话的排查与单条归档；本篇处理再进一步的两件事：当某些工作区的可见对话涨到一百多条时，如何**批量**把列表压回「最近 N 条」；以及一次真实事故——外部清理脚本只搬文件、不改注册表，制造出一批「列表里有、点开找不到」的**幽灵行**——的完整诊断与修复记录。机制前提（名册、归档集合、前端差集）不在此重述，见 [01](./01-workspace-entity-and-sidebar-grouping.md) 与 [02](./02-diagnosing-and-cleaning-up-sessions.md)。

## 一、先记住三条结论

1. **列表唯一来源是注册表**：可见对话 = `$DSH_HOME/storages/workspace.json` 名册 `sessionIds` − 全局 [`archivedSessionIds`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/workspace/workspace/src/spec.ts)。**把会话目录在磁盘上搬走，列表一条都不会少**；反过来，归档登记也不会动任何文件。
2. **归档 = 登记一条 id，不是删除**：进入 `archivedSessionIds` 的会话只是退出默认列表，目录、日志、投影缓存原样保留，随时「取消归档」恢复——前提是目录仍在 `sessions/` 下。归档会话及其子代理谱系被 [ArchivedSessionGate](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/api/session-controller/src/archived-session-gate.ts) 拦住不发模型步，归档集合的变化经 [`workspace/follow`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/api/workspace-controller/src/feed.ts) 实时推给所有客户端窗口。
3. **幽灵行 = 名册里有、但 `sessions/` 下目录已被外部搬走的会话**：行还在（归档集合里没有它），存储没了，点开即「找不到对话」。修复顺序永远是**先移回文件、后改注册表**；压制列表的正确路径是**登记归档**，而不是搬文件。

## 二、事故还原（本机实测，T = 2026-12-13）

一台日常跑 Web 宿主与晚间自动化的开发机上，`~/.dsh` 曾被两轮外部「清理」处理过：2026-10-30 把 133 个目录搬进 `sessions-archived-60d/`；2026-12-11 22:04 又按「`updatedAt` 早于 30 天前（cutoff 2026-11-11T14:04），排除运行中、锁定中与近亲仍活跃的会话」把 5160 个目录整体 `mv` 进 `sessions-archived-before-2026-11-11/`，生成了 `MANIFEST.json`（记录规则与全部 id），也备份了 `workspace.json`。两轮搬移都**没有写注册表**——对比备份与当前文件，归档集合只多了 1 条（用户当天手动归档的测试会话），名册槽位一条未动。对账结果：

| 对账项 | 实测读数 | 说明 |
|---|---|---|
| 名册槽位 | 1430 | 23 个工作区 `sessionIds` 并集；归档保留槽位（取消归档要恢复原位） |
| 已登记归档（修复前） | 806 | 其中约 49 条属于已删除工作区，不影响可见数 |
| 修复前可见 | 673 | 名册 − 归档，即侧栏实际显示的条数——「清理后数量还是很多」的直接原因 |
| 被搬走的目录 | 133 + 5160 | 分别位于上述两个归档区，全部有 MANIFEST 或目录可查 |
| 幽灵行 | 85 | 可见且目录已被搬走：deepseek-harness 22、ai_dsh_company 17、ai_org_general 10、ai_dev_sdlc_aidc 9，其余 27 条分散在 10 个工作区 |
| 修复后可见 | 588 | 移回 812 个目录（85 个幽灵 + 727 个已归档但被搬走的）后补登 85 条归档 |
| 压制后可见 | 212 | 按「最近 30 条 + 同日宽限」逐工作区归档 378 条；四个重度工作区各剩 31–32 条 |

诊断方法是对三个集合做交集差集：**名册 ∩（无 `sessions/` 目录）= 幽灵候选**，再对候选逐一查 MANIFEST 与归档区目录确认下落。实测 85 条幽灵全部能对上 MANIFEST，727 条已归档被搬目录也全部可寻——**零丢失**。这印证了 02 的判断：外部搬目录不触发任何注册表失效，「看不到错误」不等于「没有损坏」。

## 三、幽灵行修复：先文件、后注册表

顺序不能反。先把目录移回 `sessions/--<normalized-cwd>--/<id>/`（会话日志与 `_projcache` 投影一并移回），确认名册内所有 id 都有目录后，再在停机窗口把幽灵 id 追加进 `archivedSessionIds`（它们本来就是被清理规则搬走的，登记归档只是让注册表承认既成事实）。若反过来先登记归档，行会从列表消失、看似「修好了」，但一旦用户取消归档就立刻复原成幽灵。

宿主重启会打断进行中的回合；实测（T = 2026-12-13，两次停机）auto-continue 均在启动扫描后发现 `turn/end:interrupted` 的会话，自动发送续行提示并恢复自动化批次，无需人工干预。重启后应检查宿主日志中的 auto-continue 恢复记录，确认被打断的回合已续上。

## 四、压制 playbook：每工作区保留最近 N 条

保留规则：按会话日志 `mtime` 降序取前 N 条；**同日宽限**——第 N 条所在日历日内的全部保留，所以结果略超 N 是设计内行为；`pinnedSessionIds` 强制保留（置顶与归档互斥，宿主 API 会拒绝归档置顶会话）。写入前做三项前置检查，因为停机窗口直改注册表绕过了 UI 归档的逐条活动问询（`workspace/session-activity` 准入），必须自查等价物：`$DSH_HOME/storages/schedule.json` 无 pending 任务（有则先处理或等触发完）、置顶清单为空或已强制保留、正在写入日志的会话（`find sessions -name 'session.v4.jsonl.zstd' -newermt '-5 minutes'`）都落在保留集内。

完整操作顺序（宿主运行期间只能跑第 1 步）：

1. **干算**（只读）：跑下面的 `cap_plan`，核对每个工作区的前后条数与归档量，确认结果符合预期。
2. **停宿主**：`kill -TERM <宿主 PID>` 后等端口关闭（默认 3080）。02 的红线是「不要在宿主**运行期间**手改 `workspace.json`」——本步与该红线不冲突：写入只发生在停机窗口内。
3. **备份**：复制一份带日期后缀的 `workspace.json`（如 `workspace.json.bak-before-cap30-2026-12-13`）。
4. **写入**：跑 `cap_apply`，把干算输出的待归档 id 并入 `archivedSessionIds`（保持数组其余字段不变，原子替换）。
5. **起宿主**并**验证**：重算可见数与幽灵数；确认 auto-continue 恢复记录。

脚手架模板（核心逻辑，本机已固化为 `~/.dsh/bin/dsh-cap-conversations`，支持 `plan` / `apply` / `check` 三个子命令）：

```python
# cap_plan.py — 只读干算，宿主运行时可跑
import json, os, time
CAP = 30
home = os.path.expanduser('~/.dsh')
s = json.load(open(f'{home}/storages/workspace.json'))
arch = set(s['global']['archivedSessionIds'])
pinned = set(s['global'].get('pinnedSessionIds', []))
slug = lambda p: '--' + p.strip('/').replace('/', '-') + '--'
def mt(base, i):
    f = f'{base}/{i}/session.v4.jsonl.zstd'
    return os.path.getmtime(f) if os.path.exists(f) else os.path.getmtime(f'{base}/{i}')
for wid, rec in s['tables']['workspaces'].items():
    base = f'{home}/sessions/{slug(rec["path"])}'
    vis = [i for i in rec.get('sessionIds', []) if i not in arch]
    vis.sort(key=lambda i: mt(base, i), reverse=True)
    if len(vis) <= CAP: continue
    grace = time.strftime('%Y-%m-%d', time.localtime(mt(base, vis[CAP-1])))
    keep = set(vis[:CAP]) | pinned | {i for i in vis[CAP:]
        if time.strftime('%Y-%m-%d', time.localtime(mt(base, i))) == grace}
    print(rec['title'], len(vis), '->', len(keep), '(archive', len(vis) - len(keep), ')')
```

```python
# cap_apply.py — 停机窗口内执行；ids 为干算输出的待归档 id 并集
import json, os, time, shutil
p = os.path.expanduser('~/.dsh/storages/workspace.json')
ids = [...]  # 见 cap_plan 输出
s = json.load(open(p))
shutil.copy2(p, f'{p}.bak-before-cap-{time.strftime("%Y-%m-%d")}')
merged, seen = list(s['global']['archivedSessionIds']), set(s['global']['archivedSessionIds'])
for i in ids:
    if i not in seen: merged.append(i); seen.add(i)
s['global']['archivedSessionIds'] = merged
json.dump(s, open(p + '.tmp', 'w'), ensure_ascii=False)
os.replace(p + '.tmp', p)  # 原子替换，避免半写状态
```

## 五、诚实边界

- **停机窗口是硬前提**：`workspace.json` 无跨进程文件锁（02 已述），宿主内存态会在下一次注册表变更时整文件写回，运行期间直改必被覆盖或竞态覆盖。多个宿主进程共用同一 `$DSH_HOME` 时，停一个不够，要全停。
- **绕过准入的自查不能省**：UI 归档会先经 `workspace/session-activity` 问询并按需停止活动任务；直改注册表跳过了这层。前置三查（调度、置顶、活动回合）就是这个准入的手工等价物，跳过任一项都可能让后续定时投递撞上归档门（`schedule/target-archived` 拒绝、网关拒发模型步）。
- **压制是快照，不是常驻机制**：自动化每天仍会新建会话，条数会重新增长；重复执行同一 playbook 即可（工具已固化时一条命令）。若要产品化成「工作区列表上限」配置，应走宿主 `archiveSession` 语义实现，而不是反复手改。
- **归档不删数据**：全部读数基于「目录仍在磁盘或归档区可寻」的前提；若归档区本身被清理，取消归档就只剩名册残行。清理归档区前，先用第二节的三集合对账确认再无名册引用。
