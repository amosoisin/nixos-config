{ config, pkgs, ... }:

{
  programs.git = {
    enable = true;

    includes = [
      { path = "~/.gitconfig-user"; }
    ];

    settings = {
      core = {
        editor = "nvim";
        pager = "delta";
        quotepath = false;
      };

      interactive = {
        diffFilter = "delta --color-only";
      };

      delta = {
        navigate = true;
        dark = true;
        side-by-side = true;
        line-numbers = true;
      };

      merge = {
        conflictStyle = "zdiff3";
      };

      color = {
        ui = true;
      };

      http = {
        postBuffer = 157286400;
      };

      # 所有者チェック（CVE-2022-24765 対策）を外すのは Windows 側ドライブだけに限定する。
      # /mnt/c 配下（drvfs）のリポジトリで "dubious ownership" と判定される場合に備えたもの。
      # 末尾 /* は配下すべてに一致（git 2.46 以降）。他のドライブを使うならここに追加する。
      safe = {
        directory = [ "/mnt/c/*" ];
      };

      diff = {
        indentHeuristic = true;
      };

      alias = {
        s = "status";
        g = "log --oneline --decorate --graph --branches --tags --remotes";
        difff = "diff --word-diff";
        cm = "commit";
        sub = "submodule";
        for = "submodule foreach";
      };
    };
  };

  programs.git.ignores = [
    # OS
    ".DS_Store"
    "Thumbs.db"

    # Editors
    "*.swp"
    "*.swo"
    "*~"
    ".idea/"
    ".vscode/"
    "*.sublime-*"

    # Nix
    "result"
    "result-*"

    # Environment
    ".env"
    ".env.local"
    ".envrc"

    # Logs
    "*.log"

    # Dependencies
    "node_modules/"
    "__pycache__/"
    "*.pyc"
    ".venv/"
    "venv/"
    "target/"
  ];
}
