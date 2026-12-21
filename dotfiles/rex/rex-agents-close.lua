-- rex-agents-close: 開いているエージェント一覧(label が agents のフロート)を、全セッションから閉じる。
--
--   rex --autostart=false do rex-agents-close.lua keep=BLOCK_ID
--
-- 一覧は 1 つだけにする。rex-agents が開いたときに、自分(keep)以外を閉じる。
-- prefix+a のバインド(modules/shell/rex.nix)は今いるセッションしか見られない(バインドの中で
-- ほかのセッションに attach すると、アプリの表示が切り替わりかねない)ので、ほかのセッションの分はここで閉じる。
local keep = rex.args.keep or ""
local closed = {}
for _, s in ipairs((rex.call("session.list") or {}).sessions or {}) do
  -- 接続はセッションに attach してからでないと、そのセッションを読めない。
  pcall(rex.call, "session.attach", { session_id = s.session_id })
  local ok, bl = pcall(rex.call, "session.list_blocks", { session_id = s.session_id })
  for _, b in ipairs(ok and bl and bl.blocks or {}) do
    if b.label == "agents" and b.block_id ~= keep then
      if pcall(rex.call, "block.close", { session_id = s.session_id, block_id = b.block_id }) then
        table.insert(closed, b.block_id)
      end
    end
  end
end
return { closed = closed }
