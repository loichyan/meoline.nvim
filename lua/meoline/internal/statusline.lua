local Config = require('meoline.config')
local Component = require('meoline.internal.component')
local Theme = require('meoline.internal.theme')

local Statusline = {}
local H = setmetatable({}, { __index = require('meoline.internal.utils') })

--------------------------------------------------------------------------------
-- Main statusline -------------------------------------------------------------
--------------------------------------------------------------------------------

Statusline.eval = function()
  local stline = {}

  local append = function(compn) stline[#stline + 1] = compn end
  local section = function(compn)
    stline[#stline + 1] = ' '
    stline[#stline + 1] = compn
  end

  ------------------------
  -- colored mode block --
  ------------------------
  local mode = vim.fn.mode()
  local mode_hl = Theme.mode_higroups[mode]
  append({ hl = mode_hl, '┃' })

  ---------------------------
  -- workspace information --
  ---------------------------
  section({ hl = 'stl_workspace', vim.fn.fnamemodify(H.root, ':t') })

  local gitinfo = H.gitinfo
  if gitinfo ~= nil then
    local bar = gitinfo.in_progress and '|'
    section({ hl = 'stl_gitinfo', '󰘬 ', gitinfo.head, bar, gitinfo.in_progress })
  end

  local diaginfo = H.diagnostic_counts
  for _, diag in ipairs(Theme.diagnostic_sections) do
    if (diaginfo[diag[1]] or 0) > 0 then section({ hl = diag.hl, diag.icon, diaginfo[diag[1]] }) end
  end

  ----------------------
  -- file information --
  ----------------------
  if vim.api.nvim_win_get_config(0).relative == '' then -- not update filename for floating windows
    H.file_bufnr = vim.api.nvim_get_current_buf()
  end
  local file_bufnr = H.file_bufnr or 0
  if not vim.api.nvim_buf_is_valid(file_bufnr) then file_bufnr = 0 end

  do
    local bo = vim.bo[file_bufnr]
    local bufname = vim.api.nvim_buf_get_name(file_bufnr)

    if bufname == '' then
      section({ hl = 'std_filename', '[No Name]' })
    elseif bo.buftype == 'terminal' then -- show program name for terminals
      local basename = vim.fn.fnamemodify(bufname, ':t')
      section({ hl = 'stl_filename', basename })
    else -- show full path and attributes for other buffers
      local filename = vim.fn.fnamemodify(bufname, ':~:.')
      if not H.has_space(H.strwidth(filename), 0.25) then -- shorten path if too long
        filename = vim.fn.pathshorten(filename)
      end
      section({ hl = 'stl_filename', filename })
      if not bo.modifiable then append({ hl = 'stl_fileinfo', '[-]' }) end
      if bo.readonly then append({ hl = 'stl_fileinfo', '[RO]' }) end
    end
  end

  local diffinfo = vim.b[file_bufnr].minidiff_summary or {}
  for _, diff in ipairs(Theme.diff_sections) do
    if (diffinfo[diff[1]] or 0) > 0 then section({ hl = diff.hl, diff.icon, diffinfo[diff[1]] }) end
  end

  append({ raw = true, '%<%=' }) -- end of left sections

  -------------------------
  -- cmdline information --
  -------------------------
  if vim.o.cmdheight == 0 then
    section({ hl = 'stl_showcmd', raw = true, '%S' })

    local current, total = H.searchcount()
    if current then section({ hl = 'stl_searchcount', ' ', current, '/', total }) end

    local recording = vim.fn.reg_recording()
    if recording ~= '' then section({ hl = 'stl_recording', '󰵝 ', recording }) end
  end

  ------------------------
  -- buffer information --
  ------------------------
  local bufnr = vim.api.nvim_get_current_buf()
  local curline, curcol, totaline = vim.fn.line('.'), vim.fn.charcol('.'), vim.fn.line('$')

  local lspinfo = H.lsp_clients[bufnr]
  if lspinfo and H.has_space(#lspinfo, 0.03) then
    section({ hl = 'stl_bufinfo', '󰰎 ', lspinfo })
  end

  do
    local bo = vim.bo
    local filetype = bo.filetype
    local icon = Config.icon_get('filetype', filetype)

    local encoding = H.empty_or(bo.fileencoding, vim.o.encoding)
    local format = H.empty_or(bo.fileformat, vim.o.fileformat)
    local bufsize = H.bytesize(math.max(vim.fn.line2byte(totaline + 1) - 1, 0))

    if filetype == '' then
      section({ hl = 'stl_bufinfo', icon, ' ', bufsize })
    elseif
      bo.buftype == '' -- show metadata of regular buffer
      and H.has_space(#encoding + #format + #bufsize, 0.15) -- not show if no space
    then
      -- stylua: ignore
      section({
        hl = 'stl_bufinfo',
        icon, ' ', filetype, ' ', encoding, '[', format, ']', ' ', bufsize
      })
    else -- show only filetype for others
      section({ hl = 'stl_bufinfo', icon, ' ', filetype })
    end
  end

  do
    local colpos = string.format('%2d', curcol)
    local linepos = curline == 1 and 'Top'
      or curline == totaline and 'Bot'
      or string.format('%2d%%', curline / totaline * 100)
    section({ hl = 'stl_location', colpos, '|', linepos })
  end

  ------------------------
  -- colored mode block --
  ------------------------
  section({ hl = mode_hl, '┃' })

  return table.concat(Component.eval({}, stline))
end

--------------------------------------------------------------------------------
-- Helper functions ------------------------------------------------------------
--------------------------------------------------------------------------------

H.searchcount = function()
  if vim.v.hlsearch == 0 then return end
  local ok, searchcount = pcall(vim.fn.searchcount)
  if not ok or not searchcount.total then return end
  if searchcount.total == 0 or searchcount.incomplete == 1 then return '?', '?' end
  return searchcount.current, math.min(searchcount.total, searchcount.maxcount)
end

H.bytesize = function(size)
  if size < 1024 then
    return string.format('%dB', size)
  elseif size < 1048576 then
    return string.format('%.2fKiB', size / 1024)
  else
    return string.format('%.2fMiB', size / 1048576)
  end
end

--------------------------------------------------------------------------------
-- Autocommands ----------------------------------------------------------------
--------------------------------------------------------------------------------

H.autocmd = H.make_autocmd('meoline.statusline')

H.diagnostic_counts = {} -- per severity
H.autocmd({
  event = 'DiagnosticChanged',
  debounce = 150,
  callback = function()
    local counts = {}
    H.diagnostic_counts = counts
    for _, diag in ipairs(vim.diagnostic.get()) do
      counts[diag.severity] = (counts[diag.severity] or 0) + 1
    end
    H.redraw_statusline()
  end,
})

H.lsp_clients = {} -- per buffer
H.autocmd({
  event = { 'LspAttach', 'LspDetach' },
  group = H.augroup,
  callback = function(ev)
    local count = #vim.lsp.get_clients({ bufnr = ev.buf })
    H.lsp_clients[ev.buf] = count > 0 and string.rep('+', count) or nil
    H.redraw_statusline()
  end,
})

H.root = vim.fn.getcwd()
H.gitinfo = nil
H.gitinfo_per_root = {}
H.autocmd({
  event = 'DirChanged',
  callback = function(ev)
    H.root = ev.file
    H.gitinfo = H.gitinfo_per_root[ev.file]
  end,
})
H.autocmd({
  event = 'User',
  pattern = 'MiniGitUpdated',
  callback = function(ev)
    local git = vim.b[ev.buf].minigit_summary or {}
    if not git.root or not git.head then return end

    local head = git.head_name or 'HEAD'
    head = head == 'HEAD' and git.head:sub(1, 7) or head
    head = head:gsub('^heads/', '')
    local in_progress = git.in_progress ~= '' and git.in_progress or nil
    local info = { head = head, in_progress = in_progress }

    H.gitinfo_per_root[git.root] = info
    if git.root == H.root then H.gitinfo = info end
  end,
})

return Statusline
