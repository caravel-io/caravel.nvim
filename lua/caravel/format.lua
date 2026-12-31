-- Formatting, by `caravel fmt`. The style is decided there, and not here.
local M = {}

-- What to change in `old` to get `new`, as LSP text edits of whole lines. What stays the same is not touched, so that marks and
-- folds stay where they are.
function M.edits(old, new)
  local lines = vim.split(new, "\n", { plain = true })
  local edits = {}
  for _, hunk in ipairs(vim.diff(old, new, { result_type = "indices" })) do
    local from, removed, to, added = unpack(hunk)
    -- Where nothing is removed, the new lines go after the line `from`.
    local first = removed == 0 and from or from - 1
    local text = table.concat(vim.list_slice(lines, to, to + added - 1), "\n")
    table.insert(edits, {
      range = {
        start = { line = first, character = 0 },
        ["end"] = { line = first + removed, character = 0 },
      },
      newText = added > 0 and text .. "\n" or "",
    })
  end
  return edits
end

-- Format this text, and call `done` with an error or the edits.
function M.run(text, done)
  if not text:find("\n$") then
    text = text .. "\n"
  end
  local function answer(result)
    if result.code == 0 then
      return done(nil, M.edits(text, result.stdout))
    end
    local message = vim.trim(result.stderr or "")
    if message:find("unrecognized subcommand", 1, true) then
      message = "formatting needs Caravel 0.9.0 or newer"
    end
    done({ code = -32803, message = (message:gsub("^error: ", "")) })
  end
  local ok, err = pcall(vim.system, { "caravel", "fmt", "--no-color", "-" }, { text = true, stdin = text }, vim.schedule_wrap(answer))
  if not ok then
    vim.schedule(function()
      done({ code = -32803, message = "cannot run caravel: " .. err })
    end)
  end
end

return M
