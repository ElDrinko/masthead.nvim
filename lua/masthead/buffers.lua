-- The open buffers in the order of the buffer line, and what its keys do.
local M = {}
local order, pinned = {}, {}
local redraw = function() end

function M.on_change(f) redraw = f end

function M.list()
  local seen, out = {}, {}
  for _, b in ipairs(order) do
    if vim.api.nvim_buf_is_valid(b) and vim.bo[b].buflisted then
      out[#out + 1], seen[b] = b, true
    end
  end
  for _, b in ipairs(vim.api.nvim_list_bufs()) do
    if vim.bo[b].buflisted and not seen[b] then out[#out + 1] = b end
  end
  order = out
  return out
end

function M.pinned(buf) return pinned[buf] end

local function at()
  local list, cur = M.list(), vim.api.nvim_get_current_buf()
  for i, b in ipairs(list) do
    if b == cur then return list, i end
  end
  return list, nil
end

function M.go(i)
  local b = M.list()[i]
  if b then vim.api.nvim_set_current_buf(b) end
end

function M.cycle(step)
  local list, i = at()
  if #list > 0 then vim.api.nvim_set_current_buf(list[((i or 1) - 1 + step) % #list + 1]) end
end

function M.move(step)
  local list, i = at()
  local to = i and i + step
  if to and list[to] then
    list[i], list[to] = list[to], list[i]
    redraw()
  end
end

function M.pin()
  local b = vim.api.nvim_get_current_buf()
  pinned[b] = not pinned[b] or nil
  redraw()
end

local function delete(b)
  if _G.Snacks then return Snacks.bufdelete(b) end
  -- shortcut: also closes the splits that show it, keep them if somebody without Snacks asks
  -- fails if the question about unsaved changes is cancelled
  pcall(vim.cmd.bdelete, { args = { b }, mods = { confirm = true } })
end

-- side: "left", "right" of the current one, or "unpinned"
function M.close(side)
  local list, cur = at()
  for i, b in ipairs(vim.list_slice(list)) do
    if (side == "unpinned" and not pinned[b]) or (cur and side == "left" and i < cur) or (cur and side == "right" and i > cur) then
      delete(b)
    end
  end
end

return M
