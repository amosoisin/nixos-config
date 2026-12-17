{ ... }:

{
  # ===== sesh（tmux セッションマネージャ） =====
  programs.sesh = {
    enable = true;                 # package の既定は pkgs.sesh
    enableAlias = true;            # zsh エイリアス `s`（tmux 外でも sesh 選択）
    enableTmuxIntegration = true;  # tmux に fzf ポップアップのキーバインドを追加
    tmuxKey = "T";                 # 既定 "s" は choose-tree（prefix + s）を潰すため変更
    icons = true;                  # Nerd Font 前提

    # ~/.config/sesh/sesh.toml として生成（HM が home.file で管理）
    settings = {
      sort_order = [ "tmux" "config" "zoxide" ];
      default_session = {
        # startup_command は置かない（zoxide 経由の任意ディレクトリで claude を起動しない）
        preview_command = "eza --all --git --icons --color=always {}";
      };
      wildcard = [
        {
          # ~/projects 直下のプロジェクトだけ、セッション新規作成時に claude を自動起動
          pattern = "~/projects/*";
          startup_command = "claude";
          preview_command = "eza --all --git --icons --color=always {}";
        }
      ];
    };
  };

  # programs.sesh の tmux 連携が要求する（assertion）
  programs.fzf.tmux.enableShellIntegration = true;
}
