-- rex-agents-collect: rex-agents の一覧の材料を、1 回の `rex do` でまとめて集める。
--
--   rex --autostart=false do rex-agents-collect.lua --json
--
-- ブロックごとに rex の CLI を何度も起動すると、67 ブロックで 2 秒ほどかかる(ほとんどがプロセスの起動)。
-- サーバーとの 1 本の接続の中で呼べば、その分がなくなる。判定や表示の整形は rex-agents(jq)で行う。
--
-- 返す値: { blocks = { { session_id, session_label, window_id, window_label, block_id,
--                        process, last_exit, records, title }, ... },
--          sessions = { { session_id, session_label, windows }, ... } }
--   (Rex 上の並び: セッション順 → タブ順)
-- process は前面のプロセス(name, argv0, path, cwd)、records は program_status の記録。
-- last_exit は、プログラムが終わって画面だけ残っているブロックの終了の様子(動いていれば nil)。
-- title は、タブに名前が無い(Rex の既定の「Window 1a2b3c4d」)ときだけ取る。
-- sessions はタブの数つき(rex-gc が空のセッションを見つけるのに使う)。
local function method(session_id, block_id, name)
  local ok, r = pcall(rex.call, "block.method", {
    session_id = session_id, block_id = block_id, method = name, args = {},
  })
  if ok then return r end
  return nil
end

local out, sessions = {}, {}
local list = rex.call("session.list") or {}
for _, s in ipairs(list.sessions or {}) do
  local sid = s.session_id
  -- 接続はセッションに attach してからでないと、そのセッションを読めない。
  local ok, attached = pcall(rex.call, "session.attach", { session_id = sid })
  local view = ok and attached and attached.view or {}
  local wlabels, worder = {}, {}
  for i, w in ipairs(view.windows or {}) do
    wlabels[w.window_id] = w.label or ""
    worder[w.window_id] = i
  end
  table.insert(sessions, {
    session_id = sid, session_label = s.label or "(no label)", windows = #(view.windows or {}),
  })
  local okb, bl = pcall(rex.call, "session.list_blocks", { session_id = sid })
  local blocks = {}
  for _, b in ipairs(okb and bl and bl.blocks or {}) do
    if b.window_id and worder[b.window_id] then table.insert(blocks, b) end
  end
  -- タブの順に並べる(同じタブの中は返ってきた順)。
  for i, b in ipairs(blocks) do b._i = i end
  table.sort(blocks, function(x, y)
    if worder[x.window_id] ~= worder[y.window_id] then return worder[x.window_id] < worder[y.window_id] end
    return x._i < y._i
  end)
  for _, b in ipairs(blocks) do
    local proc = method(sid, b.block_id, "process")
    if proc then
      local st = method(sid, b.block_id, "program_status")
      local wlabel = wlabels[b.window_id] or ""
      local title = nil
      if wlabel == "" or string.match(wlabel, "^Window %x%x%x%x%x%x%x%x$") then
        local t = method(sid, b.block_id, "title")
        title = t and t.title or ""
      end
      local fg = proc.foreground or {}
      table.insert(out, {
        session_id = sid,
        session_label = s.label or "(no label)",
        window_id = b.window_id,
        window_label = wlabel,
        block_id = b.block_id,
        process = { name = fg.name, argv0 = fg.argv0, path = fg.path, cwd = fg.cwd },
        last_exit = (proc.foreground == nil) and proc.last_exit or nil,
        records = st and st.records or {},
        title = title,
      })
    end
  end
end
return { blocks = out, sessions = sessions }
