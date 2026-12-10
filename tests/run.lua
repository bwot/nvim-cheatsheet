-- Standalone headless test suite for nvim-cheatsheet
-- Run from the plugin root:
--   NVIM_LOG_FILE=/tmp/nvim-cheatsheet-test.log nvim --headless -u NONE -i NONE --cmd 'set rtp+=.' -l tests/run.lua

local tmp_dir = vim.fn.tempname()
vim.fn.mkdir(tmp_dir, 'p')

local function feed(keys)
  local term = vim.api.nvim_replace_termcodes(keys, true, false, true)
  vim.api.nvim_feedkeys(term, 'tx', false)
end

-- Source plugin entry point
vim.cmd.runtime 'plugin/nvim-cheatsheet.lua'

local cs = require 'nvim-cheatsheet'
cs.setup {
  dir = tmp_dir,
}

-- Add a custom user sheet to verify auto-discovery
vim.fn.writefile({ '# Custom Sheet', '', 'Hello from user dir.' }, tmp_dir .. '/custom.md')

local orig_win = vim.api.nvim_get_current_win()

-- 1. Built-ins + custom sheet discovered
local list = cs.list()
assert(#list == 6, 'expected 5 built-ins + 1 custom sheet, got ' .. #list)
assert(list[1].id == 'substitute' and list[1].source == 'builtin', 'expected substitute built-in first')
assert(list[6].id == 'custom' and list[6].source == 'user', 'expected custom user sheet last')

-- 2. Open floating window
cs.open 'substitute'
assert(cs.is_open() and not cs.is_pinned(), 'expected open floating window')
local float_win = vim.api.nvim_get_current_win()
assert(float_win ~= orig_win, 'expected float focus')
assert(vim.api.nvim_win_get_config(float_win).relative == 'editor', 'expected editor float')
assert(vim.bo.filetype == 'markdown', 'expected markdown filetype')
assert(vim.wo[float_win].conceallevel == 2, 'expected conceallevel 2')

-- 3. Cycle sheets
cs.cycle(1)
assert(vim.api.nvim_buf_get_lines(0, 0, 1, false)[1] == '# Motions & Jumps', 'cycle(1) failed')
cs.cycle(-1)
assert(vim.api.nvim_buf_get_lines(0, 0, 1, false)[1] == '# Substitute (`:s`)', 'cycle(-1) failed')

-- 4. Pin to bottom split -> focus returns to orig_win
cs.toggle_pin()
assert(cs.is_open() and cs.is_pinned(), 'expected pinned window')
assert(vim.api.nvim_get_current_win() == orig_win, 'expected focus returned to code window')
local wins = vim.api.nvim_tabpage_list_wins(0)
assert(#wins == 2, 'expected 2 windows, got ' .. #wins)
local split_win = wins[1] == orig_win and wins[2] or wins[1]
assert(vim.api.nvim_win_get_config(split_win).relative == '', 'expected non-float split')
assert(vim.wo[split_win].winfixheight == true, 'expected winfixheight on bottom split')

-- 5. Calling open from code window focuses pinned split & switches sheet
cs.open 'visual-global'
assert(vim.api.nvim_get_current_win() == split_win, 'expected pinned split focused')
assert(vim.api.nvim_buf_get_lines(0, 0, 1, false)[1] == '# Visual Block & Global Edits', 'switch failed')

-- 6. Unpin back to floating
cs.toggle_pin()
assert(cs.is_open() and not cs.is_pinned(), 'expected unpinned float')

-- 7. Built-in edit opens floating select modal before copying (test cancel then confirm)
cs.edit()
assert(vim.bo.filetype == 'nvim-cheatsheet-select', 'expected floating select modal for built-in edit')
assert(vim.api.nvim_win_get_config(0).relative == 'win', 'expected modal anchored to floating viewer')
feed 'q'
vim.wait(200, function()
  return vim.bo.filetype ~= 'nvim-cheatsheet-select'
end, 10)
assert(vim.uv.fs_stat(tmp_dir .. '/visual-global.md') == nil, 'cancel should not copy file')

cs.edit()
assert(vim.bo.filetype == 'nvim-cheatsheet-select', 'expected floating select modal for built-in edit confirm')
feed '1'
local copied_ok = vim.wait(500, function()
  return vim.uv.fs_stat(tmp_dir .. '/visual-global.md') ~= nil
    and vim.api.nvim_buf_get_name(0):match 'visual%-global%.md$' ~= nil
end, 10)
assert(copied_ok, 'confirm should create override copy and open it')

-- 8. Override takes precedence over built-in
local overridden = vim.tbl_filter(function(s)
  return s.id == 'visual-global'
end, cs.list())[1]
assert(overridden and overridden.source == 'override', 'expected source=override after copy')

-- 9. Direct edit on user sheet does NOT open select modal
cs.open 'custom'
cs.edit()
assert(vim.bo.filetype ~= 'nvim-cheatsheet-select', 'user sheet edit should not open select modal')
assert(vim.api.nvim_buf_get_name(0):match 'custom%.md$', 'should open custom.md directly')

-- 10. :Cheatsheet user command & completion
assert(vim.fn.exists ':Cheatsheet' == 2, 'expected :Cheatsheet command')
local comp_all = vim.fn.getcompletion('Cheatsheet ', 'cmdline')
assert(vim.tbl_contains(comp_all, 'substitute'), 'expected substitute in :Cheatsheet completion')
assert(vim.tbl_contains(comp_all, 'pick'), 'expected pick subcommand in :Cheatsheet completion')
local comp_edit = vim.fn.getcompletion('Cheatsheet edit vis', 'cmdline')
assert(
  #comp_edit == 1 and comp_edit[1] == 'visual-global',
  'expected visual-global in :Cheatsheet edit completion'
)
if vim.fn.has 'nvim-0.13' == 1 then
  local comp_custom = vim.fn.getcompletion('Cheatsheet cus', 'cmdline')
  assert(#comp_custom == 1 and comp_custom[1] == 'custom', 'expected custom in :Cheatsheet completion')
  local comp_sub = vim.fn.getcompletion('Cheatsheet pi', 'cmdline')
  assert(
    vim.tbl_contains(comp_sub, 'pick') and vim.tbl_contains(comp_sub, 'pin'),
    'expected pick and pin subcommands in :Cheatsheet completion'
  )
end
vim.cmd 'Cheatsheet motions'
assert(cs.is_open(), 'expected :Cheatsheet motions to open window')
vim.cmd 'Cheatsheet close'
assert(not cs.is_open(), 'expected :Cheatsheet close to close window')

-- 11. Right-side vertical pin position works too (using `ui` config namespace)
cs.setup {
  dir = tmp_dir,
  ui = {
    pin = { position = 'right', return_focus = false },
  },
}
cs.open 'motions'
cs.toggle_pin()
assert(cs.is_pinned(), 'expected right split pinned')
assert(vim.wo[vim.api.nvim_get_current_win()].winfixwidth == true, 'expected winfixwidth on right split')
cs.close()

-- 12. No global keymaps or which-key, linkable NvimCheatsheet* highlights, and floating picker modal
assert(vim.fn.maparg('<leader>hh', 'n') == '', 'setup must not register <leader>hh')
assert(vim.fn.maparg('<leader>hs', 'n') == '', 'setup must not register <leader>hs')
assert(package.loaded['which-key'] == nil, 'setup must not load which-key')
assert(list[1].key == nil, 'expected sheet.key to be nil')

cs.pick()
assert(vim.bo.filetype == 'nvim-cheatsheet-select', 'expected floating picker modal')
assert(vim.api.nvim_win_get_config(0).relative == 'editor', 'expected editor-centered picker when viewer closed')
local picker_line1 = vim.api.nvim_buf_get_lines(0, 0, 1, false)[1]
assert(
  picker_line1:find('1. Substitute (:s)', 1, true) ~= nil,
  'expected picker item without key prefix, got: ' .. tostring(picker_line1)
)

local expected_muted = vim.fn.hlexists 'Dimmed' == 1 and 'Dimmed' or 'Comment'
for group, target in pairs {
  NvimCheatsheetTitle = 'Title',
  NvimCheatsheetBorder = 'FloatBorder',
  NvimCheatsheetMuted = expected_muted,
  NvimCheatsheetKey = 'Special',
  NvimCheatsheetOverride = 'DiagnosticWarn',
  NvimCheatsheetCustom = 'DiagnosticInfo',
} do
  local hl = vim.api.nvim_get_hl(0, { name = group })
  assert(hl.link == target, ('expected %s linked to %s, got %s'):format(group, target, tostring(hl.link)))
end

feed '1'
local picked_ok = vim.wait(500, function()
  return cs.is_open() and vim.bo.filetype == 'markdown'
end, 10)
assert(picked_ok, 'pressing 1 in picker should open substitute sheet')
assert(vim.api.nvim_buf_get_lines(0, 0, 1, false)[1] == '# Substitute (`:s`)', 'expected substitute opened from picker')
cs.close()

-- 13. New-sheet workflow (direct, existing non-overwrite, invalid ID, and interactive input modal)
cs.new 'my-notes'
local notes_path = tmp_dir .. '/my-notes.md'
assert(vim.uv.fs_stat(notes_path) ~= nil, 'cs.new should create my-notes.md')
assert(vim.api.nvim_buf_get_name(0):match 'my%-notes%.md$', 'cs.new should open my-notes.md')
assert(vim.api.nvim_buf_get_lines(0, 0, 1, false)[1] == '# My Notes', 'expected formatted title heading')

vim.fn.writefile({ '# My Notes', '', 'keep me' }, notes_path)
cs.new 'my-notes'
assert(vim.fn.readfile(notes_path)[3] == 'keep me', 'cs.new on existing sheet must not overwrite')

cs.new '../bad'
assert(vim.uv.fs_stat(tmp_dir .. '/../bad.md') == nil, 'invalid sheet ID must not create file')

vim.cmd 'Cheatsheet new'
assert(vim.bo.filetype == 'nvim-cheatsheet-prompt', 'expected floating input prompt on :Cheatsheet new')
vim.api.nvim_buf_set_lines(0, 0, -1, false, { 'quick-sheet' })
feed '<CR>'
local created_interactive = vim.wait(500, function()
  return vim.uv.fs_stat(tmp_dir .. '/quick-sheet.md') ~= nil
    and vim.api.nvim_buf_get_name(0):match 'quick%-sheet%.md$' ~= nil
end, 10)
assert(created_interactive, 'confirming floating input modal should create and open quick-sheet.md')

-- 14. VimResized relayout keeps floating window valid
cs.open 'motions'
assert(cs.is_open() and not cs.is_pinned(), 'expected floating window before VimResized')
vim.api.nvim_exec_autocmds('VimResized', {})
assert(cs.is_open(), 'expected viewer to remain open after VimResized')
cs.close()

-- Clean up temp dir
vim.fn.delete(tmp_dir, 'rf')

print 'ALL NVIM-CHEATSHEET PLUGIN TESTS PASSED'
