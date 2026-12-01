{ config, pkgs, lib, ... }:
let
  # disk-cleanup: 再生成できるものだけを消してディスクを空ける(手で動かす)。
  # 既定は見積もりだけで何も消さない。-y を付けたときだけ消す。
  #   nix     古い世代を消して GC し(nh clean と同じ保持数)、nix store optimise する
  #   caches  パッケージマネージャー・ビルドツールのキャッシュ(入っているツールだけ)
  #   docker  止まったコンテナ・使われていないイメージ・ビルドキャッシュ(volume は触らない)
  #   src     ghq root 配下の .terragrunt-cache / .terraform / node_modules / ビルドの target
  # src は作業中のリポジトリにも効く(次回は再 install・フルビルドになる)ので、定期実行はしない。
  # 古い世代の定期 GC は nh.nix の nh clean が受け持つ。
  nhArgs = lib.escapeShellArgs config.programs.nh.clean.extraArgs;

  diskCleanup = pkgs.writeShellApplication {
    name = "disk-cleanup";
    runtimeInputs = with pkgs; [ coreutils findutils gnugrep gawk config.programs.nh.package ];
    text = ''
      usage() {
        cat <<'EOF'
      使い方: disk-cleanup [-y] [--older-than 期間] [nix|caches|docker|src ...]
        再生成できるものだけを消してディスクを空ける。既定は見積もりだけ(何も消さない)。
        -y      実際に消す
        --older-than 期間
                この期間より古いものだけを消す。12h / 7d / 2w の形で書く。
                  nix     この期間内の世代を残す(nh clean の --keep-since を置き換える。残す世代数はそのまま)
                  docker  コンテナ・イメージ・ビルドキャッシュを、作られてから期間より古いものだけにする
                          (省略するとコンテナは 24h、イメージとビルドキャッシュは古さを問わない)
                  src     直下と 1 つ下が期間内に更新されていないものだけにする(最近作業したリポジトリのものは残る)
                  caches  効かない(各ツールの掃除コマンドが古さで絞れないため)
        対象を省略すると全部。
          nix     古い世代を消して GC し、nix store optimise する
          caches  パッケージマネージャー・ビルドツールのキャッシュ(入っているツールだけ)
          docker  止まったコンテナ(既定 24h より前に作られたもの)・使われていないイメージ・ビルドキャッシュ(volume は触らない)
          src     ghq root 配下の .terragrunt-cache / .terraform / node_modules / ビルドの target
      EOF
      }

      apply=0
      targets=()
      older_h=""
      while [ "$#" -gt 0 ]; do
        case "$1" in
          -y | --yes) apply=1 ;;
          -h | --help) usage; exit 0 ;;
          --older-than)
            [ "$#" -ge 2 ] || { echo "--older-than には期間が必要です(例: 7d)" >&2; exit 2; }
            shift
            # 時間に直して持つ(docker の until は Go の duration で h まで。nh も h を受け付ける)
            case "$1" in
              *[0-9]h) n="''${1%h}"; mult=1 ;;
              *[0-9]d) n="''${1%d}"; mult=24 ;;
              *[0-9]w) n="''${1%w}"; mult=168 ;;
              *) n=x; mult=0 ;;
            esac
            case "$n" in
              "" | *[!0-9]*) echo "期間は 12h / 7d / 2w の形で書く: $1" >&2; exit 2 ;;
            esac
            older_h="$((n * mult))"
            ;;
          nix | caches | docker | src) targets+=("$1") ;;
          *) usage >&2; exit 2 ;;
        esac
        shift
      done
      [ ''${#targets[@]} -gt 0 ] || targets=(nix caches docker src)

      if [ "$(uname -s)" = Darwin ]; then
        cache_home="$HOME/Library/Caches"
        coursier_dir="$cache_home/Coursier"
      else
        cache_home="''${XDG_CACHE_HOME:-$HOME/.cache}"
        coursier_dir="$cache_home/coursier"
      fi

      has() { command -v "$1" >/dev/null 2>&1; }
      size() { du -sch "$@" 2>/dev/null | tail -n1 | cut -f1; }
      # -y のときだけ実行する。失敗しても次へ進む。
      run() {
        [ "$apply" = 1 ] || return 0
        echo "  + $*"
        "$@" || echo "  !!! 失敗: $*" >&2
      }
      item() { printf '  %-14s %7s  %s\n' "$1" "$2" "$3"; }

      # GC が macOS の保護で止まったら、退避の手順を出す。
      # macOS は一度起動した .app に com.apple.macl を付け、フルディスクアクセスの無い nix-daemon は
      # それを消せない。しかも Nix の DB からは外れた後なので GC root にもできず、毎回そこで止まる。
      # 親ディレクトリごとストアの外へ動かすのは許される。
      macl_hint() {
        local p
        p="$(grep -o 'While deleting store path "[^"]*"' "$1" | head -n1 | cut -d'"' -f2)" || true
        [ -n "$p" ] || return 0
        echo "  !!! $p を消せずに GC が止まった(macOS が .app を保護している)。ストアの外へ退避してから実行し直す:"
        echo "      sudo mkdir -p /nix/var/nix/macl-trash && sudo mv $p /nix/var/nix/macl-trash/ && disk-cleanup -y nix"
      }

      clean_nix() {
        echo "== nix"
        local gens log i
        local nh_args=(${nhArgs})
        if [ -n "$older_h" ]; then
          for i in "''${!nh_args[@]}"; do
            [ "''${nh_args[$i]}" = --keep-since ] && nh_args[i + 1]="''${older_h}h"
          done
        fi
        gens="$(find "''${XDG_STATE_HOME:-$HOME/.local/state}/nix/profiles" -maxdepth 1 -name '*-link' 2>/dev/null | wc -l)" || gens="?"
        item "世代" "$gens 個" "nh clean user ''${nh_args[*]}"
        item "最適化" "-" "nix store optimise(同じ中身のファイルをハードリンクにまとめる)"
        [ "$apply" = 1 ] || return 0
        log="$(mktemp)"
        if ! nh clean user "''${nh_args[@]}" 2>&1 | tee "$log"; then
          echo "  !!! nh clean が失敗した。nix store optimise は飛ばす" >&2
          macl_hint "$log"
          rm -f "$log"
          return 0
        fi
        rm -f "$log"
        run nix store optimise
      }

      clean_caches() {
        echo "== caches"
        [ -z "$older_h" ] || echo "  (--older-than は caches には効かない)"
        if has npm; then
          item npm "$(size "$(npm config get cache)")" "npm cache clean --force"
          run npm cache clean --force
        fi
        if has go; then
          item go-build "$(size "$(go env GOCACHE)")" "go clean -cache"
          run go clean -cache
        fi
        if has pnpm; then
          item pnpm "$(size "$(pnpm store path)")" "pnpm store prune(どこからも使われていないパッケージだけ)"
          run pnpm store prune
        fi
        if has uv; then
          item uv "$(size "$(uv cache dir)")" "uv cache clean"
          run uv cache clean
        fi
        if has pre-commit; then
          item pre-commit "$(size "''${PRE_COMMIT_HOME:-''${XDG_CACHE_HOME:-$HOME/.cache}/pre-commit}")" "pre-commit gc(どのリポジトリからも使われていない環境だけ)"
          run pre-commit gc
        fi
        if has mise; then
          item mise "-" "mise prune -y(どの設定からも使われていない版)"
          run mise prune -y
        fi
        # 専用の掃除コマンドが無い(か、ツール自体が入っていないことがある)ので、ディレクトリごと消すもの。
        # pypoetry は cache だけ(隣の virtualenvs はプロジェクトの venv なので消さない)。
        local d
        for d in "$cache_home/pip" "$cache_home/pypoetry/cache" "$coursier_dir" "$cache_home/grype" "$cache_home/trivy"; do
          [ -d "$d" ] || continue
          item "$(basename "$d")" "$(size "$d")" "rm -rf $d"
          run rm -rf "$d"
        done
      }

      # docker は brew 管理(Nix 管理外)なので、入っていて daemon が動いているときだけ。
      # volume は DB などの唯一の実体のことがあるので消さない(見積もりにだけ出す)。
      clean_docker() {
        echo "== docker"
        if ! has docker; then
          item "(無し)" "-" "docker が入っていない"
          return 0
        fi
        local df
        if ! df="$(docker system df --format '{{.Type}}\t{{.Reclaimable}}' 2>/dev/null)"; then
          item "(停止中)" "-" "docker の daemon に繋がらない(colima start してから)"
          return 0
        fi
        reclaimable() { printf '%s\n' "$df" | awk -F'\t' -v t="$1" '$1 == t { sub(/ .*/, "", $2); print $2 }'; }
        # until はコンテナ・イメージでは作られた時刻で判定する(pull した日や止めた日ではない)。
        local container_until="24h" age=() what="全部"
        if [ -n "$older_h" ]; then
          container_until="''${older_h}h"
          age=(--filter "until=''${older_h}h")
          what="のうち ''${older_h}h より前に作られたもの"
        fi
        item containers "$(reclaimable Containers)" "docker container prune -f --filter until=$container_until(止まっていて $container_until より前に作られたもの)"
        item images "$(reclaimable Images)" "docker image prune -a -f ''${age[*]}(コンテナから使われていないもの$what。次回は pull し直し)"
        item build-cache "$(reclaimable 'Build Cache')" "docker builder prune -a -f ''${age[*]}(次回のビルドは遅くなる)"
        item volumes "$(reclaimable 'Local Volumes')" "(消さない。要らなければ docker volume ls から手で)"
        [ -z "$older_h" ] || echo "  (大きさは docker system df の値で、期間の絞り込みは反映していない)"
        run docker container prune -f --filter "until=$container_until"
        run docker image prune -a -f "''${age[@]}"
        run docker builder prune -a -f "''${age[@]}"
        # colima の VM のディスクは sparse なので、VM の中で空けただけでは Mac 側の空きは戻らない。
        # fstrim で未使用ブロックを返す(放っておいても VM の fstrim.timer が週 1 回やる)。
        if [ "$apply" = 1 ] && has colima && [ "$(docker context show 2>/dev/null)" = colima ]; then
          run colima ssh -- sudo fstrim -v /var/lib/docker
        fi
      }

      # target はビルド成果物のときだけ(sbt / Cargo / Maven / dbt と、sbt の project/ の中)。
      is_build_target() {
        local parent
        parent="$(dirname "$1")"
        [ "$(basename "$parent")" = project ] && return 0
        local f
        for f in build.sbt Cargo.toml pom.xml dbt_project.yml; do
          [ -e "$parent/$f" ] && return 0
        done
        return 1
      }

      clean_src() {
        echo "== src"
        local root list d name recent=0
        root="$(ghq root 2>/dev/null || echo "$HOME/src")"
        [ -d "$root" ] || { item "(無し)" "-" "$root"; return 0; }
        list="$(mktemp)"
        while IFS= read -r -d "" d; do
          if [ "$(basename "$d")" = target ] && ! is_build_target "$d"; then
            continue
          fi
          # backend が local だと .terragrunt-cache の中に state の唯一の実体があるので消さない。
          # .terraform 直下の terraform.tfstate は remote backend の接続設定なので数えない。
          if [ "$(basename "$d")" != node_modules ] && [ "$(basename "$d")" != target ] \
            && [ -n "$(find "$d" -name terraform.tfstate ! -path '*/.terraform/terraform.tfstate' -print -quit 2>/dev/null)" ]; then
            echo "  (残す: terraform.tfstate がある $d)"
            continue
          fi
          # 直下と 1 つ下のどれかが期間内に更新されていれば、最近使っているとみなして残す
          # (node_modules は install、.terraform は init、target はビルドで更新される)。
          if [ -n "$older_h" ] && [ -n "$(find "$d" -maxdepth 2 -mmin "-$((older_h * 60))" -print -quit 2>/dev/null)" ]; then
            recent=$((recent + 1))
            continue
          fi
          printf '%s\0' "$d" >>"$list"
        done < <(find -H "$root" -name .git -prune -o -type d \
          \( -name .terragrunt-cache -o -name .terraform -o -name node_modules -o -name target \) -prune -print0)
        [ "$recent" -eq 0 ] || echo "  (残す: ''${older_h}h 以内に更新された $recent 個)"
        for name in .terragrunt-cache .terraform node_modules target; do
          local n s
          n="$(tr '\0' '\n' <"$list" | grep -c "/$name\$")" || true
          [ "$n" -gt 0 ] || continue
          # xargs が du を何回かに分けても合計できるよう、KiB で足し上げる。
          s="$(tr '\0' '\n' <"$list" | grep "/$name\$" | tr '\n' '\0' | xargs -0 du -sk 2>/dev/null \
            | awk '{s += $1} END {printf "%.1fG", s / 1048576}')" || true
          item "$name" "$s" "$n 個($root 配下)"
        done
        if [ "$apply" = 1 ] && [ -s "$list" ]; then
          echo "  + rm -rf(上の一覧)"
          xargs -0 rm -rf <"$list" || echo "  !!! 一部消せなかった" >&2
        fi
        rm -f "$list"
      }

      before="$(df -Ph "$HOME" | awk 'NR==2 {print $4}')"
      for t in "''${targets[@]}"; do
        "clean_$t"
      done
      if [ "$apply" = 1 ]; then
        echo "空き: $before -> $(df -Ph "$HOME" | awk 'NR==2 {print $4}')"
      else
        echo "見積もりだけ。消すには -y を付ける(例: disk-cleanup -y caches)"
      fi
    '';
  };
in
{
  home.packages = [ diskCleanup ];
}
