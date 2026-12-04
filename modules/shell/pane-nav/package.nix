# pane-nav 本体。modules/shell/pane-nav(tmux)と modules/shell/herdr.nix(vim-herdr-navigation)から
# 同じものを callPackage で使う。
{ writeShellApplication, jq }:
writeShellApplication {
  name = "pane-nav";
  runtimeInputs = [ jq ];
  # herdr / tmux / rex は PATH のものを使う(動いているサーバーと同じ版に話しかけるため)。
  text = builtins.replaceStrings [ "@REX_EDGE@" ] [ "${./rex-edge.lua}" ] (builtins.readFile ./pane-nav.sh);
}
