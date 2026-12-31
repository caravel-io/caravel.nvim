-- Run with `nvim -l tests/snippets.lua`.
-- With `caravel` on the PATH, or as $CARAVEL, every snippet is also checked by `caravel validate`, with its defaults.
vim.opt.runtimepath:prepend(".")
local snippets = require("caravel.snippets")

local failed = 0
local function check(what, ok, why)
  if not ok then
    failed = failed + 1
  end
  print((ok and "ok: " or "FAIL: ") .. what .. (ok and "" or "\n" .. (why or "")))
end

local function read(path)
  local file = io.open(path)
  return file and file:read("*a"), file and file:close()
end

-- caravel.zed has the same file, and each README and the help page list it.
local zed = "../caravel.zed/"
local text = read(snippets.file)
if read(zed .. "extension.toml") then
  check("caravel.zed has the same snippets", read(zed .. "snippets/caravel.json") == text, "copy snippets/caravel.json there")
else
  print("skipped: no caravel.zed beside this folder to compare with")
end
local items = snippets.items()
-- In the order of the file.
table.sort(items, function(a, b)
  return text:find('\n  "' .. a.label .. '": {', 1, true) < text:find('\n  "' .. b.label .. '": {', 1, true)
end)
local rows, help = {}, {}
for _, item in ipairs(items) do
  table.insert(rows, ("| `%s` | %s |\n"):format(item.label, item.detail))
  table.insert(help, ("    %-16s%s\n"):format(item.label, item.detail))
end
for path, list in pairs({ ["README.md"] = rows, [zed .. "README.md"] = rows, ["doc/caravel.txt"] = help }) do
  local page = read(path)
  if page then
    list = table.concat(list)
    check(path .. " lists the snippets", page:find(list, 1, true), "it should have:\n" .. list)
  end
end

local function expand(body)
  vim.cmd("enew!")
  vim.bo.expandtab = true
  vim.bo.shiftwidth = 2
  vim.snippet.expand(body)
  vim.snippet.stop()
  return table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n")
end

-- A project with what the defaults refer to.
local caravel = vim.env.CARAVEL or "caravel"
local project = vim.fn.tempname()
local function write(path, content)
  path = project .. "/" .. path
  vim.fn.mkdir(vim.fs.dirname(path), "p")
  vim.fn.writefile(vim.split(content, "\n"), path)
end
write("Caravel.toml", '[dependencies]\nmotd = { path = "modules/motd" }\n')
write("files/motd", "Welcome aboard\n")
write("files/nginx.conf", "events {}\n")
write("templates/app.conf.tmpl", "port = <%= port %>\n")
write("templates/site.conf.tmpl", "server { listen <%= port %>; }\n")
write("manifests/profile/base.cvl", "")
write("manifests/profile/web.cvl", "")

local where = {
  data = "data/web.cvl",
  moduleresource = "modules/motd/Banner.cvl",
}
-- What runs the snippets that are no manifest themselves.
local runs = {
  data = 'assert(require("data/web").port == 8080)',
  moduleresource = 'caravel.motd.Banner{\n  message = "Welcome aboard",\n}',
}
local expanded = {}
for _, item in ipairs(items) do
  local name = item.label
  expanded[name] = expand(item.insertText)
  write(where[name] or name .. ".cvl", expanded[name])
  if runs[name] then
    write(name .. ".cvl", runs[name])
  end
  -- Editors differ in what they do with a tab stop that is there twice, and Neovim does not change the second one.
  local seen, twice = {}, nil
  for stop in item.insertText:gmatch("%${?(%d+)") do
    twice = twice or seen[stop] and stop
    seen[stop] = true
  end
  check(name .. " has each tab stop once", not twice, "twice: " .. tostring(twice))
  if vim.fn.executable(caravel) == 1 then
    local text = vim.trim(expanded[name]) .. "\n"
    local new = vim.system({ caravel, "fmt", "-" }, { text = true, stdin = text }):wait()
    check(name .. " is formatted", new.code == 0 and new.stdout == text, new.stdout .. new.stderr)
  end
end

if vim.fn.executable(caravel) == 1 then
  local facts = vim.json.decode(vim.system({ caravel, "facts", "--output", "json" }):wait().stdout)
  write("data/" .. facts.network.hostname .. ".cvl", expanded.data)
  for _, item in ipairs(items) do
    local file = item.label .. ".cvl"
    local result = vim.system({ caravel, "validate", file }, { cwd = project, text = true }):wait()
    check(item.label .. " is valid", result.code == 0, result.stdout .. result.stderr .. expanded[item.label])
  end
else
  print("skipped: no `caravel` to check the snippets with")
end
vim.fn.delete(project, "rf")

-- They are only offered where a statement can begin.
vim.cmd("enew!")
local function offered(line, result)
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { line })
  return snippets.add(result, 0, { line = 0, character = #line })
end
check("offered for a word", #offered("  pf", nil) == #items)
check("added to a list", #offered("pf", { isIncomplete = false, items = { { label = "x" } } }).items == #items + 1)
check("not after a dot", offered("caravel.core.F", nil) == nil)
check("not in a string", offered('  path = "f', nil) == nil)
os.exit(failed == 0 and 0 or 1)
