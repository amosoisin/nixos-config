# local/ — マシン固有の設定（proxy・ネットワークドライブ）

会社PCと自宅PCで同じ構成を使い回すため、proxy やネットワークドライブの**値**はリポジトリ外のファイルにだけ置き、
リポジトリには「あれば読み込む仕組み」だけを入れている。

| 値ファイル | 用途 | 節 |
| --- | --- | --- |
| `/etc/nixos-local/proxy.env` | proxy | 下の「proxy」以降 |
| `/etc/nixos-local/mount.env` | ネットワークドライブの drvfs マウント | 「ネットワークドライブのマウント」 |

> **注意：値そのもの（proxy のホスト名・ポート・認証情報、ドライブ構成など）は絶対にコミットしないこと。**
> このディレクトリには README 以外を置かない（`.gitignore` で `local/*`・`proxy.env`・`mount.env` は除外済み）。

# proxy

## 実ファイルの置き場所と形式

- 場所：`/etc/nixos-local/proxy.env`（リポジトリの外）
- 所有者・権限：`root:users`、`0640`
  - nix-daemon（root）が読むファイルなので、**一般ユーザーが書き換えられない場所・権限にする**
    （ユーザーが書けると、root で動く daemon の環境変数を自由に差し込めてしまうため）
  - ユーザー `nixos` は主グループ `users` 経由で読める（シェルが読み込むのに必要）。
    認証情報を含みうるので other には読ませない
- 形式：systemd の `EnvironmentFile` と同じ `KEY=VALUE`（1行1変数、`export` は書かない、値はクォート不要）

```
http_proxy=http://proxy.example.com:8080
https_proxy=http://proxy.example.com:8080
HTTP_PROXY=http://proxy.example.com:8080
HTTPS_PROXY=http://proxy.example.com:8080
no_proxy=localhost,127.0.0.1
NO_PROXY=localhost,127.0.0.1
```

（上記は形式の例示。`proxy.example.com:8080` はダミー）

このファイルを読むのは次の2か所：

| 読み込み元 | 設定場所 | 効果 |
| --- | --- | --- |
| 対話 zsh の起動時（`set -a` で source） | `home/zsh/proxy.zsh` | git / curl / npm などユーザーコマンドが proxy を使う |
| nix-daemon（`EnvironmentFile=-...`） | `network.nix` | 一般ユーザーの `nix build` / `nix shell` など、daemon が行うダウンロードが proxy を通る |

zsh と systemd の両方で読むため、両者で解釈が変わらない単純な `KEY=VALUE` だけを書くこと
（変数展開・コマンド置換・`export`・クォート・行末コメントは使わない。
値に `$` `&` `;` `#` 空白などを含む認証付き URL は、zsh と systemd で解釈がずれるので避ける）。

パスは `network.nix`（`proxyEnvFile`）と `home/zsh/proxy.zsh` の2か所に書いてある。変えるときは両方そろえること。

## rebuild の方法（会社PC）

`sudo nixos-rebuild` は root で動き、root の nix は daemon を経由せずストアを直接扱うため、
ダウンロードは daemon ではなく実行したプロセス自身の環境変数を使う。
sudo は既定で環境変数を引き継がないので、**proxy の変数だけを指定して引き継ぐ**：

```sh
sudo --preserve-env=http_proxy,https_proxy,HTTP_PROXY,HTTPS_PROXY,no_proxy,NO_PROXY \
  nixos-rebuild switch --flake .#nixos
```

- `sudo -E`（全環境変数の引き継ぎ）は使わない。`HOME` なども root に渡り、
  `~/.cache/nix` などに root 所有のファイルができて、以後ユーザーの nix が権限エラーになることがある
- `--preserve-env=<一覧>` は sudoers の SETENV が必要。この構成の wheel ルールには SETENV が付いている
- 自宅PCでは変数が未設定なだけなので、同じコマンドのままでも問題ない（普段どおり `sudo nixos-rebuild ...` でもよい）

## 会社PCでの初回手順

1. root 所有のファイルを作って値を書く
   ```sh
   sudo install -d -m 0755 -o root -g root /etc/nixos-local
   sudo install -m 0640 -o root -g users /dev/null /etc/nixos-local/proxy.env
   sudoedit /etc/nixos-local/proxy.env   # 上の形式で実際の proxy を書く
   ```
2. 現在のシェルに読み込む（rebuild 自体が初回から proxy を必要とするため）
   ```sh
   set -a; source /etc/nixos-local/proxy.env; set +a
   ```
3. rebuild（上の「rebuild の方法」のとおり proxy 変数だけを root に引き継ぐ）
   ```sh
   sudo --preserve-env=http_proxy,https_proxy,HTTP_PROXY,HTTPS_PROXY,no_proxy,NO_PROXY \
     nixos-rebuild switch --flake .#nixos
   ```
   これで nix-daemon のユニットに `EnvironmentFile` が入り、以後 daemon 経由のダウンロードも proxy を通る。
4. 新しいシェルを開き、`env | grep -i proxy` で反映を確認する

値を変更したときは `sudoedit /etc/nixos-local/proxy.env` で編集し、
シェルは開き直し、daemon は `sudo systemctl restart nix-daemon` で反映される。

### 旧配置（`~/.config/local/proxy.env`）からの移行

以前は `~/.config/local/proxy.env` に置いていた。この構成に更新したら移して、旧ファイルは消す：

```sh
sudo install -d -m 0755 -o root -g root /etc/nixos-local
sudo install -m 0640 -o root -g users ~/.config/local/proxy.env /etc/nixos-local/proxy.env
rm ~/.config/local/proxy.env
```

移行は rebuild の前に行う（新しい設定は旧ファイルを読まないため）。
rebuild 時点で開いているシェルには旧ファイルの値が読み込まれたままなので、
そのまま「rebuild の方法」のコマンドで rebuild できる。

## 自宅PC

何もしなくてよい。`/etc/nixos-local/proxy.env` が無ければ、zsh は読み込みをスキップし、
nix-daemon も `EnvironmentFile` の先頭 `-` により無視する。

# ネットワークドライブのマウント

Windows 側でネットワークドライブとして割り当てたドライブ文字（`Z:` など）を、
WSL 起動時に drvfs で `/mnt/<小文字>`（`Z:` → `/mnt/z`）にマウントする。
認証は Windows 側の資格情報に任せ、WSL 側にはパスワード等を一切持たない。

仕組みは `mount.nix` の systemd サービス `drvfs-network-mount`（oneshot）：

- `/etc/nixos-local/mount.env` があるときだけ動く（`ConditionPathExists`）
- 書かれたドライブ文字ごとに、未マウントなら `mount.drvfs '<文字>:' /mnt/<文字> -o <オプション>` を実行する
  （`mount -t drvfs` と同じ処理。実体は WSL の `/init`）
- Windows 側の割り当てが WSL 起動直後に間に合わない場合に備え、3 秒おきに最大 10 回（約 30 秒）リトライする
- 失敗したドライブがあるとサービスは failed になり、理由は journal に残る

## 値ファイルの置き場所と形式

- 場所：`/etc/nixos-local/mount.env`（リポジトリの外）
- 所有者・権限：`root:root`、`0644`（root で動くサービスだけが読む。秘密情報は含まないので読み取りは制限しない。
  ユーザーが書き換えられないことが重要）
- 形式：systemd の `EnvironmentFile` と同じ `KEY=VALUE`（1行1変数、`export`・クォート・行末コメントは書かない）

| キー | 必須 | 内容 |
| --- | --- | --- |
| `DRVFS_DRIVES` | ○ | マウントするドライブ文字。1 文字の英字を空白かカンマ区切りで並べる（大文字小文字は問わない）。マウント先は `/mnt/<小文字>` 固定 |
| `DRVFS_OPTIONS` | – | マウントオプションを丸ごと上書きする。通常は書かない |

```
DRVFS_DRIVES=Z
```

複数のとき：

```
DRVFS_DRIVES=Y,Z
```

（上記は形式の例示。実際のドライブ文字は会社の割り当てに合わせる）

`DRVFS_OPTIONS` を書かない場合の既定値は `uid=<nixos の uid>,gid=<nixos の gid>,umask=022,fmask=011`。
これは `configuration.nix` の `wsl.wslConf.automount.options`（C: などの自動マウントのオプション）から
`metadata` だけを除き、所有者を `nixos` にしたもの（automount のオプションを変えれば追従する）。
`metadata`（Linux の権限を NTFS の拡張属性に保存する機能）はネットワーク共有では使えないことがあるため外している。

## 会社PCでの初回手順

1. Windows 側でドライブを割り当てる（エクスプローラーの「ネットワーク ドライブの割り当て」または `net use Z: \\server\share /persistent:yes`）。
   「サインイン時に再接続する」を有効にし、**管理者ではない通常のエクスプローラー／コマンドプロンプトから**割り当てる（下の「既知の注意点」参照）
2. 値ファイルを作る
   ```sh
   sudo install -d -m 0755 -o root -g root /etc/nixos-local
   sudo install -m 0644 -o root -g root /dev/null /etc/nixos-local/mount.env
   sudoedit /etc/nixos-local/mount.env   # DRVFS_DRIVES=Z のように書く
   ```
3. rebuild 済みでなければ rebuild する（proxy の節の「rebuild の方法」のとおり）
4. その場でマウントする（次回以降は WSL 起動時に自動で行われる）
   ```sh
   sudo systemctl start drvfs-network-mount
   ls /mnt/z
   ```

値を変えたときも `sudo systemctl start drvfs-network-mount` で再実行すればよい（マウント済みのドライブはスキップする）。
ドライブを外すときは `sudo umount /mnt/z` し、`mount.env` から文字を消す。

## 自宅PC

何もしなくてよい。`/etc/nixos-local/mount.env` が無ければサービスは起動条件を満たさず、何もしない
（`systemctl status drvfs-network-mount` には condition が満たされずスキップされた旨が出る）。

## うまくいかないとき

1. **journal を見る**：`journalctl -b -u drvfs-network-mount`
   - 各リトライの失敗理由（`mount.drvfs` のエラー出力）と、最終的に失敗したドライブ文字が出る
   - `DRVFS_DRIVES が空` → `mount.env` の書き方を確認
   - `ドライブ文字が不正` → 1 文字の英字以外が書かれている
2. **Windows 側の割り当て状態を確認する**（PowerShell または cmd で）
   - `net use` で、そのドライブ文字が `OK` になっているか（`Unavailable`／`Disconnected` だと WSL からは見えない）。
     エクスプローラーでドライブを一度開くと再接続されることが多い
   - 割り当てたのが管理者として実行したプロセスではないか
3. 再接続できたら `sudo systemctl start drvfs-network-mount` で再実行する

## 既知の注意点（drvfs × ネットワークドライブ）

- **ドライブ割り当てはログオンセッション単位で、管理者（昇格）と通常ユーザーで別扱い**。
  管理者として実行したコマンドプロンプトで `net use` した割り当ては、通常権限の WSL からは見えない（逆も同様）。
  WSL も、昇格したターミナルから起動したか通常のターミナルから起動したかで、Windows ドライブを見る権限が分かれる
  （WSL は昇格／非昇格で別のマウント名前空間を持つ）。
  **割り当ても WSL の起動も通常権限で行う**のが前提。管理者のターミナルから WSL を起動すると、マウントが見えない・失敗することがある
- **Windows のログオン時の再接続は非同期**。サインイン直後に WSL を起動すると、まだ `Unavailable` のことがある。
  リトライ（約 30 秒）で足りない場合は、Windows 側で再接続されてから `systemctl start` で再実行する
- **ファイル権限は Linux 側から変えられない**。`chmod` は効かず、見かけの権限は `umask`/`fmask` で決まる。
  実際のアクセス可否はサーバー側の ACL（Windows の資格情報）で決まる
- **WSL を再起動（`wsl --shutdown`）するとマウントは消える**。次回起動時にサービスが再びマウントする
- **ドライブ文字を使わない方法もある**：`mount -t drvfs '\\server\share' /mnt/share` で UNC パスを直接マウントできる
  （このリポジトリの仕組みはドライブ文字前提。UNC にしたくなったら `mount.nix` の拡張が必要）
