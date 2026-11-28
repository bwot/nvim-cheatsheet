if vim.g.loaded_nvim_cheatsheet then
  return
end
vim.g.loaded_nvim_cheatsheet = true

local subcommands = { 'pick', 'pin', 'close', 'edit', 'new' }

vim.api.nvim_create_user_command('Cheatsheet', function(cmd)
  local cs = require 'nvim-cheatsheet'
  local fargs = cmd.fargs or {}
  local sub = fargs[1]

  if not sub or sub == '' or sub == 'pick' then
    cs.pick()
  elseif sub == 'close' then
    cs.close()
  elseif sub == 'pin' then
    cs.toggle_pin()
  elseif sub == 'edit' then
    cs.edit(fargs[2])
  elseif sub == 'new' then
    cs.new(fargs[2])
  else
    cs.open(sub)
  end
end, {
  nargs = '*',
  desc = 'Open or manage nvim-cheatsheet popups',
  complete = function(arg_lead, cmd_line, cursor_pos)
    local cs = require 'nvim-cheatsheet'
    local prefix = cmd_line:sub(1, cursor_pos)
    local parts = vim.split(prefix, '%s+', { trimempty = true })
    local arg_idx = prefix:match '%s$' and #parts or math.max(1, #parts - 1)

    local items = {}
    if arg_idx == 1 then
      for _, sheet in ipairs(cs.list()) do
        table.insert(items, sheet.id)
      end
      for _, sub in ipairs(subcommands) do
        table.insert(items, sub)
      end
    elseif arg_idx == 2 and parts[2] == 'edit' then
      for _, sheet in ipairs(cs.list()) do
        table.insert(items, sheet.id)
      end
    else
      return {}
    end

    if arg_lead == '' then
      return items
    end
    return vim.tbl_filter(function(item)
      return vim.startswith(item, arg_lead)
    end, items)
  end,
})
