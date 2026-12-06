#!/usr/bin/env bash
# DSH 全局升级版本路由入口
#
# 不同大/次版本线使用各自的独立脚本以保留历史记录：
#   - 0.2.1 系列：./dsh-upgrade-0.2.1.sh
#   - 0.2.2 系列：./dsh-upgrade-0.2.2.sh
#
# 本入口保留用于兼容既有命令与文档引用：根据 --to / --rollback 的目标版本线自动分发到对应版本脚本；
# 未显式指定时默认走最新的 ./dsh-upgrade-0.2.2.sh。

set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
TARGET_ARG=""
MODE_ROLLBACK=0
GIVEN_DIR=""

args=("$@")
i=0
while [ "$i" -lt "${#args[@]}" ]; do
	case "${args[$i]}" in
	--to)
		if [ $((i + 1)) -lt "${#args[@]}" ]; then
			TARGET_ARG="${args[$((i + 1))]}"
		fi
		;;
	--rollback)
		MODE_ROLLBACK=1
		if [ $((i + 1)) -lt "${#args[@]}" ] && [ "${args[$((i + 1))]#-}" = "${args[$((i + 1))]}" ]; then
			GIVEN_DIR="${args[$((i + 1))]}"
		fi
		;;
	esac
	i=$((i + 1))
done

pick_script="dsh-upgrade-0.2.2.sh"

if [ -n "$TARGET_ARG" ] && printf '%s' "$TARGET_ARG" | grep -qE '^0\.(1|2\.1)'; then
	pick_script="dsh-upgrade-0.2.1.sh"
elif [ "$MODE_ROLLBACK" = "1" ]; then
	backup_dir="$GIVEN_DIR"
	if [ -z "$backup_dir" ]; then
		backup_dir="$(find "$HOME/.dsh/backups" -maxdepth 1 -name 'pre-upgrade-*' -type d 2>/dev/null | sort -r | head -1 || true)"
	fi
	if [ -n "$backup_dir" ] && [ -f "$backup_dir/meta.txt" ]; then
		line="$(sed -n 's/^script_line=//p' "$backup_dir/meta.txt" | head -1)"
		if [ -z "$line" ]; then
			pick_script="dsh-upgrade-0.2.1.sh"
		fi
	fi
fi

printf -- '-> 路由至版本脚本: %s\n' "$pick_script" >&2
exec "$DIR/$pick_script" "$@"
