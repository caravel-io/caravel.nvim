-- Run with `nvim -l tests/lint.lua`. Needs `caravel` in PATH.
vim.opt.runtimepath:prepend(".")
local lint = require("caravel.lint")

local failed = 0
local function check(what, ok, more)
  failed = failed + (ok and 0 or 1)
  print((ok and "ok: " or "FAIL: ") .. what .. (ok and "" or "\n" .. vim.inspect(more)))
end

local root = vim.fn.resolve(vim.fn.tempname())
local function write(name, text)
  local path = root .. "/" .. name
  vim.fn.mkdir(vim.fs.dirname(path), "p")
  vim.fn.writefile(vim.split(text, "\n"), path)
  return path
end

-- What is shown after saving: `file:line` of each, in order.
local saved
local function places(file)
  lint.run(root, file, saved)
  local before = false
  vim.wait(10000, function()
    before = before or not lint.busy(root)
    return before
  end, 10)
  local all = {}
  for _, item in ipairs(vim.diagnostic.get(nil, { namespace = lint.namespace })) do
    local name = vim.api.nvim_buf_get_name(item.bufnr):sub(#root + 2)
    table.insert(all, name .. ":" .. item.lnum + 1)
  end
  table.sort(all)
  return table.concat(all, " ")
end
local function finds(what, wanted, file)
  local got = places(file)
  check(what, got == wanted, { got = got, wanted = wanted })
end

write("Caravel.toml", "[dependencies]\nmotd = { path = \"modules/motd\" }")
write("data/web.cvl", "return { port = 80 }")
write("modules/motd/Banner.cvl", "export type Params = { name: string }\nreturn function(p: Params)\n  caravel.core.File{ path = '/etc/motd', content = p.name }\nend")
local role = write("role.cvl", "local data = require('data/web')\n\nprint(data.port)")
saved = vim.fn.bufadd(role)
finds("no mistake", "")
write("role.cvl", "local data = require('data/web')\n\ncaravel.core.File{ path = '/x', contents = 'x' }")
write("other.cvl", "\nprint(undefined_name)")
finds("a mistake in this file and in another", "other.cvl:2 role.cvl:3")
write("other.cvl", "")
finds("what was mended goes away", "role.cvl:3")
write("role.cvl", "caravel.motd.Banner{ name = 1 }\n")
finds("a parameter of a module", "role.cvl:1")
write("t.tmpl", "one\n<%= nope %>")
write("role.cvl", "\n\ncaravel.core.File{ path = '/x', template = 't.tmpl', vars = { a = 1 } }")
finds("a mistake in a template", "t.tmpl:2")
write("role.cvl", "x = = 1")
finds("a syntax error", "role.cvl:1")
write("role.cvl", "")
write("data/web.cvl", "\n\nreturn { pw = caravel.encrypt('pieces-of-eight') }")
check("a value that is not encrypted", places():find("data/web.cvl:1", 1, true), places())
write("data/web.cvl", "return {}")
write("Caravel.toml", "x = [")
finds("a mistake about the whole project", "role.cvl:1")
vim.fn.delete(root .. "/Caravel.toml")
write("role.cvl", "\n\nprint(undefined_name)")
finds("a file without a project", "role.cvl:3", role)

-- The line that `unseal()` is missing for. The value itself is not read.
local items = lint.parse("error: role.cvl:1: db is a secret of data/web.cvl that was not opened\n  in motd.Banner x at other.cvl:3\nwarning: something", root)
check("the first place counts", #items == 2 and items[1].file == "role.cvl" and items[1].line == 1, items)
check("more lines, and a warning", items[1].message:find("^db is a secret.*\n  in motd.Banner") and not items[2].file and items[2].severity == vim.diagnostic.severity.WARN, items)
vim.fn.delete(root, "rf")
os.exit(failed == 0 and 0 or 1)
