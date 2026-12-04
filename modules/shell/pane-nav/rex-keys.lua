-- pane-nav: ctrl+h/j/k/l で Rex のペインを移動する。ただし前で動いているプログラムが自分でこのキーを
-- 使うとき(Vim/Neovim、herdr、tmux、fzf、ssh など)は、キーをそのまま中へ渡す。中のプログラムは
-- 自分の端まで来たら pane-nav を呼び、そこから Rex のペインが動く(rex-edge.lua)。
do
  local passthrough = {
    "^g?view$", "^g?l?n?vim?x?$", "^g?l?n?vim?x?diff$",
    "^tmux", "^herdr", "^fzf$", "^ssh$", "^mosh", "^et$",
  }
  local function passes(ctx)
    local r = rex.block.call("com.superlogical.terminal", "process", { block_id = ctx.block_id })
    local name = string.lower(r and r.foreground and r.foreground.name or "")
    for _, pat in ipairs(passthrough) do
      if string.find(name, pat) then return true end
    end
    return false
  end
  for key, dir in pairs({ h = "left", j = "down", k = "up", l = "right" }) do
    rex.bind("ctrl+" .. key, function(ctx, ev)
      if passes(ctx) then return false end
      rex.session.focus_direction{ session_id = ctx.session_id, direction = dir }
      return true
    end)
  end
end
