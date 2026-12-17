# shellcheck shell=bash
# Alacritty（wsl.exe -d NixOS -e zsh -lc tmux-entry）から呼ばれる起動ランチャー。
# 1) セッションが残っていれば直近のセッションへ（server 未起動なら has-session は失敗するだけ）
if tmux has-session 2>/dev/null; then
  exec tmux attach-session
fi
# 2) なければ sesh 選択画面（tmux 外なので fzf の --tmux 指定は無視され全画面表示）
target=$(sesh list --icons | fzf --ansi --no-sort \
  --border-label ' sesh ' --prompt '⚡  ' \
  --preview 'sesh preview {}' --preview-window 'right:55%') || true
if [ -n "$target" ]; then
  exec sesh connect "$target"
fi
# 3) Esc でキャンセルしたら tmux 外の zsh（主プロジェクトは作らない）
exec zsh -l
