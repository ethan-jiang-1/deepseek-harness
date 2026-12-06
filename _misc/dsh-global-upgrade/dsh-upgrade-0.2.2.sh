#!/usr/bin/env bash
# DSH 全局安装升级脚本（0.2.2 系列专用：0.2.1 → 0.2.2-rc.5 / 0.2.2+）
#
#   ./dsh-upgrade-0.2.2.sh                 升到 0.2.2+ 最新版（按 DIST_TAG 解析）
#   ./dsh-upgrade-0.2.2.sh --dry-run       只读预检（含 Node 24、patch 废弃项、插件兼容），不改任何东西
#   ./dsh-upgrade-0.2.2.sh --rollback      回滚到最近一次升级前的状态
#
# 只改 ~/.dsh 与全局 npm 安装。不使用本仓库作为安装来源。
# 历史 0.2.1 线升级请使用同目录下的 ./dsh-upgrade-0.2.1.sh。

# ============================================================ CONFIG
DIST_TAG="newest"
TARGET_VERSION=""
PROFILE_NAME="web"
MARKET_TARGET=""
PROVIDERS="micu openrouter zai moonshotai-cn teamorouter opencode-go yovole dimagent-oauth"
ASSUME_YES=0
BACKUP_SESSIONS=0
# ============================================================
set -euo pipefail
umask 022

need_value() {
	local opt="$1" val="${2:-}"
	if [ -z "$val" ]; then
		echo "$opt 需要一个取值" >&2
		exit 2
	fi
	case "$val" in
	-*)
		echo "${opt} 缺少取值（后面跟的是 ${val}）" >&2
		exit 2
		;;
	esac
	printf '%s' "$val"
}

usage() {
	cat <<'EOF'
DSH 全局安装升级（0.2.2 系列专用）

  直接跑：./dsh-upgrade-0.2.2.sh
      升到文件头 DIST_TAG（默认 newest，取 next 与 latest 中 SemVer 较大者）指向的 0.2.2+ 版本。

  ./dsh-upgrade-0.2.2.sh --dry-run                 只读预检（不改任何文件）
  ./dsh-upgrade-0.2.2.sh --rollback [备份目录]      回滚（默认最近一次 pre-upgrade-* 备份）
  ./dsh-upgrade-0.2.2.sh --resume [备份目录]        本体已是目标版本，只补插件阶段
  ./dsh-upgrade-0.2.2.sh --backup-sessions         备份前顺带归档 ~/.dsh/sessions（跨 0.2.1→0.2.2 强烈推荐）
  ./dsh-upgrade-0.2.2.sh --yes                     不交互确认；预检全过才继续

  临时覆盖文件头的 CONFIG（不改文件）：
    --to 0.2.2-rc.5            指定版本（需 >= 0.2.2-alpha.1；0.2.1 线请用 dsh-upgrade-0.2.1.sh）
    --dist-tag latest          指定 dist-tag
    --profile web              指定 profile（默认 web）
    --market 1.73.7            顺带升级 dshmarket
    --providers "a b c"        覆盖 provider 核对清单
EOF
}

MODE="upgrade"
GIVEN_DIR=""
SMOKE_PID=""

while [ "$#" -gt 0 ]; do
	case "$1" in
	--dry-run) MODE="dry-run" ;;
	--yes | -y) ASSUME_YES=1 ;;
	--backup-sessions) BACKUP_SESSIONS=1 ;;
	--to)
		TARGET_VERSION="$(need_value --to "${2:-}")"
		shift
		;;
	--dist-tag)
		DIST_TAG="$(need_value --dist-tag "${2:-}")"
		shift
		;;
	--profile)
		PROFILE_NAME="$(need_value --profile "${2:-}")"
		shift
		;;
	--market)
		MARKET_TARGET="$(need_value --market "${2:-}")"
		shift
		;;
	--providers)
		PROVIDERS="$(need_value --providers "${2:-}")"
		shift
		;;
	--resume)
		MODE="resume"
		if [ -n "${2:-}" ] && [ "${2#-}" = "$2" ]; then
			GIVEN_DIR="$2"
			shift
		fi
		;;
	--rollback)
		MODE="rollback"
		if [ -n "${2:-}" ] && [ "${2#-}" = "$2" ]; then
			GIVEN_DIR="$2"
			shift
		fi
		;;
	-h | --help)
		usage
		exit 0
		;;
	*)
		echo "未知参数：$1（用 --help 看用法）" >&2
		exit 2
		;;
	esac
	shift
done

PROFILE_DIR="$HOME/.dsh/profiles/$PROFILE_NAME"
PATCH="$PROFILE_DIR/cordis.patch.yml"
PKG="$PROFILE_DIR/package.json"
LOCK="$PROFILE_DIR/pnpm-lock.yaml"
WORKSPACE="$PROFILE_DIR/pnpm-workspace.yaml"
BACKUP_ROOT="$HOME/.dsh/backups"

FORBIDDEN_LOG='startup failed|disabling profile plugin|incompatible with dsh|Plugins waiting for services|pending \(waiting for service|TEAM_INVALID_CONFIG|is no longer supported'
RETIRED_BUNDLES='@deepseek-ai/dsh-experimental-agent-team-profile @deepseek-ai/dsh-experimental-schedule-bundle'

STAMP="$(date +%Y%m%d-%H%M%S)"
RUN_DIR="$BACKUP_ROOT/dsh-upgrade-022-run-$STAMP"
SUMMARY="$RUN_DIR/summary.txt"
BACKUP_DIR=""
NPM_CACHE_DIR=""
CURRENT_VERSION=""
PREV_VERSION=""
PLUGINS_BEFORE=""
BUNDLES_BEFORE=""
HOST_ALREADY=0

step() { printf '\n\033[1m== %s\033[0m\n' "$*"; }
say() { printf '   %s\n' "$*"; }
warn() { printf '\033[33m   ! %s\033[0m\n' "$*"; }
ok() { printf '\033[32m   + %s\033[0m\n' "$*"; }
note() {
	[ -d "$RUN_DIR" ] && printf '   %s\n' "$*" >>"$SUMMARY" 2>/dev/null
	return 0
}

RUN_DIR_READY=0
ensure_run() {
	[ "$RUN_DIR_READY" = "1" ] && return 0
	mkdir -p "$RUN_DIR"
	: >"$SUMMARY" 2>/dev/null || true
	RUN_DIR_READY=1
}

fail() {
	ensure_run
	printf '\n\033[31m== 停止：%s\033[0m\n' "$1" >&2
	[ -n "${2:-}" ] && printf '   %s\n' "$2" >&2
	note "FAILED: $1"
	printf '\n   运行记录：%s\n' "$RUN_DIR" >&2
	if [ -n "$BACKUP_DIR" ]; then
		printf '   回滚：%s --rollback %s\n' "$0" "$BACKUP_DIR" >&2
	fi
	exit 1
}

confirm() {
	[ "$ASSUME_YES" = "1" ] && return 0
	if [ ! -t 0 ]; then
		printf '\n\033[31m   需要确认「%s」，但标准输入不是终端。\033[0m\n' "$1" >&2
		printf '   在终端里重跑，或显式加 --yes。\n' >&2
		exit 3
	fi
	printf '\n\033[36m   %s [y/N] \033[0m' "$1"
	local answer=""
	read -r answer || answer=""
	case "$answer" in y | Y | yes | YES) return 0 ;; *)
		echo "   已取消（未做任何改动）"
		exit 0
		;;
	esac
}

sha_of() { shasum -a 256 "$1" | cut -d' ' -f1; }
bytes_of() { wc -c <"$1" | tr -d ' '; }
dsh_version() { dsh --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+(-[A-Za-z0-9.]+)?' | head -1 || true; }
plugin_version() {
	node -p "require('$PROFILE_DIR/node_modules/$1/package.json').version" 2>/dev/null || echo "missing"
}

profile_plugins() {
	node -e 'const p=require(process.argv[1]);console.log(Object.keys(p.dependencies||{}).join(" "))' "$PKG"
}
profile_bundles() {
	node -e 'const p=require(process.argv[1]);console.log((((p.dsh||{}).profile||{}).bundles||[]).join(" "))' "$PKG"
}

is_retired_bundle() {
	local target="$1" b
	for b in $RETIRED_BUNDLES; do
		[ "$b" = "$target" ] && return 0
	done
	return 1
}

DSH_BIN=""
resolve_dsh_bin() {
	DSH_BIN="$(command -v dsh 2>/dev/null || true)"
	[ -n "$DSH_BIN" ] || fail "PATH 里找不到 dsh" \
		"若刚切换了 Node 24（nvm use 24），先在当前前缀安装：npm i -g @deepseek-ai/dsh@0.2.2-rc.5"
	DSH_BIN="$(cd "$(dirname "$DSH_BIN")" && pwd)/$(basename "$DSH_BIN")"
}

# 确认当前 node 与 dsh / npm 全局前缀一致，防止 nvm 切到 Node 24 后还跑在 Node 22 的旧 dsh 上
check_node_and_prefix() {
	local node_ver npm_prefix dsh_dir
	node_ver="$(node -v)"
	if ! node -e '
const [cur] = process.argv.slice(1);
const [m, n, p] = cur.replace(/^v/, "").split("-")[0].split(".").map(Number);
const ok = m > 24 || (m === 24 && (n > 9 || (n === 9 && p >= 0)));
if (!ok) process.exit(10);
' "$node_ver" 2>/dev/null; then
		if [ "$MODE" = "dry-run" ]; then
			warn "0.2.2 系列要求 Node >= 24.9.0，当前 ${node_ver} 已不再受支持（dry-run 继续检查其余项）"
		else
			fail "0.2.2 系列要求 Node >= 24.9.0，当前为 ${node_ver}" \
				"先用 nvm 切换到 >=24.9.0（如 nvm use 24），并确保新前缀下已配置全局 dsh。"
		fi
	fi

	npm_prefix="$(npm prefix -g 2>/dev/null || true)"
	dsh_dir="$(dirname "$DSH_BIN")"
	if [ -n "$npm_prefix" ] && [ "$dsh_dir" != "$npm_prefix/bin" ]; then
		if [ "$MODE" = "dry-run" ]; then
			warn "dsh 路径 ($DSH_BIN) 与当前 npm 全局前缀 ($npm_prefix/bin) 不一致！切完 Node 24 后需在当前前缀重新 npm i -g"
		else
			fail "dsh 路径 ($DSH_BIN) 与当前 npm 全局前缀 ($npm_prefix/bin) 不一致" \
				"这是跨 Node 大版本升级最常见陷阱：npm i -g 会装到 $npm_prefix，而 PATH 仍指向旧 Node 前缀。请先清理旧前缀或直接运行 npm i -g @deepseek-ai/dsh@<目标版本>。"
		fi
	fi
}

dsh_web_pids() {
	[ -n "$DSH_BIN" ] || return 0
	ps -Ao pid=,command= | awk -v bin="$DSH_BIN" -v self="$$" '
		$1 == self { next }
		index($0, bin " web") == 0 { next }
		$2 == "grep" || $2 == "awk" || $2 == "sed" { next }
		{ print $1 }
	' || true
}

describe_pids() {
	local pid port args
	for pid in $1; do
		args="$(ps -o command= -p "$pid" 2>/dev/null | cut -c1-110 || true)"
		port="$(lsof -nP -p "$pid" -a -iTCP -sTCP:LISTEN 2>/dev/null | awk 'NR>1 { print $9 }' | tr '\n' ' ' || true)"
		printf '   %-7s %s\n' "PID $pid" "${args:-<已退出>}"
		[ -n "${port// /}" ] && printf '   %-7s listen=%s\n' "" "$port"
		[ -n "${port// /}" ] && note "web pid=$pid listen=$port"
	done
}

ancestor_pids() {
	local pid="$PPID"
	while [ -n "$pid" ] && [ "$pid" != "0" ] && [ "$pid" != "1" ]; do
		echo "$pid"
		pid="$(ps -o ppid= -p "$pid" 2>/dev/null | tr -d ' ' || true)"
	done
}

guard_not_inside_dsh_web() {
	local target ancestor t
	target="$(dsh_web_pids)"
	[ -z "$target" ] && return 0
	for ancestor in $(ancestor_pids); do
		for t in $target; do
			if [ "$ancestor" = "$t" ]; then
				fail "当前 shell 是 dsh web (PID $t) 的后代进程" \
					"请在独立终端里运行；在这个会话里跑会把自己杀掉。"
			fi
		done
	done
}

stop_all_dsh_web() {
	local pids remaining pid
	pids="$(dsh_web_pids)"
	[ -z "$pids" ] && {
		ok "没有需要停的 dsh web"
		return 0
	}
	say "正在停：$pids"
	for pid in $pids; do kill "$pid" 2>/dev/null || true; done
	remaining=""
	for _ in 1 2 3 4 5 6 7 8 9 10; do
		remaining="$(dsh_web_pids)"
		[ -z "$remaining" ] && break
		sleep 1
	done
	if [ -n "$remaining" ]; then
		warn "TERM 后仍在：${remaining}，改用 KILL"
		for pid in $remaining; do kill -9 "$pid" 2>/dev/null || true; done
		sleep 2
		remaining="$(dsh_web_pids)"
	fi
	[ -z "$remaining" ] || fail "还有 dsh web 没停掉：$remaining" \
		"若它由 launchd/pm2 托管，先停托管再看。"
	ok "dsh web 已全部停止"
}

probe_npm_cache() {
	local log
	log="$(mktemp -t dsh-upgrade-cache-probe)"
	if npm view @deepseek-ai/dsh version >/dev/null 2>"$log"; then
		rm -f "$log"
		return 0
	fi
	if grep -qE "EPERM|_cacache" "$log"; then
		warn "npm 缓存属主问题，后续 npm 命令改用备用缓存（不要 sudo）"
		NPM_CACHE_DIR="$HOME/.npm-cache-dsh"
	fi
	if [ -d "$RUN_DIR" ]; then
		cp "$log" "$RUN_DIR/npm-cache-probe.log" 2>/dev/null || true
		rm -f "$log"
	elif [ -s "$log" ]; then
		warn "npm 探测失败（网络或 registry），日志：${log}"
	fi
	return 0
}

npm_view() {
	if [ -n "$NPM_CACHE_DIR" ]; then
		npm view "$@" --cache "$NPM_CACHE_DIR"
	else
		npm view "$@"
	fi
}

npm_install_host() {
	ensure_run
	local version="$1" log="$RUN_DIR/npm-install.log" status
	set +e
	if [ -n "$NPM_CACHE_DIR" ]; then
		npm i -g "@deepseek-ai/dsh@$version" --cache "$NPM_CACHE_DIR" 2>&1 | tee "$log"
	else
		npm i -g "@deepseek-ai/dsh@$version" 2>&1 | tee "$log"
	fi
	status="${PIPESTATUS[0]}"
	set -e
	[ "$status" -eq 0 ] && return 0
	if [ -z "$NPM_CACHE_DIR" ] && grep -qE "EPERM|_cacache" "$log"; then
		warn "npm 缓存属主问题，改用备用缓存重试（不要 sudo）"
		NPM_CACHE_DIR="$HOME/.npm-cache-dsh"
		set +e
		npm i -g "@deepseek-ai/dsh@$version" --cache "$NPM_CACHE_DIR" 2>&1 | tee -a "$log"
		status="${PIPESTATUS[0]}"
		set -e
		[ "$status" -eq 0 ] && return 0
	fi
	return "$status"
}

latest_backup() {
	local d
	for d in $(find "$BACKUP_ROOT" -maxdepth 1 -name 'pre-upgrade-*' -type d 2>/dev/null | sort -r); do
		[ -f "$d/meta.txt" ] && {
			echo "$d"
			return 0
		}
	done
	return 0
}

resolve_target() {
	if [ -n "$TARGET_VERSION" ] && ! printf '%s' "$TARGET_VERSION" | grep -qE '^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.]+)?$'; then
		fail "指定的版本号不合法：$TARGET_VERSION" "期望形如 0.2.2-rc.5。"
	fi
	if [ -n "$TARGET_VERSION" ]; then
		say "目标版本（显式指定）  ${TARGET_VERSION}"
	else
		local tag="$DIST_TAG" resolved
		if [ "$tag" = "newest" ]; then
			resolved="$(npm_view @deepseek-ai/dsh dist-tags --json 2>/dev/null |
				node -e '
					const raw = require("fs").readFileSync(0, "utf8");
					let data = {};
					try { data = JSON.parse(raw || "{}"); } catch {}
					const cand = [data.next, data.latest].filter(v => typeof v === "string" && /^\d+\.\d+\.\d+(-[0-9A-Za-z.]+)?$/.test(v));
					const parse = v => {
						const [core, pre] = v.split("-");
						return { core: core.split(".").map(Number), pre: pre ? pre.split(".") : null };
					};
					const cmp = (a, b) => {
						const pa = parse(a), pb = parse(b);
						for (let i = 0; i < 3; i++) if (pa.core[i] !== pb.core[i]) return pa.core[i] - pb.core[i];
						if (!pa.pre && !pb.pre) return 0;
						if (!pa.pre) return 1;
						if (!pb.pre) return -1;
						for (let i = 0; i < Math.max(pa.pre.length, pb.pre.length); i++) {
							const x = pa.pre[i], y = pb.pre[i];
							if (x === undefined) return -1;
							if (y === undefined) return 1;
							const nx = /^\d+$/.test(x) ? Number(x) : null;
							const ny = /^\d+$/.test(y) ? Number(y) : null;
							if (nx !== null && ny !== null) { if (nx !== ny) return nx - ny; continue; }
							if (nx !== null) return -1;
							if (ny !== null) return 1;
							if (x !== y) return x < y ? -1 : 1;
						}
						return 0;
					};
					if (cand.length) {
						cand.sort(cmp);
						process.stdout.write(cand[cand.length - 1]);
					}
				' || true)"
		else
			resolved="$(npm_view @deepseek-ai/dsh "dist-tags.$tag" 2>/dev/null || true)"
			resolved="$(printf %s "$resolved" | head -1 | tr -d '"[:space:]')"
		fi
		if [ -z "$resolved" ]; then
			say "registry 上的 dist-tags："
			npm_view @deepseek-ai/dsh dist-tags --json 2>/dev/null >&2 || true
			fail "解析不到目标版本（dist-tag ${tag}）" "用 --to <版本> 显式指定。"
		fi
		TARGET_VERSION="$resolved"
		if ! printf '%s' "$TARGET_VERSION" | grep -qE '^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.]+)?$'; then
			fail "从 registry 解析到的不是合法版本号：${TARGET_VERSION}" "用 --to <版本> 显式指定。"
		fi
		say "目标版本（dist-tag ${tag}）  $TARGET_VERSION"
	fi

	# 守卫：0.2.1 线应使用 dsh-upgrade-0.2.1.sh；>= 0.2.3 需再核对新版本脚本
	local line_flag
	line_flag="$(node -e '
const [m, n] = process.argv[1].split("-")[0].split(".").map(Number);
if (m === 0 && n < 2) console.log("old");
else if (m > 0 || n > 2) console.log("newer");
else console.log("ok");
' "$TARGET_VERSION")"
	if [ "$line_flag" = "old" ]; then
		fail "目标 ${TARGET_VERSION} 属于 0.2.1 或更早线" "请改用 ./dsh-upgrade-0.2.1.sh。"
	elif [ "$line_flag" = "newer" ]; then
		warn "目标 ${TARGET_VERSION} 已超出 0.2.2 系列，请确认是否有更新版本的升级脚本或新的破坏性变更"
	fi
}

# 扫描 cordis.patch.yml 中 0.2.2 会报错/已删除的包名与配置键
scan_patch_022_compat() {
	local hits=""
	hits="$(grep -nE 'dsh-experimental-(agent-team|tool-agent-team|client-ui-agent-team|agent-team-profile)|dsh-office-to-pdf|dsh-deepseek-account-platform|dsh-api-account-controller|dsh-web-search-(exa|perplexity)|ui-deepseek-model-label-1017|maxMembers:|maxMessageBytes:|disposalTimeoutMs:|freshProvider:|forkProvider:|maxParallelSubCalls:' "$PATCH" || true)"
	if [ -n "$hits" ]; then
		warn "cordis.patch.yml 命中 0.2.2 已删除包或已拒绝配置键："
		printf '%s\n' "$hits" | sed 's/^/     /'
		warn "详见 _misc/plugin-migration-0.2.1-to-0.2.2/00-index.md；请先清理再启动 0.2.2"
		note "patch_022_warnings=yes"
	else
		ok "cordis.patch.yml 未命中已知 0.2.2 废弃包名或配置键"
	fi
}

# 扫描已装第三方插件对目标版本的 engines.dsh / peer 声明（简化版 preflight 提示）
scan_plugins_022_compat() {
	node -e '
const fs = require("fs"), path = require("path");
const profileDir = process.argv[1], target = process.argv[2];
const pkg = JSON.parse(fs.readFileSync(path.join(profileDir, "package.json"), "utf8"));
const deps = Object.keys(pkg.dependencies || {});
for (const name of deps) {
  const mPath = path.join(profileDir, "node_modules", name, "package.json");
  if (!fs.existsSync(mPath)) continue;
  const m = JSON.parse(fs.readFileSync(mPath, "utf8"));
  const dshEngine = m.engines && m.engines.dsh;
  const dshPeers = Object.entries(m.peerDependencies || {}).filter(([k]) => k === "@deepseek-ai/dsh" || k.startsWith("@deepseek-ai/dsh-"));
  const summary = dshEngine ? `engines.dsh=${dshEngine}` : (dshPeers.length ? `peers(${dshPeers.length}): ${dshPeers.slice(0,2).map(([k,v])=>k+"@"+v).join(", ")}` : "无 dsh 版本约束");
  console.log(`   ${name}@${m.version} -> ${summary}`);
}
' "$PROFILE_DIR" "$TARGET_VERSION"
	warn "注意：即使版本范围声明满足，0.2.2 删改了 UI/Context/Tools 接口；请按 04-runbook-0.2.2.md 实机验收每个已装插件"
}

write_meta() {
	local dir="$1"
	cat >"$dir/meta.txt" <<EOF
script_line=0.2.2
profile=$PROFILE_NAME
prev_version=$PREV_VERSION
target_version=$TARGET_VERSION
market_target=$MARKET_TARGET
stamp=$STAMP
created=$(date -u +%Y-%m-%dT%H:%M:%SZ)
host=$(uname -s)
dsh_bin=$DSH_BIN
plugins=$PLUGINS_BEFORE
bundles=$BUNDLES_BEFORE
EOF
}

read_meta() {
	local f="$1/meta.txt"
	[ -f "$f" ] || return 1
	PREV_VERSION="$(sed -n 's/^prev_version=//p' "$f" | head -1)"
	[ -n "$PREV_VERSION" ]
}

rollback() {
	local dir="$1" f
	[ -n "$dir" ] || dir="$(latest_backup)"
	[ -n "$dir" ] || fail "没找到可用于回滚的 pre-upgrade-* 备份"
	[ -d "$dir" ] || fail "备份目录不存在：$dir"
	for f in cordis.patch.yml package.json pnpm-lock.yaml pnpm-workspace.yaml; do
		[ -f "$dir/$f" ] || fail "备份目录缺少 ${f}：$dir"
	done
	BACKUP_DIR="$dir"
	read_meta "$dir" || fail "备份目录没有 meta.txt，无法得知该退到哪一版：$dir"

	step "回滚目标"
	say "备份：$dir"
	say "目标版本：$PREV_VERSION"
	if printf '%s' "$PREV_VERSION" | grep -qE '^0\.2\.1'; then
		warn "你正在从 0.2.2 回退到 0.2.1：0.2.2 写入的 team/mode、subagent/catalog v3、ownerName 任务记录会被 0.2.1 拒绝！"
		if [ -f "$dir/sessions.tgz" ]; then
			say "检测到备份内含 sessions.tgz；如需完全还原旧会话可在停机后自行解包覆盖 ~/.dsh/sessions"
		fi
	fi
	if [ "$(sha_of "$PATCH")" != "$(sha_of "$dir/cordis.patch.yml")" ]; then
		warn "当前 cordis.patch.yml 与备份不同——覆盖后，升级后做的配置改动会丢失"
	fi
	confirm "确认回滚到 $PREV_VERSION？"

	step "回滚：停 dsh web"
	guard_not_inside_dsh_web
	stop_all_dsh_web

	step "回滚：恢复 $PREV_VERSION"
	npm_install_host "$PREV_VERSION" || fail "npm i -g 失败" "见 $RUN_DIR/npm-install.log"
	[ "$(dsh_version)" = "$PREV_VERSION" ] || fail "版本仍是 $(dsh_version)" "检查 which dsh 是否指向同一个前缀"
	ok "本体 $PREV_VERSION"

	step "回滚：恢复 profile 元数据"
	cp "$dir/cordis.patch.yml" "$PATCH"
	cp "$dir/package.json" "$PKG"
	cp "$dir/pnpm-lock.yaml" "$LOCK"
	cp "$dir/pnpm-workspace.yaml" "$WORKSPACE"
	[ "$(sha_of "$PATCH")" = "$(sha_of "$dir/cordis.patch.yml")" ] || fail "恢复后 patch 哈希仍不一致"
	ok "四个文件已恢复"

	step "回滚：按锁文件重装插件"
	(cd "$PROFILE_DIR" && pnpm install --frozen-lockfile) || fail "pnpm install 失败" \
		"改用逐条 dsh plugin --profile $PROFILE_NAME add <包>@<旧版本> --save-exact"
	ok "插件依赖已恢复"

	step "回滚完成"
	say "启动：dsh web --no-open"
	note "ROLLED BACK to $PREV_VERSION from $dir"
}

if [ "$MODE" = "rollback" ]; then
	node -v >/dev/null 2>&1 || fail "node 不在 PATH"
	pnpm -v >/dev/null 2>&1 || fail "pnpm 不在 PATH"
	resolve_dsh_bin
	rollback "$GIVEN_DIR"
	exit 0
fi

# ---------------------------------------------------------------- 阶段 0：预检
step "阶段 0.1 环境与 Node 24 前置守卫"
node -v >/dev/null 2>&1 || fail "node 不在 PATH"
pnpm -v >/dev/null 2>&1 || fail "pnpm 不在 PATH"
resolve_dsh_bin
check_node_and_prefix
CURRENT_VERSION="$(dsh_version)"
say "profile  $PROFILE_NAME"
say "node     $(node -v)"
say "pnpm     $(pnpm -v)"
say "dsh      $DSH_BIN"
say "version  ${CURRENT_VERSION:-<空>}"
note "run=$STAMP mode=$MODE profile=$PROFILE_NAME node=$(node -v) pnpm=$(pnpm -v) dsh=$DSH_BIN version=$CURRENT_VERSION"

[ -f "$PKG" ] || fail "找不到 $PKG" "profile 不存在或 HOME 不对"
PLUGINS_BEFORE="$(profile_plugins)"
BUNDLES_BEFORE="$(profile_bundles)"

probe_npm_cache

case "$MODE" in
upgrade)
	[ -n "$CURRENT_VERSION" ] || fail "读不到 dsh --version"
	resolve_target
	PREV_VERSION="$CURRENT_VERSION"
	if [ "$CURRENT_VERSION" = "$TARGET_VERSION" ]; then
		HOST_ALREADY=1
		if [ -z "$MARKET_TARGET" ]; then
			step "已是最新，无需升级"
			say "当前 ${CURRENT_VERSION} = 目标 ${TARGET_VERSION}，且未指定 --market"
			exit 0
		fi
		say "宿主已是 ${CURRENT_VERSION}，跳过本体阶段，只处理插件"
	else
		HOST_ALREADY=0
		say "升级路径  ${CURRENT_VERSION} → ${TARGET_VERSION}"
		if printf '%s' "$CURRENT_VERSION" | grep -qE '^0\.2\.1'; then
			warn "跨线升级提示（0.2.1 → 0.2.2）：新写入的会话事件/目录格式对 0.2.1 前向不兼容，建议带 --backup-sessions 备份 ~/.dsh/sessions"
		fi
	fi
	note "target=$TARGET_VERSION host_already=$HOST_ALREADY"
	;;
resume)
	resolve_target
	[ "$CURRENT_VERSION" = "$TARGET_VERSION" ] || fail "--resume 要求当前已是 ${TARGET_VERSION}，实际 ${CURRENT_VERSION:-空}"
	PREV_VERSION="$CURRENT_VERSION"
	;;
dry-run)
	resolve_target
	PREV_VERSION="$CURRENT_VERSION"
	;;
esac
ok "本体 ${CURRENT_VERSION:-?}"

step "阶段 0.2 已装插件与 0.2.2 兼容性摘要"
progress=0
PLUGIN_COUNT=0
for p in $PLUGINS_BEFORE; do
	PLUGIN_COUNT=$((PLUGIN_COUNT + 1))
	v="$(plugin_version "$p")"
	printf '   %-44s %s\n' "$p" "$v"
	note "plugin $p=$v"
	[ "$v" = "missing" ] || progress=$((progress + 1))
done
[ "$PLUGIN_COUNT" -gt 0 ] || fail "$PKG 的 dependencies 是空的"
if [ "$progress" -ne "$PLUGIN_COUNT" ]; then
	fail "$PLUGIN_COUNT 个插件目录里只有 $progress 个在" "先 dsh plugin --profile $PROFILE_NAME add <缺的包> 修好再升。"
fi
scan_plugins_022_compat
ok "$PLUGIN_COUNT 个插件目录都在"

step "阶段 0.3 profile 元数据与 0.2.2 配置静态预检"
for f in "$PATCH" "$PKG" "$LOCK" "$WORKSPACE"; do
	[ -f "$f" ] || fail "缺少 $f"
	printf '   %-20s %7s B  %s\n' "$(basename "$f")" "$(bytes_of "$f")" "$(sha_of "$f")"
	note "hash $(basename "$f")=$(sha_of "$f")"
done
scan_patch_022_compat
for b in $BUNDLES_BEFORE; do
	if is_retired_bundle "$b"; then
		warn "检测到将在 0.2.2 自动退役的 bundle：$b（app-boot 启动时会自动移除它，阶段 3.3 已放行）"
	fi
done

if [ "$MODE" != "resume" ]; then
	step "阶段 0.4 registry"
	if [ -n "$MARKET_TARGET" ]; then
		if ! printf '%s' "$MARKET_TARGET" | grep -qE '^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.]+)?$'; then
			fail "--market 的版本号不合法：${MARKET_TARGET}"
		fi
		MARKET_HAS="$(npm_view "dshmarket@$MARKET_TARGET" version 2>/dev/null | tr -d '[:space:]\"' || true)"
		say "dshmarket@${MARKET_TARGET} = ${MARKET_HAS:-<查不到>}"
		[ "$MARKET_HAS" = "$MARKET_TARGET" ] || fail "registry 查不到 dshmarket@${MARKET_TARGET}"
	else
		say "dshmarket 不动（未给 --market）"
	fi
	ok "registry 校验通过"
fi

step "阶段 0.5 运行中的 dsh web"
guard_not_inside_dsh_web
WEB_PIDS="$(dsh_web_pids)"
if [ -z "$WEB_PIDS" ]; then
	say "本机全局安装没有 dsh web 在跑"
	note "web: none"
else
	describe_pids "$WEB_PIDS"
fi

if [ "$MODE" = "dry-run" ]; then
	step "dry-run 结束：0.2.2 预检通过，未做任何改动"
	say "去掉 --dry-run 即执行升级（跨 0.2.1 → 0.2.2 推荐加 --backup-sessions）。"
	exit 0
fi

if [ "$MODE" = "resume" ]; then
	step "阶段 0.6 选择既有备份"
	BACKUP_DIR="$GIVEN_DIR"
	[ -n "$BACKUP_DIR" ] || BACKUP_DIR="$(latest_backup)"
	[ -n "$BACKUP_DIR" ] && [ -d "$BACKUP_DIR" ] || fail "找不到可用的 pre-upgrade-* 备份"
	say "备份：$BACKUP_DIR"
	if [ -n "$(dsh_web_pids)" ]; then
		warn "dsh web 还在跑；对活宿主装插件可能触发 already-installed 拒绝"
		confirm "不停 web，直接继续？"
	fi
else
	ensure_run
	step "阶段 0.7 备份"
	BACKUP_DIR="$BACKUP_ROOT/pre-upgrade-$STAMP"
	mkdir -p "$BACKUP_DIR"
	cp "$PATCH" "$BACKUP_DIR/cordis.patch.yml"
	cp "$PKG" "$BACKUP_DIR/package.json"
	cp "$LOCK" "$BACKUP_DIR/pnpm-lock.yaml"
	cp "$WORKSPACE" "$BACKUP_DIR/pnpm-workspace.yaml"
	for f in cordis.patch.yml package.json pnpm-lock.yaml pnpm-workspace.yaml; do
		[ "$(sha_of "$BACKUP_DIR/$f")" = "$(sha_of "$PROFILE_DIR/$f")" ] || fail "备份校验失败：$f 哈希不一致"
	done
	if [ "$BACKUP_SESSIONS" = "1" ] && [ -d "$HOME/.dsh/sessions" ]; then
		say "正在归档 ~/.dsh/sessions → $BACKUP_DIR/sessions.tgz ..."
		tar czf "$BACKUP_DIR/sessions.tgz" -C "$HOME/.dsh" sessions
		ok "sessions 已归档"
	fi
	write_meta "$BACKUP_DIR"
	ok "备份完成：$BACKUP_DIR"
	note "backup=$BACKUP_DIR"
fi

# ---------------------------------------------------------------- 阶段 1–2：宿主
PROVIDER_COUNT="$(printf '%s\n' $PROVIDERS | wc -l | tr -d ' ')"
if [ "$MODE" = "upgrade" ] && [ "$HOST_ALREADY" = "1" ] && [ -n "$MARKET_TARGET" ] && [ -n "$(dsh_web_pids)" ]; then
	warn "宿主已处于 $TARGET_VERSION，但 dsh web 还在跑；对活宿主装插件可能触发 already-installed 拒绝"
	confirm "不停 web，直接继续？"
fi
if [ "$MODE" = "upgrade" ] && [ "$HOST_ALREADY" != "1" ]; then
	step "阶段 1 停止 dsh web"
	if [ -n "$(dsh_web_pids)" ]; then
		confirm "停掉 $(dsh_web_pids | tr '\n' ' ')？当前浏览器会话会断开。"
		stop_all_dsh_web
	else
		ok "没有需要停的 dsh web"
	fi

	step "阶段 2 升级本体 → $TARGET_VERSION"
	npm_install_host "$TARGET_VERSION" || fail "npm i -g 失败" "见 $RUN_DIR/npm-install.log"

	step "阶段 2.1 验证本体"
	NEW_VERSION="$(dsh_version)"
	say "dsh --version = ${NEW_VERSION:-<空>}"
	[ "$NEW_VERSION" = "$TARGET_VERSION" ] || fail "版本是 ${NEW_VERSION:-空}，不是 $TARGET_VERSION" "检查 which dsh 前缀"
	ok "本体 $NEW_VERSION"

	step "阶段 2.2 配置组合检查（不挂载插件）"
	set +e
	dsh --profile "$PROFILE_NAME" --dump-config >"$RUN_DIR/config.yml" 2>"$RUN_DIR/config.err"
	DUMP_STATUS="$?"
	set -e
	say "exit=$DUMP_STATUS  yaml_lines=$(wc -l <"$RUN_DIR/config.yml" | tr -d ' ')"
	[ "$DUMP_STATUS" -eq 0 ] || fail "--dump-config 退出码 $DUMP_STATUS" "见 $RUN_DIR/config.err；不要动插件，先回滚。"
	[ -s "$RUN_DIR/config.yml" ] || fail "--dump-config 输出为空" "见 $RUN_DIR/config.err；先回滚。"
	if grep -qE "failed to load|cannot|TEAM_INVALID_CONFIG|is no longer supported" "$RUN_DIR/config.err"; then
		fail "--dump-config 报解析或废弃配置错误" "见 $RUN_DIR/config.err；先回滚或修复 cordis.patch.yml。"
	fi
	missing=""
	for provider in $PROVIDERS; do
		grep -q "$provider" "$RUN_DIR/config.yml" || missing="$missing $provider"
	done
	[ -z "$missing" ] || fail "配置里找不到 provider:$missing" "见 $RUN_DIR/config.yml"
	ok "组合通过，$PROVIDER_COUNT 个 provider 条目都在"

	step "阶段 2.3 启动冒烟"
	dsh web --no-open >"$RUN_DIR/smoke.log" 2>&1 &
	SMOKE_PID=$!
	trap 'kill "$SMOKE_PID" 2>/dev/null || true' EXIT
	URL=""
	for _ in $(seq 1 45); do
		URL="$(grep -oE 'dsh web: http://[^ ]+' "$RUN_DIR/smoke.log" 2>/dev/null | head -1 || true)"
		[ -n "$URL" ] && break
		kill -0 "$SMOKE_PID" 2>/dev/null || break
		sleep 2
	done
	if [ -z "$URL" ]; then
		tail -30 "$RUN_DIR/smoke.log" >&2 || true
		fail "90 秒内没有打印访问地址" "见 $RUN_DIR/smoke.log；先回滚。"
	fi
	say "$URL"
	note "smoke url=$URL"
	for _ in $(seq 1 4); do
		if ! kill -0 "$SMOKE_PID" 2>/dev/null; then
			break
		fi
		sleep 1
	done
	if grep -qE "$FORBIDDEN_LOG" "$RUN_DIR/smoke.log"; then
		grep -nE "$FORBIDDEN_LOG" "$RUN_DIR/smoke.log" >&2 || true
		fail "启动日志出现禁用关键字" "见 $RUN_DIR/smoke.log；先核对插件兼容性或回滚。"
	fi
	kill "$SMOKE_PID" 2>/dev/null || true
	SMOKE_PID=""
	stop_all_dsh_web >/dev/null || true
	[ -z "$(dsh_web_pids)" ] || fail "冒烟进程没停干净" "手工停掉再继续。"
	ok "冒烟通过（无 startup failed / disabling / TEAM_INVALID_CONFIG）"
fi

# ---------------------------------------------------------------- 阶段 3：插件
if [ -n "$MARKET_TARGET" ]; then
	step "阶段 3.1 升级 dshmarket → $MARKET_TARGET"
	add_market() {
		local status
		set +e
		dsh plugin --profile "$PROFILE_NAME" add "dshmarket@$MARKET_TARGET" --save-exact 2>&1 | tee "$RUN_DIR/add-dshmarket.log"
		status="${PIPESTATUS[0]}"
		set -e
		return "$status"
	}

	if add_market; then
		ok "dshmarket add 成功"
	elif grep -qE "minimumReleaseAge" "$RUN_DIR/add-dshmarket.log"; then
		warn "pnpm 发版冷却拦住了 ${MARKET_TARGET}，把版本补进 minimumReleaseAgeExclude"
		node -e '
const fs = require("fs"), p = process.argv[1], v = process.argv[2];
const lines = fs.readFileSync(p, "utf8").split("\n");
let hit = false;
for (let i = 0; i < lines.length; i++) {
  if (/^\s*-\s+dshmarket@/.test(lines[i])) {
    if (!lines[i].split("||").some(s => s.trim().replace(/^[- ]*dshmarket@/, "") === v)) lines[i] += " || " + v;
    hit = true;
  }
}
if (!hit) { console.error("没有 dshmarket 的 minimumReleaseAgeExclude 行"); process.exit(1); }
fs.writeFileSync(p, lines.join("\n"));
' "$WORKSPACE" "$MARKET_TARGET" || fail "改写 pnpm-workspace.yaml 失败"
		add_market || fail "补冷却排除后 add 仍失败" "见 $RUN_DIR/add-dshmarket.log"
	elif grep -qE "already-installed" "$RUN_DIR/add-dshmarket.log"; then
		warn "已装包被拒，改走 remove → add"
		dsh plugin --profile "$PROFILE_NAME" remove dshmarket 2>&1 | tee "$RUN_DIR/remove-dshmarket.log" || fail "remove 失败"
		add_market || fail "remove 后 add 仍失败" "见 $RUN_DIR/add-dshmarket.log"
	else
		fail "dshmarket add 失败" "见 $RUN_DIR/add-dshmarket.log"
	fi
	MARKET_NOW="$(plugin_version dshmarket)"
	say "dshmarket = $MARKET_NOW"
	[ "$MARKET_NOW" = "$MARKET_TARGET" ] || fail "dshmarket 是 ${MARKET_NOW}，不是 $MARKET_TARGET"
else
	MARKET_NOW="$(plugin_version dshmarket)"
	say "dshmarket 保持 ${MARKET_NOW}（未给 --market）"
fi

step "阶段 3.3 插件与 bundle 清单校验（允许退役 bundle 被剥离）"
PLUGINS_AFTER="$(profile_plugins)"
note "plugins_after=$PLUGINS_AFTER"
for p in $PLUGINS_BEFORE; do
	printf '%s\n' $PLUGINS_AFTER | grep -qx -- "$p" || fail "升级后 dependencies 少了 $p"
done
BUNDLES_MISSING=""
for bundle in $BUNDLES_BEFORE; do
	if ! node -e 'const p=require(process.argv[1]);if(!((p.dsh&&p.dsh.profile&&p.dsh.profile.bundles)||[]).includes(process.argv[2]))process.exit(1)' "$PKG" "$bundle"; then
		if is_retired_bundle "$bundle"; then
			ok "已按 0.2.2 退役清单正常剥离：$bundle"
		else
			BUNDLES_MISSING="$BUNDLES_MISSING $bundle"
		fi
	fi
done
[ -z "$BUNDLES_MISSING" ] || fail "dsh.profile.bundles 少了:$BUNDLES_MISSING"
ok "依赖与 bundle 清单校验通过"

step "阶段 3.4 配置未被改写"
PATCH_NOW="$(sha_of "$PATCH")"
[ "$PATCH_NOW" = "$(sha_of "$BACKUP_DIR/cordis.patch.yml")" ] || fail "cordis.patch.yml 在升级过程中被改写了"
ok "patch 与备份一致"

step "升级完成（0.2.2 系列）"
cat <<EOF

   本体      $PREV_VERSION → $(dsh_version)
   插件      dshmarket=${MARKET_NOW}
   备份      $BACKUP_DIR
   运行记录  $RUN_DIR

   启动：  dsh web --no-open
   验收：  按 _misc/dsh-global-upgrade/04-runbook-0.2.2.md 逐项检查（含模型菜单 Agent Teams 开关、apply_patch、右键菜单与旧插件）
   回滚：  $0 --rollback $BACKUP_DIR

EOF
note "DONE version=$(dsh_version) market=$MARKET_NOW"
