# Edit this configuration file to define what should be installed on your system. Help is available in the configuration.nix(5) man page, on https://search.nixos.org/options and in the NixOS manual (`nixos-help`).

# NixOS-WSL specific options are documented on the NixOS-WSL repository: https://github.com/nix-community/NixOS-WSL

{ config, lib, pkgs, ... }:

{
  # WSL用設定
  wsl = {
    enable = true;
    defaultUser = "nixos";
    useWindowsDriver = true;

    wslConf = {
      automount = {
        enabled = true;
        mountFsTab = true;
        options = "metadata,umask=022,fmask=011";
      };
    };

    interop = {
      # Windows の .exe 実行用の binfmt 登録（WSLInterop）は WSL 側（WSL2 では VM 起動時の mini_init）が行う。
      # true にすると NixOS からも同じ登録をしようとして boot.binfmt.registrations が生え、
      # systemd-binfmt が組み込まれる。WSL が保護している binfmt_misc への書き込みに失敗して
      # ユニットが failed になるため、NixOS-WSL の既定どおり false（既存の登録を使う）にする。
      # boot.binfmt.emulatedSystems 等を足す場合は true が必要（NixOS-WSL が warning で知らせる）。
      register = false;
      includePath = true;
    };
  };

  # ===== ユーザー定義 =====
  users.users.nixos = {
    isNormalUser = true;
    extraGroups = [ "docker" ];
    shell = pkgs.zsh;
  };

  programs.zsh = {
    enable = true;
    # ohMyZsh設定はhome-managerで管理
  };

  # Nix実験的機能の有効化
  nix.settings.experimental-features = [ "nix-command" "flakes" ];

  # タイムゾーン設定
  time.timeZone = "Asia/Tokyo";

  # ロケール設定
  i18n.defaultLocale = "ja_JP.UTF-8";

  # Docker有効化
  virtualisation.docker.enable = true;

  # Unfreeパッケージ許可
  nixpkgs.config.allowUnfree = true;
}
