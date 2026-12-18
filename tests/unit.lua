vim.opt.runtimepath:prepend(vim.fn.getcwd())
local parse = require("goda_migemo.input")

local benchmark = dofile("tests/benchmark_incsearch_stats.lua")
local samples = { { ms = 5 }, { ms = 1 }, { ms = 3 }, { ms = 2 }, { ms = 9, error = "invalid" } }
local summary, count = benchmark.summarize(samples)
assert(summary == nil and count == 4, "four valid measurements are insufficient")
samples[#samples + 1] = { ms = 4 }
assert(vim.deep_equal(benchmark.summarize(samples), { count = 5, min = 1, max = 5, median = 3 }))
samples[#samples + 1] = { ms = 6 }
assert(vim.deep_equal(benchmark.summarize(samples), { count = 6, min = 1, max = 6, median = 3.5 }))
for _, case in ipairs({
  { 10, 14, 1, 5, "improved" },
  { 1, 5, 10, 14, "regressed" },
  { 1, 5, 5, 9, "inconclusive" },
  { 1, 9, 3, 7, "inconclusive" },
  { 1, 5, 1, 5, "inconclusive" },
}) do
  assert(benchmark.compare({ min = case[1], max = case[2] }, { min = case[3], max = case[4] }) == case[5])
end

for _, case in ipairs({
  { "Toukyou", "Toukyou" },
  { "n", "n" },
  { "-", "-" },
  { [[\v\ctoukyou]], "toukyou", [[\c]] },
  { [[\C\Vtoukyou]], "toukyou", [[\C]] },
  { "", nil },
  { "abc", nil },
  { "東京", nil },
  { "toukyou.*", nil },
  { [[toukyou\c]], nil },
  { [[\c\Ctoukyou]], nil },
  { [[\v\mtoukyou]], nil },
}) do
  local word, modifier = parse(case[1])
  assert(word == case[2] and modifier == case[3], vim.inspect(case))
end

local convert = require("goda_migemo").convert
local calls = 0
local function unexpected()
  calls = calls + 1
  error("unexpected call to goda.vim")
end
vim.fn["goda#register"] = unexpected
vim.fn["goda#request"] = unexpected
vim.keymap.set("c", "<F5>", convert)
for _, input in ipairs({ ":let g:ordinary_command = 1<F5><CR>", [=[/toukyou\c<F5><C-c>]=] }) do
  vim.api.nvim_feedkeys(vim.keycode(input), "mx", false)
end
assert(vim.g.ordinary_command == 1 and calls == 0, "non-search or excluded input reached goda.vim")

local rpc = require("goda_migemo.rpc")
local registrations, words = 0, {}
vim.fn["goda#register"] = function(plugin)
  assert(plugin == "goda_migemo")
  registrations = registrations + 1
end
vim.fn["goda#request"] = function(plugin, method, word)
  assert(plugin == "goda_migemo" and method == "query")
  words[#words + 1] = word
  return [[\%(東京\|TOKYO\)]]
end
vim.o.ignorecase, vim.o.smartcase = true, true
assert(vim.regex(rpc.pattern("Toukyou")):match_str("tokyo") == nil, "smartcase keeps an uppercase query sensitive")
assert(vim.regex(rpc.pattern("Toukyou", [[\c]])):match_str("tokyo") == 0, "explicit case overrides smartcase")
assert(registrations == 1 and vim.deep_equal(words, { "Toukyou", "Toukyou" }), "shared registration and raw word")

local candidates = require("goda_migemo.candidates")
vim.fn["goda#request"] = function()
  return "X"
end
local origin = { win = 1, buf = 1, row = 10, col = 6 }
local lines = {
  { win = 1, buf = 1, row = 9, order = 1, text = "   X  X" },
  { win = 1, buf = 1, row = 10, order = 1, text = "X     X  X" },
  { win = 1, buf = 1, row = 11, order = 1, text = "      X  X" },
  { win = 2, buf = 2, row = 1, order = 2, text = "X" },
  { win = 2, buf = 2, row = 2, order = 2, text = "X  X" },
  { win = 3, buf = 3, row = 1, order = 3, text = "X" },
  { win = 4, buf = 1, row = 10, order = 4, text = "X     X  X" },
}
local positions = vim.tbl_map(function(hit) return { hit.win, hit.row, hit.col } end,
  candidates.find("toukyou", origin, lines))
assert(vim.deep_equal({
  { 1, 10, 9 }, { 1, 10, 0 }, { 1, 9, 6 }, { 1, 11, 6 }, { 1, 9, 3 }, { 1, 11, 9 },
  { 2, 1, 0 }, { 2, 2, 0 }, { 2, 2, 3 }, { 3, 1, 0 }, { 1, 10, 6 },
}, positions), "Migemo distance, tie-break, window order and duplicate origin: " .. vim.inspect(positions))

vim.fn["goda#request"] = function()
  return [[\(]]
end
assert(not pcall(rpc.pattern, "toukyou"), "a malformed Vim expression must not reach consumers")

vim.fn["goda#request"] = function()
  return "東京"
end
vim.o.incsearch = false
vim.keymap.set("x", "N", "<Esc>")
vim.cmd.runtime("plugin/goda_migemo.lua")
vim.api.nvim_buf_set_lines(0, 0, -1, false, { "開始", "東京", "東京" })
vim.api.nvim_win_set_cursor(0, { 1, 0 })
vim.api.nvim_feedkeys(vim.keycode("/toukyou<CR>"), "mx", false)
local pattern = vim.fn.getreg("/")
assert(vim.fn.maparg("N", "x") == "<Esc>", "existing visual mapping was replaced")
local repeat_key = vim.fn.maparg("N", "n", false, true).callback
local attach, detach, echo = vim.ui_attach, vim.ui_detach, vim.api.nvim_echo
local handler, shown
vim.ui_attach = function(_, _, callback) handler = callback end
vim.ui_detach = function() handler = nil end
vim.api.nvim_echo = function(chunks) shown = chunks[1][1] end

assert(repeat_key() == "N" and handler, "the matching expression must use the repeat display and native key")
assert(not handler("msg_show", "empty", {}), "unrelated messages must pass through")
assert(handler("msg_show", "search_cmd", { { 0, "?" .. pattern } }), "expanded search prompt was not consumed")
assert(handler("msg_show", "search_count", { { 0, "?" .. pattern .. " W [2/2]" } }), "count was not consumed")
assert(vim.wait(1000, function() return shown ~= nil end) and not handler, "repeat did not finish and detach")
assert(shown:find("?", 1, true), "missing backward direction")
assert(shown:find("toukyou", 1, true), "missing original input")
assert(shown:find("[2/2]", 1, true), "missing count")
assert(shown:match("%f[%a]W%f[%A]"), "missing wrap warning")
assert(not shown:find(pattern, 1, true), "expanded expression was displayed")

shown = nil
vim.fn.setreg("/", "別")
assert(repeat_key() == "N" and not handler and not shown, "a different pattern must use only the native key")
vim.ui_attach, vim.ui_detach, vim.api.nvim_echo = attach, detach, echo

vim.o.incsearch, vim.o.hlsearch, vim.o.wrapscan = true, false, true
vim.api.nvim_win_set_cursor(0, { 1, 0 })
local preview_positions = {}
vim.keymap.set("c", "<F6>", function()
  preview_positions[#preview_positions + 1] = vim.api.nvim_win_get_cursor(0)
end)
vim.api.nvim_feedkeys(vim.keycode("/toukyou<F6><C-g><F6><C-g><F6><C-c>"), "mx", false)
assert(vim.deep_equal(preview_positions, { { 2, 0 }, { 3, 0 }, { 2, 0 } }),
  "search with incsearch and wrapscan enabled must select, move and wrap")
assert(vim.deep_equal(vim.api.nvim_win_get_cursor(0), { 1, 0 }), "cancellation must restore the origin")
assert(vim.fn.getreg("/") == "別", "preview and cancellation must preserve the last search")

local notices = {}
vim.notify = function(message) notices[#notices + 1] = message end
vim.fn["goda#request"] = function() error("injected failure") end
vim.api.nvim_buf_set_lines(0, 0, -1, false, { "開始", "toukyou" })
vim.api.nvim_feedkeys(vim.keycode("/toukyou<C-c>"), "mx", false)
local settled = false
vim.schedule(function() settled = true end)
assert(vim.wait(1000, function() return settled end), "scheduled preview work did not finish")
assert(#notices == 0, "preview must not notify on conversion failure")
vim.api.nvim_feedkeys(vim.keycode("/toukyou<CR>"), "mx", false)
assert(vim.wait(1000, function() return #notices == 1 end), "Enter must notify on conversion failure")
assert(vim.fn.getreg("/") == "toukyou" and vim.fn.line(".") == 2, "failed conversion must search the original")
