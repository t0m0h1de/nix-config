# pane-nav <left|down|up|right> [--from nvim|herdr|tmux]
#
# Ctrl+h/j/k/l の移動で、内側の層が自分の端まで来たときに呼ぶ。外側へ順に 1 つずつ試す:
#   herdr のペイン → tmux のペイン → Rex のペイン
# どの層の中にいるかは環境変数で見る(HERDR_PANE_ID / TMUX)。--from には呼び出し元の層を渡し、
# その層は飛ばす(端なのはもう分かっているため)。どこにも動けなければ何もしない。
dir="${1:?usage: pane-nav <left|down|up|right> [--from nvim|herdr|tmux]}"
from="nvim"
if [ "${2:-}" = --from ]; then from="${3:-nvim}"; fi

case "$dir" in
  left) tmux_flag=-L ;;
  down) tmux_flag=-D ;;
  up) tmux_flag=-U ;;
  right) tmux_flag=-R ;;
  *) echo "pane-nav: unknown direction: $dir" >&2; exit 2 ;;
esac
case "$dir" in
  left) tmux_edge="#{pane_at_left}" ;;
  down) tmux_edge="#{pane_at_bottom}" ;;
  up) tmux_edge="#{pane_at_top}" ;;
  right) tmux_edge="#{pane_at_right}" ;;
esac

# herdr: 端でなければ herdr のペインを動かして終わり。
if [ "$from" != herdr ] && [ -n "${HERDR_PANE_ID:-}" ]; then
  herdr="${HERDR_BIN_PATH:-herdr}"
  [ -x "$herdr" ] || herdr="$(command -v herdr || true)"
  if [ -n "$herdr" ]; then
    at_edge=$("$herdr" pane edges --pane "$HERDR_PANE_ID" 2>/dev/null | jq -r --arg d "$dir" '.result.edges[$d] | tostring')
    if [ "$at_edge" = false ]; then
      exec "$herdr" pane focus --direction "$dir" --pane "$HERDR_PANE_ID"
    fi
  fi
fi

# tmux: 同じく、端でなければ tmux のペインを動かして終わり。
if [ "$from" != tmux ] && [ -n "${TMUX:-}" ] && command -v tmux >/dev/null; then
  if [ "$(tmux display-message -p "$tmux_edge" 2>/dev/null)" = 0 ]; then
    exec tmux select-pane "$tmux_flag"
  fi
fi

# Rex: Rex のターミナルの中(Rex が REX_BLOCK を渡している)で動いているときだけ、Rex のペインを動かす。
# Ghostty から使っているときに、裏で開いている Rex のペインを動かさないため。herdr / tmux のサーバーは、
# 起こしたターミナルの環境を引き継ぐので、Rex の中で起こしたものだけが対象になる。
# サーバーは起こさない(--autostart=false)。動けなければ黙って終わる。
[ -n "${REX_BLOCK:-}" ] || exit 0
command -v rex >/dev/null || exit 0
rex --autostart=false --timeout 2s "do" "@REX_EDGE@" \
  dir="$dir" programs="herdr,tmux,nvim,vim,vi,view" block="$REX_BLOCK" >/dev/null 2>&1 || true
