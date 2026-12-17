# local/ — マシン固有の設定（proxy）

会社PCと自宅PCで同じ構成を使い回すため、proxy の**値**はリポジトリ外のファイルにだけ置き、
リポジトリには「あれば読み込む仕組み」だけを入れている。

> **注意：proxy の値そのもの（ホスト名・ポート・認証情報など）は絶対にコミットしないこと。**
> このディレクトリには README 以外を置かない（`.gitignore` で `local/*` と `proxy.env` は除外済み）。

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
