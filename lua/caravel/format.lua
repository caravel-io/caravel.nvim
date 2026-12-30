-- Formatting: align the `=` of the parameters of each resource. Nothing else is changed.
local M = {}

-- Words that can stand before a table which is not the argument of a call.
local keywords = {}
for _, word in ipairs({ "and", "do", "else", "elseif", "if", "in", "not", "or", "return", "then", "until", "while" }) do
  keywords[word] = true
end

-- Whether what is before a `{` makes that table the argument of a call, as in `cvl.File{` or `Backup({`.
local function is_call(head)
  local name = head:match("([%a_][%w_]*)%s*%(?%s*$")
  return name ~= nil and not keywords[name]
end

-- For each table with parameters, those that begin a line: { line, name, from, to }. `from` and `to` are around the
-- space between the name and its `=`, counted in bytes from 0. Nothing if the code has a string or comment without an end.
local function tables(text)
  local found, open = {}, {}
  -- The last character that is not a space or in a comment. A name in a table follows one of `{`, `,` and `;`.
  local last
  local line, start, at = 0, 1, 1
  local function skip(to)
    local _, breaks = text:sub(at, to):gsub("\n", "")
    if breaks > 0 then
      line = line + breaks
      start = to - #text:sub(at, to):match("[^\n]*$") + 1
    end
    at = to + 1
  end
  while at <= #text do
    local char = text:sub(at, at)
    local comment = text:find("^%-%-", at) ~= nil
    local level = text:match("^%-%-%[(=*)%[", at) or text:match("^%[(=*)%[", at)
    if level then
      local _, stop = text:find("]" .. level .. "]", at, true)
      if not stop then
        return
      end
      skip(stop)
      last = comment and last or "]"
    elseif comment then
      skip((text:find("\n", at, true) or #text + 1) - 1)
    elseif char == '"' or char == "'" or char == "`" then
      local stop = at + 1
      while stop <= #text and text:sub(stop, stop) ~= char do
        stop = stop + (text:sub(stop, stop) == "\\" and 2 or 1)
      end
      if stop > #text then
        return
      end
      skip(stop)
      last = char
    elseif char:match("[%a_]") then
      local name, space = text:match("^([%w_]+)([ \t]*)=%f[^=]", at)
      local inner = open[#open]
      if name and inner and last and last:match("[{,;]") and text:sub(start, at - 1):match("^%s*$") then
        local from = at - start + #name
        table.insert(inner, { line = line, name = name, from = from, to = from + #space })
      end
      last = "a"
      skip(at + #text:match("^[%w_]+", at) - 1)
    else
      if char == "{" then
        local params = is_call(text:sub(math.max(1, at - 200), at - 1)) and {}
        table.insert(open, params)
        if params then
          table.insert(found, params)
        end
      elseif char == "}" then
        table.remove(open)
      end
      if char:match("%S") then
        last = char
      end
      skip(at)
    end
  end
  return found
end

-- The changes that align this text, as LSP text edits. A name comes first on its line, so bytes and characters are the same.
function M.edits(text)
  local lines = vim.split(text, "\n", { plain = true })
  local edits = {}
  for _, params in ipairs(tables(text) or {}) do
    local widest = 0
    for _, param in ipairs(params) do
      widest = math.max(widest, #param.name)
    end
    for _, param in ipairs(params) do
      local space = (" "):rep(widest - #param.name + 1)
      if lines[param.line + 1]:sub(param.from + 1, param.to) ~= space then
        table.insert(edits, {
          range = {
            start = { line = param.line, character = param.from },
            ["end"] = { line = param.line, character = param.to },
          },
          newText = space,
        })
      end
    end
  end
  return edits
end

return M
