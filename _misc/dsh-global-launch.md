# 启动全局 DSH Web：照抄即可

**用途**：在这个仓库里干活时，要起“平时用的那个 DSH”（全局安装版），而不是仓库源码版。给 Agent 看，也给未来的自己看。

**状态**：启动方法与事实均已核验，核验点见 [`00-index.md`](./00-index.md) 的说明。多客户端稳定性章节（第九节）记录 2026-12-17 假死事故的处置；线程池参数已验证——64 只推迟不根治，复发数据见第九节末尾链接。

---

## 一、只有一条命令（带两个环境变量）

```sh
cd ~ && UV_THREADPOOL_SIZE=64 NODE_OPTIONS="--max-old-space-size=6144" dsh web
```

或者等价地：

```sh
dsh --profile web
```

`web` 是 `--profile web` 的简写。在**任意目录**都能跑，不必在仓库里。

`UV_THREADPOOL_SIZE=64` 不是可省的装饰：libuv 线程池默认只有 **4** 个工作线程，而会话读取（zstd 解压 + fs）全部挤在这条队列里。客户端一多（今天实测最多 54 条连接），队列淤到数千个未完成请求（现场实测 `process._getActiveRequests()` = **7689**），堆被等待队列撑满，服务假死——HTTP 超时、日志静默、CPU 反而很低。调大后积压并行消化，内存回落、循环保持响应。代价是并发解压的内存峰值更高，本机 32GB 内存用 64 没问题；详见第九节。

`NODE_OPTIONS=--max-old-space-size=6144` 同样不是可省的装饰：它把 V8 堆上限从默认 ~4.1GB 提到 6GB。12-23/24 通宵战役期间，实例因洪水积压的每笔回执都持有内存，堆一路涨到上限、GC 无效，以 **V8 OOM 崩溃**告终（5h32m 寿命终结，全过程见 [`dsh-housekeeping/incidents/2026-12-21-flood-wedge-recurrence.md`](./dsh-housekeeping/incidents/2026-12-21-flood-wedge-recurrence.md) 的双补丁长跑终局）。清单 TTL 缓存落地（12-25）后堆均衡降至 1.2-2.5GB，6GB 给最坏观测峰值（3.9GB）留 50%+ 余量；32GB 机器扛得住，本机实测已生效。

启动后日志末尾会打印一行，**这一行就是你要的 URL**：

```
dsh web: http://127.0.0.1:3080/?token=<每次都不一样>
```

浏览器会自动打开。不想自动开就加 `--no-open`。

---

## 二、最容易犯的错：起成了仓库源码版

下面这几条**都不是**全局版，是这个仓库的开发环：

| 命令 | 实际是什么 | 用不用 |
|---|---|---|
| `pnpm run dev:web` | 仓库开发环：先 build，再起三个 watcher，最后 `dsh web` | **别用**，除非在改前端源码 |
| `pnpm run start:web` | `node --import tsx/esm apps/cli/src/bin.ts web`，直接跑仓库源码 | **别用** |
| `pnpm dsh --profile web` | 同上是源码路径 | **别用** |
| `cd ~ && dsh web` | 全局 npm 安装版，读 `~/.dsh/` | ✅ **就用这个** |

**怎么一眼分辨**（`lsof -nP -iTCP:3080 -sTCP:LISTEN` 拿到 PID 后）：

```sh
ps -o command= -p <PID>
```

- 全局版：`.../bin/dsh web`（nvm 全局 bin 垫片；解析后才是 `lib/node_modules/@deepseek-ai/dsh/lib/bin.js`）
- 源码版：`... --import tsx/esm apps/cli/src/bin.ts web` ← 看到 `tsx/esm` 就说明起错了

源码版和全局版读的是**不同的 profile 组成**：全局版走 `~/.dsh/profiles/web/`（你的 8 个 provider、7 个第三方插件），源码版走仓库里的 bundle。所以起错了会"插件没了、模型少了"，但页面照样能打开——这是它最坑的地方。

---

## 三、token 每次都变，别抄旧的

URL 里那串 `?token=...` 是**进程级 launch token**，每个进程随机生成一次，重启就换。它不是你配置里的任何东西，也没有办法固定。

因此：

- 每次启动都从日志里捞当次的那一行
- **不要**把上一次的 URL 存起来复用，会 401
- 已登录的浏览器有 cookie，刷新页面时一般不用重新带 token

从后台任务里捞 URL：

```sh
grep -o "dsh web: http://[^ ]*" <日志文件> | tail -1
```

2026-12-22 起的重启会把新 URL 同步写入 `~/.dsh/LATEST-URL.txt`，可直接 `cat` 取用。例外：由 agent 后台任务直接起 node 垫片时（不经启动包装器）不写 `web.log` 也不写 `LATEST-URL`，URL 只在该次启动日志里 grep `dsh web:` 行。

---

## 四、默认值

| 项 | 默认 | 怎么改 |
|---|---|---|
| host | `127.0.0.1`（仅本机） | `--host <具体IP>` |
| port | `3080` | `--port <n>`，`--port 0` 让系统随便给 |
| 浏览器 | 自动打开 | `--no-open` |

**通配地址会被拒绝**：`--host 0.0.0.0` 直接报错，这是设计如此（绑定全部网卡等于把 RCE 暴露到网络）。要给局域网用，就绑**某一具体网卡 IP**，例如 `--host 192.168.1.10`。

**Node 版本前提**：`dsh 0.3.x`（如 `0.3.0-rc.2`）要求 `Node ^24.22.3 || >=26.13.1`（0.2.2 线为 `>=24.9.0`）。启动前确认 `node -v` 满足 `v24.22.3+` 或 `v26.13.1+`（nvm 多版本环境下，切换到 v24+ 前缀后需确认全局 `@deepseek-ai/dsh` 安装在该前缀下）。2026-12-22 起 pi-node 已重指 v24.23.0、仓库新增 `.nvmrc`，陷阱已根治；若 `pi update` 后 `node -v` 回落到 v22，按 [`dsh-housekeeping/incidents/2026-12-18-web-native-crash-node22.md`](./dsh-housekeeping/incidents/2026-12-18-web-native-crash-node22.md) 的根治节重打符号链接。

---

## 五、provider 的 key 在哪（踩过的坑）

**key 不在环境变量里，在 `~/.dsh/.credentials.yaml`。**

这个文件里 `refs:` 下列出的名字，就是 `cordis.patch.yml` 里 `apiKeyEnv:` 引用的东西：

```sh
grep -A 20 "^refs:" ~/.dsh/.credentials.yaml   # 看有哪些名字
```

有 **4 个**同时也在 shell 环境变量里（`OPENROUTER_API_KEY`、`KIMI_CN_API_KEY`、`TEAMOROUTER_API_KEY`、`ZAI_API_KEY`），其余**只**在 credentials store。所以：

> `echo $CODEX_API_KEY_MICU` 输出空，**不代表这个 key 不存在**。

用 `/v1/models` 端点测 key 也要注意：如果从环境变量取，没导出的那些会是空字符串，必然 `401 Invalid token`——那是测试方法的问题，不是配置的问题。要验真实链路，**在 Web 界面里实际发一句话**，或者走 DSH 自己的 provider 栈。

---

## 六、停掉与重启

```sh
lsof -nP -iTCP:3080 -sTCP:LISTEN     # 找到占端口的 PID
kill <PID>
cd ~ && UV_THREADPOOL_SIZE=64 dsh web   # 重启必须带环境变量，见第一节和第九节
```

端口被占着时新进程起不来，先停再起。**重启命令丢了 `UV_THREADPOOL_SIZE=64` 就会回到默认 4 线程**，这是多客户端假死的直接放大器。源码版和全局版**不要同时跑**（抢 3080，且源码版的 watcher 会反复重写 `lib/` 并把浏览器搞乱）。验证当前进程带着这个变量：

```sh
ps -p <PID> -wwE | tr ' ' '\n' | grep -x 'UV_THREADPOOL_SIZE=64'
```

---

## 七、启动失败时按这个顺序看

| 现象 | 先查 |
|---|---|
| 端口起不来 | 3080 被占（上一条命令） |
| `startup failed` / `disabling profile plugin` | 插件问题，去看 [`dsh-global-upgrade/01-runbook.md`](./dsh-global-upgrade/01-runbook.md) 的回滚，别乱改插件 |
| 页面能开、发消息才报错 | provider 凭据或上游网络，见第五节 |
| 插件/模型比平时少 | 起成源码版了，见第二节 |
| 401 打不开页面 | token 抄旧了，见第三节 |
| 客户端一直转圈、HTTP 超时、日志静默 | 多客户端假死，见第九节 |

---

## 八、和升级包的关系

本页只管**启动**。要**升级**全局安装（换版本、换插件版本、回滚）看 [`dsh-global-upgrade/00-index.md`](./dsh-global-upgrade/00-index.md)，那份执行包里有个带守卫的 `dsh-upgrade.sh`。

两条铁律在那份里，这里只重复一遍**跟启动相关的**：升级命令**不能从这个 Web 会话里跑**——停 `dsh web` 会终止会话。要升级就在独立终端里操作。

---

## 九、多客户端假死：识别、取证与处置（2026-12-17 事故）

**现象两阶段**。早期是洪水：CPU 100–250%、内存单调爬到 2.5–4GB、HTTP 变慢；后期是堵死：CPU 回落到个位数、内存高位持平、HTTP 全部超时、`web.log` 完全静默。两个阶段都叫假死，后者更迷惑——低 CPU 不代表没病。

**根因链**（现场取证，不是猜测）：会话存储树大（63 个项目组 / 2816 个会话目录 / 3.3GB）× `findLog` 每次调用都全树遍历（无索引）× 30–55 条客户端连接持续轮询 × libuv 线程池只有 4 个工作线程 → fs/zstd 读请求淤塞 7689 个 → 堆被等待队列撑到 97% → 假死。VPN 是另一个独立小因素：开启后 `api.deepseek.com` 的模型目录请求贴着 5s 超时线，目录有旧值保底（不致假死），但会拖慢“模型拿起来”的体感。

**处置清单（按顺序）**：

1. 带 `UV_THREADPOOL_SIZE=64` 重启（第一节命令）。重启后 2 分钟内 CPU 应回落到个位数；若 5 分钟后仍 >100%，再查。
2. 会话树瘦身：`~/.dsh/sessions/` 超过 ~50 个项目组或 ~2000 个会话目录时，把陈旧组/会话 `mv` 进 `~/.dsh/sessions-archive/`（不删数据；组级 MANIFEST 与会话级 MANIFEST-stale-sessions.txt 都在归档目录里，`mv` 回原位即恢复）。30 天内有过写入的一律不动。2026-12-22 已执行一轮：28 → 20 组（8 个外部工具组归档，MANIFEST 在册）；且实测“30 天”判据已失效——连 zzz/tmp 组都因近期有写入而标 RECENT，判定以“活跃开发项目（`ai_dsh_*`、`ai_dev_*`）保留、外部工具组归档”为准。
3. 临时插件处置（都带 TEMP 注释在 `~/.dsh/profiles/web/cordis.patch.yml`，可随时还原）：`auto-continue` 曾禁用、**12-25 重新启用**（原禁用理由是重启后对全部中断会话群发 Continue 放大负载；缓解栈就位后 fs 足迹已 ÷30，重启群发放大被压制，实测重启后积压 11 无冲高）；`skill-filesystem` 的 `watch: false`（chokidar 重扫嫌疑；代价是技能变更需重启生效）；dimagent 插件本地补丁 `requestImageBudgetCount: 20`（上游未修，插件升级会覆盖，需重打）。
4. 合并浏览器/标签减轮询：用户实测边界（老版本）单浏览器 2 个项目正常，超过 2 个开始出问题；新版本边界未验证，根治项落地前按此保守取值。
5. **大战役降权指导（12-24 新增，load 77 → 7 实证）**：今后的测试/构建/大规模脚本启动，一律套一层 `taskpolicy -c background <命令>`（macOS 原生，CPU+磁盘 I/O 双降权，web 与前台永不被拖死）。战役已在跑时的事后补救：`pgrep -f <战役特征> | xargs renice -n 19 -p`（仅降 CPU 优先级，I/O 不变；子进程会继承 nice）。案例与机制详见 [`dsh-housekeeping/incidents/2026-12-24-listing-traversal-self-flood.md`](./dsh-housekeeping/incidents/2026-12-24-listing-traversal-self-flood.md)。

**现场取证三件**（重启前做，重启就没了）：

```sh
# 1. 原生采样：主线程卡在 kevent=队列堵死型；在 stat/readdir 回调里=洪水型
sample <PID> 3 -file /tmp/sample.txt && grep -A 12 "DispatchQueue_1" /tmp/sample.txt | head -20

# 2. 线程池积压（决定性指标）：经 inspector 9230 的 Runtime.evaluate 问进程
#    process._getActiveRequests().length —— 正常个位数；假死时数千（当时 7689）
curl -s http://127.0.0.1:9230/json   # 拿 webSocketDebuggerUrl，再用任意 WS 客户端发 Runtime.evaluate

# 3. 事件循环是否活着：web.log 的周期性行（如 model listing）停止写入的时间点 = 淤塞起点
```

**根治项**：`findLog` 结果缓存/索引化——**已落地**（12-22 `7303cb6406c`：并发 walk 合并 + 300ms absent 记忆，发版升级全局包后生效）；会话头读取有界化+并发上限（未落地）；web 访问 token 持久化跨重启（未落地，根治“每次重启全部浏览器 Failed to fetch”）。

缓解后的复发验证（2026-12-21/22 两连楔：复发周期 22.5h → 6.7h，积压峰值 78,299）见 [`dsh-housekeeping/incidents/2026-12-21-flood-wedge-recurrence.md`](./dsh-housekeeping/incidents/2026-12-21-flood-wedge-recurrence.md)——64 线程与 Node 24 只推迟复发，不改变其必然性。
