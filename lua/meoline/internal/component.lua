local Theme = require('meoline.internal.theme')

local Component = {}
local H = setmetatable({}, { __index = require('meoline.internal.utils') })

---@class __meoline_component
---@field hl? string
---@field on_click? (string|integer)[]
---@field raw? boolean
---@field width? integer

---@param res string[]
---@param component __meoline_component
---@return string[]
Component.eval = function(res, component)
  local hl, on_click = component.hl, component.on_click
  if on_click then
    H.list_append(res, '%@', on_click[1])
    for i = 2, #on_click do
      H.list_append(res, ".with'", tostring(on_click[i]), "'") -- currying callback
    end
    res[#res + 1] = '@'
  end
  if hl then H.list_append(res, '%#', Theme.get_hl(hl), '#') end

  if component.raw then
    for _, str in ipairs(component) do
      res[#res + 1] = str
    end
  else
    local escape = H.escape
    for _, child in ipairs(component) do
      if type(child) == 'table' then
        Component.eval(res, child)
      elseif child then
        res[#res + 1] = escape(tostring(child))
      end
    end
  end

  if hl then res[#res + 1] = '%##' end
  if on_click then res[#res + 1] = '%T' end

  return res
end

---@param component __meoline_component
---@return integer
Component.width = function(component)
  if component.width then return component.width end

  local width, strwidth = 0, H.strwidth
  for _, child in ipairs(component) do
    if type(child) == 'table' then
      width = width + Component.width(child)
    elseif child then
      width = width + strwidth(tostring(child))
    end
  end

  component.width = width
  return width
end

---@param func fun(mod:string,button:string,n_clicks:integer,...:integer)
Component.make_callback = function(func) return setmetatable({ func = func }, H.callback_metatable) end
H.callback_metatable = {
  -- Call `func()` to invoke the actual callback.
  __call = function(self, _, n_clicks, button, mod)
    local func, args = rawget(self, 'func'), rawget(self, 'args') or {}
    return func(mod, button, n_clicks, unpack(args))
  end,
  -- Call `func.with'<integer>'` to push an argument (currying).
  __index = function(self, key)
    if key ~= 'with' then error('invalid key to callback: ' .. key) end
    return function(n)
      local func, args = rawget(self, 'func'), rawget(self, 'args') or {}
      table.insert(args, tonumber(n))
      return setmetatable({ func = func, args = args }, H.func_metatable)
    end
  end,
}

return Component
