{ config, pkgs, ... }:

{
  # ===== Zsh設定 =====
  programs.zsh = {
    enable = true;
    enableCompletion = true;
    autosuggestion.enable = true;
    syntaxHighlighting.enable = true;

    # ログイン時の初期化
    initContent = ''
      # Git ユーザー設定の自動生成（存在しない場合のみ）
      if [ ! -f ~/.gitconfig-user ] && [ -t 0 ]; then
          echo "Git ユーザー設定が見つかりません。設定を作成します。"
          echo ""
          printf "Git user.name を入力してください: "
          read git_user_name
          printf "Git user.email を入力してください: "
          read git_user_email
          cat > ~/.gitconfig-user << EOF
      [user]
          name = $git_user_name
          email = $git_user_email
      EOF
          echo ""
          echo "~/.gitconfig-user を作成しました。"
          echo ""
      fi

      PATH=$PATH:/home/nixos/.local/bin/
    '';

    shellAliases = {
      y = "yazi-launch";
      yazi = "yazi-launch";
    };

    plugins = [
      {
        name = "you-should-use";
        src = pkgs.zsh-you-should-use;
        file = "share/zsh/plugins/you-should-use/you-should-use.plugin.zsh";
      }
      {
        name = "fzf-tab";
        src = pkgs.zsh-fzf-tab;
        file = "share/fzf-tab/fzf-tab.plugin.zsh";
      }
      {
        name = "forgit";
        src = pkgs.zsh-forgit;
        file = "share/zsh/zsh-forgit/forgit.plugin.zsh";
      }
      # zsh-autosuggestions / zsh-syntax-highlighting は上の autosuggestion.enable /
      # syntaxHighlighting.enable で読み込む（plugins に書くと二重定義になる）
      {
        name = "proxy";
        src = ./.;
        file = "proxy.zsh";
      }
      {
        name = "yazi";
        src = ./.;
        file = "yazi.zsh";
      }
      {
        name = "wsl";
        src = ./.;
        file = "wsl.zsh";
      }
      {
        name = "claude";
        src = ./.;
        file = "claude.zsh";
      }
    ];
  };

  # zsh-completions は補完関数（share/zsh/site-functions/_*）だけのパッケージで .plugin.zsh を持たない。
  # home.packages に入れると、ユーザープロファイルの share/zsh/site-functions 経由で
  # home-manager の fpath（enableCompletion）に乗り、compinit で読み込まれる。
  home.packages = [ pkgs.zsh-completions ];
}
