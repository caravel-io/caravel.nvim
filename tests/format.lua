-- Run with `nvim -l tests/format.lua`. Needs `caravel` in PATH.
vim.opt.runtimepath:prepend(".")
local format = require("caravel.format")

local failed = 0
local function check(what, ok, more)
  failed = failed + (ok and 0 or 1)
  print((ok and "ok: " or "FAIL: ") .. what .. (ok and "" or "\n" .. tostring(more)))
end

-- What a buffer holds after formatting it, and the error if there was one.
local function formatted(text)
  local buffer = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_lines(buffer, 0, -1, false, vim.split(text, "\n"))
  local finished, err, count
  format.run(text, function(e, edits)
    finished, err, count = true, e, edits and #edits
    vim.lsp.util.apply_text_edits(edits or {}, buffer, "utf-16")
  end)
  vim.wait(5000, function()
    return finished
  end)
  return table.concat(vim.api.nvim_buf_get_lines(buffer, 0, -1, false), "\n"), err, count
end

for what, case in pairs({
  ["parameters"] = { 'File{ path = "/é", content = "a" }', 'File{\n  path    = "/é",\n  content = "a",\n}' },
  ["a change at the end"] = { "local a = 1\nf{}\nlocal  b = 2", "local a = 1\nf{}\nlocal b = 2" },
  ["lines that go away"] = { "\n\nlocal a = 1\n\n\n\nlocal b = 2", "local a = 1\n\nlocal b = 2" },
  ["an entry more"] = { "return {\n  a = 1, b = 2,\n  c = 3,\n}", "return {\n  a = 1,\n  b = 2,\n  c = 3,\n}" },
}) do
  local got, err = formatted(case[1])
  check(what, got == case[2] and not err, got .. vim.inspect(err))
end

local _, _, count = formatted("local a = 1\n")
check("nothing to change", count == 0, count)
local text, err = formatted("local = 1")
check("a mistake", text == "local = 1" and err and err.message:find("input:1:", 1, true), vim.inspect(err))
os.exit(failed == 0 and 0 or 1)
