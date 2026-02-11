local Config = require('meoline.config')
local Component = require('meoline.internal.component')
local Scrollable = require('meoline.internal.scrollable')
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

H.make_buftabs = function(bufs, maxwid)
  -- Update visibility
  local active_page, visible_bufs = vim.api.nvim_get_current_tabpage(), {}
  local active_bufnr, active_idx = vim.api.nvim_get_current_buf(), nil
  for _, winid in ipairs(vim.api.nvim_tabpage_list_wins(active_page)) do
    visible_bufs[vim.api.nvim_win_get_buf(winid)] = true
  end
  for i, buf in ipairs(bufs) do
    buf.is_active = buf.id == active_bufnr
    buf.is_visible = visible_bufs[buf.id] == true
    if buf.is_active then active_idx = i end
  end
  H.active_idx = active_idx -- used to support navigation

  -- Build tabs in the scroll window.
  local buftabs = H.getbar(active_page):build(bufs, { maxwidth = maxwid, landmark = active_idx })

  -- Inject a jump label to each tab in jump mode.
  if H.jump_mode then
    local l, jump_labels = 0, {}
    for _, tab in ipairs(buftabs[2]) do
      -- NOTE: we first use lowercase letters as labels, then uppercase, which
      -- means it supports at most 52 tabs but should be okay for 99% of cases.
      local s = l < 26 and string.char(97 + l) or string.char(39 + l)
      jump_labels[s], l = tab.buf.id, l + 1
      -- Replace the leftmost character with the jump label.
      local label = tab[tab.label]
      if label and Component.width(label) >= #s then
        label.hl, label[1], label[2] = nil, { hl = 'tbl_jumplabel', s }, H.tbl_copy(label)
        Component.truncate(label[2], Component.width(label[2]) - #s, -1)
      end
    end
    H.jump_labels = jump_labels
  end

  return buftabs
end

---@type table<integer,__meoline_scrollable>
H.bars = {}
H.getbar = function(tabpage)
  tabpage = tabpage or vim.api.nvim_get_current_tabpage()
  if not H.bars[tabpage] then
    H.bars[tabpage] = Scrollable.new({
      builder = H.make_buftab,
      trunc_left = { hl = 'tbl_trunc', on_click = { H.trunc_on_click_str, -1 }, ' 󰄽 ' },
      trunc_right = { hl = 'tbl_trunc', on_click = { H.trunc_on_click_str, 1 }, ' 󰄾 ' },
    })
  end
  return H.bars[tabpage]
end

---@param buf __meoline_tabline_item
---@return __meoline_component
H.make_buftab = function(buf)
  local buftab, bufnr = {}, buf.id
  buftab.buf, buftab.on_click = buf, { H.buftab_on_click_str, bufnr }

  local append = function(compo) buftab[#buftab + 1] = compo end
  local section = function(compo)
    buftab[#buftab + 1] = ' '
    buftab[#buftab + 1] = compo
  end

  -----------------------
  -- buffer identifier --
  -----------------------
  local is_active = not H.jump_mode and buf.is_active -- no highlight in jump mode
  local is_visible = not H.jump_mode and buf.is_visible

  local label_hl = is_active and 'tbl_active' or is_visible and 'tbl_visible' or 'tbl_hidden'
  local icon, icon_hl = Config.icon_get('file', buf.name)
  local info_hl = label_hl .. 'info'

  append({ hl = label_hl, '│' })
  section({ hl = is_visible and icon_hl or label_hl, icon })
  section({ hl = label_hl, buf.label })
  buftab.label = #buftab -- used to inject jump label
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
  return buftab
end

--------------------------------------------------------------------------------
-- Callback Functions ----------------------------------------------------------
--------------------------------------------------------------------------------

H.pagetab_on_click_str = "v:lua.require'meoline.internal.tabline'.pagetab_on_click"
---@private
Tabline.pagetab_on_click = Component.make_callback(function(_, button, _, tabpage)
  if button == 'l' then
    vim.api.nvim_set_current_tabpage(tabpage)
  elseif button == 'r' then
    vim.cmd.tabclose(vim.api.nvim_tabpage_get_number(tabpage))
  end
  H.redraw_tabline()
end)

H.buftab_on_click_str = "v:lua.require'meoline.internal.tabline'.buftab_on_click"
---@private
Tabline.buftab_on_click = Component.make_callback(function(_, button, _, bufnr)
  if button == 'l' then
    vim.api.nvim_win_set_buf(0, bufnr)
  elseif button == 'r' then
    require('meoline.config').buf_delete(bufnr)
  end
  H.redraw_tabline()
end)

H.trunc_on_click_str = "v:lua.require'meoline.internal.tabline'.trunc_on_click"
---@private
Tabline.trunc_on_click = Component.make_callback(function(_, button, _, dir)
  if button ~= 'l' then return end
  H.getbar():scroll(dir)
  H.redraw_tabline()
end)

--------------------------------------------------------------------------------
-- Helper functions ------------------------------------------------------------
--------------------------------------------------------------------------------

---Returns the buffer id of each tab, from left to right.
---@return integer[]
Tabline.list_tabs = function()
  return vim.tbl_map(function(buf) return buf.id end, H.list_bufs())
end

---Jumps to the tab specified by `which`:
---
--- - `<number>`, tab specified by `index_tab(which)`
--- - `select`, tab selected by `select_tab()`
--- - `left|right`, tab relative to the currently active one, multiplied by `v:count`
---@param which integer|'select'|'left'|'right'
Tabline.goto_tab = function(which)
  local bufnr
  if which == 'select' then
    bufnr = Tabline.select_tab()
  elseif type(which) == 'number' then
    bufnr = Tabline.index_tab(which)
  else
    local offset = which == 'left' and -vim.v.count1
      or which == 'right' and vim.v.count1
      or error('invalid selector')
    local bufs, active_idx = H.list_bufs(), H.active_idx
    if bufs[active_idx] then bufnr = bufs[(active_idx + offset - 1) % #bufs + 1].id end
  end
  if bufnr then vim.api.nvim_set_current_buf(bufnr) end
end

--- Closes one or more tabs specified by `which`:
---
--- - `<number>|select`, similar to `goto_tab()`
--- - `left`, all tabs from the start to the currently active one
--- - `right`, all tabs from the currently active one to the end
--- - `other`, all tabs except the currently active one
---@param which integer|'select'|'left'|'right'|'other'
Tabline.close_tab = function(which)
  if which == 'select' then
    local bufnr = Tabline.select_tab()
    if bufnr then Config.buf_delete(bufnr) end
  elseif type(which) == 'number' then
    local bufnr = Tabline.index_tab(which)
    if bufnr then Config.buf_delete(bufnr) end
  else
    local dir = which == 'left' and -1
      or which == 'right' and 1
      or which == 'other' and 0
      or error('invalid selector')
    for _, buf in ipairs(H.list_bufs()) do
      if buf.is_active then
        if dir < 0 then break end
        dir = 0
      elseif dir <= 0 then
        Config.buf_delete(buf.id)
      end
    end
  end
end

---Returns to the buffer id of the tab specified by index `i`. The index must be
---positive to count from the left, or negative from the right.
---@return integer|nil
Tabline.index_tab = function(i)
  local bufs = H.list_bufs()
  if not bufs or #bufs == 0 then return end
  if i < 0 then
    return bufs[math.max(1, i + 1 + #bufs)].id
  elseif i > 0 then
    return bufs[math.min(#bufs, i)].id
  else
    error('invalid index')
  end
end

---Performs label selection among tabs like [easymotion], returning the buffer
---id of the selected tab.
---
---[easymotion]: https://github.com/easymotion/vim-easymotion
---@return integer|nil
Tabline.select_tab = function()
  H.jump_mode = true
  H.redraw_tabline()
  vim.cmd.redraw() -- HACK: `getcharstr()` may cause the statusline to disappear
  local ok, ch = pcall(vim.fn.getcharstr)
  H.jump_mode = false
  H.redraw_tabline()
  return ok and H.jump_labels and H.jump_labels[ch] or nil
end

---@return __meoline_tabline_item[]
H.list_bufs = function()
  if not H.listed_bufs then
    local bufs = {}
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
    if vim.bo.buflisted then H.getbar():unscroll() end
  end,
})

return Tabline
