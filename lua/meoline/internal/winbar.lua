local Config = require('meoline.config')
local Component = require('meoline.internal.component')

local Winbar = {}
local H = setmetatable({}, { __index = require('meoline.internal.utils') })

---@class __meoline_winbar_item
---@field text       string -- text to display
---@field icon?      string -- icon preceding text
---@field icon_hl?   string -- highlight group of icon
---@field on_click? fun(mod:string,button:string,n_clicks:integer) -- callback on click

--------------------------------------------------------------------------------
-- Main winbar -----------------------------------------------------------------
--------------------------------------------------------------------------------

H.trunc_char, H.separator = '  ', '>'
Winbar.eval = function(winnr)
  winnr = winnr or vim.api.nvim_get_current_win()
  if not vim.api.nvim_win_is_valid(winnr) then return end

  local items, bufnr = H.items_per_win[winnr], vim.api.nvim_win_get_buf(winnr)
  if not items or not vim.api.nvim_buf_is_valid(bufnr) then return '%=' end

  local winbar, maxwid = {}, vim.api.nvim_win_get_width(winnr)
  local textoff = vim.fn.getwininfo(winnr)[1].textoff
  maxwid = math.min(maxwid, H.get_textwidth(bufnr) + textoff) -- prevent winbar being to long

  local is_win_active = winnr == tonumber(vim.g.actual_curwin)
  local active_symbol_hl = is_win_active and 'wbr_active' or 'wbr_visible'
  local visible_symbol_hl = is_win_active and 'wbr_visible' or 'wbr_hidden'

  -- Insert items from right to left, and truncate from left if no space.
  local trunc = false
  for i = #items, 1, -1 do
    local item = items[i]
    local text, icon = item.text, item.icon

    local is_item_active = i == #items
    local text_hl = is_item_active and active_symbol_hl or visible_symbol_hl
    local icon_hl = is_item_active and item.icon_hl or text_hl

    local compn = { on_click = { H.item_on_click_str, winnr, i } }
    if icon then compn[#compn + 1] = { hl = icon_hl, ' ', icon } end
    if text then compn[#compn + 1] = { hl = text_hl, ' ', item.text, ' ' } end
    -- Add separator to non-leftmost items.
    if i > 1 then compn = { { hl = 'wbr_separator', H.separator }, compn } end

    local width = Component.width(compn)
    if width > maxwid then
      trunc = true
      break
    else
      maxwid = maxwid - width
      winbar[#winbar + 1] = compn
    end
  end

  if trunc then
    -- Remove leftmost items until we have enough space for the truncate indicator.
    for i = #winbar, 1, -1 do
      if maxwid >= 3 then break end
      maxwid = maxwid + Component.width(winbar[i])
      winbar[i] = nil
    end
    winbar[#winbar + 1] = { hl = 'wbr_trunc', H.trunc_char }
  end

  H.list_reverse(winbar) -- components are inserted in reverse order
  return table.concat(Component.eval({}, winbar))
end

--------------------------------------------------------------------------------
-- Callback Functions ----------------------------------------------------------
--------------------------------------------------------------------------------

H.item_on_click_str = "v:lua.require'meoline.internal.winbar'.item_on_click"
Winbar.item_on_click = Component.make_callback(function(mod, button, n_clicks, winnr, i)
  local on_click = H.items_per_win[winnr][i].on_click
  if on_click then vim.api.nvim_win_call(winnr, function() on_click(mod, button, n_clicks) end) end
end)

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
      on_click = function(_, button)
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
      on_click = function(_, button)
        if button ~= 'l' then return end
        local start = symbol.scope.start
        vim.api.nvim_win_set_cursor(0, { start.line, start.character })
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
  return textwidth ~= 0 and textwidth or 80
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
