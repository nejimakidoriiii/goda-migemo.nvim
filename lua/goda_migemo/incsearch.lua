local M = {}
local selected_group = "GodaMigemoIncSearch"
local other_group = "GodaMigemoSearch"
local sessions = {}
local level = 0

local function current()
  local session = sessions[level]
  if session and vim.api.nvim_get_current_win() == session.win and vim.api.nvim_get_current_buf() == session.buf then
    return session
  end
end

local function nearest(session, expression, step)
  local flags = (step == -1 and "bn" or "n") .. (session.wrap and "w" or "W")
  local pos = vim.fn.searchpos(expression, flags)
  if pos[1] ~= 0 then
    return { row = pos[1], col = pos[2] - 1 }
  end
end

local function restore(session)
  if vim.api.nvim_win_is_valid(session.win) and vim.api.nvim_win_get_buf(session.win) == session.buf then
    vim.api.nvim_win_call(session.win, function() vim.fn.winrestview(session.view) end)
  end
end

local function clear_matches(session)
  if vim.api.nvim_win_is_valid(session.win) then
    if session.selected_match then
      vim.fn.matchdelete(session.selected_match, session.win)
    end
    if session.other_match then
      vim.fn.matchdelete(session.other_match, session.win)
    end
  end
  session.selected_match, session.other_match = nil, nil
end

local function place(session, hit)
  if hit then
    vim.api.nvim_win_set_cursor(session.win, { hit.row, hit.col })
  else
    restore(session)
  end
end

local function select(session, preview, hit)
  if session.selected_match then
    vim.fn.matchdelete(session.selected_match, session.win)
    session.selected_match = nil
  end
  preview.selected = hit
  place(session, hit)
  if hit then
    local match = vim.fn.matchstrpos(vim.fn.getline(hit.row), preview.expression, hit.col)
    if match[2] == hit.col and match[3] > hit.col then
      session.selected_match = vim.fn.matchaddpos(selected_group, { { hit.row, hit.col + 1, match[3] - hit.col } },
        20, -1, { window = session.win })
    end
  end
end

function M.start(direction, cmdlevel)
  level = cmdlevel
  if (direction ~= "/" and direction ~= "?") or vim.v.count ~= 0 or not vim.o.incsearch then
    return
  end
  vim.api.nvim_set_hl(0, selected_group, { default = true, link = "IncSearch" })
  vim.api.nvim_set_hl(0, other_group, { default = true, link = "Search" })
  sessions[level] = {
    win = vim.api.nvim_get_current_win(),
    buf = vim.api.nvim_get_current_buf(),
    view = vim.fn.winsaveview(),
    direction = direction,
    highlight = vim.o.hlsearch,
    wrap = vim.o.wrapscan,
  }
end

function M.update()
  local session = current()
  if not session then
    return
  end
  local original = vim.fn.getcmdline()
  if session.original == original then
    if session.preview then
      place(session, session.preview.selected)
    end
    return
  end
  session.original = original
  local expression = require("goda_migemo").convert(true)
  if current() ~= session or vim.fn.getcmdline() ~= original then
    return
  end
  if not expression then
    if session.preview then
      session.preview = nil
      clear_matches(session)
      if not vim.o.incsearch then
        restore(session)
      end
      vim.api.nvim__redraw({ win = session.win, valid = false })
    end
    return
  end
  clear_matches(session)
  restore(session)
  local preview = { expression = expression }
  session.preview = preview
  local first = nearest(session, expression, session.direction == "/" and 1 or -1)
  if session.highlight and (first or (not session.wrap and vim.fn.searchpos(expression, "cnw")[1] ~= 0)) then
    session.other_match = vim.fn.matchadd(other_group, expression, 10, -1, { window = session.win })
  end
  select(session, preview, first)
  vim.api.nvim__redraw({ win = session.win, valid = false })
  vim.schedule(function()
    if current() == session and session.preview == preview and vim.fn.getcmdline() == original then
      place(session, preview.selected)
    end
  end)
end

function M.preview()
  local session = current()
  local preview = session and session.preview
  if preview and session.original == vim.fn.getcmdline() then
    return preview
  end
end

function M.move(step)
  local session = current()
  local preview = M.preview()
  if not preview then
    return
  end
  place(session, preview.selected)
  local hit = nearest(session, preview.expression, step)
  if hit then
    select(session, preview, hit)
  end
  vim.api.nvim__redraw({ win = session.win, valid = false, flush = false })
end

function M.finish(cmdlevel, abort)
  level = cmdlevel - 1
  local session = sessions[cmdlevel]
  if not session then
    return
  end
  sessions[cmdlevel] = nil
  clear_matches(session)
  if session.preview or abort then
    restore(session)
  end
end

function M.close(win)
  for cmdlevel, session in pairs(sessions) do
    if session.win == win then
      sessions[cmdlevel] = nil
      clear_matches(session)
    end
  end
end

return M
