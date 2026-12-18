# ===== タスク用の名前付き tmux Window =====
# 使い方:
#   ctask <スラッグ> [claude の追加引数...]  … Window を作って claude を起動する
#   tab   <スラッグ>                         … Window を作るだけ（素のシェル。Claude を使わない作業用）
#   例) ctask auth-refactor            → Window「auth-refactor」で `claude -n auth-refactor`
#       ctask auth-refactor -w auth-refactor  → 同一プロジェクトの並列作業（worktree）
#       tab logs                       → Window「logs」でシェルだけ開く
# どちらもスラッグ名の tmux Window をカレントディレクトリで作る（tmux 内でのみ使用可）。

# 共通処理：スラッグ検証・tmux 内チェック・Window 作成。作った pane の ID を REPLY に入れる
#   引数: <呼び出し元の名前> <usage 文字列> <スラッグ>
_tmux_slug_window() {
  local caller=$1 usage=$2 slug=$3
  REPLY=
  if [[ -z "$slug" ]]; then
    print -u2 "usage: $usage"
    return 1
  fi
  if [[ -z "$TMUX" ]]; then
    print -u2 "$caller: tmux 内で実行してください"
    return 1
  fi
  if [[ ! "$slug" =~ '^[a-z0-9]+(-[a-z0-9]+)*$' ]]; then
    print -u2 "$caller: スラッグは小文字英数とハイフンのみ: $slug"
    return 1
  fi
  REPLY=$(tmux new-window -P -F '#{pane_id}' -n "$slug" -c "$PWD") || return 1
}

ctask() {
  _tmux_slug_window ctask "ctask <slug> [claude args...]" "$1" || return 1
  local pane=$REPLY slug=$1
  shift
  # claude は send-keys で対話 zsh に入力する（direnv が効いた状態で起動し、終了後もシェルが残る）
  local cmd="claude -n ${(q)slug}"
  (( $# > 0 )) && cmd+=" ${(j: :)${(q)@}}"
  tmux send-keys -t "$pane" "$cmd" Enter
}

tab() {
  if (( $# > 1 )); then
    print -u2 "usage: tab <slug>（引数はスラッグ 1 つだけ）"
    return 1
  fi
  _tmux_slug_window tab "tab <slug>" "$1"
}
