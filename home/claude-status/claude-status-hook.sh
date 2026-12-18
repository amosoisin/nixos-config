# shellcheck shell=bash
# Claude Code hooks から呼ばれ、tmux pane 単位の状態ファイルと
# pane オプション @claude_state（choose-tree 表示用）を更新する。
# 登録内容は hooks-settings.json を参照（~/.claude/settings.json に手でマージする）。
#
# hook の終了コード 2 は Claude Code の動作をブロックするため、
# どんな失敗でも exit 0 で抜ける。
trap 'exit 0' ERR
# 途中で失敗しても状態ファイルの一時ファイルを残さない（mv 済みなら消すものは無い）
tmp=""
trap 'if [ -n "$tmp" ]; then rm -f -- "$tmp"; fi' EXIT

[ -n "${TMUX_PANE:-}" ] || exit 0          # tmux 外（claude agents の背景セッション等）は対象外
input=$(cat)
event=$(jq -r '.hook_event_name // empty' <<<"$input" 2>/dev/null)
ntype=$(jq -r '.notification_type // empty' <<<"$input" 2>/dev/null)
dir="${XDG_CACHE_HOME:-$HOME/.cache}/claude-status"; mkdir -p "$dir"
f="$dir/${TMUX_PANE#%}.json"

# SessionEnd は hook の制限時間が短いため、ロックを待たずに先に処理する（削除だけなのでロック不要）
if [ "$event" = SessionEnd ]; then
  rm -f "$f"
  tmux set-option -pu -t "$TMUX_PANE" @claude_state 2>/dev/null || true
  exit 0
fi

exec 9>"$dir/.lock"; flock -w 2 9 || exit 0   # サブエージェントの同時発火対策

cur='{}'; [ -f "$f" ] && cur=$(cat "$f")
state=$(jq -r '.state // "idle"' <<<"$cur" 2>/dev/null || echo idle)
subs=$(jq -r '.subagents // 0' <<<"$cur" 2>/dev/null || echo 0)
[[ "$subs" =~ ^[0-9]+$ ]] || subs=0

case "$event" in
  SessionStart) state=idle; subs=0 ;;
  UserPromptSubmit|PreToolUse|PostToolUse) state=working ;;
  PermissionRequest) state=waiting ;;
  PermissionDenied) state=working ;;          # 許可を拒否したら承認待ちを解除（Claude は続行する）
  Notification)
    case "$ntype" in
      permission_prompt|elicitation_dialog|elicitation_url_dialog) state=waiting ;;
      *) exit 0 ;;
    esac ;;
  # ターンの終わりではサブエージェント数を 0 に戻す（SubagentStop の取りこぼしで残らないように）
  Stop) state="done"; subs=0 ;;
  StopFailure) state=error; subs=0 ;;
  Interrupt) state=idle; subs=0 ;;
  SubagentStart) subs=$((subs + 1)) ;;
  SubagentStop) subs=$(( subs > 0 ? subs - 1 : 0 )) ;;
  *) exit 0 ;;
esac

meta=$(tmux display-message -p -t "$TMUX_PANE" '#{pid}	#{session_name}	#{window_name}')
IFS=$'\t' read -r spid sess win <<<"$meta"
tmp=$(mktemp "$dir/.tmp.XXXXXX")
jq -n --arg state "$state" --argjson subs "$subs" --arg at "$(date -Iseconds)" \
      --arg pane "$TMUX_PANE" --arg spid "$spid" --arg sess "$sess" --arg win "$win" \
      --arg sid "$(jq -r '.session_id // ""' <<<"$input")" \
  '{state:$state, subagents:$subs, updated_at:$at, pane:$pane, server_pid:$spid,
    session:$sess, window:$win, claude_session_id:$sid}' >"$tmp" && mv "$tmp" "$f"

# choose-tree（prefix + s）用の pane オプション。idle は非表示（unset）
case "$state" in
  waiting) label="●承認待ち" ;;
  error)   label="●エラー" ;;
  done)    label="●完了" ;;
  working) label="●作業中"; if (( subs > 0 )); then label+="(サブ${subs})"; fi ;;
  *)       label="" ;;
esac
if [ -n "$label" ]; then
  tmux set-option -p -t "$TMUX_PANE" @claude_state "$label"
else
  tmux set-option -pu -t "$TMUX_PANE" @claude_state 2>/dev/null || true
fi
