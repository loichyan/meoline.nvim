local Config = require('meoline.config')
local Component = require('meoline.internal.component')
local Theme = require('meoline.internal.theme')

local Tabline = {}
local H = setmetatable({}, { __index = require('meoline.internal.utils') })

---@class __meoline_tabline_item
---@field id         integer -- bufnr
---@field name       string  -- buffer name
---@field label      string  -- unique label displayed
---@field is_active  boolean -- whether is currently focused buffer
---@field is_visible boolean -- whether is visible in current tagpage

--------------------------------------------------------------------------------
-- Main tabline ----------------------------------------------------------------
--------------------------------------------------------------------------------

Tabline.eval = function()
  local tabline, maxwid = {}, vim.o.columns
  local pages, bufs = vim.api.nvim_list_tabpages(), H.list_bufs()

  local pagetabs, buftabs
  if #pages > 1 then
    pagetabs = H.make_pagetabs(pages)
    maxwid = maxwid - Component.width(pagetabs)
  end

  if #bufs > 0 then
    buftabs = H.make_buftabs(bufs, maxwid)
    H.list_extend(tabline, buftabs)
  end

  tabline[#tabline + 1] = { raw = true, '%<%=' }
  if pagetabs then H.list_extend(tabline, pagetabs) end

  return Component.eval_str(tabline)
end

H.make_pagetabs = function(pages)
  local tabs = {}

  local active_page = vim.api.nvim_get_current_tabpage()
  for tabnr, tabpage in ipairs(pages) do
    local hl = tabpage == active_page and 'tbl_activepage' or 'tbl_hiddenpage'
    local compo = { hl = hl, ' ', tostring(tabnr), ' ' }
    compo.on_click = { H.pagetab_on_click_str, tabnr }
    tabs[#tabs + 1] = compo
  end

  return tabs
end

-- The first buffer displayed in each page.
H.anchor_bufnr = {}
H.anchor_idx = {}
-- Show buffers starting from the anchor, regardless of which buffer is active.
H.force_anchor = false

---@param bufs __meoline_tabline_item[]
H.make_buftabs = function(bufs, maxwid)
  local left_trunc, right_trunc = ' 󰄽 ', ' 󰄾 '
  maxwid = maxwid - 6 -- leave some space for truncate characters

  -- Check visibility
  local active_page, visible_bufs = vim.api.nvim_get_current_tabpage(), {}
  for _, winid in ipairs(vim.api.nvim_tabpage_list_wins(active_page)) do
    visible_bufs[vim.api.nvim_win_get_buf(winid)] = true
  end

  -- Locate buffers
  local active_bufnr, anchor_bufnr = vim.api.nvim_get_current_buf(), H.anchor_bufnr[active_page]
  -- Last `anchor_idx` is taken if `anchor_bufnr` is invalid, which can prevent
  -- surprising UI changes when the anchor buffer is removed.
  local active_idx, anchor_idx = 1, math.min(H.anchor_idx[active_page] or 1, #bufs)
  for i, buf in ipairs(bufs) do
    buf.is_active = buf.id == active_bufnr
    buf.is_visible = visible_bufs[buf.id] == true
    if buf.is_active then active_idx = i end
    if buf.id == anchor_bufnr then anchor_idx = i end
  end

  -- When `force_anchor` is true, we do not show any buffers to the left of the
  -- anchor buffer.
  if H.force_anchor then active_idx = anchor_idx end
  if anchor_idx > active_idx then anchor_idx = active_idx end

  -- Insert buffers from the active buffer to the anchor (right to left)
  local buftabs_left, start_idx = {}, active_idx
  local has_left_space = true -- use this flag to avoid duplicate `make_buftab()` call
  do -- show active buffer anyway
    local buftab, tabwid = H.make_buftab(bufs[start_idx])
    maxwid = maxwid - tabwid
    buftabs_left[#buftabs_left + 1] = buftab
    has_left_space = maxwid > 0
  end
  if has_left_space then
    while start_idx > anchor_idx do
      local i = start_idx - 1
      local buftab, tabwid = H.make_buftab(bufs[i])
      -- no truncate indicator for the leftmost tab
      if tabwid > maxwid and (i > 1 or tabwid > maxwid - 3) then
        has_left_space = false
        break
      end
      maxwid, start_idx = maxwid - tabwid, i
      buftabs_left[#buftabs_left + 1] = buftab
    end
  end
  if start_idx == 1 then maxwid = maxwid + 3 end

  -- Insert buffers from the active buffer to the end (left to right)
  local buftabs_right, end_idx = {}, active_idx
  while end_idx < #bufs do
    local i = end_idx + 1
    local buftab, tabwid = H.make_buftab(bufs[i])
    -- no truncate indicator for right leftmost tab
    if tabwid > maxwid and (i < #bufs or tabwid > maxwid - 3) then break end
    maxwid, end_idx = maxwid - tabwid, i
    buftabs_right[#buftabs_right + 1] = buftab
  end
  if end_idx == #bufs then maxwid = maxwid + 3 end

  -- If there is still space, swipe the tabline to the left to fill the empty
  -- space on the right.
  if has_left_space and end_idx == #bufs and not H.force_anchor then
    while start_idx > 1 do
      local i = start_idx - 1
      local buftab, tabwid = H.make_buftab(bufs[i])
      if tabwid > maxwid and (i > 1 or tabwid > maxwid - 3) then break end
      maxwid, start_idx = maxwid - tabwid, start_idx - 1
      buftabs_left[#buftabs_left + 1] = buftab
    end
  end

  -- Update anchor buffer to support pagination.
  H.anchor_bufnr[active_page] = bufs[start_idx].id
  H.anchor_idx[active_page] = start_idx

  -- Add truncate indicators if there are hidden buffer tabs.
  if start_idx > 1 then
    local compo = { hl = 'tbl_trunc', on_click = { H.trunc_left_on_click_str }, left_trunc }
    buftabs_left[#buftabs_left + 1] = compo
  end
  if end_idx < #bufs then
    local compo = { hl = 'tbl_trunc', on_click = { H.trunc_right_on_click_str }, right_trunc }
    buftabs_right[#buftabs_right + 1] = compo
  end

  H.list_reverse(buftabs_left) -- left-hand side items are inserted in reverse order
  H.list_extend(buftabs_left, buftabs_right)

  return buftabs_left
end

---@param buf __meoline_tabline_item
---@return __meoline_component,integer
H.make_buftab = function(buf)
  local buftab, bufnr = {}, buf.id
  buftab.on_click = { H.buftab_on_click_str, bufnr }

  local append = function(compo) buftab[#buftab + 1] = compo end
  local section = function(compo)
    buftab[#buftab + 1] = ' '
    buftab[#buftab + 1] = compo
  end

  -----------------------
  -- buffer identifier --
  -----------------------
  local is_active, is_visible = buf.is_active, buf.is_visible

  local label_hl = is_active and 'tbl_active' or is_visible and 'tbl_visible' or 'tbl_hidden'
  local icon, icon_hl = Config.icon_get('file', buf.name)
  local info_hl = label_hl .. 'info'

  append({ hl = label_hl, '│' })
  section({ hl = is_visible and icon_hl or label_hl, icon })
  section({ hl = label_hl, buf.label })
  if vim.bo[bufnr].modified then append({ hl = info_hl, '[+]' }) end

  ------------------------
  -- buffer diagnostics --
  ------------------------
  local diaginfo = H.diagnostic_counts_per_buf[bufnr] or {}
  for _, diag in ipairs(Theme.diagnostic_sections) do
    if (diaginfo[diag[1]] or 0) > 0 then
      section({ hl = is_visible and diag.hl or info_hl, diag.icon, diaginfo[diag[1]] })
    end
  end

  append(' ')
  return buftab, Component.width(buftab)
end

--------------------------------------------------------------------------------
-- Callback Functions ----------------------------------------------------------
--------------------------------------------------------------------------------

H.pagetab_on_click_str = "v:lua.require'meoline.internal.tabline'.pagetab_on_click"
Tabline.pagetab_on_click = Component.make_callback(function(_, button, _, tabpage)
  if button == 'l' then
    vim.api.nvim_set_current_tabpage(tabpage)
  elseif button == 'r' then
    vim.cmd.tabclose(vim.api.nvim_tabpage_get_number(tabpage))
  end
  H.redraw_tabline()
end)

H.buftab_on_click_str = "v:lua.require'meoline.internal.tabline'.buftab_on_click"
Tabline.buftab_on_click = Component.make_callback(function(_, button, _, bufnr)
  if button == 'l' then
    vim.api.nvim_win_set_buf(0, bufnr)
  elseif button == 'r' then
    require('meoline.config').buf_delete(bufnr)
  end
  H.redraw_tabline()
end)

H.trunc_left_on_click_str = "v:lua.require'meoline.internal.tabline'.trunc_left_on_click"
Tabline.trunc_left_on_click = Component.make_callback(function(_, button, _)
  if button ~= 'l' then return end
  H.trunc_on_click(-1)
end)

H.trunc_right_on_click_str = "v:lua.require'meoline.internal.tabline'.trunc_right_on_click"
Tabline.trunc_right_on_click = Component.make_callback(function(_, button, _)
  if button ~= 'l' then return end
  H.trunc_on_click(1)
end)

H.trunc_on_click = function(dir)
  local active_page, bufs = vim.api.nvim_get_current_tabpage(), H.list_bufs()
  local anchor_idx = H.anchor_idx[active_page]

  if dir < 0 then -- left
    H.anchor_bufnr[active_page] = bufs[anchor_idx - 1].id
    H.anchor_idx[active_page] = anchor_idx - 1
  elseif dir > 0 then -- right
    H.anchor_bufnr[active_page] = bufs[anchor_idx + 1].id
    H.anchor_idx[active_page] = anchor_idx + 1
  else
    error('invalid argument')
  end
  H.force_anchor = true
  H.redraw_tabline()
end

--------------------------------------------------------------------------------
-- Helper functions ------------------------------------------------------------
--------------------------------------------------------------------------------

H.list_bufs = function()
  if not H.listed_bufs then
    local bufs = {} ---@type __meoline_tabline_item[]
    H.listed_bufs = bufs
    for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
      if vim.bo[bufnr].buflisted then
        local path = vim.api.nvim_buf_get_name(bufnr)
        table.insert(bufs, {
          id = bufnr,
          name = path ~= '' and vim.fn.fnamemodify(path, ':~:.') or '',
          label = path ~= '' and vim.fn.fnamemodify(path, ':t') or '*',
        })
      end
    end
    H.dedup_labels(bufs)
  end
  return vim.tbl_filter(function(buf) return vim.api.nvim_buf_is_valid(buf.id) end, H.listed_bufs)
end

H.next_idx = 1
H.assigned_idx = {}

---@param bufs __meoline_tabline_item[]
H.dedup_labels = function(bufs)
  local group_by_label = {}

  for _, buf in ipairs(bufs) do
    local label = buf.label
    group_by_label[label] = group_by_label[label] or {}
    table.insert(group_by_label[label], buf)
  end

  for label, group in pairs(group_by_label) do
    if #group > 1 then
      local did_extend = false
      for _, buf in ipairs(group) do
        local new_label
        if buf.name == '' then
          -- Suffix unnamed buffer with a unique index
          if not H.assigned_idx[buf.id] then
            H.assigned_idx[buf.id] = H.next_idx
            H.next_idx = H.next_idx + 1
          end
          new_label = string.format('%s(%d)', buf.label, H.assigned_idx[buf.id])
        else
          -- Extend label by one component
          local pattern = string.format('[^%s]+%s%s$', H.path_sep, H.path_sep, H.escape(label))
          new_label = string.match(buf.name, pattern) or label
        end
        did_extend = did_extend or buf.label ~= new_label
        buf.label = new_label
      end
      if did_extend then H.dedup_labels(group) end
    end
  end
end

--------------------------------------------------------------------------------
-- Autocommands ----------------------------------------------------------------
--------------------------------------------------------------------------------

H.autocmd = H.make_autocmd('meoline.tabline')

H.diagnostic_counts_per_buf = {}
H.autocmd({
  event = 'DiagnosticChanged',
  debounce = 150,
  callback = function()
    local counts_per_buf = {}
    H.diagnostic_counts_per_buf = counts_per_buf

    for _, diag in ipairs(vim.diagnostic.get()) do
      local buf_counts = counts_per_buf[diag.bufnr] or {}
      counts_per_buf[diag.bufnr] = buf_counts
      buf_counts[diag.severity] = (buf_counts[diag.severity] or 0) + 1
    end

    H.redraw_tabline()
  end,
})

-- Track listed buffers
H.autocmd({
  event = { 'BufAdd', 'BufDelete', 'BufFilePost' },
  callback = function() H.listed_bufs = nil end,
})
H.autocmd({
  event = 'OptionSet',
  pattern = 'buflisted',
  callback = function() H.listed_bufs = nil end,
})
H.autocmd({
  event = 'BufEnter',
  callback = function()
    if vim.bo.buflisted then H.force_anchor = false end
  end,
})

return Tabline
