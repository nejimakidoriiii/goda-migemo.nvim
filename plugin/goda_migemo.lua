if vim.fn.has("nvim-0.12") == 0 or vim.g.loaded_goda_migemo then
  return
end
vim.g.loaded_goda_migemo = true

for _, option in ipairs({ "goda_migemo_incsearch", "goda_migemo_hlsearch", "goda_migemo_wrapscan" }) do
  if vim.g[option] == nil then
    vim.g[option] = false
  end
end

local incsearch = require("goda_migemo.incsearch")

vim.api.nvim_create_user_command("GodaMigemoJump", function(args)
  require("goda_migemo").jump({ input = args.args })
end, { nargs = "*" })
vim.api.nvim_create_user_command("GodaMigemoJumpReg", function(args)
  require("goda_migemo").jump({ input = { reg = args.args } })
end, { nargs = 1 })
vim.api.nvim_create_user_command("GodaMigemoJumpExpand", function(args)
  require("goda_migemo").jump({ input = { expand = args.args } })
end, { nargs = 1 })
vim.api.nvim_create_user_command("GodaMigemoJumpRepeat", function()
  require("goda_migemo").jump({ do_repeat = true })
end, {})

local pending_pre
local pending_leave
local converted
local operator_mode
local last_search
local repeat_namespace
local repeat_pending
local close_repeat_window

vim.api.nvim_create_autocmd("ModeChanged", {
  callback = function()
    local old_mode, new_mode = vim.v.event.old_mode, vim.v.event.new_mode
    operator_mode = new_mode == "c" and old_mode:match("^no(.*)$") or nil
  end,
})

local execute = "<Plug>(goda-migemo-execute)"
local change_motion = "<Plug>(goda-migemo-change-motion)"

local function display_search(prompt, result, force_window)
  local display = result == "" and prompt or prompt .. " — " .. result
  if not force_window and vim.fn.strdisplaywidth(display) <= vim.v.echospace then
    vim.api.nvim_echo({ { display } }, false, {})
    return
  end
  local width = vim.o.columns
  local available = math.max(1, vim.o.lines - vim.o.cmdheight - 1)
  local function wrap(text)
    local lines = {}
    local start = 0
    local length = vim.fn.strchars(text)
    while start < length do
      local count = math.min(width, length - start)
      local line = vim.fn.strcharpart(text, start, count)
      while vim.fn.strdisplaywidth(line) > width do
        count = count - 1
        line = vim.fn.strcharpart(text, start, count)
      end
      lines[#lines + 1] = line
      start = start + count
    end
    return lines
  end
  local lines = wrap(display)
  local paged = #lines > available
  local page, offset = 0, 1
  local header = prompt:sub(1, 1) .. (result == "" and "" or " — " .. result)
  local page_height = math.max(1, available - 1)
  if paged then
    lines = wrap(prompt:sub(2))
  end
  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  local function draw()
    local visible = lines
    if paged then
      page = page + 1
      visible = { header .. " [" .. page .. "]" }
      for i = offset, math.min(#lines, offset + page_height - 1) do
        visible[#visible + 1] = lines[i]
      end
      offset = offset + page_height
    end
    vim.bo[buf].modifiable = true
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, visible)
    vim.bo[buf].modifiable = false
  end
  draw()
  local height = paged and math.max(2, available) or #lines
  local win = vim.api.nvim_open_win(buf, false, {
    relative = "editor", anchor = "SW", row = vim.o.lines - math.max(1, vim.o.cmdheight), col = 0,
    width = width, height = height, style = "minimal", focusable = false,
  })
  local group = vim.api.nvim_create_augroup("GodaMigemoSearchDisplay" .. win, {})
  local timer
  local closed = false
  local function release()
    if closed then
      return
    end
    closed = true
    if timer then
      if not timer:is_closing() then
        timer:stop()
        timer:close()
      end
      timer = nil
    end
    vim.api.nvim_del_augroup_by_id(group)
  end
  vim.api.nvim_create_autocmd("WinClosed", {
    group = group, pattern = tostring(win), once = true,
    callback = release,
  })
  local insert_position = vim.fn.mode() == "i" and vim.api.nvim_win_get_cursor(0) or nil
  local origin = vim.api.nvim_get_current_buf()
  local changedtick = vim.api.nvim_buf_get_changedtick(origin)
  local function close()
    release()
    vim.schedule(function()
      if vim.api.nvim_win_is_valid(win) then
        vim.api.nvim_win_close(win, true)
      end
    end)
  end
  vim.api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI", "InsertEnter", "InsertLeave", "InsertCharPre",
    "TextChangedI", "CmdlineEnter" }, {
    group = group, buffer = origin,
    callback = function(event)
      if (event.event == "CursorMovedI" or event.event == "CursorMoved")
        and changedtick == vim.api.nvim_buf_get_changedtick(origin)
        and vim.deep_equal(insert_position, vim.api.nvim_win_get_cursor(0)) then
        return
      end
      if event.event ~= "TextChangedI" or changedtick ~= vim.api.nvim_buf_get_changedtick(origin) then
        close()
      end
    end,
  })
  if insert_position then
    vim.api.nvim_create_autocmd("ModeChanged", {
      group = group, pattern = "i*:n*", callback = close,
    })
  end
  local function advance()
    timer = nil
    if closed or not vim.api.nvim_win_is_valid(win) then
      return
    end
    draw()
    if offset <= #lines then
      timer = vim.defer_fn(advance, 700)
    end
  end
  if paged and offset <= #lines then
    timer = vim.defer_fn(advance, 700)
  end
  return close
end

local function cancel_repeat_display()
  if repeat_pending then
    repeat_pending = nil
    vim.ui_detach(repeat_namespace)
  end
end

local function prepare_repeat_display(key)
  if close_repeat_window then
    vim.schedule(close_repeat_window)
    close_repeat_window = nil
  end
  local search = last_search
  if vim.fn.getreg("/") ~= search.expression then
    cancel_repeat_display()
    return
  end
  local forward = (vim.v.searchforward == 1) == (key == "n")
  local prompt = (forward and "/" or "?") .. search.original
  if repeat_pending then
    repeat_pending.prompt = prompt
    repeat_pending.notice = ""
    return
  end
  local pending = { prompt = prompt, notice = "" }
  repeat_pending = pending
  repeat_namespace = repeat_namespace or vim.api.nvim_create_namespace("goda-migemo-repeat")
  vim.ui_attach(repeat_namespace, { ext_messages = true, set_cmdheight = false }, function(event, kind, chunks)
    if event ~= "msg_show" then
      return
    end
    if kind == "search_cmd" then
      return true
    end
    if #chunks == 0 then
      return
    end
    if kind == "search_count" then
      local count = chunks[#chunks][2]:match("(W?%s*%[[>%d?]+/[>%d?]+%])%s*$")
      if count then
        pending.notice = count:gsub("^%s+", "")
      end
      return true
    end
    local text = chunks[1][2]
    if kind == "emsg" and (text:match("^E38[45]:") or text:match("^E486:")) then
      pending.notice = text:match("^(.-) for:") or text:match("^(E486: [^:]+):") or "Pattern not found"
      return true
    end
    if (kind == "" or kind == "wmsg") and text:match("^search hit ") then
      pending.notice = text
      return true
    end
  end)
  vim.schedule(function()
    if repeat_pending ~= pending then
      return
    end
    if last_search ~= search or vim.fn.getreg("/") ~= search.expression then
      cancel_repeat_display()
      return
    end
    vim.cmd.redraw()
    if repeat_pending ~= pending then
      return
    end
    cancel_repeat_display()
    local prompt, notice = pending.prompt, pending.notice
    local mode = vim.fn.mode()
    if mode == "v" or mode == "V" or mode == "\22" or mode == "i" then
      close_repeat_window = display_search(prompt, notice, true)
      return
    end
    local suffix = notice == "" and "" or " " .. notice
    local space = vim.v.echospace
    local width = space - vim.fn.strdisplaywidth(suffix)
    if width < 2 or (vim.fn.strdisplaywidth(prompt) <= space and vim.fn.strdisplaywidth(prompt) > width) then
      close_repeat_window = display_search(prompt, notice)
      return
    end
    local length = math.min(width, vim.fn.strchars(prompt))
    local visible = vim.fn.strcharpart(prompt, 0, length)
    while vim.fn.strdisplaywidth(visible) > width do
      length = length - 1
      visible = vim.fn.strcharpart(prompt, 0, length)
    end
    vim.api.nvim_echo({ { visible .. suffix } }, false, {})
  end)
end

local function register_repeat_mappings()
  for _, mode in ipairs({ "n", "x", "o" }) do
    local mapped = {}
    for _, mapping in ipairs(vim.api.nvim_get_keymap(mode)) do
      mapped[mapping.lhsraw] = true
    end
    for _, key in ipairs({ "n", "N" }) do
      if not mapped[key] then
        vim.keymap.set(mode, key, function()
          prepare_repeat_display(key)
          return key
        end, { expr = true })
      end
    end
  end
end

local function execute_search(search)
  cancel_repeat_display()
  vim.fn.histadd("search", search.expression)
  vim.fn.setreg("/", search.expression)
  last_search = { original = search.original, expression = search.expression }
  register_repeat_mappings()
  if search.preview then
    vim.cmd("let v:searchforward = " .. (search.direction == "/" and 1 or 0))
    vim.cmd("let v:hlsearch = 1")
    local hit = search.preview.selected
    if hit then
      local position = { hit.row, hit.col }
      if search.operator then
        vim.keymap.set("o", change_motion, function()
          vim.keymap.del("o", change_motion)
          vim.api.nvim_win_set_cursor(0, position)
        end)
        vim.api.nvim_feedkeys(search.operator .. vim.keycode(change_motion), "im", false)
      else
        vim.api.nvim_win_set_cursor(0, position)
      end
    end
    display_search(search.direction .. search.original, hit and "" or "Pattern not found")
    return
  end
  local previous_error = vim.v.errmsg
  vim.v.errmsg = ""
  local eventignore = vim.o.eventignore
  local view = search.change and vim.fn.winsaveview()
  vim.opt.eventignore:append({ "CmdlineEnter", "CmdlineLeavePre", "CmdlineLeave", "CmdlineChanged" })
  local ok, err = pcall(vim.api.nvim_cmd, {
    cmd = "normal",
    bang = true,
    args = { search.prefix .. search.direction .. "\r" },
    mods = { silent = true, emsg_silent = true },
  }, {})
  vim.o.eventignore = eventignore
  local failure = ok and vim.v.errmsg or err
  vim.v.errmsg = previous_error
  local result = ""
  if failure ~= "" then
    local code = failure:match("E(%d+):")
    if code == "384" or code == "385" or code == "486" then
      result = "Pattern not found"
    else
      result = "Search failed" .. (code and " (E" .. code .. ")" or "")
    end
  end
  local entering_change = view ~= nil and failure == ""
  if entering_change then
    local target = vim.api.nvim_win_get_cursor(0)
    vim.fn.winrestview(view)
    vim.keymap.set("o", change_motion, function()
      vim.keymap.del("o", change_motion)
      vim.api.nvim_win_set_cursor(0, target)
    end)
    vim.api.nvim_create_autocmd("InsertEnter", {
      once = true,
      callback = function()
        vim.schedule(function()
          display_search(search.direction .. search.original, result)
        end)
      end,
    })
    vim.api.nvim_feedkeys(search.change .. vim.keycode(change_motion), "im", false)
  else
    display_search(search.direction .. search.original, result)
  end
end

local function convert_search()
  local direction = vim.fn.getcmdtype()
  local original = vim.fn.getcmdline()
  local preview = incsearch.preview()
  if pending_pre then
    if pending_pre.original == original and pending_pre.preview == preview then
      return true
    end
    vim.api.nvim_del_autocmd(pending_pre.id)
    pending_pre = nil
  end
  local expression = preview and preview.expression or require("goda_migemo").convert()
  if not expression then
    return false
  end
  local count = vim.v.count
  local prefix = count > 0 and tostring(count) or ""
  local change, operator
  if operator_mode then
    if preview then
      operator = '"' .. vim.v.register .. vim.v.operator .. operator_mode
    elseif vim.v.operator == "c" then
      change = '"' .. vim.v.register .. "c" .. operator_mode
    else
      prefix = '"' .. vim.v.register .. prefix .. vim.v.operator .. operator_mode
    end
  end
  local id = vim.api.nvim_create_autocmd("CmdlineLeavePre", {
    once = true,
    callback = function()
      pending_pre = nil
      pending_leave = vim.api.nvim_create_autocmd("CmdlineLeave", {
        once = true,
        callback = function()
          pending_leave = nil
          local abort = vim.v.event.abort
          if (abort and abort ~= 0) or direction ~= vim.fn.getcmdtype() or original ~= vim.fn.getcmdline() then
            return
          end
          vim.fn.setcmdline("")
          vim.cmd("let v:event.abort = v:true")
          vim.keymap.set({ "n", "x" }, execute, function()
            vim.keymap.del({ "n", "x" }, execute)
            execute_search({ direction = direction, original = original, expression = expression,
              prefix = prefix, change = change, preview = preview, operator = operator })
          end)
          vim.api.nvim_feedkeys(vim.keycode(execute), "im", false)
        end,
      })
    end,
  })
  pending_pre = { id = id, original = original, preview = preview }
  return true
end

vim.api.nvim_create_autocmd("CmdlineEnter", {
  callback = function()
    incsearch.start(vim.fn.getcmdtype(), vim.v.event.cmdlevel)
    cancel_repeat_display()
    if pending_pre then
      vim.api.nvim_del_autocmd(pending_pre.id)
      pending_pre = nil
    end
    if pending_leave then
      vim.api.nvim_del_autocmd(pending_leave)
      pending_leave = nil
    end
    converted = nil
  end,
})

vim.api.nvim_create_autocmd("CmdlineChanged", {
  pattern = { "/", "?" },
  callback = incsearch.update,
})

vim.api.nvim_create_autocmd("CmdlineLeave", {
  callback = function()
    local event = vim.v.event
    incsearch.finish(event.cmdlevel, event.abort == true or event.abort == 1)
  end,
})

vim.api.nvim_create_autocmd("WinClosed", {
  callback = function(event)
    incsearch.close(tonumber(event.match))
  end,
})

for key, step in pairs({ ["<C-g>"] = 1, ["<C-t>"] = -1 }) do
  local code = vim.keycode(key)
  local mapped = false
  for _, mapping in ipairs(vim.api.nvim_get_keymap("c")) do
    if mapping.lhsraw == code or mapping.lhsrawalt == code then
      mapped = true
      break
    end
  end
  if not mapped then
    local motion = step == 1 and "<Plug>(goda-migemo-next-match)" or "<Plug>(goda-migemo-previous-match)"
    vim.keymap.set("c", motion, function() incsearch.move(step) end)
    vim.keymap.set("c", key, function()
      return incsearch.preview() and motion or code
    end, { expr = true })
  end
end

local plug = "<Plug>(goda-migemo-convert)"
vim.keymap.set("c", plug, convert_search)

local enter = vim.keycode("<CR>")
for _, mapping in ipairs(vim.api.nvim_get_keymap("c")) do
  if mapping.lhsraw == enter or mapping.lhsrawalt == enter then
    return
  end
end
local confirm = "<Plug>(goda-migemo-confirm)"
local accept = "<Plug>(goda-migemo-accept)"
vim.keymap.set("c", confirm, function()
  converted = convert_search()
end)
vim.keymap.set("c", accept, "<CR>")
vim.keymap.set("c", "<CR>", function()
  if converted ~= nil then
    local success = converted
    converted = nil
    return success and accept or enter
  end
  local kind = vim.fn.getcmdtype()
  if kind ~= "/" and kind ~= "?" then
    return enter
  end
  return confirm .. "<CR>"
end, { expr = true, remap = true })
