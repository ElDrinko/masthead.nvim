-- Run: nvim --clean -l test.lua
local failed = 0
local function check(what, ok, err)
  if ok then return end
  failed = failed + 1
  print(("FAIL %s%s"):format(what, err and ": " .. tostring(err) or ""))
end

-- every module loads without other plugins
vim.opt.runtimepath:prepend(vim.fn.getcwd())
for name, kind in vim.fs.dir("lua", { depth = math.huge }) do
  if kind == "file" and vim.endswith(name, ".lua") then
    local module = name:gsub("%.lua$", ""):gsub("/init$", ""):gsub("/", ".")
    check("require " .. module, pcall(require, module))
  end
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
  check("commit-msg: " .. subject, accepts("commit-msg", subject .. "\n", "/dev/stdin") == want)
end
check("pre-push stops main", not accepts("pre-push", "refs/heads/x 1 refs/heads/main 0\n"))
check("pre-push lets a branch through", accepts("pre-push", "refs/heads/x 1 refs/heads/x 0\n"))

print(failed == 0 and "ok" or failed .. " failed")
os.exit(failed == 0 and 0 or 1)
