local new_set, expect = MiniTest.new_set, MiniTest.expect
local eq = expect.equality

local Utils
local T = new_set({
  hooks = {
    pre_once = function()
      package.loaded['meoline.internal.utils'] = nil
      Utils = require('meoline.internal.utils')
    end,
  },
})

-- Utils.truncate_str ----------------------------------------------------------
T['truncate_str'] = new_set()
T['truncate_str']['left with ascii'] = function()
  eq({ Utils.truncate_str('123456789', 1, -1) }, { '9', 1 })
  eq({ Utils.truncate_str('123456789', 7, -1) }, { '3456789', 7 })
  eq({ Utils.truncate_str('123456789', 7, -1, '#') }, { '3456789', 7 })
end
T['truncate_str']['right with ascii'] = function()
  eq({ Utils.truncate_str('123456789', 1, 1) }, { '1', 1 })
  eq({ Utils.truncate_str('123456789', 7, 1) }, { '1234567', 7 })
  eq({ Utils.truncate_str('123456789', 7, 1, '#') }, { '1234567', 7 })
end
T['truncate_str']['left with non-ascii'] = function()
  eq({ Utils.truncate_str('一二三四五六', 1, -1) }, { ' ', 1 })
  eq({ Utils.truncate_str('一二三四五六', 7, -1) }, { ' 四五六', 7 })
  eq({ Utils.truncate_str('一二三四五六', 7, -1, '#') }, { '#四五六', 7 })
end
T['truncate_str']['right with non-ascii'] = function()
  eq({ Utils.truncate_str('一二三四五六', 1, 1) }, { ' ', 1 })
  eq({ Utils.truncate_str('一二三四五六', 7, 1) }, { '一二三 ', 7 })
  eq({ Utils.truncate_str('一二三四五六', 7, 1, '#') }, { '一二三#', 7 })
end

T['truncate_str']['empty'] = function()
  eq({ Utils.truncate_str('', 7, 1) }, { '', 0 })
  eq({ Utils.truncate_str('', 7, -1) }, { '', 0 })
  eq({ Utils.truncate_str('123', 0, 1) }, { '', 0 })
  eq({ Utils.truncate_str('123', 0, -1) }, { '', 0 })
end
T['truncate_str']['do nothing if too short'] = function()
  eq({ Utils.truncate_str('123', 7, 1) }, { '123', 3 })
  eq({ Utils.truncate_str('123', 7, -1) }, { '123', 3 })
  eq({ Utils.truncate_str('一二三', 7, 1) }, { '一二三', 6 })
  eq({ Utils.truncate_str('一二三', 7, -1) }, { '一二三', 6 })
end

-- Utils.tbl_* ----------------------------------------------------------------
T['tbl_merge'] = function()
  eq(Utils.tbl_merge({}, { [1] = 2, c = true }), { [1] = 2, c = true })
  eq(Utils.tbl_merge({ a = 1, c = false }, { [1] = 2, c = true }), { [1] = 2, a = 1, c = true })
end
T['tbl_update'] = function()
  eq(Utils.tbl_update({}, { [1] = 2, c = false }), { [1] = 2, c = false })
  eq(Utils.tbl_update({ a = 1, c = false }, { [1] = 2, c = true }), { [1] = 2, a = 1, c = false })
end

-- Utils.list_* ----------------------------------------------------------------
T['list_extend'] = function()
  eq(Utils.list_extend({}, {}), {})
  eq(Utils.list_extend({}, { 1 }), { 1 })
  eq(Utils.list_extend({ 1 }, {}), { 1 })
  eq(Utils.list_extend({ 1 }, { 2 }), { 1, 2 })
end
T['list_reverse'] = function()
  eq(Utils.list_reverse({}), {})
  eq(Utils.list_reverse({ 1, 2 }), { 2, 1 })
  eq(Utils.list_reverse({ 1, 2, 3 }), { 3, 2, 1 })
end

-- Utils.* ---------------------------------------------------------------------
T['strwidth'] = new_set()
T['strwidth']['ascii'] = function() eq(Utils.strwidth('123456789'), 9) end
T['strwidth']['non-ascii'] = function() eq(Utils.strwidth('一二三四五六'), 12) end

return T
