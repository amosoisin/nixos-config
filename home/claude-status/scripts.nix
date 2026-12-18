# Claude Code 状態表示・起動ランチャーのスクリプト群
#   claude-status-hook : Claude Code hooks → ~/.cache/claude-status/<pane>.json と pane オプション @claude_state
#   tmux-agent-status  : status-right（catppuccin モジュール agents）用の集約表示
#   tmux-entry         : Alacritty 起動時のランチャー（既存セッションへ attach／なければ sesh 選択）
#   tmux-jump-waiting  : 承認待ちのペインへ移動（prefix + A。連打で古い順に巡回）
#
# home/claude-status/default.nix と home/tmux/default.nix の両方から
# `pkgs.callPackage ../claude-status/scripts.nix { tmux = config.programs.tmux.package; }`
# で呼ぶ（同じ引数なので同じストアパスになる）。
{
  writeShellApplication,
  jq,
  tmux,
  coreutils,
  util-linux,
  sesh,
  fzf,
  zsh,
}:

{
  claude-status-hook = writeShellApplication {
    name = "claude-status-hook";
    runtimeInputs = [ jq tmux coreutils util-linux ];
    text = builtins.readFile ./claude-status-hook.sh;
  };

  tmux-agent-status = writeShellApplication {
    name = "tmux-agent-status";
    runtimeInputs = [ jq tmux coreutils ];
    text = builtins.readFile ./tmux-agent-status.sh;
  };

  tmux-entry = writeShellApplication {
    name = "tmux-entry";
    runtimeInputs = [ tmux sesh fzf zsh ];
    text = builtins.readFile ./tmux-entry.sh;
  };

  tmux-jump-waiting = writeShellApplication {
    name = "tmux-jump-waiting";
    runtimeInputs = [ jq tmux coreutils ];
    text = builtins.readFile ./tmux-jump-waiting.sh;
  };
}
