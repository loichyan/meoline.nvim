local Theme = require('meoline.internal.theme')

local Component = {}
local H = setmetatable({}, { __index = require('meoline.internal.utils') })

---@class __meoline_component
---@field hl? string
---@field on_click? (string|integer)[]|string
---@field raw? boolean
---@field width? integer

---Converts a component to a 'statusline' format string.
---@param component __meoline_component
---@return string
Component.eval_str = function(component) return table.concat(Component.eval(component)) end

---Converts a component to a list of 'statusline' format string segments.
---@param component __meoline_component
---@param res? string[]
---@return string[]
Component.eval = function(component, res)
  local eval, list_append = Component.eval, H.list_append
  res = res or {}

  local hl, on_click = component.hl, component.on_click
  if on_click then
    if type(on_click) == 'string' then on_click = { on_click } end
    list_append(res, '%@', on_click[1])
    for i = 2, #on_click do
      list_append(res, ".with'", tostring(on_click[i]), "'") -- currying callback
    end
    res[#res + 1] = '@'
  end
  if hl then list_append(res, '%#', Theme.get_hl(hl), '#') end

  local escape = not component.raw and H.escape or nil
  for _, child in ipairs(component) do
    if type(child) == 'table' then
      eval(child, res)
    elseif child then
      res[#res + 1] = escape and escape(tostring(child)) or tostring(child)
    end
  end

  if hl then res[#res + 1] = '%##' end
  if on_click then res[#res + 1] = '%T' end

  return res
end

---Returns the display width of a component.
---@param component __meoline_component
---@return integer
Component.width = function(component)
  if component.width then return component.width end
  local strwidth, getwidth = H.strwidth, Component.width

  local width = 0
  for _, child in ipairs(component) do
    if type(child) == 'table' then
      width = width + getwidth(child)
    elseif child then
      width = width + strwidth(tostring(child))
    end
  end

  component.width = width
  return width
end

---Creates a callback function that can be used by a component.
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
      return setmetatable({ func = func, args = args }, H.callback_metatable)
    end
  end,
}

return Component
