local new_set, expect = MiniTest.new_set, MiniTest.expect
local eq = expect.equality

local Component
local T = new_set({
  hooks = {
    pre_once = function()
      package.loaded['meoline.internal.component'] = nil
      Component = require('meoline.internal.component')
    end,
  },
})

-- Component.eval --------------------------------------------------------------
T['eval'] = new_set()
T['eval']['str'] = function() eq(Component.eval_str({ 'str1', 'str2' }), 'str1str2') end
T['eval']['escape'] = function() eq(Component.eval_str({ '%S', '%L' }), '%%S%%L') end
T['eval']['raw'] = function() eq(Component.eval_str({ raw = true, '%S', '%<' }), '%S%<') end
T['eval']['hl'] = function() eq(Component.eval_str({ hl = 'group', 'text' }), '%#group#text%##') end

T['eval']['on_click without arguments'] = function()
  local compo = { on_click = { 'v:lua.callback' }, 'text' }
  eq(Component.eval_str(compo), '%@v:lua.callback@text%T')
end
T['eval']['on_click with one argument'] = function()
  local compo = { on_click = { 'v:lua.callback', 1 }, 'text' }
  eq(Component.eval_str(compo), "%@v:lua.callback.with'1'@text%T")
end
T['eval']['on_click with two arguments'] = function()
  local compo = { on_click = { 'v:lua.callback', 1, 2 }, 'text' }
  eq(Component.eval_str(compo), "%@v:lua.callback.with'1'.with'2'@text%T")
end

T['eval']['nested'] = function()
  local compo = {
    { hl = 'group1', 'text1' },
    ' ',
    { on_click = 'v:lua.callback1', 'text2' },
    ' ',
    {
      { raw = true, '%S' },
      ' ',
      { 'text3', '%text4' },
    },
  }
  eq(Component.eval_str(compo), '%#group1#text1%## %@v:lua.callback1@text2%T %S text3%%text4')
end

-- Component.width -------------------------------------------------------------
T['width'] = new_set()
T['width']['ascii'] = function() eq(Component.width({ '123', '456', '789' }), 9) end
T['width']['non-ascii'] = function() eq(Component.width({ '一二三', '四五六' }), 12) end
T['width']['nested'] = function()
  eq(Component.width({ '一二三', { '123', { '456' }, '789' }, '四五六' }), 21)
end

-- Component.truncate ----------------------------------------------------------
T['truncate'] = new_set()
T['truncate']['ascii left'] = function()
  eq(Component.truncate({ '123', '456', '789' }, 1, -1), { false, false, '9', width = 1 })
  eq(Component.truncate({ '123', '456', '789' }, 5, -1), { false, '56', '789', width = 5 })
  eq(Component.truncate({ '123', '456', '789' }, 7, -1), { '3', '456', '789', width = 7 })
  eq(Component.truncate({ '123', '456', '789' }, 7, -1, '#'), { '3', '456', '789', width = 7 })
end
T['truncate']['ascii right'] = function()
  eq(Component.truncate({ '123', '456', '789' }, 1, 1), { '1', false, false, width = 1 })
  eq(Component.truncate({ '123', '456', '789' }, 5, 1), { '123', '45', false, width = 5 })
  eq(Component.truncate({ '123', '456', '789' }, 7, 1), { '123', '456', '7', width = 7 })
  eq(Component.truncate({ '123', '456', '789' }, 7, 1, '#'), { '123', '456', '7', width = 7 })
end
T['truncate']['non-ascii left'] = function()
  eq(Component.truncate({ '一二三', '四五六' }, 1, -1), { false, ' ', width = 1 })
  eq(Component.truncate({ '一二三', '四五六' }, 7, -1), { ' ', '四五六', width = 7 })
  eq(Component.truncate({ '一二三', '四五六' }, 7, -1, '#'), { '#', '四五六', width = 7 })
end
T['truncate']['non-ascii right'] = function()
  eq(Component.truncate({ '一二三', '四五六' }, 1, 1), { ' ', false, width = 1 })
  eq(Component.truncate({ '一二三', '四五六' }, 7, 1), { '一二三', ' ', width = 7 })
  eq(Component.truncate({ '一二三', '四五六' }, 7, 1, '#'), { '一二三', '#', width = 7 })
end

T['truncate']['nested left'] = function()
  eq(
    Component.truncate({ { '123' }, '四五', { '六七' }, { '八九' } }, 9, -1),
    { false, ' ', { '六七', width = 4 }, { '八九', width = 4 }, width = 9 }
  )
  eq(
    Component.truncate({ { '123' }, '四五', { '六七' }, { '八九' } }, 8, -1),
    { false, false, { '六七', width = 4 }, { '八九', width = 4 }, width = 8 }
  )
end
T['truncate']['nested right'] = function()
  eq(
    Component.truncate({ { '123' }, '四五', { '六七' }, { '八九' } }, 9, 1),
    { { '123', width = 3 }, '四五', { '六', width = 2 }, false, width = 9 }
  )
  eq(
    Component.truncate({ { '123' }, '四五', { '六七' }, { '八九' } }, 8, 1),
    { { '123', width = 3 }, '四五', { ' ', width = 1 }, false, width = 8 }
  )
end

T['truncate']['empty'] = function()
  eq(Component.truncate({}, 7, 1), { width = 0 })
  eq(Component.truncate({}, 7, -1), { width = 0 })
  eq(Component.truncate({ '1', '2', '3' }, 0, 1), { false, false, false, width = 0 })
  eq(Component.truncate({ '1', '2', '3' }, 0, -1), { false, false, false, width = 0 })
end
T['truncate']['do nothing if too short'] = function()
  eq(Component.truncate({ '123' }, 7, 1), { '123', width = 3 })
  eq(Component.truncate({ '123' }, 7, -1), { '123', width = 3 })
  eq(Component.truncate({ '一二三' }, 7, 1), { '一二三', width = 6 })
  eq(Component.truncate({ '一二三' }, 7, -1), { '一二三', width = 6 })
end

-- Component.callback ----------------------------------------------------------
T['callback'] = new_set()
T['callback']['without argument'] = function()
  local cb = Component.make_callback(function(...) eq({ ... }, { 'mod', 'button', 0 }) end)
  cb(_, 0, 'button', 'mod')
end
T['callback']['with one argument'] = function()
  local cb = Component.make_callback(function(...) eq({ ... }, { 'mod', 'button', 0, 1 }) end)
  cb.with('1')(_, 0, 'button', 'mod')
end
T['callback']['with two arguments'] = function()
  local cb = Component.make_callback(function(...) eq({ ... }, { 'mod', 'button', 0, 1, 2 }) end)
  cb.with('1').with('2')(_, 0, 'button', 'mod')
end

return T
