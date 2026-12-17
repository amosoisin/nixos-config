# ===== Claude Code タスク用 Window =====
# 使い方: ctask <スラッグ> [claude の追加引数...]
#   例) ctask auth-refactor            → Window「auth-refactor」で `claude -n auth-refactor`
#       ctask auth-refactor -w auth-refactor  → 同一プロジェクトの並列作業（worktree）
# スラッグ名の tmux Window をカレントディレクトリで作り、その Window で claude を起動する。
# claude は send-keys で対話 zsh に入力する（direnv が効いた状態で起動し、終了後もシェルが残る）。
ctask() {
  if [[ $# -lt 1 || -z "$1" ]]; then
    print -u2 "usage: ctask <slug> [claude args...]"
    return 1
  fi
  if [[ -z "$TMUX" ]]; then
    print -u2 "ctask: tmux 内で実行してください"
    return 1
  fi
  local slug=$1
  shift
  if [[ ! "$slug" =~ '^[a-z0-9]+(-[a-z0-9]+)*$' ]]; then
    print -u2 "ctask: スラッグは小文字英数とハイフンのみ: $slug"
    return 1
  fi
  local pane
  pane=$(tmux new-window -P -F '#{pane_id}' -n "$slug" -c "$PWD") || return 1
  local cmd="claude -n ${(q)slug}"
  (( $# > 0 )) && cmd+=" ${(j: :)${(q)@}}"
  tmux send-keys -t "$pane" "$cmd" Enter
}
