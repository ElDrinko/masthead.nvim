-- The header (project, git, file, function), the buffer line and the status line.
local canvas = require("masthead.canvas")
local facts = require("masthead.facts")
local buffers = require("masthead.buffers")
local api = vim.api
local width = api.nvim_strwidth
local M = {}

local rows -- fields of the header, see M.setup()
local BRANCH = "\u{e725} "
local shown = true -- switched with M.toggle()
local head_buf, tabs_buf
local heads, tabs_wins = {}, {} -- windows, by tabpage

local function split(win)
  return api.nvim_win_is_valid(win) and api.nvim_win_get_config(win).relative == ""
end

local function head() return heads[api.nvim_get_current_tabpage()] end

-- the split in use; in a popup, the one it was opened from
local last
function M.win()
  local cur = api.nvim_get_current_win()
  if split(cur) and cur ~= head() then return cur end
  if last and split(last) and api.nvim_win_get_tabpage(last) == api.nvim_get_current_tabpage() then return last end
  for _, w in ipairs(api.nvim_tabpage_list_wins(0)) do
    if split(w) and w ~= head() then return w end
  end
  return cur
end

-- rows the header takes; small terminals need the space for text
function M.height()
  local height = #rows + 2
  return shown and vim.o.lines >= 20 + height and vim.o.columns >= 60 and height or 0
end

-- with a space after it; nothing if mini.icons is not set up
local function icon(name)
  return _G.MiniIcons and MiniIcons.get("file", name) .. " " or ""
end

local function short(buf)
  local name = vim.fs.basename(api.nvim_buf_get_name(buf))
  return name == "" and "[No Name]" or name
end

local function display(buf)
  local name = api.nvim_buf_get_name(buf)
  return name == "" and "[No Name]" or vim.fn.fnamemodify(name, ":~:.")
end

-- ---- buffer line ---------------------------------------------------------------

-- labels: buffer, first column, text
local function tabs()
  local list, count, out, x = buffers.list(), {}, {}, 0
  for _, b in ipairs(list) do count[short(b)] = (count[short(b)] or 0) + 1 end
  local cur, need = api.nvim_win_get_buf(M.win()), 0
  for i, b in ipairs(list) do
    local name = short(b)
    local dir = vim.fs.basename(vim.fs.dirname(api.nvim_buf_get_name(b)))
    if count[name] > 1 and dir ~= "" then name = dir .. "/" .. name end
    -- the keys that lead there
    local nr = i < 10 and #list > 1 and i .. " " or ""
    local text = (" %s%s%s%s%s "):format(nr, icon(name), buffers.pinned(b) and "^" or "", name, vim.bo[b].modified and " ●" or "")
    out[#out + 1] = { buf = b, x = x, text = text, active = b == cur }
    x = x + width(text)
    if b == cur then need = math.max(x - vim.o.columns, 0) end
  end
  -- keep the current one on screen
  local skip = 0
  for _, t in ipairs(out) do
    if t.x >= need then
      skip = t.x
      break
    end
  end
  out = vim.tbl_filter(function(t) return t.x >= skip end, out)
  for _, t in ipairs(out) do t.x = t.x - skip end
  return out
end

-- without a header the real tabline is used
function M.tabline()
  local out = {}
  for _, t in ipairs(tabs()) do
    out[#out + 1] = (t.active and "%#TabLineSel#" or "%#TabLine#") .. t.text:gsub("%%", "%%%%")
  end
  return table.concat(out) .. "%#TabLineFill#"
end

function M.click()
  local mouse = vim.fn.getmousepos()
  local h = M.height()
  if mouse.screenrow > (h > 0 and h + 1 or 1) then return false end
  if mouse.screenrow == h + 1 then
    for _, t in ipairs(tabs()) do
      if mouse.screencol > t.x and mouse.screencol <= t.x + width(t.text) then
        vim.schedule(function() api.nvim_win_set_buf(M.win(), t.buf) end)
        break
      end
    end
  end
  return true
end

-- ---- header -----------------------------------------------------------------------

-- errors and warnings of each buffer; counted again when they change
local problems = {}
local function count_problems(ev)
  local n = vim.diagnostic.count(ev.buf)
  problems[ev.buf] = { n[1] or 0, n[2] or 0 }
end

local function add_problems(row, n, where)
  for i, what in ipairs({ "error", "warning" }) do
    if n[i] > 0 then
      row[#row + 1] = { ("%d %s%s%s"):format(n[i], what, n[i] == 1 and "" or "s", where), i == 1 and "MastheadBad" or "MastheadWarn" }
    end
  end
end

-- What the header can show. A field gets { buf, win, wide } and returns its label and chunks,
-- or nothing. It is not wide if it shares its line and label with the rest of the row.
local FIELDS = {}

function FIELDS.branch(at)
  local f = facts.of(at.buf)
  local git = f.git
  if not git then return { label = "Branch", { f.repo == false and "no git" or "...", "MastheadTag" } } end
  local out = { label = "Branch", { BRANCH .. (git.branch or "?"), "MastheadBranch" } }
  if git.ahead > 0 then table.insert(out, { "↑" .. git.ahead, "MastheadWarn" }) end
  if git.behind > 0 then table.insert(out, { "↓" .. git.behind, "MastheadWarn" }) end
  if git.detached then table.insert(out, { "no branch", "MastheadBad" }) end
  if f.state then table.insert(out, { f.state, "MastheadBad" }) end
  if f.time and at.wide then
    local ago = os.time() - f.time < 60 and "just now" or facts.ago(f.time) .. " ago"
    table.insert(out, { ago .. "  " .. f.subject, "MastheadTag" })
  end
  return out
end

function FIELDS.changes(at)
  local git, out = facts.of(at.buf).git, { label = "Changes" }
  if git then
    for _, k in ipairs({
      { "conflicts", "in conflict", "MastheadBad" }, { "staged", "staged", "MastheadGood" }, { "changed", "changed", "MastheadWarn" },
      { "new", "new", "MastheadCount" }, { "stash", "stashed", "MastheadTag" },
    }) do
      if git[k[1]] > 0 then table.insert(out, { git[k[1]] .. " " .. k[2], k[3] }) end
    end
    if #out == 0 then out[1] = { "clean", "MastheadGood" } end
  end
  local unsaved, elsewhere = 0, { 0, 0 }
  for _, b in ipairs(buffers.list()) do unsaved = unsaved + (vim.bo[b].modified and 1 or 0) end
  if unsaved > 0 then table.insert(out, { unsaved .. " unsaved", "MastheadChanged" }) end
  for b, n in pairs(problems) do
    if not api.nvim_buf_is_valid(b) then
      problems[b] = nil
    elseif b ~= at.buf then
      elsewhere = { elsewhere[1] + n[1], elsewhere[2] + n[2] }
    end
  end
  add_problems(out, elsewhere, " elsewhere")
  return out
end

-- a special buffer, or an empty one without a name
local function no_file(buf)
  return vim.bo[buf].buftype ~= "" or (api.nvim_buf_get_name(buf) == "" and not vim.bo[buf].modified)
end

function FIELDS.file(at)
  local buf = at.buf
  if no_file(buf) then return { label = "Folder", { vim.fn.fnamemodify(vim.uv.cwd(), ":~"), "MastheadName" } } end
  local out = { label = "File", { display(buf), "MastheadName" } }
  if vim.bo[buf].readonly then table.insert(out, { "read-only", "MastheadBad" }) end
  local d = facts.diff(buf)
  if d then vim.list_extend(out, { { "+" .. d[1], "MastheadGood" }, { "-" .. d[2], "MastheadBad" } }) end
  add_problems(out, problems[buf] or { 0, 0 }, "")
  local lines = api.nvim_buf_line_count(buf)
  table.insert(out, { lines .. (lines == 1 and " line" or " lines"), "MastheadTag" })
  return out
end

function FIELDS.inside(at)
  if no_file(at.buf) then return end
  local path = facts.inside(at.win, at.buf)
  return { label = "Inside", #path == 0 and { "top level", "MastheadTag" } or { table.concat(path, " › "), "MastheadKey" } }
end

local function draw_header(buf, win)
  local f, w = facts.of(buf), vim.o.columns
  canvas.clear(head_buf, #rows + 2)
  local title = canvas.fit(f.name or "nvim", w - 8)
  local package = (f.package or "") ~= "" and canvas.fit(f.package, w - width(title) - 9) .. " " or ""
  local used = 4 + width(title) + width(package)
  canvas.put(head_buf, 0, 0, w, {
    { "╭─", "MastheadEdge" }, { " " .. title .. " ", "FloatTitle" }, { package, "MastheadCount" },
    { ("─"):rep(w - used - 1) .. "╮", "MastheadEdge" },
  })
  canvas.put(head_buf, #rows + 1, 0, w, { { "╰" .. ("─"):rep(w - 2) .. "╯", "MastheadEdge" } })

  local function put(x, y, stop, field)
    local at = canvas.put(head_buf, y, x, stop, { { ("%-8s "):format(field.label or ""), "MastheadTag" } })
    for _, c in ipairs(field) do
      if at + 1 >= stop then break end
      at = canvas.put(head_buf, y, at, stop, { c }) + 2
    end
  end
  for y, row in ipairs(rows) do
    canvas.put(head_buf, y, 0, 1, { { "│", "MastheadEdge" } })
    canvas.put(head_buf, y, w - 1, w, { { "│", "MastheadEdge" } })
    local wide = #row == 1 or (w - 2) / #row >= 49
    local joined
    for i, field in ipairs(row) do
      -- an error here would come back with every key
      local ok, got = pcall(type(field) == "function" and field or FIELDS[field], { buf = buf, win = win, wide = wide })
      if not ok then got = { label = "Error", { vim.split(tostring(got), "\n")[1], "MastheadBad" } } end
      if got and wide then
        local function column(n) return 1 + math.floor((w - 2) * n / #row) end
        put(math.max(column(i - 1), 2), y, i == #row and w - 1 or column(i) - 1, got)
      elseif got then
        joined = joined and vim.list_extend(joined, got) or got
      end
    end
    if joined then put(2, y, w - 1, joined) end
  end
end

-- ---- windows for both -----------------------------------------------------------------

local function is_start(buf) return vim.bo[buf].filetype == "ministarter" end

-- The header is a real split, so nothing else can take its rows. The buffer line
-- floats over the separator under it.
local function place()
  local page = api.nvim_get_current_tabpage()
  local win, tabs_win = heads[page], tabs_wins[page]
  win = win and api.nvim_win_is_valid(win) and win or nil
  tabs_win = tabs_win and api.nvim_win_is_valid(tabs_win) and tabs_win or nil
  local height = M.height()
  local on = height > 0
  -- setting an option or a window's place redraws the whole screen, also with the same value
  if vim.o.showtabline ~= (on and 0 or 2) then vim.o.showtabline = on and 0 or 2 end
  if not on then
    heads[page], tabs_wins[page] = nil, nil
    if win then pcall(api.nvim_win_close, win, true) end
    if tabs_win then api.nvim_win_close(tabs_win, true) end
    return
  end
  if not win then
    win = api.nvim_open_win(head_buf, false, { split = "above", win = -1, height = height, style = "minimal", focusable = false })
    heads[page] = win
    for k, v in pairs({
      winfixheight = true, winfixbuf = true, winpinned = true, list = false, statuscolumn = "",
      winhighlight = "Normal:NormalFloat,NormalNC:NormalFloat",
    }) do
      api.nvim_set_option_value(k, v, { win = win, scope = "local" })
    end
  end
  -- the last window was closed: show another buffer instead
  local others = vim.tbl_filter(function(w) return split(w) and w ~= win end, api.nvim_tabpage_list_wins(page))
  if #others == 0 then
    if #api.nvim_list_tabpages() > 1 then return vim.cmd.tabclose() end
    api.nvim_open_win(buffers.list()[1] or api.nvim_create_buf(true, false), true, { split = "below", win = win })
  end
  -- something was opened above or beside it
  if api.nvim_win_get_position(win)[1] ~= 0 or api.nvim_win_get_width(win) ~= vim.o.columns then
    api.nvim_win_set_config(win, { split = "above", win = -1, height = height })
  end
  if api.nvim_win_get_height(win) ~= height then api.nvim_win_set_height(win, height) end
  local config = { relative = "editor", row = height, col = 0, width = vim.o.columns, height = 1 }
  if tabs_win then
    if api.nvim_win_get_width(tabs_win) ~= vim.o.columns or api.nvim_win_get_position(tabs_win)[1] ~= height then api.nvim_win_set_config(tabs_win, config) end
  else
    tabs_wins[page] = api.nvim_open_win(tabs_buf, false, vim.tbl_extend("error", config, {
      style = "minimal", border = "none", focusable = false, zindex = 10, noautocmd = true,
    }))
  end
end

local function draw()
  if vim.fn.getcmdwintype() ~= "" then return end
  place()
  if M.height() == 0 then return end
  local win = M.win()
  local buf = api.nvim_win_get_buf(win)
  draw_header(buf, win)
  canvas.clear(tabs_buf, 1)
  local start = is_start(buf)
  local wo, hl = vim.wo[tabs_wins[api.nvim_get_current_tabpage()]], "NormalFloat:" .. (start and "Normal" or "TabLineFill")
  if wo.winhighlight ~= hl then wo.winhighlight = hl end
  if start then return end
  for _, t in ipairs(tabs()) do
    canvas.put(tabs_buf, 0, t.x, vim.o.columns, { { t.text, t.active and "TabLineSel" or "TabLine" } })
  end
end

local waiting = false
function M.refresh()
  if waiting then return end
  waiting = true
  vim.schedule(function()
    waiting = false
    draw()
    vim.cmd.redrawstatus()
    if M.height() == 0 then vim.cmd.redrawtabline() end
  end)
end

function M.toggle()
  shown = not shown
  M.refresh()
end

-- take the header away while something looks at the window layout
function M.without(f)
  local win, page = head(), api.nvim_get_current_tabpage()
  if win and api.nvim_win_is_valid(win) then
    heads[page] = nil
    api.nvim_win_close(win, true)
  end
  f()
  M.refresh()
end

-- ---- status line ---------------------------------------------------------------------------

local MODES = {
  n = "NORMAL", i = "INSERT", R = "REPLACE", v = "VISUAL", V = "V-LINE", ["\22"] = "V-BLOCK",
  c = "COMMAND", s = "SELECT", S = "S-LINE", ["\19"] = "S-BLOCK", t = "TERMINAL", r = "NORMAL", ["!"] = "SHELL",
}

-- what language servers are busy with
local busy = {}
local function progress(ev)
  local v = ev.data.params.value
  if type(v) ~= "table" then return end
  local jobs = busy[ev.data.client_id] or {}
  busy[ev.data.client_id] = jobs
  local token = tostring(ev.data.params.token)
  local old = jobs[token] or {}
  jobs[token] = v.kind ~= "end" and { title = v.title or old.title or "", pct = v.percentage or old.pct } or nil
  vim.cmd.redrawstatus()
end

local function servers(buf)
  local out = {}
  for _, c in ipairs(vim.lsp.get_clients({ bufnr = buf })) do
    local _, job = next(busy[c.id] or {})
    local doing = job and " " .. job.title:lower() .. (job.pct and " " .. job.pct .. "%" or "") or ""
    -- the snippets are a server only by name
    if c.name ~= "mini.snippets" then out[#out + 1] = c.name .. doing end
  end
  table.sort(out)
  return canvas.fit(table.concat(out, ", "), 40)
end

local function esc(s) return (s:gsub("%%", "%%%%")) end

function M.statusline()
  local win = M.win()
  -- `C-w K` and `C-w r` swap windows without any event, but they do redraw
  local top = head()
  if top and api.nvim_win_is_valid(top) and api.nvim_win_get_position(top)[1] ~= 0 then M.refresh() end
  local buf = api.nvim_win_get_buf(win)
  local here = vim.bo[api.nvim_get_current_buf()].filetype

  local mode = here:find("^snacks_picker") and "NORMAL" or MODES[vim.fn.mode()] or "NORMAL"
  local out = { "%#MastheadMode# ", mode, " %#StatusLine# " }
  local git = facts.of(buf).git
  -- the header already says it
  if M.height() == 0 and git then
    table.insert(out, "%#MastheadStatusBranch#" .. BRANCH .. esc(git.branch or "") .. "  %#StatusLine#")
  end
  table.insert(out, icon(short(buf)) .. esc(display(buf)))
  if vim.bo[buf].modified then table.insert(out, " ●") end
  if vim.bo[buf].readonly then table.insert(out, " [RO]") end
  local reg = vim.fn.reg_recording()
  if reg ~= "" then table.insert(out, "  recording @" .. reg) end
  local pos, lines = api.nvim_win_get_cursor(win), api.nvim_buf_line_count(buf)
  local text = api.nvim_buf_get_lines(buf, pos[1] - 1, pos[1], false)[1] or ""
  local col = vim.str_utfindex(text, "utf-32", math.min(pos[2], #text)) + 1
  local dap = package.loaded["dap"]
  local type = vim.bo[buf].filetype
  table.insert(out, ("%%=%%S  %s  %s  %s  %d:%d  %d%%%% "):format(esc(dap and dap.status() or ""), esc(servers(buf)),
    type == "" and "text" or type, pos[1], col, math.floor(pos[1] * 100 / lines)))
  return table.concat(out)
end

-- ---- setup -------------------------------------------------------------------------------------

-- used where the colorscheme does not define them
local GROUPS = {
  MastheadEdge = { link = "FloatBorder" },
  MastheadTag = { link = "Comment" },
  MastheadKey = { link = "Function" },
  MastheadCount = { link = "Number" },
  MastheadName = { bold = true },
  MastheadGood = { link = "DiagnosticOk" },
  MastheadWarn = { link = "DiagnosticWarn" },
  MastheadBad = { link = "DiagnosticError" },
  MastheadBranch = { link = "Special" },
  MastheadChanged = { link = "DiagnosticInfo" },
  MastheadMode = { link = "PmenuSel" },
  MastheadSelected = { link = "PmenuSel" },
  MastheadMatch = { link = "Special" },
  MastheadStatusBranch = { link = "StatusLine" },
}

local function colors()
  for name, spec in pairs(GROUPS) do
    api.nvim_set_hl(0, name, vim.tbl_extend("error", spec, { default = true }))
  end
end

-- opts.header: rows of fields, each the name of one in FIELDS or a function like them.
-- false starts without a header, M.toggle() still shows it.
function M.setup(opts)
  local header = (opts or {}).header
  local new = header or { { "branch", "changes" }, { "file", "inside" } }
  for _, row in ipairs(new) do
    for _, field in ipairs(row) do
      if type(field) ~= "function" and not FIELDS[field] then
        error(("masthead: no field %s, there are: %s"):format(vim.inspect(field), table.concat(vim.fn.sort(vim.tbl_keys(FIELDS)), ", ")))
      end
    end
  end
  shown, rows = header ~= false, new
  if vim.fn.exists("+winpinned") == 0 then
    return vim.notify("masthead.nvim needs a newer Neovim", vim.log.levels.ERROR)
  end
  head_buf, tabs_buf = head_buf or canvas.buffer(), tabs_buf or canvas.buffer()
  colors()
  facts.on_change(M.refresh)
  buffers.on_change(M.refresh)
  vim.o.statusline = "%{%v:lua.require'masthead.bars'.statusline()%}"
  vim.o.tabline = "%!v:lua.require'masthead.bars'.tabline()"
  -- one status line for all windows, the header has no use for its own
  vim.o.laststatus = 3
  -- pending keys belong into the status line
  vim.o.showcmdloc = "statusline"
  -- the header is not part of a session
  vim.opt.sessionoptions:remove("blank")

  local group = api.nvim_create_augroup("masthead", {})
  local function on(events, callback) api.nvim_create_autocmd(events, { group = group, callback = callback }) end
  on("ColorScheme", colors)
  on("DiagnosticChanged", count_problems)
  on("LspProgress", progress)
  on({
    "VimEnter", "BufEnter", "BufAdd", "BufDelete", "BufFilePost", "BufWritePost", "CursorMoved", "CursorMovedI", "TextChanged", "TextChangedI",
    "DiagnosticChanged", "WinEnter", "WinClosed", "WinResized", "VimResized", "TabEnter", "FileType", "SessionLoadPost", "DirChanged",
  }, M.refresh)
  local function look()
    vim.schedule(function() facts.look(api.nvim_win_get_buf(M.win())) end)
  end
  on({ "VimEnter", "BufEnter", "BufWritePost", "FocusGained", "DirChanged", "TermClose" }, look)
  api.nvim_create_autocmd("OptionSet", { group = group, pattern = "modified", callback = M.refresh })
  on({ "ModeChanged", "RecordingEnter" }, function() vim.cmd.redrawstatus() end)
  on("RecordingLeave", vim.schedule_wrap(function() vim.cmd.redrawstatus() end))
  on("LspDetach", function(ev) busy[ev.data.client_id] = nil end)

  -- nothing to do in the header: go back to where the cursor came from
  local before
  on("WinLeave", function()
    local cur = api.nvim_get_current_win()
    if cur == head() then return end
    before = vim.fn.win_getid(vim.fn.winnr("#"))
    if split(cur) then last = cur end
  end)
  on("WinEnter", function()
    if api.nvim_get_current_win() ~= head() then return end
    local back, older = M.win(), before
    if back == head() then return end
    vim.cmd("noautocmd lua " .. (older and older ~= 0 and older ~= head() and api.nvim_win_is_valid(older)
      and ("vim.api.nvim_set_current_win(%d) "):format(older) or "") .. ("vim.api.nvim_set_current_win(%d)"):format(back))
  end)
  -- `:q` in the last window asks and quits as if there was no header
  on("QuitPre", function()
    local win = head()
    if not win or not api.nvim_win_is_valid(win) or not split(api.nvim_get_current_win()) then return end
    local others = vim.tbl_filter(function(w) return split(w) and w ~= win end, api.nvim_tabpage_list_wins(0))
    if #others == 1 then
      heads[api.nvim_get_current_tabpage()] = nil
      api.nvim_win_close(win, true)
      M.refresh()
    end
  end)

  for key, step in pairs({ ["<C-w>w"] = 1, ["<C-w><C-w>"] = 1, ["<C-w>W"] = -1 }) do
    vim.keymap.set("n", key, function()
      if vim.v.count > 0 then return vim.cmd(vim.v.count + (head() and 1 or 0) .. "wincmd w") end
      local wins = vim.tbl_filter(function(w)
        return w ~= head() and api.nvim_win_get_config(w).focusable
      end, api.nvim_tabpage_list_wins(0))
      for i, w in ipairs(wins) do
        if w == api.nvim_get_current_win() then return api.nvim_set_current_win(wins[(i - 1 + step) % #wins + 1]) end
      end
    end, { desc = step > 0 and "next window" or "previous window" })
  end
  vim.keymap.set({ "n", "x", "i" }, "<LeftMouse>", function()
    return M.click() and "" or "<LeftMouse>"
  end, { expr = true, desc = "choose a buffer in the buffer line, or place the cursor" })

  -- loaded late: the events above are over
  if vim.v.vim_did_enter == 1 then
    look()
    M.refresh()
  end
end

return M
