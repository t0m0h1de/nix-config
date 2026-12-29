# Nix Configuration & Dotfiles

Nix Flakes + Home Manager を利用した開発環境定義リポジトリ。

## 🚀 特徴

* Nix Flakes: 再現性あるパッケージ管理 (`flake.nix`, `flake.lock`)
* Home Manager: Dotfiles等の構成管理

## 📂 ディレクトリ構成

```text
~/nix-config/
├── flake.nix           # エントリーポイント (linux / darwin / work プロファイルを定義)
├── home.nix            # Home Manager 設定本体 (Linux/Darwin共通。OS差分は内部で吸収)
├── flake.lock          # バージョンロックファイル
├── modules/
│   ├── core/           # 共通パッケージ・Git・基本設定 (OS別パッケージはlib.optionals で分岐)
│   ├── dev/            # 開発ツール (k8s, langs, opentofu)
│   ├── shell/          # Zsh・Starship・direnv
│   └── editors/        # Vim / Neovim (nixvimによる管理)
└── dotfiles/           # 設定ファイルの実体 (Nixから読み込まれる)
    ├── zshrc           # Zsh設定 (エイリアス・キーバインド等)
    ├── gitconfig       # Git共通設定 (マシン固有設定は ~/.gitconfig-extras で上書き)
    ├── vimrc           # Vim設定
    ├── tmux.conf       # Tmux設定
    └── starship.toml   # Starship設定
```

### OS別パッケージ管理

`modules/core/packages.nix` で `lib.optionals` を使い、OS専用パッケージを宣言的に管理。

OSごとのパッケージ差異の例

| パッケージ | Linux | Darwin |
|---|:---:|:---:|
| buildah | ✅ | ❌ |
| その他共通パッケージ | ✅ | ✅ |

## 🛠 セットアップ手順

### 1\. Nix のインストール

[Determinate Systems](https://github.com/DeterminateSystems/nix-installer) のインストーラを使用する。

インストール後、シェルを再起動すること。

### 2\. リポジトリのクローン

```bash
git clone [https://github.com/YOUR_GITHUB_USER/nix-config.git](https://github.com/YOUR_GITHUB_USER/nix-config.git) ~/nix-config
cd ~/nix-config
```

### 3\. 機密情報のセットアップ (必須)

APIトークンなどはGit管理外の `.secrets` ファイルで管理する。
ホームディレクトリ直下に作成すること。

```bash
vim ~/.secrets
```

内容例:

```bash
# Hugging Face Token
export HUGGING_FACE_HUB_TOKEN="your_secret_token_here"

# AWS Keys
# export AWS_ACCESS_KEY_ID="path_to_key"
```

権限も変更しておく。

```bash
chmod 600 ~/.secrets
```

### 4\. 環境の適用 (Switch)

利用するプロファイル (`flake.nix` の `homeConfigurations`) は4つ。

| プロファイル | 用途 | `home.username` |
|---|---|---|
| `linux` | Linux / WSL | `t0m0h1de` |
| `game` | Linux ゲーミング環境 | `sawada` |
| `work` | 業務用 macOS（このマシン） | `tomohide.sawada` |
| `darwin` | 個人用 macOS | `t0m0h1de` |

> ⚠️ `darwin` は `home.username = t0m0h1de` 前提。ユーザー名が異なるマシンでは activation に失敗するため、業務用 Mac では必ず `work` を使う。

以下のコマンドで設定を適用する。
※ 初回は `home-manager` コマンドがないため、`nix run` を経由する。
（`-b backup` で既存の設定ファイルを自動バックアップして上書きする）

```bash
# Linux / WSL
nix run home-manager/master -- switch --flake .#linux -b backup

# Linux（ゲーミング環境）
nix run home-manager/master -- switch --flake .#game -b backup

# macOS（業務用・このマシン）
nix run home-manager/master -- switch --flake .#work -b backup

# macOS（個人用）
nix run home-manager/master -- switch --flake .#darwin -b backup
```

## 🔄 日々の運用

### 設定の変更

1.  `home.nix` や `dotfiles/` 内のファイルを編集する。
2.  新規ファイルを追加した場合は `git add` する（必須）。
3.  以下のコマンドで適用する。

```bash
# 2回目以降は home-manager コマンドが使用可能
home-manager switch --flake .#linux   # Linux/WSL
home-manager switch --flake .#game    # Linux（ゲーミング環境）
home-manager switch --flake .#work    # macOS（業務用・このマシン）
home-manager switch --flake .#darwin  # macOS（個人用）
```

> 💡 `nh`（Nix CLI ヘルパー、`modules/core/nh.nix` で導入）でも同じことができる。
> ビルド進捗の TUI 表示と、適用前後で変わるパッケージの差分表示が付く。
> `NH_FLAKE` に本リポジトリのパスが設定済みなので `--flake` は省略でき、プロファイルは `-c` で指定する。
>
> ```bash
> nh home switch -c linux    # Linux/WSL
> nh home switch -c game     # Linux（ゲーミング環境）
> nh home switch -c work     # macOS（業務用・このマシン）
> nh home switch -c darwin   # macOS（個人用）
> ```
>
> ※ `nh` 自体はこのリポジトリで導入されるため、初回だけは上記 `home-manager switch`（または `nix run`）が必要。

### パッケージの更新

更新は GitHub Actions で行う。`.github/workflows/update.yml` が対象ごとに曜日をずらして(いずれも 03:00 JST)以下を更新し、対象ごとに PR(ブランチ `update/<name>`)を作る。PR では CI(`.github/workflows/ci.yml`)が全プロファイルをビルドする。マージは差分を見てから手動で行う(auto-merge はしない)。手動実行(Actions → Update → Run workflow)では対象を1つ選ぶか `all` で全部を更新できる。

| 対象 | 曜日 | 更新方法 |
| --- | --- | --- |
| `flake.lock`(nixpkgs / home-manager / nixvim / hunk / nix-zenn-cli / rex) | 月 | `nix flake update` |
| `pup` | 火 | `scripts/update/pup.sh`(全 system 分の hash を `overlays/sources/pup.json` に書く) |
| `terminal-browser` | 水 | `scripts/update/terminal-browser.sh`(公式インストーラから `overlays/sources/terminal-browser.json` を更新) |
| `roots` | 木 | `nix-update --flake roots`(最新リリース) |
| `kube-tmux` | 土 | `nix-update --flake --version=branch kube-tmux`(同上) |

`nixpkgs-hunk` は意図的に rev を固定しているため更新対象外(`flake.nix` のコメント参照)。

PR をマージしたら手元で pull して適用する。

```bash
git pull
home-manager switch --flake .#linux   # Linux/WSL
home-manager switch --flake .#work    # macOS（業務用・このマシン）
home-manager switch --flake .#darwin  # macOS（個人用）
```

> 💡 適用側は `nh home switch -c <profile>` に置き換えてもよい。
>
> 手元で更新する場合は `nix flake update` や上表のコマンドを直接実行する(nix-update は `nix run nixpkgs#nix-update -- ...`)。

### ディスクの掃除（disk-cleanup）

`disk-cleanup` は、再生成できるものだけを消してディスクを空ける。既定は見積もりだけで何も消さず、`-y` で消す。
対象（省略すると全部）:

- `nix`: 古い世代を消して GC し（`nh clean` と同じ保持数）、`nix store optimise` する
- `caches`: npm・Go・pnpm・uv・pre-commit・mise・pip・poetry・Coursier・grype・trivy のキャッシュ（入っているツールだけ）
- `docker`: 止まって 24 時間たったコンテナ・コンテナから使われていないイメージ・ビルドキャッシュ（次回は pull・ビルドし直し）。volume は消さない。colima なら最後に VM の中で fstrim して、Mac 側の空きを戻す
- `src`: `ghq root` 配下の `.terragrunt-cache`・`.terraform`・`node_modules`・ビルドの `target`（次回は再 install・フルビルドになる）

`--older-than 7d` のように付けると、その期間より古いものだけを消す。`nix` は期間内の世代を残し（`nh clean` の `--keep-since` を置き換える）、`docker` は作られてから期間より古いものだけ（省略するとコンテナは 24h、ほかは古さを問わない）、`src` は直下と 1 つ下が期間内に更新されていないものだけにする。`caches` には効かない。

```bash
disk-cleanup             # 見積もり
disk-cleanup -y caches   # キャッシュだけ消す
```

古い世代の GC は `nh clean` が毎週自動で行う。macOS では、起動したことのある `.app` をストアから消せずに GC が止まることがある
（`com.apple.macl` が付き、フルディスクアクセスの無い nix-daemon は消せない）。`disk-cleanup -y nix` はそのとき退避の手順を表示する。

### エージェントの一覧（rex-agents）

Rex の `prefix+a`（`cmd+b` → `a`）で、全セッションの Claude Code などのエージェントを状態付き（🔴 blocked・🟡 working・🔵 done・🟢 idle）でフロートに一覧し、選ぶとそのタブへ飛ぶ。並びは、そのタブを最後に見た時刻とできた時刻の新しい方が新しい順（エージェントが新しく立ち上げたものは一番上に来る）。フロートは `prefix+a` を押したタブに出る。`ctrl-j/k` で上下に動く。本体は `dotfiles/rex/rex-agents`。

🔵 done は未読の意味で、終わったあとにそのタブを開くと 🟢 になる（herdr と同じ）。タブを開いたことは、常駐の見張り `rex-seen`（launchd、`dotfiles/rex/rex-seen.lua`）がタブの切り替えのたびに `~/.cache/rex-agents/seen` に記録する。ログは `~/Library/Logs/rex-seen.log`。アプリでセッションだけを切り替え、前から開いていたタブを見た場合は記録されない（Rex がそのイベントを出さないため）。そのタブで一覧を開けば既読になる。

名前が「下働き」で始まるタブ（秘書の下働き。先頭の絵文字は無視する）は、常駐の見張り `rex-mute`（launchd、`dotfiles/rex/rex-mute.lua`）が Rex.app でミュートするので、終わっても通知・音・バッジが出ない。タブができたときと名前が変わったときに毎回かける。語を足すときは `modules/shell/rex.nix` の `prefixes` にカンマ区切りで足す。ミュートを外すのはアプリのタブのメニュー（Mute Tab）から。ログは `~/Library/Logs/rex-mute.log`。

### タブの片付け（rex-gc）

ゴミになったタブ（ブロック）とセッションを閉じる。本体は `dotfiles/rex/rex-gc`。

| 種類 | 対象 |
| --- | --- |
| `exited` | プログラムが終わって画面だけ残っているブロック |
| `stale` | working ではないエージェントで、`--days`（既定 3）日のあいだ動きの無いもの（状態の更新・タブを見た時刻・できた時刻の一番新しいもので測る） |
| `shell` | 前面がシェルだけで何も動いていないブロック |
| `empty` | タブが 0 のセッションと、片付けると空になるセッション（セッションごと消す） |

```bash
rex-gc                          # 全種類の候補を fzf で出し、選んだものを閉じる（プレビューは画面の末尾）
rex-gc stale exited --dry-run   # 候補を出すだけ
rex-gc stale --days 7           # 候補を出し、y で閉じる
rex-gc all --yes                # 確認せずに全部閉じる
```

working のエージェントと、`~/.config/rex-gc/keep`（「セッション名/タブ名」に当てる正規表現。既定は秘書とその下働き。`modules/shell/rex.nix`）に当たるものは閉じない。閉じたものは `~/.cache/rex-gc/log` に cwd とコマンドつきで残るので、Claude Code ならその cwd で `claude --resume` すれば会話を選び直せる。

### ペインの移動（pane-nav）

Ctrl+h/j/k/l で、Rex・tmux のペインと Neovim の split をまたいで移動する（自作の [pane-nav](https://github.com/t0m0h1de/pane-nav) を flake の入力で使う）。入れ子（Rex の中の tmux、tmux の中の nvim など）でも、まず一番内側が動き、その層の端まで来たら外側の層のペインへ移る。プレフィックスは層ごとに分けている（Rex `cmd+b`、tmux `ctrl+b`）。設定は `modules/shell/pane-nav.nix`。手元の pane-nav の変更を試すときは `nh home switch -c work . -- --override-input pane-nav path:../pane-nav`。

### 開発ツールの追従（dev-refresh）

`dev-refresh` は、このリポジトリの最新 main を `nh home switch` し、対象リポジトリの最新の既定ブランチで
`mise install` する（mise.lock の修正版を入れる）。clone は `~/.local/share/dev-refresh` の専用のものを使い、
`~/src` の作業用の checkout には触れない。定期実行はせず、手で `dev-refresh` を実行する。
最後の成功から 7 日（`DEV_REFRESH_WARN_DAYS` で変更可）を超えるか、前回が失敗していると、
端末で zsh を開いたときに警告が出る。

対象はリポジトリに書かず、マシンごとに次のファイルで決める（無ければその手順を飛ばす。対話端末で実行したときに未作成のファイルがあれば、使用するプロファイルの選択や空ファイルの作成を対話的に案内する）。

```bash
mkdir -p ~/.config/dev-refresh
echo work > ~/.config/dev-refresh/home-profile   # switch するプロファイル
cat > ~/.config/dev-refresh/repos <<'EOF'
# clone の URL を 1 行に 1 つ
ssh://git@github.com/<owner>/<repo>
EOF
```

Home Manager の外で `nix profile` に入れるもの（このリポジトリに書けない flake など）も、一覧で管理できる。
一覧にあって入っていないものは `nix profile add`、入っているものは `nix profile upgrade` する。中身が変わったら
`after/<項目名>`（実行ファイル）を動かす。一覧に無い項目は知らせるだけで、消さない。

```bash
cat > ~/.config/dev-refresh/profile-packages <<'EOF'
# flake の参照を 1 行に 1 つ（nix profile list の Original flake URL と同じ書き方）
git+https://github.com/<owner>/<repo>?dir=<path>
EOF
mkdir -p ~/.config/dev-refresh/after
printf '#!/bin/sh\n<常駐の再起動など>\n' > ~/.config/dev-refresh/after/<項目名> && chmod +x ~/.config/dev-refresh/after/<項目名>
```

`home-profile` を置くと、`dev-refresh` は origin の main を switch する。手元の変更を push する前に
実行すると、その変更を含まない main に戻るので注意。

### 世代の掃除（GC）

古い世代を削除してディスクを空ける。`nh` を導入しているため、保持ポリシー付きで掃除できる。

```bash
# 5世代 or 直近7日を残して掃除（対話で確認あり）
nh clean all --keep 5 --keep-since 7d

# ユーザープロファイルのみ対象
nh clean user
```

> ℹ️ 定期 GC は `programs.nh.clean` で自動化済み（週1、`--keep 5 --keep-since 7d`）。
> Linux は systemd user timer、macOS は launchd agent で実行される。上記は手動で追加実行したいとき用。

### よく使う Nix コマンド

#### パッケージを探す

```bash
# キーワードで検索
nix search nixpkgs ripgrep

# 正規表現で絞り込み
nix search nixpkgs 'python3[0-9]+Packages\.wheel$'
```

> 💡 `nh search ripgrep` でも検索できる（結果がキャッシュされ 2 回目以降が速い）。

#### パッケージ情報を確認する

```bash
# パッケージの説明を確認
nix eval --raw nixpkgs#ripgrep.meta.description

# どの derivation が解決されるか確認
nix path-info nixpkgs#ripgrep
```

#### インストールせずに一時的に使う

```bash
# 一時シェルでコマンド実行
nix shell nixpkgs#ripgrep -c rg --version
```

#### Flake の出力を確認する

```bash
# このリポジトリで利用可能な出力を確認
nix flake show
```

### npm系CLIの運用方針

このリポジトリでは、自己更新前提のCLIはNix管理に含めない。

- Nix管理: OS共通で再現性を重視するツール（例: `jq`, `git` など）
- Nix管理外: ベンダー/ npm 管理で更新するCLI（例: `codex`, `gemini-cli`, `copilot`, `jules`, `claude`, `cline`, `opencode`）
- 例外: Antigravity の TUI クライアント `agy` は nixpkgs の `antigravity-cli` を使う(Nix管理)

どちらの場合も、設定ファイル(`~/.claude/settings.json` など)はリポジトリの共有ベースを activation でマージして管理する(`modules/core/{claude,codex,antigravity}.nix`)。

理由:

- Nix配下（`/nix/store`）は不変
- `npm -g` や `xxx update` は実体の上書きを前提
- そのため自己更新CLIをNix管理すると権限エラーになりやすい

#### 運用例

1. `home-manager switch --flake .#linux` (または `.#darwin`) 後はシェルを再起動する
2. AI CLI は `~/.local/bin` のラッパーから `npx` で起動する
3. `type -a codex` / `type -a claude` などで解決先を確認する

### AI CLI のラッパー

このリポジトリでは AI CLI を Nix で入れず、`~/.local/bin/<名前>` に置くラッパー(`modules/core/ai-cli.nix`)で `npx` 起動する。
そのため Node.js / npm が利用可能であることを前提とする。zsh の alias にしないのは、`.zshrc` を読まない bash やスクリプト、エージェントからも同じ版を使うため。

| コマンド | npm のパッケージ |
|---|---|
| `claude` | `@anthropic-ai/claude-code` |
| `claude-team` | `@anthropic-ai/claude-code`(Team プランのアカウント。設定とログインは `~/.claude-team`。共有設定とスキルは `~/.claude` と同じものを反映する。設定ディレクトリの一覧は `modules/core/claude-config-dirs.nix`) |
| `codex` | `@openai/codex` |
| `gemini-cli` | `@google/gemini-cli` |
| `copilot` | `@github/copilot` |
| `jules` | `@google/jules` |
| `opencode` | `@opencode/cli` |

ラッパーは `~/.secrets` を読んでから起動する(`.zshrc` を通らない起動でも npm のレジストリのトークンが入るように)。足すときは `ai-cli.nix` の `clis` に1行足す。

確認例:

```bash
type -a codex
claude --version
```

### AI CLI のスキルの共有

`~/.config/agent-skills/<name>/SKILL.md` に置いたスキルを、switch のときに Claude Code（`~/.claude/skills`）・
Codex（`~/.codex/skills`）・agy（`~/.gemini/config/skills`）へリンクする（`modules/core/agent-skills.nix`）。
スキルの中身はこのリポジトリに置かない。非公開のリポジトリにある本体へのリンクを置けばよい。

```bash
mkdir -p ~/.config/agent-skills
ln -s ~/src/github.com/<owner>/<private-repo>/skills/<name> ~/.config/agent-skills/<name>
home-manager switch --flake .#<profile>   # または dev-refresh
```

同じ名前の実ディレクトリが各ツールの側にあれば触らない。`~/.config/agent-skills` から消したスキルは、リンクだけ外す。

### Neovim の GitHub Copilot セットアップ

このリポジトリの Neovim は `copilot.lua` + `copilot-cmp` で、Copilot を `nvim-cmp` の候補として使う構成。
`panel` / `suggestion` は意図的に無効化している。

1. Neovim 内で認証する。

```vim
:Copilot auth
```

ブラウザでデバイス認証を完了する。

2. 状態を確認する。

```vim
:Copilot status
```

必要時の操作:

```vim
:Copilot auth info
:Copilot auth signout
:Copilot auth signin
```

認証情報の保存先:

- Linux/macOS: `~/.config/github-copilot/apps.json`
- Windows: `~/AppData/Local/github-copilot/apps.json`

## ⚙️ Git設定について

  * 共通設定: `modules/core/git.nix`（`user.name` / `user.email` など）と `dotfiles/gitconfig`。
  * マシン固有・業務用の上書き: `~/.gitconfig-extras`（Git管理外）。
    `dotfiles/gitconfig` の `[include] path = ~/.gitconfig-extras` で読み込まれる。
    業務用のメールアドレス等、このリポジトリに含めたくない設定はここに記述する。

## ⚠️ 注意事項

  * ホストのShellについて: WSL/Linux側の `/bin/zsh` (または `/bin/bash`) は削除しないこと。Nix環境へのログインに必要となる。
  * Git管理: 新しい設定ファイルを追加した際は、必ず `git add` すること。Nix FlakesはGit管理外のファイルを認識しない。
  * WSL Fedora 42 以降の WSLg 警告について: `home-manager switch` 実行時に `The user systemd session is degraded` として `wslg-session.service` 失敗が出る場合がある。`/run/user/$UID/pulse` のリンク作成が `tmpfiles` と `wslg-session.service` で重複し、`ln: ... are the same file` で失敗する既知ケース。GUI を使う場合でも通常は以下で解消できる。

```bash
systemctl --user mask --now wslg-session.service
systemctl --user reset-failed
systemctl --user is-system-running
```

必要なら元に戻せる:

```bash
systemctl --user unmask wslg-session.service
systemctl --user start wslg-session.service
```
