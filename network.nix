{ config, lib, pkgs, ... }:

let
  # proxy の値を置くファイル（会社PCのみ。リポジトリ外・root 所有）。
  # root:users 0640 で置き、nix-daemon（root）とユーザーのシェル（home/zsh/proxy.zsh）の
  # 両方がこの1ファイルを読む。ユーザーは読めるが書き換えられない。
  # 詳細は local/README.md を参照。パスを変えるときは home/zsh/proxy.zsh も合わせること。
  proxyEnvFile = "/etc/nixos-local/proxy.env";
in
{
  # nix-daemon の proxy（会社PCのみ）
  # 先頭の "-" によりファイルが無い環境（自宅PC）では無視される。
  systemd.services.nix-daemon.serviceConfig.EnvironmentFile = "-${proxyEnvFile}";
}
