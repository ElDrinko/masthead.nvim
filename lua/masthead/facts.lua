-- Facts about the project a file belongs to, asked in the background.
local M = {}

local facts = {} -- by project directory, or by directory if there is no project
local diffs = {} -- by file: added and removed lines since the last commit, as saved
local listener = function() end

function M.on_change(f) listener = f end

local function dir_of(buf)
  local name = vim.api.nvim_buf_get_name(buf)
  local file = vim.bo[buf].buftype == "" and name ~= ""
  return file and vim.fs.dirname(name) or vim.uv.cwd()
end

local function key(buf)
  local dir = dir_of(buf)
  return vim.fs.root(dir, ".git") or dir
end

-- language, name and version from the manifest in a directory
local function package(dir)
  local function read(file)
    local f = io.open(dir .. "/" .. file)
    if not f then return end
    local s = f:read(65536) or ""
    f:close()
    return "\n" .. s
  end
  local function from(s, section, k)
    local body = (s:match("\n%[" .. vim.pesc(section) .. "%]([^\n]*\n.*)") or ""):gsub("\n%[.*", "\n")
    return body:match("\n" .. k .. '%s*=%s*"([^"]*)"')
  end
  local function join(...)
    local out = {}
    for i = 1, select("#", ...) do out[#out + 1] = select(i, ...) end
    return table.concat(out, " ")
  end
  local s = read("Cargo.toml")
  if s then return join("Rust", from(s, "package", "name"), from(s, "package", "version")) end
  s = read("go.mod")
  if s then return join("Go", s:match("\ngo%s+(%S+)"), s:match("\nmodule%s+(%S+)")) end
  s = read("pyproject.toml")
  if s then
    return join("Python", from(s, "project", "name") or from(s, "tool.poetry", "name"),
      from(s, "project", "version") or from(s, "tool.poetry", "version"))
  end
  s = read("package.json")
  if s then
    local ok, v = pcall(vim.json.decode, s)
    v = ok and type(v) == "table" and v or {}
    local function text(x) return type(x) == "string" and x or nil end
    return join("Node", text(v.name), text(v.version))
  end
  s = read("Chart.yaml")
  if s then return join("Helm", s:match('\nname:%s*"?([^\n"]+)'), s:match('\nversion:%s*"?([^\n"]+)')) end
end

-- the closest manifest, but not one from outside the repository
local function closest(dir, root)
  while true do
    local p = package(dir)
    if p then return p end
    local up = vim.fs.dirname(dir)
    if not root or dir == root or up == dir then return "" end
    dir = up
  end
end

local STATES = {
  { "MERGE_HEAD", "MERGING" }, { "rebase-merge", "REBASING" }, { "rebase-apply", "REBASING" },
  { "CHERRY_PICK_HEAD", "CHERRY-PICKING" }, { "REVERT_HEAD", "REVERTING" }, { "BISECT_LOG", "BISECTING" },
}

local function git(root, args, done)
  -- no lock, or this could get in the way of a commit made at the same time
  local cmd = vim.list_extend({ "git", "--no-optional-locks", "-C", root }, args)
  pcall(vim.system, cmd, { text = true, timeout = 10000 }, vim.schedule_wrap(function(r)
    done(r.code == 0 and r.stdout or nil)
    listener()
  end))
end

-- reads `git status --porcelain=v2 --branch --show-stash`
function M.parse(out)
  local f = { ahead = 0, behind = 0, staged = 0, changed = 0, new = 0, conflicts = 0, stash = 0 }
  local oid
  for l in vim.gsplit(out, "\n") do
    local kind, x, y = l:match("^([12u?]) (.)(.?)")
    if l:find("^# branch.head ") then
      f.branch = l:sub(15)
    elseif l:find("^# branch.oid ") then
      oid = l:sub(14, 20)
    elseif l:find("^# branch.ab ") then
      local a, b = l:match("%+(%d+) %-(%d+)")
      f.ahead, f.behind = tonumber(a) or 0, tonumber(b) or 0
    elseif l:find("^# stash ") then
      f.stash = tonumber(l:sub(9)) or 0
    elseif kind == "u" then
      f.conflicts = f.conflicts + 1
    elseif kind == "?" then
      f.new = f.new + 1
    elseif kind then
      f.staged = f.staged + (x ~= "." and 1 or 0)
      f.changed = f.changed + (y ~= "." and 1 or 0)
    end
  end
  if f.branch == "(detached)" then f.branch, f.detached = oid, true end
  return f
end

function M.look(buf)
  if not vim.api.nvim_buf_is_valid(buf) then return end
  local dir = dir_of(buf)
  local root = vim.fs.root(dir, ".git")
  local at = root or dir
  local f = facts[at] or {}
  facts[at] = f
  f.name, f.package, f.repo = vim.fs.basename(at), closest(dir, root), root ~= nil
  listener()
  if not root then return end
  git(root, { "status", "--porcelain=v2", "--branch", "--show-stash" }, function(out)
    if out then f.git = M.parse(out) end
  end)
  git(root, { "log", "-1", "--format=%ct %s" }, function(out)
    local time, subject = (out or ""):match("^(%d+) ([^\n]*)")
    f.time, f.subject = tonumber(time), subject
  end)
  git(root, { "rev-parse", "--absolute-git-dir" }, function(out)
    f.state = nil
    for _, s in ipairs(out and STATES or {}) do
      if vim.uv.fs_stat(vim.trim(out) .. "/" .. s[1]) then
        f.state = s[2]
        break
      end
    end
  end)
  local name = vim.api.nvim_buf_get_name(buf)
  if vim.bo[buf].buftype == "" and name ~= "" then
    git(root, { "diff", "--numstat", "--no-ext-diff", "--no-textconv", "HEAD", "--", name }, function(out)
      local add, del = (out or ""):match("^(%d+)\t(%d+)")
      diffs[name] = add and { add, del } or nil
    end)
  end
end

function M.of(buf) return facts[key(buf)] or {} end

function M.diff(buf) return diffs[vim.api.nvim_buf_get_name(buf)] end

function M.ago(time)
  local s = math.max(os.time() - time, 0)
  if s < 60 then return s .. "s" end
  if s < 3600 then return math.floor(s / 60) .. "m" end
  if s < 86400 then return math.floor(s / 3600) .. "h" end
  if s < 31536000 then return math.floor(s / 86400) .. "d" end
  return math.floor(s / 31536000) .. "y"
end

-- names of what encloses the cursor, outermost first: types, functions, headings, keys
local NAMED = { "function", "method", "class", "struct", "enum", "trait", "interface", "mod_item", "type_spec", "macro_def" }

-- the type in the receiver of a Go method: `(r *Radio[T])` is Radio
function M.receiver(text) return text:gsub("%b[]", ""):match("([^%s*(),]+),?%s*%)$") end

function M.inside(win, buf)
  if not vim.treesitter.highlighter.active[buf] then return {} end
  local pos = vim.api.nvim_win_get_cursor(win)
  local line = vim.api.nvim_buf_get_lines(buf, pos[1] - 1, pos[1], false)[1] or ""
  local col = math.max(pos[2], (line:find("%S") or 1) - 1)
  local ok, node = pcall(vim.treesitter.get_node, { bufnr = buf, pos = { pos[1] - 1, col } })
  local out = {}
  while ok and node do
    local kind, name = node:type(), nil
    if kind == "impl_item" then
      name = node:field("type")[1]
    elseif kind == "pair" or kind == "block_mapping_pair" then
      name = node:field("key")[1]
    elseif kind == "section" then
      local h = node:child(0)
      name = h and h:type():find("heading") and h or nil
    elseif not kind:find("expression") and vim.iter(NAMED):any(function(w) return kind:find(w, 1, true) end) then
      name = node:field("name")[1] or node:field("declarator")[1]
      -- C hides the name in nested declarators
      while name and name:field("declarator")[1] do name = name:field("declarator")[1] end
    end
    if name then
      local text = vim.split(vim.treesitter.get_node_text(name, buf), "\n")[1]:gsub("^[#%s\"']+", ""):gsub("[\"'%s]+$", "")
      table.insert(out, 1, vim.fn.strcharpart(text, 0, 40))
      -- Go methods stand outside of their type
      local receiver = kind == "method_declaration" and node:field("receiver")[1]
      local owner = receiver and M.receiver(vim.treesitter.get_node_text(receiver, buf))
      if owner then table.insert(out, 1, owner) end
    end
    node = node:parent()
  end
  return out
end

return M
