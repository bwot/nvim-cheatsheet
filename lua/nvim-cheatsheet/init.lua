local config = require 'nvim-cheatsheet.config'
local sheets = require 'nvim-cheatsheet.sheets'
local ui = require 'nvim-cheatsheet.ui'

local M = {}

---@param opts? table
function M.setup(opts)
  config.setup(opts)
end

M.open = ui.open
M.close = ui.close
M.cycle = ui.cycle
M.toggle_pin = ui.toggle_pin
M.edit = ui.edit_current
M.new = ui.new_sheet
M.pick = ui.pick
M.list = sheets.list
M.is_open = ui.is_open
M.is_pinned = ui.is_pinned

return M
