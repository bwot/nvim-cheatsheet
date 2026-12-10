# nvim-cheatsheet

Lightweight, Markdown-backed Neovim cheatsheet viewer with floating popups, pinnable splits, Treesitter highlighting, built-in pure-Neovim sheets, and custom user sheets.

> **Note:** This plugin (code, built-in cheatsheets, documentation, and tests) was AI-generated based on interactive design requirements. Use and modify freely—see [LICENSE](./LICENSE).

## Features

- **Zero dependencies** — built entirely on native Neovim 0.10+ APIs (`nvim_open_win`, `vim.treesitter`) with responsive floating picker & prompt modals.
- **Peek or pin while you work** — open a centered floating popup for a quick glance, or press `p` to pin it to a split (`bottom`, `top`, `left`, or `right`) and jump focus straight back to your code so you can reference syntax while typing commands like `:s/...`.
- **5 built-in pure-Neovim cheatsheets** — concise tables + practical recipes out of the box:
  - `substitute` — Substitute (`:s`)
  - `motions` — Motions & Jumps
  - `text-objects` — Text Objects & Operators
  - `registers-macros` — Registers, Macros & Repeat
  - `visual-global` — Visual Block & Global Edits
- **Custom & overridable sheets** — add your own Markdown files for personal keymaps or tools, or press `e` on any built-in sheet to copy and customize it locally without losing edits on plugin updates.

## Requirements

- Neovim >= 0.10
- Optional (recommended): Treesitter `markdown` and `markdown_inline` parsers for rich Markdown highlighting

## Installation

Works out of the box with `:Cheatsheet` — calling `setup()` is only needed if you want to customize defaults.

### `vim.pack` (Neovim 0.12+)

```lua
vim.pack.add { 'https://github.com/bwot/nvim-cheatsheet' }
```

### `lazy.nvim`

```lua
{
  'bwot/nvim-cheatsheet',
  cmd = 'Cheatsheet',
}
```

## Keymaps

`nvim-cheatsheet` does not set any global keymaps for you. Add whichever mappings you like in your config (for example inside `plugin/nvim-cheatsheet.lua` or `lua/keymaps.lua`):

```lua
local cs = require 'nvim-cheatsheet'
local map = vim.keymap.set

map('n', '<leader>hh', cs.pick, { desc = 'Browse all cheatsheets' })
map('n', '<leader>hs', function()
  cs.open 'substitute'
end, { desc = 'Substitute (:s)' })
map('n', '<leader>hm', function()
  cs.open 'motions'
end, { desc = 'Motions & Jumps' })
map('n', '<leader>ht', function()
  cs.open 'text-objects'
end, { desc = 'Text Objects & Operators' })
map('n', '<leader>hr', function()
  cs.open 'registers-macros'
end, { desc = 'Registers, Macros & Repeat' })
map('n', '<leader>hv', function()
  cs.open 'visual-global'
end, { desc = 'Visual Block & Global Edits' })
```

If you use `lazy.nvim`, you can keep the plugin lazy-loaded via `keys`:

```lua
{
  'bwot/nvim-cheatsheet',
  cmd = 'Cheatsheet',
  keys = {
    { '<leader>hh', function() require('nvim-cheatsheet').pick() end, desc = 'Browse all cheatsheets' },
    { '<leader>hs', function() require('nvim-cheatsheet').open 'substitute' end, desc = 'Substitute (:s)' },
    { '<leader>hm', function() require('nvim-cheatsheet').open 'motions' end, desc = 'Motions & Jumps' },
    { '<leader>ht', function() require('nvim-cheatsheet').open 'text-objects' end, desc = 'Text Objects & Operators' },
    { '<leader>hr', function() require('nvim-cheatsheet').open 'registers-macros' end, desc = 'Registers, Macros & Repeat' },
    { '<leader>hv', function() require('nvim-cheatsheet').open 'visual-global' end, desc = 'Visual Block & Global Edits' },
  },
}
```

If you use `which-key.nvim`, you can label the `<leader>h` prefix:

```lua
require('which-key').add {
  { '<leader>h', group = 'Help / Cheatsheets' },
}
```

## Usage

### Commands

| Command | Description |
| --- | --- |
| `:Cheatsheet` or `:Cheatsheet pick` | Open interactive cheatsheet picker |
| `:Cheatsheet <id>` | Open a specific sheet by ID (supports `<Tab>` completion) |
| `:Cheatsheet pin` | Toggle between floating popup and pinned split |
| `:Cheatsheet edit [id]` | Edit the active (or specified) sheet (prompts to create a local copy for built-ins) |
| `:Cheatsheet new [id]` | Create a new custom Markdown sheet (prompts for an ID if omitted) and open it |
| `:Cheatsheet close` | Close the cheatsheet window |

### Controls Inside the Cheatsheet Window

| Key | Action |
| --- | --- |
| `<Tab>` / `<S-Tab>` | Cycle to the next / previous cheatsheet |
| `p` | Toggle between centered float and pinned split |
| `e` | Edit the current Markdown file |
| `a` | Create a new custom cheatsheet |
| `q` | Close the cheatsheet window |
| `<Esc>` | Close when floating; clear search highlights (`:nohlsearch`) when pinned |

In the picker modal, use `1`–`9` for quick selection, `<CR>` / `<Space>` to open, `a` to create a new sheet, or `q` / `<Esc>` to cancel.

## Custom Cheatsheets

You can add your own cheatsheets or customize any built-in sheet by placing standard `.md` files in your Neovim config's `cheatsheet/` directory:

- **macOS / Linux:** `~/.config/nvim/cheatsheet/`
- **Windows:** `%LOCALAPPDATA%\nvim\cheatsheet\`
- *(Matches `vim.fn.stdpath('config') .. '/cheatsheet'`, configurable via `dir`.)*

### Adding a New Sheet

Run `:Cheatsheet new` (or press `a` inside the viewer or picker) to enter a sheet ID and immediately open a starter Markdown file, or create one manually:

1. Create a Markdown file in that folder, e.g. `~/.config/nvim/cheatsheet/my-keymaps.md`.
2. The filename automatically becomes the sheet ID (`my-keymaps`) and display title (`My Keymaps`).
3. Open it immediately with `:Cheatsheet my-keymaps` or select it in `:Cheatsheet` — new files are discovered automatically without restarting Neovim.

To pin your sheet to the top of the list or customize its title, add an entry under `sheets` in `setup()`:

```lua
require('nvim-cheatsheet').setup {
  sheets = {
    ['my-keymaps'] = {
      title = 'My Workflow',
      order = 1, -- appear first (built-ins use 10..50)
    },
  },
}
```

You can also bind a keymap directly to your custom sheet:

```lua
vim.keymap.set('n', '<leader>hk', function()
  require('nvim-cheatsheet').open 'my-keymaps'
end, { desc = 'My Workflow' })
```

### Example User Cheatsheet

Save this as `~/.config/nvim/cheatsheet/my-keymaps.md` and run `:Cheatsheet my-keymaps` (then press `p` whenever you want to keep it pinned while working):

```markdown
# My Neovim Workflow

## LSP & Diagnostics

| Key | Action |
| --- | --- |
| `grd` / `grr` | Go to definition / list references |
| `grn` / `gra` | Rename symbol / code action |
| `K` | Hover docs (press again to enter float) |
| `[d` / `]d` | Previous / next diagnostic |

## Search & Files (Telescope)

| Key | Action |
| --- | --- |
| `<leader>ff` | Find files in project |
| `<leader>fg` | Live grep across workspace |
| `<leader>fb` | Switch open buffers |
| `<C-q>` *(in picker)* | Send results to Quickfix list |

## Git Hunks & Quickfix

| Key | Action |
| --- | --- |
| `]c` / `[c` | Next / previous Git hunk |
| `<leader>gp` / `<leader>gr` | Preview / reset hunk under cursor |
| `]q` / `[q` | Next / previous Quickfix item |
| `:cdo s/old/new/gc \| update` | Search & replace across Quickfix files |
```

### Overriding a Built-in Sheet

There are two ways to tweak a bundled sheet (such as `substitute.md` or `motions.md`) so your changes survive plugin updates:

1. **From inside Neovim (easiest):** open the built-in sheet and press `e`. You'll be prompted to copy it into `~/.config/nvim/cheatsheet/` and open the local copy for editing.
2. **Manually:** create a file with the same filename as a built-in (e.g. `~/.config/nvim/cheatsheet/substitute.md`).

Overridden sheets take precedence over the bundled version and show `*` in the window title (`[override]` in the picker). Delete your local file at any time to restore the built-in sheet.

## Configuration

Pass any options you want to change to `require('nvim-cheatsheet').setup { ... }`. Below are all available options and their defaults:

```lua
require('nvim-cheatsheet').setup {
  -- Folder scanned for your custom sheets and overrides of built-ins
  -- (defaults to ~/.config/nvim/cheatsheet on macOS/Linux)
  dir = vim.fn.stdpath 'config' .. '/cheatsheet',

  -- Set to false to show only your own sheets from `dir`
  include_builtins = true,

  -- Per-sheet metadata overrides keyed by sheet ID (filename without .md)
  sheets = {
    -- ['my-keymaps'] = { title = 'My Workflow', order = 1 },
  },

  ui = {
    border = 'rounded',    -- string | table | nil (nil inherits vim.o.winborder)
    max_width = 0.86,      -- fraction of screen (0..1) or fixed columns (>1)
    max_height = 0.82,     -- fraction of screen (0..1) or fixed lines (>1)
    min_width = 68,
    min_height = 12,
    conceallevel = 2,      -- hides Markdown syntax markers cleanly
    concealcursor = 'nc',
    pin = {
      position = 'bottom', -- 'bottom' | 'top' | 'right' | 'left'
      size = 0.36,         -- fraction (0..1) or fixed lines/columns (>1)
      max_size = 0.45,
      min_size = 10,
      return_focus = true, -- jump back to your code window after pinning
    },
    -- Buffer-local keys inside the cheatsheet window (set any to false to disable)
    keys = {
      close = 'q',
      close_float = '<Esc>',
      next = '<Tab>',
      prev = '<S-Tab>',
      pin = 'p',
      edit = 'e',
      new = 'a',
    },
  },
}
```

## Highlights

The UI defines linkable highlight groups (with `default = true`) so your colorscheme works out of the box and any group can be overridden:

| Group | Default Link | Used For |
| --- | --- | --- |
| `NvimCheatsheetTitle` | `Title` | Window and pinned winbar titles |
| `NvimCheatsheetBorder` | `FloatBorder` | Floating window and modal borders |
| `NvimCheatsheetMuted` | `Dimmed` *(0.13+)* / `Comment` | Footer hints and pinned winbar hints |
| `NvimCheatsheetKey` | `Special` | Quick-select numbers (`1`–`9`) in modals |
| `NvimCheatsheetOverride` | `DiagnosticWarn` | `[override]` tag in the picker |
| `NvimCheatsheetCustom` | `DiagnosticInfo` | `[custom]` tag in the picker |

## License

Released into the public domain under [The Unlicense](./LICENSE).
