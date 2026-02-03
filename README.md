# 😽 meoline.nvim

Clean, minimalist, and silent statusline/tabline/winbar for Neovim.

![showcase](https://loichyan.github.io/dotfiles/assets/meoline.jpg)
[Information](https://github.com/loichyan/dotfiles/tree/snapshot#information)

## 📋 Requirements

- the [latest stable Neovim](https://github.com/neovim/neovim/releases/latest)
- a [NerdFont](https://www.nerdfonts.com/) >= **3.0**

## 🚗 Quick start

Install this plugin with your favorite plugin manager, then

```lua
require('meoline').setup({
    -- Default options:
    statusline = true, -- enable 'statusline'
    tabline    = true, -- enable 'tabline'
    winbar     = true, -- enable 'winbar'
    palette    = {     -- colors used to highlight components
        text    = "#abcdef",
        text2   = "#abcdef",
        overlay = "#abcdef",

        white   = "#abcdef",
        red     = "#abcdef",
        orange  = "#abcdef",
        yellow  = "#abcdef",
        green   = "#abcdef",
        cyan    = "#abcdef",
        blue    = "#abcdef",
        magenta = "#abcdef",
    },
})
```

Additionally, all fields within the `meoline.config` module can be overridden
for customization.

## ♥️ Special Thanks

- [mini.nvim](https://github.com/nvim-mini/mini.nvim) for the UI design of
  various components.
- [heirline.nvim](https://github.com/rebelot/heirline.nvim) for implementing
  some components.

## ⚖️ License

Licensed under either of

- Apache License, Version 2.0 ([LICENSE-APACHE](LICENSE-APACHE) or
  <http://www.apache.org/licenses/LICENSE-2.0>)
- MIT license ([LICENSE-MIT](LICENSE-MIT) or
  <http://opensource.org/licenses/MIT>)

at your option.
