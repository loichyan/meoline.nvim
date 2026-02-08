local Component = require('meoline.internal.component')

---@class __meoline_scrollable: __meoline_scrollable_new
---@field private anchor integer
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
---Index of an item that should always be displayed and should not be truncated
---if possible. This option will be ignored in scroll mode.
---@field landmark? integer

---@param opts __meoline_scrollable_new
---@return __meoline_scrollable
Scrollable.new = function(opts)
  local self = vim.tbl_extend('force', opts, {
    anchor = 1,
    force_anchor = false,
  })
  return setmetatable(self, { __index = Scrollable })
end

---Scrolls the window to the direction specified by `dir`: negative values to
---left and positive values to right. The absolute value of `dir` indicates how
---many items will be scrolled. After invoked, the instance enters scroll mode,
---which can be exited by `Scrollable.unscroll`. In scroll mode, the landmark
---item may be invisible due to the internal scroll state.
---@param dir integer
Scrollable.scroll = function(self, dir)
  local anchor = self.anchor + dir
  if anchor ~= 0 then self.anchor = anchor end
  self.force_anchor = true
end

---Exits the scroll mode and reveals the landmark item.
Scrollable.unscroll = function(self) self.force_anchor = false end

---Builds components based on the scroll state.
---@param items any[]
---@param opts? __meoline_scrollable_build
---@return __meoline_component[]
Scrollable.build = function(self, items, opts)
  local total, maxwid = #items, (opts or {}).maxwidth or math.huge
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

  -- Determine the initial range to draw the scroll window. A positive value of
  -- `anchor` means we should start from the left, while a negative value from
  -- the right.
  local anchor_dir, anchor_idx, lower_idx, upper_idx
  if self.anchor > 0 then
    anchor_dir, anchor_idx = -1, math.max(1, self.anchor)
    lower_idx, upper_idx = anchor_idx, total
  elseif self.anchor < 0 then
    anchor_dir, anchor_idx = 1, math.min(total, self.anchor + total + 1)
    lower_idx, upper_idx = 1, anchor_idx
  else
    error('corrupted scroll state')
  end

  -- Insert the landmark item into the center list to prevent truncation. Note
  -- that in scroll mode, this will be applied to the anchor item so that users
  -- can see the disered items by scrolling.
  local left, center, right = {}, {}, {}
  local landmark = not self.force_anchor and (opts or {}).landmark or anchor_idx
  add_component(center, landmark)

  -- We start drawing the scroll window from the landmark:
  --
  -- * First, draw toward the anchor side and stop at the anchor item. This
  --   helps keep the scroll window stable when an item is resized or when the
  --   landmark changes since last tick.
  -- * Next, draw as many items as possible in the opposite direction to fill
  --   the space on that side.
  -- * If there is still blank, extend drawing past the anchor point to fill the
  --   gap on the anchor side.
  --
  -- After the drawing loop ends, we start truncating on the last side from
  -- which we extended items, as stored in `trunc_dir`. This helps prevent the
  -- anchor item from being truncated.
  local extend_dir, trunc_dir = anchor_dir, -anchor_dir
  local start_idx, end_idx = landmark - 1, landmark + 1
  while maxwid > 0 do
    if extend_dir < 0 then
      while start_idx >= lower_idx do
        add_component(left, start_idx)
        trunc_dir, start_idx = -1, start_idx - 1
        if maxwid <= 0 then break end
      end
      lower_idx = 1 -- minimize the lower bound
    elseif extend_dir > 0 then
      while end_idx <= upper_idx do
        add_component(right, end_idx)
        trunc_dir, end_idx = 1, end_idx + 1
        if maxwid <= 0 then break end
      end
      upper_idx = total -- maximize the upper bound
    end

    if end_idx - start_idx > total then break end -- stop if no more items
    extend_dir = -extend_dir -- try again in the opposite direction
  end

  -- Reserve some space for the truncate components if there are hidden items.
  local trunc_left = start_idx >= 1 and add_trunc(self.trunc_left)
  local trunc_right = end_idx <= total and add_trunc(self.trunc_right)

  -- If `maxwid < 0`, the total width must exceed the upper limit, so we need to
  -- truncate leftmost (or rightmost) components until `maxwid >= 0`.
  while maxwid < 0 do
    local list
    -- Even if there are no hidden items on the left (or on the right), we
    -- should show the truncate component so that users can click it to reveal
    -- the truncated content due to the subsequent truncating loop.
    if trunc_dir < 0 and #left > 0 then
      list, trunc_left = left, trunc_left or add_trunc(self.trunc_left)
    elseif trunc_dir > 0 and #right > 0 then
      list, trunc_right = right, trunc_right or add_trunc(self.trunc_right)
    end

    for i = #(list or {}), 1, -1 do
      local child = list[i]
      maxwid = maxwid + Component.width(child)
      if maxwid > 0 then
        -- In the next tick, start drawing the scroll window from the opposite
        -- side, since the edge item is only partially visible on this side.
        -- This usually happens when the window is scrolled to the edge, or when
        -- the landmark item is located at the edge.
        Component.truncate(child, maxwid, trunc_dir)
        anchor_dir, maxwid = -trunc_dir, 0
        break
      elseif maxwid == 0 then -- stop truncating as precisely fits
        list[i] = nil
        break
      else -- drop and continue truncating
        list[i] = nil
      end
    end

    if #left + #right == 0 then break end -- stop if no more items
    trunc_dir = -trunc_dir -- try again in the opposite direction
  end

  -- Maintain the scroll state.
  self.anchor = anchor_dir < 0 and (landmark - #left) or (landmark + #right - total - 1)

  -- Merge all components into a single list.
  left[#left + 1], right[#right + 1] = trunc_left or nil, trunc_right or nil
  H.list_reverse(left) -- left-hand side items are inserted in reverse order
  return H.list_extend(left, H.list_extend(center, right))
end

return Scrollable
