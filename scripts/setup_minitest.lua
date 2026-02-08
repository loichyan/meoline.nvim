local path_package = vim.fn.stdpath('data') .. '/site/'
local mini_path = path_package .. 'pack/deps/opt/mini.test'
if not vim.loop.fs_stat(mini_path) then
  vim.cmd([[echo 'Installing mini.test']])
  vim.fn.system({
    'git',
    'clone',
    '--filter=blob:none',
    'https://github.com/nvim-mini/mini.test',
    mini_path,
  })
end
vim.cmd([[packadd mini.test | let &rtp.=','.getcwd()]])
require('mini.test').setup()
