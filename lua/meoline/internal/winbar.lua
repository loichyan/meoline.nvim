local Config = require('meoline.config')
local Theme = require('meoline.internal.theme')
local H = setmetatable({}, { __index = require('meoline.internal.utils') })
local Winbar = {}

--------------------------------------------------------------------------------
-- Main winbar -----------------------------------------------------------------
--------------------------------------------------------------------------------

Winbar.eval = function(winnr)
  winnr = winnr or vim.api.nvim_get_current_win()
  if not vim.api.nvim_win_is_valid(winnr) then return end

  local items, bufnr = H.items_per_win[winnr], vim.api.nvim_win_get_buf(winnr)
  if not items or not vim.api.nvim_buf_is_valid(bufnr) then return '%=' end

  local item_on_click = "@v:lua.require'meoline.internal.winbar'.item_on_click.w" .. winnr .. '@'
  local trunc_char, separator = '  ', '󰥭'

  local winbar, maxwid = {}, vim.api.nvim_win_get_width(winnr)
  maxwid = math.min(maxwid, H.get_textwidth(bufnr) or 80) -- prevent winbar being to long
  maxwid = maxwid - 3 -- leave some space for truncate character

  local is_win_active = winnr == tonumber(vim.g.actual_curwin)
  local active_symbol_hl = Theme.get_hl(is_win_active and 'wbr_active' or 'wbr_visible')
  local visible_symbol_hl = Theme.get_hl(is_win_active and 'wbr_visible' or 'wbr_hidden')

  -- Insert items from right to left, and truncate from left if no space.
  local trunc_at = 1
  for i = #items, 1, -1 do
    local item = items[i]
    local text, icon = item.text, item.icon

    if icon then maxwid = maxwid - H.strwidth(icon) end
    if text then maxwid = maxwid - H.strwidth(text) end
    maxwid = maxwid - 3 -- separator and spaces
    if maxwid < 0 then
      trunc_at = i + 1
      break
    end

    local is_item_active = i == #items
    local text_hl = is_item_active and active_symbol_hl or visible_symbol_hl
    local icon_hl = is_item_active and item.icon_hl or text_hl

    local format = {}
    if i > 1 then H.list_append(format, ' %##', separator, '%##') end -- no separator for the leftmost item
    H.list_append(format, '%', i, item_on_click) -- make item clickable
    if icon then H.list_append(format, ' %#', icon_hl, '#', H.escape(icon), '%##') end -- prepend icon if provided
    if text then H.list_append(format, ' %#', text_hl, '#', H.escape(item.text), '%##') end -- item label
    format[#format + 1] = '%T' -- end of clickable marker

    H.list_extend_reverse(winbar, format)
  end
  if trunc_at > 1 then H.list_append_reverse(winbar, '%##', trunc_char, '%##') end

  H.list_reverse(winbar) -- items are inserted in reverse order
  winbar[#winbar + 1] = '%<%='
  return table.concat(winbar)
end

--------------------------------------------------------------------------------
-- Callback Functions ----------------------------------------------------------
--------------------------------------------------------------------------------

-- Usage: Winbar.item_on_click['w<winnr>'](item, n_clicks, button)
Winbar.item_on_click = setmetatable({}, {
  __index = function(_, key)
    local winnr = tonumber(key:sub(2)) ---@cast winnr -nil
    return function(i, n_clicks, button)
      local on_click = H.items_per_win[winnr][i].on_click
      if on_click then on_click(winnr, n_clicks, button) end
    end
  end,
})

--------------------------------------------------------------------------------
-- Helper functions ------------------------------------------------------------
--------------------------------------------------------------------------------

---@type table<integer,__meoline_winbar_item[]>
H.items_per_win = {}
H.update_winbar = function()
  local winnr = vim.api.nvim_get_current_win()
  if not vim.api.nvim_win_is_valid(winnr) then return end
  if vim.api.nvim_win_get_config(winnr).relative ~= '' then return end -- ignore floatings

  local bufnr = vim.api.nvim_win_get_buf(winnr)
  if not vim.api.nvim_buf_is_valid(bufnr) then return end

  local items = H.winbar_items(bufnr)
  local wo, bar = vim.wo[winnr], "%{%v:lua.require'meoline'.eval_winbar()%}"
  if not items and wo.winbar ~= '' then
    wo.winbar = ''
  elseif items and wo.winbar ~= bar then
    wo.winbar = bar
  end

  H.items_per_win[winnr] = items
  H.redraw_winbar()
end

H.winbar_items = function(bufnr)
  if not Config.winbar_enable(bufnr) then return end
  local items = {} ---@type __meoline_winbar_item[]

  -- Path segments
  local path = vim.api.nvim_buf_get_name(bufnr)
  path = path == '' and '[No Name]' or vim.fn.fnamemodify(path, ':~:.')
  local path_segments = vim.split(path, H.path_sep, { plain = true })
  for i, segment in ipairs(path_segments) do
    table.insert(items, {
      text = segment,
      on_click = function(_, _, button)
        if button ~= 'l' then return end
        Config.path_open(table.concat(path_segments, H.path_sep, 1, i))
      end,
    })
  end
  -- Add an icon to filename
  do
    local icon, icon_hl = Config.icon_get('file', path)
    items[#items].icon = icon
    items[#items].icon_hl = icon_hl
  end

  -- LSP symbols
  local lsp_symbols = H.get_lsp_symbols(bufnr) or {}
  for _, symbol in ipairs(lsp_symbols) do
    local icon, icon_hl = Config.icon_get('lsp', symbol.type)
    table.insert(items, {
      text = symbol.name,
      icon = icon,
      icon_hl = icon_hl,
      on_click = function(winnr, _, button)
        if button ~= 'l' then return end
        local start = symbol.scope.start
        vim.api.nvim_win_set_cursor(winnr, { start.line, start.character })
      end,
    })
  end

  return items
end

H.get_lsp_symbols = function(bufnr)
  local ok, navic = pcall(require, 'nvim-navic')
  if not ok then return nil end
  H.get_lsp_symbols = navic.get_data
  return H.get_lsp_symbols(bufnr)
end

H.get_textwidth = function(bufnr)
  if not vim.api.nvim_buf_is_valid(bufnr) then return end
  local textwidth = vim.bo[bufnr].textwidth
  if textwidth == 0 then textwidth = vim.bo[bufnr].wrapmargin end
  return textwidth ~= 0 and textwidth or nil
end

--------------------------------------------------------------------------------
-- Autocommands ----------------------------------------------------------------
--------------------------------------------------------------------------------

H.autocmd = H.make_autocmd('meoline.winbar')

H.autocmd({
  event = { 'BufReadPost', 'BufFilePost', 'BufWritePost', 'BufWinEnter' },
  callback = H.update_winbar,
})
H.autocmd({
  event = 'CursorMoved',
  debounce = 150,
  callback = vim.schedule_wrap(H.update_winbar),
})

return Winbar
