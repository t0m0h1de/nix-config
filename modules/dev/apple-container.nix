{ pkgs, lib, ... }:
let
  container = pkgs.container;
in
lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
  # apple/container(コンテナごとに micro-VM で動かす Linux コンテナ)。AI のエージェントを動かす箱に使う。
  # 自己更新しないので Nix で入れる。初回だけ `container system start` を手で打ち、聞かれたカーネルを入れる。
  home.packages = [ container ];

  # `container system start` は裏のサーバー(container-apiserver)を launchd に登録する。その plist には
  # シンボリックリンクを解決した本当のストアのパスが書かれるので、switch でパッケージが変わっても古い版が
  # 動き続け、古い世代を GC すると起動できなくなる。そこで switch のたびに plist のパスを見て、変わって
  # いれば入れ替える。動いているコンテナがあるときは止めたくないので、入れ替えずに知らせるだけにする。
  # 一度も start していない(plist が無い・launchd に居ない)ときは何もしない。
  home.activation.appleContainerRestart = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    appRoot="''${CONTAINER_APP_ROOT:-$HOME/Library/Application Support/com.apple.container}"
    plist="$appRoot/apiserver/apiserver.plist"
    new="${container}/bin/container-apiserver"
    if [ -f "$plist" ] && /bin/launchctl print "gui/$(/usr/bin/id -u)/com.apple.container.apiserver" >/dev/null 2>&1; then
      cur="$(/usr/libexec/PlistBuddy -c 'Print :ProgramArguments:0' "$plist" 2>/dev/null || true)"
      if [ "$cur" != "$new" ]; then
        running=""
        if [ -x "$(dirname "$cur")/container" ]; then
          running="$("$(dirname "$cur")/container" list -q 2>/dev/null || true)"
        fi
        if [ -n "$running" ]; then
          echo "apple-container: コンテナが動いているので container-apiserver を入れ替えない。止めてから container system stop && container system start を打つ" >&2
        else
          run ${container}/bin/container system stop || true
          run ${container}/bin/container system start --disable-kernel-install
        fi
      fi
    fi
  '';
}
