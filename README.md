# nixos-config

NixOS-WSL + home-manager による個人の開発環境構成（flake）。
**会社PCと自宅PCで同じ flake を使う**。マシンごとに違う値だけをリポジトリの外に置き、それ以外は共通にしている。

- ベース：nixpkgs / home-manager / NixOS-WSL いずれも 26.05 系、`x86_64-linux`
- ホスト名（flake 出力）：`nixosConfigurations.nixos`
- ユーザー：`nixos`（NixOS-WSL の `wsl.defaultUser`）
- home-manager は NixOS モジュールとして組み込み（`useGlobalPkgs = true` / `useUserPackages = true`）

マシン固有の設定（会社の proxy・ネットワークドライブ）の詳細は [local/README.md](local/README.md) を参照。

---

## 設計方針

### 1. 会社と自宅で同じ flake を使う

マシンごとに構成を分岐させず、`nixosConfigurations.nixos` を両方で rebuild する。
違いは「repo 外の値ファイルがあるかどうか」だけで表現し、ファイルが無い自宅PCでは該当機能が何もしない。

### 2. マシン固有の値は repo に入れない（`/etc/nixos-local/`）

proxy のホスト名やネットワークドライブの構成などは、リポジトリにも Nix ストアにも入れない。
値は **repo 外の root 所有ファイル** に置き、リポジトリには「あれば読み込む仕組み」だけを入れる。

| 値ファイル | 読み込む側 | 「無いとき何もしない」仕組み |
| --- | --- | --- |
| `/etc/nixos-local/proxy.env` | nix-daemon（`network.nix`）、対話 zsh（`home/zsh/proxy.zsh`） | systemd `EnvironmentFile=-…`（先頭の `-` で無視）／zsh は `[[ -r … ]]` で判定 |
| `/etc/nixos-local/mount.env` | systemd サービス `drvfs-network-mount`（`mount.nix`） | `ConditionPathExists=` で起動条件を満たさずスキップ |

- 形式はどちらも systemd の `EnvironmentFile` と同じ `KEY=VALUE`
- root 所有にするのは、root で動く daemon／サービスが読むファイルを一般ユーザーが書き換えられないようにするため
- `.gitignore` に `proxy.env`・`mount.env` 等を入れてあるが、これは誤ってコピーしたときの保険（実ファイルは repo の外）

形式・権限・初回手順は [local/README.md](local/README.md) にまとめてある。

### 3. 構成の地図

#### flake の input

| input | 追従先 | 役割 |
| --- | --- | --- |
| `nixpkgs` | `nixos-26.05` | パッケージ・NixOS モジュール本体 |
| `nixos-wsl` | `release-26.05` | WSL 用 NixOS モジュール（`wsl.*`） |
| `home-manager` | `release-26.05` | ユーザー環境（`home/` 以下）。`nixpkgs` を follows |
| `nixvim` | `nixos-26.05` | Neovim を Nix で構成（`home/nixvim`）。`nixpkgs` を follows |
| `claude-code` | `sadjow/claude-code-nix`（main） | Claude Code の community flake。overlay で `pkgs.claude-code` を差し替え。`nixpkgs` を follows |
| `agenix` | `ryantm/agenix` | モジュールと CLI（`agenix`）を導入済み。現時点で `age.secrets` は未定義 |
| `yamb-yazi` | `h-hg/yamb.yazi`（non-flake） | yazi のブックマークプラグイン（nixpkgs に無いため input で取得） |

版はすべて `flake.lock` で固定している。

#### NixOS 側（`flake.nix` の `modules`）

| ファイル | 内容 |
| --- | --- |
| `configuration.nix` | WSL 設定（`wsl.*`：既定ユーザー、Windows ドライバ、automount、interop）、ユーザー `nixos`（zsh、docker グループ）、flakes 有効化、タイムゾーン・ロケール、Docker、unfree 許可 |
| `network.nix` | nix-daemon に `/etc/nixos-local/proxy.env` を `EnvironmentFile` として読ませる |
| `mount.nix` | `/etc/nixos-local/mount.env` に従い、Windows のネットワークドライブを drvfs でマウントする oneshot サービス `drvfs-network-mount` |
| `flake.nix` 内のインライン | claude-code の overlay、agenix、`system.stateVersion`、home-manager の組み込み |

#### home 側（`home/default.nix` が import）

| ディレクトリ | 内容 |
| --- | --- |
| `home/default.nix` | 共通パッケージ（ビルドツール、言語、CLI、`gh`、`claude-code` など）、fzf・zoxide（`cd` を置き換え）・bat・eza・direnv（nix-direnv） |
| `home/git` | git 設定。ユーザー名・メールは repo に置かず `~/.gitconfig-user` を include（初回の対話 zsh で作成を促される） |
| `home/zsh` | zsh 本体、プラグイン、`*.zsh`（下表） |
| `home/tmux` | tmux（prefix は `C-b`）、catppuccin、resurrect/continuum、Claude Code 状態のステータス表示と choose-tree 表示 |
| `home/sesh` | tmux セッションマネージャ sesh（`prefix + T`、エイリアス `s`） |
| `home/claude-status` | Claude Code 状態表示・起動ランチャーのスクリプト（`claude-status-hook` / `tmux-agent-status` / `tmux-entry` / `tmux-jump-waiting`）と hooks 設定の雛形 |
| `home/yazi` | yazi（公式プラグインは nixpkgs の `yaziPlugins`、yamb は input） |
| `home/nixvim` | Neovim（LSP、補完、telescope、treesitter など） |
| `home/starship` | プロンプト（catppuccin macchiato） |

`home/zsh/` の補助スクリプト（HM の zsh プラグインとして読み込み）：

| ファイル | 内容 |
| --- | --- |
| `proxy.zsh` | `/etc/nixos-local/proxy.env` があれば読み込んで export |
| `claude.zsh` | `ctask` / `tab` 関数（後述） |
| `wsl.zsh` | `/mnt/*` 配下では `git`・`lazygit` を Windows 側の `.exe` で実行するラッパー |
| `yazi.zsh` | `yazi-launch`（終了時のディレクトリに cd。`Ctrl-e` と エイリアス `y`/`yazi`） |
| `p10k.zsh` | どこからも読み込んでいない（プロンプトは starship） |

### 4. Claude Code まわり

#### パッケージ：community flake への差し替え

`flake.nix` で `nixpkgs.overlays = [ claude-code.overlays.default ]` を当て、`pkgs.claude-code` を
`sadjow/claude-code-nix` 版に差し替えている。`useGlobalPkgs = true` なので home 側の `home.packages` の
`claude-code` にもそのまま効く。版は `flake.lock` で固定され、更新は `nix flake update claude-code` で行う。

#### 状態表示：hooks → 状態ファイル → tmux

```
Claude Code hooks ──> claude-status-hook ──┬─> ~/.cache/claude-status/<pane>.json ──> tmux-agent-status ──> status-right（セッション単位に集約）
（~/.claude/settings.json）                 └─> pane オプション @claude_state ─────────────────────────────> choose-tree（prefix + s）の各行
```

- `claude-status-hook`：hooks から呼ばれ、イベントに応じて pane ごとの状態を更新する（tmux 外では何もしない）

  | 状態 | 主なきっかけ（hook イベント） | 表示 |
  | --- | --- | --- |
  | 作業中 | `UserPromptSubmit` / `PreToolUse` / `PostToolUse` / `PermissionDenied`（許可を拒否したとき） | `●作業中`（サブエージェント稼働中は `(サブN)`。`Stop` / `StopFailure` / `Interrupt` で 0 に戻る） |
  | 承認待ち | `PermissionRequest`、`Notification`（permission_prompt 等） | `●承認待ち` |
  | 完了 | `Stop` | `●完了` |
  | エラー | `StopFailure` | `●エラー` |
  | idle | `SessionStart` / `Interrupt` | 表示しない |

- `tmux-agent-status`：status-right の catppuccin カスタムモジュール `agents` から 5 秒ごとに呼ばれ、
  全セッションの状態を **セッション単位** に集約して表示する（優先度：承認待ち > エラー > 完了 > 作業中）。
  作業中のまま 30 分更新が無いものは `●作業中?` と表示（`CLAUDE_STATUS_STALE_SEC` で秒数を変更可）。
  消えた pane・別の tmux サーバーの状態ファイルは自動で削除する
- hooks の登録は **自動ではない**。`home/claude-status/hooks-settings.json` を `~/.claude/settings.json` に手でマージする（後述）。
  スクリプトは `/etc/profiles/per-user/nixos/bin/` の固定パスで参照している

#### 起動フロー：Alacritty → tmux-entry → sesh

```
Alacritty（wsl.exe -d NixOS -e zsh -lc tmux-entry）
  └─ tmux-entry
       ├─ tmux セッションがある → 直近のセッションに attach
       └─ 無い → sesh の選択画面（fzf）
              ├─ 選んだ → sesh connect（~/projects/* の新規セッションなら claude を自動起動）
              └─ Esc → tmux 外の zsh
```

Alacritty 側の設定（起動コマンド）はこのリポジトリには含まれていない。

#### ctask：タスクごとの Window で claude を起動

`ctask <スラッグ> [claude の追加引数...]` で、カレントディレクトリにスラッグ名の tmux Window を作り、
`claude -n <スラッグ>` を起動する（tmux 内でのみ使用可。スラッグは小文字英数とハイフン）。
Claude Code は端末タイトルを書き換えるため、ステータスバーの Window 表示は Window 名（＝スラッグ）にしてある。

```sh
ctask auth-refactor                      # Window「auth-refactor」で claude -n auth-refactor
ctask auth-refactor -w auth-refactor     # 同一リポジトリで並列作業するとき（git worktree）
```

Claude を使わない作業には、同じ規則で Window を作るだけの `tab <スラッグ>` を使う（素のシェルが開くだけ）。

---

## 使い方

### rebuild

クローンしたディレクトリで：

```sh
# 自宅PC（通常）
sudo nixos-rebuild switch --flake .#nixos

# 会社PC（proxy 環境）
sudo --preserve-env=http_proxy,https_proxy,HTTP_PROXY,HTTPS_PROXY,no_proxy,NO_PROXY \
  nixos-rebuild switch --flake .#nixos
```

会社PCで `--preserve-env` が必要なのは、`sudo` が既定で環境変数を引き継がず、root で動く `nixos-rebuild`（root の nix は daemon を経由しない）が
proxy を知らないままダウンロードしようとするため。`sudo -E` は `HOME` なども渡してしまうので使わない（詳細は [local/README.md](local/README.md)）。

評価だけ確かめたいときは `nix flake check`。

### 初回セットアップ

1. **clone**：NixOS-WSL 上で任意の場所にクローンする（git が無ければ `nix-shell -p git` などで用意する）
2. **flake.lock の扱い**：コミット済みの `flake.lock` をそのまま使う（版を固定するため）。
   input を更新するときだけ `nix flake update [input名]` を実行し、ビルドを確かめてから `flake.lock` をコミットする。
   `flake.nix` の input を変えたら `nix flake lock` で lock を追従させてコミットする
3. **会社PCなら先に** `/etc/nixos-local/proxy.env` を作る（初回の rebuild 自体に proxy が必要なため。手順は [local/README.md](local/README.md)）
4. **rebuild**（上記）。まだ flakes が有効でない環境での初回は、`NIX_CONFIG="experimental-features = nix-command flakes"` を
   付ける（会社PCでは `--preserve-env` の一覧に `NIX_CONFIG` も加える）。一度 rebuild すれば `configuration.nix` で有効になる
5. **新しいシェルを開く**：初回の対話 zsh で `~/.gitconfig-user`（git の user.name / user.email）の作成を求められる
6. **hooks を `~/.claude/settings.json` にマージ**：
   - `~/.claude/settings.json` が無ければ、`home/claude-status/hooks-settings.json` をそのままコピーしてよい
   - 既にあるなら `"hooks"` の各イベントを手で追加する。`jq -s '.[0] * .[1]'` でのマージは、同じイベントに既存の hook があると配列ごと置き換わるので注意
7. **会社PCでネットワークドライブを使うなら** `/etc/nixos-local/mount.env` を作り、`sudo systemctl start drvfs-network-mount`（[local/README.md](local/README.md)）

### 日常の使い方

- **ターミナルを開く**：Alacritty から `tmux-entry` が起動し、既存セッションがあればそこへ、無ければ sesh の選択画面になる
- **セッションの切り替え・作成**：
  - `prefix + T`（`C-b T`）：sesh のポップアップ（tmux・sesh 設定・zoxide の候補から選ぶ）
  - tmux 外ではエイリアス `s`
  - `~/projects/*` に新しくセッションを作ると、そのセッションで `claude` が自動起動する（それ以外のディレクトリでは起動しない）
- **Claude Code のタスクを増やす**：`ctask <スラッグ>`（上述）。Claude を使わない作業用の Window は `tab <スラッグ>`
- **状態を見る**：
  - ステータスバー右：セッションごとに `●承認待ち`（黄）／`●エラー`（赤）／`●完了`／`●作業中`（緑）。Claude が動いていなければ `-`
  - `prefix + s`（choose-tree）：セッション・Window・pane の各行に状態ラベルが付く。どの pane が承認待ちかを探すのに使う
- **承認待ちへ飛ぶ**：`prefix + A`（attention）。全セッションから「承認待ち」の pane を探し、いちばん長く待っているものへ移動する
  （別セッションでも切り替わる）。連打すると承認待ちを古い順に巡回する。無ければ「承認待ちはありません」と表示。
  `prefix + a` は synchronize-panes のオンで使用済みのため大文字
- **セッションの保存・復元**：continuum が 15 分ごとに自動保存する。自動復元はしないので、必要なら `prefix + Ctrl-r` で手動復元
  （claude は `claude --continue` で再開される）
- **その他のキー**：`prefix + P` でカレントディレクトリの zsh ポップアップ、`prefix + L` で lazygit ポップアップ、
  `prefix + S`／`a`／`b` で synchronize-panes のトグル／オン／オフ

### 会社PC固有の設定

proxy とネットワークドライブは [local/README.md](local/README.md) を参照（値ファイルの形式、初回手順、トラブル時の確認先）。

---

## トラブルシュート

### 会社PCで rebuild が `unable to download` で失敗する

`sudo` が proxy の環境変数を落としている。上の「rebuild」の `sudo --preserve-env=...` の形で実行する。
シェルに proxy が入っているか（`env | grep -i proxy`）、`/etc/nixos-local/proxy.env` があるかも確認する。
一般ユーザーの `nix build` などが失敗する場合は nix-daemon 側で、値を変えたあとは `sudo systemctl restart nix-daemon` が必要。

### yazi でプラグインが「バージョンが足りない」と出る

yazi のプラグインは `main.lua` 先頭の `--- @since <版>` で必要な本体の版を宣言する。
プラグインを upstream の main から取ると、nixpkgs の yazi 本体より新しい版を要求して動かなくなる。
**公式プラグインは nixpkgs の `pkgs.yaziPlugins.*` を使う**（nixpkgs 側で本体と合うリビジョンに固定されている）。
nixpkgs に無いプラグイン（yamb など）だけ input で取り、`@since` が本体の版（`yazi --version`）以下か確認する。

### nixvim の設定が効かない（エラーにもならない）

nixvim では、存在しないオプション名（例：`plugins.lsp.servers.luals`、正しくは `lua_ls`）を書いても
評価エラーにならず黙って無視されることがある。設定が効かないときは、オプション名を nixvim のドキュメントで確認し、
`nix eval .#nixosConfigurations.nixos.config.home-manager.users.nixos.programs.nixvim.<オプション>` で値を確かめる。

なお、評価時に出る「`programs.nixvim.nixpkgs.source` の既定値が follows の影響を受けている」という warning は、
nixvim の `nixpkgs` を follows しているために出るもので、エラーではない。

### ステータスバーに Claude の状態が出ない

- `~/.claude/settings.json` に hooks がマージされているか（初回セットアップ 6）
- Claude Code を tmux の中で起動しているか（tmux 外では状態を記録しない）
- `~/.cache/claude-status/` に pane ごとの JSON ができているか

### ネットワークドライブがマウントされない

`journalctl -b -u drvfs-network-mount` と、Windows 側の `net use` の状態を確認する。詳細は [local/README.md](local/README.md) の「うまくいかないとき」。
