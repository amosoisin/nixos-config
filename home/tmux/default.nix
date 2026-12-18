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

  # ペイン上部のタイトル帯（pane-border-format）。描画のたびに展開される。
  #   アクティブ  : mauve 地に crust 文字のペイン番号 + mauve 文字のラベル
  #   非アクティブ: surface0 地に overlay1 文字のペイン番号 + overlay1 文字のラベル
  #   末尾に @claude_state（hooks が書く状態）があれば、ステータスバーと同じ色分けで表示
  # #{?a,b,c} の中ではカンマが区切りになるため、#[...] のスタイルは空白区切りで書く。
  # 色は catppuccin のテーマ変数（@thm_*）を参照する（プラグインが読み込み時に定義する）。
  claudeStateColor =
    "#{?#{m:*承認待ち*,#{@claude_state}},#{@thm_yellow},"
    + "#{?#{m:*エラー*,#{@claude_state}},#{@thm_red},"
    + "#{?#{m:*作業中*,#{@claude_state}},#{@thm_green},#{@thm_fg}}}}";
  # ラベル：ペインのタイトル（Claude Code 等が書き換えたもの）。タイトルが実質未設定
  # （tmux 既定のホスト名か空）なら、実行中のコマンド名を出す
  paneTitleUnset =
    "#{||:#{==:#{pane_title},},#{||:#{==:#{pane_title},#{host}},#{==:#{pane_title},#{host_short}}}}";
  paneLabel = "#{?${paneTitleUnset},#{pane_current_command},#{pane_title}}";
  paneBorderFormat =
    "#{?pane_active,"
    + "#[fg=#{@thm_crust} bg=#{@thm_mauve} bold] #{pane_index} #[fg=#{@thm_mauve} bg=default nobold] ${paneLabel} "
    + ","
    + "#[fg=#{@thm_overlay_1} bg=#{@thm_surface_0}] #{pane_index} #[fg=#{@thm_overlay_1} bg=default] ${paneLabel} "
    + "}"
    + "#{?#{@claude_state},#[fg=${claudeStateColor}]#{@claude_state} ,}"
    + "#[default]";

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
          # ペイン枠線の色（catppuccin が読み込み時にこの値で pane-(active-)border-style を設定する）
          #   非アクティブ: surface1（淡い）
          #   アクティブ  : mauve。コピーモード中は yellow、synchronize-panes 中は red（全ペインに入力が飛ぶ警告）
          set -g @catppuccin_pane_border_style "fg=#{@thm_surface_1}"
          set -g @catppuccin_pane_active_border_style "##{?pane_in_mode,fg=#{@thm_yellow},##{?pane_synchronized,fg=#{@thm_red},fg=#{@thm_mauve}}}"
          # 標準モジュール date_time の書式（catppuccin 読み込み時にこの値でモジュールが作られる）。
          # 既定は年月日+時分。短く月/日 時:分 にする（status-interval 5 秒ごとに更新）
          set -g @catppuccin_date_time_text " %m/%d %H:%M"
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
          # Claude 状態（agents）・セッション名・日付時刻（date_time。Claude がいないときもバーが空にならないように）
          set -g status-right "#{E:@catppuccin_status_agents}#{E:@catppuccin_status_session}#{E:@catppuccin_status_date_time}"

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

      # ===== 承認待ちの Claude Code ペインへ移動（attention。連打で古い順に巡回） =====
      # prefix + a は synchronize-panes on で使用中のため A
      bind A run-shell "${claudeStatus.tmux-jump-waiting}/bin/tmux-jump-waiting '#{client_name}' '#{pane_id}'"

      # ===== ペインの枠線・タイトル帯 =====
      # 色は catppuccin のプラグイン設定（@catppuccin_pane_*）側で指定している。
      # 各ペインの上に帯を出す（その分ペインは 1 行狭くなる）
      set -wg pane-border-status top
      set -wg pane-border-format '${paneBorderFormat}'
      # 枠線を太線にする（tmux 3.2 以降）
      set -wg pane-border-lines heavy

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
