-- Draws styled text at fixed columns of a scratch buffer. A chunk is { text, highlight }.
local M = {}
local ns = vim.api.nvim_create_namespace("masthead")
local width = vim.api.nvim_strwidth

-- cut to a width, showing that something is missing
function M.fit(s, w)
  if width(s) <= w then return s end
  if w < 1 then return "" end
  local out = vim.fn.strcharpart(s, 0, w - 1)
  while width(out) + 1 > w do out = vim.fn.strcharpart(out, 0, vim.fn.strchars(out) - 1) end
  return out .. "…"
end

-- a row of chunks starting at column `x`, not going past column `stop`; returns the next column
function M.put(buf, row, x, stop, chunks)
  local out, at = {}, x
  for _, c in ipairs(chunks) do
    local text = M.fit(c[1], stop - at)
    if text == "" and c[1] ~= "" then break end -- no space left
    out[#out + 1] = { text, c[2] }
    at = at + width(text)
  end
  if #out > 0 then
    vim.api.nvim_buf_set_extmark(buf, ns, row, 0, { virt_text = out, virt_text_win_col = x })
  end
  return at
end

function M.clear(buf, rows)
  vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  if vim.api.nvim_buf_line_count(buf) ~= rows then
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, vim.fn["repeat"]({ "" }, rows))
  end
end

function M.buffer()
  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].undolevels = -1
  return buf
end

return M
