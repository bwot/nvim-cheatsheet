if vim.g.loaded_nvim_cheatsheet then
  return
end
vim.g.loaded_nvim_cheatsheet = true

local subcommands = {
  { name = 'pick', desc = 'Open interactive cheatsheet picker' },
  { name = 'pin', desc = 'Toggle float / pinned split' },
  { name = 'close', desc = 'Close cheatsheet window' },
  { name = 'edit', desc = 'Edit active or specified cheatsheet' },
  { name = 'new', desc = 'Create a new custom cheatsheet' },
}

local function format_sheet_completion(sheet, rich)
  if not rich then
    return sheet.id
  end
  local tag = sheet.source == 'override' and ' [override]' or (sheet.source == 'user' and ' [custom]' or '')
  return {
    word = sheet.id,
    kind = 'doc',
    menu = sheet.title .. tag,
  }
end

local function format_subcommand_completion(sub, rich)
  if not rich then
    return sub.name
  end
  return {
    word = sub.name,
    kind = 'cmd',
    menu = sub.desc,
  }
end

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

    local rich = vim.fn.has 'nvim-0.13' == 1
    local items = {}
    if arg_idx == 1 then
      for _, sheet in ipairs(cs.list()) do
        table.insert(items, format_sheet_completion(sheet, rich))
      end
      for _, sub in ipairs(subcommands) do
        table.insert(items, format_subcommand_completion(sub, rich))
      end
    elseif arg_idx == 2 and parts[2] == 'edit' then
      for _, sheet in ipairs(cs.list()) do
        table.insert(items, format_sheet_completion(sheet, rich))
      end
    else
      return {}
    end

    if arg_lead == '' then
      return items
    end
    return vim.tbl_filter(function(item)
      local word = type(item) == 'table' and item.word or item
      return vim.startswith(word, arg_lead)
    end, items)
  end,
})
