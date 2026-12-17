# local/ — マシン固有の設定（proxy）

会社PCと自宅PCで同じ構成を使い回すため、proxy の**値**はリポジトリ外のファイルにだけ置き、
リポジトリには「あれば読み込む仕組み」だけを入れている。

> **注意：proxy の値そのもの（ホスト名・ポート・認証情報など）は絶対にコミットしないこと。**
> このディレクトリには README 以外を置かない（`.gitignore` で `local/*` と `proxy.env` は除外済み）。

## 実ファイルの置き場所と形式

- 場所：`~/.config/local/proxy.env`（= `/home/nixos/.config/local/proxy.env`。リポジトリの外）
- 形式：systemd の `EnvironmentFile` と同じ `KEY=VALUE`（1行1変数、`export` は書かない、値はクォート不要）

```
http_proxy=http://proxy.example.com:8080
https_proxy=http://proxy.example.com:8080
HTTP_PROXY=http://proxy.example.com:8080
HTTPS_PROXY=http://proxy.example.com:8080
no_proxy=localhost,127.0.0.1
```

（上記は形式の例示。`proxy.example.com:8080` はダミー）

このファイルを読むのは次の2か所：

| 読み込み元 | 設定場所 | 効果 |
| --- | --- | --- |
| zsh 起動時（`set -a` で source） | `home/zsh/proxy.zsh` | git / curl / npm などユーザーコマンドが proxy を使う |
| nix-daemon（`EnvironmentFile=-...`） | `network.nix` | 一般ユーザーの `nix build` / `nix shell` など、daemon が行うダウンロードが proxy を通る |

zsh と systemd の両方で読むため、両者で解釈が変わらない単純な `KEY=VALUE` だけを書くこと
（変数展開・コマンド置換・`export`・行末コメントは使わない）。

## 会社PCでの初回手順

1. ファイルを作って値を書く
   ```sh
   mkdir -p ~/.config/local
   $EDITOR ~/.config/local/proxy.env   # 上の形式で実際の proxy を書く
   chmod 600 ~/.config/local/proxy.env
   ```
2. 現在のシェルに読み込む（rebuild 自体が初回から proxy を必要とするため）
   ```sh
   set -a; source ~/.config/local/proxy.env; set +a
   ```
3. rebuild（`-E` で手順 2 の proxy 変数を root 側に引き継ぐ）
   ```sh
   sudo -E nixos-rebuild switch --flake .#nixos
   ```
   これで nix-daemon のユニットに `EnvironmentFile` が入り、以後 daemon 経由のダウンロードも proxy を通る。
4. 新しいシェルを開き、`env | grep -i proxy` で反映を確認する

補足：`sudo nixos-rebuild` は root で動き、root の nix は daemon を経由せずストアを直接扱うため、
ダウンロードは daemon ではなく実行したプロセス自身の環境変数を使う。sudo は既定で環境変数を引き継がないので、
**会社PCでの rebuild は毎回 `sudo -E nixos-rebuild ...` とする**（zsh が proxy.env を読み込み済みなので追加作業は不要）。

値を変更したときは、シェルは開き直し、daemon は `sudo systemctl restart nix-daemon` で反映される。

## 自宅PC

何もしなくてよい。`~/.config/local/proxy.env` が無ければ、zsh は読み込みをスキップし、
nix-daemon も `EnvironmentFile` の先頭 `-` により無視する。
