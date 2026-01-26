local H = setmetatable({}, { __index = require('meoline.internal.utils') })

---@class MeolineWinbarItem
---@field text       string -- text to display
---@field icon?      string -- icon preceding text
---@field icon_hl?   string -- highlight group of icon
---@field on_click? fun(winnr:integer,n_clicks:integer,button:string) -- callback on click

---@class MeolineConfig
---Callback used to delete a buffer. By default, it uses `mini.bufremove` or
---`snacks.bufdelete`, whichever is available, and falls back to `nvim_buf_delete`
---otherwise.
---@field buf_delete fun(bufnr:integer)
---Callback used to open a path. By default, it uses 'mini.files' if available,
---and falls back to `:edit` otherwise.
---@field path_open fun(path:string)
---Function used to get an icon and an optional highlight group. By default, it
---uses 'mini.icons' or 'nvim-web-devicons', whichever is available.
---@field icon_get fun(category:'filetype'|'file'|'lsp',name:string):string,string?
---Function used to fetch 'winbar' items. It should return a list of items to
---display in the 'winbar' or `nil` to completely hide the 'winbar'. By default,
---it uses `nvim-navic` to show symbols under the current cursor.
---@field winbar_items fun(bufnr:integer):MeolineWinbarItem[]|nil
local Config = {}

Config.buf_delete = function(bufnr)
  local ok, minibufrm, snacksbufdel

  ok, minibufrm = pcall(require, 'mini.bufremove')
  if ok then return minibufrm.delete(bufnr, false) end

  ok, snacksbufdel = pcall(require, 'snacks.bufdelete')
  if snacksbufdel then return snacksbufdel.delete({ buf = bufnr, force = false }) end

  vim.api.nvim_buf_delete(bufnr, { force = false })
end

Config.path_open = function(path)
  local ok, minifiles = pcall(require, 'mini.files')
  if ok then return minifiles.open(path) end
  return vim.cmd.edit(path)
end

Config.icon_get = function(category, name)
  Config.icon_get = H.default_icon_get()
  return Config.icon_get(category, name)
end

H.default_icon_get = function()
  local ok, miniicons, devicons, lspkind
  ok, miniicons = pcall(require, 'mini.icons')
  if ok then return miniicons.get end

  ok, devicons = pcall(require, 'nvim-web-devicons')
  -- stylua: ignore
  if not ok then devicons = setmetatable({}, { __index = function() return function() return '󰈔' end end }) end

  ok, lspkind = pcall(require, 'lspkind')
  if not ok then lspkind = setmetatable({}, {
    __index = function() return '' end,
  }) end

  return function(category, name)
    if category == 'filetype' then
      return devicons.get_icon_by_filetype(name, { default = true })
    elseif category == 'file' then
      return devicons.get_icon(name, nil, { default = true })
    elseif category == 'lsp' then
      return lspkind[name]
    else
      error('unknown category: ' .. category)
    end
  end
end

Config.winbar_items = function(bufnr)
  if not vim.bo[bufnr].buflisted or vim.bo[bufnr].buftype ~= '' then return end
  local items = {} ---@type MeolineWinbarItem[]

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

return Config
