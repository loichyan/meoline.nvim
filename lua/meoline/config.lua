local H = setmetatable({}, { __index = require('meoline.internal.utils') })

---@class MeolineConfig
---Function used to control whether 'winbar' should be displayed. By default,
---'winbar' is only displayed on listed normal buffer.
---@field winbar_enable fun(bufnr:integer):boolean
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
local Config = {}

Config.winbar_enable = function(bufnr)
  return vim.bo[bufnr].buflisted and vim.bo[bufnr].buftype == ''
end

Config.buf_delete = function(bufnr)
  Config.buf_delete = H.default_buf_delete()
  return Config.buf_delete(bufnr)
end

H.default_buf_delete = function()
  local ok, minibufremove, snacksbufdelete

  ok, minibufremove = pcall(require, 'mini.bufremove')
  if ok then return minibufremove.delete end

  ok, snacksbufdelete = pcall(require, 'snacks.bufdelete')
  if snacksbufdelete then
    return function(bufnr) snacksbufdelete.delete({ buf = bufnr }) end
  end

  return function(bufnr) return vim.api.nvim_buf_delete(bufnr or 0, {}) end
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

return Config
