-- rex-mute: 名前が決まった語で始まるタブ(window)を、Rex.app でミュートする見張り。
--
--   rex --autostart=false do rex-mute.lua --all prefixes=下働き[,ほかの語...]
--
-- ミュートしたタブは、エージェントが終わっても通知・音・バッジを出さない(Rex.app の「Mute Tab」。
-- client.tab.mute)。秘書の下働き(「🧹 下働き(haiku)」など)は秘書が結果を拾うので、人への通知は要らない。
-- 下働きは作り直されるたびに新しいタブになるので、タブができたとき・名前が変わったときに毎回ミュートする。
-- 名前は先頭の絵文字・記号・空白を落としてから比べる。名前が外れても、ミュートは外さない。
-- ミュートはアプリ側の設定(defaults の Workspace.mutedTabs)に残る。アプリに頼むので Remote Control が要る
-- (modules/shell/rex.nix)。アプリが繋がっていないときにできたタブは、アプリが繋がったときに拾う。
-- 常駐は launchd(modules/shell/rex.nix の launchd.agents.rex-mute)。
local prefixes = {}
for p in string.gmatch(rex.args.prefixes or "", "[^,]+") do
  table.insert(prefixes, p)
end
if #prefixes == 0 then
  error("rex-mute: prefixes=<語>[,<語>...] を渡す")
end

-- 先頭の飾りを落とす。4 バイトの絵文字(🧹 など)、U+2000〜U+2FFF の記号(✳ や回転の点字)、
-- 異体字セレクタ、ASCII の空白と記号。日本語の文字は U+3000 以降なので残る。
local function strip(s)
  local prev
  repeat
    prev = s
    s = s:gsub("^[\240-\244][\128-\191][\128-\191][\128-\191]", "")
    s = s:gsub("^\226[\128-\191][\128-\191]", "")
    s = s:gsub("^\239\184\143", "")
    s = s:gsub("^[%s%p]+", "")
  until s == prev
  return s
end

local function matches(label)
  if not label or label == "" then return false end
  local s = strip(label)
  for _, p in ipairs(prefixes) do
    if s:sub(1, #p) == p then return true end
  end
  return false
end

local function apps()
  local ok, r = pcall(rex.call, "client.list", { kinds = { "app" } })
  local out = {}
  for _, c in ipairs(ok and r and r.clients or {}) do
    if (c.connection_state or "connected") == "connected" then table.insert(out, c.client_id) end
  end
  return out
end

local function mute(session_id, window_id, label)
  if not window_id or not matches(label) then return end
  for _, client_id in ipairs(apps()) do
    local ok, err = pcall(rex.call, "client.perform", {
      client_id = client_id, action = "client.tab.mute", session_id = session_id,
      args = { muted = true, window_id = window_id },
    })
    if not ok then io.stderr:write("rex-mute: ", tostring(label), ": ", tostring(err), "\n") end
  end
end

-- 今あるタブを全部見る(起動時と、アプリが繋がったとき)。
local function sweep()
  local ok, list = pcall(rex.call, "session.list")
  for _, s in ipairs(ok and list and list.sessions or {}) do
    -- 接続はセッションに attach してからでないと、そのセッションを読めない。
    local oka, a = pcall(rex.call, "session.attach", { session_id = s.session_id })
    for _, w in ipairs(oka and a and a.view and a.view.windows or {}) do
      mute(s.session_id, w.window_id, w.label)
    end
  end
end

rex.on("window_created", function(ctx, ev)
  local p = ev.payload or {}
  mute(ctx.session_id, p.window_id, p.label)
end)

rex.on("window_label_changed", function(ctx, ev)
  local p = ev.payload or {}
  mute(ctx.session_id, p.window_id, p.label)
end)

rex.on("client_joined", function(ctx, ev)
  local c = ev.payload and ev.payload.client or {}
  local kind = c.info and c.info.kind
  if kind == nil or kind == "app" then sweep() end
end)

sweep()
