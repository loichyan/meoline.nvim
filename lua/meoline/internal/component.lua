local Theme = require('meoline.internal.theme')

local Component = {}
local H = setmetatable({}, { __index = require('meoline.internal.utils') })

---@class __meoline_component
---@field hl? string     -- highlight group
---@field raw? boolean   -- prevent strings being escaped
---@field width? integer -- total display width
---@field on_click? (string|integer)[]|string -- callback invoked on click
---@field [...] __meoline_component|any -- child components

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
    -- Convert {callback, arg1, arg2}
    --      to "%@callback.with'arg1'.with'arg2'"
    if type(on_click) == 'string' then on_click = { on_click } end
    list_append(res, '%@', on_click[1])
    for i = 2, #on_click do
      list_append(res, ".with'", tostring(on_click[i]), "'") -- currying callback
    end
    res[#res + 1] = '@'
  end
  if hl then list_append(res, '%#', Theme.get_hl(hl), '#') end

  local escape = not component.raw and H.escape or function(str) return str end
  for _, child in ipairs(component) do
    if type(child) == 'table' then
      eval(child, res)
    elseif child then
      res[#res + 1] = escape(tostring(child))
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
  local strwidth, compowidth = H.strwidth, Component.width

  local width = 0
  for _, child in ipairs(component) do
    if type(child) == 'table' then
      width = width + compowidth(child)
    elseif child then
      width = width + strwidth(tostring(child))
    end
  end

  component.width = width -- cache calculated width
  return width
end

---Truncates a component by display width.
---@param component __meoline_component
---@param maxwid integer
---@param dir integer
---@param fillchar? string
---@return __meoline_component,integer
Component.truncate = function(component, maxwid, dir, fillchar)
  local truncate_str, truncate = H.truncate_str, Component.truncate

  local from, to, step
  if dir < 0 then
    from, to, step = #component, 1, -1
  elseif dir > 0 then
    from, to, step = 1, #component, 1
  else
    error('truncate from center is not supported')
  end

  -- From left to right (or right to left), add each child component until we
  -- exceed the max width.
  local width = 0
  for i = from, to, step do
    local child, childwid = component[i], 0
    if type(child) == 'table' then
      component[i], childwid = truncate(child, maxwid, dir, fillchar)
    elseif child then
      component[i], childwid = truncate_str(tostring(child), maxwid, dir, fillchar)
    end

    if childwid == 0 then component[i] = false end
    if maxwid > childwid then
      width = width + childwid
      from, maxwid = from + step, maxwid - childwid
    else
      -- Clear all rest children since no sufficient space.
      for j = from + step, to, step do
        component[j] = false
      end
      width = width + maxwid
      break
    end
  end

  component.width = width -- update display width
  return component, width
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
