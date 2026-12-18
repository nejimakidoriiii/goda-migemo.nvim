local parse = require("goda_migemo.input")
local rpc = require("goda_migemo.rpc")
local M = {}

function M.convert(quiet)
  local direction = vim.fn.getcmdtype()
  if direction ~= "/" and direction ~= "?" then
    return
  end

  local word, case = parse(vim.fn.getcmdline())
  if not word then
    return
  end
  local ok, expression = pcall(rpc.pattern, word, case)
  if not ok then
    if not quiet then
      rpc.notify(expression)
    end
    return
  end
  return expression
end

function M.jump(opts)
  require("goda_migemo.jump")(opts)
end

return M
