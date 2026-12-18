local stats = dofile("tests/benchmark_incsearch_stats.lua")
local uv = vim.uv
local cases, by_condition = {}, {}

local function add(id, lines, distance, density, direction, highlight, operation, expression)
  local key = table.concat({ lines, distance, density, direction, highlight, operation, expression }, "/")
  if by_condition[key] then
    by_condition[key].ids[#by_condition[key].ids + 1] = id
    return
  end
  local case = {
    ids = { id }, lines = lines, distance = distance, density = density, direction = direction,
    highlight = highlight == "On", operation = operation, expression = expression, key = key,
  }
  by_condition[key], cases[#cases + 1] = case, case
end

for i, row in ipairs({
  { 1000000, "Far", "Dense", "Backward", "On", "Move", "Migemo" },
  { 10000, "Absent", "NA", "Forward", "Off", "Edit", "Simple" },
  { 100000, "Near", "Sparse", "Forward", "On", "Move", "Simple" },
  { 1000000, "Absent", "NA", "Backward", "Off", "Edit", "Migemo" },
  { 10000, "Far", "Sparse", "Forward", "On", "Edit", "Migemo" },
  { 100000, "Absent", "NA", "Backward", "Off", "Move", "Migemo" },
  { 10000, "Near", "Dense", "Backward", "Off", "Edit", "Migemo" },
  { 1000000, "Far", "Sparse", "Backward", "Off", "Edit", "Simple" },
  { 100000, "Far", "Dense", "Forward", "On", "Edit", "Simple" },
  { 10000, "Absent", "NA", "Forward", "On", "Move", "Simple" },
  { 1000000, "Near", "Dense", "Forward", "On", "Move", "Migemo" },
}) do
  add(("PC-%02d"):format(i), unpack(row))
end

for _, lines in ipairs({ 10000, 100000, 1000000 }) do
  for _, distance in ipairs({ "Near", "Far", "Absent" }) do
    add(("B-S-%d-%s"):format(lines, distance), lines, distance, distance == "Absent" and "NA" or "Sparse",
      "Forward", "Off", "Edit", "Simple")
  end
  for _, density in ipairs({ "Sparse", "Dense" }) do
    for _, highlight in ipairs({ "Off", "On" }) do
      add(("B-D-%d-%s-%s"):format(lines, density, highlight), lines, "Near", density,
        "Forward", highlight, "Edit", "Simple")
    end
  end
end

for _, direction in ipairs({ "Forward", "Backward" }) do
  for _, highlight in ipairs({ "Off", "On" }) do
    for _, operation in ipairs({ "Edit", "Move" }) do
      for _, expression in ipairs({ "Simple", "Migemo" }) do
        add(table.concat({ "B-X", direction, highlight, operation, expression }, "-"),
          1000000, "Near", "Dense", direction, highlight, operation, expression)
      end
    end
  end
end

local function with_editor(run)
  local home = vim.fn.tempname()
  vim.fn.mkdir(home)
  local id, flushes = 0, 0
  local responses, unpack_message = {}, vim.mpack.Unpacker()
  local channel = vim.fn.jobstart({ vim.v.progpath, "--embed", "--headless", "-u", "NONE", "-i", "NONE" }, {
    env = {
      HOME = home, XDG_CONFIG_HOME = home .. "/config", XDG_DATA_HOME = home .. "/data",
      XDG_STATE_HOME = home .. "/state", XDG_CACHE_HOME = home .. "/cache",
    },
    on_stdout = function(_, data)
      local chunk = table.concat(vim.tbl_map(function(line) return line:gsub("\n", "\0") end, data), "\n")
      local offset = 1
      while offset <= #chunk do
        local msg
        msg, offset = unpack_message(chunk, offset)
        if msg and msg[1] == 1 then
          responses[msg[2]] = msg
        elseif msg and msg[1] == 2 and msg[2] == "redraw" then
          for _, event in ipairs(msg[3]) do
            if event[1] == "flush" then flushes = flushes + 1 end
          end
        end
      end
    end,
  })
  local ok, value = pcall(function()
    assert(channel > 0, "Neovim startup failed")
    local function request(method, ...)
      id = id + 1
      vim.fn.chansend(channel, vim.mpack.encode({ 0, id, method, { ... } }))
      assert(vim.wait(30000, function() return responses[id] ~= nil end, 1), "no response to " .. method)
      local msg = responses[id]
      responses[id] = nil
      assert(msg[3] == vim.NIL, vim.inspect(msg[3]))
      return msg[4]
    end
    local function exec(code, ...)
      return request("nvim_exec_lua", code, { ... })
    end
    request("nvim_ui_attach", 80, 24, { ext_linegrid = true })
    return run(exec, request, function() return flushes end)
  end)
  if channel > 0 then
    vim.fn.jobstop(channel)
    vim.fn.jobwait({ channel }, 2000)
  end
  vim.fn.delete(home, "rf")
  if not ok then return { error = tostring(value) } end
  return value
end

local function validate(result)
  if not result.executed then return "operation not executed" end
  if not result.flushed then return "no corresponding screen update" end
  if not result.correct then return "incorrect search state" end
end

local function correct_highlights(other_row, highlight, attrs)
  return attrs.selected ~= nil and attrs.selected_padding ~= nil and attrs.selected ~= attrs.selected_padding
    and (other_row == 0 or (attrs.other ~= nil and attrs.other_padding ~= nil
      and (attrs.other ~= attrs.other_padding) == highlight and attrs.other ~= attrs.selected))
end

local function measure(root, case)
  return with_editor(function(exec, request, flushes)
    local setup = exec([[
      local root, case = ...
      local migemo = case.expression == "Migemo"
      local word, text = migemo and "toukyou" or "kana", migemo and "東京" or "kana"
      local step = case.direction == "Forward" and 1 or -1
      local base = case.lines / 2
      local moving = case.operation == "Move"
      local origin = moving and base - step or base
      local absent = case.distance == "Absent"
      local target = absent and 0 or base + step * (case.distance == "Near" and 1 or case.lines / 4)
      local lines = {}
      for i = 1, case.lines do lines[i] = "filler  " end
      if not absent then
        for row = target, case.density == "Dense" and (step == 1 and case.lines or 1) or target, step do
          lines[row] = text .. " padding"
        end
        if moving then lines[base] = text .. " padding" end
      end
      vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
      vim.api.nvim_win_set_cursor(0, { origin, 0 })
      vim.o.incsearch, vim.o.hlsearch, vim.o.wrapscan, vim.o.cpo = false, false, false, ""
      vim.o.scrolloff, vim.o.cursorline, vim.o.cursorcolumn = 0, false, false
      vim.g.goda_migemo_incsearch = true
      vim.g.goda_migemo_hlsearch = case.highlight
      vim.g.goda_migemo_wrapscan = false
      vim.opt.runtimepath:prepend(vim.env.GODA_BENCH_RUNTIME)
      vim.opt.runtimepath:prepend(root)
      vim.g.goda_migemo_bin = vim.env.GODA_BENCH_BIN
      vim.env.GODA_MIGEMO_DICT = vim.env.GODA_BENCH_DICT
      vim.cmd.runtime("plugin/goda_migemo.lua")
      local rpc = require("goda_migemo.rpc")
      if not migemo then
        local request = rpc.request
        rpc.request = function(method, input)
          if method == "query" then return input end
          return request(method, input)
        end
      end
      local incsearch = require("goda_migemo.incsearch")
      local move = incsearch.move
      _G.benchmark_moves, _G.benchmark_edits, _G.benchmark_steps = 0, 0, 0
      incsearch.move = function(...)
        benchmark_moves = benchmark_moves + 1
        return move(...)
      end
      vim.api.nvim_create_autocmd("CmdlineChanged", { callback = function()
        if vim.fn.getcmdline() == word then benchmark_edits = benchmark_edits + 1 end
      end })
      vim.keymap.set("c", "<F12>", function()
        vim.schedule(function() benchmark_steps = benchmark_steps + 1 end)
      end)
      vim.api.nvim_set_hl(0, "GodaMigemoIncSearch", { bg = 0x224466 })
      vim.api.nvim_set_hl(0, "GodaMigemoSearch", { bg = 0x664422 })
      vim.fn.setreg("z", word)
      local previous = "momo"
      vim.fn.setreg("x", previous)
      return {
        direction = step == 1 and "/" or "?", move = step == 1 and "<C-g>" or "<C-t>",
        target = target, origin = origin, before = moving and not absent and base or 0, word = word,
        previous = previous,
        expression = rpc.pattern(word), width = #text,
        other = case.density == "Dense" and target + step or moving and not absent and base or 0,
      }
    ]], root, case)
    local moving = case.operation == "Move"
    local function send(input)
      assert(request("nvim_input", input) == #input, "input not accepted")
    end
    local function step(number)
      return vim.wait(30000, function()
        return exec([[return benchmark_steps == ...]], number)
      end, 1)
    end
    send(setup.direction .. (moving and "<C-r>z" or "<C-r>x") .. "<F12>")
    assert(step(1), "preparation input not processed")
    assert(exec([[
      local setup, moving = ...
      local preview = require("goda_migemo.incsearch").preview()
      local expected = setup.before == 0 and setup.origin or setup.before
      return preview and vim.fn.getcmdline() == (moving and setup.word or setup.previous)
        and vim.api.nvim_win_get_cursor(0)[1] == expected
        and (preview.selected and preview.selected.row or 0) == setup.before
        and (not moving or preview.expression == setup.expression)
    ]], setup, moving), "incorrect preparation")
    local started = uv.hrtime()
    send((moving and setup.move or "<C-u><C-r>z") .. "<F12>")
    if not step(2) then return { error = validate({}) } end
    local before_flush = flushes()
    request("nvim_command", "redraw!")
    local flushed = vim.wait(3000, function() return flushes() > before_flush end, 1)
    local elapsed = (uv.hrtime() - started) / 1e6
    local executed, correct, attrs = unpack(exec([[
      local setup, moving = ...
      local preview = require("goda_migemo.incsearch").preview()
      local executed = moving and benchmark_moves == 1 or not moving and benchmark_edits == 1
      local cursor = vim.api.nvim_win_get_cursor(0)
      local expected = setup.target == 0 and setup.origin or setup.target
      local correct = preview and preview.expression == setup.expression and vim.fn.getcmdline() == setup.word
        and cursor[1] == expected and cursor[2] == 0
        and (preview.selected and preview.selected.row or 0) == setup.target
      local function attr(row, col)
        local position = vim.fn.screenpos(0, row, col)
        if position.row > 0 then return vim.fn.screenattr(position.row, position.col) end
      end
      local attrs = {}
      if setup.target ~= 0 then
        attrs.selected = attr(setup.target, 1)
        attrs.selected_padding = attr(setup.target, setup.width + 1)
      end
      if setup.other ~= 0 then
        attrs.other = attr(setup.other, 1)
        attrs.other_padding = attr(setup.other, setup.width + 1)
      end
      return { executed, correct == true, attrs }
    ]], setup, moving))
    correct = correct and (setup.target == 0 or correct_highlights(setup.other, case.highlight, attrs))
    send("<Esc>")
    local ended = vim.wait(3000, function()
      return exec([[return vim.fn.getcmdtype() == "" and require("goda_migemo.incsearch").preview() == nil
        and vim.api.nvim_win_get_cursor(0)[1] == ... and vim.fn.getreg("/") == ""]], setup.origin)
    end, 1)
    return {
      ms = elapsed, error = validate({ executed = executed, flushed = flushed, correct = correct and ended }),
      setup = setup,
    }
  end)
end

if arg[1] == "--self-test" then
  for _, invalid in ipairs({
    { executed = false, flushed = true, correct = true },
    { executed = true, flushed = false, correct = true },
    { executed = true, flushed = true, correct = false },
  }) do
    assert(validate(invalid))
  end
  assert(not validate({ executed = true, flushed = true, correct = true }))
  for _, case in ipairs({
    { other_row = 249999, highlight = true, other = 2, padding = 0, valid = true },
    { other_row = 249999, highlight = true, other = 0, padding = 0, valid = false },
    { other_row = 249999, highlight = true, valid = false },
    { other_row = 249999, highlight = true, other = 2, valid = false },
    { other_row = 249999, highlight = false, other = 0, padding = 0, valid = true },
    { other_row = 249999, highlight = false, other = 2, padding = 0, valid = false },
    { other_row = 0, highlight = true, valid = true },
  }) do
    local correct = correct_highlights(case.other_row, case.highlight, {
      selected = 1, selected_padding = 0, other = case.other, other_padding = case.padding,
    })
    assert(correct == case.valid)
    local sample = { ms = 100, error = validate({ executed = true, flushed = true, correct = correct }) }
    assert((sample.error == nil) == case.valid)
    local summary, count = stats.summarize({ { ms = 1 }, { ms = 2 }, { ms = 3 }, { ms = 4 }, sample })
    if case.valid then
      assert(summary.count == 5 and summary.max == 100)
    else
      assert(summary == nil and count == 4)
    end
  end
  return
end

local roots = { assert(vim.env.GODA_BENCH_BEFORE), assert(vim.env.GODA_BENCH_AFTER) }
local filter = arg[1] or ""
local count, incomplete = 0, false
local function emit(record)
  io.stdout:write(vim.json.encode(record), "\n")
  io.stdout:flush()
end

for _, case in ipairs(cases) do
  local ids = table.concat(case.ids, ",")
  if ids:find(filter, 1, true) then
    count = count + 1
    local samples = { {}, {} }
    local reference
    for repetition = 1, 5 do
      for side, root in ipairs(roots) do
        local sample = measure(root, case)
        if sample.setup then
          reference = reference or sample.setup
          if not vim.deep_equal(reference, sample.setup) then sample.error = "comparison conditions differ" end
        end
        samples[side][repetition] = sample
        emit({ cases = ids, conditions = case.key, side = side == 1 and "before" or "after",
          repetition = repetition, sample = sample })
      end
    end
    local before, before_count = stats.summarize(samples[1])
    local after, after_count = stats.summarize(samples[2])
    local verdict = before and after and stats.compare(before, after) or "insufficient valid samples"
    incomplete = incomplete or not (before and after)
    emit({ cases = ids, summary = true, before = before or { count = before_count },
      after = after or { count = after_count }, verdict = verdict })
  end
end
assert(count > 0, "no cases matched the filter")
if incomplete then vim.cmd.cquit() end
