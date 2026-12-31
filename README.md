# masthead.nvim

A header for Neovim that says where you are: project, git, file and function. With it come a buffer line, a status line and a palette for `:` commands.

```
╭─ my-app  Go 1.25 example.com/my-app ─────────────────────────────────────────────────────────────────────────────╮
│ Branch   main  ↑1  2h ago  fix: close the file              Changes  1 staged  2 changed                         │
│ File     cmd/main.go  +12  -3  1 warning  148 lines         Inside   Server › Start                              │
╰──────────────────────────────────────────────────────────────────────────────────────────────────────────────────╯
 1 main.go ●  2 server.go
```

## Install

It needs Neovim 0.13, git and a [Nerd Font](https://www.nerdfonts.com).

```lua
vim.pack.add({ "https://github.com/ElDrinko/masthead.nvim" })
require("masthead").setup()
```

Optional:

- [mini.icons](https://github.com/nvim-mini/mini.icons) adds file icons.
- [snacks.nvim](https://github.com/folke/snacks.nvim) keeps your splits when you close many buffers at once.
- A treesitter parser for your language fills in "Inside", if highlighting is on.

## Options

These are the defaults:

```lua
require("masthead").setup({
  -- rows of fields, false starts without a header
  header = {
    { "branch", "changes" },
    { "file", "inside" },
  },
  -- false keeps Neovim's own completion of commands
  palette = true,
})
```

A field can also be a function. It returns a label and pieces of text with their highlight group, or nothing:

```lua
local function filetype(at)
  return { label = "Type", { vim.bo[at.buf].filetype, "MastheadKey" } }
end

require("masthead").setup({
  header = { { "branch", "changes" }, { "file", filetype } },
})
```

It gets `at.buf`, `at.win` and `at.wide`. `at.wide` is false if there is too little space, and the fields of a row share one line. Fields are drawn again when something happens in the editor, such as a cursor move, not on a timer.

Terminals smaller than 60 columns or 24 lines don't get the header. Each row more than two needs another line. Without the header, the buffers are in the normal tabline and the branch is in the status line.

## Keys

- `<Tab>` and `<S-Tab>` choose in the palette.
- `<C-w>w` and `<C-w>W` skip the header, and a click in the buffer line opens that buffer.

There are no other keys. These functions are there for your own:

```lua
local buffers = require("masthead.buffers")

vim.keymap.set("n", "<S-h>", function() buffers.cycle(-1) end)
vim.keymap.set("n", "<S-l>", function() buffers.cycle(1) end)
vim.keymap.set("n", "<leader>1", function() buffers.go(1) end)
vim.keymap.set("n", "]B", function() buffers.move(1) end)
vim.keymap.set("n", "<leader>bp", buffers.pin)
-- or "left", "right"
vim.keymap.set("n", "<leader>bP", function() buffers.close("unpinned") end)
vim.keymap.set("n", "<leader>h", require("masthead").toggle)
```

## Colors

The highlight groups link to standard ones, so any colorscheme works. Define them to choose your own:

| Group | Used for |
|---|---|
| `MastheadEdge` | frame of the header |
| `MastheadTag` | labels and details |
| `MastheadName` | file or folder |
| `MastheadKey` | "Inside", keys in the palette |
| `MastheadCount` | language and package, new files |
| `MastheadGood`, `MastheadWarn`, `MastheadBad` | git changes, warnings, errors |
| `MastheadBranch` | branch in the header |
| `MastheadChanged` | unsaved buffers |
| `MastheadMode`, `MastheadStatusBranch` | mode and branch in the status line |
| `MastheadSelected`, `MastheadMatch` | chosen row and typed letters in the palette |

## Good to know

- `setup()` sets `statusline`, `tabline`, `showtabline`, `showcmdloc` and `laststatus=3`, and removes `blank` from `sessionoptions`. Don't use it together with another status line or buffer line plugin.
- The header is a real window. If a plugin gets confused by it, run its code with `require("masthead").without(function() ... end)`. `require("masthead").height()` returns the rows it takes.

## License

[MIT](LICENSE)
