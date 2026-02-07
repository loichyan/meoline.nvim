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
local out = function(list) return vim.tbl_map(strcompo, list) end
local new = function()
  return Scrollable.new({
    builder = strcompo,
    trunc_left = { '<' },
    trunc_right = { '>' },
  })
end

-- Scrollable.scroll -----------------------------------------------------------
T['scroll to left'] = function()
  local state, opts = new(), { maxwidth = 4, landmark = 3 }

  eq({ state.anchor_idx, state.force_anchor }, { 1, false })
  eq(state:build({ '123', ' ', '456' }, opts), out({ '<', '456' }))
  eq({ state.anchor_idx, state.force_anchor }, { 3, false })

  state:scroll(-1)
  eq({ state.anchor_idx, state.force_anchor }, { 2, true })
  eq(state:build({ '123', ' ', '456' }, opts), out({ '<', ' ', '4', '>' }))
  eq({ state.anchor_idx, state.force_anchor }, { 2, true })

  state:unscroll()
  eq({ state.anchor_idx, state.force_anchor }, { 2, false })
  eq(state:build({ '123', ' ', '456' }, opts), out({ '<', '456' }))
  eq({ state.anchor_idx, state.force_anchor }, { 3, false })

  state:scroll(-2)
  eq({ state.anchor_idx, state.force_anchor }, { 1, true })
  eq(state:build({ '123', ' ', '456' }, opts), out({ '123', '>' }))
  eq({ state.anchor_idx, state.force_anchor }, { 1, true })

  state:unscroll()
  eq({ state.anchor_idx, state.force_anchor }, { 1, false })
  eq(state:build({ '123', ' ', '456' }, opts), out({ '<', '456' }))
  eq({ state.anchor_idx, state.force_anchor }, { 3, false })
end

T['scroll to right'] = function()
  local state, opts = new(), { maxwidth = 4, landmark = 1 }

  eq({ state.anchor_idx, state.force_anchor }, { 1, false })
  eq(state:build({ '123', ' ', '456' }, opts), out({ '123', '>' }))
  eq({ state.anchor_idx, state.force_anchor }, { 1, false })

  state:scroll(1)
  eq({ state.anchor_idx, state.force_anchor }, { 2, true })
  eq(state:build({ '123', ' ', '456' }, opts), out({ '<', ' ', '4', '>' }))
  eq({ state.anchor_idx, state.force_anchor }, { 2, true })

  state:unscroll()
  eq({ state.anchor_idx, state.force_anchor }, { 2, false })
  eq(state:build({ '123', ' ', '456' }, opts), out({ '123', '>' }))
  eq({ state.anchor_idx, state.force_anchor }, { 1, false })

  state:scroll(2)
  eq({ state.anchor_idx, state.force_anchor }, { 3, true })
  eq(state:build({ '123', ' ', '456' }, opts), out({ '<', '456' }))
  eq({ state.anchor_idx, state.force_anchor }, { 3, true })

  state:unscroll()
  eq({ state.anchor_idx, state.force_anchor }, { 3, false })
  eq(state:build({ '123', ' ', '456' }, opts), out({ '123', '>' }))
  eq({ state.anchor_idx, state.force_anchor }, { 1, false })
end

-- Scrollable.build ------------------------------------------------------------
T['build'] = new_set()
T['build']['right truncated'] = function()
  eq(new():build({ '123', ' ', '456' }, { maxwidth = 5 }), out({ '123', ' ', '>' }))
  eq(new():build({ '123', ' ', '456' }, { maxwidth = 4 }), out({ '123', '>' }))
end
T['build']['left truncated'] = function()
  eq(new():build({ '123', ' ', '456' }, { maxwidth = 5, landmark = 3 }), out({ '<', ' ', '456' }))
  eq(new():build({ '123', ' ', '456' }, { maxwidth = 4, landmark = 3 }), out({ '<', '456' }))
end

T['build']['no truncation with enough space'] = function()
  eq(new():build({ '123', ' ', '456' }), out({ '123', ' ', '456' }))
  eq(new():build({ '123', ' ', '456' }, { maxwidth = 7 }), out({ '123', ' ', '456' }))
  eq(new():build({ '123', ' ', '456' }, { landmark = 2 }), out({ '123', ' ', '456' }))
end
T['build']['no truncation on landmark'] = function()
  eq(new():build({ '123', ' ', '456' }, { maxwidth = 1, landmark = 1 }), out({ '123', '>' }))
  eq(new():build({ '123', ' ', '456' }, { maxwidth = 1, landmark = 2 }), out({ '<', ' ', '>' }))
  eq(new():build({ '123', ' ', '456' }, { maxwidth = 1, landmark = 3 }), out({ '<', '456' }))
end

T['build']['auto scroll'] = function()
  local state, opts = new(), { maxwidth = 7, landmark = 3 }
  eq(state:build({ '12', '34', '56', '78' }, opts), out({ '12', '34', '56', '>' }))
  eq({ state.anchor_idx, state.force_anchor }, { 1, false })

  state:scroll(2)
  eq(state:build({ '12', '34', '56', '78' }, opts), out({ '<', '34', '56', '78' }))
  eq({ state.anchor_idx, state.force_anchor }, { 3, true })

  state:unscroll()
  eq(state:build({ '12', '34', '56', '78' }, opts), out({ '<', '34', '56', '78' }))
  eq({ state.anchor_idx, state.force_anchor }, { 3, false })
end

return T
