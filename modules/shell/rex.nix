{ lib, pkgs, ... }:
{
  # Rex の CLI(rex。サーバーも兼ねる 1 本のバイナリ)と、terminfo(xterm-rex)、
  # ssh guard(xterm-rex を知らないホストへ TERM を渡さない設定。programs.ssh 経由で ~/.ssh/config に入る)。
  # Mac のアプリ本体(サーバー同梱)は DMG 配布なので Nix の外で入れる。Mac では services.rex は使えない
  # (アプリがサーバーを動かすため。モジュールが評価で止める)。
  programs.rex.enable = true;

  # Rex のターミナルは、アプリ同梱の rex があるディレクトリを REX_BIN_DIR に入れて PATH の先頭に置くが、
  # zsh の初期化で PATH が組み直されると Nix の rex が先に来る。アプリの版と揃えるため戻す
  # (公式の案内どおり。home.sessionPath ではなくシェルの初期化に書く)。
  programs.zsh.initContent = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin (lib.mkAfter ''
    if [ -n "''${REX_BIN_DIR:-}" ]; then
      export PATH="$REX_BIN_DIR:$PATH"
    fi
  '');
}
