local M = {}
local namespace = vim.api.nvim_create_namespace("goda-migemo-incsearch")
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

local function find_matches(buf, expression)
  local matches = {}
  for row, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
    local offset = 0
    while offset < #line do
      local match = vim.fn.matchstrpos(line, expression, offset)
      if match[2] < 0 then
        break
      end
      matches[#matches + 1] = { row = row, col = match[2], last = match[3] }
      if match[2] == match[3] then
        offset = match[3] + #vim.fn.strcharpart(line:sub(match[3] + 1), 0, 1)
        if offset >= #line then
          break
        end
      else
        offset = match[3]
      end
    end
  end
  return matches
end

local function nearest(matches, row, col, step, wrap)
  local first = step == 1 and 1 or #matches
  local last = step == 1 and #matches or 1
  for i = first, last, step do
    local hit = matches[i]
    local row_delta = (hit.row - row) * step
    if row_delta > 0 or (row_delta == 0 and (hit.col - col) * step > 0) then
      return hit
    end
  end
  if wrap then
    return matches[first]
  end
end

local function restore(session)
  if vim.api.nvim_win_is_valid(session.win) and vim.api.nvim_win_get_buf(session.win) == session.buf then
    vim.api.nvim_win_call(session.win, function() vim.fn.winrestview(session.view) end)
  end
end

local function draw(session, preview)
  vim.api.nvim_buf_clear_namespace(session.buf, namespace, 0, -1)
  if preview then
    for _, hit in ipairs(preview.matches) do
      local selected = hit == preview.selected
      if selected or session.highlight then
        vim.api.nvim_buf_set_extmark(session.buf, namespace, hit.row - 1, hit.col, {
          end_col = hit.last,
          hl_group = selected and selected_group or other_group,
          priority = 200,
        })
      end
    end
  end
end

local function place(session, hit)
  if hit then
    vim.api.nvim_win_set_cursor(session.win, { hit.row, hit.col })
  else
    restore(session)
  end
end

local function select(session, preview, hit)
  preview.selected = hit
  place(session, hit)
  draw(session, preview)
end

function M.start(direction, cmdlevel)
  level = cmdlevel
  if (direction ~= "/" and direction ~= "?") or not vim.g.goda_migemo_incsearch or vim.v.count ~= 0 then
    return
  end
  vim.api.nvim_set_hl(0, selected_group, { default = true, link = "IncSearch" })
  vim.api.nvim_set_hl(0, other_group, { default = true, link = "Search" })
  sessions[level] = {
    win = vim.api.nvim_get_current_win(),
    buf = vim.api.nvim_get_current_buf(),
    view = vim.fn.winsaveview(),
    direction = direction,
    highlight = vim.g.goda_migemo_hlsearch,
    wrap = vim.g.goda_migemo_wrapscan,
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
      draw(session)
      if not vim.o.incsearch then
        restore(session)
      end
    end
    return
  end
  local matches = find_matches(session.buf, expression)
  local preview = { expression = expression, matches = matches }
  session.preview = preview
  local first = nearest(matches, session.view.lnum, session.view.col, session.direction == "/" and 1 or -1, session.wrap)
  select(session, preview, first)
  if vim.o.incsearch then
    vim.schedule(function()
      if current() == session and session.preview == preview and vim.fn.getcmdline() == original then
        place(session, preview.selected)
      end
    end)
  end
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
  local base = preview.selected
  local hit = nearest(preview.matches, base and base.row or session.view.lnum,
    base and base.col or session.view.col, step, session.wrap)
  if hit then
    select(session, preview, hit)
  end
end

function M.finish(cmdlevel, abort)
  level = cmdlevel - 1
  local session = sessions[cmdlevel]
  if not session then
    return
  end
  sessions[cmdlevel] = nil
  if session.preview and vim.api.nvim_buf_is_valid(session.buf) then
    draw(session)
  end
  if session.preview or abort then
    restore(session)
  end
end

return M
