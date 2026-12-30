-- Run with `nvim -l tests/format.lua`.
vim.opt.runtimepath:prepend(".")
local format = require("caravel.format")

local function formatted(text)
  local buffer = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_lines(buffer, 0, -1, false, vim.split(text, "\n"))
  vim.lsp.util.apply_text_edits(format.edits(text), buffer, "utf-16")
  return table.concat(vim.api.nvim_buf_get_lines(buffer, 0, -1, false), "\n")
end

local failed = 0
local function check(what, before, after)
  for _, text in ipairs({ before, after }) do
    local got = formatted(text)
    if got ~= after then
      failed = failed + 1
      print(("FAIL: %s\n--- expected\n%s\n--- got\n%s"):format(what, after, got))
      return
    end
  end
  print("ok: " .. what)
end

check("the parameters of a resource",
  'File{\n  path = "/é",\n  content = "a = b",\n  mode   = "0644",\n}',
  'File{\n  path    = "/é",\n  content = "a = b",\n  mode    = "0644",\n}')
check("a parameter that is gone leaves no space", 'File{\n  path    = "/a",\n  mode    = "0644",\n}', 'File{\n  path = "/a",\n  mode = "0644",\n}')
check("one without spaces", 'File{\n  path="/a",\n  ensure = "absent",\n}', 'File{\n  path   ="/a",\n  ensure = "absent",\n}')
check("each resource by itself",
  'local c = File{\n  path = "/a",\n  on_change = Exec{\n    command = "b",\n    on_demand = true,\n  }.run,\n}\nApt{ name = "x" }',
  'local c = File{\n  path      = "/a",\n  on_change = Exec{\n    command   = "b",\n    on_demand = true,\n  }.run,\n}\nApt{ name = "x" }')
check("text in strings and comments stays",
  'File({\n  path = "/a", -- x = {\n  --[[\n  b = 1,\n  ]]\n  content = [[\n{\n  a = 1,\n  abc = 2,\n]],\n})',
  'File({\n  path    = "/a", -- x = {\n  --[[\n  b = 1,\n  ]]\n  content = [[\n{\n  a = 1,\n  abc = 2,\n]],\n})')
for what, text in pairs({
  ["data stays"] = 'return {\n  port = 1,\n  name = "x",\n  sites = {\n    a = 1,\n    bcd = 2,\n  },\n}',
  ["a table in a parameter stays"] = 'File{\n  vars = {\n    a = 1,\n    bcd = 2,\n  },\n}',
  ["code in a function stays"] = "try{\n  run = function()\n    a = 1\n    bcd = 2\n    if a == 1 then return end\n  end,\n}",
  ["several on one line stay"] = "File{ path = 1, content = 2 }",
  ["a loop stays"] = "for _, x in {\n  a = 1,\n  bcd = 2,\n} do end",
  ["code that is not finished stays"] = 'File{\n  path = "/a,\n  content = 2,\n}',
  ["nothing"] = "",
}) do
  check(what, text, text)
end
os.exit(failed == 0 and 0 or 1)
