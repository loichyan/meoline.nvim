local new_set, expect = MiniTest.new_set, MiniTest.expect
local eq = expect.equality

local Scrollable
local T = new_set({
  hooks = {
    pre_once = function()
      package.loaded['meoline.internal.scrollable'] = nil
      Scrollable = require('meoline.internal.scrollable')
    end,
  },
})

local strcompo = function(str) return { str, width = vim.api.nvim_strwidth(str) } end
local new = function()
  return Scrollable.new({ builder = strcompo, trunc_left = { '<' }, trunc_right = { '>' } })
end
local out = function(...)
  local items = { ... }
  local left = items[1] == '<' and strcompo('<')
  local right = items[#items] == '>' and strcompo('>')
  if left then table.remove(items, 1) end
  if right then table.remove(items, #items) end
  return { left, vim.tbl_map(strcompo, items), right }
end

-- Scrollable.scroll -----------------------------------------------------------
T['scroll'] = function()
  local state, opts = new(), { maxwidth = 5 }
  eq(state:build({ '12', '34', '56', '78' }, opts), out('12', '34', '>'))
  eq({ state.anchor, state.force_anchor }, { 1, false })

  -- no overflow
  state:scroll(-1)
  eq(state:build({ '12', '34', '56', '78' }, opts), out('12', '34', '>'))
  eq({ state.anchor, state.force_anchor }, { 1, true })

  state:scroll(1)
  eq(state:build({ '12', '34', '56', '78' }, opts), out('<', '34', '5', '>'))
  eq({ state.anchor, state.force_anchor }, { 2, true })

  state:scroll(1)
  eq(state:build({ '12', '34', '56', '78' }, opts), out('<', '56', '78'))
  eq({ state.anchor, state.force_anchor }, { 3, true })

  -- no overflow
  state:scroll(1)
  eq(state:build({ '12', '34', '56', '78' }, opts), out('<', '56', '78'))
  eq({ state.anchor, state.force_anchor }, { 3, true })

  state:scroll(-1)
  eq(state:build({ '12', '34', '56', '78' }, opts), out('<', '34', '5', '>'))
  eq({ state.anchor, state.force_anchor }, { 2, true })

  state:scroll(-1)
  eq(state:build({ '12', '34', '56', '78' }, opts), out('12', '34', '>'))
  eq({ state.anchor, state.force_anchor }, { 1, true })
end

T['autoscroll'] = function()
  local state, opts = new(), { maxwidth = 5, landmark = 1 }
  eq(state:build({ '12', '34', '56', '78' }, opts), out('12', '34', '>'))
  eq({ state.anchor, state.force_anchor }, { 1, false })

  opts.landmark = 2
  eq(state:build({ '12', '34', '56', '78' }, opts), out('12', '34', '>'))
  eq({ state.anchor, state.force_anchor }, { 1, false })

  opts.landmark = 3
  eq(state:build({ '12', '34', '56', '78' }, opts), out('<', '4', '56', '>'))
  eq({ state.anchor, state.force_anchor }, { -2, false })

  opts.landmark = 4
  eq(state:build({ '12', '34', '56', '78' }, opts), out('<', '56', '78'))
  eq({ state.anchor, state.force_anchor }, { -1, false })

  opts.landmark = 3
  eq(state:build({ '12', '34', '56', '78' }, opts), out('<', '56', '78'))
  eq({ state.anchor, state.force_anchor }, { -1, false })

  opts.landmark = 2
  eq(state:build({ '12', '34', '56', '78' }, opts), out('<', '34', '5', '>'))
  eq({ state.anchor, state.force_anchor }, { 2, false })

  opts.landmark = 1
  eq(state:build({ '12', '34', '56', '78' }, opts), out('12', '34', '>'))
  eq({ state.anchor, state.force_anchor }, { 1, false })
end

-- Scrollable.build ------------------------------------------------------------
T['build'] = new_set()
T['build']['right truncated'] = function()
  eq(new():build({ '123', ' ', '456' }, { maxwidth = 5 }), out('123', ' ', '>'))
  eq(new():build({ '123', ' ', '456' }, { maxwidth = 4 }), out('123', '>'))
end
T['build']['left truncated'] = function()
  eq(new():build({ '123', ' ', '456' }, { maxwidth = 5, landmark = 3 }), out('<', ' ', '456'))
  eq(new():build({ '123', ' ', '456' }, { maxwidth = 4, landmark = 3 }), out('<', '456'))
end

T['build']['no truncation with enough space'] = function()
  eq(new():build({ '123', ' ', '456' }), out('123', ' ', '456'))
  eq(new():build({ '123', ' ', '456' }, { maxwidth = 7 }), out('123', ' ', '456'))
  eq(new():build({ '123', ' ', '456' }, { landmark = 2 }), out('123', ' ', '456'))
end
T['build']['no truncation on landmark'] = function()
  eq(new():build({ '123', ' ', '456' }, { maxwidth = 1, landmark = 1 }), out('123', '>'))
  eq(new():build({ '123', ' ', '456' }, { maxwidth = 1, landmark = 2 }), out('<', ' ', '>'))
  eq(new():build({ '123', ' ', '456' }, { maxwidth = 1, landmark = 3 }), out('<', '456'))
end

return T
