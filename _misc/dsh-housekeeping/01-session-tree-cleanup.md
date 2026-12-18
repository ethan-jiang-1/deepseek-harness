# 01 · 会话树清扫手册

照做即可。执行前提：全局 DSH Web 可以在跑（清扫不要求重启）；Node 用 nvm 24 前缀（与启动一致）。

## 判定规则

- **"最近写过"用目录内文件的最大 mtime 判定，不是目录自身的 mtime**。纯内容写入不改目录 mtime，只有目录条目增删才会；用目录 mtime 会把活跃会话误判成陈旧。
- **保留集 = 每 workspace 的最新 1 个 + 21 天内有过写入的全部**；workspace 里哪怕只剩一个很老的会话，它也是"最新 1 个"，保留。
- **树里存在两种目录命名形态**：`session-<uuid>/` 与裸 `<uuid>/`（早期世代），同一组内两者并存。**glob 只写 `session-*/` 会整族漏掉裸 UUID 形态**——2026-12-18 第一轮清扫因此只删了 615 个（预期 1,522），裸 UUID 的 907 个全部漏网，第二轮按全部形态重跑才收口。任何遍历都必须对 `*/` 全部目录生效。

## 命令块

```sh
# 0. 清点（删之前先看边界）
find ~/.dsh/sessions -mindepth 2 -maxdepth 2 -type d | wc -l
du -sh ~/.dsh/sessions

# 1. 保留集预演：每 workspace 找 mtime 最新者；21 天线以内全保留
cutoff=$(( $(date +%s) - 21*86400 ))
for g in ~/.dsh/sessions/*/; do
  best=""; best_ts=0
  for d in "$g"*/; do                      # 注意是 */，不是 session-*/
    [ -d "$d" ] || continue
    ts=$(find "$d" -type f -exec stat -f %m {} + 2>/dev/null | sort -n | tail -1)
    [ -z "$ts" ] && ts=0
    [ "$ts" -gt "$best_ts" ] && { best_ts=$ts; best="$d"; }
  done
  echo "KEEP  $best"
done

# 2. 执行删除：非"组最新"且早于 21 天线的全部删除
for g in ~/.dsh/sessions/*/; do
  best=""; best_ts=0
  for d in "$g"*/; do
    [ -d "$d" ] || continue
    ts=$(find "$d" -type f -exec stat -f %m {} + 2>/dev/null | sort -n | tail -1)
    [ -z "$ts" ] && ts=0
    [ "$ts" -gt "$best_ts" ] && { best_ts=$ts; best="$d"; }
  done
  for d in "$g"*/; do
    [ -d "$d" ] || continue
    [ "$d" = "$best" ] && continue
    ts=$(find "$d" -type f -exec stat -f %m {} + 2>/dev/null | sort -n | tail -1)
    [ -z "$ts" ] && ts=0
    [ "$ts" -lt "$cutoff" ] && rm -rf "$d"
  done
done

# 3. 验收
find ~/.dsh/sessions -mindepth 2 -maxdepth 2 -type d | wc -l   # 数量符合预期
du -sh ~/.dsh/sessions
lsof -nP -iTCP:3080 -sTCP:LISTEN                               # 服务仍在
```

删除路线是**直接删除、无回滚**。想留后悔药就改走归档路线：把目录 `mv` 进 `~/.dsh/sessions-archive/<组名>/`，并在归档根部登记——`MANIFEST.txt` 记组级（一行 `组名<TAB>N files`，首行写 `# archived <时间>, restore: mv ...`），`MANIFEST-stale-sessions.txt` 记会话级（`组名/session-uuid` 一行一条，块首 `# <时间> archived N stale session dirs (cutoff <日期>); restore: mv back`）。恢复就是按清单 `mv` 回原位。

## 不碰清单

- 21 天内有写入的会话（判定命令天然保护）。
- `~/.dsh/attachments/`：附件被保留会话引用，其内部按 `v1/{file-objects,files,objects,request-images,tmp}` 组织、与会话 id 无直接同名映射；未建引用映射前整族不清理。
- `~/.dsh/profiles/`、`~/.dsh/.credentials.yaml`、在跑的服务进程。

## 症状与力度的对应关系

- 加载转圈、会话列表出得慢：第一杠杆是**目录数**（findLog 每次调用做全树遍历，成本按目录数计），第二杠杆是**连接数**（关掉不再用的浏览器标签页）。
- 搜索特别慢：同上，未见独立索引文件（`~/.dsh` 下无 `.db`/`.sqlite`），搜索走的是对树本身的扫描。
- 客户端群发假死、日志静默：这是假死事故形态，先按 [`../dsh-global-launch.md`](../dsh-global-launch.md) 第九节处置（带 `UV_THREADPOOL_SIZE=64` 重启），再做本页清扫。
