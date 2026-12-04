{ lib, pkgs, ... }:
{
  # Rex の CLI(rex。サーバーも兼ねる 1 本のバイナリ)と、terminfo(xterm-rex)、
  # ssh guard(xterm-rex を知らないホストへ TERM を渡さない設定。programs.ssh 経由で ~/.ssh/config に入る)。
  # Mac のアプリ本体(サーバー同梱)は DMG 配布なので Nix の外で入れる。Mac では services.rex は使えない
  # (アプリがサーバーを動かすため。モジュールが評価で止める)。
  programs.rex.enable = true;

  # キー割り当て(~/.config/rex/init.lua。サーバーが読むので、変えたら `rex config reload`)。
  # prefix は cmd+b。tmux(ctrl+b)・herdr(ctrl+g)を Rex の中で動かしても、Cmd はターミナルに
  # 届かないキーなので取り合わない。prefix の後に打つ文字は herdr(modules/shell/herdr.nix)に揃える。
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
    p("shift+7", "client.tab.close")        -- &
    for _, k in ipairs({ "n", "j", "l" }) do p(k, "client.tab.next") end
    for _, k in ipairs({ "p", "k", "h" }) do p(k, "client.tab.previous") end
    for i = 1, 9 do p(tostring(i), "client.tab.goto", { index = i }) end

    -- ペイン
    p("shift+5", "pane.split.right")        -- %
    p("shift+'", "pane.split.down")         -- "
    p("x", "pane.close")
    p("z", "pane.zoom")
    p("left", "pane.focus.left")
    p("down", "pane.focus.down")
    p("up", "pane.focus.up")
    p("right", "pane.focus.right")
    p("[", "pane.copy_mode.enter")
    p("shift+/", "client.palette.toggle")   -- ?

    -- リサイズ(herdr の resize_mode と同じく prefix+r で入り、h/j/k/l で動かす。Escape で抜ける)
    p("r", "client.mode.enter", { name = "resize" })
    rex.bind("resize/h", "pane.resize", { direction = "left" })
    rex.bind("resize/j", "pane.resize", { direction = "down" })
    rex.bind("resize/k", "pane.resize", { direction = "up" })
    rex.bind("resize/l", "pane.resize", { direction = "right" })
  '';

  # Rex のターミナルは、アプリ同梱の rex があるディレクトリを REX_BIN_DIR に入れて PATH の先頭に置くが、
  # zsh の初期化で PATH が組み直されると Nix の rex が先に来る。アプリの版と揃えるため戻す
  # (公式の案内どおり。home.sessionPath ではなくシェルの初期化に書く)。
  programs.zsh.initContent = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin (lib.mkAfter ''
    if [ -n "''${REX_BIN_DIR:-}" ]; then
      export PATH="$REX_BIN_DIR:$PATH"
    fi
  '');
}
