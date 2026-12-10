local config = require 'nvim-cheatsheet.config'
local sheets_mod = require 'nvim-cheatsheet.sheets'

local M = {}

local ns = vim.api.nvim_create_namespace 'nvim_cheatsheet_ui'

local state = {
  buf = nil,
  win = nil,
  pinned = false,
  current_id = nil,
  prev_win = nil,
  modal_win = nil,
  modal_relayout = nil,
  resize_au = nil,
}

local split_direction_map = {
  bottom = 'below',
  top = 'above',
  right = 'right',
  left = 'left',
}

local win_hl = 'FloatTitle:NvimCheatsheetTitle,FloatBorder:NvimCheatsheetBorder,FloatFooter:NvimCheatsheetMuted'

local function setup_highlights()
  local muted_target = vim.fn.hlexists 'Dimmed' == 1 and 'Dimmed' or 'Comment'
  local links = {
    NvimCheatsheetTitle = 'Title',
    NvimCheatsheetBorder = 'FloatBorder',
    NvimCheatsheetMuted = muted_target,
    NvimCheatsheetKey = 'Special',
    NvimCheatsheetOverride = 'DiagnosticWarn',
    NvimCheatsheetCustom = 'DiagnosticInfo',
  }
  for group, target in pairs(links) do
    vim.api.nvim_set_hl(0, group, { link = target, default = true })
  end
end

local function is_win_open()
  return state.win ~= nil and vim.api.nvim_win_is_valid(state.win)
end

local function is_buf_valid()
  return state.buf ~= nil and vim.api.nvim_buf_is_valid(state.buf)
end

local function is_modal_open()
  return state.modal_win ~= nil and vim.api.nvim_win_is_valid(state.modal_win)
end

local function resolve_dim(value, total)
  if value <= 1 then
    return math.floor(total * value)
  end
  return math.floor(value)
end

local function resolve_border()
  local border = config.options.ui.border
  if border == nil and vim.o.winborder ~= '' then
    return vim.o.winborder
  end
  return border
end

local function truncate_width(str, max_w)
  str = str or ''
  max_w = math.max(0, max_w)
  if max_w == 0 then
    return ''
  end
  if vim.fn.strdisplaywidth(str) <= max_w then
    return str
  end
  if max_w == 1 then
    return '…'
  end
  local lo, hi = 0, vim.fn.strchars(str)
  while lo < hi do
    local mid = math.floor((lo + hi + 1) / 2)
    local sub = vim.fn.strcharpart(str, 0, mid)
    if vim.fn.strdisplaywidth(sub) <= max_w - 1 then
      lo = mid
    else
      hi = mid - 1
    end
  end
  return vim.fn.strcharpart(str, 0, lo) .. '…'
end

local function wrap_text(prefix, text, max_w, cont_indent)
  max_w = math.max(8, max_w)
  cont_indent = cont_indent or ''
  if vim.fn.strdisplaywidth(cont_indent) > math.floor(max_w * 0.45) then
    cont_indent = '  '
  end
  text = tostring(text or '')
  if text == '' then
    return { truncate_width(prefix, max_w) }
  end

  local lines = {}
  local cur = prefix
  if vim.fn.strdisplaywidth(cur) >= max_w then
    lines[#lines + 1] = truncate_width(cur, max_w)
    cur = cont_indent
  end
  local cur_w = vim.fn.strdisplaywidth(cur)
  local cont_w = vim.fn.strdisplaywidth(cont_indent)

  for word in text:gmatch '%S+' do
    local need_space = cur ~= prefix and cur ~= cont_indent
    local word_w = vim.fn.strdisplaywidth(word)
    local add_w = (need_space and 1 or 0) + word_w

    if cur_w + add_w <= max_w then
      cur = cur .. (need_space and ' ' or '') .. word
      cur_w = cur_w + add_w
    else
      if need_space then
        lines[#lines + 1] = cur
        cur = cont_indent
        cur_w = cont_w
      end
      if cur_w + word_w <= max_w then
        cur = cur .. word
        cur_w = cur_w + word_w
      else
        local pos = 0
        local total = vim.fn.strchars(word)
        while pos < total do
          local avail = math.max(1, max_w - cur_w)
          local lo, hi = 1, total - pos
          while lo < hi do
            local mid = math.floor((lo + hi + 1) / 2)
            if vim.fn.strdisplaywidth(vim.fn.strcharpart(word, pos, mid)) <= avail then
              lo = mid
            else
              hi = mid - 1
            end
          end
          local chunk = vim.fn.strcharpart(word, pos, lo)
          cur = cur .. chunk
          cur_w = cur_w + vim.fn.strdisplaywidth(chunk)
          pos = pos + lo
          if pos < total then
            lines[#lines + 1] = cur
            cur = cont_indent
            cur_w = cont_w
          end
        end
      end
    end
  end

  if #lines == 0 or cur ~= cont_indent then
    lines[#lines + 1] = cur
  end
  return lines
end

local function pin_label(position)
  if position == 'right' or position == 'left' or position == 'top' then
    return 'pin ' .. position
  end
  return 'pin bottom'
end

local function build_hints(pinned)
  local keys = config.options.ui.keys
  local parts = {}

  if keys.next and keys.prev then
    table.insert(parts, string.format('[%s/%s] switch', keys.next:gsub('[<>]', ''), keys.prev:gsub('[<>]', '')))
  end
  if keys.pin then
    local action = pinned and 'float' or pin_label(config.options.ui.pin.position)
    table.insert(parts, string.format('[%s] %s', keys.pin, action))
  end
  if keys.edit then
    table.insert(parts, string.format('[%s] edit', keys.edit))
  end
  if keys.new then
    table.insert(parts, string.format('[%s] new', keys.new))
  end
  if keys.close then
    local close_hint = (not pinned and keys.close_float) and (keys.close .. '/' .. keys.close_float:gsub('[<>]', ''))
      or keys.close
    table.insert(parts, string.format('[%s] close', close_hint))
  end

  return table.concat(parts, '  ')
end

local function compute_float_config(lines, sheet, idx, total)
  local ucfg = config.options.ui
  local max_line_width = 0
  for _, line in ipairs(lines) do
    local w = vim.fn.strdisplaywidth(line)
    if w > max_line_width then
      max_line_width = w
    end
  end

  local columns = vim.o.columns
  local editor_height = math.max(6, vim.o.lines - vim.o.cmdheight - 2)

  local max_w_cfg = ucfg.max_width
  if max_w_cfg <= 1 and columns < 100 then
    max_w_cfg = math.max(max_w_cfg, 0.94)
  end

  local max_w = math.max(20, math.min(columns - 2, resolve_dim(max_w_cfg, columns)))
  local min_w = math.min(ucfg.min_width, max_w)
  local width = math.min(math.max(max_line_width + 4, min_w), max_w)

  local max_h = math.max(6, math.min(editor_height, resolve_dim(ucfg.max_height, editor_height)))
  local min_h = math.min(ucfg.min_height, max_h)
  local height = math.min(math.max(#lines + 1, min_h), max_h)

  local row = math.max(0, math.floor((editor_height - height) / 2))
  local col = math.max(0, math.floor((columns - width) / 2))

  local badge = sheet.source == 'override' and ' *' or ''
  local text_budget = math.max(8, width - 2)
  local title_str = truncate_width(string.format('%s%s (%d/%d)', sheet.title, badge, idx, total), text_budget)
  local hints = build_hints(false)
  local footer_str = hints ~= '' and truncate_width(hints, text_budget) or nil

  return {
    relative = 'editor',
    width = width,
    height = height,
    row = row,
    col = col,
    style = 'minimal',
    border = resolve_border(),
    title = ' ' .. title_str .. ' ',
    title_pos = 'center',
    footer = footer_str and (' ' .. footer_str .. ' ') or nil,
    footer_pos = 'center',
  }
end

local function compute_split_config(lines)
  local pin = config.options.ui.pin
  local pos = pin.position or 'bottom'
  local split = split_direction_map[pos] or 'below'
  local is_vertical = split == 'left' or split == 'right'

  if is_vertical then
    local total = vim.o.columns
    local target = resolve_dim(pin.size, total)
    local max_s = resolve_dim(pin.max_size, total)
    local min_s = math.min(pin.min_size, max_s)
    local max_line_width = 0
    for _, line in ipairs(lines) do
      local w = vim.fn.strdisplaywidth(line)
      if w > max_line_width then
        max_line_width = w
      end
    end
    local width = math.max(min_s, math.min(max_s, math.max(target, math.min(max_line_width + 4, max_s))))
    return { split = split, win = -1, width = width }, true
  end

  local total = vim.o.lines
  local target = resolve_dim(pin.size, total)
  local max_s = resolve_dim(pin.max_size, total)
  local min_s = math.min(pin.min_size, max_s)
  local content_h = #lines + 2
  local height = math.max(min_s, math.min(max_s, math.min(content_h, math.max(target, min_s))))
  return { split = split, win = -1, height = height }, false
end

local function configure_window(win, sheet, idx, total, pinned, is_vertical)
  local ucfg = config.options.ui
  vim.wo[win].wrap = true
  vim.wo[win].linebreak = true
  vim.wo[win].conceallevel = ucfg.conceallevel
  vim.wo[win].concealcursor = ucfg.concealcursor
  vim.wo[win].number = false
  vim.wo[win].relativenumber = false
  vim.wo[win].signcolumn = 'no'
  vim.wo[win].foldcolumn = '0'
  vim.wo[win].colorcolumn = ''
  vim.wo[win].cursorline = true
  vim.wo[win].spell = false
  vim.wo[win].winfixheight = pinned and not is_vertical
  vim.wo[win].winfixwidth = pinned and is_vertical

  if pinned then
    local win_w = math.max(16, vim.api.nvim_win_get_width(win))
    local badge = sheet.source == 'override' and ' *' or ''
    local title_raw = string.format('%s%s (%d/%d)', sheet.title, badge, idx, total)
    local hints_raw = build_hints(true)
    local title_str = truncate_width(title_raw, math.max(8, win_w - 4))
    local title_w = vim.fn.strdisplaywidth(title_str)
    local avail_hints = win_w - title_w - 6
    local title = title_str:gsub('%%', '%%%%')
    if avail_hints >= 10 and hints_raw ~= '' then
      local hints = truncate_width(hints_raw, avail_hints):gsub('%%', '%%%%')
      vim.wo[win].winbar =
        string.format('%%=%%#NvimCheatsheetTitle# %s %%*   %%#NvimCheatsheetMuted#%s%%=', title, hints)
    else
      vim.wo[win].winbar = string.format('%%=%%#NvimCheatsheetTitle# %s %%*%%=', title)
    end
    vim.wo[win].winhighlight = ''
  else
    vim.wo[win].winbar = ''
    vim.wo[win].winhighlight = win_hl
  end
end

local function clear_resize_au()
  if state.resize_au then
    pcall(vim.api.nvim_del_autocmd, state.resize_au)
    state.resize_au = nil
  end
end

local function ensure_resize_au()
  if state.resize_au then
    return
  end
  state.resize_au = vim.api.nvim_create_autocmd('VimResized', {
    callback = function()
      local has_win = is_win_open()
      local has_modal = is_modal_open()
      if not has_win and not has_modal then
        clear_resize_au()
        return
      end

      if has_win and state.current_id then
        local sheet, idx, all_sheets = sheets_mod.find(state.current_id)
        if sheet then
          if state.pinned then
            local pos = config.options.ui.pin.position or 'bottom'
            local is_vertical = pos == 'left' or pos == 'right'
            configure_window(state.win, sheet, idx, #all_sheets, true, is_vertical)
          else
            local lines = is_buf_valid() and vim.api.nvim_buf_get_lines(state.buf, 0, -1, false) or {}
            pcall(vim.api.nvim_win_set_config, state.win, compute_float_config(lines, sheet, idx, #all_sheets))
          end
        end
      end

      if type(state.modal_relayout) == 'function' then
        state.modal_relayout()
      end
    end,
  })
end

local function close_modal()
  state.modal_relayout = nil
  local mwin = state.modal_win
  state.modal_win = nil
  if mwin and vim.api.nvim_win_is_valid(mwin) then
    pcall(vim.api.nvim_win_close, mwin, true)
  end
end

local function attach_win_closed(win)
  vim.api.nvim_create_autocmd('WinClosed', {
    pattern = tostring(win),
    once = true,
    callback = function()
      if state.win == win then
        state.win = nil
        state.pinned = false
        if not is_modal_open() then
          clear_resize_au()
        end
      end
    end,
  })
end

local function restore_prev_win()
  if state.prev_win and vim.api.nvim_win_is_valid(state.prev_win) and state.prev_win ~= state.win then
    vim.api.nvim_set_current_win(state.prev_win)
  end
end

function M.close()
  close_modal()
  clear_resize_au()
  local win = state.win
  state.win = nil
  state.pinned = false
  if win and vim.api.nvim_win_is_valid(win) then
    vim.api.nvim_win_close(win, true)
  end
  restore_prev_win()
end

local function ensure_buffer()
  if is_buf_valid() then
    return state.buf
  end

  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].buftype = 'nofile'
  vim.bo[buf].bufhidden = 'wipe'
  vim.bo[buf].swapfile = false
  vim.bo[buf].buflisted = false
  vim.bo[buf].filetype = 'markdown'

  local keys = config.options.ui.keys
  local opts = { buffer = buf, silent = true, nowait = true }

  if keys.close then
    vim.keymap.set('n', keys.close, M.close, vim.tbl_extend('force', opts, { desc = 'Close cheatsheet' }))
  end
  if keys.close_float then
    vim.keymap.set('n', keys.close_float, function()
      if state.pinned then
        vim.cmd.nohlsearch()
      else
        M.close()
      end
    end, vim.tbl_extend('force', opts, { desc = 'Close floating cheatsheet' }))
  end
  if keys.next then
    vim.keymap.set('n', keys.next, function()
      M.cycle(1)
    end, vim.tbl_extend('force', opts, { desc = 'Next cheatsheet' }))
  end
  if keys.prev then
    vim.keymap.set('n', keys.prev, function()
      M.cycle(-1)
    end, vim.tbl_extend('force', opts, { desc = 'Previous cheatsheet' }))
  end
  if keys.pin then
    vim.keymap.set('n', keys.pin, M.toggle_pin, vim.tbl_extend('force', opts, { desc = 'Toggle split pin' }))
  end
  if keys.edit then
    vim.keymap.set('n', keys.edit, function()
      M.edit_current()
    end, vim.tbl_extend('force', opts, { desc = 'Edit cheatsheet markdown' }))
  end
  if keys.new then
    vim.keymap.set('n', keys.new, function()
      M.new_sheet()
    end, vim.tbl_extend('force', opts, { desc = 'New custom cheatsheet' }))
  end

  state.buf = buf
  return buf
end

local function populate_buffer(buf, lines)
  vim.bo[buf].modifiable = true
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false
  vim.bo[buf].modified = false
  pcall(vim.treesitter.start, buf, 'markdown')
end

local function render(sheet, idx, total, opts)
  opts = opts or {}
  setup_highlights()

  local lines = sheets_mod.read(sheet)
  local buf = ensure_buffer()
  populate_buffer(buf, lines)
  state.current_id = sheet.id

  local pos = config.options.ui.pin.position or 'bottom'
  local is_vertical = pos == 'left' or pos == 'right'

  if is_win_open() then
    if state.pinned then
      vim.api.nvim_win_set_buf(state.win, buf)
      configure_window(state.win, sheet, idx, total, true, is_vertical)
      if opts.focus ~= false then
        vim.api.nvim_set_current_win(state.win)
      end
    else
      vim.api.nvim_win_set_buf(state.win, buf)
      vim.api.nvim_win_set_config(state.win, compute_float_config(lines, sheet, idx, total))
      configure_window(state.win, sheet, idx, total, false, false)
    end
    vim.api.nvim_win_set_cursor(state.win, { 1, 0 })
    ensure_resize_au()
    return
  end

  if opts.pinned then
    local split_cfg, vertical = compute_split_config(lines)
    local win = vim.api.nvim_open_win(buf, true, split_cfg)
    state.win = win
    state.pinned = true
    configure_window(win, sheet, idx, total, true, vertical)
    vim.api.nvim_win_set_cursor(win, { 1, 0 })
    attach_win_closed(win)
    ensure_resize_au()
    if opts.return_focus then
      restore_prev_win()
    end
  else
    local win = vim.api.nvim_open_win(buf, true, compute_float_config(lines, sheet, idx, total))
    state.win = win
    state.pinned = false
    configure_window(win, sheet, idx, total, false, false)
    vim.api.nvim_win_set_cursor(win, { 1, 0 })
    attach_win_closed(win)
    ensure_resize_au()
  end
end

local function modal_win_config(desired_w, desired_h, title, footer)
  local anchor_win = is_win_open() and not state.pinned
  local parent_w = anchor_win and vim.api.nvim_win_get_width(state.win) or vim.o.columns
  local parent_h = anchor_win and vim.api.nvim_win_get_height(state.win)
    or math.max(6, vim.o.lines - vim.o.cmdheight - 2)
  local max_w = math.max(20, parent_w - 4)
  local w = math.max(math.min(20, max_w), math.min(desired_w, max_w))
  local max_h = math.max(1, parent_h - (anchor_win and 3 or 5))
  local h = math.max(1, math.min(desired_h, max_h))

  local title_str = truncate_width(vim.trim(title or ''), math.max(8, w - 2))
  local footer_str = truncate_width(vim.trim(footer or ''), math.max(8, w - 2))

  local opts = {
    width = w,
    height = h,
    style = 'minimal',
    border = resolve_border(),
    title = ' ' .. title_str .. ' ',
    title_pos = 'left',
    footer = footer_str ~= '' and (' ' .. footer_str .. ' ') or nil,
    footer_pos = 'right',
    zindex = 100,
  }

  if anchor_win then
    opts.relative = 'win'
    opts.win = state.win
    opts.row = math.max(1, math.floor((parent_h - h) / 2))
    opts.col = math.max(1, math.floor((parent_w - w) / 2))
  else
    opts.relative = 'editor'
    opts.row = math.max(0, math.floor((parent_h - h) / 2))
    opts.col = math.max(0, math.floor((parent_w - w) / 2))
  end

  return opts
end

local function restore_after_modal(return_win)
  if is_win_open() then
    pcall(vim.api.nvim_set_current_win, state.win)
  elseif return_win and vim.api.nvim_win_is_valid(return_win) then
    pcall(vim.api.nvim_set_current_win, return_win)
  end
  if not is_win_open() then
    clear_resize_au()
  end
end

--- Open a floating single-line input prompt anchored to the float (or centered in editor).
---@param opts table `{ title?: string, prompt?: string, default?: string }`
---@param on_confirm fun(value: string|nil)
function M.input(opts, on_confirm)
  opts = opts or {}
  setup_highlights()
  close_modal()

  local return_win = vim.api.nvim_get_current_win()
  local title = (opts.title or opts.prompt or 'Input'):gsub(':%s*$', '')
  local footer = '<CR> Confirm  <Esc> Cancel'
  local win_cfg = modal_win_config(72, 1, title, footer)

  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].buftype = 'nofile'
  vim.bo[buf].bufhidden = 'wipe'
  vim.bo[buf].swapfile = false
  vim.bo[buf].buflisted = false
  vim.bo[buf].filetype = 'nvim-cheatsheet-prompt'
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, { opts.default or '' })

  local win = vim.api.nvim_open_win(buf, true, win_cfg)
  state.modal_win = win
  state.modal_relayout = function()
    if vim.api.nvim_win_is_valid(win) then
      pcall(vim.api.nvim_win_set_config, win, modal_win_config(72, 1, title, footer))
    end
  end
  ensure_resize_au()

  vim.wo[win].wrap = false
  vim.wo[win].number = false
  vim.wo[win].relativenumber = false
  vim.wo[win].signcolumn = 'no'
  vim.wo[win].winhighlight = win_hl

  local finished = false
  local function finish(val)
    if finished then
      return
    end
    finished = true
    state.modal_relayout = nil
    if state.modal_win == win then
      state.modal_win = nil
    end
    pcall(vim.cmd, 'stopinsert')
    if vim.api.nvim_win_is_valid(win) then
      pcall(vim.api.nvim_win_close, win, true)
    end
    restore_after_modal(return_win)
    if on_confirm then
      vim.schedule(function()
        on_confirm(val)
      end)
    end
  end

  local function confirm()
    if not vim.api.nvim_buf_is_valid(buf) then
      finish(nil)
      return
    end
    local line = vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1] or ''
    finish(line)
  end

  local map_opts = { buffer = buf, nowait = true, silent = true }
  vim.keymap.set({ 'i', 'n' }, '<CR>', confirm, map_opts)
  vim.keymap.set({ 'i', 'n' }, '<Esc>', function()
    finish(nil)
  end, map_opts)
  vim.keymap.set({ 'i', 'n' }, '<C-c>', function()
    finish(nil)
  end, map_opts)
  vim.keymap.set('n', 'q', function()
    finish(nil)
  end, map_opts)

  vim.api.nvim_create_autocmd({ 'WinClosed', 'BufLeave' }, {
    buffer = buf,
    once = true,
    callback = function()
      finish(nil)
    end,
  })

  vim.cmd 'startinsert!'
end

--- Open a floating selection menu anchored to the float (or centered in editor).
---@param items any[]
---@param opts table `{ title?: string, prompt?: string, footer?: string, format_item?: fun(item: any): (string, string?, string?), extra_keys?: table<string, fun()> }`
---@param on_choice fun(item: any|nil, idx: integer|nil)
function M.select(items, opts, on_choice)
  opts = opts or {}
  if not items or #items == 0 then
    if on_choice then
      on_choice(nil, nil)
    end
    return
  end

  setup_highlights()
  close_modal()

  local return_win = vim.api.nvim_get_current_win()
  local fmt = opts.format_item or tostring
  local title = (opts.title or opts.prompt or 'Select'):gsub(':%s*$', '')
  local footer = opts.footer or '<CR> Select  1-9 Quick  q/<Esc> Cancel'

  local formatted = {}
  local desired_w = math.max(#title + 4, #footer + 4, 42)
  for idx, item in ipairs(items) do
    local label, tag, tag_hl = fmt(item)
    label = tostring(label or '')
    tag = tag and tostring(tag) or nil
    local display = tag and (label .. tag) or label
    formatted[idx] = { display = display, tag = tag, tag_hl = tag_hl }
    local prefix = idx <= 9 and ('  %d. '):format(idx) or '     '
    desired_w = math.max(desired_w, vim.fn.strdisplaywidth(prefix .. display .. '  '))
  end

  local line_to_idx = {}
  local function build_select_layout()
    local probe_cfg = modal_win_config(desired_w, #items, title, footer)
    local lines = {}
    local map_idx = {}
    local hls = {}
    local max_line_w = math.max(14, probe_cfg.width - 2)
    for idx, entry in ipairs(formatted) do
      local prefix = idx <= 9 and ('  %d. '):format(idx) or '     '
      local wrapped = wrap_text(prefix, entry.display, max_line_w, '     ')
      local start_ln = #lines + 1
      for w_idx, wline in ipairs(wrapped) do
        lines[#lines + 1] = wline
        map_idx[#lines] = idx
        if w_idx == 1 and idx <= 9 then
          hls[#hls + 1] = {
            line = #lines - 1,
            col_start = 2,
            col_end = 4,
            group = 'NvimCheatsheetKey',
          }
        end
      end
      if entry.tag and entry.tag_hl and entry.tag ~= '' then
        local needle = vim.trim(entry.tag)
        for ln = #lines, start_ln, -1 do
          local s, e = lines[ln]:find(needle, 1, true)
          if s then
            hls[#hls + 1] = {
              line = ln - 1,
              col_start = s - 1,
              col_end = e,
              group = entry.tag_hl,
            }
            break
          end
        end
      end
    end
    local final_cfg = modal_win_config(desired_w, math.max(1, #lines), title, footer)
    return lines, map_idx, hls, final_cfg
  end

  local function apply_select_hls(buf, hls)
    vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
    for _, hl in ipairs(hls) do
      pcall(vim.api.nvim_buf_set_extmark, buf, ns, hl.line, hl.col_start, {
        end_col = hl.col_end,
        hl_group = hl.group,
      })
    end
  end

  local lines, initial_map, initial_hls, win_cfg = build_select_layout()
  line_to_idx = initial_map

  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].buftype = 'nofile'
  vim.bo[buf].bufhidden = 'wipe'
  vim.bo[buf].swapfile = false
  vim.bo[buf].buflisted = false
  vim.bo[buf].filetype = 'nvim-cheatsheet-select'
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false
  apply_select_hls(buf, initial_hls)

  local win = vim.api.nvim_open_win(buf, true, win_cfg)
  state.modal_win = win
  state.modal_relayout = function()
    if not (vim.api.nvim_win_is_valid(win) and vim.api.nvim_buf_is_valid(buf)) then
      return
    end
    local new_lines, new_map, new_hls, new_cfg = build_select_layout()
    line_to_idx = new_map
    vim.bo[buf].modifiable = true
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, new_lines)
    vim.bo[buf].modifiable = false
    apply_select_hls(buf, new_hls)
    pcall(vim.api.nvim_win_set_config, win, new_cfg)
  end
  ensure_resize_au()

  vim.wo[win].cursorline = true
  vim.wo[win].wrap = false
  vim.wo[win].number = false
  vim.wo[win].relativenumber = false
  vim.wo[win].signcolumn = 'no'
  vim.wo[win].winhighlight = win_hl

  local finished = false
  local function close_only()
    if finished then
      return false
    end
    finished = true
    state.modal_relayout = nil
    if state.modal_win == win then
      state.modal_win = nil
    end
    if vim.api.nvim_win_is_valid(win) then
      pcall(vim.api.nvim_win_close, win, true)
    end
    restore_after_modal(return_win)
    return true
  end

  local function finish(item, idx)
    if not close_only() then
      return
    end
    if on_choice then
      vim.schedule(function()
        on_choice(item, idx)
      end)
    end
  end

  local map_opts = { buffer = buf, nowait = true, silent = true }
  local function choose_cursor()
    if not vim.api.nvim_win_is_valid(win) then
      finish(nil, nil)
      return
    end
    local row = vim.api.nvim_win_get_cursor(win)[1]
    local idx = line_to_idx[row]
    if idx then
      finish(items[idx], idx)
    end
  end

  vim.keymap.set('n', '<CR>', choose_cursor, map_opts)
  vim.keymap.set('n', '<Space>', choose_cursor, map_opts)
  vim.keymap.set('n', 'q', function()
    finish(nil, nil)
  end, map_opts)
  vim.keymap.set('n', '<Esc>', function()
    finish(nil, nil)
  end, map_opts)
  vim.keymap.set('n', '<C-c>', function()
    finish(nil, nil)
  end, map_opts)

  for i = 1, math.min(9, #items) do
    vim.keymap.set('n', tostring(i), function()
      finish(items[i], i)
    end, map_opts)
  end

  if type(opts.extra_keys) == 'table' then
    for lhs, action in pairs(opts.extra_keys) do
      vim.keymap.set('n', lhs, function()
        if close_only() and type(action) == 'function' then
          action()
        end
      end, map_opts)
    end
  end

  vim.api.nvim_create_autocmd({ 'WinClosed', 'BufLeave' }, {
    buffer = buf,
    once = true,
    callback = function()
      finish(nil, nil)
    end,
  })
end

---@param id? string
function M.open(id)
  if not id or id == '' then
    if state.current_id then
      id = state.current_id
    else
      M.pick()
      return
    end
  end

  local sheet, idx, all_sheets = sheets_mod.find(id)
  if not sheet then
    vim.notify('nvim-cheatsheet: sheet not found: ' .. tostring(id), vim.log.levels.WARN)
    return
  end

  local cur_win = vim.api.nvim_get_current_win()
  if not is_win_open() or cur_win ~= state.win then
    state.prev_win = cur_win
  end

  if is_win_open() then
    if state.current_id == sheet.id and cur_win == state.win then
      M.close()
      return
    end
    render(sheet, idx, #all_sheets, { focus = true })
    return
  end

  render(sheet, idx, #all_sheets, { pinned = false })
end

---@param step integer
function M.cycle(step)
  local all_sheets = sheets_mod.list()
  if #all_sheets == 0 then
    return
  end

  local current_idx = 1
  for idx, sheet in ipairs(all_sheets) do
    if sheet.id == state.current_id then
      current_idx = idx
      break
    end
  end

  local next_idx = ((current_idx - 1 + step) % #all_sheets) + 1
  render(all_sheets[next_idx], next_idx, #all_sheets, { focus = true })
end

function M.toggle_pin()
  if not is_win_open() or not state.current_id then
    return
  end

  local sheet, idx, all_sheets = sheets_mod.find(state.current_id)
  if not sheet then
    return
  end

  local target_pinned = not state.pinned
  local old_win = state.win
  state.win = nil
  state.pinned = false
  if old_win and vim.api.nvim_win_is_valid(old_win) then
    vim.api.nvim_win_close(old_win, true)
  end

  render(sheet, idx, #all_sheets, {
    pinned = target_pinned,
    return_focus = target_pinned and config.options.ui.pin.return_focus,
  })
end

local function open_file_for_edit(path)
  M.close()
  vim.cmd.edit(vim.fn.fnameescape(path))
end

---@param id? string
function M.edit_current(id)
  local target_id = id or state.current_id
  if not target_id then
    vim.notify('nvim-cheatsheet: no active cheatsheet to edit', vim.log.levels.INFO)
    return
  end

  local sheet = sheets_mod.find(target_id)
  if not sheet then
    vim.notify('nvim-cheatsheet: sheet not found: ' .. tostring(target_id), vim.log.levels.WARN)
    return
  end

  if sheet.source ~= 'builtin' then
    open_file_for_edit(sheet.path)
    return
  end

  local dest = sheets_mod.user_dir() .. '/' .. sheet.file
  M.select({
    'Create local override copy (' .. vim.fn.fnamemodify(dest, ':~') .. ')',
    'Cancel',
  }, {
    title = string.format("'%s' is a built-in cheatsheet", sheet.title),
  }, function(choice, idx)
    if not choice or idx ~= 1 then
      return
    end
    local copied_path, err = sheets_mod.copy_to_user_dir(sheet)
    if not copied_path then
      vim.notify('nvim-cheatsheet: ' .. tostring(err), vim.log.levels.ERROR)
      return
    end
    vim.notify('nvim-cheatsheet: created override at ' .. vim.fn.fnamemodify(copied_path, ':~'), vim.log.levels.INFO)
    open_file_for_edit(copied_path)
  end)
end

---@param id? string
function M.new_sheet(id)
  local function create_or_open(raw_id)
    local norm_id, norm_err = sheets_mod.normalize_id(raw_id)
    if not norm_id then
      vim.notify('nvim-cheatsheet: ' .. tostring(norm_err), vim.log.levels.WARN)
      return
    end

    local existing = sheets_mod.find(norm_id)
    if existing then
      if existing.source == 'builtin' then
        M.edit_current(norm_id)
        return
      end
      vim.notify(
        'nvim-cheatsheet: sheet already exists, opening ' .. vim.fn.fnamemodify(existing.path, ':~'),
        vim.log.levels.INFO
      )
      open_file_for_edit(existing.path)
      return
    end

    local path, err = sheets_mod.create_user_sheet(norm_id)
    if err == 'exists' and path then
      vim.notify(
        'nvim-cheatsheet: sheet already exists, opening ' .. vim.fn.fnamemodify(path, ':~'),
        vim.log.levels.INFO
      )
      open_file_for_edit(path)
      return
    end
    if not path then
      vim.notify('nvim-cheatsheet: ' .. tostring(err), vim.log.levels.ERROR)
      return
    end

    vim.notify('nvim-cheatsheet: created ' .. vim.fn.fnamemodify(path, ':~'), vim.log.levels.INFO)
    open_file_for_edit(path)
  end

  if type(id) == 'string' and vim.trim(id) ~= '' then
    create_or_open(id)
    return
  end

  M.input({
    title = 'New cheatsheet ID (e.g. my-keymaps)',
  }, function(val)
    if val and vim.trim(val) ~= '' then
      create_or_open(val)
    end
  end)
end

function M.pick()
  local all_sheets = sheets_mod.list()
  if #all_sheets == 0 then
    vim.notify('nvim-cheatsheet: no cheatsheets found', vim.log.levels.WARN)
    return
  end

  local new_key = config.options.ui.keys.new
  local extra_keys = nil
  local footer = '<CR> Select  1-9 Quick  q/<Esc> Cancel'
  if type(new_key) == 'string' and new_key ~= '' then
    extra_keys = {
      [new_key] = function()
        M.new_sheet()
      end,
    }
    footer = string.format('<CR> Select  1-9 Quick  %s New  q/<Esc> Cancel', new_key)
  end

  M.select(all_sheets, {
    title = 'Cheatsheets',
    footer = footer,
    extra_keys = extra_keys,
    format_item = function(item)
      if item.source == 'override' then
        return item.title, ' [override]', 'NvimCheatsheetOverride'
      elseif item.source == 'user' then
        return item.title, ' [custom]', 'NvimCheatsheetCustom'
      end
      return item.title
    end,
  }, function(choice)
    if choice then
      M.open(choice.id)
    end
  end)
end

function M.is_open()
  return is_win_open()
end

function M.is_pinned()
  return is_win_open() and state.pinned
end

return M
