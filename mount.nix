{ config, lib, pkgs, ... }:

let
  # ネットワークドライブのマウント設定（会社PCのみ。リポジトリ外・root 所有）。
  # 形式は local/README.md の「ネットワークドライブのマウント」を参照。
  mountEnvFile = "/etc/nixos-local/mount.env";

  # マウントしたファイルの所有者にするユーザー（WSL の既定ユーザー）
  user = config.wsl.defaultUser;

  # 既定のマウントオプション：WSL automount（configuration.nix の wsl.wslConf.automount.options）
  # から metadata だけを除いたもの。metadata は Linux の権限を NTFS の拡張属性に保存する機能で、
  # ネットワーク共有（SMB）では使えないことがあるため外す。uid/gid は実行時に付け足す。
  baseOptions = lib.concatStringsSep "," (
    lib.filter (o: o != "metadata" && o != "")
      (lib.splitString "," config.wsl.wslConf.automount.options)
  );

  # リトライ：Windows 側のドライブ割り当て（ログオン時の再接続）が WSL 起動直後に
  # 間に合わないことがあるため、3 秒おきに最大 10 回（約 30 秒）試す
  retryCount = 10;
  retryInterval = 3;

  drvfsNetworkMount = pkgs.writeShellApplication {
    name = "drvfs-network-mount";
    runtimeInputs = [ pkgs.coreutils pkgs.util-linux ];
    text = ''
      # 値は systemd の EnvironmentFile（${mountEnvFile}）から渡される
      drives="''${DRVFS_DRIVES:-}"
      drives="''${drives//,/ }"
      if [ -z "''${drives// /}" ]; then
        echo "DRVFS_DRIVES が空のため何もしない（${mountEnvFile} を確認）"
        exit 0
      fi

      # mount -t drvfs の実体は WSL の /init（argv[0] が mount.drvfs のとき drvfs をマウントする）。
      # NixOS-WSL では /sbin/mount.drvfs が残っている保証がないため、自前でリンクを作って直接呼ぶ。
      if [ ! -x /init ]; then
        echo "エラー: /init が無い（WSL 以外の環境？）" >&2
        exit 1
      fi
      helper="''${RUNTIME_DIRECTORY:?}/mount.drvfs"
      ln -sf /init "$helper"

      uid=$(id -u ${lib.escapeShellArg user})
      gid=$(id -g ${lib.escapeShellArg user})
      if [ -n "''${DRVFS_OPTIONS:-}" ]; then
        opts="$DRVFS_OPTIONS"
      else
        opts="uid=$uid,gid=$gid"${lib.optionalString (baseOptions != "") '',${lib.escapeShellArg baseOptions}''}
      fi

      read -r -a drive_list <<<"$drives"

      rc=0
      for d in "''${drive_list[@]}"; do
        if [[ ! "$d" =~ ^[A-Za-z]$ ]]; then
          echo "エラー: ドライブ文字が不正: '$d'（1 文字の英字で指定する）" >&2
          rc=1
          continue
        fi
        letter="''${d^^}"
        target="/mnt/''${d,,}"

        if mountpoint -q "$target"; then
          echo "$letter: は $target にマウント済み（スキップ）"
          continue
        fi
        mkdir -p "$target"

        ok=0
        for ((i = 1; i <= ${toString retryCount}; i++)); do
          if out=$("$helper" "$letter:" "$target" -o "$opts" 2>&1); then
            ok=1
            break
          fi
          echo "$letter: → $target のマウントに失敗（$i/${toString retryCount}回目）: $out" >&2
          if (( i < ${toString retryCount} )); then sleep ${toString retryInterval}; fi
        done

        if (( ok )); then
          echo "$letter: を $target にマウントした（options: $opts）"
        else
          echo "エラー: $letter: をマウントできなかった。Windows 側で $letter: が割り当て済み・接続済みか確認すること" >&2
          rc=1
        fi
      done
      exit "$rc"
    '';
  };
in
{
  # 会社PCのネットワークドライブ（Windows で割り当てたドライブ文字）を drvfs でマウントする。
  # 値ファイルが無い環境（自宅PC）では ConditionPathExists により何もしない。
  # 手動で再実行：sudo systemctl start drvfs-network-mount
  # ログ：journalctl -u drvfs-network-mount
  systemd.services.drvfs-network-mount = {
    description = "Mount Windows network drives via drvfs (from ${mountEnvFile})";
    wantedBy = [ "multi-user.target" ];
    after = [ "local-fs.target" ];
    unitConfig.ConditionPathExists = mountEnvFile;
    serviceConfig = {
      Type = "oneshot";
      EnvironmentFile = mountEnvFile;
      RuntimeDirectory = "drvfs-network-mount";
      ExecStart = lib.getExe drvfsNetworkMount;
      TimeoutStartSec = "5min";
    };
  };
}
