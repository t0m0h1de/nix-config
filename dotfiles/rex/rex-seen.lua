-- rex-seen: Rex のタブ(window)を「いつ見たか」を記録する見張り。rex-agents の既読に使う。
--
--   rex --autostart=false do rex-seen.lua --all path=<記録ファイル>
--
-- タブが切り替わる(active_window_changed)たびに「<window_id>\t<時刻>」を 1 行足す。
-- 時刻はローカル時刻の YYYY-MM-DDTHH:MM:SS(program_status の updated_at の先頭 19 文字と
-- 文字列のまま比べられる形)。rex.on は init.lua では動かない(設定ファイルにはイベントが来ない)ので、
-- `rex do` で常駐させる(modules/shell/rex.nix の launchd.agents.rex-seen)。
local path = rex.args.path
if not path or path == "" then
  error("rex-seen: path=<記録ファイル> を渡す")
end

local function mark(window_id)
  if not window_id or window_id == "" then return end
  local f = io.open(path, "a")
  if not f then return end
  f:write(window_id, "\t", os.date("%Y-%m-%dT%H:%M:%S"), "\n")
  f:close()
end

rex.on("active_window_changed", function(ctx, ev)
  mark(ev.payload and ev.payload.window_id)
end)
