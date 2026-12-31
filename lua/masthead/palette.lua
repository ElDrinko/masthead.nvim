-- The `:` palette: what could be meant, from the first letter on.
local canvas = require("masthead.canvas")
local api = vim.api
local ROWS = 10

local buf, win
local items, at, base, expect = {}, nil, "", nil

-- what built-in commands do, from the help
local builtin
local function describe(name)
  if not builtin then
    builtin = {}
    local file = api.nvim_get_runtime_file("doc/index.txt", false)[1]
    for _, l in ipairs(file and vim.fn.readfile(file) or {}) do
      local cmd, what = l:match("^|:([%a]+)|%s+:%S+%s+(.+)$")
      if cmd then builtin[cmd] = what end
    end
  end
  local own = api.nvim_get_commands({})[name] or api.nvim_buf_get_commands(0, {})[name]
  local what = own and (own.desc or own.definition) or builtin[name] or ""
  return what:find("^<Lua") and "" or what
end

local function keys_for(name)
  for _, m in ipairs(api.nvim_get_keymap("n")) do
    if m.rhs and m.rhs:lower() == "<cmd>" .. name:lower() .. "<cr>" then
      return (m.lhs:gsub("^ ", "␣"))
    end
  end
  return ""
end

local function close()
  if win and api.nvim_win_is_valid(win) then api.nvim_win_close(win, true) end
  win = nil
end

local function draw()
  if #items == 0 then return close() end
  local naming = not base:find("%s")
  local widest = 0
  for i = 1, math.min(#items, 200) do widest = math.max(widest, api.nvim_strwidth(items[i])) end
  local w = math.min((naming and 60 or math.max(44, math.min(widest + 4, 76))), vim.o.columns) - 2
  local h = math.min(#items, ROWS, math.max(vim.o.lines - 6, 1))
  buf = buf or canvas.buffer()
  local config = {
    relative = "editor", col = 0, row = vim.o.lines - math.max(vim.o.cmdheight, 1) - (h + 2), width = w, height = h, border = "rounded",
    title = { { "─", "FloatBorder" }, { naming and " Commands " or " Complete ", "FloatTitle" } },
    footer = {
      { "─", "FloatBorder" }, { "⇥", "MastheadKey" }, { " choose  ", "MastheadTag" }, { "⏎", "MastheadKey" },
      { " run  ", "MastheadTag" }, { "esc", "MastheadKey" }, { " close  ", "MastheadTag" },
    },
    style = "minimal", focusable = false, zindex = 250,
  }
  if win and api.nvim_win_is_valid(win) then
    api.nvim_win_set_config(win, config)
  else
    config.noautocmd = true
    win = api.nvim_open_win(buf, false, config)
  end
  canvas.clear(buf, h)
  local top = math.max((at or 0) - h, 0)
  local word = base:match("%S*$")
  for row = 0, h - 1 do
    local item = items[top + row + 1]
    local here = at == top + row + 1
    local hl, tag = here and "MastheadSelected" or "NormalFloat", here and "MastheadSelected" or "MastheadTag"
    if here then canvas.put(buf, row, 0, w, { { (" "):rep(w), hl } }) end
    local same = not here and word ~= "" and vim.startswith(item, word)
    canvas.put(buf, row, 1, w, same and { { word, "MastheadMatch" }, { item:sub(#word + 1), hl } } or { { item, hl } })
    if naming then
      local keys = keys_for(item)
      local room = w - api.nvim_strwidth(keys) - 1
      canvas.put(buf, row, math.max(17, api.nvim_strwidth(item) + 2), room - 1, { { describe(item), tag } })
      canvas.put(buf, row, room, w, { { keys, tag } })
    end
  end
end

-- not while the shell's commands would have to be searched
local function complete(head)
  if head:find("^%s*$") or head:find("!") then return {} end
  local ok, found = pcall(vim.fn.getcompletion, head, "cmdline")
  if not ok then return {} end
  -- `w` means `write` rather than `WhichKey`, if there is a choice
  local same = vim.tbl_filter(function(item) return vim.startswith(item, head) end, found)
  if #same > 0 then found = same end
  -- what an abbreviation stands for comes first
  local full = head:find("^%a+$") and vim.fn.fullcommand(head) or ""
  for i, item in ipairs(found) do
    if item == full then
      table.remove(found, i)
      table.insert(found, 1, item)
      break
    end
  end
  return found
end

-- the part of `head` that stays in front of a chosen item
local function keep(head, item)
  local word = head:match("%S*$")
  for i = 1, #word do
    if vim.startswith(item:lower(), word:sub(i):lower()) then return head:sub(1, #head - #word + i - 1) end
  end
  -- paths can come back expanded
  if word:find("/") then return head:sub(1, #head - #word) end
  return head
end

local function choose(step)
  if #items == 0 then return false end
  at = at and at + step or (step > 0 and 1 or #items)
  if at < 1 or at > #items then at = nil end
  expect = at and keep(base, items[at]) .. items[at] or base
  vim.fn.setcmdline(expect)
  draw()
  vim.cmd.redraw()
  return true
end

local M = {}

function M.setup()
  for key, step in pairs({ ["<Tab>"] = 1, ["<S-Tab>"] = -1 }) do
    vim.keymap.set("c", key, function()
      if vim.fn.getcmdtype() == ":" and choose(step) then return end
      api.nvim_feedkeys(vim.keycode(key), "nt", false)
    end, { desc = step > 0 and "next completion" or "previous completion" })
  end

  local group = api.nvim_create_augroup("masthead_palette", {})
  api.nvim_create_autocmd("CmdlineChanged", {
    group = group,
    pattern = ":",
    callback = function()
      local line = vim.fn.getcmdline()
      if line == expect then return end
      expect, at = nil, nil
      base = line:sub(1, vim.fn.getcmdpos() - 1)
      -- typing ahead, macros and mappings need no list
      items = vim.fn.getchar(1) == 0 and vim.fn.reg_executing() == "" and complete(base) or {}
      draw()
      vim.cmd.redraw()
    end,
  })
  api.nvim_create_autocmd("CmdlineLeave", {
    group = group,
    callback = function()
      items, at, expect = {}, nil, nil
      close()
    end,
  })
end

return M
