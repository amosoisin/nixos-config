{ config, pkgs, lib, inputs, ...}:

{
  imports = [
    ./git
    ./zsh
    ./tmux
    (import ./yazi { inherit config pkgs lib inputs; })
    ./starship
    ./nixvim
    ./sesh
    ./claude-status
  ];

  home.packages = with pkgs; [
    # ===== ビルドツール =====
    cmake
    gnumake
    ninja
    automake
    autoconf
    libtool
    pkg-config
    gettext

    # ===== コンパイラ・言語 =====
    gcc
    go
    nodejs_24
    python3
    python3Packages.pip
    luarocks

    # ===== Rust（ツールチェーン） =====
    rustup

    # ===== Rust製ツール =====
    ripgrep
    fd
    eza
    bat

    # ===== Go製ツール =====
    lazygit
    lazydocker

    # ===== CLI ユーティリティ =====
    curl
    wget
    unzip
    jq
    tree
    socat
    gnupg
    universal-ctags
    shellcheck
    iputils
    fping
    nettools

    # ===== Git関連 =====
    gh
    delta

    # ===== その他 =====
    squashfsTools
    zip
    trash-cli
    openssl
    btop
    claude-code

    # ==== WSL関連 ====
    wsl-open
  ];

  home.stateVersion = "26.05";
  programs.home-manager.enable = true;

  # ===== 環境変数 =====
  home.sessionVariables = {
    LANG = "ja_JP.UTF-8";
  };

  # ===== fzf設定 =====
  programs.fzf = {
    enable = true;
    enableZshIntegration = true;
    defaultOptions = [ "--tmux" ];
  };

  # ===== zoxide設定 =====
  programs.zoxide = {
    enable = true;
    enableZshIntegration = true;
    options = [
      "--cmd cd"
    ];
  };

  # ===== bat設定 =====
  programs.bat = {
    enable = true;
  };

  # ===== eza設定 =====
  programs.eza = {
    enable = true;
    enableZshIntegration = true;
    icons = "auto";
  };

  programs.direnv = {
    enable = true;
    enableZshIntegration = true;
    nix-direnv.enable = true;
  };
}
