# shellcheck shell=bash
# tmux status-right（catppuccin カスタムモジュール agents）から #() で呼ばれ、
# 全 tmux セッションの Claude Code 状態をセッション単位に集約して出力する。
# 色は catppuccin macchiato の hex を直書き（#() の出力内では #{@thm_*} が展開されないため）。
dir="${XDG_CACHE_HOME:-$HOME/.cache}/claude-status"
stale_sec="${CLAUDE_STATUS_STALE_SEC:-1800}"
[ -d "$dir" ] || { printf '#[fg=#6e738d]-#[fg=#cad3f5]'; exit 0; }
spid=$(tmux display-message -p '#{pid}')
declare -A live rank subs
while IFS=$'\t' read -r id s; do live[$id]=$s; done < <(tmux list-panes -a -F '#{pane_id}	#{session_name}')
now=$(date +%s)
for f in "$dir"/*.json; do
  [ -e "$f" ] || continue
  IFS=$'\t' read -r pane state n fspid at < <(jq -r '[.pane // "-", .state // "idle", .subagents // 0, .server_pid // "-", .updated_at // "-"] | @tsv' "$f" 2>/dev/null) || { rm -f "$f"; continue; }   # 壊れたファイルは削除
  # 陳腐化：pane が無い／tmux server が別物 → 削除して表示しない
  if [ -z "${live[$pane]+x}" ] || [ "$fspid" != "$spid" ]; then rm -f "$f"; continue; fi
  [[ "$n" =~ ^[0-9]+$ ]] || n=0
  s=${live[$pane]}
  case "$state" in
    waiting) r=6 ;;
    error) r=5 ;;
    done) r=4 ;;
    working)
      r=3
      ts=$(date -d "$at" +%s 2>/dev/null || echo "$now")
      if (( now - ts > stale_sec )); then r=2; fi ;;
    *) r=0 ;;
  esac
  if (( r > ${rank[$s]:-0} )); then rank[$s]=$r; fi
  subs[$s]=$(( ${subs[$s]:-0} + n ))
done
out=""
while IFS= read -r s; do
  [ -n "$s" ] || continue
  case "${rank[$s]}" in
    6) item="#[fg=#eed49f]$s ●承認待ち" ;;
    5) item="#[fg=#ed8796]$s ●エラー" ;;
    4) item="#[fg=#cad3f5]$s ●完了" ;;
    3) item="#[fg=#a6da95]$s ●作業中"; if (( ${subs[$s]:-0} > 0 )); then item+="(サブ${subs[$s]})"; fi ;;
    2) item="#[fg=#939ab7]$s ●作業中?" ;;
    *) continue ;;
  esac
  out+="${out:+#[fg=#6e738d] │ }$item"
done < <(printf '%s\n' "${!rank[@]}" | sort)
printf '%s#[fg=#cad3f5]' "${out:-#[fg=#6e738d]-}"
