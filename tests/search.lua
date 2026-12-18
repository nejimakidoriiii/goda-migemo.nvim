local root = vim.fn.getcwd()
local profile = vim.env.MIGEMO_TEST_PROFILE
local tests = {}

local function eq(expected, actual, label)
  assert(vim.deep_equal(expected, actual),
    ("%s: expected %s, got %s"):format(label, vim.inspect(expected), vim.inspect(actual)))
end

local function with_editor(run, diagnostics, redraw, keep_search_defaults)
  local home = vim.fn.tempname()
  vim.fn.mkdir(home)
  local argv = { vim.v.progpath, "--embed", "--headless", "-u", "NONE", "-i", "NONE" }
  if diagnostics == "startup" then
    table.insert(argv, "-V2")
  end
  local options = {
    env = {
      HOME = home,
      XDG_CONFIG_HOME = home .. "/config",
      XDG_DATA_HOME = home .. "/data",
      XDG_STATE_HOME = home .. "/state",
      XDG_CACHE_HOME = home .. "/cache",
    },
  }
  local request
  local replies, id = {}, 0
  if redraw then
    local unpack_message = vim.mpack.Unpacker()
    options.on_stdout = function(_, data)
      local chunk = table.concat(vim.tbl_map(function(line)
        return line:gsub("\n", "\0")
      end, data), "\n")
      local offset = 1
      while offset <= #chunk do
        local message
        message, offset = unpack_message(chunk, offset)
        if message and message[1] == 1 then
          replies[message[2]] = message
        elseif message and message[1] == 2 and message[2] == "redraw" then
          redraw(message[3])
        end
      end
    end
    request = function(channel, method, ...)
      id = id + 1
      local current = id
      vim.fn.chansend(channel, vim.mpack.encode({ 0, current, method, { ... } }))
      assert(vim.wait(3000, function() return replies[current] ~= nil end), "no RPC response: " .. method)
      local message = replies[current]
      replies[current] = nil
      assert(message[3] == vim.NIL, vim.inspect(message[3]))
      return message[4]
    end
  else
    options.rpc = true
    request = vim.rpcrequest
  end
  local channel = vim.fn.jobstart(argv, options)
  assert(channel > 0, "could not start embedded Neovim")
  local function exec(code, ...)
    return request(channel, "nvim_exec_lua", code, { ... })
  end
  local ok, err = xpcall(function()
    exec([[
      _G.test_notices = {}
      vim.notify = function(message)
        table.insert(test_notices, tostring(message))
      end
      vim.api.nvim_create_autocmd("CmdlineLeave", {
        pattern = { "/", "?" },
        callback = function()
          if not vim.v.event.abort then
            _G.test_confirmed = vim.fn.getcmdline()
            if test_requests then
              table.insert(test_requests, { "confirm", test_confirmed })
            end
          end
        end,
      })
      if not ... then
        vim.o.wrapscan = false
        vim.o.incsearch = false
      end
    ]], keep_search_defaults == true)
    run(exec, channel, request)
  end, debug.traceback)
  vim.fn.jobstop(channel)
  vim.fn.jobwait({ channel }, 2000)
  vim.fn.delete(home, "rf")
  if not ok then
    error(err, 0)
  end
end

local function buffer(exec, lines, row)
  exec([[
    local lines, row = ...
    vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
    vim.api.nvim_win_set_cursor(0, { row, 0 })
  ]], lines, row)
end

local function keys(exec, input)
  return exec([[
    vim.v.errmsg = ""
    _G.test_confirmed = nil
    local keys = vim.api.nvim_replace_termcodes(..., true, false, true)
    vim.api.nvim_feedkeys(keys, "mx", false)
    return {
      cursor = vim.api.nvim_win_get_cursor(0),
      history = vim.fn.histget("search", -1),
      pattern = vim.fn.getreg("/"),
      confirmed = test_confirmed,
      forward = vim.v.searchforward,
      error = vim.v.errmsg,
      notices = vim.deepcopy(test_notices),
    }
  ]], input)
end

local function enable(exec, scenario, diagnostics)
  exec([[
    local root, profile, scenario, diagnostics = ...
    vim.opt.runtimepath:prepend(root)
    assert(loadfile(profile))(scenario)
    local verbose = vim.o.verbose
    if diagnostics then
      assert(vim.o.verbosefile == "")
      assert(verbose == (diagnostics == "startup" and 2 or 0))
      if diagnostics == "load" then
        vim.o.verbose = 16
      end
    end
    vim.cmd.runtime("plugin/goda_migemo.lua")
    if diagnostics then
      assert(vim.o.verbose == (diagnostics == "load" and 16 or verbose) and vim.o.verbosefile == "")
      vim.o.verbose = verbose
    end
  ]], root, assert(profile, "run bash tests/run.sh /absolute/path/to/goda.vim"), scenario or "ready", diagnostics)
end

local function result(exec, input, lines, row)
  buffer(exec, lines, row or 1)
  return keys(exec, input)
end

local function typed_confirm(exec, channel, input)
  vim.rpcrequest(channel, "nvim_input", input)
  assert(vim.wait(3000, function()
    return exec([[return vim.fn.getcmdline()]]) ~= ""
  end), "command line did not open")
  vim.rpcrequest(channel, "nvim_input", "<CR>")
  assert(vim.wait(3000, function()
    return exec([[return vim.fn.getcmdtype() == ""]])
  end), "command line did not close")
  return exec([[return { vim.api.nvim_win_get_cursor(0), vim.v.errmsg, vim.g.abbrev_ran or 0 }]])
end

local function command_line_display(exec)
  return exec([[
    local cells = {}
    for column = 1, vim.o.columns do
      cells[column] = vim.fn.screenstring(vim.o.lines, column)
    end
    return (table.concat(cells):gsub(" +$", ""):gsub(" +%[%d+/%d+%]$", ""))
  ]])
end

local function observe_search_leave(exec)
  exec([[
    _G.test_search_leaves = 0
    vim.api.nvim_create_autocmd("CmdlineLeave", {
      pattern = { "/", "?" },
      callback = function()
        vim.schedule(function()
          vim.schedule(function()
            test_search_leaves = test_search_leaves + 1
          end)
        end)
      end,
    })
  ]])
  return function(action)
    local previous = exec([[return test_search_leaves]])
    local observed = action()
    assert(vim.wait(3000, function()
      return exec([[return test_search_leaves > ... and vim.fn.getcmdtype() == ""]], previous)
    end), "search did not finish its scheduled callbacks")
    return command_line_display(exec), observed
  end
end

local function confirm_display(exec, channel, input)
  local direction, original, edited, row = unpack(input)
  vim.rpcrequest(channel, "nvim_input", direction .. edited .. "<Home><Del>")
  assert(vim.wait(3000, function()
    return exec([[return vim.fn.getcmdtype() .. vim.fn.getcmdline()]]) == direction .. original
  end), "edited search did not open")
  eq(direction .. original, command_line_display(exec), "display before Enter")
  vim.rpcrequest(channel, "nvim_input", "<CR>")
  assert(vim.wait(3000, function()
    return exec([[return vim.fn.getcmdtype() == "" and vim.fn.line(".") == ...]], row)
  end), "Migemo search did not reach the expected match")
  local display
  vim.wait(500, function()
    display = command_line_display(exec)
    return display == direction .. original
  end)
  local confirmed, history, pattern = unpack(exec([[
    return { test_confirmed, vim.fn.histget("search", -1), vim.fn.getreg("/") }
  ]]))
  eq(original, confirmed, "command line retains original input")
  assert(pattern ~= original and pattern ~= "", "expected a converted expression")
  eq(pattern, history, "search history after confirmation")
  return display
end

local function check_confirmed_display(use_plug)
  local expected, actual = {}, {}
  for _, first in ipairs({ "/", "?" }) do
    with_editor(function(exec, channel)
      if use_plug then
        exec([[vim.keymap.set("c", "<CR>", ... .. "<CR>")]], assert(vim.env.MIGEMO_TEST_PLUG))
      end
      enable(exec)
      buffer(exec, { "東京", "記?号", "開始", "記?号", "東京" }, 3)
      local second = first == "/" and "?" or "/"
      local first_display = confirm_display(exec, channel, { first, "kana", "Xkana", first == "/" and 4 or 2 })
      local second_display = confirm_display(exec, channel,
        { second, [[\ctoukyou]], [[X\ctoukyou]], second == "/" and 5 or 1 })
      vim.list_extend(expected, { first .. "kana", second .. [[\ctoukyou]] })
      vim.list_extend(actual, { first_display, second_display })
    end)
  end
  eq(expected, actual, "confirmed command-line displays without Converted")
end

function tests.default_enter_displays_current_original()
  check_confirmed_display(false)
end

function tests.public_plug_displays_current_original()
  check_confirmed_display(true)
end

local function shows_no_match(display)
  display = display:lower()
  return display:find("not found", 1, true) ~= nil or display:find("no match", 1, true) ~= nil
    or display:find("no occurrence", 1, true) ~= nil or display:find("without match", 1, true) ~= nil
end

local function screen_observer(width, height)
  local rows, frames = {}, {}
  return frames, function(events)
    for _, event in ipairs(events) do
      for i = 2, #event do
        local grid, a, b, c, d, e, f = unpack(event[i])
        if event[1] == "flush" then
          local lines = {}
          for row = 1, height do
            local cells = {}
            for col = 1, width do
              cells[col] = rows[row] and rows[row][col] or " "
            end
            lines[row] = table.concat(cells):gsub(" +$", "")
          end
          frames[#frames + 1] = table.concat(lines, "\n")
        elseif grid == 1 and event[1] == "grid_line" then
          local row, col = a + 1, b + 1
          rows[row] = rows[row] or {}
          for _, cell in ipairs(c) do
            for _ = 1, cell[3] or 1 do
              rows[row][col] = cell[1]
              col = col + 1
            end
          end
        elseif grid == 1 and event[1] == "grid_clear" then
          rows = {}
        elseif grid == 1 and event[1] == "grid_scroll" then
          local previous = vim.deepcopy(rows)
          for row = a + 1, b do
            rows[row] = rows[row] or {}
            for col = c + 1, d do
              local source = row + e
              rows[row][col] = source > a and source <= b and previous[source]
                and previous[source][col + f] or nil
            end
          end
        end
      end
    end
  end
end

local function check_oversized_confirmation(direction, use_plug, matches, length, wrapscan, interrupt, change)
  local width, height = 80, 24
  local frames, redraw = screen_observer(width, height)
  with_editor(function(exec, channel, request)
    local marker = "MIGEMOEXPANSION"
    local response = [[\%(東京]] .. string.rep([[\|]] .. marker .. "0123456789", 90) .. [[\)]]
    local pattern = [[\m\c]] .. response
    assert(vim.fn.strdisplaywidth(pattern) > width * height, "fixture must exceed the screen")
    local regex = vim.regex(pattern)
    eq(0, regex:match_str("東京"), "oversized expression matches the Japanese candidate")
    eq({ -1, -1 }, { regex:match_str("候補なし") or -1, regex:match_str("開始") or -1 },
      "oversized expression has no match in the other buffer")
    request(channel, "nvim_ui_attach", width, height, { ext_linegrid = true })
    assert(vim.wait(3000, function() return #frames > 0 end), "screen did not draw")
    local space = exec([[return vim.v.echospace]])
    local count = length or 1
    if count <= 0 then
      count = space - 3 - count
    end
    local available = exec([[return vim.o.lines - vim.o.cmdheight - 1]])
    local word = string.rep("n", count)
    if count > width * available then
      word = word:sub(1, -2) .. "a"
    end
    local original = [[\c]] .. word
    local prompt = direction .. original
    local candidate = matches and "東京" or "候補なし"
    local expected_row = matches and (direction == "/" and 3 or 1) or 2
    local editing_window = exec([[return vim.api.nvim_get_current_win()]])
    exec([[
      local root, plug, response, expected, wrapscan, observe_timer = ...
      vim.opt.runtimepath:prepend(root)
      if plug then
        vim.keymap.set("c", "<F6>", plug)
        vim.keymap.set("c", "<CR>", "<CR>")
      end
      vim.fn["goda#register"] = function() end
      vim.fn["goda#request"] = function(_, method, word)
        assert(method == "query" and word == expected)
        return response
      end
      vim.o.more = true
      vim.o.wrapscan = wrapscan
      if observe_timer then
        local defer = vim.defer_fn
        vim.defer_fn = function(callback, delay)
          local handle = defer(callback, delay)
          if debug.getinfo(2, "S").source ~= "@" .. root .. "/plugin/goda_migemo.lua" then
            return handle
          end
          return {
            is_closing = function() return handle:is_closing() end,
            stop = function()
              test_update_pending_at_close = handle:is_active()
              handle:stop()
            end,
            close = function() handle:close() end,
          }
        end
      end
      vim.cmd.runtime("plugin/goda_migemo.lua")
    ]], root, use_plug and assert(vim.env.MIGEMO_TEST_PLUG) or false, response, word, wrapscan == true,
      interrupt and true or false)
    if change then
      buffer(exec, { "前東京後" }, 1)
      if direction == "?" then
        exec([[vim.cmd.normal({ "$", bang = true })]])
      end
    else
      buffer(exec, { candidate, "開始", candidate }, 2)
    end
    request(channel, "nvim_input", (change and "c" or "") .. prompt)
    assert(vim.wait(3000, function()
      if count == 1 then
        return #frames > 0 and frames[#frames]:find(prompt, 1, true)
      end
      return exec([[return vim.fn.getcmdtype() .. vim.fn.getcmdline()]]) == prompt
    end), "original search was not drawn")
    if length and length > 1 then
      assert(vim.fn.strdisplaywidth(prompt) > space, "long input must exceed the echo space")
    end
    local first = #frames + 1
    local checked = first - 1
    local function check_frames()
      for i = checked + 1, #frames do
        local frame = frames[i]
        assert(not frame:find("-- More --", 1, true), "page-forward prompt during confirmation")
        assert(not frame:lower():find("press enter", 1, true), "Enter prompt during confirmation: " .. frame)
        assert(not frame:find(marker, 1, true) and not frame:find([[\m\c\%(]], 1, true),
          "expanded expression was drawn in confirmation frame " .. (i - first + 1))
      end
      checked = #frames
    end
    if use_plug then
      request(channel, "nvim_input", "<F6>")
    end
    request(channel, "nvim_input", "<CR>")
    local result_width = vim.fn.strdisplaywidth(prompt)
    local taller_than_screen = result_width > width * available or (length == 1757 and not matches)
    if length == 1757 then
      eq(22, available, "available result rows at the height boundary")
      eq(width * available, result_width, "original fills the available rows")
    end
    local rendered, last_page, observed = "", 0, first - 1
    local function shows_result(display)
      local text = display:gsub("\n", "")
      return text:find(prompt, 1, true) and shows_no_match(text) ~= matches
    end
    local function shows_full_sequence()
      for i = observed + 1, #frames do
        local rows = vim.split(frames[i], "\n", { plain = true })
        local header = rows[height - available]
        local notification, number = (header or ""):sub(2):match("^(.-) %[(%d+)%]$")
        local page_number = tonumber(number)
        if page_number then
          eq(direction, header:sub(1, 1), "page direction")
          eq(not matches, shows_no_match(notification), "page search outcome")
          if length == 1757 then
            eq(23, math.ceil((result_width + vim.fn.strdisplaywidth(notification)) / width),
              "observed notification adds one result row")
          end
        end
        if page_number and page_number ~= last_page then
          eq(last_page + 1, page_number, "screen pages are shown in order")
          local page = table.concat(rows, "", height - available + 1, height - 1)
          rendered = rendered .. page
          last_page = page_number
        end
      end
      observed = #frames
      if interrupt then
        if last_page == 0 then
          return false
        end
        eq(1, last_page, "interruption must occur before a later page")
        assert(#rendered > 0 and #rendered < #original, "first page must contain a proper prefix")
        eq(original:sub(1, #rendered), rendered, "first page shows the original input prefix")
        return true
      end
      return rendered == original
    end
    assert(vim.wait(3000, function()
      local mode = request(channel, "nvim_get_mode").mode
      check_frames()
      assert(mode ~= "r" and mode ~= "rm", "Neovim is waiting for further input: " .. mode)
      local display = frames[#frames]
      if mode ~= (change and "i" or "n") or #frames < first then
        return false
      end
      if taller_than_screen then
        return shows_full_sequence()
      end
      return shows_result(display)
    end), "search did not finish with the original input and the expected result display")
    if not change then
      eq({ expected_row, 0 }, exec([[return vim.api.nvim_win_get_cursor(0)]]), "search result position")
    end
    eq(editing_window, exec([[return vim.api.nvim_get_current_win()]]), "result does not take focus")
    eq(pattern, exec([[return vim.fn.histget("search", -1)]]), "expanded search history")
    eq(pattern, exec([[return vim.fn.getreg("/")]]), "expanded search register")
    check_frames()
    if taller_than_screen or interrupt then
      if not taller_than_screen then
        assert(shows_result(frames[#frames]), "single-screen result is visible before closing")
      elseif not interrupt then
        eq(original, rendered, "ordered screen pages show the entire original input")
      end
      local floating, scratch = unpack(exec([[
        for _, win in ipairs(vim.api.nvim_list_wins()) do
          if vim.api.nvim_win_get_config(win).relative ~= "" then
            return { win, vim.api.nvim_win_get_buf(win) }
          end
        end
      ]]))
      local before_close = observed
      if interrupt and taller_than_screen then
        assert(shows_full_sequence(), "first page must still be visible before interruption")
        before_close = observed
      end
      if interrupt == "external" then
        exec([[vim.api.nvim_win_close(..., true)]], floating)
      elseif interrupt == "insert" then
        request(channel, "nvim_input", "i")
      elseif interrupt == "move-insert" then
        request(channel, "nvim_input", "<Right>")
      elseif interrupt == "next-search" then
        request(channel, "nvim_input", "/next")
      elseif interrupt == "delete" then
        request(channel, "nvim_input", "<Del>")
      elseif interrupt == "ctrl-c" then
        request(channel, "nvim_input", "<C-c>")
      elseif interrupt == "escape" then
        request(channel, "nvim_input", "<Esc>")
      else
        request(channel, "nvim_input", change and "X<Esc>" or (expected_row == 3 and "k" or "j"))
      end
      assert(vim.wait(3000, function()
        return exec([[local win, buf = ...
          return not vim.api.nvim_win_is_valid(win) and not vim.api.nvim_buf_is_valid(buf)]], floating, scratch)
      end), "overflow display did not close when editing resumed")
      if interrupt and taller_than_screen then
        eq(true, exec([[return test_update_pending_at_close]]), "update was pending when the result closed")
      end
      if interrupt == "delete" or interrupt == "ctrl-c" or interrupt == "escape" then
        local deleted = interrupt == "delete"
        eq({ deleted and "i" or "n", deleted and "京後" or "東京後", { 1, 0 } }, exec([[return {
          vim.fn.mode(), vim.api.nvim_get_current_line(), vim.api.nvim_win_get_cursor(0)
        }]]), "standard editing state after closing")
        if deleted then
          request(channel, "nvim_input", "<Esc>")
        end
      elseif interrupt == "move-insert" then
        eq({ "i", "東京後", { 1, #"東" } }, exec([[return {
          vim.fn.mode(), vim.api.nvim_get_current_line(), vim.api.nvim_win_get_cursor(0)
        }]]), "cursor movement closes the result without editing or leaving insertion")
        request(channel, "nvim_input", "<Esc>")
      elseif interrupt == "next-search" then
        eq("/next", exec([[return vim.fn.getcmdtype() .. vim.fn.getcmdline()]]),
          "next search input survives closing the previous result")
        request(channel, "nvim_input", "<Esc>")
      elseif change then
        eq(direction == "/" and "X東京後" or "前X後", exec([[return vim.api.nvim_get_current_line()]]),
          "editing window receives the replacement")
      elseif interrupt == "insert" then
        eq("i", request(channel, "nvim_get_mode").mode, "ordinary insertion closes the result")
        request(channel, "nvim_input", "<Esc>")
      elseif interrupt ~= "external" then
        eq(expected_row == 3 and 2 or expected_row + 1, exec([[return vim.fn.line(".")]]),
          "editing window receives the movement key")
      end
      eq(0, exec([[local win = ...
        return #vim.tbl_filter(function(event)
          return event.group_name == "GodaMigemoSearchDisplay" .. win
        end, vim.api.nvim_get_autocmds({}))
      ]], floating), "result events are removed")
      if interrupt then
        local cleared = false
        assert(not vim.wait(taller_than_screen and 1000 or 0, function()
          for i = before_close + 1, #frames do
            local row = vim.split(frames[i], "\n", { plain = true })[height - available]
            local page = row and tonumber(row:match(" %[(%d+)%]$"))
            local result_page = page and row:sub(1, 1) == direction
            if result_page and (page > 1 or cleared) then
              return true
            end
            if not result_page then
              cleared = true
            end
            before_close = i
          end
          return false
        end), "closed result must not render another page")
        if taller_than_screen then
          assert(cleared, "screen must show that the result page closed")
        end
        eq(1, exec([[return #vim.api.nvim_list_wins()]]), "closed result does not reopen")
        request(channel, "nvim_input", "i<Esc>")
        assert(vim.wait(3000, function()
          return request(channel, "nvim_get_mode").mode == "n"
        end), "editing continues after the result closes")
        eq("", exec([[return vim.v.errmsg]]), "closed result does not report an error")
      end
    else
      assert(shows_result(frames[#frames]), "search result display did not persist through confirmation")
    end
  end, nil, redraw)
end

function tests.long_change_closes_on_delete_and_ctrl_c()
  for _, use_plug in ipairs({ false, true }) do
    check_oversized_confirmation("/", use_plug, true, 2000, false, "delete", true)
    check_oversized_confirmation("/", use_plug, true, 2000, false, "ctrl-c", true)
  end
  check_oversized_confirmation("/", false, true, 2000, false, "escape", true)
end

function tests.long_change_keeps_display_until_editing()
  for _, direction in ipairs({ "/", "?" }) do
    for _, use_plug in ipairs({ false, true }) do
      check_oversized_confirmation(direction, use_plug, true, 2000, false, false, true)
    end
  end
  check_oversized_confirmation("/", false, true, 2000, false, true, true)
end

for _, direction in ipairs({ "/", "?" }) do
  for _, use_plug in ipairs({ false, true }) do
    for _, matches in ipairs({ false, true }) do
      local name = table.concat({
        "oversized", direction == "/" and "forward" or "backward",
        use_plug and "plug_enter" or "standard_enter", matches and "match" or "no_match",
      }, "_")
      tests[name] = function()
        check_oversized_confirmation(direction, use_plug, matches)
      end
      tests[name .. "_long_input"] = function()
        check_oversized_confirmation(direction, use_plug, matches, 100)
      end
      tests[name .. "_taller_than_screen"] = function()
        check_oversized_confirmation(direction, use_plug, matches, 2000)
      end
    end
  end
end

function tests.oversized_no_match_with_wrapscan()
  check_oversized_confirmation("/", false, false, 1, true)
end

function tests.search_result_at_echo_width_boundary()
  check_oversized_confirmation("/", false, true, 0)
  check_oversized_confirmation("/", false, true, -1)
  check_oversized_confirmation("/", false, false, 0)
end

function tests.search_result_at_screen_height_boundary()
  check_oversized_confirmation("/", false, true, 1757)
  check_oversized_confirmation("/", false, false, 1757)
end

function tests.no_match_detection_accepts_equivalent_notifications()
  assert(shows_no_match("Pattern not found"))
  assert(shows_no_match("No matches"))
  assert(not shows_no_match(""))
  assert(not shows_no_match("Search failed"))
end

function tests.search_result_closes_during_automatic_display()
  check_oversized_confirmation("/", false, false, 2000, false, true)
end

function tests.search_result_releases_events_on_direct_close_and_insert()
  check_oversized_confirmation("/", false, false, 2000, false, "external")
  check_oversized_confirmation("/", false, false, 2000, false, "insert")
end

function tests.search_result_releases_events_on_remaining_exit_paths()
  check_oversized_confirmation("/", false, true, 2000, false, "move-insert", true)
  check_oversized_confirmation("/", false, false, 2000, false, "next-search")
  check_oversized_confirmation("/", false, false, 100, false, "move")
end

local function search_with_leave_handler(exec, channel, direction, cancel, nested, numeric_abort, after_display_check)
  exec([[
    local cancel, nested, numeric_abort, after_display_check = ...
    vim.g.test_cancel_search = cancel
    if nested then
      vim.api.nvim_create_autocmd("DirChanged", {
        callback = function()
          vim.g.test_dir_changed = vim.v.event.cwd
        end,
      })
    end
    local options = {
      pattern = { "/", "?" },
      nested = nested,
      command = "let g:test_abort_before = v:event.abort | "
        .. (nested and "execute 'lcd ' .. fnameescape($HOME) | let g:test_abort_restored = v:event.abort | " or "")
        .. (numeric_abort and "let v:event.abort = v:event.abort || g:test_cancel_search | "
          or "if g:test_cancel_search | let v:event.abort = v:true | endif | ")
        .. "let g:test_abort_after = v:event.abort",
    }
    if after_display_check then
      vim.api.nvim_create_autocmd("CmdlineLeavePre", {
        pattern = options.pattern,
        once = true,
        callback = function()
          vim.api.nvim_create_autocmd("CmdlineLeave", options)
        end,
      })
    else
      vim.api.nvim_create_autocmd("CmdlineLeave", options)
    end
  ]], cancel, nested, numeric_abort, after_display_check)
  local after_leave = observe_search_leave(exec)
  buffer(exec, { "東京", "開始", "東京" }, 2)
  vim.rpcrequest(channel, "nvim_input", direction .. "toukyou")
  assert(vim.wait(3000, function()
    return exec([[return vim.fn.getcmdtype() .. vim.fn.getcmdline()]]) == direction .. "toukyou"
  end), "search did not open")
  local display = after_leave(function()
    vim.rpcrequest(channel, "nvim_input", "<CR>")
  end)
  local abort = exec([[return { vim.g.test_abort_before, vim.g.test_abort_after }]])
  if after_display_check then
    eq({ false, cancel }, vim.tbl_map(function(value)
      return value == true or value == 1
    end, abort), "abort before and after the later handler")
  else
    eq({ false, numeric_abort and (cancel and 1 or 0) or cancel }, abort, "abort before and after the later handler")
  end
  if nested then
    eq({ true, false }, exec([[return {
      vim.g.test_dir_changed == vim.env.HOME, vim.g.test_abort_restored,
    }]]), "DirChanged ran and the outer abort value was restored")
  end
  eq(cancel and 2 or (direction == "/" and 3 or 1), exec([[return vim.fn.line(".")]]),
    "native cancellation or search movement")
  return display
end

local function check_later_cancellation(nested, diagnostics, numeric_abort, after_display_check)
  local expected, actual = {}, {}
  local confirmed_expected, confirmed_actual = {}, {}
  for _, use_plug in ipairs({ false, true }) do
    for _, direction in ipairs({ "/", "?" }) do
      for _, cancel in ipairs({ false, true }) do
        with_editor(function(exec, channel)
          if use_plug then
            exec([[vim.keymap.set("c", "<CR>", ... .. "<CR>")]], assert(vim.env.MIGEMO_TEST_PLUG))
          end
          enable(exec, "ready", diagnostics)
          local display = search_with_leave_handler(exec, channel, direction, cancel, nested, numeric_abort,
            after_display_check)
          local events = exec([[return test_requests]])
          eq({ "request", "response", "confirm" }, vim.tbl_map(function(event) return event[1] end, events),
            "conversion before the later handler")
          eq("toukyou", events[3][2], "command line retains original input")
          if cancel then
            eq("", exec([[return vim.fn.getreg("/")]]), "cancelled search register")
            table.insert(actual, display)
          else
            assert(vim.endswith(exec([[return vim.fn.getreg("/")]]), events[2][3]),
              "saved expression follows RPC response")
            table.insert(confirmed_expected, direction .. "toukyou")
            table.insert(confirmed_actual, display)
          end
        end, diagnostics)
      end
      with_editor(function(exec, channel)
        local native = search_with_leave_handler(exec, channel, direction, true, nested,
          numeric_abort, after_display_check)
        table.insert(expected, after_display_check and actual[#actual] == direction .. "toukyou"
          and direction .. "toukyou" or native)
      end, diagnostics)
    end
  end
  eq(expected, actual, "cancelled search display")
  eq(confirmed_expected, confirmed_actual, "display after non-cancelled search")
end

function tests.cancellation_after_display_check_allows_original_display()
  check_later_cancellation(false, nil, nil, true)
end

function tests.later_cmdline_leave_cancellation_does_not_display_original()
  check_later_cancellation(false)
end

function tests.nested_cmdline_leave_cancellation_does_not_display_original()
  check_later_cancellation(true)
end

function tests.numeric_cmdline_leave_abort_preserves_search_display()
  check_later_cancellation(false, nil, true)
end

function tests.startup_diagnostics_preserve_search_display()
  check_later_cancellation(false, "startup")
end

function tests.load_diagnostics_preserve_search_display()
  check_later_cancellation(false, "load")
end

function tests.cancelled_conversion_does_not_replace_next_plain_display()
  local lines = { "開始", "東京", "abc" }
  local standard, standard_cancelled
  with_editor(function(exec, channel)
    buffer(exec, lines, 1)
    local after_leave = observe_search_leave(exec)
    vim.rpcrequest(channel, "nvim_input", "/toukyou")
    assert(vim.wait(3000, function()
      return exec([[return vim.fn.getcmdtype() == "/" and vim.fn.getcmdline() == "toukyou"]])
    end), "native search did not open")
    standard_cancelled = after_leave(function()
      vim.rpcrequest(channel, "nvim_input", "<Esc>")
    end)
    eq({ { 3, 0 }, "", 0 }, typed_confirm(exec, channel, "/abc"), "native search")
    standard = command_line_display(exec)
  end)
  with_editor(function(exec, channel)
    enable(exec)
    local after_leave = observe_search_leave(exec)
    exec([[vim.keymap.set("c", "<F5>", ...)]], assert(vim.env.MIGEMO_TEST_PLUG))
    buffer(exec, lines, 1)
    vim.rpcrequest(channel, "nvim_input", "/toukyou<F5>")
    assert(vim.wait(3000, function()
      return exec([[
        local expression = vim.fn.getcmdline()
        return vim.fn.getcmdtype() == "/" and #test_requests == 2
          and test_requests[2][1] == "response" and expression == "toukyou"
      ]])
    end), "public mapping did not convert the search before cancellation")
    local cancelled = after_leave(function()
      vim.rpcrequest(channel, "nvim_input", "<Esc>")
    end)
    eq(standard_cancelled, cancelled, "display immediately after cancellation")
    eq({ { 3, 0 }, "", 0 }, typed_confirm(exec, channel, "/abc"), "plain search after cancellation")
    eq(standard, command_line_display(exec), "cancelled Original must not replace the plain display")
  end)
end

function tests.failed_conversion_does_not_replace_next_plain_display()
  local lines = { "開始", "東京", "kana" }
  local standard
  with_editor(function(exec, channel)
    buffer(exec, lines, 2)
    eq({ { 3, 0 }, "", 0 }, typed_confirm(exec, channel, "/kana"), "native search")
    standard = command_line_display(exec)
  end)
  with_editor(function(exec, channel)
    enable(exec)
    buffer(exec, lines, 1)
    eq("/toukyou", confirm_display(exec, channel, { "/", "toukyou", "Xtoukyou", 2 }), "previous display")
    exec([[
      vim.fn["goda#request"] = function()
        return ""
      end
    ]])
    eq({ { 3, 0 }, "", 0 }, typed_confirm(exec, channel, "/kana"), "plain search after failed conversion")
    assert(vim.wait(3000, function()
      return exec([[return #test_notices == 1]])
    end), "no failure notification")
    eq(standard, command_line_display(exec), "previous Original must not replace the plain display")
  end)
end

function tests.enter_preserves_standard_abbreviations()
  for _, case in ipairs({
    { ":toukyou", "cabbrev toukyou let g:abbrev_ran = 1", 3, 1 },
    { "/abc", "cabbrev abc 東京", 5, 0 },
    { "?abc", "cabbrev abc 東京", 1, 0 },
  }) do
    for _, enabled in ipairs({ false, true }) do
      with_editor(function(exec, channel)
        if enabled then
          enable(exec)
        end
        exec([[vim.cmd(...)]], case[2])
        buffer(exec, { "東京", "abc", "開始", "abc", "東京" }, 3)
        eq({ { case[3], 0 }, "", case[4] }, typed_confirm(exec, channel, case[1]), case[1])
        eq({}, exec([[return test_notices]]), "no notices")
        if enabled then
          eq({ { "confirm", case[1]:sub(1, 1) == ":" and "let g:abbrev_ran = 1" or "東京" } },
            exec([[return test_requests]]), "standard confirmation only")
        end
      end)
    end
  end
  with_editor(function(exec, channel)
    enable(exec)
    exec([[vim.cmd("cabbrev toukyou let g:abbrev_ran = 1")]])
    buffer(exec, { "開始", "東京" }, 1)
    eq({ { 2, 0 }, "", 0 }, typed_confirm(exec, channel, "/toukyou"), "eligible search still converts")
    local events = exec([[return test_requests]])
    eq({ "request", "response", "confirm" }, vim.tbl_map(function(event) return event[1] end, events),
      "eligible search confirms only once")
  end)
end

local function macro_result(exec, channel, input)
  local function send(keys)
    vim.rpcrequest(channel, "nvim_input", keys)
  end
  local function wait_for(code)
    assert(vim.wait(3000, function() return exec(code) end), "macro did not reach expected state")
  end
  local function reset()
    exec([[vim.g.macro_count = 0; vim.v.errmsg = ""; vim.api.nvim_win_set_cursor(0, { 1, 0 })]])
  end
  local function snapshot()
    return exec([[return { vim.g.macro_count, vim.api.nvim_win_get_cursor(0), vim.v.errmsg }]])
  end
  local command = input:sub(1, 1) == ":"
  reset()
  send("qa")
  wait_for([[return vim.fn.reg_recording() == "a"]])
  local expected = command and { { 1, 0 }, "", 0 } or { { 2, 0 }, "", 0 }
  eq(expected, typed_confirm(exec, channel, input), "recorded operation")
  local recorded = snapshot()
  send("q")
  wait_for([[return vim.fn.reg_recording() == ""]])
  local register = exec([[return vim.fn.getreg("a")]])
  eq(input .. "\r", register, "one Enter in recorded keys")
  reset()
  send("@a")
  wait_for(command and [[return vim.g.macro_count == 1]] or [[return vim.fn.line(".") >= 2]])
  return { register, recorded, snapshot() }
end

function tests.enter_preserves_macro_recording_and_replay()
  for _, case in ipairs({
    { ":let g:macro_count += 1", "let g:macro_count = 0" },
    { "/abc", "cabbrev abc 通常" },
    { "/toukyou", "cabbrev toukyou 通常", "missing-binary" },
  }) do
    local standard
    for _, enabled in ipairs({ false, true }) do
      with_editor(function(exec, channel)
        if enabled then
          enable(exec, case[3])
        end
        exec([[vim.cmd(...)]], case[2])
        buffer(exec, { "開始", "通常", "abc", "toukyou", "東京" }, 1)
        local observed = macro_result(exec, channel, case[1])
        if enabled then
          eq(standard, observed, case[1] .. ": recording and replay match native Enter")
        else
          standard = observed
        end
      end)
    end
  end
end

function tests.enter_after_excluded_and_cancelled_search()
  with_editor(function(exec, channel)
    enable(exec)
    buffer(exec, { "開始", "abc", "東京" }, 1)
    eq({ { 2, 0 }, "", 0 }, typed_confirm(exec, channel, "/abc"), "excluded search")
    vim.rpcrequest(channel, "nvim_input", "/toukyou")
    assert(vim.wait(3000, function()
      return exec([[return vim.fn.getcmdline() == "toukyou"]])
    end), "search to cancel did not open")
    vim.rpcrequest(channel, "nvim_input", "<Esc>")
    assert(vim.wait(3000, function()
      return exec([[return vim.fn.getcmdtype() == ""]])
    end), "cancelled search did not close")
    eq({ { "confirm", "abc" } }, exec([[return test_requests]]), "no RPC or confirmation on cancellation")
    eq({ { 3, 0 }, "", 0 }, typed_confirm(exec, channel, "/toukyou"), "next search still converts")
  end)
end

local function compare(input, lines, row, expected_cursor)
  local standard
  with_editor(function(exec)
    standard = result(exec, input, lines, row)
    if expected_cursor then
      eq(expected_cursor, standard.cursor, input .. ": expected standard match")
    end
  end)
  with_editor(function(exec)
    enable(exec)
    eq(standard, result(exec, input, lines, row), input .. ": standard search")
  end)
end

function tests.native_confirm_after_replacing_search_line()
  with_editor(function(exec)
    exec([[
      vim.keymap.set("c", "<CR>", '<Cmd>call setcmdline("東京")<CR><CR>')
    ]])
    local found = result(exec, "/toukyou<CR>", { "東京", "開始", "東京" }, 2)
    eq({ 3, 0 }, found.cursor, "native forward search")
    eq("東京", found.history, "native search history")
    eq("東京", found.pattern, "native search register")
    eq("東京", found.confirmed, "native confirmed pattern")
    eq({ 1, 0 }, result(exec, "?toukyou<CR>", { "東京", "開始", "東京" }, 2).cursor,
      "native backward search")
  end)
end

function tests.forward_search()
  with_editor(function(exec)
    eq("", exec([[return vim.fn.maparg("<CR>", "c")]]), "initial Enter map")
    enable(exec, "default-binary")
    local found = result(exec, "/toukyou<CR>", { "東京", "開始", "東京" }, 2)
    eq({ 3, 0 }, found.cursor, "forward match")
    assert(found.history ~= "toukyou", "history retained Original")
    eq("toukyou", found.confirmed, "command line retains original input")
    eq(found.pattern, found.history, "search history and search register agree")
    eq("", exec([[return vim.fn.histget("search", -2)]]), "original input was not added to search history")
    eq(0, exec([[return vim.fn.match("東京", ...)]], found.pattern), "saved expression matches 東京")
  end)
end

function tests.search_preserves_pending_operator()
  local lines = { "開始", "東京", "中間", "東京", "終了" }
  with_editor(function(exec)
    enable(exec)
    local found = result(exec, [["a2d/toukyou<CR>]], lines)
    eq({ "東京", "終了" }, exec([[return vim.api.nvim_buf_get_lines(0, 0, -1, false)]]),
      "operator uses the second converted match")
    eq("開始\n東京\n中間\n", exec([[return vim.fn.getreg("a")]]), "operator uses the selected register")
    eq("", found.error, "operator search succeeds")
  end)
end

local function change_search(direction, use_plug, input, migemo, matches, cancel)
  local observed
  local pattern
  with_editor(function(exec, channel)
    if use_plug then
      exec([[vim.keymap.set("c", "<CR>", ... .. "<CR>")]], assert(vim.env.MIGEMO_TEST_PLUG))
    end
    if migemo then
      enable(exec)
    end
    local line = matches and "前東京後" or "候補なし"
    buffer(exec, { line }, 1)
    if direction == "?" then
      exec([[vim.cmd.normal({ "g$", bang = true })]])
    end
    vim.rpcrequest(channel, "nvim_input", "c" .. direction .. input)
    assert(vim.wait(3000, function()
      return exec([[return vim.fn.getcmdline()]]) == input
    end), "change search did not open")
    vim.rpcrequest(channel, "nvim_input", cancel and "<Esc>" or "<CR>")
    local function state()
      return exec([[return { vim.fn.mode(), vim.api.nvim_get_current_line(), vim.api.nvim_win_get_cursor(0) }]])
    end
    assert(vim.wait(3000, function()
      local mode = state()[1]
      return mode == "i" or mode == "n"
    end), "change search did not finish")
    local before = state()
    if migemo and not matches and not cancel then
      assert(vim.wait(3000, function()
        local display = command_line_display(exec)
        return display:find(direction .. input, 1, true) and shows_no_match(display)
      end), "failed change did not show the original input and no-match result")
    end
    if matches and not cancel then
      vim.rpcrequest(channel, "nvim_input", "X<Esc>")
      assert(vim.wait(3000, function() return state()[1] == "n" end), "insertion did not finish")
    end
    observed = { before, state() }
    pattern = exec([[return vim.fn.getreg("/")]])
  end)
  return observed, pattern
end

function tests.change_search_continues_insertion()
  for _, direction in ipairs({ "/", "?" }) do
    local baseline = change_search(direction, false, "東京", false, true, false)
    eq("i", baseline[1][1], "standard change starts insertion")
    for _, use_plug in ipairs({ false, true }) do
      local actual, pattern = change_search(direction, use_plug, "toukyou", true, true, false)
      eq(baseline, actual,
        direction .. ": converted change matches standard change before and after insertion")
      eq(actual, change_search(direction, false, pattern, false, true, false),
        direction .. ": converted change matches a standard search for the same pattern")
    end
  end
end

function tests.change_search_does_not_edit_after_failure_or_cancellation()
  for _, cancel in ipairs({ false, true }) do
    local observed = change_search("/", false, "toukyou", true, cancel, cancel)
    eq({ "n", cancel and "前東京後" or "候補なし", { 1, 0 } }, observed[1],
      "failed or cancelled change does not edit or insert")
  end
end

function tests.backward_search()
  with_editor(function(exec)
    enable(exec)
    local lines = { "東京", "開始", "東京" }
    eq(0, exec([[return vim.fn["goda#is_running"]("goda_migemo")]]), "before first request")
    eq({ 1, 0 }, result(exec, "?toukyou<CR>", lines, 2).cursor, "first backward search")
    eq(1, exec([[return vim.fn["goda#is_running"]("goda_migemo")]]), "after first request")
    local host_pid = [[
      for _, item in ipairs(vim.api.nvim_list_chans()) do
        if item.mode == "rpc" and item.argv and item.argv[1] == vim.g.goda_migemo_bin then
          return vim.fn.jobpid(item.id)
        end
      end
    ]]
    local pid = exec(host_pid)
    assert(type(pid) == "number" and pid > 0, "missing Go process PID")
    eq({ 3, 0 }, result(exec, "/toukyou<CR>", lines, 2).cursor, "next forward search")
    eq({ 1, 0 }, result(exec, "?toukyou<CR>", lines, 2).cursor, "next backward search")
    eq(pid, exec(host_pid), "Go process must be reused")
  end)
end

if vim.env.GODA_TEST_STARTUP_DICT then
  function tests.explicit_startup_before_first_conversion()
    with_editor(function(exec)
      enable(exec)
      local channel, pid = unpack(exec([[
        vim.env.GODA_MIGEMO_DICT = vim.env.GODA_TEST_STARTUP_DICT
        local bin = vim.g.goda_migemo_bin
        assert(vim.fn["goda#is_running"]("goda_migemo") == 0)
        vim.fn["goda#start"](bin)
        for _, item in ipairs(vim.api.nvim_list_chans()) do
          if item.mode == "rpc" and item.argv and item.argv[1] == bin then
            return { item.id, vim.fn.jobpid(item.id) }
          end
        end
        error("no running Migemo RPC channel")
      ]]))
      assert(pid > 0)
      eq({}, exec([[return test_requests]]), "no conversion at startup")
      eq({ 2, 0 }, result(exec, "/toukyou<CR>", { "開始", "東京" }).cursor, "first conversion")
      eq(pid, exec([[return vim.fn.jobpid(...)]], channel), "first conversion uses the same host")
      eq(0, exec([[return vim.fn.writefile({ tostring(...) }, vim.env.GODA_TEST_STARTUP_PID)]], pid), "record host PID")
    end)
  end
end

function tests.magic_modes()
  with_editor(function(exec)
    enable(exec)
    for _, magic in ipairs({ true, false }) do
      exec([[vim.o.magic = ...]], magic)
      for _, prefix in ipairs({ "", [[\v]], [[\m]], [[\M]], [[\V]] }) do
        eq({ 2, 0 }, result(exec, "/" .. prefix .. "toukyou<CR>", { "開始", "東京" }).cursor,
          ("magic=%s %s"):format(tostring(magic), prefix))
      end
    end
  end)
end

function tests.dictionary_punctuation_is_literal()
  with_editor(function(exec)
    enable(exec)
    for _, pair in ipairs({
      { "記?号", "記X号" }, { "記/号", "記X号" }, { "記-号", "記X号" }, { "例~文", "例X文" },
      { "東/|", "東/X" }, { "東?|", "東?X" }, { "東-|", "東-X" }, { "\\[]", "\\[X" },
    }) do
      for _, direction in ipairs({ "/", "?" }) do
        local lines = { pair[1], pair[2], "開始", pair[2], pair[1] }
        eq({ direction == "/" and 5 or 1, 0 },
          result(exec, direction .. "kana<CR>", lines, 3).cursor, direction .. pair[1])
      end
    end
  end)
end

function tests.hyphen_is_literal_with_or_without_cpo_l()
  for _, manual in ipairs({ false, true }) do
    with_editor(function(exec, channel)
      if manual then
        exec([[vim.keymap.set("c", "<CR>", "<CR>")]])
      end
      enable(exec)
      local after_leave = observe_search_leave(exec)
      if manual then
        exec([[vim.keymap.set("c", "<CR>", ... .. "<CR>")]], assert(vim.env.MIGEMO_TEST_PLUG))
      end
      for _, enabled in ipairs({ false, true }) do
        local cpo = exec([[vim.opt.cpoptions:remove("l"); if ... then vim.opt.cpoptions:append("l") end
          return vim.o.cpoptions]], enabled)
        for _, direction in ipairs({ "/", "?" }) do
          local input = direction .. "-<CR>"
          local row = direction == "/" and 5 or 1
          local lines = { "0", "u", "開始", "0", "u" }
          local matching = vim.deepcopy(lines)
          matching[row] = "-"
          local display, found = after_leave(function()
            return result(exec, input, matching, 3)
          end)
          eq({ row, 0 }, found.cursor, "ASCII hyphen")
          eq(direction .. "-", display, "display with a matching hyphen")
          eq({ row, 0 }, result(exec, input, { "－", "u", "開始", "0", "－" }, 3).cursor, "fullwidth hyphen")
          buffer(exec, lines, 3)
          exec([[_G.test_confirmed = nil; vim.v.errmsg = ""]])
          vim.rpcrequest(channel, "nvim_input", direction .. "-")
          assert(vim.wait(3000, function()
            return exec([[return vim.fn.getcmdtype() .. vim.fn.getcmdline()]]) == direction .. "-"
          end), "hyphen search did not open")
          after_leave(function()
            vim.rpcrequest(channel, "nvim_input", "<CR>")
          end)
          local absent = exec([[return {
            confirmed = test_confirmed,
            pattern = vim.fn.getreg("/"),
            cursor = vim.api.nvim_win_get_cursor(0),
          }]])
          assert(absent.pattern ~= "" and absent.pattern ~= "-",
            "current search did not confirm a converted expression")
          eq("-", absent.confirmed, "command line retains original input")
          eq({ 3, 0 }, absent.cursor, "non-candidates must not match")
          eq({ -1, -1 }, exec([[local pattern = vim.regex(...)
            return { pattern:match_str("0") or -1, pattern:match_str("u") or -1 }]], absent.pattern),
            "expression must not match non-candidates")
          eq({ -1, -1, -1, -1, -1 }, exec([[local pattern = vim.regex(...)
            return vim.tbl_map(function(line) return pattern:match_str(line) or -1 end,
              vim.api.nvim_buf_get_lines(0, 0, -1, false))]], absent.pattern),
            "converted expression must not match any buffer line")
          local absent_display = exec([[
            local rows = {}
            for row = 1, vim.o.lines do
              local cells = {}
              for col = 1, vim.o.columns do
                cells[col] = vim.fn.screenstring(row, col)
              end
              rows[row] = table.concat(cells):gsub(" +$", "")
            end
            return table.concat(rows, "\n")
          ]])
          assert(absent_display:find(direction .. "-", 1, true), "missing original hyphen search")
          assert(shows_no_match(absent_display), "missing no-match result for " .. direction .. "-")
          eq(cpo, exec([[return vim.o.cpoptions]]), "cpoptions unchanged")
        end
      end
    end)
  end
end

function tests.regex_mixture_stays_original()
  compare("/toukyou.*<CR>", { "開始", "東京", "toukyou123" }, 1, { 3, 0 })
end

function tests.permitted_body_examples()
  with_editor(function(exec)
    enable(exec)
    for _, input in ipairs({ "Toukyou", "n", "-" }) do
      local found = result(exec, "/" .. input .. "<CR>", { "開始", input, "東京", "ん", "ー" })
      eq("", found.error, input .. ": valid search")
      assert(found.pattern ~= input and found.pattern ~= "", input .. ": no Converted pattern")
    end
  end)
end

function tests.prefixes_in_both_orders()
  with_editor(function(exec)
    enable(exec)
    for _, prefix in ipairs({ [[\v\c]], [[\c\v]], [[\m\C]], [[\C\m]], [[\M\c]], [[\c\M]], [[\V\C]], [[\C\V]] }) do
      local found = result(exec, "/" .. prefix .. "toukyou<CR>", { "開始", "東京" })
      eq({ 2, 0 }, found.cursor, prefix .. ": converted match")
      local case = assert(prefix:match("\\[cC]"))
      assert(found.pattern:find(case, 1, true), prefix .. ": Converted did not retain " .. case)
    end
  end)
end

function tests.invalid_prefixes_and_excluded_bodies()
  for _, input in ipairs({ [[toukyou\c]], [[toukyou\v]], [[\v\mtoukyou]], [[\v\vtoukyou]], [[\c\Ctoukyou]],
    [[\]], [[\v]], [[\itoukyou]], "abc", "東京" }) do
    compare("/" .. input .. "<CR>", { "開始", "toukyou", "abc", "東京" })
  end
end

function tests.search_offset_stays_original()
  compare("/toukyou/e<CR>", { "開始", "東京", "toukyou" }, 1, { 3, 6 })
end

function tests.valid_prefix_search_without_notice()
  with_editor(function(exec)
    enable(exec)
    local found = result(exec, [[/\ctoukyou<CR>]], { "開始", "東京", "toukyou" })
    eq({ 2, 0 }, found.cursor, "explicit prefix selects Migemo")
    eq({}, found.notices, "notifications from successful search")
  end)
end

function tests.excluded_search_without_binary()
  with_editor(function(exec)
    enable(exec, "missing-binary")
    local found = result(exec, [[/toukyou\c<CR>]], { "開始", "東京", "TOUKYOU" })
    eq({ 3, 0 }, found.cursor, "standard search accepts trailing case modifier")
    eq([[toukyou\c]], found.confirmed, "original search line")
    eq([[toukyou\c]], found.pattern, "original pattern")
    eq({}, found.notices, "notifications from excluded search")
    eq({ { "confirm", [[toukyou\c]] } }, exec([[return test_requests]]), "excluded search must not request")
  end)
  compare([[/toukyou\c<CR>]], { "開始", "東京", "toukyou" }, 1, { 3, 0 })
end

local function check_case(exec, input, ic, sc, insensitive, explicit)
  exec([[vim.o.ignorecase, vim.o.smartcase = ...]], ic, sc)
  local found = result(exec, "/" .. input .. "<CR>", { "開始", "tokyo", "TOKYO", "東京" })
  eq({ insensitive and 2 or 3, 0 }, found.cursor, input .. ": case comparison")
  if explicit then
    assert(found.pattern:find(explicit, 1, true), input .. ": case modifier not retained")
  end
end

function tests.explicit_case_overrides_options()
  with_editor(function(exec)
    enable(exec)
    check_case(exec, [[\ctoukyou]], false, true, true, [[\c]])
    check_case(exec, [[\Ctoukyou]], true, false, false, [[\C]])
  end)
end

function tests.smartcase_uses_original_word()
  with_editor(function(exec)
    enable(exec)
    check_case(exec, "toukyou", false, false, false)
    check_case(exec, "Toukyou", false, true, false)
    check_case(exec, "toukyou", true, false, true)
    check_case(exec, "Toukyou", true, false, true)
    check_case(exec, "toukyou", true, true, true)
    check_case(exec, "Toukyou", true, true, false)
  end)
end

function tests.user_enter_mapping_is_preserved()
  for _, local_map in ipairs({ false, true }) do
    with_editor(function(exec)
      local before = exec([[
        vim.keymap.set("c", "<CR>", '<Cmd>call setcmdline("custom")<CR><CR>', { buffer = ... })
        return vim.fn.maparg("<CR>", "c", false, true)
      ]], local_map)
      enable(exec)
      eq(before, exec([[return vim.fn.maparg("<CR>", "c", false, true)]]), "existing Enter mapping")
      eq({ 3, 0 }, result(exec, "/toukyou<CR>", { "開始", "東京", "custom" }).cursor, "existing Enter effect")
    end)
  end
end

function tests.user_enter_mapping_can_compose_plug()
  local plug = assert(vim.env.MIGEMO_TEST_PLUG, "set MIGEMO_TEST_PLUG to the documented conversion mapping")
  with_editor(function(exec)
    exec([[vim.keymap.set("c", "<CR>", "<CR>")]])
    enable(exec)
    exec([[vim.keymap.set("c", "<CR>", ... .. "<CR>")]], plug)
    eq({ 2, 0 }, result(exec, "/toukyou<CR>", { "開始", "東京" }).cursor, "user-selected conversion")
  end)
end

function tests.default_enter_accepts_pending_public_conversion()
  with_editor(function(exec)
    enable(exec)
    exec([[vim.keymap.set("c", "<F6>", ...)]], assert(vim.env.MIGEMO_TEST_PLUG))
    local found = result(exec, "/toukyou<F6><CR>", { "開始", "東京" })
    eq({ 2, 0 }, found.cursor, "pending conversion is used by default Enter")
    eq({ "request", "response", "confirm" }, vim.tbl_map(function(event) return event[1] end,
      exec([[return test_requests]])), "one conversion for one confirmation")
  end)
end

function tests.control_j_stays_plain()
  with_editor(function(exec)
    enable(exec)
    eq("", exec([[return vim.fn.maparg("<C-j>", "c")]]), "Ctrl-J map")
    local found = result(exec, "/toukyou<C-j>", { "開始", "東京", "toukyou" })
    eq({ 3, 0 }, found.cursor, "plain confirmation")
    eq("toukyou", found.pattern, "plain search pattern")
    eq({ { "confirm", "toukyou" } }, exec([[return test_requests]]), "plain search must not request")
  end)
end

local function preview(exec, channel, incsearch, direction, preview_row)
  exec([[vim.o.incsearch = ...]], incsearch)
  buffer(exec, { "応答専用", "toukyou", "東京", "開始", "東京", "toukyou", "応答専用" }, 4)
  local function input(keys)
    vim.rpcrequest(channel, "nvim_input", keys)
  end
  local function snapshot(word, row)
    local observed
    assert(vim.wait(3000, function()
      observed = exec([[
        return { vim.fn.getcmdline(), vim.fn.getcmdtype(), vim.fn.line("."), vim.o.incsearch }
      ]])
      return observed[1] == word and observed[3] == row
    end), "unexpected input/preview state: " .. vim.inspect(observed))
    return observed
  end
  input(direction .. "touXkyou")
  local initial = snapshot("touXkyou", 4)
  input("<Home><Right><Right><Right><Del>")
  local edited = snapshot("toukyou", incsearch and preview_row or 4)
  return { initial, edited }, function()
    input("<CR>")
    assert(vim.wait(3000, function()
      return exec([[return vim.fn.getcmdtype() == ""]])
    end), "Enter did not finish search")
    return exec([[return vim.api.nvim_win_get_cursor(0)]])
  end
end

function tests.native_preview_follows_incsearch()
  for _, incsearch in ipairs({ true, false }) do
    with_editor(function(exec, channel)
      local observed, finish = preview(exec, channel, incsearch, "/", 6)
      eq({ { "touXkyou", "/", 4, incsearch }, { "toukyou", "/", incsearch and 6 or 4, incsearch } },
        observed, "standard preview before Enter")
      eq({ 6, 0 }, finish(), "normal confirmation")
    end)
  end
end

function tests.edited_search_line_changes_only_on_enter()
  for _, incsearch in ipairs({ true, false }) do
    for _, direction in ipairs({ "/", "?" }) do
      for _, scenario in ipairs({ "ready", "response-candidate" }) do
        with_editor(function(exec, channel)
          enable(exec, scenario)
          local replaced = scenario == "response-candidate"
          local row = replaced and 7 or 5
          row = direction == "/" and row or 8 - row
          local observed, finish = preview(exec, channel, incsearch, direction, row)
          eq({ { "touXkyou", direction, 4, incsearch }, { "toukyou", direction, incsearch and row or 4, incsearch } },
            observed, "editing preserves original text and follows incsearch")
          local before = exec([[return test_requests]])
          if incsearch then
            eq({ { "request", "toukyou", "toukyou" }, { "response", "toukyou" } },
              { before[#before - 1], { before[#before][1], before[#before][2] } },
              "preview converts the final input without replacing it")
          else
            eq({}, before, "no request during editing with incsearch off")
          end
          eq({ row, 0 }, finish(), "search follows RPC response")
          local events = exec([[return test_requests]])
          if not incsearch then
            eq(3, #events, "request, response and confirmation")
            eq({ "request", "toukyou", "toukyou" }, events[1], "request uses final Original")
            eq({ "response", "toukyou" }, { events[2][1], events[2][2] }, "Original persists until response")
          end
          eq({ "confirm", "toukyou" }, events[#events], "confirmation retains original input")
          eq({ 0, -1 }, exec([[local selected, rejected, pattern = ...
            return { vim.fn.match(selected, pattern), vim.fn.match(rejected, pattern) }]],
            replaced and "応答専用" or "東京", replaced and "東京" or "応答専用", exec([[return vim.fn.getreg("/")]])),
            "confirmed expression follows response semantics")
        end)
      end
    end
  end
end

local function compare_repeat_count_and_wrap_notices(prefix)
  local pattern
  for _, kind in ipairs({ "count", "wrap", "wrap_only" }) do
    for _, repeat_key in ipairs({ "n", "N" }) do
      for _, suppressed in ipairs({ false, true }) do
        local function run(migemo)
          local frames, redraw = screen_observer(80, 24)
          local observed
          with_editor(function(exec, channel, request)
            request(channel, "nvim_ui_attach", 80, 24, { ext_linegrid = true })
            if migemo then
              exec([[
                vim.opt.runtimepath:prepend(...)
                vim.fn["goda#register"] = function() end
                vim.fn["goda#request"] = function() return "東京" end
                vim.cmd.runtime("plugin/goda_migemo.lua")
              ]], root)
            end
            buffer(exec, { "東京", "東京", "東京", "開始", "東京", "東京", "東京" }, 4)
            if migemo then
              keys(exec, "/toukyou<CR>")
              pattern = exec([[return vim.fn.getreg("/")]])
            else
              exec([[
                vim.fn.setreg("/", ...)
                vim.cmd("silent normal! /" .. "\r")
              ]], pattern)
            end
            exec([[
              local kind, key, suppressed = ...
              vim.o.wrapscan = true
              vim.o.shortmess = kind == "count" and (suppressed and "S" or "")
                or kind == "wrap_only" and (suppressed and "sS" or "S") or (suppressed and "s" or "")
              if kind ~= "count" then
                vim.api.nvim_win_set_cursor(0, { key == "n" and 7 or 1, 0 })
              end
              vim.cmd("echo ''")
            ]], kind, repeat_key, suppressed)
            request(channel, "nvim_command", "redraw")
            local first = #frames + 1
            local row = kind ~= "count" and (repeat_key == "n" and 1 or 7)
              or (repeat_key == "n" and 6 or 3)
            request(channel, "nvim_input", prefix .. repeat_key)
            assert(vim.wait(3000, function()
              if migemo then
                local prompt = repeat_key == "n" and "/toukyou" or "?toukyou"
                local displayed = false
                for i = first, #frames do
                  displayed = displayed or frames[i]:find(prompt, 1, true) ~= nil
                end
                if not displayed then
                  return false
                end
              end
              if prefix == "d" then
                return exec([[return vim.fn.getreg('"') ~= ""]]) and #frames >= first
              end
              return exec([[return vim.fn.line(".")]]) == row and #frames >= first
            end), "repeat did not reach expected match")
            observed = ""
            for i = first, #frames do
              local frame = frames[i]
              local count = frame:match("%[[>%d?]+/[>%d?]+%]")
              if kind == "wrap_only" then
                assert(not count, "search count displayed despite shortmess=S")
              end
              if migemo then
                local rows = vim.split(frame, "\n", { plain = true })
                local output = table.concat(rows, " ", 8, 24)
                assert(not output:find(pattern:sub(1, math.min(4, #pattern)), 1, true),
                  kind .. " notice contains expanded expression")
              end
              if kind == "count" then
                observed = count or observed
              elseif frame:lower():find("search hit", 1, true) or frame:match("%sW%s+%[") then
                observed = "wrap"
              end
            end
          end, nil, redraw)
          return observed
        end
        local actual = run(true)
        local expected = run(false)
        eq(not suppressed, expected ~= "", kind .. " native notice visibility")
        eq(expected, actual, kind .. " notice " .. repeat_key .. " " .. tostring(suppressed))
      end
    end
  end
end

function tests.repeat_count_and_wrap_notices_match_native()
  compare_repeat_count_and_wrap_notices("")
end

function tests.repeat_visual_count_and_wrap_notices_match_native()
  compare_repeat_count_and_wrap_notices("v")
end

function tests.repeat_operator_count_and_wrap_notices_match_native()
  compare_repeat_count_and_wrap_notices("d")
end

local function observe_repeat_no_match(input, shortmess, wrapscan, native_pattern)
  local frames, redraw = screen_observer(80, 24)
  local pattern, observed
  with_editor(function(exec, channel, request)
    request(channel, "nvim_ui_attach", 80, 24, { ext_linegrid = true })
    if not native_pattern then
      exec([[
        vim.opt.runtimepath:prepend(...)
        vim.fn["goda#register"] = function() end
        vim.fn["goda#request"] = function() return "東京" end
        vim.cmd.runtime("plugin/goda_migemo.lua")
      ]], root)
    end
    buffer(exec, { "東京", "開始", "東京" }, 2)
    if native_pattern then
      exec([[
        vim.fn.setreg("/", ...)
        vim.cmd("silent normal! /" .. "\r")
      ]], native_pattern)
    else
      keys(exec, "/toukyou<CR>")
    end
    pattern = exec([[return vim.fn.getreg("/")]])
    buffer(exec, { "候補なし" }, 1)
    exec([[vim.o.shortmess, vim.o.wrapscan = ...; vim.cmd("echo ''")]], shortmess, wrapscan)
    request(channel, "nvim_command", "redraw")
    local first = #frames + 1
    request(channel, "nvim_input", input)
    observed = vim.wait(3000, function()
      for i = first, #frames do
        if shows_no_match(frames[i]) then
          return true
        end
      end
      return false
    end)
    if not native_pattern then
      request(channel, "nvim_command", "redraw")
      for i = first, #frames do
        local text = table.concat(vim.split(frames[i], "\n", { plain = true }), " ", 2, 24)
        assert(not text:find(pattern:sub(1, 4), 1, true), "no-match drawing contains expanded expression")
      end
    end
  end, nil, redraw)
  return observed, pattern
end

for _, prefix in ipairs({ "plain", "v", "d" }) do
  tests["repeat_no_match_reports_without_expanded_expression_" .. prefix] = function()
    for _, repeat_key in ipairs({ "n", "N" }) do
      local input = (prefix == "plain" and "" or prefix) .. repeat_key
      for _, shortmess in ipairs({ "", "sS" }) do
        for _, wrapscan in ipairs({ false, true }) do
          local actual, pattern = observe_repeat_no_match(input, shortmess, wrapscan)
          local expected = observe_repeat_no_match(input, shortmess, wrapscan, pattern)
          assert(expected, "standard search did not show no-match notice")
          eq(expected, actual, "no-match notice visibility")
        end
      end
    end
  end
end

function tests.repeat_visual_no_match_replaces_previous_display()
  local frames, redraw = screen_observer(80, 24)
  with_editor(function(exec, channel, request)
    request(channel, "nvim_ui_attach", 80, 24, { ext_linegrid = true })
    enable(exec)
    result(exec, "/toukyou<CR>", { "開始", "東京" }, 1)
    buffer(exec, { "候補なし" }, 1)
    request(channel, "nvim_input", "vn")
    assert(vim.wait(3000, function()
      return shows_no_match(frames[#frames] or "")
    end), "visual repeat did not display the no-match notice")
    eq("v", exec([[return vim.fn.mode()]]), "visual selection retained")
    buffer(exec, { "候補なし", "東京" }, 1)
    exec([[vim.o.shortmess = ""]])
    request(channel, "nvim_input", "n")
    assert(vim.wait(3000, function()
      local frame = frames[#frames] or ""
      return frame:find("[1/1]", 1, true) and not shows_no_match(frame)
    end), "visual repeat did not replace the old notice with a count")
  end, nil, redraw)
end

local function check_repeat_length(long_input, long_expression, direction, input)
  local forward = (direction == "/") == (input:sub(-1) == "n")
  local operator = input:sub(1, 1) == "d"
  local frames, redraw = screen_observer(80, 24)
  with_editor(function(exec, channel, request)
    local marker = "MIGEMOEXPANSION"
    local response = [[\%(東京]] .. string.rep([[\|]] .. marker .. "0123456789", long_expression and 90 or 1) .. [[\)]]
    local word = string.rep("n", long_input and 200 or 10)
    request(channel, "nvim_ui_attach", 80, 24, { ext_linegrid = true })
    exec([[
      local root, response, word = ...
      vim.opt.runtimepath:prepend(root)
      vim.fn["goda#register"] = function() end
      vim.fn["goda#request"] = function(_, method, input)
        assert(method == "query" and input == word)
        return response
      end
      vim.o.more = true
      vim.cmd.runtime("plugin/goda_migemo.lua")
    ]], root, response, word)
    buffer(exec, { "東京", "東京", "東京", "東京", "開始", "東京", "東京", "東京", "東京" }, 5)
    request(channel, "nvim_input", direction .. word .. "<CR>")
    local seed = direction == "/" and 6 or 4
    assert(vim.wait(3000, function()
      return #frames > 0 and frames[#frames]:find(direction .. word:sub(1, 10), 1, true)
        and exec([[return vim.fn.line(".")]]) == seed
    end), "initial search did not reach match")
    eq(long_input, vim.fn.strdisplaywidth(word) > 80, "original exceeds screen width")
    eq(long_expression, vim.fn.strdisplaywidth(response) > 80 * 24, "expression exceeds screen")
    keys(exec, ":<Esc>")
    exec([[vim.cmd("echo ''")]])
    request(channel, "nvim_command", "redraw")
    assert(vim.wait(3000, function()
      return not frames[#frames]:find(direction .. word:sub(1, 10), 1, true)
    end), "confirmation display did not clear before repeat")
    local first = #frames + 1
    request(channel, "nvim_input", input)
    local target = seed + (forward and 1 or -1) * (input:find("3", 1, true) and 3 or 1)
    if (forward and seed < 5 and target >= 5) or (not forward and seed > 5 and target <= 5) then
      target = target + (forward and 1 or -1)
    end
    assert(vim.wait(3000, function()
      local displayed = false
      for i = first, #frames do
        assert(not frames[i]:find(marker, 1, true), "expanded expression was drawn")
        assert(not frames[i]:find("-- More --", 1, true), "repeat requested page input")
        assert(not frames[i]:lower():find("press enter", 1, true), "repeat requested Enter")
        displayed = displayed or frames[i]:find((forward and "/" or "?") .. word:sub(1, 10), 1, true) ~= nil
      end
      return displayed
    end), "repeat did not show original and direction")
    local mode = request(channel, "nvim_get_mode").mode
    assert(mode ~= "r" and mode ~= "rm", "repeat is waiting for input")
    if operator then
      eq(9 - math.abs(target - seed), exec([[return vim.fn.line("$")]]), "operator range")
      assert(exec([[return vim.fn.getreg('"')]]) ~= "", "operator did not delete text")
    else
      eq(target, exec([[return vim.fn.line(".")]]), "repeat selected match")
      if input:sub(1, 1) == "v" then
        eq("v", mode, "visual repeat mode")
        eq(seed, exec([[return vim.fn.line("v")]]), "visual repeat anchor")
      end
    end
  end, nil, redraw)
end

function tests.repeat_hides_oversized_expression_without_waiting()
  check_repeat_length(false, true, "/", "n")
  check_repeat_length(true, true, "/", "n")
end

function tests.repeat_hides_short_expression_without_waiting()
  check_repeat_length(false, false, "/", "n")
  check_repeat_length(true, false, "/", "n")
end

for _, mode in ipairs({ "", "v", "d" }) do
  tests["repeat_long_input_" .. (mode == "" and "normal" or mode)] = function()
    for _, case in ipairs({ { "/", "3n" }, { "/", "N" }, { "?", "n" }, { "?", "3N" } }) do
      check_repeat_length(true, true, case[1], mode .. case[2])
    end
  end
end

function tests.repeat_preserves_full_input_when_only_notice_exceeds_echo_width()
  local frames, redraw = screen_observer(80, 24)
  with_editor(function(exec, channel, request)
    request(channel, "nvim_ui_attach", 80, 24, { ext_linegrid = true })
    local space = exec([[
      vim.opt.runtimepath:prepend(...)
      vim.fn["goda#register"] = function() end
      vim.fn["goda#request"] = function() return "東京" end
      vim.cmd.runtime("plugin/goda_migemo.lua")
      return vim.v.echospace
    ]], root)
    local word = string.rep("n", space - 6) .. "kana"
    assert(#word + 1 <= space and #word + 1 + #" [2/2]" > space, "fixture did not cross the echo width")
    result(exec, "/" .. word .. "<CR>", { "開始", "東京", "東京" }, 1)
    local pattern = exec([[return vim.fn.getreg("/")]])
    assert(pattern ~= "" and pattern ~= word, "fixture did not convert")
    for _, shortmess in ipairs({ "S", "" }) do
      buffer(exec, { "開始", "東京", "東京" }, 2)
      keys(exec, ":<Esc>")
      exec([[vim.o.shortmess = ...; vim.cmd("echo ''")]], shortmess)
      request(channel, "nvim_command", "redraw")
      assert(not frames[#frames]:find("/" .. word, 1, true), "previous input still on screen")
      local first = #frames + 1
      request(channel, "nvim_input", "n")
      assert(vim.wait(3000, function()
        local full, count = false, false
        for i = first, #frames do
          local frame = frames[i]
          assert(not frame:find(pattern, 1, true) and not frame:lower():find("press enter", 1, true)
            and not frame:find("-- More --", 1, true), "repeat displayed expansion or requested input: " .. frame)
          full = full or frame:find("/" .. word, 1, true) ~= nil
          count = count or frame:find("[2/2]", 1, true) ~= nil
        end
        return full and count == (shortmess == "")
      end), "original input or count did not fit")
    end
  end, nil, redraw)
end

for _, prefix in ipairs({ "", "3", "v", "v3", "d", "d3" }) do
  tests["repeat_display_hides_expansion_and_shows_actual_direction_" .. (prefix == "" and "plain" or prefix)] = function()
    for _, input in ipairs({ "/n", "/N", "?n", "?N" }) do
      local direction, repeat_key = input:sub(1, 1), input:sub(2)
      local frames, redraw = screen_observer(80, 24)
      with_editor(function(exec, channel, request)
        request(channel, "nvim_ui_attach", 80, 24, { ext_linegrid = true })
        enable(exec)
        buffer(exec, { "東京", "東京", "東京", "東京", "開始", "東京", "東京", "東京", "東京" }, 5)
        keys(exec, direction .. "toukyou<CR>")
        local pattern = exec([[return vim.fn.getreg("/")]])
        assert(pattern ~= "toukyou" and pattern ~= "", "expected expanded expression")
        exec([[vim.cmd("echo ''")]])
        request(channel, "nvim_command", "redraw")
        assert(not frames[#frames]:find(direction .. "toukyou", 1, true), "confirmation still on screen")
        local first = #frames + 1
        request(channel, "nvim_input", prefix .. repeat_key)
        local actual_direction = (direction == "/" and repeat_key == "n"
          or direction == "?" and repeat_key == "N") and "/" or "?"
        assert(vim.wait(3000, function()
          for i = first, #frames do
            assert(not frames[i]:find(pattern, 1, true), "expanded expression appeared in repeat frame")
            assert(not frames[i]:find("-- More --", 1, true), "repeat requested page input")
            assert(not frames[i]:lower():find("press enter", 1, true), "repeat requested Enter")
            if frames[i]:find(actual_direction .. "toukyou", 1, true) then
              return true
            end
          end
          return false
        end), "repeat did not display actual direction and original input")
        for i = first, #frames do
          assert(not frames[i]:find(pattern, 1, true), "expanded expression appeared in repeat frame")
          assert(not frames[i]:find("-- More --", 1, true), "repeat requested page input")
          assert(not frames[i]:lower():find("press enter", 1, true), "repeat requested Enter")
        end
        local mode = request(channel, "nvim_get_mode").mode
        assert(mode ~= "r" and mode ~= "rm", "repeat is waiting for input")
      end, nil, redraw)
    end
  end
end

function tests.repeat_preserves_existing_mappings_and_settings()
  for _, mode in ipairs({ "n", "x", "o" }) do
    for _, repeat_key in ipairs({ "n", "N" }) do
      with_editor(function(exec)
        exec([[
          local mode, key = ...
          vim.keymap.set(mode, key, function() vim.g.repeat_mapping_called = 1 end)
          vim.o.ignorecase = true
          vim.o.smartcase = true
          vim.o.wrapscan = true
          vim.o.shortmess = "S"
          _G.mapping_before = vim.fn.maparg(key, mode, false, true)
          _G.settings_before = { vim.o.ignorecase, vim.o.smartcase, vim.o.wrapscan, vim.o.shortmess }
        ]], mode, repeat_key)
        enable(exec)
        result(exec, "/toukyou<CR>", { "東京", "開始", "東京" }, 2)
        eq(true, exec([[
          local mode, key = ...
          return vim.deep_equal(mapping_before, vim.fn.maparg(key, mode, false, true))
        ]], mode, repeat_key), mode .. repeat_key .. " mapping retained")
        keys(exec, (mode == "x" and "v" or mode == "o" and "d" or "") .. repeat_key)
        eq(1, exec([[return vim.g.repeat_mapping_called or 0]]), mode .. repeat_key .. " mapping executed")
        eq(true, exec([[
          return vim.deep_equal(settings_before, { vim.o.ignorecase, vim.o.smartcase, vim.o.wrapscan, vim.o.shortmess })
        ]]), "search settings retained")
      end)
    end
  end
end

function tests.repeat_preserves_buffer_local_mapping()
  local frames, redraw = screen_observer(80, 24)
  with_editor(function(exec, channel, request)
    request(channel, "nvim_ui_attach", 80, 24, { ext_linegrid = true })
    enable(exec)
    exec([[
      vim.keymap.set("n", "n", function() vim.g.local_repeat_called = true end, { buffer = true })
      _G.local_repeat_mapping = vim.fn.maparg("n", "n", false, true)
    ]])
    result(exec, "/toukyou<CR>", { "開始", "東京", "東京" }, 1)
    eq(true, exec([[return vim.deep_equal(local_repeat_mapping, vim.fn.maparg("n", "n", false, true))]]),
      "buffer-local repeat mapping retained")
    keys(exec, "n")
    eq(true, exec([[return vim.g.local_repeat_called]]), "buffer-local repeat mapping executed")
    exec([[vim.cmd.enew({ bang = true })]])
    buffer(exec, { "開始", "東京" }, 1)
    local pattern = exec([[return vim.fn.getreg("/")]])
    exec([[vim.cmd("echo ''")]])
    request(channel, "nvim_command", "redraw")
    assert(not frames[#frames]:find("/toukyou", 1, true), "previous buffer display still on screen")
    local first = #frames + 1
    eq({ 2, 0 }, keys(exec, "n").cursor, "repeat works in a buffer without the local mapping")
    assert(vim.wait(3000, function()
      local shown = false
      for i = first, #frames do
        assert(not frames[i]:find(pattern:sub(1, 8), 1, true), "expanded expression in the other buffer")
        shown = shown or frames[i]:find("/toukyou", 1, true) ~= nil
      end
      return shown
    end), "missing repeat direction and original in the other buffer")
  end, nil, redraw)
end

function tests.repeat_after_pattern_change_uses_native_search()
  for _, repeat_key in ipairs({ "n", "N" }) do
    local expected, actual
    local lines = { "別", "東京", "開始", "東京", "別" }
    with_editor(function(exec)
      result(exec, "/別<CR>", lines, 3)
      buffer(exec, lines, 3)
      expected = keys(exec, repeat_key)
    end)
    with_editor(function(exec)
      enable(exec)
      result(exec, "/toukyou<CR>", lines, 3)
      exec([[vim.fn.setreg("/", "別")]])
      buffer(exec, lines, 3)
      actual = keys(exec, repeat_key)
    end)
    eq(expected.cursor, actual.cursor, "changed pattern cursor")
    eq(expected.pattern, actual.pattern, "changed pattern register")
    eq(expected.forward, actual.forward, "changed pattern direction")
  end
end

function tests.repeat_pending_display_respects_pattern_change()
  for _, change in ipairs({ "register", "confirm", "only", "same", "replace" }) do
    for _, key in ipairs({ "n", "N" }) do
      local frames, redraw = screen_observer(80, 24)
      with_editor(function(exec, channel, request)
        request(channel, "nvim_ui_attach", 80, 24, { ext_linegrid = true })
        enable(exec)
        buffer(exec, { "別", "東京", "開始", "東京", "東京", "東京", "別", "別" }, 3)
        keys(exec, "/toukyou<CR>")
        exec([[vim.o.shortmess = ""; vim.cmd("echo ''")]])
        request(channel, "nvim_command", "redraw")
        local first = #frames + 1
        local sequence = [[
          local change, key = ...
          local function feed(input)
            vim.api.nvim_feedkeys(vim.keycode(input), "mx", false)
          end
          local expanded = vim.fn.getreg("/")
          feed("n")
          assert(vim.fn.line(".") == 5)
          if change == "confirm" then
            vim.keymap.del("c", "<CR>")
            feed("/別<CR>")
          elseif change ~= "same" then
            vim.fn.setreg("/", "別")
          end
          if change == "replace" then
            vim.api.nvim_win_set_cursor(0, { 5, 0 })
            feed("n")
            vim.fn.setreg("/", expanded)
            vim.api.nvim_win_set_cursor(0, { 5, 0 })
          end
          if change ~= "only" then
            feed(key)
          end
          vim.schedule(function()
            vim.cmd.redraw()
            vim.g.repeat_observed = true
          end)
          return { vim.fn.line("."), vim.v.searchforward, vim.fn.getreg("/") }
        ]]
        local row, forward, pattern = unpack(exec(sequence, change, key))
        assert(vim.wait(3000, function() return exec([[return vim.g.repeat_observed == true]]) end),
          "scheduled redraw did not finish")
        request(channel, "nvim_command", "redraw")
        local output = table.concat(frames, "\n", first)
        eq(1, forward, "stored direction")
        if change == "same" or change == "replace" then
          eq(key == "n" and 6 or 4, row, "latest Migemo motion")
          local prompt = key == "n" and "/toukyou" or "?toukyou"
          local actual
          for i = first, #frames do
            for line in frames[i]:gmatch("[^\n]+") do
              if line:find(prompt, 1, true) then
                actual = line:match("%[%d+/%d+%]") or ""
              end
            end
          end
          local native_frames, native_redraw = screen_observer(80, 24)
          with_editor(function(native, native_channel, rpc)
            rpc(native_channel, "nvim_ui_attach", 80, 24, { ext_linegrid = true })
            buffer(native, { "別", "東京", "開始", "東京", "東京", "東京", "別", "別" }, 3)
            native([[
              vim.fn.setreg("/", ...)
              vim.cmd("silent normal! /" .. "\r")
              vim.o.shortmess = ""
              vim.cmd("echo ''")
            ]], pattern)
            rpc(native_channel, "nvim_command", "redraw")
            local start = #native_frames + 1
            eq(row, native(sequence, change, key)[1], "native final motion")
            assert(vim.wait(3000, function() return native([[return vim.g.repeat_observed == true]]) end))
            local latest = key == "n" and "[4/4]" or "[2/4]"
            local expected
            for i = start, #native_frames do
              expected = native_frames[i]:match("%[%d+/%d+%]") or expected
            end
            eq(latest, expected, "native latest count")
            eq(expected, actual, "latest Migemo display count")
          end, nil, native_redraw)
        else
          eq("別", pattern, "changed expression")
          eq(change == "only" and 5 or key == "N" and 1 or change == "confirm" and 8 or 7, row, "native motion")
          assert(not output:find("toukyou", 1, true), "stale original after changing expression")
          if change ~= "only" then
            local count = key == "N" and "[1/3]" or change == "confirm" and "[3/3]" or "[2/3]"
            assert(output:find(count, 1, true), "missing native count " .. count)
          end
        end
      end, nil, redraw)
    end
  end
end

local function check_repeat_display_after_pattern_change(change_pattern)
  local frames, redraw = screen_observer(80, 24)
  with_editor(function(exec, channel, request)
    request(channel, "nvim_ui_attach", 80, 24, { ext_linegrid = true })
    enable(exec)
    buffer(exec, { "別", "東京", "開始", "東京", "別" }, 3)
    keys(exec, "/toukyou<CR>")
    local before = #frames + 1
    request(channel, "nvim_input", "n")
    assert(vim.wait(3000, function()
      for i = before, #frames do
        if frames[i]:find("/toukyou", 1, true) then
          return true
        end
      end
      return false
    end), "repeat did not display original before changing pattern")
    change_pattern(exec)
    buffer(exec, { "別", "東京", "開始", "東京", "別" }, 3)
    exec([[vim.cmd("echo ''")]])
    request(channel, "nvim_command", "redraw")
    local first = #frames + 1
    request(channel, "nvim_input", "n")
    assert(vim.wait(3000, function()
      return exec([[return vim.fn.line(".")]]) == 5 and #frames >= first
    end), "changed-pattern repeat did not reach the native match")
    for i = first, #frames do
      local line = vim.split(frames[i], "\n", { plain = true })[24]
      assert(not line:find("toukyou", 1, true), "old original appeared after pattern changed")
    end
  end, nil, redraw)
end

function tests.repeat_after_pattern_change_does_not_display_old_original()
  check_repeat_display_after_pattern_change(function(exec)
    exec([[vim.fn.setreg("/", "別")]])
  end)
end

function tests.repeat_after_native_confirmation_does_not_display_old_original()
  check_repeat_display_after_pattern_change(function(exec)
    exec([[vim.keymap.del("c", "<CR>")]])
    eq("別", keys(exec, "/別<CR>").pattern, "native confirmation changed pattern")
  end)
end

function tests.repeat_displays_latest_original_after_another_search()
  local frames, redraw = screen_observer(80, 24)
  with_editor(function(exec, channel, request)
    request(channel, "nvim_ui_attach", 80, 24, { ext_linegrid = true })
    enable(exec)
    buffer(exec, { "東京", "記?号", "記?号", "開始", "記?号", "東京", "東京" }, 4)
    keys(exec, "/toukyou<CR>")
    exec([[vim.cmd("echo ''")]])
    request(channel, "nvim_command", "redraw")
    local first_repeat = #frames + 1
    request(channel, "nvim_input", "n")
    assert(vim.wait(3000, function()
      for i = first_repeat, #frames do
        if frames[i]:find("/toukyou", 1, true) then
          return true
        end
      end
      return false
    end), "first repeat did not display original")
    keys(exec, "?kana<CR>")
    local first = #frames + 1
    request(channel, "nvim_input", "n")
    assert(vim.wait(3000, function()
      for i = first, #frames do
        if frames[i]:find("?kana", 1, true) then
          return true
        end
      end
      return false
    end), "repeat did not display latest original")
    assert(not frames[#frames]:find("toukyou", 1, true), "repeat retained old original")
  end, nil, redraw)
end

function tests.repeat_preserves_settings_without_existing_mapping()
  with_editor(function(exec)
    enable(exec)
    exec([[
      vim.o.ignorecase = true
      vim.o.smartcase = true
      vim.o.wrapscan = true
      vim.o.shortmess = "S"
      _G.repeat_settings = { vim.o.ignorecase, vim.o.smartcase, vim.o.wrapscan, vim.o.shortmess }
    ]])
    result(exec, "/toukyou<CR>", { "東京", "開始", "東京", "東京" }, 2)
    keys(exec, "n")
    eq(true, exec([[
      return vim.deep_equal(repeat_settings, { vim.o.ignorecase, vim.o.smartcase, vim.o.wrapscan, vim.o.shortmess })
    ]]), "repeat settings retained")
  end)
end

local function compare_repeat_modes(scenario)
  local lines = { "東京", "東京", "東京", "東京", "開始", "東京", "東京", "東京", "東京" }
  for _, direction in ipairs({ "/", "?" }) do
    for _, repeat_key in ipairs({ "n", "N" }) do
      for _, count in ipairs({ "", "3" }) do
        for _, mode in ipairs({ "", "v", "d" }) do
          local pattern, actual
          local function repeat_search(exec)
            if scenario == "missing" then
              buffer(exec, { "候補なし" }, 1)
            elseif scenario == "wrap" then
              local forward = (direction == "/") == (repeat_key == "n")
              exec([[vim.o.wrapscan = true]])
              buffer(exec, lines, forward and #lines or 1)
            end
            keys(exec, mode .. count .. repeat_key)
          end
          local function snapshot(exec)
            return exec([[
              local entries = {}
              for i = 1, vim.fn.histnr("search") do
                entries[i] = vim.fn.histget("search", i)
              end
              return {
                cursor = vim.api.nvim_win_get_cursor(0),
                lines = vim.api.nvim_buf_get_lines(0, 0, -1, false),
                visual = vim.fn.getpos("v"),
                mode = vim.fn.mode(),
                forward = vim.v.searchforward,
                pattern = vim.fn.getreg("/"),
                history = entries,
              }
            ]])
          end
          with_editor(function(exec)
            enable(exec)
            pattern = result(exec, direction .. "toukyou<CR>", lines, 5).pattern
            repeat_search(exec)
            actual = snapshot(exec)
          end)
          with_editor(function(exec)
            result(exec, direction .. pattern .. "<CR>", lines, 5)
            repeat_search(exec)
            eq(snapshot(exec), actual, direction .. mode .. count .. repeat_key .. " native comparison")
          end)
        end
      end
    end
  end
end

function tests.repeat_modes_and_counts_match_native_search()
  compare_repeat_modes("match")
end

function tests.repeat_modes_and_counts_match_native_search_at_wrap()
  compare_repeat_modes("wrap")
end

function tests.repeat_modes_and_counts_match_native_search_without_match()
  compare_repeat_modes("missing")
end

function tests.search_repeats_use_native_state()
  for _, direction in ipairs({ "/", "?" }) do
    for _, keys_after in ipairs({ "n", "N", "/<CR>", "?<CR>" }) do
      local lines = { "東京", "中間", "東京", "開始", "東京", "中間", "東京" }
      local initial = { direction == "/" and 5 or 3, 0 }
      local pattern, actual
      with_editor(function(exec)
        enable(exec)
        local found = result(exec, direction .. "toukyou<CR>", lines, 4)
        eq(initial, found.cursor, "initial Migemo search")
        pattern = found.pattern
        actual = keys(exec, keys_after)
      end)
      with_editor(function(exec)
        eq(initial, result(exec, direction .. pattern .. "<CR>", lines, 4).cursor, "standard seed search")
        eq(keys(exec, keys_after), actual, direction .. " then " .. keys_after .. ": search after Converted")
      end)
    end
  end
end

function tests.word_search_stays_native()
  for _, input in ipairs({ "*", "#" }) do
    compare(input, { "word", "word", "word" }, 2)
  end
end

local function check_failure(scenario)
  local lines = { "toukyou", "東京", "開始", "東京", "toukyou" }
  for _, direction in ipairs({ "/", "?" }) do
    local standard
    with_editor(function(exec)
      standard = result(exec, direction .. "toukyou<CR>", lines, 3)
    end)
    with_editor(function(exec)
      enable(exec, scenario)
      local actual = result(exec, direction .. "toukyou<CR>", lines, 3)
      assert(exec([[return vim.wait(3000, function() return #test_notices > 0 end)]]),
        scenario .. ": no failure notification")
      actual.notices = {}
      eq(standard, actual, scenario .. ": Original confirmed by standard search")
    end)
  end
end

function tests.failure_preserves_standard_abbreviation()
  for _, scenario in ipairs({ "missing-binary", "missing-dictionary", "rpc-error" }) do
    for _, enabled in ipairs({ false, true }) do
      with_editor(function(exec, channel)
        if enabled then
          enable(exec, scenario)
        end
        exec([[vim.cmd("cabbrev toukyou 通常")]])
        buffer(exec, { "開始", "通常", "toukyou", "東京" }, 1)
        eq({ { 2, 0 }, "", 0 }, typed_confirm(exec, channel, "/toukyou"), scenario)
        eq("通常", exec([[return vim.fn.getreg("/")]]), "expanded original")
        if enabled then
          assert(exec([[return vim.wait(3000, function() return #test_notices > 0 end)]]), scenario)
          eq({ { "request", "toukyou", "toukyou" }, { "confirm", "通常" } },
            exec([[return test_requests]]), "failed request then standard confirmation")
        end
      end)
    end
  end
end

function tests.start_failure_confirms_original()
  check_failure("missing-binary")
end

function tests.dictionary_failure_confirms_original()
  check_failure("missing-dictionary")
end

function tests.rpc_failure_confirms_original()
  check_failure("rpc-error")
end

function tests.search_preserves_leading_and_trailing_case_modifiers_in_both_directions()
  for _, direction in ipairs({ "/", "?" }) do
    with_editor(function(exec)
      enable(exec)
      local lines = { "toukyou", "東京", "開始", "東京", "toukyou" }
      local leading = result(exec, direction .. [[\ctoukyou<CR>]], lines, 3)
      eq({ direction == "/" and 4 or 2, 0 }, leading.cursor, "leading modifier selects the Japanese match")
      eq([[\ctoukyou]], leading.confirmed, "command line retains original input")
      assert(leading.pattern ~= [[\ctoukyou]] and leading.pattern ~= "", "expected a converted expression")
      eq({ leading.pattern, "" }, { leading.history, leading.error }, "converted search state")
      local trailing = result(exec, direction .. [[toukyou\c<CR>]], lines, 3)
      eq({ direction == "/" and 5 or 1, 0 }, trailing.cursor, "trailing modifier selects the literal match")
      eq({ [[toukyou\c]], [[toukyou\c]], [[toukyou\c]], "" },
        { trailing.confirmed, trailing.history, trailing.pattern, trailing.error }, "unconverted search state")
      eq({}, trailing.notices, "neither search reports an error")
    end)
  end
end

local function send_jump_keys(channel, input)
  eq(#input, vim.rpcrequest(channel, "nvim_input", input), "queued input " .. input)
end

local function jump_position(exec)
  return exec([[return { vim.api.nvim_get_current_win(), vim.api.nvim_win_get_cursor(0) }]])
end

local function jump_screen_row(exec, win, row)
  return exec([[
    local win, row = ...
    local pos = vim.fn.screenpos(win, row, 1)
    assert(pos.row > 0, "fixture line is not on screen")
    local text, attrs = {}, {}
    local last = math.min(vim.o.columns, vim.fn.win_screenpos(win)[2] + vim.api.nvim_win_get_width(win) - 1)
    for col = pos.col, last do
      text[#text + 1] = vim.fn.screenstring(pos.row, col)
      attrs[#attrs + 1] = vim.fn.screenattr(pos.row, col)
    end
    return { table.concat(text), attrs }
  ]], win, row)
end

local function jump_cell(exec, win, row, col)
  return exec([[
    local pos = vim.fn.screenpos(...)
    return { vim.fn.screenstring(pos.row, pos.col), vim.fn.screenattr(pos.row, pos.col) }
  ]], win, row, col)
end

local function wait_jump_display(check, label)
  assert(vim.wait(1500, check), label)
end

local function jump_label(exec, win, row, label)
  return jump_screen_row(exec, win, row)[1]:find(label, 1, true) ~= nil
end

local function start_jump(exec, channel, entry, mode, prefix)
  if type(entry) == "string" then
    local command = entry:match("^%S+")
    eq(2, exec([[return vim.fn.exists(":" .. (...))]], command), command .. " is registered")
  else
    eq("function", exec([[return type(require("goda_migemo").jump)]]), "public Lua jump")
  end
  exec([[
    local entry, mode = ...
    _G.test_jump_outcome = nil
    vim.keymap.set(mode, "<F6>", function()
      local ok, err = pcall(function()
        if type(entry) == "string" then
          vim.cmd(entry)
        else
          require("goda_migemo").jump(entry)
        end
      end)
      _G.test_jump_outcome = { ok, ok and "" or tostring(err) }
    end)
    vim.cmd.redraw()
  ]], entry, mode or "n")
  send_jump_keys(channel, (prefix or "") .. "<F6>")
  return function(input)
    send_jump_keys(channel, input)
    local outcome
    wait_jump_display(function()
      outcome = exec([[return test_jump_outcome]])
      return outcome ~= nil and outcome ~= vim.NIL
    end, "jump did not finish after " .. input)
    eq({ true, "" }, outcome, "jump completion")
  end
end

local function wait_label(exec, win, row, label)
  if not vim.wait(1500, function() return jump_label(exec, win, row, label) end) then
    error(("label %s did not appear on line %d; rendered %q; notices %s; outcome %s"):format(
      label, row, jump_screen_row(exec, win, row)[1], vim.inspect(exec([[return test_notices]])),
      vim.inspect(exec([[return test_jump_outcome]]))))
  end
end

function tests.jump_commands_and_lua_options_use_initial_input()
  with_editor(function(exec, channel)
    exec([[vim.keymap.set("c", "<CR>", "<CR>")]])
    enable(exec)
    buffer(exec, { "toukyou", "前東京後" }, 1)
    exec([[vim.fn.setreg("z", "toukyou")]])
    local win = jump_position(exec)[1]
    local finish = start_jump(exec, channel, "GodaMigemoJump")
    wait_jump_display(function() return command_line_display(exec) ~= "" end, "empty jump did not open")
    assert(not command_line_display(exec):find("toukyou", 1, true), "no argument should start with empty input")
    send_jump_keys(channel, "toukyou")
    wait_label(exec, win, 2, "J")
    finish("<Esc>")
    for _, entry in ipairs({
      "GodaMigemoJump toukyou", "GodaMigemoJumpReg z", "GodaMigemoJumpExpand <cword>",
      "GodaMigemoJumpRepeat", { input = "toukyou" }, { input = { reg = "z" } },
      { input = { expand = "<cword>" } }, { do_repeat = true },
    }) do
      finish = start_jump(exec, channel, entry)
      wait_label(exec, win, 2, "J")
      assert(command_line_display(exec):find("toukyou", 1, true), "prompt did not show the original input")
      finish("<Esc>")
    end
  end)
end

function tests.jump_repeat_reconverts_search_register_input_against_the_new_buffer()
  with_editor(function(exec, channel)
    enable(exec)
    buffer(exec, { "開始", "あん", "中間" }, 1)
    exec([[vim.fn.histadd("search", "previous"); vim.fn.setreg("/", "an")]])
    local win = jump_position(exec)[1]
    local finish = start_jump(exec, channel, "GodaMigemoJumpReg /")
    wait_label(exec, win, 2, "J")
    finish("J")
    eq({ win, { 2, 0 } }, jump_position(exec), "register input selected the first match")
    buffer(exec, { "開始", "中間", "前あん後" }, 1)
    finish = start_jump(exec, channel, "GodaMigemoJumpRepeat")
    wait_label(exec, win, 3, "J")
    assert(command_line_display(exec):find("an", 1, true), "repeat did not show the raw input")
    finish("<CR>")
    eq({ win, { 3, 3 } }, jump_position(exec), "repeat selected a position in the updated buffer")
    local events = exec([[return test_requests]])
    eq({ "request", "response", "request", "response" },
      vim.tbl_map(function(event) return event[1] end, events), "repeat converted again")
    eq({ "an", "an" }, { events[1][3], events[3][3] }, "repeat requested the same raw input")
    assert(events[2][3] ~= "an", "fixture must generate an expression different from the raw input")
    eq({ "previous", "an" }, exec([[return { vim.fn.histget("search", -1), vim.fn.getreg("/") }]]),
      "jump from the search register does not change either search value")
  end)
end

function tests.jump_leading_modifiers_select_japanese_match_at_byte_start()
  with_editor(function(exec, channel)
    enable(exec)
    buffer(exec, { "開始", "前東京後" }, 1)
    local win = jump_position(exec)[1]
    local finish = start_jump(exec, channel, { input = [[\C\Vtoukyou]], debug = false })
    wait_label(exec, win, 2, "J")
    finish("<CR>")
    eq({ win, { 2, 3 } }, jump_position(exec), "default best key moves to the match's first byte")
  end)
end

function tests.jump_debug_output_is_opt_in()
  with_editor(function(exec, channel)
    enable(exec)
    buffer(exec, { "開始", "東京" }, 1)
    local win = jump_position(exec)[1]
    local function rendered(opts)
      opts.input = "toukyou"
      local finish = start_jump(exec, channel, opts)
      wait_label(exec, win, 2, "J")
      local row = jump_screen_row(exec, win, 2)
      finish("<Esc>")
      return row
    end
    local default = rendered({})
    eq(default, rendered({ debug = false }), "debug is disabled by default")
    assert(not vim.deep_equal(default, rendered({ debug = true })), "debug output was not enabled")
  end)
end

function tests.jump_excluded_modifiers_use_the_entire_input_for_fuzzy()
  for _, input in ipairs({ [[toukyou\c]], [[\v\mtoukyou]], [[\c\Ctoukyou]], "toukyou\\" }) do
    with_editor(function(exec, channel)
      enable(exec)
      buffer(exec, { "開始", "東京", "toukyou", "前" .. input }, 1)
      local origin = jump_position(exec)
      local japanese = jump_screen_row(exec, origin[1], 2)
      local stripped = jump_screen_row(exec, origin[1], 3)
      local finish = start_jump(exec, channel, { input = input })
      wait_label(exec, origin[1], 4, "J")
      eq(japanese, jump_screen_row(exec, origin[1], 2), "excluded input did not decorate the Japanese match")
      eq(stripped, jump_screen_row(exec, origin[1], 3), "excluded input did not match without its modifiers")
      eq({}, exec([[return test_requests]]), "excluded input did not request conversion")
      eq({}, exec([[return test_notices]]), "excluded input did not notify")
      finish("J")
      eq({ origin[1], { 4, 3 } }, jump_position(exec), "selected the entire unconverted input")
    end)
  end
end

function tests.jump_does_not_join_regex_matches_across_lines()
  with_editor(function(exec, channel)
    enable(exec)
    exec([=[
      local request = vim.fn["goda#request"]
      vim.fn["goda#request"] = function(plugin, method, ...)
        local response = request(plugin, method, ...)
        if method == "query" then
          return [[\%(東京\|東\n京\)]]
        end
        return response
      end
    ]=])
    buffer(exec, { "開始", "前東", "京後", "前東京後" }, 1)
    eq({ 2, 4 }, exec([[return vim.fn.searchpos("東\\n京", "nW")]]), "fixture contains a whole-buffer match")
    local origin = jump_position(exec)
    local before_left = jump_screen_row(exec, origin[1], 2)
    local before_right = jump_screen_row(exec, origin[1], 3)
    local finish = start_jump(exec, channel, "GodaMigemoJump toukyou")
    wait_label(exec, origin[1], 4, "J")
    eq(before_left, jump_screen_row(exec, origin[1], 2), "no candidate at the end of the first line")
    eq(before_right, jump_screen_row(exec, origin[1], 3), "no candidate at the start of the second line")
    finish("J")
    eq({ origin[1], { 4, 3 } }, jump_position(exec), "same-line match was selectable")
  end)
end

local function search_state(exec)
  return exec([[
    local entries = {}
    for i = 1, vim.fn.histnr("search") do
      entries[i] = vim.fn.histget("search", i)
    end
    return { entries, vim.fn.getreg("/") }
  ]])
end

function tests.jump_edit_replaces_display_and_selection_in_the_same_session()
  for _, restore in ipairs({ false, true }) do
    with_editor(function(exec, channel)
      enable(exec)
      buffer(exec, { "開始", "東京", "", "toukyou." }, 1)
      exec([[vim.fn.histadd("search", "older"); vim.fn.histadd("search", "newer"); vim.fn.setreg("/", "saved")]])
      local original_search = search_state(exec)
      local origin = jump_position(exec)
      local win = origin[1]
      local japanese = jump_screen_row(exec, win, 2)
      local roman = jump_screen_row(exec, win, 4)
      local kyou = jump_cell(exec, win, 2, 4)
      local finish = start_jump(exec, channel, "GodaMigemoJump toukyou")
      wait_label(exec, win, 2, "J")
      local match = jump_cell(exec, win, 2, 4)
      eq("京", match[1], "Migemo match cell not covered by the label")
      assert(kyou[2] ~= match[2], "Migemo match was not highlighted")
      eq(origin, jump_position(exec), "origin during Migemo editing")
      eq(original_search, search_state(exec), "search state during Migemo editing")

      send_jump_keys(channel, ".")
      wait_label(exec, win, 4, "J")
      eq(japanese, jump_screen_row(exec, win, 2), "obsolete Migemo label and highlighting were removed")
      eq(origin, jump_position(exec), "origin during fuzzy editing")
      eq(original_search, search_state(exec), "search state during fuzzy editing")

      if restore then
        send_jump_keys(channel, "<BS>")
        wait_label(exec, win, 2, "J")
        send_jump_keys(channel, "<C-u>")
        wait_jump_display(function()
          return vim.deep_equal(japanese, jump_screen_row(exec, win, 2))
            and vim.deep_equal(roman, jump_screen_row(exec, win, 4))
            and not command_line_display(exec):find("toukyou", 1, true)
        end, "clear did not remove the input and both candidate displays")
        send_jump_keys(channel, "toukyou")
        wait_label(exec, win, 2, "J")
        finish("<Esc>")
        eq(origin, jump_position(exec), "origin after Escape")
      else
        finish("J")
        eq({ win, { 4, 0 } }, jump_position(exec), "J selected the newly displayed fuzzy candidate")
      end
      eq(japanese, jump_screen_row(exec, win, 2), "Japanese line restored at termination")
      eq(roman, jump_screen_row(exec, win, 4), "Roman line restored at termination")
      eq("", command_line_display(exec), "prompt cleared at termination")
      eq(original_search, search_state(exec), "terminal search state")
      if not restore then
        exec([[vim.api.nvim_win_set_cursor(0, {1, 0})]])
        finish = start_jump(exec, channel, "GodaMigemoJumpRepeat")
        wait_label(exec, win, 4, "J")
        assert(command_line_display(exec):find("toukyou.", 1, true), "repeat did not restore the edited input")
        eq(japanese, jump_screen_row(exec, win, 2), "repeat did not restore the obsolete Migemo candidate")
        finish("J")
        eq({ win, { 4, 0 } }, jump_position(exec), "repeat selected the fuzzy candidate")
      end
    end)
  end
end

function tests.jump_scores_multibyte_gaps_before_selecting_the_best()
  with_editor(function(exec, channel)
    enable(exec)
    local win = jump_position(exec)[1]
    for _, case in ipairs({ { "f・b", 2 }, { "f_b", 1 } }) do
      buffer(exec, { case[1], "foo_bar", "", "", "origin" }, 5)
      local finish = start_jump(exec, channel, "GodaMigemoJump fb")
      wait_label(exec, win, case[2], "J")
      finish("<CR>")
      eq({ win, { case[2], 0 } }, jump_position(exec), "best candidate after proximity adjustment")
    end
  end)
end

function tests.jump_respects_window_local_folds()
  for _, case in ipairs({ { "toukyou", "東京" }, { "fb", "fb" } }) do
    with_editor(function(exec, channel)
      enable(exec)
      buffer(exec, { "origin", "", case[2], "", "" }, 1)
      local origin = jump_position(exec)
      local other = exec([[
        vim.cmd("split")
        local other = vim.api.nvim_get_current_win()
        vim.cmd("2,4fold")
        vim.cmd("2foldopen")
        vim.api.nvim_set_current_win(...)
        vim.cmd("2,4fold")
        return other
      ]], origin[1])
      local finish = start_jump(exec, channel, { input = case[1] })
      wait_label(exec, other, 3, "J")
      finish("J")
      eq({ other, { 3, 0 } }, jump_position(exec), "only the open window offers a folded match")
      exec([[
        vim.cmd("2foldclose")
        vim.api.nvim_set_current_win(...)
      ]], origin[1])
      finish = start_jump(exec, channel, { input = case[1] })
      wait_jump_display(function() return command_line_display(exec):find(case[1], 1, true) end,
        "jump with closed folds did not start")
      send_jump_keys(channel, "<CR>.")
      wait_jump_display(function() return command_line_display(exec):find(case[1] .. ".", 1, true) end,
        "Enter selected a folded match")
      finish("<Esc>")
      eq(origin, jump_position(exec), "closed folds exclude their interior")
      exec([[vim.cmd("2foldopen")]])
      finish = start_jump(exec, channel, { input = case[1], multi_window = false })
      wait_label(exec, origin[1], 3, "J")
      finish("J")
      eq({ origin[1], { 3, 0 } }, jump_position(exec), "opening the fold restores the match")
    end)
  end
end

function tests.jump_includes_partially_displayed_wrapped_lines()
  for _, case in ipairs({ { "toukyou", "東京" }, { "fb", "fb" } }) do
    with_editor(function(exec, channel)
      enable(exec)
      buffer(exec, { "origin", "", "", case[2] .. ("z"):rep(240), "" }, 1)
      local win = exec([[
        vim.o.display = "lastline"
        vim.cmd("split")
        vim.wo.wrap = true
        vim.api.nvim_win_set_height(0, 3)
        return vim.api.nvim_get_current_win()
      ]])
      local opts = { input = case[1], multi_window = false }
      local finish = start_jump(exec, channel, opts)
      wait_jump_display(function() return command_line_display(exec):find(case[1], 1, true) end,
        "jump with offscreen line did not start")
      eq(0, exec([[return vim.fn.screenpos(0, 4, 1).row]]), "wrapped line is completely offscreen")
      send_jump_keys(channel, "<CR>.")
      wait_jump_display(function() return command_line_display(exec):find(case[1] .. ".", 1, true) end,
        "Enter selected a wholly offscreen line")
      finish("<Esc>")
      eq({ win, { 1, 0 } }, jump_position(exec), "offscreen line was not selected")
      exec([[vim.api.nvim_win_set_height(0, 4); vim.cmd.redraw({bang = true})]])
      eq(3, exec([[return vim.fn.getwininfo(vim.api.nvim_get_current_win())[1].botline]]),
        "wrapped line is not fully displayed")
      eq(vim.fn.strcharpart(case[2], 0, 1), jump_cell(exec, win, 4, 1)[1], "partially visible match")
      finish = start_jump(exec, channel, opts)
      wait_label(exec, win, 4, "J")
      finish("J")
      eq({ win, { 4, 0 } }, jump_position(exec), "partially visible line selected")
    end)
  end
end

function tests.jump_labels_only_displayable_candidates()
  for _, case in ipairs({ { "toukyou", "東京" }, { "fb", "fb" } }) do
    with_editor(function(exec, channel)
      enable(exec)
      local prefix = (" "):rep(30)
      buffer(exec, { "origin", prefix .. case[2], "", case[2] }, 1)
      local win = exec([[
        vim.cmd("vsplit")
        vim.wo.wrap = false
        vim.api.nvim_win_set_width(0, 40)
        return vim.api.nvim_get_current_win()
      ]])
      local opts = { input = case[1], accept_keys = "XY", multi_window = false }
      local finish = start_jump(exec, channel, opts)
      wait_label(exec, win, 2, "X")
      wait_label(exec, win, 4, "Y")
      finish("X")
      eq({ win, { 2, #prefix } }, jump_position(exec), "visible first label selected")
      exec([[
        vim.api.nvim_win_set_cursor(0, {1, 0})
        vim.cmd("normal! 0")
        vim.api.nvim_win_set_width(0, 20)
      ]])
      finish = start_jump(exec, channel, opts)
      wait_label(exec, win, 4, "X")
      assert(not jump_label(exec, win, 4, "Y"), "second label must not be displayed")
      send_jump_keys(channel, "Y")
      wait_jump_display(function() return command_line_display(exec):find(case[1] .. "Y", 1, true) end,
        "undisplayed label key did not edit the input")
      eq({ win, { 1, 0 } }, jump_position(exec), "undisplayed label did not select")
      finish("<Esc>")
      finish = start_jump(exec, channel, opts)
      wait_label(exec, win, 4, "X")
      finish("X")
      eq({ win, { 4, 0 } }, jump_position(exec), "first label goes to the next visible candidate")
      exec([[vim.api.nvim_win_set_cursor(0, {1, 0})]])
      finish = start_jump(exec, channel, opts)
      wait_label(exec, win, 4, "X")
      finish("<CR>")
      eq({ win, { 2, #prefix } }, jump_position(exec), "Enter still selects the highest ranked candidate")
      buffer(exec, { "origin", prefix .. case[2] }, 1)
      exec([[vim.cmd("normal! 0")]])
      finish = start_jump(exec, channel, opts)
      wait_jump_display(function() return command_line_display(exec):find(case[1], 1, true) end,
        "jump with an offscreen match did not start")
      send_jump_keys(channel, "X")
      wait_jump_display(function() return command_line_display(exec):find(case[1] .. "X", 1, true) end,
        "first label was assigned to an offscreen match")
      finish("<Esc>")
      eq({ win, { 1, 0 } }, jump_position(exec), "offscreen label did not select")
      local other = exec([[
        for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
          if win ~= vim.api.nvim_get_current_win() then
            vim.wo[win].wrap = false
            return win
          end
        end
      ]])
      opts.multi_window = true
      finish = start_jump(exec, channel, opts)
      wait_label(exec, other, 2, "X")
      assert(not jump_label(exec, other, 2, "Y"), "the same position has only one label")
      finish("X")
      eq({ other, { 2, #prefix } }, jump_position(exec), "label selects the window where it is visible")
    end)
  end
end

function tests.jump_labels_respect_closed_fold_display()
  for _, case in ipairs({ { "fb", "fb" }, { "toukyou", "東京" } }) do
    with_editor(function(exec, channel)
      enable(exec)
      buffer(exec, { "origin", (" "):rep(30) .. case[2], "", "" }, 1)
      local other = jump_position(exec)[1]
      local win = exec([[
        vim.cmd("vsplit")
        vim.wo.wrap = false
        vim.api.nvim_win_set_width(0, 20)
        vim.cmd("2,4fold")
        return vim.api.nvim_get_current_win()
      ]])
      local opts = { input = case[1], accept_keys = "XY", multi_window = false }
      for _, command in ipairs({ "2foldopen", "2foldclose" }) do
        exec([[vim.cmd(...)]], command)
        local finish = start_jump(exec, channel, opts)
        wait_jump_display(function() return command_line_display(exec):find(case[1], 1, true) end,
          "jump did not start")
        assert(not jump_label(exec, win, 2, "X"), "no label for hidden text")
        send_jump_keys(channel, "X")
        wait_jump_display(function() return command_line_display(exec):find(case[1] .. "X", 1, true) end,
          "hidden label key did not edit")
        finish("<Esc>")
        eq({ win, { 1, 0 } }, jump_position(exec), "hidden label did not move")
      end
      exec([[vim.api.nvim_win_set_width(0, 40)]])
      local finish = start_jump(exec, channel, opts)
      wait_jump_display(function() return command_line_display(exec):find(case[1], 1, true) end, "jump did not start")
      assert(not jump_label(exec, win, 2, "X"), "fold summary does not expose the match")
      finish("<CR>")
      eq({ win, { 2, 30 } }, jump_position(exec), "best key still selects the folded match")
      exec([[
        vim.api.nvim_win_set_cursor(0, {1, 0})
        vim.wo.foldtext = ""
      ]])
      finish = start_jump(exec, channel, opts)
      wait_label(exec, win, 2, "X")
      finish("X")
      eq({ win, { 2, 30 } }, jump_position(exec), "empty foldtext displays the original match")
      exec([[
        vim.api.nvim_win_set_cursor(0, {1, 0})
        vim.api.nvim_win_set_width(0, 20)
      ]])
      opts.multi_window = true
      finish = start_jump(exec, channel, opts)
      wait_label(exec, other, 2, "X")
      assert(not jump_label(exec, win, 2, "X"), "only the visible window has a label")
      finish("X")
      eq({ other, { 2, 30 } }, jump_position(exec), "label selects the visible window")
      exec([[
        vim.api.nvim_win_set_cursor(0, {1, 0})
        vim.cmd("2,4fold")
        vim.api.nvim_set_current_win(...)
      ]], win)
      finish = start_jump(exec, channel, opts)
      wait_jump_display(function() return command_line_display(exec):find(case[1], 1, true) end, "jump did not start")
      assert(not jump_label(exec, win, 2, "X") and not jump_label(exec, other, 2, "X"),
        "neither window displays the match")
      send_jump_keys(channel, "X")
      wait_jump_display(function() return command_line_display(exec):find(case[1] .. "X", 1, true) end,
        "invisible alternatives must not register a label")
      finish("<Esc>")
      eq({ win, { 1, 0 } }, jump_position(exec), "no hidden alternative selected")
    end)
  end
end

function tests.jump_keeps_near_zero_fuzzy_hit_in_another_window()
  with_editor(function(exec, channel)
    enable(exec)
    buffer(exec, { "origin", "" }, 1)
    local origin = jump_position(exec)
    local other = exec([[
      vim.cmd("belowright new")
      local win = vim.api.nvim_get_current_win()
      vim.api.nvim_buf_set_lines(0, 0, -1, false, { "", "f東京01bar" })
      vim.api.nvim_set_current_win(...)
      return win
    ]], origin[1])
    local finish = start_jump(exec, channel, { input = "fb", accept_keys = "XY" })
    wait_label(exec, other, 2, "X")
    finish("X")
    eq({ other, { 2, 0 } }, jump_position(exec), "positive score survived filtering")
    exec([[
      vim.api.nvim_buf_set_lines(0, 1, 2, false, { "f東京012bar" })
      vim.api.nvim_set_current_win(...)
    ]], origin[1])
    finish = start_jump(exec, channel, { input = "fb", accept_keys = "XY" })
    wait_jump_display(function() return command_line_display(exec):find("fb", 1, true) end, "jump did not start")
    send_jump_keys(channel, "X")
    wait_jump_display(function() return command_line_display(exec):find("fbX", 1, true) end, "negative score survived")
    finish("<Esc>")
    eq(origin, jump_position(exec), "excluded candidate did not move")
  end)
end

function tests.jump_selects_nonconsecutive_japanese_fuzzy_match()
  with_editor(function(exec, channel)
    enable(exec)
    local win = jump_position(exec)[1]
    for _, case in ipairs({ { "関東から京都", 3 }, { "東から京都", 0 } }) do
      buffer(exec, { "開始", case[1] }, 1)
      local finish = start_jump(exec, channel, { input = "東京", accept_keys = "XY" })
      wait_label(exec, win, 2, "X")
      finish("X")
      eq({ win, { 2, case[2] } }, jump_position(exec), "jump reached the first matched character")
    end
  end)
end

function tests.jump_restores_japanese_fuzzy_match_start()
  with_editor(function(exec, channel)
    enable(exec)
    local win = jump_position(exec)[1]
    for _, case in ipairs({
      { "東/JR東京", 0 },
      { "西/JR東京", 6 },
      { "東JR東京", 0 },
      { "西JR東京", 5 },
    }) do
      buffer(exec, { "開始", case[1] }, 1)
      local finish = start_jump(exec, channel, { input = "東京", accept_keys = "XY" })
      wait_label(exec, win, 2, "X")
      finish("X")
      eq({ win, { 2, case[2] } }, jump_position(exec), case[1] .. " label destination")
    end
  end)
end

function tests.jump_restores_japanese_fuzzy_start_after_earlier_match()
  with_editor(function(exec, channel)
    enable(exec)
    buffer(exec, { "開始", "f東123_ff東x" }, 1)
    local win = jump_position(exec)[1]
    local finish = start_jump(exec, channel, { input = "f東x", accept_keys = "XY" })
    wait_label(exec, win, 2, "X")
    finish("X")
    eq({ win, { 2, 9 } }, jump_position(exec), "label destination after earlier match")
  end)
end

function tests.jump_ranks_restored_japanese_fuzzy_start()
  with_editor(function(exec, channel)
    enable(exec)
    local win = jump_position(exec)[1]
    for _, case in ipairs({ { 0, 2 }, { 3, 1 } }) do
      buffer(exec, { "東JR東京", "東京" }, 1)
      exec("vim.api.nvim_win_set_cursor(0, { 1, ... })", case[1])
      local finish = start_jump(exec, channel, { input = "東京", accept_keys = "XY" })
      wait_label(exec, win, 2, case[1] == 0 and "X" or "Y")
      finish("<CR>")
      eq({ win, { case[2], 0 } }, jump_position(exec), "best destination from column " .. case[1])
    end
  end)
end

function tests.jump_preserves_fuzzy_line_end_ranking_and_match_start()
  with_editor(function(exec, channel)
    enable(exec)
    local win = jump_position(exec)[1]
    for _, case in ipairs({
      { "東", { "開始", "JR東日本", "JR東" }, 2 },
      { "fb", { "開始", "ffb" }, 0 },
    }) do
      buffer(exec, case[2], 1)
      local finish = start_jump(exec, channel, { input = case[1] })
      wait_label(exec, win, 2, "J")
      finish("<CR>")
      eq({ win, { 2, case[3] } }, jump_position(exec), "reference fuzzy destination")
    end
  end)
end

function tests.jump_respects_cmdheight_configuration()
  with_editor(function(exec, channel)
    enable(exec)
    buffer(exec, { "origin", "fb" }, 1)
    exec([[
      local getcharstr = vim.fn.getcharstr
      _G.test_jump_reads = 0
      vim.fn.getcharstr = function(...)
        test_jump_reads = test_jump_reads + 1
        return getcharstr(...)
      end
    ]])
    local win = jump_position(exec)[1]
    for index, case in ipairs({
      { 0, false, 0, "<Esc>" }, { 0, true, 1, "J" }, { 0, nil, 1, "<Esc>" }, { 2, nil, 2, "J" },
    }) do
      exec([[
        vim.o.cmdheight = ...
        vim.api.nvim_win_set_cursor(0, {1, 0})
      ]], case[1])
      local finish = start_jump(exec, channel, { input = "fb", increase_cmd_height_if_zero = case[2] })
      wait_jump_display(function() return exec([[return test_jump_reads]]) == index end, "not waiting for input")
      eq(case[3], exec([[return vim.o.cmdheight]]), "command height during input")
      finish(case[4])
      eq(case[1], exec([[return vim.o.cmdheight]]), "command height after input")
      eq({ win, { case[4] == "J" and 2 or 1, 0 } }, jump_position(exec), "jump or cancel")
    end
  end)
end

function tests.jump_edits_utf8_and_continues_without_candidates()
  with_editor(function(exec, channel)
    enable(exec)
    exec([[
      local getcharstr = vim.fn.getcharstr
      _G.test_jump_reads = 0
      vim.fn.getcharstr = function(...)
        test_jump_reads = test_jump_reads + 1
        return getcharstr(...)
      end
    ]])
    buffer(exec, { "開始", "前東京後" }, 1)
    local origin = jump_position(exec)
    local before = jump_screen_row(exec, origin[1], 2)
    local finish = start_jump(exec, channel, { input = "な" })
    local function prompt_has(input)
      wait_jump_display(function()
        return command_line_display(exec):find(input, 1, true) ~= nil
      end, "prompt did not show " .. input)
    end
    prompt_has("な")
    eq(before, jump_screen_row(exec, origin[1], 2), "no candidate for unrelated input")
    eq(origin, jump_position(exec), "origin without candidates")
    send_jump_keys(channel, "<C-h>")
    wait_jump_display(function() return not command_line_display(exec):find("な", 1, true) end, "input did not clear")
    send_jump_keys(channel, "<BS>東")
    prompt_has("東")
    wait_label(exec, origin[1], 2, "J")
    send_jump_keys(channel, "京")
    prompt_has("東京")
    local reads = exec([[return test_jump_reads]])
    local prompt = command_line_display(exec)
    local candidate = jump_screen_row(exec, origin[1], 2)
    eq(origin, jump_position(exec), "origin before unassigned control key")
    assert(candidate[1]:find("J", 1, true), "candidate before unassigned control key")
    send_jump_keys(channel, "<C-b>")
    wait_jump_display(function()
      return exec([[return test_jump_reads]]) > reads
    end, "jump did not return to input waiting after <C-b>")
    eq(prompt, command_line_display(exec), "input unchanged after <C-b>")
    eq(candidate, jump_screen_row(exec, origin[1], 2), "candidate label and highlight unchanged after <C-b>")
    eq(origin, jump_position(exec), "window and cursor unchanged after <C-b>")
    send_jump_keys(channel, "<C-h>")
    wait_jump_display(function()
      local display = command_line_display(exec)
      return display:find("東", 1, true) and not display:find("京", 1, true)
    end, "Ctrl-H did not remove the last UTF-8 character")
    send_jump_keys(channel, "京")
    prompt_has("東京")
    send_jump_keys(channel, "<BS>")
    wait_jump_display(function()
      local display = command_line_display(exec)
      return display:find("東", 1, true) and not display:find("京", 1, true)
    end, "Backspace did not remove the last UTF-8 character")
    finish("J")
    eq({ origin[1], { 2, 3 } }, jump_position(exec), "fuzzy UTF-8 byte boundary")
  end)
end

function tests.jump_dictionary_failure_notifies_and_selects_using_raw_input()
  with_editor(function(exec, channel)
    enable(exec, "missing-dictionary")
    exec([[
      vim.notify = function(message, severity)
        table.insert(test_notices, { tostring(message), severity })
      end
      vim.fn.histadd("search", "previous")
      vim.fn.setreg("/", "saved")
    ]])
    buffer(exec, { "開始", "東京", "toukyou", [[前\ctoukyou]] }, 1)
    local origin = jump_position(exec)
    local original_search = search_state(exec)
    local japanese = jump_screen_row(exec, origin[1], 2)
    local finish = start_jump(exec, channel, { input = [[\ctoukyou]] })
    wait_label(exec, origin[1], 4, "J")
    wait_jump_display(function() return #exec([[return test_notices]]) > 0 end, "no conversion error notification")
    local notices = exec([[return test_notices]])
    eq(1, #notices, "one conversion error notification")
    assert(vim.startswith(notices[1][1], "goda-migemo: "), "wrong notification prefix")
    eq(vim.log.levels.ERROR, notices[1][2], "notification severity")
    eq(japanese, jump_screen_row(exec, origin[1], 2), "failed conversion did not mark Japanese text")
    eq(origin, jump_position(exec), "origin after failed conversion, before selection")
    eq(original_search, search_state(exec), "search state after conversion failure")
    finish("<CR>")
    eq({ origin[1], { 4, 3 } }, jump_position(exec), "selection uses the raw query including its prefix")
    eq(original_search, search_state(exec), "search state after fallback selection")
  end)
end

function tests.jump_rejects_an_invalid_vim_expression_and_continues()
  with_editor(function(exec, channel)
    enable(exec)
    exec([=[
      local request = vim.fn["goda#request"]
      vim.fn["goda#request"] = function(plugin, method, ...)
        local response = request(plugin, method, ...)
        return method == "query" and [[\(]] or response
      end
      vim.notify = function(message, severity)
        table.insert(test_notices, { tostring(message), severity })
      end
    ]=])
    buffer(exec, { "開始", "東京", "toukyou" }, 1)
    local win = jump_position(exec)[1]
    local finish = start_jump(exec, channel, "GodaMigemoJump toukyou")
    wait_label(exec, win, 3, "J")
    wait_jump_display(function() return #exec([[return test_notices]]) == 1 end, "missing invalid expression notice")
    local notice = exec("return test_notices[1]")
    assert(vim.startswith(notice[1], "goda-migemo: "), "wrong notification prefix")
    eq(vim.log.levels.ERROR, notice[2], "notification severity")
    finish("J")
    eq({ win, { 3, 0 } }, jump_position(exec), "invalid expression did not interrupt fuzzy selection")
  end)
end

function tests.jump_custom_labels_follow_rank_and_deduplicate_window_hits()
  for _, duplicate in ipairs({ false, true }) do
    with_editor(function(exec, channel)
      enable(exec)
      buffer(exec, { "開始", "東京   東京" }, 1)
      local win = jump_position(exec)[1]
      if duplicate then
        exec([[vim.cmd.vsplit(); vim.api.nvim_set_current_win(...)]], win)
      end
      local finish = start_jump(exec, channel, { input = "toukyou", accept_keys = "XY" })
      wait_label(exec, win, 2, "X")
      local rendered = jump_screen_row(exec, win, 2)[1]
      local x, y = rendered:find("X", 1, true), rendered:find("Y", 1, true)
      assert(x and y and x < y, "X and Y were not displayed in rank order on the two matches")
      finish("Y")
      eq({ win, { 2, 9 } }, jump_position(exec), "Y selects the distinct second match")
    end)
  end
end

function tests.jump_fuzzy_uses_reference_rank_and_rejects_reversed_subsequence()
  with_editor(function(exec, channel)
    enable(exec)
    buffer(exec, { "fb", "foo_bar", "foobar", "barfoo", "開始" }, 5)
    local win = jump_position(exec)[1]
    local below_cutoff = jump_screen_row(exec, win, 3)
    local wrong_order = jump_screen_row(exec, win, 4)
    local before = jump_cell(exec, win, 1, 2)
    local finish = start_jump(exec, channel, { input = "fb", accept_best_key = "<Tab>" })
    wait_label(exec, win, 1, "J")
    wait_label(exec, win, 2, "F")
    local match = jump_cell(exec, win, 1, 2)
    eq("b", match[1], "Fuzzy match cell not covered by the label")
    assert(before[2] ~= match[2], "Fuzzy match was not highlighted")
    eq(below_cutoff, jump_screen_row(exec, win, 3), "reference cutoff excludes foobar")
    eq(wrong_order, jump_screen_row(exec, win, 4), "a reversed subsequence is not a hit")
    finish("<Tab>")
    eq({ win, { 1, 0 } }, jump_position(exec), "custom best key selects fb")
  end)
end

local function split_jump_fixture(exec, text)
  buffer(exec, { "開始", "前" .. text .. "後" }, 1)
  return unpack(exec([[
    local origin = vim.api.nvim_get_current_win()
    vim.cmd("belowright new")
    local other = vim.api.nvim_get_current_win()
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { "開始", ... })
    vim.api.nvim_set_current_win(origin)
    vim.cmd.redraw()
    return { origin, other }
  ]], text))
end

function tests.jump_restores_both_windows_after_every_termination()
  for _, case in ipairs({ { "toukyou", "東京" }, { "fb", "fb" } }) do
    for _, ending in ipairs({ "F", "<CR>", "<Esc>" }) do
      with_editor(function(exec, channel)
        enable(exec)
        local win, other = split_jump_fixture(exec, case[2])
        buffer(exec, { "開始", case[2] }, 1)
        local left, right = jump_screen_row(exec, win, 2), jump_screen_row(exec, other, 2)
        local origin = jump_position(exec)
        local finish = start_jump(exec, channel, { input = case[1] })
        wait_label(exec, win, 2, "J")
        wait_label(exec, other, 2, "F")
        finish(ending)
        eq(left, jump_screen_row(exec, win, 2), "current window display after " .. ending)
        eq(right, jump_screen_row(exec, other, 2), "other window display after " .. ending)
        eq("", command_line_display(exec), "prompt after " .. ending)
        if ending == "<Esc>" then
          eq(origin, jump_position(exec), "position after cancellation")
        end
      end)
    end
  end
end

function tests.jump_default_search_can_select_the_label_in_another_window()
  with_editor(function(exec, channel)
    enable(exec)
    local win, other = split_jump_fixture(exec, "東京")
    local other_before = jump_screen_row(exec, other, 2)
    local finish = start_jump(exec, channel, "GodaMigemoJump toukyou")
    wait_label(exec, win, 2, "J")
    wait_label(exec, other, 2, "F")
    finish("F")
    eq({ other, { 2, 0 } }, jump_position(exec), "selected the displayed label in another window")
    eq(other_before, jump_screen_row(exec, other, 2), "selected window's display was restored")
    assert(not jump_label(exec, win, 2, "J"), "old window kept its label")
  end)
end

function tests.jump_single_window_option_and_operator_pending_exclude_other_windows()
  for _, mode in ipairs({ "n", "o" }) do
    with_editor(function(exec, channel)
      enable(exec)
      local win, other = split_jump_fixture(exec, "東京")
      buffer(exec, { "前東京後" }, 1)
      local other_before = jump_screen_row(exec, other, 2)
      local finish = start_jump(exec, channel, { input = "toukyou", multi_window = mode == "o" },
        mode, mode == "o" and "d" or nil)
      wait_label(exec, win, 1, "J")
      eq(other_before, jump_screen_row(exec, other, 2), "other window is not decorated")
      finish("J")
      if mode == "o" then
        local line = exec([[return vim.api.nvim_get_current_line()]])
        assert(not line:find("前", 1, true) and vim.endswith(line, "京後"), "operator did not consume the motion")
      else
        eq({ win, { 1, 3 } }, jump_position(exec), "local candidate selected")
      end
    end)
  end
end

function tests.jump_visual_mode_preserves_anchor_and_moves_endpoint()
  with_editor(function(exec, channel)
    enable(exec)
    buffer(exec, { "開始", "前東京後" }, 1)
    local win = jump_position(exec)[1]
    local finish = start_jump(exec, channel, { input = "toukyou" }, "x", "v")
    wait_label(exec, win, 2, "J")
    finish("J")
    eq({ "v", 1, 1, { 2, 3 } }, exec([[
      return { vim.fn.mode(), vim.fn.line("v"), vim.fn.col("v"), vim.api.nvim_win_get_cursor(0) }
    ]]), "visual anchor and destination")
  end)
end

function tests.jump_searches_only_visible_rows()
  for _, case in ipairs({ { "toukyou", "東京" }, { "fb", "fb" } }) do
    with_editor(function(exec, channel)
      enable(exec)
      local win = exec([[
        local text = ...
        local lines = {}
        for i = 1, 30 do
          lines[i] = ""
        end
        for _, row in ipairs({ 9, 10, 20, 21 }) do
          lines[row] = text
        end
        vim.cmd("belowright new")
        vim.cmd("wincmd k")
        vim.cmd("resize 11")
        vim.wo.scrolloff = 0
        vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
        vim.fn.winrestview({ lnum = 11, col = 0, topline = 10 })
        vim.cmd.redraw()
        return vim.api.nvim_get_current_win()
      ]], case[2])
      eq({ 10, 20 }, exec([[return { vim.fn.line("w0"), vim.fn.line("w$") }]]), "visible fixture range")
      for _, rows in ipairs({ { 11, 10, 20 }, { 19, 20, 10 } }) do
        exec([[vim.fn.winrestview({ lnum = ..., col = 0, topline = 10 }); vim.cmd.redraw()]], rows[1])
        local finish = start_jump(exec, channel, { input = case[1], multi_window = false })
        wait_label(exec, win, rows[2], "J")
        wait_label(exec, win, rows[3], "F")
        finish("F")
        eq({ win, { rows[3], 0 } }, jump_position(exec), "screen edge remains selectable")
      end
    end)
  end
end

function tests.jump_migemo_orders_other_windows_and_ignores_other_tabs()
  with_editor(function(exec, channel)
    enable(exec)
    local win = exec([[
      vim.cmd.tabnew()
      vim.api.nvim_buf_set_lines(0, 0, -1, false, { "東京" })
      vim.cmd.tabnew()
      local win = vim.api.nvim_get_current_win()
      vim.api.nvim_buf_set_lines(0, 0, -1, false, { "開始", "東京" })
      vim.cmd("belowright new")
      vim.api.nvim_buf_set_lines(0, 0, -1, false, { "東京", "東京   東京" })
      vim.cmd("belowright new")
      vim.api.nvim_buf_set_lines(0, 0, -1, false, { "東京" })
      vim.api.nvim_set_current_win(win)
      vim.cmd.redraw()
      return win
    ]])
    local windows = exec([[return vim.api.nvim_tabpage_list_wins(0)]])
    eq(win, windows[1], "fixture current window order")
    local finish = start_jump(exec, channel, "GodaMigemoJump toukyou")
    wait_label(exec, windows[1], 2, "J")
    wait_label(exec, windows[2], 1, "F")
    wait_label(exec, windows[2], 2, "K")
    wait_label(exec, windows[2], 2, "D")
    local row = jump_screen_row(exec, windows[2], 2)[1]
    assert(row:find("K", 1, true) < row:find("D", 1, true), "matches in one row are ordered by column")
    wait_label(exec, windows[3], 1, "L")
    send_jump_keys(channel, "S")
    wait_jump_display(function() return command_line_display(exec):find("toukyouS", 1, true) end,
      "a match in another tab consumed a label")
    eq({ win, { 1, 0 } }, jump_position(exec), "no move to another tab")
    finish("<Esc>")
  end)
end

function tests.jump_does_not_select_a_match_in_a_nonfocusable_window()
  for _, case in ipairs({ { "toukyou", "東京" }, { "fb", "fb" } }) do
    with_editor(function(exec, channel)
      enable(exec)
      buffer(exec, { "開始" }, 1)
      local origin = jump_position(exec)
      exec([[
        local buf = vim.api.nvim_create_buf(false, true)
        vim.api.nvim_buf_set_lines(buf, 0, -1, false, { ... })
        vim.api.nvim_open_win(buf, false, {
          relative = "editor", row = 2, col = 30, width = 20, height = 3, focusable = false,
        })
      ]], case[2])
      local finish = start_jump(exec, channel, { input = case[1] })
      wait_jump_display(function() return command_line_display(exec):find(case[1], 1, true) end,
        "jump did not open")
      send_jump_keys(channel, "J")
      wait_jump_display(function() return command_line_display(exec):find(case[1] .. "J", 1, true) end,
        "J should be unassigned when only the nonfocusable window matches")
      eq(origin, jump_position(exec), "a match in a nonfocusable window was not selected")
      finish("<Esc>")
    end)
  end
end

function tests.jump_does_not_draw_in_a_nonfocusable_window_sharing_the_buffer()
  for _, case in ipairs({ { "toukyou", "東京" }, { "fb", "fb" } }) do
    with_editor(function(exec, channel)
      vim.rpcrequest(channel, "nvim_ui_attach", 80, 24, { rgb = true })
      enable(exec)
      buffer(exec, { "開始", case[2] }, 1)
      local win = jump_position(exec)[1]
      local floating = exec([[
        local floating = vim.api.nvim_open_win(0, false, {
          relative = "editor", row = 2, col = 30, width = 20, height = 3, focusable = false,
        })
        vim.cmd.redraw()
        return floating
      ]])
      local before = jump_screen_row(exec, floating, 2)
      assert(before[1]:find(case[2], 1, true), "floating fixture must display the shared match")
      local finish = start_jump(exec, channel, { input = case[1] })
      wait_label(exec, win, 2, "J")
      eq(before, jump_screen_row(exec, floating, 2), "nonfocusable window got a label or highlight")
      finish("<Esc>")
      vim.rpcrequest(channel, "nvim_ui_detach")
    end)
  end
end

function tests.jump_appends_printable_keys_that_have_termcode_names()
  with_editor(function(exec, channel)
    enable(exec)
    buffer(exec, { "開始", "前a <後" }, 1)
    local origin = jump_position(exec)
    local finish = start_jump(exec, channel, { input = "a" })
    send_jump_keys(channel, "<Space><lt>")
    wait_jump_display(function() return command_line_display(exec):find("a <", 1, true) end,
      "printable space or less-than was not appended")
    wait_label(exec, origin[1], 2, "J")
    finish("J")
    eq({ origin[1], { 2, 3 } }, jump_position(exec), "selected the match after appending both keys")
  end)
end

function tests.jump_migemo_places_the_origin_after_other_windows()
  with_editor(function(exec, channel)
    enable(exec)
    local win, other = split_jump_fixture(exec, "東京")
    buffer(exec, { "東京", "前東京後", "東京" }, 1)
    local finish = start_jump(exec, channel, "GodaMigemoJump toukyou")
    wait_label(exec, win, 2, "J")
    wait_label(exec, win, 3, "F")
    wait_label(exec, other, 2, "K")
    wait_label(exec, win, 1, "D")
    finish("D")
    eq({ win, { 1, 0 } }, jump_position(exec), "origin can be selected, but only after the other candidates")
  end)
end

function tests.jump_displays_the_full_default_label_sequence()
  with_editor(function(exec, channel)
    enable(exec)
    local matches = "東京   東京   東京   東京   東京"
    buffer(exec, { "開始", matches, matches, matches, matches, matches .. "   東京" }, 1)
    local win = jump_position(exec)[1]
    local finish = start_jump(exec, channel, "GodaMigemoJump toukyou")
    wait_label(exec, win, 6, "Z")
    local labels = {}
    for row = 2, 6 do
      labels[#labels + 1] = jump_screen_row(exec, win, row)[1]:gsub("[^A-Z]", "")
    end
    eq("JFKDLSAHGNUVRBYTMICEOXWPQZ", table.concat(labels), "default label order across all candidates")
    finish("<Esc>")
  end)
end

function tests.jump_does_not_install_default_mode_mappings_or_a_pounce_alias()
  with_editor(function(exec)
    exec([[
      _G.test_mode_maps = function()
        return vim.tbl_map(vim.api.nvim_get_keymap, { "n", "x", "o" })
      end
      _G.test_maps_before = test_mode_maps()
    ]])
    enable(exec)
    assert(exec([[return vim.deep_equal(test_maps_before, test_mode_maps())]]),
      "normal, Visual and operator-pending mappings changed")
    eq("function", exec([[return type(require("goda_migemo").jump)]]), "public Lua jump")
    eq({}, exec([[
      local aliases = {}
      for name in pairs(require("goda_migemo")) do
        if name:lower():find("pounce", 1, true) then
          table.insert(aliases, name)
        end
      end
      return aliases
    ]]), "no Lua pounce alias")
  end)
end

local function search_options(exec)
  return exec([[return { vim.o.incsearch, vim.o.hlsearch, vim.o.wrapscan }]])
end

local function watch_search_input(exec)
  exec([[
    vim.o.cursorline, vim.o.cursorcolumn, vim.o.scrolloff = false, false, 0
    _G.test_search_input_steps = 0
    _G.test_search_option_writes = {}
    _G.test_search_expected_options = { vim.o.incsearch, vim.o.hlsearch, vim.o.wrapscan }
    vim.api.nvim_create_autocmd("OptionSet", {
      pattern = { "incsearch", "hlsearch", "wrapscan", "cpoptions" },
      callback = function(event)
        test_search_option_writes[#test_search_option_writes + 1] = event.match
      end,
    })
    vim.keymap.set("c", "<F12>", function()
      vim.schedule(function() test_search_input_steps = test_search_input_steps + 1 end)
    end)
  ]])
end

local function watch_search_changes(exec)
  exec([[
    _G.test_search_changed = nil
    vim.api.nvim_create_autocmd("CmdlineChanged", {
      callback = function()
        local original = vim.fn.getcmdline()
        vim.schedule(function() test_search_changed = original end)
      end,
    })
  ]])
end

local function configure_incsearch(exec, standard, scenario)
  exec([[vim.o.incsearch, vim.o.hlsearch, vim.o.wrapscan = unpack(...)]], standard)
  watch_search_input(exec)
  enable(exec, scenario)
  watch_search_changes(exec)
end

local function search_input_step(exec, channel, input, direction, original, request)
  local previous = exec([[return test_search_input_steps]])
  exec([[test_search_changed = nil]])
  local before = exec([[return { vim.fn.getcmdtype(), vim.fn.getcmdline() }]])
  local queued = vim.deep_equal(before, { direction, original }) and input .. "<F12>" or input
  eq(#queued, (request or vim.rpcrequest)(channel, "nvim_input", queued), "queued search input")
  if queued == input then
    assert(vim.wait(3000, function()
      return exec([[local direction, original = ...
        return vim.fn.getcmdtype() == direction and vim.fn.getcmdline() == original
          and (original == "" or test_search_changed == original)
      ]], direction, original)
    end), "command-line text did not finish: " .. input)
  else
    assert(vim.wait(3000, function()
      return exec([[return test_search_input_steps > ...]], previous)
    end), "command-line key did not finish: " .. input)
  end
  local snapshot = exec([[
    return {
      original = vim.fn.getcmdline(),
      direction = vim.fn.getcmdtype(),
      cursor = vim.api.nvim_win_get_cursor(0),
      options = { vim.o.incsearch, vim.o.hlsearch, vim.o.wrapscan },
      visible = { vim.fn.line("w0"), vim.fn.line("w$") },
    }
  ]])
  eq({ direction, original }, { snapshot.direction, snapshot.original }, "search prompt after " .. input)
  eq({}, exec([[return test_search_option_writes]]), "standard search options must not be assigned during preview")
  eq(exec([[return test_search_expected_options]]), snapshot.options, "standard search options during preview")
  return snapshot
end

local function finish_search_input(exec, channel, input)
  local after_leave = observe_search_leave(exec)
  local display = after_leave(function()
    eq(#input, vim.rpcrequest(channel, "nvim_input", input), "queued search termination")
  end)
  eq({}, exec([[return test_search_option_writes]]), "standard search options must not be assigned when search ends")
  eq(exec([[return test_search_expected_options]]), search_options(exec), "standard search options when search ends")
  return display
end

local function observe_native_candidate_key(exec, channel, key)
  local previous = exec([[return test_search_input_steps]])
  local queued = key .. "<F12>"
  eq(#queued, vim.rpcrequest(channel, "nvim_input", queued), "queued native key")
  assert(vim.wait(3000, function()
    return exec([[return test_search_input_steps > ...]], previous)
  end), "native key did not finish")
  return exec([[
    return { vim.fn.getcmdtype(), vim.fn.getcmdline(), vim.api.nvim_win_get_cursor(0),
      { vim.o.incsearch, vim.o.hlsearch, vim.o.wrapscan } }
  ]])
end

local function search_cells(exec, positions)
  return exec([[
    vim.cmd.redraw()
    local attrs = {}
    for _, position in ipairs(...) do
      local pos = vim.fn.screenpos(position[3] or 0, position[1], position[2] + 1)
      assert(pos.row > 0, "highlight probe is outside the screen")
      local attr = vim.fn.screenattr(pos.row, pos.col)
      assert(attr >= 0, "highlight probe has no rendered cell")
      attrs[#attrs + 1] = attr
    end
    return attrs
  ]], positions)
end

local function window_matches(exec, win)
  return exec([[return vim.fn.getmatches(...)]], win)
end

local function split_search_window(exec, lines, same_buffer)
  local start, other = unpack(exec([[
    local start = vim.api.nvim_get_current_win()
    if ... then vim.cmd.vsplit() else vim.cmd.vnew() end
    return { start, vim.api.nvim_get_current_win() }
  ]], same_buffer))
  if not same_buffer then
    buffer(exec, lines, 1)
  end
  exec([[vim.api.nvim_set_current_win(...)]], start)
  return start, other
end

local function dedicated_matches(exec, win)
  return vim.tbl_filter(function(match)
    return match.group == "GodaMigemoIncSearch" or match.group == "GodaMigemoSearch"
  end, window_matches(exec, win))
end

local function foreign_highlights(exec, win, row)
  return exec([[
    local win, row = ...
    local buf = vim.api.nvim_win_get_buf(win)
    local ns = vim.api.nvim_create_namespace("test-foreign-search")
    local id = vim.fn.matchaddpos("ErrorMsg", { { row, 1, 3 } }, 10, 1000, { window = win })
    local mark = vim.api.nvim_buf_set_extmark(buf, ns, row - 1, 3, { end_col = 6, hl_group = "Title" })
    return { win = win, buf = buf, ns = ns, id = id, mark = mark }
  ]], win, row)
end

local function foreign_highlight_state(exec, owner)
  return exec([[
    local owner = ...
    local matches = vim.tbl_filter(function(match) return match.id == owner.id end, vim.fn.getmatches(owner.win))
    return { matches, vim.api.nvim_buf_get_extmark_by_id(owner.buf, owner.ns, owner.mark, { details = true }) }
  ]], owner)
end

local function confirmed_pattern(exec)
  return exec([[return {
    vim.fn.histget("search", -1), vim.fn.getreg("/"), vim.v.searchforward,
  }]])
end

local function legacy_conversion(exec, direction, word)
  local text = "東京 TOKYO とうきょう n ん - ー 記?号 記/号"
  buffer(exec, { text, "開始", text }, 2)
  local found = keys(exec, direction .. word .. "<CR>")
  assert(found.pattern ~= "" and found.pattern ~= word and #found.notices == 0,
    "fixture did not convert " .. word)
  return found.pattern
end

local function legacy_search_options(exec)
  return exec([[
    return {
      incsearch = vim.g.goda_migemo_incsearch,
      hlsearch = vim.g.goda_migemo_hlsearch,
      wrapscan = vim.g.goda_migemo_wrapscan,
    }
  ]])
end

function tests.incsearch_uses_unmodified_editor_defaults()
  for _, direction in ipairs({ "/", "?" }) do
    with_editor(function(exec, channel)
      local standard = search_options(exec)
      eq({}, legacy_search_options(exec), "old options are initially unset")
      watch_search_input(exec)
      enable(exec)
      watch_search_changes(exec)
      eq(standard, search_options(exec), "load preserves Neovim defaults")
      eq({}, legacy_search_options(exec), "load does not initialize old options")
      eq({}, exec([[return test_notices]]), "no load notices")
      buffer(exec, { "東京", "開始", "東京" }, 2)
      local cells = { { 1, 0 }, { 3, 0 } }
      local plain = search_cells(exec, cells)
      local edge = direction == "/" and 3 or 1
      local selected = standard[1] and edge or 2
      eq({ selected, 0 }, search_input_step(exec, channel, direction .. "toukyou", direction, "toukyou").cursor,
        "preview follows default incsearch")
      local attrs = search_cells(exec, cells)
      for i, cell in ipairs(cells) do
        eq(standard[1] and (cell[1] == selected or standard[2]), attrs[i] ~= plain[i], "default highlights")
      end
      if standard[1] then
        eq({ standard[3] and 4 - edge or edge, 0 },
          search_input_step(exec, channel, direction == "/" and "<C-g>" or "<C-t>", direction, "toukyou").cursor,
          "preview follows default wrapscan")
      end
      finish_search_input(exec, channel, "<Esc>")
      eq(standard, search_options(exec), "defaults after cancellation")
      eq({}, exec([[return test_notices]]), "no search notices")
    end, nil, nil, true)
  end
end

function tests.incsearch_eligible_prefix_uses_converted_match_and_preserves_original()
  local word = [[\c\vtoukyou]]
  local converted
  with_editor(function(exec)
    enable(exec)
    converted = legacy_conversion(exec, "/", word)
  end)
  with_editor(function(exec, channel)
    configure_incsearch(exec, { true, false, false })
    buffer(exec, { "前", "開始", "前東京後", "toukyou" }, 2)
    local actual = search_input_step(exec, channel, "/" .. word, "/", word)
    eq({ 3, 3 }, actual.cursor, "eligible prefixes preview the Converted match, not the literal one")
    eq({ true, false, false }, actual.options, "standard options during Active")
    eq("/" .. word, command_line_display(exec), "rendered prompt contains Original")
    finish_search_input(exec, channel, "<CR>")
    eq({ converted, converted, 1 }, confirmed_pattern(exec), "eligible prefixes save the converted pattern")
  end)
end

function tests.incsearch_regex_suffix_keeps_modified_input_native()
  local word = [[\c\vtoukyou.*]]
  with_editor(function(exec, channel)
    configure_incsearch(exec, { true, false, false })
    buffer(exec, { "前", "開始", "東京", "toukyou suffix" }, 2)
    local cells = { { 3, 0 }, { 3, 3 } }
    local plain = search_cells(exec, cells)

    eq(4, search_input_step(exec, channel, "/" .. word, "/", word).cursor[1],
      "the native preview finds the raw pattern rather than the Converted match")
    eq(plain, search_cells(exec, cells), "no dedicated highlight on the Converted match")
    eq({}, dedicated_matches(exec, 0), "no dedicated matches for excluded input")
  end)
end

function tests.incsearch_duplicate_prefix_does_not_enable_preview()
  for _, word in ipairs({ [[\v\mtoukyou]], [[\c\Ctoukyou]] }) do
    with_editor(function(exec, channel)
      configure_incsearch(exec, { true, false, false })
      buffer(exec, { "開始", "東京", "東京", "toukyou" }, 1)
      local cells = { { 2, 0 }, { 3, 0 } }
      local plain = search_cells(exec, cells)
      eq(4, search_input_step(exec, channel, "/" .. word, "/", word).cursor[1],
        "duplicate prefix uses native preview")
      eq(plain, search_cells(exec, cells), "duplicate prefix has no dedicated highlighting")
      finish_search_input(exec, channel, "<CR>")
      eq({ word, word, 1 }, confirmed_pattern(exec), "duplicate prefix saves the unconverted search")
      eq({ 4, 0 }, exec([[return vim.api.nvim_win_get_cursor(0)]]), "native search confirms the literal match")
      eq(false, exec([[return vim.iter(test_requests):any(function(event) return event[1] == "request" end)]]),
        "duplicate prefix never reaches the converter")
    end)
  end
end

function tests.incsearch_visits_the_matches_of_the_legacy_converted_expression()
  local cases = {
    { "toukyou" }, { "Toukyou", true, true }, { "n" }, { "-" }, { "kana" },
    { [[\vtoukyou]] }, { [[\mtoukyou]], false, false, false }, { [[\Mtoukyou]] }, { [[\Vtoukyou]] },
    { [[\ctoukyou]], false, true }, { [[\Ctoukyou]], true, false },
    { [[\c\vtoukyou]] }, { [[\v\ctoukyou]] },
  }
  local text = "前東京後 _ TOKYO _ とうきょう _ n _ ん _ - _ ー _ 記?号 _ 記/号 _ 記-号"
  for _, direction in ipairs({ "/", "?" }) do
    for _, case in ipairs(cases) do
      local word, ignorecase, smartcase, magic = unpack(case)
      local function settings(exec)
        exec([[vim.o.ignorecase, vim.o.smartcase, vim.o.magic = ...]], ignorecase == true, smartcase == true,
          magic ~= false)
      end
      local converted, starts
      local step = direction == "/" and 1 or -1
      with_editor(function(exec)
        enable(exec)
        settings(exec)
        converted = legacy_conversion(exec, direction, word)
        buffer(exec, { "開始", text, "終了" }, step == 1 and 1 or 3)
        starts = exec([[
          local expression, flags = ...
          local starts = {}
          while true do
            local hit = vim.fn.searchpos(expression, flags)
            if hit[1] == 0 then return starts end
            assert(hit[1] == 2, "unexpected native match outside the fixture line")
            starts[#starts + 1] = hit[2] - 1
          end
        ]], converted, step == 1 and "W" or "bW")
      end)
      assert(#starts > 0, "fixture has no match for " .. word)
      with_editor(function(exec, channel)
        configure_incsearch(exec, { true, false, false })
        settings(exec)
        buffer(exec, { "開始", text, "終了" }, direction == "/" and 1 or 3)
        local move = step == 1 and "<C-g>" or "<C-t>"
        for i, col in ipairs(starts) do
          local input = i == 1 and direction .. word or move
          eq({ 2, col }, search_input_step(exec, channel, input, direction, word).cursor,
            direction .. word .. " match " .. i)
        end
        eq({ 2, starts[#starts] }, search_input_step(exec, channel, move, direction, word).cursor,
          "no extra match beyond the Converted matches")
        finish_search_input(exec, channel, "<CR>")
        eq({ converted, converted, direction == "/" and 1 or 0 }, confirmed_pattern(exec),
          "confirmation uses the same Converted and direction")
      end)
    end
  end
end

function tests.incsearch_overlap_follows_native_cpoptions_in_both_directions()
  for _, cpo in ipairs({ "", "c" }) do
    for _, case in ipairs({ { "/", false }, { "/", true }, { "?", false }, { "?", true } }) do
      local direction, wrap = unpack(case)
      for _, text in ipairs({ "banana ana", "ana ana" }) do
        local lines = { "before", text, "after" }
        local origin = direction == "/" and 1 or 3
        with_editor(function(native)
          native([[vim.o.cpoptions = ...]], cpo)
          buffer(native, lines, origin)
          with_editor(function(exec, channel)
            exec([[vim.o.cpoptions = ...]], cpo)
            configure_incsearch(exec, { true, wrap, wrap })
            exec([[
              local request = vim.fn["goda#request"]
              vim.fn["goda#request"] = function(plugin, method, word)
                if method == "query" and word == "ana" then return "ana" end
                return request(plugin, method, word)
              end
            ]])
            buffer(exec, lines, origin)
            local function check(input, original, forward, edit)
              local expected = native([[
                local flags, origin = ...
                if origin then vim.api.nvim_win_set_cursor(0, { origin, 0 }) end
                vim.fn.searchpos("ana", flags)
                return vim.api.nvim_win_get_cursor(0)
              ]], (forward and "" or "b") .. (wrap and "w" or "W"), edit and origin or false)
              eq(expected, search_input_step(exec, channel, input, direction, original).cursor,
                ("native order: %s %s cpo=%q wrap=%s, %s"):format(direction, text, cpo, tostring(wrap), input))
              eq(cpo, exec([[return vim.o.cpoptions]]), "cpoptions remains unchanged")
            end
            check(direction .. "ana", "ana", direction == "/")
            for _, move in ipairs({ "<C-g>", "<C-t>" }) do
              for _ = 1, 4 do
                check(move, "ana", move == "<C-g>")
              end
            end
            check("<Home>\\C", [[\Cana]], direction == "/", true)
          end)
        end)
      end
    end
  end
end

function tests.incsearch_selects_nearest_match_in_byte_order_across_the_buffer()
  for _, direction in ipairs({ "/", "?" }) do
    for _, local_matches in ipairs({ true, false }) do
      with_editor(function(exec, channel)
        configure_incsearch(exec, { true, false, false })
        local lines = {}
        for row = 1, 90 do
          lines[row] = "中間"
        end
        lines[1], lines[90] = "前東京", "前東京"
        lines[45] = local_matches and "東京 X 前東京" or "    X"
        buffer(exec, lines, 45)
        exec([[vim.api.nvim_win_set_cursor(0, { 45, ... }); vim.cmd("normal! zz"); vim.cmd.redraw()]],
          local_matches and 7 or 4)
        eq({ 0, 0 }, exec([[return { vim.fn.screenpos(0, 1, 1).row, vim.fn.screenpos(0, 90, 1).row }]]),
          "both distant candidates start offscreen")
        local expected = local_matches and { 45, direction == "/" and 12 or 0 }
          or { direction == "/" and 90 or 1, 3 }
        eq(expected, search_input_step(exec, channel, direction .. "toukyou", direction, "toukyou").cursor,
          "nearest Converted match from the initial cursor")
      end)
    end
  end
end

function tests.incsearch_work_does_not_scale_with_candidate_count()
  for _, size in ipairs({ 10000, 100000, 1000000 }) do
    for _, highlight in ipairs({ false, true }) do
      with_editor(function(exec, channel)
        configure_incsearch(exec, { true, highlight, false })
        exec([[
          _G.test_preview_calls = {}
          local function observe(owner, name)
            local original = owner[name]
            owner[name] = function(...)
              if test_preview_calls then
                test_preview_calls[#test_preview_calls + 1] = { name, ... }
              end
              return original(...)
            end
          end
          for _, name in ipairs({ "getline", "matchstrpos", "searchpos", "matchadd", "matchaddpos" }) do
            observe(vim.fn, name)
          end
          for _, name in ipairs({ "nvim_buf_get_lines", "nvim_buf_set_extmark" }) do
            observe(vim.api, name)
          end
          test_preview_calls = nil
        ]])
        for _, distribution in ipairs({ "dense", "sparse", "absent" }) do
          local origin = size / 2
          local target = distribution == "dense" and origin + 1
            or distribution == "sparse" and origin + size / 4 or origin
          exec([[
            local size, origin, target, distribution = ...
            local lines = {}
            for row = 1, size do
              lines[row] = (distribution == "dense" and row >= target or distribution == "sparse" and row == target)
                and "甲東京乙" or "中間"
            end
            vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
            vim.api.nvim_win_set_cursor(0, { origin, 0 })
            vim.fn.setreg("z", "toukyou")
            vim.fn.setreg("x", "\\C")
          ]], size, origin, target, distribution)
          local following = distribution == "dense" and target + 1 or target
          local function check(input, original, selected, update)
            exec([[test_preview_calls = {}]])
            local snapshot = search_input_step(exec, channel, input, "/", original)
            local calls = exec([[local calls = test_preview_calls; test_preview_calls = nil; return calls]])
            eq({ selected, selected == origin and 0 or 3 }, snapshot.cursor, "cursor after " .. input)
            local counts = {}
            for _, call in ipairs(calls) do
              local name = call[1]
              counts[name] = (counts[name] or 0) + 1
              if name == "searchpos" then
                eq(3, #call, "native search does not specify a stop line or timeout")
              elseif name == "getline" then
                eq({ name, selected }, call, "only the selected row is read for its extent")
              end
            end
            eq(nil, counts.nvim_buf_get_lines, "no whole-buffer line retrieval")
            eq(nil, counts.nvim_buf_set_extmark, "no candidate-by-candidate decorations")
            assert(counts.searchpos and counts.searchpos <= 2, "bounded native searches: " .. vim.inspect(counts))
            assert((counts.matchstrpos or 0) <= 1, "bounded selected extent lookup")
            assert((counts.matchaddpos or 0) <= 1, "bounded selected highlight calls")
            eq(update and highlight and target ~= origin and 1 or nil, counts.matchadd, "one normal window match")
          end
          check("/<C-r>z", "toukyou", target, true)
          check("<C-g>", "toukyou", following, false)
          check("<C-t>", "toukyou", target, false)
          check("<Home><C-r>x", [[\Ctoukyou]], target, true)
          finish_search_input(exec, channel, "<Esc>")
        end
      end)
    end
  end
end

function tests.incsearch_highlights_selection_and_other_matches_independently()
  for _, highlight in ipairs({ false, true }) do
    with_editor(function(exec, channel)
      local standard = { true, highlight, false }
      configure_incsearch(exec, standard)
      buffer(exec, { "開始", "東京", "間", "東京" }, 1)
      local cells = { { 2, 0 }, { 4, 0 } }
      local plain = search_cells(exec, cells)
      local function check(selected, other)
        local attrs = search_cells(exec, cells)
        assert(attrs[selected] ~= plain[selected], "selected match is not highlighted")
        eq(highlight, attrs[other] ~= plain[other], "other match highlight follows hlsearch")
        assert(attrs[selected] ~= attrs[other], "selection and other match must render differently")
      end
      eq({ 2, 0 }, search_input_step(exec, channel, "/toukyou", "/", "toukyou").cursor, "initial selection")
      check(1, 2)
      local next_match = search_input_step(exec, channel, "<C-g>", "/", "toukyou")
      eq({ 4, 0 }, next_match.cursor, "next selection")
      eq(standard, next_match.options, "standard options after move")
      check(2, 1)
      finish_search_input(exec, channel, "<Esc>")
      eq(plain, search_cells(exec, cells), "cancel removes both highlights")
    end)
  end
end

function tests.incsearch_highlights_japanese_ranges_only_in_the_start_window()
  for _, highlight in ipairs({ false, true }) do
    for _, same_buffer in ipairs({ true, false }) do
      with_editor(function(exec, channel)
        configure_incsearch(exec, { true, highlight, false })
        local lines = { "開始", "甲東京乙 甲東京乙" }
        buffer(exec, lines, 1)
        local start, other = split_search_window(exec, lines, same_buffer)

        local function cells(win)
          return { { 2, 0, win }, { 2, 3, win }, { 2, 6, win }, { 2, 9, win },
            { 2, 13, win }, { 2, 16, win }, { 2, 19, win }, { 2, 22, win } }
        end
        local start_cells, other_cells = cells(start), cells(other)
        local plain, other_plain = search_cells(exec, start_cells), search_cells(exec, other_cells)
        local function check(input, col)
          eq({ 2, col }, search_input_step(exec, channel, input, "/", "toukyou").cursor, "selection after " .. input)
          local attrs = search_cells(exec, start_cells)
          local first, second = col == 3 or highlight, col == 16 or highlight
          for i, expected in ipairs({ false, first, first, false, false, second, second, false }) do
            eq(expected, attrs[i] ~= plain[i], "highlight of displayed character " .. i .. " after " .. input)
          end
          if highlight then
            assert(attrs[2] ~= attrs[6], "selected and normal matches must have different attributes")
          end
          eq(other_plain, search_cells(exec, other_cells), "no dedicated highlights rendered in the other window")
          eq({}, dedicated_matches(exec, other), "no dedicated matches registered in the other window")
          local groups = {}
          for _, match in ipairs(dedicated_matches(exec, start)) do
            groups[#groups + 1] = match.group
            if match.group == "GodaMigemoIncSearch" then
              eq({ 2, col + 1, #"東京" }, match.pos1, "selected match covers exactly the Japanese byte range")
            end
          end
          table.sort(groups)
          eq(highlight and { "GodaMigemoIncSearch", "GodaMigemoSearch" } or { "GodaMigemoIncSearch" }, groups,
            "only the expected highlight groups are registered in the start window")
        end
        check("/toukyou", 3)
        check("<C-g>", 16)
        finish_search_input(exec, channel, "<Esc>")
        eq(plain, search_cells(exec, start_cells), "cancel clears dedicated highlights from the start window")
        eq({}, dedicated_matches(exec, start), "cancel removes the registered dedicated matches")
      end)
    end
  end
end

function tests.incsearch_candidate_keys_have_absolute_direction()
  for _, direction in ipairs({ "/", "?" }) do
    with_editor(function(exec, channel)
      configure_incsearch(exec, { true, false, false })
      local left, middle, right = { 2, 0 }, { 2, 7 }, { 4, 0 }
      buffer(exec, { "開始", "東京 東京", "間", "東京", "終了" }, direction == "/" and 1 or 5)
      local function step(input, target)
        eq(target, search_input_step(exec, channel, input, direction, "toukyou").cursor, input)
      end
      step(direction .. "toukyou", direction == "/" and left or right)
      step(direction == "/" and "<C-g>" or "<C-t>", middle)
      step("<C-g>", right)
      step("<C-g>", right)
      step("<C-t>", middle)
      step("<C-t>", left)
      step("<C-t>", left)
    end)
  end
end

function tests.incsearch_edits_reselect_from_the_same_origin()
  for _, direction in ipairs({ "/", "?" }) do
    with_editor(function(exec, channel)
      configure_incsearch(exec, { true, false, false })
      buffer(exec, { "東京", "東京", "東京", "開始", "東京", "東京", "東京" }, 4)
      local near, far = direction == "/" and 5 or 3, direction == "/" and 7 or 1
      local next_key = direction == "/" and "<C-g>" or "<C-t>"
      local function step(input, word, row)
        eq({ row, 0 }, search_input_step(exec, channel, input, direction, word).cursor, "selection after " .. input)
      end
      step(direction .. "toukyou", "toukyou", near)
      local original = "toukyou"
      for _, edit in ipairs({
        { "<Home>\\C\\v", [[\C\vtoukyou]] },
        { "<Home><Del><Del><Del><Del>", "toukyou" },
      }) do
        step(next_key, original, (near + far) / 2)
        step(next_key, original, far)
        step(edit[1], edit[2], near)
        original = edit[2]
      end
    end)
  end
end

function tests.incsearch_modifier_edit_reselects_after_candidate_movement()
  with_editor(function(exec, channel)
    configure_incsearch(exec, { true, false, false })
    buffer(exec, { "前", "開始", "東京", "間", "東京" }, 2)
    eq({ 3, 0 }, search_input_step(exec, channel, "/toukyou", "/", "toukyou").cursor, "initial selection")
    eq({ 5, 0 }, search_input_step(exec, channel, "<C-g>", "/", "toukyou").cursor, "moved selection")
    eq({ 3, 0 }, search_input_step(exec, channel, "<Home>\\v", "/", [[\vtoukyou]]).cursor,
      "editing the modifier selects from the same origin rather than the moved cursor")
  end)
end

function tests.incsearch_wraps_only_with_standard_wrapscan()
  for _, wrap in ipairs({ false, true }) do
    for _, direction in ipairs({ "/", "?" }) do
      with_editor(function(exec, channel)
        local standard = { true, false, wrap }
        configure_incsearch(exec, standard)
        buffer(exec, { "東京", "中間", "東京", "中間", "東京" }, 3)
        local forward = direction == "/"
        local edge, opposite = forward and 5 or 1, forward and 1 or 5
        local next_key, back_key = forward and "<C-g>" or "<C-t>", forward and "<C-t>" or "<C-g>"
        local function step(input, row)
          local state = search_input_step(exec, channel, input, direction, "toukyou")
          eq({ row, 0 }, state.cursor, "wrap position after " .. input)
          eq(standard, state.options, "standard options unchanged")
        end
        step(direction .. "toukyou", edge)
        step(next_key, wrap and opposite or edge)
        step(next_key, wrap and 3 or edge)
        step(next_key, edge)
        step(next_key, wrap and opposite or edge)
        step(back_key, wrap and edge or 3)
      end)
      with_editor(function(exec, channel)
        configure_incsearch(exec, { true, false, wrap })
        buffer(exec, { "東京" }, 1)
        local cells = { { 1, 0 } }
        local plain = search_cells(exec, cells)
        for _, input in ipairs({ direction .. "toukyou", "<C-g>", "<C-t>" }) do
          eq({ 1, 0 }, search_input_step(exec, channel, input, direction, "toukyou").cursor,
            "single match at origin never moves the cursor")
          eq(wrap, not vim.deep_equal(plain, search_cells(exec, cells)),
            "single match at origin is selected only after a permitted wrap")
        end
      end)
    end
  end
end

function tests.incsearch_can_move_from_an_unselected_origin()
  for _, direction in ipairs({ "/", "?" }) do
    for _, case in ipairs({ { false, false }, { false, true }, { true, false }, { true, true } }) do
      local match, wrap = unpack(case)
      with_editor(function(exec, channel)
        configure_incsearch(exec, { true, true, wrap })
        local target = direction == "/" and 1 or 3
        local lines = { "前", "開始", "後" }
        if match then
          lines[target] = "東京"
        end
        buffer(exec, lines, 2)
        local cells = { { target, 0 } }
        local plain = search_cells(exec, cells)
        local initial = match and wrap and target or 2
        eq({ initial, 0 }, search_input_step(exec, channel, direction .. "toukyou", direction, "toukyou").cursor,
          "initial selection wraps only when enabled and a match exists")
        local attrs = search_cells(exec, cells)
        eq(match, attrs[1] ~= plain[1], "hlsearch highlights a match even if unselected")
        local reverse = direction == "/" and "<C-t>" or "<C-g>"
        eq({ match and target or 2, 0 }, search_input_step(exec, channel, reverse, direction, "toukyou").cursor,
          "opposite movement selects the only match when present")
        if match then
          eq(not wrap, search_cells(exec, cells)[1] ~= attrs[1], "selection replaces the other-match highlight")
        end
        local forward = direction == "/" and "<C-g>" or "<C-t>"
        eq({ match and target or 2, 0 }, search_input_step(exec, channel, forward, direction, "toukyou").cursor,
          "movement without a distinct target keeps the selection or origin")
      end)
    end
  end
end

function tests.incsearch_zero_matches_clear_old_selection_and_highlights()
  for _, direction in ipairs({ "/", "?" }) do
    with_editor(function(exec, channel)
      configure_incsearch(exec, { true, true, false })
      local origin, selected = direction == "/" and 1 or 5, direction == "/" and 2 or 4
      buffer(exec, { "開始", "東京", "間", "東京", "終了" }, origin)
      local cells = { { 2, 0 }, { 4, 0 } }
      local plain = search_cells(exec, cells)
      eq({ selected, 0 }, search_input_step(exec, channel, direction .. "toukyou", direction, "toukyou").cursor,
        "initial selection")
      local active = search_cells(exec, cells)
      assert(active[1] ~= plain[1] and active[2] ~= plain[2], "both matches must start highlighted")
      eq({ origin, 0 }, search_input_step(exec, channel, "n", direction, "toukyoun").cursor, "no matches restores origin")
      eq(plain, search_cells(exec, cells), "no stale highlighting")
      eq({}, dedicated_matches(exec, 0), "no registered dedicated highlight without a match")
      eq({ origin, 0 }, search_input_step(exec, channel, "<C-g>", direction, "toukyoun").cursor, "no stale selection")
      eq({ selected, 0 }, search_input_step(exec, channel, "<BS>", direction, "toukyou").cursor,
        "deletion reselects from origin")
    end)
  end
end

function tests.incsearch_confirmation_keeps_selection_or_fails_without_standard_wrap()
  for _, direction in ipairs({ "/", "?" }) do
    local converted
    with_editor(function(exec)
      enable(exec)
      converted = legacy_conversion(exec, direction, "toukyou")
    end)
    for _, kind in ipairs({ "selected", "opposite", "empty" }) do
      with_editor(function(exec, channel)
        configure_incsearch(exec, { true, false, false })
        local lines = { "前", "前", "前", "開始", "後", "後", "後" }
        local first, advance = direction == "/" and 5 or 3, direction == "/" and 1 or -1
        if kind == "selected" then
          for i = 0, 2 do
            lines[first + i * advance] = "東京"
          end
        elseif kind == "opposite" then
          lines[first - advance * 2] = "東京"
        end
        buffer(exec, lines, 4)
        local cells = { { first, 0 }, { first + advance, 0 } }
        local plain = search_cells(exec, cells)
        local initial = search_input_step(exec, channel, direction .. "toukyou", direction, "toukyou")
        eq({ kind == "selected" and first or 4, 0 }, initial.cursor, "position before confirmation")
        local expected = initial.cursor
        if kind == "selected" then
          expected = { first + advance, 0 }
          eq(expected, search_input_step(exec, channel, advance == 1 and "<C-g>" or "<C-t>", direction,
            "toukyou").cursor, "selection differs from first result and has a successor")
        end
        local display = finish_search_input(exec, channel, "<CR>")
        eq(expected, exec([[return vim.api.nvim_win_get_cursor(0)]]), "confirmed position: " .. kind)
        eq(kind ~= "selected", shows_no_match(display), "failure display: " .. display)
        assert(display:find(direction .. "toukyou", 1, true), "result must show the original search: " .. display)
        eq({ converted, converted, direction == "/" and 1 or 0 }, confirmed_pattern(exec), "saved Converted")
        eq(plain, search_cells(exec, cells), "dedicated highlights cleared on confirmation")
      end)
    end
  end
end

function tests.incsearch_cancel_restores_offscreen_origin_and_starts_fresh()
  for _, cancel in ipairs({ "<Esc>", "<C-c>" }) do
    for _, direction in ipairs({ "/", "?" }) do
      for _, highlight in ipairs({ false, true }) do
        with_editor(function(exec, channel)
          configure_incsearch(exec, { true, highlight, false })
          local lines = {}
          for row = 1, 120 do
            lines[row] = "中間"
          end
          lines[1], lines[2], lines[119], lines[120] = "東京", "東京", "東京", "東京"
          buffer(exec, lines, 60)
          local foreign = foreign_highlights(exec, exec([[return vim.api.nvim_get_current_win()]]), 60)
          local foreign_before = foreign_highlight_state(exec, foreign)
          exec([[vim.fn.setreg("/", "previous"); vim.cmd("normal! zz"); vim.cmd.redraw()]])
          local before = exec([[return { vim.fn.line("w0"), vim.fn.line("w$") }]])
          local first, far = direction == "/" and 119 or 2, direction == "/" and 120 or 1
          eq({ first, 0 }, search_input_step(exec, channel, direction .. "toukyou", direction, "toukyou").cursor,
            "first offscreen match")
          local moved = search_input_step(exec, channel, direction == "/" and "<C-g>" or "<C-t>",
            direction, "toukyou")
          eq({ far, 0 }, moved.cursor, "moved before cancel")
          assert(not vim.deep_equal(before, moved.visible), "fixture must scroll before cancel")
          finish_search_input(exec, channel, cancel)
          eq({ 60, 0 }, exec([[return vim.api.nvim_win_get_cursor(0)]]), "cancel restores origin")
          eq(before, exec([[return { vim.fn.line("w0"), vim.fn.line("w$") }]]), "cancel restores the view")
          eq("previous", exec([[return vim.fn.getreg("/")]]), "cancel does not commit Converted")
          eq(foreign_before, foreign_highlight_state(exec, foreign), "cancel preserves the foreign match and extmark")
          eq({}, dedicated_matches(exec, foreign.win), "cancel clears the dedicated matches")
          exec([[vim.api.nvim_win_set_cursor(0, { ..., 0 })]], far)
          local reverse = direction == "/" and "?" or "/"
          eq({ first, 0 }, search_input_step(exec, channel, reverse .. "toukyou", reverse, "toukyou").cursor,
            "new search uses its own origin")
        end)
      end
    end
  end
end

function tests.incsearch_ctrl_j_uses_original_from_origin()
  for _, direction in ipairs({ "/", "?" }) do
    with_editor(function(exec, channel)
      configure_incsearch(exec, { true, true, false })
      buffer(exec, { "東京", "toukyou", "東京", "開始", "東京", "toukyou", "東京" }, 4)
      local advance = direction == "/" and 1 or -1
      local move = advance == 1 and "<C-g>" or "<C-t>"
      eq({ 4 + advance, 0 }, search_input_step(exec, channel, direction .. "toukyou", direction, "toukyou").cursor,
        "initial Converted match")
      search_input_step(exec, channel, move, direction, "toukyou")
      eq({ 4 + advance * 3, 0 }, search_input_step(exec, channel, move,
        direction, "toukyou").cursor, "selected match lies beyond the Original match")
      finish_search_input(exec, channel, "<C-j>")
      eq({ 4 + advance * 2, 0 }, exec([[return vim.api.nvim_win_get_cursor(0)]]), "Ctrl-J searches Original from origin")
      eq({ "toukyou", "toukyou", direction == "/" and 1 or 0 }, confirmed_pattern(exec), "saved Original")
      eq({ 4 + advance * 3, 0 }, search_input_step(exec, channel, direction .. "toukyou", direction, "toukyou").cursor,
        "next search starts at the Ctrl-J result")
    end)
  end
end

function tests.incsearch_edit_clears_preview_and_can_reactivate_in_the_same_prompt()
  for _, edit in ipairs({
    { "<C-u>", "", "toukyou" },
    { ".*", "toukyou.*", "<BS><BS>" },
    { "/e", "toukyou/e", "<BS><BS>" },
    { "<Home>\\v\\m", [[\v\mtoukyou]], "<Home><Del><Del><Del><Del>" },
    { "n", "toukyoun", "<BS>" },
  }) do
    with_editor(function(exec, channel)
      configure_incsearch(exec, { true, true, false })
      exec([[
        local request = vim.fn["goda#request"]
        vim.fn["goda#request"] = function(plugin, method, word)
          if method == "query" and word == "toukyoun" then
            error("injected query failure")
          end
          return request(plugin, method, word)
        end
      ]])
      buffer(exec, { "開始", "東京", "東京", "toukyou" }, 1)
      local win = exec([[return vim.api.nvim_get_current_win()]])
      local foreign = foreign_highlights(exec, win, 1)
      local foreign_before = foreign_highlight_state(exec, foreign)
      local cells = { { 2, 0 }, { 3, 0 } }
      local plain = search_cells(exec, cells)
      eq({ 2, 0 }, search_input_step(exec, channel, "/toukyou", "/", "toukyou").cursor, "first Active cursor")
      eq({ 3, 0 }, search_input_step(exec, channel, "<C-g>", "/", "toukyou").cursor, "move before editing")
      local active = search_cells(exec, cells)
      assert(active[1] ~= plain[1] and active[2] ~= plain[2], "fixture must start with both highlights")
      search_input_step(exec, channel, edit[1], "/", edit[2])
      eq(plain, search_cells(exec, cells), "editing clears temporary highlights")
      eq({}, dedicated_matches(exec, win), "fallback clears dedicated window matches")
      eq(foreign_before, foreign_highlight_state(exec, foreign), "fallback preserves the foreign match and extmark")
      eq({}, exec([[return test_notices]]), "no notices while editing")
      eq({ 2, 0 }, search_input_step(exec, channel, edit[3], "/", "toukyou").cursor,
        "reactivation uses the same original origin")
    end)
  end
end

function tests.incsearch_cancel_removes_only_its_own_highlights()
  for _, has_foreign in ipairs({ false, true }) do
    with_editor(function(exec, channel)
      configure_incsearch(exec, { true, false, false })
      buffer(exec, { "開始", "東京" }, 1)
      local win = exec([[return vim.api.nvim_get_current_win()]])
      if has_foreign then
        foreign_highlights(exec, win, 1)
      end
      local before = window_matches(exec, win)
      local cells = { { 1, 0 }, { 1, 3 }, { 2, 0 }, { 2, 3 } }
      local plain = search_cells(exec, cells)

      eq({ 2, 0 }, search_input_step(exec, channel, "/toukyou", "/", "toukyou").cursor, "select Tokyo")
      local preview = search_cells(exec, cells)
      assert(preview[3] ~= plain[3] and preview[4] ~= plain[4], "selected Tokyo is visibly highlighted")
      finish_search_input(exec, channel, "<Esc>")

      eq(before, window_matches(exec, win), "only the dedicated match is removed")
      eq(plain, search_cells(exec, cells), "foreign highlight cells are unchanged and Tokyo is no longer highlighted")
    end)
  end
end

function tests.incsearch_closing_a_window_respects_preview_ownership()
  for _, case in ipairs({ { false, true }, { true, true }, { false, false }, { true, false } }) do
    local highlight, same_buffer = unpack(case)
    for _, close_start in ipairs({ false, true }) do
      with_editor(function(exec, channel)
        configure_incsearch(exec, { true, highlight, false })
        local lines = { "開始", "東京", "東京" }
        buffer(exec, lines, 1)
        local start, other = split_search_window(exec, lines, same_buffer)
        local closed, survivor = start, other
        if not close_start then
          closed, survivor = other, start
        end
        local foreign = foreign_highlights(exec, survivor, 1)
        local foreign_before = foreign_highlight_state(exec, foreign)
        local cells = { { 2, 0, survivor }, { 3, 0, survivor } }
        local plain = search_cells(exec, cells)
        local selected_cell = { { 2, 0, start } }
        local before_selection = search_cells(exec, selected_cell)
        eq({ 2, 0 }, search_input_step(exec, channel, "/toukyou", "/", "toukyou").cursor, "preview before closing")
        assert(not vim.deep_equal(before_selection, search_cells(exec, selected_cell)),
          "fixture must have a selected highlight before closing a window")
        local preview = search_cells(exec, cells)
        exec([[vim.api.nvim_win_close(..., false)]], closed)

        eq(foreign_before, foreign_highlight_state(exec, foreign), "closing a window preserves foreign highlights")
        if close_start then
          eq(plain, search_cells(exec, cells), "closing the start window ends its preview")
          eq({}, dedicated_matches(exec, survivor), "survivor owns no dedicated matches")
          if exec([[return vim.fn.getcmdtype()]]) == "/" then
            finish_search_input(exec, channel, "<Esc>")
          end
          local new_win = exec([[vim.cmd.vsplit(); return vim.api.nvim_get_current_win()]])
          eq({}, dedicated_matches(exec, new_win), "new window does not acquire old matches")
          exec([[vim.api.nvim_win_set_cursor(0, { 2, 0 })]])
          eq({ 3, 0 }, search_input_step(exec, channel, "/toukyou", "/", "toukyou").cursor,
            "new search uses the new origin")
        else
          eq(preview, search_cells(exec, cells), "closing the other window preserves the start window's highlights")
          eq({ 3, 0 }, search_input_step(exec, channel, "<C-g>", "/", "toukyou").cursor,
            "the same preview can still move after closing the other window")
        end
      end)
    end
  end
end

function tests.incsearch_edit_returns_to_native_preview_before_reactivating()
  with_editor(function(exec, channel)
    configure_incsearch(exec, { true, true, false })
    buffer(exec, { "開始", "東京", "東京", "toukyou12" }, 1)
    local cells = { { 2, 0 }, { 3, 0 } }
    local plain = search_cells(exec, cells)
    eq({ 2, 0 }, search_input_step(exec, channel, "/toukyou", "/", "toukyou").cursor, "initial selection")
    eq({ 3, 0 }, search_input_step(exec, channel, "<C-g>", "/", "toukyou").cursor, "candidate movement")
    eq(4, search_input_step(exec, channel, ".", "/", "toukyou.").cursor[1], "native preview resumes on the first edit")
    eq(plain, search_cells(exec, cells), "native preview removed all Migemo highlights")
    eq({ 2, 0 }, search_input_step(exec, channel, "<BS>", "/", "toukyou").cursor, "same origin on reactivation")
    exec([[vim.o.incsearch = false]])
    eq({ "incsearch" }, exec([[
      local writes = test_search_option_writes
      test_search_option_writes = {}
      test_search_expected_options[1] = false
      return writes
    ]]), "only the user disabled native preview")
    eq({ 1, 0 }, search_input_step(exec, channel, ".", "/", "toukyou.").cursor,
      "origin is restored when there is no native preview to take over")
    eq(plain, search_cells(exec, cells), "no Migemo highlights after leaving eligible input")
  end)
end

function tests.incsearch_unmapped_keys_follow_native_behavior_outside_active()
  for _, key in ipairs({ "<C-g>", "<C-t>" }) do
    for _, case in ipairs({ { "/", "" }, { "/", "toukyou.*" }, { ":", "echo" } }) do
      local direction, word = unpack(case)
      local function run(plugin)
        local observed
        with_editor(function(exec, channel)
          if plugin then
            configure_incsearch(exec, { true, false, true })
          else
            exec([[vim.o.incsearch, vim.o.hlsearch, vim.o.wrapscan = true, false, true]])
            watch_search_input(exec)
            watch_search_changes(exec)
          end
          buffer(exec, { "toukyou", "東京", "開始", "toukyou", "toukyou" }, 3)
          search_input_step(exec, channel, direction .. word, direction, word)
          observed = observe_native_candidate_key(exec, channel, key)
        end)
        return observed
      end
      eq(run(false), run(true), "native key behavior for " .. direction .. word)
    end
  end
end

function tests.incsearch_conversion_failure_notifies_only_at_enter()
  for _, scenario in ipairs({ "missing-binary", "missing-dictionary", "rpc-error" }) do
    for _, direction in ipairs({ "/", "?" }) do
      for _, standard in ipairs({ false, true }) do
        with_editor(function(exec, channel)
          configure_incsearch(exec, { standard, false, false }, scenario)
          buffer(exec, { "toukyou", "東京", "開始", "東京", "toukyou" }, 3)
          local target = direction == "/" and 5 or 1
          eq(standard and target or 3,
            search_input_step(exec, channel, direction .. "toukyou", direction, "toukyou").cursor[1],
            scenario .. ": standard incsearch determines preview after conversion failure")
          eq(standard, exec([[
            return vim.iter(test_requests):any(function(event)
              return event[1] == "request" and event[3] == "toukyou"
            end)
          ]]), scenario .. ": input attempts conversion only with incsearch on")
          eq({}, dedicated_matches(exec, 0), scenario .. ": no dedicated matches after failure")
          eq({}, exec([[return test_notices]]), scenario .. ": no notice while typing")
          finish_search_input(exec, channel, "<CR>")
          assert(vim.wait(3000, function() return #exec([[return test_notices]]) > 0 end),
            scenario .. ": Enter did not report conversion failure")
          eq({ target, 0 }, exec([[return vim.api.nvim_win_get_cursor(0)]]), "fallback confirmed Original")
          eq({ "toukyou", "toukyou", direction == "/" and 1 or 0 }, confirmed_pattern(exec), "saved Original")
        end)
      end
    end
  end
end

function tests.incsearch_counted_searches_keep_the_legacy_preview_and_motion()
  local lines = { "toukyou", "東京", "toukyou", "東京", "開始", "東京", "toukyou", "東京", "toukyou" }
  for _, direction in ipairs({ "/", "?" }) do
    local converted
    with_editor(function(exec)
      enable(exec)
      converted = legacy_conversion(exec, direction, "toukyou")
    end)
    for _, std in ipairs({ false, true }) do
      local standard = { std, false, false }
      for _, count in ipairs({ 1, 2 }) do
        local input = count .. direction .. "toukyou"
        local native, target
        with_editor(function(exec, channel)
          exec([[vim.o.incsearch, vim.o.hlsearch, vim.o.wrapscan = unpack(...)]], standard)
          watch_search_input(exec)
          watch_search_changes(exec)
          buffer(exec, lines, 5)
          native = search_input_step(exec, channel, input, direction, "toukyou").cursor
          finish_search_input(exec, channel, "<Esc>")
          target = keys(exec, count .. direction .. converted .. "<CR>").cursor
        end)
        with_editor(function(exec, channel)
          configure_incsearch(exec, standard)
          buffer(exec, lines, 5)
          local draft = search_input_step(exec, channel, input, direction, "toukyou")
          eq(native, draft.cursor, count .. direction .. " retains native preview")
          eq(standard, draft.options, "counted preview options")
          finish_search_input(exec, channel, "<CR>")
          eq(target, exec([[return vim.api.nvim_win_get_cursor(0)]]), "confirmed converted count")
          eq(standard, search_options(exec), "counted confirmation options")
          eq({ converted, converted, direction == "/" and 1 or 0 }, confirmed_pattern(exec), "saved counted search")
        end)
      end
      local operator = [["a2d]] .. direction
      local fixture = { "開始", "東京", "中間", "東京", "終了" }
      local origin = direction == "/" and 1 or 5
      local operator_state = [[
        return { vim.api.nvim_buf_get_lines(0, 0, -1, false), vim.fn.getreg("a") }
      ]]
      local expected
      with_editor(function(exec)
        buffer(exec, fixture, origin)
        keys(exec, operator .. converted .. "<CR>")
        expected = exec(operator_state)
        assert(expected[2] ~= "", "native fixture must delete through the second converted match")
      end)
      with_editor(function(exec, channel)
        configure_incsearch(exec, standard)
        buffer(exec, fixture, origin)
        local draft = search_input_step(exec, channel, operator .. "toukyou", direction, "toukyou")
        eq({ origin, 0 }, draft.cursor, "counted operator has no match for the original input")
        eq(standard, draft.options, "counted operator preview options")
        finish_search_input(exec, channel, "<CR>")
        eq(expected, exec(operator_state), "counted operator uses the second converted match")
        eq(standard, search_options(exec), "counted operator confirmation options")
      end)
      with_editor(function(exec, channel)
        configure_incsearch(exec, standard)
        buffer(exec, lines, 5)
        local row = std and (direction == "/" and 6 or 4) or 5
        eq({ row, 0 }, search_input_step(exec, channel, direction .. "toukyou", direction, "toukyou").cursor,
          "without an explicit count the same pattern follows incsearch")
      end)
    end
  end
end

function tests.incsearch_preserves_user_command_line_mappings()
  for _, local_map in ipairs({ false, true }) do
    for _, mapped in ipairs({ { "<C-g>" }, { "<C-t>" }, { "<C-g>", "<C-t>" }, { "<C-j>" }, { "<CR>" } }) do
      with_editor(function(exec, channel)
        exec([[
          local mapped, local_map = ...
          _G.test_user_search_keys = {}
          _G.test_user_search_maps = {}
          for _, key in ipairs(mapped) do
            vim.keymap.set("c", key, function()
              test_user_search_keys[#test_user_search_keys + 1] = key
            end, { buffer = local_map })
            test_user_search_maps[key] = vim.fn.maparg(key, "c", false, true)
          end
        ]], mapped, local_map)
        configure_incsearch(exec, { true, false, false })
        exec([[
          local request = vim.fn["goda#request"]
          vim.fn["goda#request"] = function(plugin, method, word)
            return request(plugin, method, method == "query" and word == "toukyoun" and 42 or word)
          end
        ]])
        for _, key in ipairs(mapped) do
          eq(true, exec([[local key = ...
            return vim.deep_equal(test_user_search_maps[key], vim.fn.maparg(key, "c", false, true))
          ]], key), "user mapping retained: " .. key)
        end
        buffer(exec, { "東京", "開始", "東京", "東京" }, 2)
        eq({ 3, 0 }, search_input_step(exec, channel, "/toukyou", "/", "toukyou").cursor,
          "user mapping does not prevent Active")
        for _, key in ipairs(mapped) do
          eq({ 3, 0 }, search_input_step(exec, channel, key, "/", "toukyou").cursor,
            "user key must not move the selection")
        end
        eq(mapped, exec([[return test_user_search_keys]]), "user key callbacks run instead")
        if #mapped == 1 and mapped[1] == "<C-g>" then
          eq({ 1, 0 }, search_input_step(exec, channel, "<C-t>", "/", "toukyou").cursor,
            "unmapped Ctrl-T still moves")
        elseif #mapped == 1 and mapped[1] == "<C-t>" then
          eq({ 4, 0 }, search_input_step(exec, channel, "<C-g>", "/", "toukyou").cursor,
            "unmapped Ctrl-G still moves")
        end
        local repeated = vim.deepcopy(mapped)
        for _, edit in ipairs({ { "<C-u>", "", "toukyou" }, { ".*", "toukyou.*", "<BS><BS>" },
          { "n", "toukyoun", "<BS>" } }) do
          search_input_step(exec, channel, edit[1], "/", edit[2])
          for _, key in ipairs(mapped) do
            search_input_step(exec, channel, key, "/", edit[2])
          end
          vim.list_extend(repeated, mapped)
          eq(repeated, exec([[return test_user_search_keys]]), "user key callbacks also run outside Active")
          search_input_step(exec, channel, edit[3], "/", "toukyou")
        end
      end)
    end
  end
end

function tests.incsearch_confirmation_hands_repeat_direction_and_options_to_neovim()
  for _, direction in ipairs({ "/", "?" }) do
    for _, highlight in ipairs({ false, true }) do
      for _, repeat_key in ipairs({ "n", "N" }) do
        with_editor(function(exec, channel)
          local standard = { true, highlight, highlight }
          configure_incsearch(exec, standard)
          buffer(exec, { "東京", "間", "東京", "開始", "東京", "間", "東京" }, 4)
          local cells = { { 1, 0 }, { 3, 0 }, { 5, 0 }, { 7, 0 } }
          local plain = search_cells(exec, cells)
          local opposite = direction == "/" and 3 or 5
          local moved = direction == "/" and 1 or 7
          local key = direction == "/" and "<C-t>" or "<C-g>"
          eq({ direction == "/" and 5 or 3, 0 },
            search_input_step(exec, channel, direction .. "toukyou", direction, "toukyou").cursor, "first selection")
          eq({ opposite, 0 }, search_input_step(exec, channel, key, direction, "toukyou").cursor,
            "move against the original direction")
          eq({ moved, 0 }, search_input_step(exec, channel, key, direction, "toukyou").cursor,
            "select the end of the buffer")
          finish_search_input(exec, channel, "<CR>")
          eq({ moved, 0 }, exec([[return vim.api.nvim_win_get_cursor(0)]]), "confirmed the selection")
          local attrs = search_cells(exec, cells)
          for i = 1, #cells do
            eq(highlight, attrs[i] ~= plain[i], "standard highlighting after confirmation at match " .. i)
          end
          local repeated = keys(exec, repeat_key)
          local wrapped = direction == "/" and 7 or 1
          eq({ repeat_key == "n" and opposite or (highlight and wrapped or moved), 0 }, repeated.cursor,
            "repeat follows original direction and standard wrapscan")
          eq(standard, exec([[return { vim.o.incsearch, vim.o.hlsearch, vim.o.wrapscan }]]),
            "standard options after repeating")
        end)
      end
    end
  end
end

local function check_preview_cells(exec, cells, plain, selected, others, label)
  local attrs = search_cells(exec, cells)
  local selected_attr, other_attr
  for i, cell in ipairs(cells) do
    eq(cell[1] == selected or others, attrs[i] ~= plain[i], label .. " highlight at row " .. cell[1])
    if cell[1] == selected then
      selected_attr = attrs[i]
    elseif others then
      other_attr = attrs[i]
    end
  end
  if selected_attr and other_attr then
    assert(selected_attr ~= other_attr, label .. ": selection must stand out from other matches")
  end
end

local function check_native_option_matrix(conflicting)
  local lines = { "toukyou", "東京", "東京", "開始", "東京", "東京", "toukyou" }
  local cells = { { 1, 0 }, { 2, 0 }, { 3, 0 }, { 5, 0 }, { 6, 0 }, { 7, 0 } }
  for _, direction in ipairs({ "/", "?" }) do
    local step = direction == "/" and 1 or -1
    local converted, edited
    with_editor(function(exec)
      enable(exec)
      converted = legacy_conversion(exec, direction, "toukyou")
      edited = legacy_conversion(exec, direction, [[\ctoukyou]])
    end)
    for _, inc in ipairs({ false, true }) do
      for _, hl in ipairs({ false, true }) do
        for _, wrap in ipairs({ false, true }) do
          local standard = { inc, hl, wrap }
          local label = ("%s incsearch=%s hlsearch=%s wrapscan=%s"):format(
            direction, tostring(inc), tostring(hl), tostring(wrap))
          with_editor(function(exec, channel)
            if conflicting then
              exec([[
                local inc, hl, wrap = unpack(...)
                vim.g.goda_migemo_incsearch = not inc
                vim.g.goda_migemo_hlsearch = not hl
                vim.g.goda_migemo_wrapscan = not wrap
              ]], standard)
            end
            local legacy_before = legacy_search_options(exec)
            configure_incsearch(exec, standard)
            local legacy_at_load = legacy_search_options(exec)
            eq(standard, search_options(exec), label .. " standard values at load")
            eq({}, exec([[return test_notices]]), label .. " no notices at load")
            buffer(exec, lines, 4)
            exec([[vim.fn.setreg("/", "")]])
            local plain = search_cells(exec, cells)
            local function observe(input, word, row)
              local actual = search_input_step(exec, channel, input, direction, word)
              eq({ row, 0 }, actual.cursor, label .. " position after " .. input)
              eq(standard, actual.options, label .. " options after " .. input)
              check_preview_cells(exec, cells, plain, inc and row or nil, inc and hl, label .. " after " .. input)
              if not inc then
                eq({}, dedicated_matches(exec, 0), label .. " no temporary highlight when incsearch is off")
              end
            end
            local first = 4 + step
            observe(direction .. "toukyou", "toukyou", inc and first or 4)
            if inc then
              observe("<C-g>", "toukyou", direction == "/" and 6 or 5)
              observe("<C-t>", "toukyou", first)
              observe("<Home>\\c", [[\ctoukyou]], first)
              local edge = 4 + 3 * step
              local move = step == 1 and "<C-g>" or "<C-t>"
              observe(move, [[\ctoukyou]], 4 + 2 * step)
              observe(move, [[\ctoukyou]], edge)
              first = wrap and 4 - 3 * step or edge
              observe(move, [[\ctoukyou]], first)
            end
            local display = finish_search_input(exec, channel, "<CR>")
            local word = inc and [[\ctoukyou]] or "toukyou"
            assert(display:find(direction .. word, 1, true), label .. " shows original input: " .. display)
            local expression = inc and edited or converted
            eq({ expression, expression, step == 1 and 1 or 0 }, confirmed_pattern(exec), label .. " saved search")
            eq({ first, 0 }, exec([[return vim.api.nvim_win_get_cursor(0)]]), label .. " confirmed position")
            eq({}, dedicated_matches(exec, 0), label .. " no temporary highlights after confirmation")
            eq(standard, search_options(exec), label .. " options after confirmation")

            exec([[vim.api.nvim_win_set_cursor(0, { 4, 0 }); vim.fn.setreg("/", ""); vim.cmd.nohlsearch()]])
            observe(direction .. "toukyou", "toukyou", inc and 4 + step or 4)
            if inc then
              observe(step == 1 and "<C-g>" or "<C-t>", "toukyou", 4 + 2 * step)
            end
            finish_search_input(exec, channel, "<C-c>")
            eq({ 4, 0 }, exec([[return vim.api.nvim_win_get_cursor(0)]]), label .. " cancelled position")
            eq({}, dedicated_matches(exec, 0), label .. " no temporary highlights after cancellation")
            eq(standard, search_options(exec), label .. " options after cancellation")
            eq(legacy_before, legacy_at_load, label .. " old variables at load")
            eq(legacy_before, legacy_search_options(exec), label .. " old variables after search")
            eq({}, exec([[return test_notices]]), label .. " no notices during searches")
          end)
        end
      end
    end
  end
end

function tests.incsearch_follows_all_standard_option_combinations()
  check_native_option_matrix(false)
end

function tests.incsearch_ignores_conflicting_legacy_options()
  check_native_option_matrix(true)
end

function tests.incsearch_reuses_start_options_until_the_next_search()
  local changes = {
    { { false, true, true }, { true, true, true } },
    { { true, false, true }, { true, true, true } },
    { { true, true, false }, { true, true, true } },
    { { false, false, false }, { true, true, true } },
  }
  local names = { "incsearch", "hlsearch", "wrapscan" }
  local cells = { { 1, 0 }, { 3, 0 } }
  for _, direction in ipairs({ "/", "?" }) do
    local edge = direction == "/" and 3 or 1
    local move = direction == "/" and "<C-g>" or "<C-t>"
    for _, change in ipairs(changes) do
      for _, order in ipairs({ { 1, 2 }, { 2, 1 } }) do
        local before, after = change[order[1]], change[order[2]]
        for _, change_before_typing in ipairs({ false, true }) do
          with_editor(function(exec, channel)
            configure_incsearch(exec, before)
            buffer(exec, { "東京", "開始", "東京" }, 2)
            local plain = search_cells(exec, cells)
            local label = ("%s %s to %s, before first input: %s"):format(
              direction, vim.inspect(before), vim.inspect(after), tostring(change_before_typing))
            local function observe(input, word, options, live, candidate)
              local row = options[1] and candidate or 2
              local actual = search_input_step(exec, channel, input, direction, word)
              eq({ row, 0 }, actual.cursor, label .. " position after " .. input)
              eq(live, actual.options, label .. " live options after " .. input)
              check_preview_cells(exec, cells, plain, options[1] and row or nil, options[1] and options[2], label)
              if not options[1] then
                eq({}, dedicated_matches(exec, 0), label .. " no Migemo preview")
              end
            end
            local function observe_move(word, options, live)
              if options[1] then
                observe(move, word, options, live, options[3] and 4 - edge or edge)
              else
                local native = observe_native_candidate_key(exec, channel, move)
                eq({ 2, 0 }, native[3], label .. " no Migemo movement")
                eq(live, native[4], label .. " live options after native key")
                eq({}, exec([[return test_search_option_writes]]), label .. " no assignments during movement")
                eq({}, dedicated_matches(exec, 0), label .. " no Migemo preview after native key")
              end
            end
            if change_before_typing then
              search_input_step(exec, channel, direction, direction, "")
            else
              observe(direction .. "toukyou", "toukyou", before, before, edge)
            end
            local expected_writes = {}
            for i, name in ipairs(names) do
              if before[i] ~= after[i] then
                expected_writes[#expected_writes + 1] = name
                exec([[local name, value = ...; vim.o[name] = value]], name, after[i])
              end
            end
            eq(after, search_options(exec), label .. " applied user options")
            eq(expected_writes, exec([[
              local writes = test_search_option_writes
              test_search_option_writes = {}
              test_search_expected_options = ...
              return writes
            ]], after), label .. " user writes only")
            if not change_before_typing then
              check_preview_cells(exec, cells, plain, before[1] and edge or nil, before[1] and before[2], label)
            end
            if change_before_typing then
              observe("toukyou", "toukyou", before, after, edge)
            end
            observe("<Home>\\c", [[\ctoukyou]], before, after, edge)
            observe_move([[\ctoukyou]], before, after)
            finish_search_input(exec, channel, "<Esc>")
            eq(after, search_options(exec), label .. " cancellation preserves the user changes")
            eq({ 2, 0 }, exec([[return vim.api.nvim_win_get_cursor(0)]]), label .. " cancellation restores origin")
            eq(plain, search_cells(exec, cells), label .. " cancellation restores original screen attributes")
            observe(direction .. "toukyou", "toukyou", after, after, edge)
            observe_move("toukyou", after, after)
            finish_search_input(exec, channel, "<Esc>")
          end)
        end
      end
    end
  end
end

function tests.incsearch_highlights_other_matches_after_nohlsearch()
  for _, direction in ipairs({ "/", "?" }) do
    for _, hl in ipairs({ false, true }) do
      for _, wrap in ipairs({ false, true }) do
        with_editor(function(exec, channel)
          local standard = { true, hl, wrap }
          configure_incsearch(exec, standard)
          buffer(exec, { "東京", "開始", "東京", "warm!" }, 2)
          local cells = { { 1, 0 }, { 3, 0 } }
          local plain, warm = search_cells(exec, cells), search_cells(exec, { { 4, 0 } })[1]
          eq({ 4, 0 }, keys(exec, "/warm[!]<CR>").cursor, "native search finds warm-up match")
          eq(hl, search_cells(exec, { { 4, 0 } })[1] ~= warm, "warm-up uses native hlsearch")
          exec([[vim.cmd.nohlsearch(); vim.api.nvim_win_set_cursor(0, { 2, 0 })]])
          eq({ hl, 0 }, exec([[return { vim.o.hlsearch, vim.v.hlsearch }]]), "nohlsearch is not an option change")
          eq(warm, search_cells(exec, { { 4, 0 } })[1], "native highlight is suppressed")
          local selected = direction == "/" and 3 or 1
          local draft = search_input_step(exec, channel, direction .. "toukyou", direction, "toukyou")
          eq({ selected, 0 }, draft.cursor, "preview after nohlsearch")
          eq(standard, draft.options, "options after nohlsearch and input")
          check_preview_cells(exec, cells, plain, selected, hl, "Migemo preview after nohlsearch")
          finish_search_input(exec, channel, "<Esc>")
          eq(standard, search_options(exec), "options after cancellation")
        end)
      end
    end
  end
end

function tests.incsearch_selected_and_other_match_render_different_colors()
  local swatches, cells = {}, {}
  local function redraw(events)
    for _, event in ipairs(events) do
      for i = 2, #event do
        local args = event[i]
        if event[1] == "hl_attr_define" then
          swatches[args[1]] = { args[2].foreground, args[2].background }
        elseif event[1] == "grid_line" and args[1] == 1 then
          local row, col, attr = args[2] + 1, args[3] + 1, 0
          cells[row] = cells[row] or {}
          for _, cell in ipairs(args[4]) do
            attr = cell[2] or attr
            for _ = 1, cell[3] or 1 do
              cells[row][col] = attr
              col = col + 1
            end
          end
        end
      end
    end
  end
  with_editor(function(exec, channel, request)
    request(channel, "nvim_ui_attach", 80, 24, { ext_linegrid = true, rgb = true })
    configure_incsearch(exec, { true, true, false })
    exec([[
      vim.api.nvim_set_hl(0, "GodaMigemoIncSearch", { fg = 0xffffff, bg = 0x224466 })
      vim.api.nvim_set_hl(0, "GodaMigemoSearch", { fg = 0xffffff, bg = 0x664422 })
    ]])
    buffer(exec, { "開始", "東京", "間", "東京" }, 1)
    request(channel, "nvim_command", "redraw")
    local positions = exec([[return { vim.fn.screenpos(0, 2, 1), vim.fn.screenpos(0, 4, 1) }]])
    local function colors()
      return vim.tbl_map(function(pos)
        return swatches[(cells[pos.row] or {})[pos.col]] or {}
      end, positions)
    end
    local plain = colors()
    eq({ 2, 0 }, search_input_step(exec, channel, "/toukyou", "/", "toukyou", request).cursor,
      "selection reaches the first match")
    request(channel, "nvim_command", "redraw")
    assert(vim.wait(3000, function()
      local actual = colors()
      return not vim.deep_equal(actual[1], plain[1]) and not vim.deep_equal(actual[2], plain[2])
    end), "both matches must change color")
    local initial = colors()
    eq({ { 0xffffff, 0x224466 }, { 0xffffff, 0x664422 } }, initial, "selected and other use their configured colors")
    eq({ 4, 0 }, search_input_step(exec, channel, "<C-g>", "/", "toukyou", request).cursor,
      "selection moves to the second match")
    request(channel, "nvim_command", "redraw")
    assert(vim.wait(3000, function()
      return vim.deep_equal({ initial[2], initial[1] }, colors())
    end), "moving the selection must swap match colors")
  end, nil, redraw)
end

local highlight_colors = {
  plain = 0x101010,
  selected = 0x224466,
  other = 0x664422,
  native_selected = 0x226644,
  native_other = 0x662244,
}

local function highlight_frames(height)
  local rows, backgrounds = {}, {}
  local frame, default_background
  local serial = 0
  local function redraw(events)
    for _, event in ipairs(events) do
      for i = 2, #event do
        local args = event[i]
        local grid, a, b, c, d, e, f = unpack(args)
        if event[1] == "hl_attr_define" then
          backgrounds[grid] = a.background
        elseif event[1] == "default_colors_set" then
          default_background = a
        elseif event[1] == "grid_line" and grid == 1 then
          local row, col, attr = a + 1, b + 1, 0
          rows[row] = rows[row] or {}
          for _, cell in ipairs(c) do
            attr = cell[2] or attr
            for _ = 1, cell[3] or 1 do
              rows[row][col] = { cell[1], backgrounds[attr] or default_background }
              col = col + 1
            end
          end
        elseif event[1] == "grid_clear" and grid == 1 then
          rows = {}
        elseif event[1] == "grid_scroll" and grid == 1 then
          local previous = vim.deepcopy(rows)
          for row = a + 1, b do
            rows[row] = rows[row] or {}
            for col = c + 1, d do
              local source = row + e
              rows[row][col] = source > a and source <= b and previous[source]
                and previous[source][col + f] or nil
            end
          end
        elseif event[1] == "flush" and rows[height] then
          local prompt = {}
          for col, cell in ipairs(rows[height]) do
            prompt[col] = cell[1]
          end
          serial = serial + 1
          frame = { rows = vim.deepcopy(rows), prompt = table.concat(prompt):gsub(" +$", ""), serial = serial }
        end
      end
    end
  end
  return function() return frame end, redraw
end

local function highlight_cells(text, prefix, color)
  local cells = {}
  local chars = vim.fn.split(text, [[\zs]])
  for _, char in ipairs(chars) do
    local bg = #cells < prefix and highlight_colors[color] or highlight_colors.plain
    cells[#cells + 1] = { char, bg }
    if vim.fn.strdisplaywidth(char) == 2 then
      cells[#cells + 1] = { "", bg }
    end
  end
  return cells
end

local function observe_highlight_edits(case, native)
  local height = 24
  local frame, redraw = highlight_frames(height)
  local observations = {}
  with_editor(function(exec, channel, request)
    exec([[
      local on, wrap, colors = ...
      vim.o.incsearch, vim.o.hlsearch, vim.o.wrapscan = true, on, wrap
      vim.o.laststatus, vim.o.showmode, vim.o.ruler = 0, false, false
      vim.opt.shortmess:append("S")
      for group, name in pairs({
        Normal = "plain", GodaMigemoIncSearch = "selected", GodaMigemoSearch = "other",
        IncSearch = "native_selected", Search = "native_other", CurSearch = "native_selected",
      }) do
        vim.api.nvim_set_hl(0, group, { fg = 0xffffff, bg = colors[name] })
      end
    ]], case.hlsearch, case.wrap == true, highlight_colors)
    if not native then
      enable(exec)
    end
    watch_search_changes(exec)
    buffer(exec, case.lines, case.origin)
    if case.nohlsearch then
      exec([[
        vim.fn.setreg("/", "東京")
        vim.cmd.nohlsearch()
        assert(vim.v.hlsearch == 0)
      ]])
    end
    local win = exec([[return vim.api.nvim_get_current_win()]])
    local other, other_lines
    if case.other_window then
      other_lines = case.other_window == "same" and case.lines or { "別窓|" }
      win, other = split_search_window(exec, other_lines, case.other_window == "same")
      if not native then
        exec([[
          _G.test_redraw_requests = {}
          _G.test_edit_work = {}
          local redraw = vim.api.nvim__redraw
          vim.api.nvim__redraw = function(opts)
            test_redraw_requests[#test_redraw_requests + 1] = opts
            return redraw(opts)
          end
          local function observe(owner, name)
            local original = owner[name]
            owner[name] = function(...)
              local query = vim.fn.getcmdline()
              local work = test_edit_work[query] or {}
              work[name] = (work[name] or 0) + 1
              test_edit_work[query] = work
              return original(...)
            end
          end
          observe(require("goda_migemo"), "convert")
          observe(vim.fn, "searchpos")
          observe(vim.fn, "matchstrpos")
        ]])
      end
    end
    request(channel, "nvim_ui_attach", 80, height, { ext_linegrid = true, rgb = true })
    assert(vim.wait(3000, function() return frame() ~= nil end), "initial UI frame missing")
    local function positions(window, lines)
      return exec([[
        local window, count = ...
        local locations = {}
        for row = 1, count do
          locations[row] = vim.fn.screenpos(window, row, 1)
        end
        return locations
      ]], window, #lines)
    end
    local locations = positions(win, case.lines)
    local other_locations = other and positions(other, other_lines)
    local function rendered(visible, lines)
      local rendered_rows = {}
      for row, pos in ipairs(visible) do
        local cells = {}
        for col = pos.col, pos.col + vim.fn.strdisplaywidth(lines[row]) - 1 do
          cells[#cells + 1] = assert(frame().rows[pos.row][col], "missing UI cell")
        end
        rendered_rows[row] = cells
      end
      return rendered_rows
    end
    local plain = vim.tbl_map(function(line) return highlight_cells(line, 0, "plain") end, case.lines)
    eq(plain, rendered(locations, case.lines), "ordinary fixture cells before searching")
    local other_plain = other and rendered(other_locations, other_lines)
    local function search_state()
      return exec([[
        return {
          prompt = vim.fn.getcmdtype() .. vim.fn.getcmdline(),
          changed = test_search_changed,
          win = vim.api.nvim_get_current_win(),
          cursor = vim.api.nvim_win_get_cursor(0),
          visible = { vim.fn.line("w0"), vim.fn.line("w$") },
          matches = #vim.fn.getmatches(),
          request = test_requests and test_requests[#test_requests],
          redraws = test_redraw_requests,
          work = test_edit_work and test_edit_work[vim.fn.getcmdline()],
          options = { vim.o.incsearch, vim.o.hlsearch, vim.o.wrapscan },
        }
      ]])
    end
    for index, stage in ipairs(case.stages) do
      local input, original = stage[1], stage[2]
      if native and stage.move then
        observations[index] = observations[index - 1]
      else
        if other and not native then
          exec([[test_edit_work = {}; test_redraw_requests = {}]])
        end
        local previous = frame().serial
        eq(#input, request(channel, "nvim_input", input), "queued input " .. input)
        if not stage.move then
          assert(vim.wait(3000, function()
            return frame().serial > previous and frame().prompt == case.direction .. original
          end), "no flushed UI frame for " .. case.direction .. original .. ": " .. vim.inspect(frame().prompt))
        end
        local state
        local deadline = vim.uv.hrtime() + 3000000000
        repeat
          state = search_state()
        until state.changed == original and (not stage.move or state.cursor[1] == stage[3])
          or vim.uv.hrtime() >= deadline
        eq({ case.direction .. original, original, win, { 1, #case.lines } },
          { state.prompt, state.changed, state.win, state.visible }, "processed edit in the same visible window")
        eq({ true, case.hlsearch, case.wrap == true }, state.options, "search options after edit")
        if stage.move then
          eq({ stage[3], 0 }, state.cursor, "candidate moved before editing")
        end
        if other and not native then
          for _, redraw in ipairs(state.redraws) do
            eq(win, redraw.win, "redraw request targets only the search window")
            eq(nil, redraw.buf, "redraw must not target all windows showing this buffer")
          end
          if not stage.move then
            local expected = { convert = 1 }
            if stage[3] then
              expected.searchpos, expected.matchstrpos = 1, 1
            elseif not stage[5] then
              expected.searchpos = case.hlsearch and 2 or 1
            end
            eq(expected, state.work, "conversion and search work for " .. original)
          end
        end
        observations[index] = { cells = rendered(locations, case.lines), state = state }
        if other then
          local actual = rendered(other_locations, other_lines)
          if case.other_window == "different" then
            eq(other_plain, actual, "unrelated window retains its existing display")
          end
          for _, cells in ipairs(actual) do
            for _, cell in ipairs(cells) do
              assert(cell[2] ~= highlight_colors.selected and cell[2] ~= highlight_colors.other,
                "Migemo color leaked into the other window")
            end
          end
        end
      end
    end
    if case.confirm and not native then
      local input = "<CR>"
      eq(#input, request(channel, "nvim_input", input), "queued confirmation after collecting the preview")
      local deadline = vim.uv.hrtime() + 3000000000
      repeat
        observations.confirmation = exec([[return { vim.fn.getcmdtype(), vim.v.errmsg }]])
      until observations.confirmation[1] == "" or vim.uv.hrtime() >= deadline
    end
  end, nil, redraw)
  return observations
end

local function check_highlight_edits(case, actual, native)
  local failures = {}
  for index, stage in ipairs(case.stages) do
    if not stage.move then
      local selected, matching, control = stage[3], stage[4], stage[5]
      local expected = control and native[index].cells or {}
      if not control then
        local response = actual[index].state.request
        eq({ "response", stage[2] }, { response[1], response[2] }, "conversion completed for " .. stage[2])
        local regex = vim.regex([[\m\C]] .. response[3])
        for row, text in ipairs(case.lines) do
          local prefix = matching[row] or 0
          local color = row == selected and "selected" or case.hlsearch and "other" or "plain"
          expected[row] = highlight_cells(text, prefix, color)
          local first, last = regex:match_str(text)
          local width = first and vim.fn.strdisplaywidth(text:sub(first + 1, last)) or 0
          eq(prefix, width, ("fixture match width for %s on row %d"):format(stage[2], row))
          assert(not first or first == 0, "fixture match must be at the start of the line")
        end
      end
      for row, cells in ipairs(expected) do
        if row ~= stage.unprobed_row and not vim.deep_equal(cells, actual[index].cells[row]) then
          failures[#failures + 1] = ("%s row %d: expected %s, got %s"):format(
            actual[index].state.prompt, row, vim.inspect(cells), vim.inspect(actual[index].cells[row]))
        end
      end
      if selected then
        eq({ selected, 0 }, actual[index].state.cursor, "selected cursor for " .. stage[2])
      end
    end
  end
  if case.confirm and (actual.confirmation[1] ~= "" or not actual.confirmation[2]:find("E486:", 1, true)) then
    failures[#failures + 1] = "expected E486 after confirmation, got " .. vim.inspect(actual.confirmation)
  end
  assert(#failures == 0, table.concat(failures, "\n"))
end

function tests.incsearch_asakusa_clears_both_colors_on_exclusion_without_redraw()
  local case = {
    direction = "/", origin = 1, hlsearch = true, wrap = true, confirm = true,
    lines = { "開始|", "浅草|", "浅草|" },
    stages = { { [[/\Vasaku]], [[\Vasaku]], 2, { [2] = 4, [3] = 4 } }, { "s", [[\Vasakus]], nil, {}, true } },
  }
  local native = observe_highlight_edits(case, true)
  local actual = observe_highlight_edits(case, false)
  eq("response", actual[1].state.request[1], "asaku was converted")
  eq(actual[1].state.request, actual[2].state.request, "asakus did not request a conversion")
  eq(0, actual[2].state.matches, "no Migemo matches are registered after exclusion")
  check_highlight_edits(case, actual, native)
end

function tests.incsearch_regex_suffix_preserves_native_colors_without_redraw()
  local case = {
    direction = "/", origin = 1, hlsearch = true,
    lines = { "開始|", "東京|", "toukyou suffix", "東京|" },
    stages = { { "/toukyou", "toukyou", 2, { [2] = 4, [3] = 7, [4] = 4 }, unprobed_row = 3 },
      { ".*", "toukyou.*", nil, {}, true } },
  }
  local native = observe_highlight_edits(case, true)
  eq(highlight_cells("toukyou suffix", 14, "native_selected"), native[2].cells[3], "visible native regex match")
  check_highlight_edits(case, observe_highlight_edits(case, false), native)
end

function tests.incsearch_no_match_clears_colors_and_delete_restores_them_without_redraw()
  local failures = {}
  for _, direction in ipairs({ "/", "?" }) do
    for _, hlsearch in ipairs({ true, false }) do
      local selected = direction == "/" and 4 or 2
      local matches = { [1] = 4, [2] = 4, [4] = 4, [5] = 4 }
      local case = {
        direction = direction, origin = 3, hlsearch = hlsearch,
        lines = { "東京|", "東京|", "開始|", "東京|", "東京|" },
        stages = {
          { direction .. "toukyou", "toukyou", selected, matches },
          { "n", "toukyoun", nil, {} },
          { "<BS>", "toukyou", selected, matches },
        },
      }
      local ok, err = pcall(check_highlight_edits, case, observe_highlight_edits(case, false))
      if not ok then
        failures[#failures + 1] = direction .. " hlsearch=" .. tostring(hlsearch) .. "\n" .. err
      end
    end
  end
  assert(#failures == 0, table.concat(failures, "\n"))
end

function tests.incsearch_asakusa_reactivates_after_deleting_the_excluded_suffix_without_redraw()
  local failures = {}
  for _, direction in ipairs({ "/", "?" }) do
    for _, hlsearch in ipairs({ true, false }) do
      local selected = direction == "/" and 4 or 2
      local matches = { [1] = 4, [2] = 4, [4] = 4, [5] = 4 }
      local case = {
        direction = direction, origin = 3, hlsearch = hlsearch,
        lines = { "浅草|", "浅草|", "開始|", "浅草|", "浅草|" },
        stages = {
          { direction .. [[\Vasaku]], [[\Vasaku]], selected, matches },
          { "s", [[\Vasakus]], nil, {}, true },
          { "<BS>", [[\Vasaku]], selected, matches },
        },
      }
      local native = observe_highlight_edits(case, true)
      local ok, err = pcall(check_highlight_edits, case, observe_highlight_edits(case, false), native)
      if not ok then
        failures[#failures + 1] = direction .. " hlsearch=" .. tostring(hlsearch) .. "\n" .. err
      end
    end
  end
  assert(#failures == 0, table.concat(failures, "\n"))
end

function tests.incsearch_edit_changes_match_roles_and_counts_without_redraw()
  local failures = {}
  for _, direction in ipairs({ "/", "?" }) do
    for _, hlsearch in ipairs({ true, false }) do
      for _, nearest in ipairs({ "東京", "東大" }) do
        local first, second, origin = 2, 3, 1
        if direction == "?" then
          first, second, origin = 2, 1, 3
        end
        local lines = { [origin] = "開始|", [first] = nearest .. "|" }
        lines[second] = nearest == "東京" and "東大|" or "東京|"
        local selected = nearest == "東京" and first or second
        local all = { [first] = 4, [second] = 4 }
        local tokyo = { [selected] = 4 }
        local case = {
          direction = direction, origin = origin, hlsearch = hlsearch, lines = lines, nohlsearch = true,
          stages = {
            { direction .. "tou", "tou", first, all },
            { "kyou", "toukyou", selected, tokyo },
            { "n", "toukyoun", nil, {} },
            { "<BS>", "toukyou", selected, tokyo },
            { "<BS><BS><BS><BS>", "tou", first, all },
          },
        }
        local ok, err = pcall(check_highlight_edits, case, observe_highlight_edits(case, false))
        if not ok then
          failures[#failures + 1] = direction .. " hlsearch=" .. tostring(hlsearch) .. " nearest=" .. nearest .. "\n" .. err
        end
      end
    end
  end
  assert(#failures == 0, table.concat(failures, "\n"))
end

function tests.incsearch_edit_matrix_updates_visible_colors_without_redraw()
  local tokyo = { [2] = 4, [3] = 4, [6] = 4, [7] = 4 }
  local tou = vim.tbl_extend("force", tokyo, { [4] = 4, [8] = 4 })
  local kana = { [1] = 5, [9] = 5 }
  local matrix = {
    { "PC-01", "?", false, "different", "toukyou", 3, nil, "<BS><BS><BS><BS>", "tou", 4, tou },
    { "PC-02", "?", true, "same", "toukyou", 3, 2, "n", "toukyoun", nil, {} },
    { "PC-03", "/", false, "same", "toukyou", 6, 7, "<C-u>", "", nil, {}, true },
    { "PC-04", "/", true, "different", "tou", 6, 7, "kyou", "toukyou", 6, tokyo },
    { "PC-05", "/", true, "different", "toukyou", 6, nil, ".*", "toukyou.*", nil, {}, true },
    { "PC-06", "?", true, "same", "toukyou", 3, nil, "<C-u>東京.*", "東京.*", nil, {}, true },
    { "PC-07", "/", false, "same", "toukyou", 6, nil, "n", "toukyoun", nil, {} },
    { "PC-08", "/", false, "different", "toukyou", 6, 7, "<C-u>momo", "momo", nil, {} },
    { "PC-09", "?", false, "same", "toukyou", 3, 2, "<C-u>kana", "kana", 1, kana },
    { "PC-10", "/", true, "different", "toukyou", 6, nil, "<Home><Del>", "oukyou", nil, {} },
  }
  local failures = {}
  for _, entry in ipairs(matrix) do
    local id, direction, hlsearch, other, before, selected, moved, input, after, target, matches, control =
      unpack(entry, 1, 12)
    local before_matches = before == "tou" and tou or tokyo
    local regex_suffix = id == "PC-05"
    if regex_suffix then
      before_matches = vim.tbl_extend("force", before_matches, { [10] = 7 })
    end
    local stages = { { direction .. before, before, selected, before_matches, unprobed_row = regex_suffix and 10 or nil } }
    if moved then
      stages[#stages + 1] = {
        direction == "/" and "<C-g>" or "<C-t>", before, moved, before_matches, move = true,
      }
    end
    stages[#stages + 1] = { input, after, target, matches, control }
    local case = {
      direction = direction, origin = 5, hlsearch = hlsearch, other_window = other,
      lines = { "記-号|", "東京|", "東京|", "東大|", "開始|", "東京|", "東京|", "東大|", "記-号|",
        regex_suffix and "toukyou suffix" or "境界|" },
      stages = stages,
    }
    local ok, err = pcall(function()
      local native = control and observe_highlight_edits(case, true)
      check_highlight_edits(case, observe_highlight_edits(case, false), native)
    end)
    if not ok then
      failures[#failures + 1] = id .. "\n" .. err
    end
  end
  assert(#failures == 0, table.concat(failures, "\n"))
end

function tests.incsearch_routes_visual_operator_and_public_conversion_through_the_selected_match()
  for _, entry in ipairs({ "v", "d", "c", "plug" }) do
    with_editor(function(exec, channel)
      if entry == "plug" then
        exec([[vim.keymap.set("c", "<CR>", ... .. "<CR>")]], assert(vim.env.MIGEMO_TEST_PLUG))
      end
      configure_incsearch(exec, { true, true, false })
      buffer(exec, { "前", "前東京後", "間", "前東京後" }, 1)
      local prefix = entry == "plug" and "" or entry
      eq({ 2, 3 }, search_input_step(exec, channel, prefix .. "/toukyou", "/", "toukyou").cursor, entry .. " preview")
      eq({ 4, 3 }, search_input_step(exec, channel, "<C-g>", "/", "toukyou").cursor, entry .. " moved selection")
      finish_search_input(exec, channel, "<CR>")
      local state = exec([[return { vim.fn.mode(), vim.api.nvim_win_get_cursor(0),
        vim.api.nvim_buf_get_lines(0, 0, -1, false), vim.fn.line("v") }]])
      if entry == "d" or entry == "c" then
        eq({ "東京後" }, state[3], entry .. " runs the operator to the selected match, excluding the match")
        eq(entry == "c" and "i" or "n", state[1], entry .. " reaches the expected final mode")
      else
        eq({ 4, 3 }, state[2], entry .. " confirms the moved selection")
        if entry == "v" then
          eq({ "v", 1 }, { state[1], state[4] }, "visual selection retains the starting anchor")
        end
      end
      local saved = confirmed_pattern(exec)
      assert(saved[2] ~= "toukyou" and saved[2] == saved[1], entry .. " saved the Converted expression")
    end)
  end
end

function tests.incsearch_oversized_confirmation_displays_original_instead_of_expansion()
  local frames, redraw = screen_observer(80, 24)
  local original = string.rep("n", 180)
  local marker = "MIGEMOEXPANSION0123456789"
  local response = [[\%(東京]] .. string.rep([[\|]] .. marker, 90) .. [[\)]]
  with_editor(function(exec, channel, request)
    request(channel, "nvim_ui_attach", 80, 24, { ext_linegrid = true })
    exec([[
      local root, original, response = ...
      vim.opt.runtimepath:prepend(root)
      vim.o.incsearch = true
      vim.fn["goda#register"] = function() end
      vim.fn["goda#request"] = function(_, method, word)
        assert(method == "query" and word == original:sub(1, #word))
        return word == original and response or word
      end
      vim.cmd.runtime("plugin/goda_migemo.lua")
    ]], root, original, response)
    watch_search_input(exec)
    watch_search_changes(exec)
    buffer(exec, { "開始", "東京", "東京" }, 1)
    eq({ 2, 0 }, search_input_step(exec, channel, "/" .. original, "/", original, request).cursor,
      "long input reaches its first converted match")
    local frame_start = #frames + 1
    request(channel, "nvim_input", "<CR>")
    assert(vim.wait(3000, function()
      for i = frame_start, #frames do
        assert(not frames[i]:find(marker, 1, true), "expanded pattern was displayed")
        if frames[i]:gsub("\n", ""):find("/" .. original, 1, true)
          and exec([[return vim.fn.getcmdtype() == ""]]) then
          return true
        end
      end
    end), "full original was not displayed at confirmation")
    eq({ 2, 0 }, exec([[return vim.api.nvim_win_get_cursor(0)]]), "oversized prompt does not move to next match")
    eq({ [[\m\C]] .. response, [[\m\C]] .. response, 1 }, confirmed_pattern(exec), "oversized Converted is saved")
  end, nil, redraw)
end

function tests.incsearch_each_exit_leaves_subsequent_searches_independent()
  for _, ending in ipairs({ "selected", "unselected", "cancel", "plain" }) do
    with_editor(function(exec, channel)
      configure_incsearch(exec, { true, false, false })
      local lines = { "東京", "開始", "東京", "東京", "toukyou" }
      local origin = ending == "unselected" and 5 or 2
      buffer(exec, lines, origin)
      local cells = { { 1, 0 }, { 3, 0 }, { 4, 0 }, { 5, 0 } }
      local undecorated = search_cells(exec, cells)
      eq(ending == "unselected" and 5 or 3,
        search_input_step(exec, channel, "/toukyou", "/", "toukyou").cursor[1], ending .. " initial state")
      local exit = ending == "cancel" and "<Esc>" or ending == "plain" and "<C-j>" or "<CR>"
      finish_search_input(exec, channel, exit)
      eq(undecorated, search_cells(exec, cells), ending .. " leaves no displayed temporary highlights")
      eq({ 4, 0 }, keys(exec, "4G").cursor, ending .. " leaves standard movement available")
      eq({ 4, 0 }, search_input_step(exec, channel, "?toukyou.*", "?", "toukyou.*").cursor,
        ending .. " leaves no dedicated selection in the next excluded search")
      eq(undecorated, search_cells(exec, cells), ending .. " leaves no stale highlights in the excluded search")
      finish_search_input(exec, channel, "<Esc>")
      eq({ 3, 0 }, search_input_step(exec, channel, "?toukyou", "?", "toukyou").cursor,
        ending .. " next eligible search selects from the new origin")
    end)
  end
end

function tests.incsearch_tail_append_and_middle_insert_select_from_origin_after_moving()
  for _, direction in ipairs({ "/", "?" }) do
    with_editor(function(exec, channel)
      configure_incsearch(exec, { true, false, false })
      local line = "東京 toukyoun"
      buffer(exec, { line, line, line, "開始", line, line, line }, 4)
      local step = direction == "/" and 1 or -1
      local key = step == 1 and "<C-g>" or "<C-t>"
      local function at(input, word, row, col)
        eq({ row, col }, search_input_step(exec, channel, input, direction, word).cursor,
          direction .. " location after " .. input)
      end
      local origin, nearest, far = 4, 4 + step, 4 + 2 * step
      local original_col = step == 1 and 0 or 7
      at(direction .. "toukyou", "toukyou", nearest, original_col)
      search_input_step(exec, channel, key, direction, "toukyou")
      search_input_step(exec, channel, key, direction, "toukyou")
      at("n", "toukyoun", origin + step, 7)
      at(key, "toukyoun", far, 7)
      at(key, "toukyoun", 4 + 3 * step, 7)
      at("<BS>", "toukyou", nearest, original_col)
      search_input_step(exec, channel, key, direction, "toukyou")
      search_input_step(exec, channel, key, direction, "toukyou")
      at("<Home><Right><Right><Del>", "tokyou", origin, 0)
      at("u", "toukyou", nearest, original_col)
    end)
  end
end

function tests.incsearch_reselects_after_moving_within_a_line_or_offscreen()
  for _, direction in ipairs({ "/", "?" }) do
    for _, same_line in ipairs({ false, true }) do
      with_editor(function(exec, channel)
        configure_incsearch(exec, { true, false, false })
        local forward = direction == "/"
        local move = forward and "<C-g>" or "<C-t>"
        local positions
        if same_line then
          buffer(exec, { "東京 東京 東京 | 東京 東京 東京" }, 1)
          exec([[vim.api.nvim_win_set_cursor(0, { 1, 21 })]])
          positions = forward and { { 1, 23 }, { 1, 30 }, { 1, 37 } } or { { 1, 14 }, { 1, 7 }, { 1, 0 } }
        else
          local lines = {}
          for row = 1, 120 do
            lines[row] = "中間"
          end
          local rows = forward and { 118, 119, 120 } or { 3, 2, 1 }
          positions = {}
          for _, row in ipairs(rows) do
            lines[row] = "東京"
            positions[#positions + 1] = { row, 0 }
          end
          buffer(exec, lines, 60)
          exec([[vim.cmd("normal! zz"); vim.cmd.redraw()]])
          eq(0, exec([[return vim.fn.screenpos(0, ..., 1).row]], rows[1]), "first hit starts offscreen")
        end
        local first = search_input_step(exec, channel, direction .. "toukyou", direction, "toukyou")
        eq(positions[1], first.cursor, "initial selection from the search origin")
        for i = 2, 3 do
          eq(positions[i], search_input_step(exec, channel, move, direction, "toukyou").cursor,
            "move to distinct match " .. i)
        end
        eq(positions[1], search_input_step(exec, channel, "<Home>\\c", direction, [[\ctoukyou]]).cursor,
          "editing selects again from the original position")
      end)
    end
  end
end

function tests.incsearch_repeat_after_zero_match_confirmation_stays_at_origin()
  for _, direction in ipairs({ "/", "?" }) do
    for _, repeat_key in ipairs({ "n", "N" }) do
      with_editor(function(exec, channel)
        configure_incsearch(exec, { true, true, true })
        buffer(exec, { "前", "開始", "後" }, 2)
        eq({ 2, 0 }, search_input_step(exec, channel, direction .. "toukyou", direction, "toukyou").cursor,
          "no initial match")
        assert(shows_no_match(finish_search_input(exec, channel, "<CR>")), "confirmation reports no match")
        local saved = confirmed_pattern(exec)
        assert(saved[2] ~= "toukyou" and saved[1] == saved[2], "zero-match confirmation saves Converted")
        local repeated = keys(exec, repeat_key)
        eq({ 2, 0 }, repeated.cursor, "repeat does not move without a match")
        eq(saved, confirmed_pattern(exec), "repeat preserves search direction and Converted")
      end)
    end
  end
end

local names = arg
if #names == 0 then
  names = vim.tbl_keys(tests)
  table.sort(names)
end
local failed = false
for _, name in ipairs(names) do
  local test = assert(tests[name], "unknown test: " .. name)
  local ok, err = xpcall(test, debug.traceback)
  if ok then
    print("PASS " .. name)
  else
    failed = true
    print("FAIL " .. name .. "\n" .. err)
  end
end
if failed then
  vim.cmd.cquit()
end
