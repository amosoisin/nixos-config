{ config, pkgs, lib, ... }:

let
  # Claude Code 状態表示スクリプト（home/claude-status と同じパッケージ）
  claudeStatus = pkgs.callPackage ../claude-status/scripts.nix { tmux = config.programs.tmux.package; };

  # choose-tree（prefix + s）の表示形式。hooks が書く pane オプション @claude_state を各行に添える
  #   pane   : コマンド名 + 状態
  #   window : Window 名 + その Window 内の全 pane の状態
  #   session: Window 数 + そのセッション内の全 pane の状態
  claudeState = "#{?#{@claude_state}, #{@claude_state},}";
  chooseTreeFormat =
    "#{?pane_format,"
    + "#{pane_current_command}#{?pane_active,*,}${claudeState}"
    + ",#{?window_format,"
    + "#{window_name}#{window_flags}#{P:${claudeState}}"
    + ","
    + "#{session_windows} windows#{?session_attached, (attached),}#{W:#{P:${claudeState}}}"
    + "}}";

  # catppuccin カスタムモジュール agents（@catppuccin_status_agents を定義）。
  # tmux は設定ファイル全体をパースしてから実行するため、%hidden MODULE_NAME を
  # tmux.conf 本体に書くと catppuccin 読み込み時の MODULE_NAME に上書きされる。
  # catppuccin 同梱モジュールと同じく別ファイルにして source する。
  agentsModule = pkgs.writeText "catppuccin-agents.conf" ''
    %hidden MODULE_NAME="agents"
    set -g @catppuccin_agents_icon "󰚩 "
    set -g @catppuccin_agents_color "#{E:@thm_mauve}"
    set -g @catppuccin_agents_text " #(${claudeStatus.tmux-agent-status}/bin/tmux-agent-status)"
    source -F "${pkgs.tmuxPlugins.catppuccin}/share/tmux-plugins/catppuccin/utils/status_module.conf"
  '';
in
{
  # ===== tmux設定 =====
  programs.tmux = {
    enable = true;
    shell = "${pkgs.zsh}/bin/zsh";
    shortcut = "b";
    terminal = "tmux-256color";
    keyMode = "vi";
    baseIndex = 1;
    mouse = true;
    escapeTime = 0;
    # 設定読み込み時にセッションを作らない（tmux-entry の「セッションが無ければ sesh 選択」を壊さないため）
    newSession = false;
    historyLimit = 100000;
    aggressiveResize = true;

    # Force tmux to use /tmp for sockets (WSL2 compat)
    secureSocket = false;

    # plugins（順序が仕様：status-right を確定させてから continuum を最後に読み込む）
    plugins = with pkgs.tmuxPlugins; [
      sensible
      yank
      pain-control
      {
        plugin = catppuccin;
        extraConfig = ''
          set -g @catppuccin_flavor "macchiato"
          set -g @catppuccin_window_status_style "rounded"
          # Claude Code が端末タイトル（#T）を書き換えるため、Window 名（スラッグ）を表示する
          set -g @catppuccin_window_text " #W"
          set -g @catppuccin_window_current_text " #W"
        '';
      }
      resurrect
      {
        # 必ず最後：status-right を確定させてから continuum に自動保存フックを差し込ませる
        # （continuum 読み込み後に status-right を set し直すと自動保存が止まる）
        plugin = continuum;
        extraConfig = ''
          # --- Claude Code 状態モジュール（catppuccin カスタムモジュール agents） ---
          source -F "${agentsModule}"

          set -g status-interval 5
          set -g status-left ""
          set -g status-left-length 50
          set -g status-right-length 200
          set -g status-right "#{E:@catppuccin_status_agents}#{E:@catppuccin_status_session}"

          # --- continuum ---
          set -g @continuum-save-interval "15"
          # @continuum-restore は設定しない（自動復元しない。復元は prefix + Ctrl-r で手動）
        '';
      }
    ];
    extraConfig = ''
      # ===== 色設定 =====
      set -g terminal-overrides 'xterm:colors=256'
      set-option -ga terminal-overrides ',xterm-256color:Tc'

      # ===== クリップボード（OSC52） =====
      set -s set-clipboard on

      # ===== セッション =====
      # セッションを閉じても detach せず別セッションへ移る
      set -g detach-on-destroy off

      # ===== resurrect =====
      # 手動復元（prefix + Ctrl-r）時に claude を --continue で再開する
      set -g @resurrect-processes '"~claude->claude --continue"'

      # ===== セッション一覧（choose-tree）に Claude Code の状態を表示 =====
      bind s choose-tree -Zs -F '${chooseTreeFormat}'

      # ===== シンクロペイン =====
      # トグル
      bind S set-window-option synchronize-panes
      # 開始・終了を別キーに登録
      bind a set-window-option synchronize-panes on
      bind b set-window-option synchronize-panes off

      # ==== ポップアップウインドウ ====
      bind P display-popup -E -h 95% -w 95% -d "#{pane_current_path}" "zsh"
      bind L display-popup -E -h 95% -w 95% -d "#{pane_current_path}" "pwd -P | grep -q /mnt/c && lazygit.exe || lazygit"
    '';
  };
}
