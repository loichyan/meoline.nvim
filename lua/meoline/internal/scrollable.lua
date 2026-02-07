local Component = require('meoline.internal.component')

---@class __meoline_scrollable: __meoline_scrollable_new
---@field private anchor_idx integer
---@field private force_anchor boolean
local Scrollable = {}
local H = setmetatable({}, { __index = require('meoline.internal.utils') })

---@class __meoline_scrollable_new
---Function used to convert an item to a component.
---@field builder fun(item):__meoline_component
---Component displayed when there are hidden items on the left.
---@field trunc_left __meoline_component
---Component displayed when there are hidden items on the right.
---@field trunc_right __meoline_component

---@class __meoline_scrollable_build
---Maximum total width of the output components. The leftmost and rightmost
---component may be truncated to fit this limit.
---@field maxwidth? integer
---Index of an item that should not be truncated if possible. This option will
---be ignored in scroll mode.
---@field landmark? integer

---@param opts __meoline_scrollable_new
---@return __meoline_scrollable
Scrollable.new = function(opts)
  local self = vim.tbl_extend('force', opts, { anchor_idx = 1, force_anchor = false })
  return setmetatable(self, { __index = Scrollable })
end

---Scrolls the viewport in the direction specified by `dir`: negative values
---to left and positive values to right. The absolute value of `dir` indicates
---how many items will be scrolled. After invoked, the instance enters scroll
---mode, which can be exited by `Scrollable.unscroll`. In scroll mode, the
---landmark item may be invisible due to the internal scroll state.
---@param dir integer
Scrollable.scroll = function(self, dir)
  self.anchor_idx = self.anchor_idx + dir
  self.force_anchor = true
end

---Exits the scroll mode and display the landmark item.
Scrollable.unscroll = function(self) self.force_anchor = false end

---Builds components based on the scroll state.
---@param items any[]
---@param opts? __meoline_scrollable_build
---@return __meoline_component[]
Scrollable.build = function(self, items, opts)
  local total, maxwid = #items, (opts or {}).maxwidth or math.huge
  local anchor_idx = math.max(1, math.min(total, self.anchor_idx))
  if total == 0 then return {} end

  local add_component = function(list, idx) -- build a component and insert it
    local compo = self.builder(items[idx])
    maxwid = maxwid - Component.width(compo)
    list[#list + 1] = compo
  end
  local add_trunc = function(trunc) -- reserve some space for a truncate component
    maxwid = maxwid - Component.width(trunc)
    return trunc
  end

  -- Insert the landmark item into the center list to prevent truncation. Note
  -- that in scroll mode, this will apply to the anchor item so that users can
  -- see the disered items by scrolling.
  local center, left, right = {}, {}, {}
  local landmark = not self.force_anchor and (opts or {}).landmark or anchor_idx
  add_component(center, landmark)
  -- First, we insert all items between the anchor item and the landmark item.
  -- With this approach, we can always draw the components starting from the
  -- anchor item if there is enough space, which helps prevent unexpected
  -- scrolling when a component is resized or when the landmark item changes.
  local start_idx, end_idx = landmark - 1, landmark + 1
  while maxwid > 0 and start_idx >= anchor_idx do
    add_component(left, start_idx)
    start_idx = start_idx - 1
  end
  -- Then we insert as many items as possible to fill the blank on the right of
  -- the landmark item.
  while maxwid > 0 and end_idx <= total do
    add_component(right, end_idx)
    end_idx = end_idx + 1
  end
  -- If there is still space on the right, we try scrolling the viewport to the
  -- left to fill the blank.
  local did_autoscroll
  while maxwid > 0 and start_idx >= 1 do
    add_component(left, start_idx)
    did_autoscroll, start_idx = true, start_idx - 1
  end

  -- If there are hidden items, we need to reserve some space for the truncate
  -- components.
  local trunc_left = start_idx >= 1 and add_trunc(self.trunc_left)
  local trunc_right = end_idx <= total and add_trunc(self.trunc_right)

  -- Normally, we start truncating from the right side to avoid truncation of
  -- the anchor item. But if we have scrolled automatically, we should start
  -- from the left side so that users can scroll to see the truncated content of
  -- the rightmost item.
  local trunc_order = did_autoscroll and -1 or 1
  for _ = 1, 2 do
    local list
    -- Even if there are no hidden items on the left (or the right), we should
    -- show the truncate component so users can click it to reveal the truncated
    -- content since the leftmost (or rightmost) item is only partially visible.
    if maxwid >= 0 then
      break
    elseif trunc_order < 0 and #left > 0 then
      list, trunc_left = left, trunc_left or add_trunc(self.trunc_left)
    elseif trunc_order > 0 and #right > 0 then
      list, trunc_right = right, trunc_right or add_trunc(self.trunc_right)
    end

    -- If `maxwid < 0`, the total width must exceed the upper limit, so we need
    -- to truncate leftmost (or rightmost) components in `list`.
    for i = #(list or {}), 1, -1 do
      local child = list[i]
      maxwid = maxwid + Component.width(child)
      if maxwid > 0 then
        Component.truncate(child, maxwid, trunc_order)
        maxwid = 0
        break
      elseif maxwid == 0 then
        list[i] = nil
        break
      else
        list[i] = nil
      end
    end

    -- Reverse the truncate direction and try again.
    trunc_order = -trunc_order
  end

  -- Maintain the scroll state.
  self.anchor_idx = did_autoscroll and anchor_idx or landmark - #left

  -- Merge all inserted items as well as truncate components into a single list.
  left[#left + 1], right[#right + 1] = trunc_left or nil, trunc_right or nil
  H.list_reverse(left) -- left-hand side items are inserted in reverse order
  return H.list_extend(left, H.list_extend(center, right))
end

return Scrollable
