-- Run: nvim --clean -l test.lua
local api = vim.api
local failed = 0
local function check(what, got, want)
  if vim.deep_equal(got, want) then return end
  failed = failed + 1
  print(("FAIL %s: got %s, want %s"):format(what, vim.inspect(got), vim.inspect(want)))
end

-- the hooks
local function accepts(hook, input, ...)
  return vim.system({ ".githooks/" .. hook, ... }, { stdin = input }):wait().code == 0
end
for subject, want in pairs({
  ["feat: add the header"] = true,
  ["fix(bars)!: keep the focus"] = true,
  ["add the header"] = false,
  ["feat:add the header"] = false,
  ["feature: add the header"] = false,
  [""] = false,
}) do
  check("commit-msg: " .. subject, accepts("commit-msg", subject .. "\n", "/dev/stdin"), want)
end
check("pre-push stops main", accepts("pre-push", "refs/heads/x 1 refs/heads/main 0\n"), false)
check("pre-push lets a branch through", accepts("pre-push", "refs/heads/x 1 refs/heads/x 0\n"), true)

-- the release workflow makes a tag of it
local version = vim.fn.readfile("VERSION")
check("VERSION is like 1.2.3", #version == 1 and version[1]:match("^%d+%.%d+%.%d+$") ~= nil, true)

-- the header behaves like it was not a window
vim.opt.runtimepath:prepend(vim.fn.getcwd())
api.nvim_set_hl(0, "MastheadBad", { fg = "#ff0000" })
require("masthead").setup()
check("own colors win", api.nvim_get_hl(0, { name = "MastheadBad" }).fg, 0xff0000)
vim.cmd.colorscheme("habamax")
check("default colors survive a colorscheme", api.nvim_get_hl(0, { name = "MastheadName" }).bold, true)
local bars, facts, buffers = require("masthead.bars"), require("masthead.facts"), require("masthead.buffers")

local function settle()
  vim.cmd.doautocmd("WinResized") -- comes from the main loop, which does not run here
  bars.statusline()
  vim.wait(80, function() return false end)
end
-- windows without floats, topmost row and height of the first
local function splits()
  return vim.tbl_filter(function(w) return api.nvim_win_get_config(w).relative == "" end, api.nvim_tabpage_list_wins(0))
end
local function header()
  local w = splits()[1]
  return { api.nvim_win_get_position(w)[1], api.nvim_win_get_height(w), api.nvim_win_get_width(w) }
end
local dir = vim.fn.tempname()
vim.fn.mkdir(dir, "p")
local function file(name, ...)
  vim.fn.writefile({ ... }, dir .. "/" .. name)
  return dir .. "/" .. name
end
vim.cmd.cd(dir)
vim.o.lines, vim.o.columns = 40, 150
local full = { 0, 4, 150 }

vim.cmd.edit(file("a.txt", "a"))
local a = api.nvim_get_current_buf()
vim.cmd.edit(file("b.txt", "b"))
local b = api.nvim_get_current_buf()
settle()
check("header is on top", header(), full)
check("windows", #splits(), 2)
-- what a row of the header says
local function row(n)
  local out = ""
  for _, m in ipairs(api.nvim_buf_get_extmarks(api.nvim_win_get_buf(splits()[1]), -1, { n, 0 }, { n, -1 }, { details = true })) do
    for _, chunk in ipairs(m[4].virt_text) do out = out .. chunk[1] end
  end
  return out
end
local top = row(0)
check("the frame is closed without a package", { api.nvim_strwidth(top), vim.endswith(top, "╮") }, { 150, true })

-- focus
local win = api.nvim_get_current_win()
for _, keys in ipairs({ "k", "t", "w" }) do
  vim.cmd("normal \23" .. keys)
  check("focus stays after C-w " .. keys, api.nvim_get_current_win(), win)
end
vim.cmd.vsplit()
local right = api.nvim_get_current_win()
vim.cmd.wincmd("k")
check("focus stays in the right split", api.nvim_get_current_win(), right)
vim.cmd.wincmd("p")
check("C-w p still knows the other split", api.nvim_get_current_win(), win)
api.nvim_feedkeys(vim.keycode("<C-w>w<C-w>w"), "mx", false)
check("C-w w goes round", api.nvim_get_current_win(), win)

-- layout
for _, cmd in ipairs({ "wincmd =", "wincmd K", "wincmd r", "topleft vsplit", "topleft split", "only", "resize 5", "botright copen", "only", "help", "only" }) do
  pcall(vim.cmd, cmd)
  settle()
  check("header after " .. cmd, header(), full)
end
check("`only` leaves one split", #splits(), 2)

-- closing
vim.cmd.edit("a.txt")
vim.cmd.close()
settle()
check("another window after `close`", { #splits(), header() }, { 2, full })
vim.cmd.buffer(b)
vim.cmd.bdelete()
settle()
check("another buffer after `bdelete`", { #splits(), api.nvim_get_current_buf() }, { 2, a })
vim.cmd.tabnew("c.txt")
settle()
check("header in a new tab", header(), full)
vim.cmd.quit()
settle()
check("`quit` closes the tab", { #api.nvim_list_tabpages(), header() }, { 1, full })
api.nvim_buf_set_lines(a, 0, -1, false, { "changed" })
check("`quit` asks about changes", (pcall(vim.cmd.quit)), false)
settle()
check("header is back after a refused `quit`", { #splits(), header() }, { 2, full })
vim.cmd.write()

-- sessions
vim.cmd.vsplit("b.txt")
settle()
vim.cmd.mksession({ dir .. "/s.vim", bang = true })
bars.without(function() end)
vim.cmd("silent source " .. dir .. "/s.vim")
settle()
check("session restores the splits", { #splits(), header() }, { 3, full })
vim.cmd.only()

-- small terminals and switching it off
vim.o.lines = 20
vim.cmd.doautocmd("VimResized")
settle()
check("no header in a small terminal", { #splits(), vim.o.showtabline }, { 1, 2 })
check("tabs in the tabline", bars.tabline():find("a.txt", 1, true) ~= nil, true)
vim.o.lines = 40
vim.cmd.doautocmd("VimResized")
settle()
check("header is back in a big terminal", { header(), vim.o.showtabline }, { full, 0 })
bars.toggle()
settle()
check("switched off", #splits(), 1)
bars.toggle()
settle()

-- fields
local function has(n, ...)
  return vim.iter({ ... }):all(function(s) return row(n):find(s, 1, true) ~= nil end)
end
require("masthead").setup({ header = {
  { function(at) return { label = "Own", { "wide: " .. tostring(at.wide) } } end, "file", function() end, function() end },
  { "inside" },
  { function() error("oops") end },
} })
settle()
check("height follows the rows", header(), { 0, 5, 150 })
check("own field, joined with the next", has(1, "Own", "wide: false", "b.txt"), true)
check("a row for one field", has(2, "Inside", "top level"), true)
check("an error is shown in its field", has(3, "Error", "oops"), true)
check("unknown field", (pcall(require("masthead").setup, { header = { { "brunch" } } })), false)
require("masthead").setup({ header = false })
settle()
check("starts without a header", #splits(), 1)
require("masthead").setup()
settle()
check("the default again", { header(), has(1, "Branch", "Changes"), has(2, "File", "Inside") }, { full, true, true })

-- buffers
local names = function() return vim.tbl_map(function(x) return vim.fs.basename(api.nvim_buf_get_name(x)) end, buffers.list()) end
local before = names()
buffers.go(1)
buffers.move(1)
check("buffer moved right", { names()[1], names()[2] }, { before[2], before[1] })
buffers.pin()
buffers.close("unpinned")
check("only the pinned one is left", names(), { before[1] })

-- git
local g = facts.parse("# branch.oid 0123456789\n# branch.head main\n# branch.ab +2 -1\n# stash 3\n1 M. N... x\n1 .M N... y\n1 MM N... z\n2 R. N... w\nu UU N... v\n? new file\n")
check("git status", { g.branch, g.ahead, g.behind, g.stash, g.staged, g.changed, g.conflicts, g.new }, { "main", 2, 1, 3, 3, 2, 1, 1 })
check("detached", facts.parse("# branch.oid 0123456789\n# branch.head (detached)\n").branch, "0123456")

-- Go receivers; the parser is not part of Neovim
for text, want in pairs({ ["(r *Radio)"] = "Radio", ["(Radio)"] = "Radio", ["(m Map[K, V])"] = "Map", ["(l *List[T],)"] = "List" }) do
  check("receiver " .. text, facts.receiver(text), want)
end

-- the `:` palette, in another Neovim that can wait for keys
local function child(opts)
  local job = vim.fn.jobstart({ vim.v.progpath, "--clean", "--headless", "--embed" }, { rpc = true })
  local function lua(code, ...) return vim.rpcrequest(job, "nvim_exec_lua", code, { ... }) end
  lua("vim.opt.runtimepath:prepend(...)", vim.fn.fnamemodify(vim.o.runtimepath:match("^[^,]+"), ":p"))
  lua("require('masthead').setup(...)", opts)
  -- the command line, and the frame's title with the first item if there is one
  return function(keys)
    vim.rpcrequest(job, "nvim_input", keys)
    vim.wait(100, function() return false end)
    return lua([[
      for _, w in ipairs(vim.api.nvim_list_wins()) do
        local c = vim.api.nvim_win_get_config(w)
        if c.zindex == 250 then
          local m = vim.api.nvim_buf_get_extmarks(vim.api.nvim_win_get_buf(w), -1, 0, { 0, -1 }, { details = true })
          local text = vim.iter(m):map(function(x) return vim.iter(x[4].virt_text):map(function(t) return t[1] end):join("") end):join("|")
          return { vim.fn.getcmdline(), c.title[2][1], text }
        end
      end
      return { vim.fn.getcmdline() }
    ]])
  end
end
local press = child({})
local seen = press(":wr")
check("palette opens", { seen[1], seen[2] }, { "wr", " Commands " })
check("the best match with what it does", { (seen[3] or ""):find("write", 1, true) ~= nil, (seen[3] or ""):find("file", 1, true) ~= nil }, { true, true })
check("Tab chooses", press("<Tab>")[1], "write")
check("S-Tab goes back", press("<S-Tab>")[1], "wr")
check("Esc closes", press("<Esc>"), { "" })
check("arguments", press(":set numb")[2], " Complete ")
check("not for shell commands", press("<Esc>:!ls"), { "!ls" })
check("not for a search", press("<Esc>/wr"), { "wr" })
check("switched off", child({ palette = false })(":wr"), { "wr" })

vim.fn.delete(dir, "rf")
print(failed == 0 and "ok" or failed .. " failed")
os.exit(failed == 0 and 0 or 1)
