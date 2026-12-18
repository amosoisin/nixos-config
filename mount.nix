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
      #   DRVFS_MOUNTS : <文字>=<絶対パス> をカンマ区切り（マウント先を指定）
      #   DRVFS_DRIVES : 文字を空白/カンマ区切り（マウント先は /mnt/<小文字>）
      # 同じ文字が両方にあれば DRVFS_MOUNTS を優先する。

      rc=0
      err() {
        echo "エラー: $*" >&2
        rc=1
      }
      trim() {
        local s="$1"
        s="''${s#"''${s%%[![:space:]]*}"}"
        s="''${s%"''${s##*[![:space:]]}"}"
        printf '%s' "$s"
      }
      valid_letter() {
        [[ "$1" =~ ^[A-Za-z]$ ]]
      }

      # マウント対象（文字とマウント先の組）
      letters=()
      targets=()
      has_letter() {
        local l
        for l in "''${letters[@]}"; do
          [ "$l" = "$1" ] && return 0
        done
        return 1
      }

      # --- DRVFS_MOUNTS ---
      IFS=',' read -r -a mount_entries <<<"''${DRVFS_MOUNTS:-}"
      for raw in "''${mount_entries[@]}"; do
        entry=$(trim "$raw")
        [ -n "$entry" ] || continue
        if [[ "$entry" != *=* ]]; then
          err "DRVFS_MOUNTS の指定が不正: '$entry'（<文字>=<絶対パス> の形で書く）"
          continue
        fi
        d=$(trim "''${entry%%=*}")
        p=$(trim "''${entry#*=}")
        if ! valid_letter "$d"; then
          err "DRVFS_MOUNTS のドライブ文字が不正: '$d'（1 文字の英字で指定する）: '$entry'"
          continue
        fi
        # 末尾の / を取り除く（"/" 単体は下で弾く）
        while [[ "$p" == */ && "$p" != / ]]; do p="''${p%/}"; done
        if [[ "$p" != /* ]]; then
          err "DRVFS_MOUNTS のマウント先が絶対パスでない: '$p': '$entry'"
          continue
        fi
        if [ "$p" = / ] || [[ "$p" =~ (^|/)\.\.?(/|$) ]] || [[ "$p" == *[[:space:]]* ]]; then
          err "DRVFS_MOUNTS のマウント先が不正: '$p'（/ そのもの・. や .. を含むパス・空白を含むパスは不可）: '$entry'"
          continue
        fi
        letter="''${d^^}"
        if has_letter "$letter"; then
          err "DRVFS_MOUNTS で $letter: が重複している: '$entry'（最初の指定だけを使う）"
          continue
        fi
        letters+=("$letter")
        targets+=("$p")
      done

      # --- DRVFS_DRIVES（マウント先は規則どおり /mnt/<小文字>）---
      drives="''${DRVFS_DRIVES:-}"
      read -r -a drive_list <<<"''${drives//,/ }"
      for d in "''${drive_list[@]}"; do
        if ! valid_letter "$d"; then
          err "DRVFS_DRIVES のドライブ文字が不正: '$d'（1 文字の英字で指定する）"
          continue
        fi
        letter="''${d^^}"
        if has_letter "$letter"; then
          echo "$letter: は DRVFS_MOUNTS の指定を優先する（DRVFS_DRIVES の $letter は無視）"
          continue
        fi
        letters+=("$letter")
        targets+=("/mnt/''${d,,}")
      done

      if [ "''${#letters[@]}" -eq 0 ]; then
        if (( rc )); then
          echo "エラー: 有効なマウント指定が無い（${mountEnvFile} を確認）" >&2
        else
          echo "DRVFS_MOUNTS / DRVFS_DRIVES が空のため何もしない（${mountEnvFile} を確認）"
        fi
        exit "$rc"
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

      for idx in "''${!letters[@]}"; do
        letter="''${letters[$idx]}"
        target="''${targets[$idx]}"

        if mountpoint -q "$target"; then
          echo "$letter: → $target はマウント済み（スキップ）"
          continue
        fi
        if [ -e "$target" ] && [ ! -d "$target" ]; then
          err "$letter: のマウント先 $target はディレクトリではない"
          continue
        fi
        if ! mkdir -p "$target"; then
          err "$letter: のマウント先 $target を作れない"
          continue
        fi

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
          err "$letter: を $target にマウントできなかった。Windows 側で $letter: が割り当て済み・接続済みか確認すること"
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
