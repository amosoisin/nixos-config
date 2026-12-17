{ config, lib, pkgs, ... }:

{
  # proxy config
  networking = {
  };

  # nix-daemon の proxy（会社PCのみ）
  # 値はリポジトリ外の ~/.config/local/proxy.env（KEY=VALUE 形式）に置く。
  # 先頭の "-" によりファイルが無い環境（自宅PC）では無視される。
  # 詳細は local/README.md を参照。
  systemd.services.nix-daemon.serviceConfig.EnvironmentFile =
    "-/home/nixos/.config/local/proxy.env";
}
