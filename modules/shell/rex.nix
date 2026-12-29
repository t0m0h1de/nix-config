{ config, lib, pkgs, ... }:
let
  # rex-seen: タブを「いつ見たか」を記録する常駐の見張り(dotfiles/rex/rex-seen.lua)。rex-agents の既読に使う。
  # rex.on は init.lua では動かない(設定ファイルにはイベントが来ない)ので、`rex do --all` で常駐させる。
  # rex はアプリ同梱のもの(サーバーと版が揃う)を使い、無ければ Nix の rex。サーバーは起動しない
  # (--autostart=false。アプリを閉じている間は接続できずに終わり、launchd が間を空けて起動し直す)。
  rexSeen = pkgs.writeShellScript "rex-seen" ''
    rex="$HOME/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex"
    [ -x "$rex" ] || rex=${config.programs.rex.package}/bin/rex
    seen="''${XDG_CACHE_HOME:-$HOME/.cache}/rex-agents/seen"
    mkdir -p "$(dirname "$seen")"
    exec "$rex" --autostart=false do ${../../dotfiles/rex/rex-seen.lua} --all path="$seen"
  '';

  # rex-mute: 名前が決まった語で始まるタブをミュートする常駐の見張り(dotfiles/rex/rex-mute.lua)。
  rexMute = pkgs.writeShellScript "rex-mute" ''
    rex="$HOME/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex"
    [ -x "$rex" ] || rex=${config.programs.rex.package}/bin/rex
    exec "$rex" --autostart=false do ${../../dotfiles/rex/rex-mute.lua} --all prefixes=下働き
  '';

  # herdr の Agents ピッカー(prefix+a)の代わり。Rex にはサイドバーが無いので、全セッションの
  # 「状態を報告しているエージェント」を fzf で一覧して飛ぶ。本体は dotfiles/rex/rex-agents。
  # rex はアプリ同梱のものを PATH から使う(REX_BIN_DIR。下の zsh 初期化を参照)。
  rexAgents = pkgs.writeShellScriptBin "rex-agents" ''
    export PATH=${lib.makeBinPath [ pkgs.jq pkgs.fzf pkgs.coreutils ]}:$PATH
    # rex はアプリ同梱のもの。対話シェルの設定を読まない場面(フロート)でも見つかるようにする。
    if [ -n "''${REX_BIN_DIR:-}" ]; then export PATH="$REX_BIN_DIR:$PATH"; fi
    # 一覧の材料を 1 回の `rex do` で集める Lua
    export REX_AGENTS_COLLECT=${../../dotfiles/rex/rex-agents-collect.lua}
    # ほかに開いている一覧を閉じる Lua(一覧は 1 つだけにする)
    export REX_AGENTS_CLOSE=${../../dotfiles/rex/rex-agents-close.lua}
    ${builtins.readFile ../../dotfiles/rex/rex-agents}
  '';

  # 終わったブロック・放置されたエージェント・素のシェル・空のセッションを片付ける。本体は dotfiles/rex/rex-gc。
  # 材料は rex-agents と同じ collect で集める。
  rexGc = pkgs.writeShellScriptBin "rex-gc" ''
    export PATH=${lib.makeBinPath [ pkgs.jq pkgs.fzf pkgs.coreutils pkgs.gawk ]}:$PATH
    if [ -n "''${REX_BIN_DIR:-}" ]; then export PATH="$REX_BIN_DIR:$PATH"; fi
    export REX_AGENTS_COLLECT=${../../dotfiles/rex/rex-agents-collect.lua}
    ${builtins.readFile ../../dotfiles/rex/rex-gc}
  '';
in
{
  home.packages = [ rexAgents rexGc ];

  # rex-gc が閉じないもの(1 行 1 つの正規表現を「セッション名/タブ名」に当てる)。
  # 秘書(secretary-setup が立てる「秘書」のタブ)とその下働きは、放置に見えても待機しているだけなので守る。
  xdg.configFile."rex-gc/keep".text = ''
    /秘書$
    ^秘書のワーカー/
  '';

  # Rex の CLI(rex。サーバーも兼ねる 1 本のバイナリ)と、terminfo(xterm-rex)、
  # ssh guard(xterm-rex を知らないホストへ TERM を渡さない設定。programs.ssh 経由で ~/.ssh/config に入る)。
  # Mac のアプリ本体(サーバー同梱)は DMG 配布なので Nix の外で入れる。Mac では services.rex は使えない
  # (アプリがサーバーを動かすため。モジュールが評価で止める)。
  programs.rex.enable = true;

  # init.lua はサーバーが読み込んだまま持っているので、ファイルを差し替えただけでは古いキー割り当て
  # (と、そこに書いた古い rex-agents のストアパス)で動き続ける。switch のたびに読み直させる。
  # サーバーは起動しない(--autostart=false)。動いていなければ、次に起動したときに新しいものを読む。
  home.activation.rexConfigReload = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    rex="$HOME/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex"
    [ -x "$rex" ] || rex=${config.programs.rex.package}/bin/rex
    run "$rex" --autostart=false config reload >/dev/null 2>&1 || true
  '';

  # キー割り当て(~/.config/rex/init.lua。switch のたびに上の activation が読み直させる)。
  # prefix は cmd+b。tmux(ctrl+b)を Rex の中で動かしても、Cmd はターミナルに届かないキーなので
  # 取り合わない。prefix の後に打つ文字は tmux(と以前使っていた herdr)に揃える。
  # Rex の既定(cmd+t / cmd+d / cmd+k など)はそのまま残る。
  programs.rex.config = ''
    local function p(key, action, args)
      rex.bind("cmd+b>" .. key, action, args)
    end

    -- セッション(herdr の workspace、tmux の session)
    p("s", "session.switch")
    p("shift+4", "session.rename")          -- $
    p("shift+n", "session.new")
    p("w", "pane.go_to")                   -- herdr の goto に相当

    -- タブ(herdr の tab、tmux の window)
    p("c", "client.tab.new")
    p(",", "client.tab.rename")
    p("shift+7", "client.tab.close")        -- & (US)
    p("shift+6", "client.tab.close")        -- & (JIS)
    for _, k in ipairs({ "n", "j", "l" }) do p(k, "client.tab.next") end
    for _, k in ipairs({ "p", "k", "h" }) do p(k, "client.tab.previous") end
    for i = 1, 9 do p(tostring(i), "client.tab.goto", { index = i }) end

    -- ペイン
    p("shift+5", "pane.split.right")        -- %
    p("shift+'", "pane.split.down")         -- " (US)
    p("shift+2", "pane.split.down")         -- " (JIS)
    p("x", "pane.close")
    p("z", "pane.zoom")
    p("left", "pane.focus.left")
    p("down", "pane.focus.down")
    p("up", "pane.focus.up")
    p("right", "pane.focus.right")
    p("[", "pane.copy_mode.enter")
    p("shift+/", "client.palette.toggle")   -- ?

    p("shift+g", "client.settings")

    -- herdr の Agents ピッカー(prefix+a)の代わり。全セッションのエージェントを状態付きで一覧して飛ぶ。
    -- フロートの層に fzf を開く(rex-agents。終わると層は閉じる)。コマンドは対話シェルの設定(.zshrc)を
    -- 読まないので PATH に ~/.nix-profile/bin が無い。そのため Nix のストアパスで直接呼ぶ。
    rex.bind("cmd+b>a", function(ctx, ev)
      -- フロートは、キーを押したペイン(ctx.block_id)のタブに出す。window_id を渡さないとサーバー側の
      -- アクティブなタブに出るが、エージェントが rex でタブを作るとそちらに移り、見ているタブとずれる。
      local window_id
      if ctx.block_id then
        local ok, d = pcall(rex.call, "session.describe_block",
          { session_id = ctx.session_id, block_id = ctx.block_id })
        window_id = ok and d and d.block and d.block.window_id or nil
      end
      -- 一覧は 1 つだけにする。このタブに一覧が開いていれば、閉じて終わる(もう一度押すと閉じるトグル)。
      -- ほかのタブ・セッションに残っている一覧は、新しく開いた rex-agents が閉じる(rex-agents-close.lua)。
      local okb, bl = pcall(rex.call, "session.list_blocks", { session_id = ctx.session_id })
      local toggled = false
      for _, b in ipairs(okb and bl and bl.blocks or {}) do
        if b.label == "agents" and window_id and b.window_id == window_id then
          pcall(rex.call, "block.close", { session_id = ctx.session_id, block_id = b.block_id })
          toggled = true
        end
      end
      if toggled then return true end
      rex.session.new_layer{
        session_id = ctx.session_id,
        window_id = window_id,
        bounds = { 0.1, 0.1, 0.8, 0.7 },
        focus = true,
        layout = { block = {
          flavor = "com.superlogical.terminal.shell",
          label = "agents",
          -- --from / --session は今いるブロックとセッション。一覧から除き、直近の訪問先・既読として覚える。
          options = { command = {
            "${rexAgents}/bin/rex-agents", "--from", ctx.block_id or "", "--session", ctx.session_id or "",
          } },
        } },
      }
      return true
    end)

    -- リサイズ: tmux と同じく prefix+H/J/K/L で 5 ずつ。Rex には tmux の -r(連打)の待ち時間が
    -- ないので、prefix+r で repeat モードに入れば H/J/K/L を続けて押せる(Enter / Escape で抜ける)。
    -- (この形は Rex のオンボーディングが tmux.conf から移したものに倣った)
    rex.mode("repeat", { exclusive = true })
    p("r", "client.mode.enter", { name = "repeat" })
    rex.bind("repeat/enter", "client.mode.exit")
    rex.bind("repeat/escape", "client.mode.exit")
    for key, dir in pairs({ h = "left", j = "down", k = "up", l = "right" }) do
      p("shift+" .. key, "pane.resize", { amount = 5, direction = dir })
      rex.bind("repeat/shift+" .. key, "pane.resize", { amount = 5, direction = dir })
      -- herdr の resize_mode(prefix+r のあと h/j/k/l)と同じく、shift 無しでも動かせる
      rex.bind("repeat/" .. key, "pane.resize", { amount = 5, direction = dir })
    end
  '';

  # Rex.app の UserDefaults(com.superlogical.rex)のキー。HM モジュールにはオプションが無いので defaults で入れる。
  # - rex.client.remoteControl: General → Remote Control(秘書や rws(dotfiles/zshrc)が画面の切替に使う)
  # - Workspace.terminalCopyOnSelect: Terminal → Copy on Selection(テキスト選択時に自動でクリップボードへコピー)
  # 他のキーはアプリ自身が書くので触らない。
  targets.darwin.defaults = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
    "com.superlogical.rex" = {
      "rex.client.remoteControl" = true;
      "Workspace.terminalCopyOnSelect" = true;
    };
  };

  # rex-seen を常駐させる。止まったら launchd が起動し直す(アプリの更新や終了でサーバーとの接続が切れたとき)。
  # アプリを閉じている間に起動し直しを繰り返さないよう、間を 30 秒空ける。
  launchd.agents.rex-seen = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
    enable = true;
    config = {
      ProgramArguments = [ "${rexSeen}" ];
      RunAtLoad = true;
      KeepAlive = true;
      ThrottleInterval = 30;
      StandardOutPath = "${config.home.homeDirectory}/Library/Logs/rex-seen.log";
      StandardErrorPath = "${config.home.homeDirectory}/Library/Logs/rex-seen.log";
    };
  };

  # rex-mute: 名前が「下働き」で始まるタブ(秘書の下働き)を Rex.app でミュートし、通知を出さない
  # 見張り(dotfiles/rex/rex-mute.lua)。下働きは作り直されるたびに新しいタブになるので常駐させる。
  # 語を足すときは prefixes にカンマ区切りで足す。常駐のさせ方は rex-seen と同じ。
  launchd.agents.rex-mute = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
    enable = true;
    config = {
      ProgramArguments = [ "${rexMute}" ];
      RunAtLoad = true;
      KeepAlive = true;
      ThrottleInterval = 30;
      StandardOutPath = "${config.home.homeDirectory}/Library/Logs/rex-mute.log";
      StandardErrorPath = "${config.home.homeDirectory}/Library/Logs/rex-mute.log";
    };
  };

  # Rex のターミナルは、アプリ同梱の rex があるディレクトリを REX_BIN_DIR に入れて PATH の先頭に置くが、
  # zsh の初期化で PATH が組み直されると Nix の rex が先に来る。アプリの版と揃えるため戻す
  # (公式の案内どおり。home.sessionPath ではなくシェルの初期化に書く)。
  programs.zsh.initContent = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin (lib.mkAfter ''
    if [ -n "''${REX_BIN_DIR:-}" ]; then
      export PATH="$REX_BIN_DIR:$PATH"
    fi
  '');
}
