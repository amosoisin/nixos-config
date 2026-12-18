{ config, pkgs, ... }:

let
  scripts = pkgs.callPackage ./scripts.nix { tmux = config.programs.tmux.package; };
in
{
  # useUserPackages = true により /etc/profiles/per-user/nixos/bin/ に入る。
  # hooks の登録（~/.claude/settings.json）はこの固定パスを参照する（hooks-settings.json）。
  home.packages = [
    scripts.claude-status-hook
    scripts.tmux-agent-status
    scripts.tmux-entry
    scripts.tmux-jump-waiting
  ];
}
