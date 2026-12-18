# shellcheck shell=bash
# tmux のキーバインド（prefix + A）から run-shell で呼ばれ、Claude Code が「承認待ち」の
# ペインへ移動する。全セッション・全 Window・全ペインの pane オプション @claude_state を走査する。
#   引数: <client_name> <今いる pane_id>（バインド側で #{client_name} #{pane_id} を渡す）
# 並び順：状態ファイル（~/.cache/claude-status/<pane>.json）の updated_at が古い順（長く待っている順）。
#   今いるペインが承認待ちでなければ最古のものへ、承認待ちなら並び順で「次」のものへ移動する
#   （末尾の次は先頭に戻る）。これでキーを連打すると承認待ちを古い順に巡回する。
client="${1:-}"
current="${2:-}"
dir="${XDG_CACHE_HOME:-$HOME/.cache}/claude-status"

msg() {
  if [ -n "$client" ]; then
    tmux display-message -c "$client" "$1"
  else
    tmux display-message "$1"
  fi
}

# 承認待ちのペインを「<待ち始めの epoch>\t<pane_id>\t<session>\t<window_id>」で集める
waiting=()
while IFS=$'\t' read -r pane sess win state; do
  case "$state" in
    *承認待ち*) ;;
    *) continue ;;
  esac
  ts=""
  f="$dir/${pane#%}.json"
  if [ -r "$f" ]; then
    at=$(jq -r '.updated_at // empty' "$f" 2>/dev/null || true)
    if [ -n "$at" ]; then
      ts=$(date -d "$at" +%s 2>/dev/null || true)
    fi
  fi
  # 状態ファイルが無い／読めないものは待ち時間不明として最後に回す
  [[ "$ts" =~ ^[0-9]+$ ]] || ts=9999999999
  waiting+=("$ts"$'\t'"$pane"$'\t'"$sess"$'\t'"$win")
done < <(tmux list-panes -a -F '#{pane_id}	#{session_name}	#{window_id}	#{@claude_state}')

if [ "${#waiting[@]}" -eq 0 ]; then
  msg "承認待ちはありません"
  exit 0
fi

# 古い順（同時刻は pane_id 順）に並べる
mapfile -t sorted < <(printf '%s\n' "${waiting[@]}" | sort -t $'\t' -k1,1n -k2,2V)

# 今いるペインの位置を探し、その次を選ぶ（見つからなければ先頭＝最古）
next=0
for i in "${!sorted[@]}"; do
  IFS=$'\t' read -r _ p _ _ <<<"${sorted[$i]}"
  if [ "$p" = "$current" ]; then
    next=$(( (i + 1) % ${#sorted[@]} ))
    break
  fi
done

IFS=$'\t' read -r _ pane sess win <<<"${sorted[$next]}"
if [ "$pane" = "$current" ]; then
  msg "承認待ちはこのペインだけです"
  exit 0
fi

if [ -n "$client" ]; then
  tmux switch-client -c "$client" -t "$sess"
else
  tmux switch-client -t "$sess"
fi
tmux select-window -t "$win"
tmux select-pane -t "$pane"
msg "承認待ち $(( next + 1 ))/${#sorted[@]}: $sess"
