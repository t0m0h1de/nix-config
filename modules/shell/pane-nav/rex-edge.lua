-- pane-nav の Rex 側。内側(nvim / herdr / tmux)が自分の端まで来たときに `rex do` で呼ばれ、
-- Rex のペインを 1 つ動かす。
--   args: dir=left|right|up|down
--         programs=herdr,tmux,nvim,...  内側として Rex のペインの前で動いているはずのプログラム名
--         block=<REX_BLOCK>             分かっていれば、そのペインを優先する
--
-- 呼び出し元(herdr や tmux のサーバー)の REX_BLOCK は、サーバーを起こしたペインのもので当てにならない。
-- そこで「今フォーカスされているペインの前で programs のどれかが動いているセッション」を探して動かす。
local terminal_methods = "process"
local dir = rex.args.dir
local hint = rex.args.block or ""
local wanted = {}
for name in string.gmatch(rex.args.programs or "", "[^,]+") do wanted[name] = true end

local function foreground(session_id, block_id)
  local r = rex.call("block.method", {
    session_id = session_id, block_id = block_id, method = terminal_methods, args = {},
  })
  return r and r.foreground and string.lower(r.foreground.name or "") or ""
end

local function focused_block(session_id)
  -- スクリプトの接続は、セッションに attach してからでないと読み書きできない。
  local attached = rex.call("session.attach", { session_id = session_id })
  local view = attached and attached.view
  if not view then return nil end
  for _, w in ipairs(view.windows or {}) do
    if w.window_id == view.active_window_id then return w.focused_block_id end
  end
end

local target
local list = rex.call("session.list") or {}
for _, s in ipairs(list.sessions or {}) do
  local b = focused_block(s.session_id)
  if b and wanted[foreground(s.session_id, b)] then
    if not target or b == hint then target = { session_id = s.session_id, block_id = b } end
  end
end

if not target then return { moved = false } end
rex.call("session.focus_direction", { session_id = target.session_id, direction = dir })
return { moved = true, session_id = target.session_id }
