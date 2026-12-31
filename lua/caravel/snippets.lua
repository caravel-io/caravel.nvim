-- The snippets in snippets/caravel.json, as completion items. So whatever completes from a language server has them, and no
-- plugin for snippets is needed.
local M = {}

M.file = vim.fs.joinpath(vim.fs.dirname(debug.getinfo(1, "S").source:sub(2)), "../../snippets/caravel.json")

local items

function M.items()
  if not items then
    items = {}
    for _, snippet in pairs(vim.json.decode(table.concat(vim.fn.readfile(M.file), "\n"))) do
      local body = table.concat(snippet.body, "\n")
      table.insert(items, {
        label = snippet.prefix,
        kind = vim.lsp.protocol.CompletionItemKind.Snippet,
        detail = snippet.description,
        insertText = body,
        insertTextFormat = vim.lsp.protocol.InsertTextFormat.Snippet,
        -- After what luau-lsp has, such as the parameters of a resource.
        sortText = "~" .. snippet.prefix,
      })
    end
  end
  return items
end

-- Add them to what luau-lsp answered, if the text before the cursor is only a word: a snippet is a whole statement.
function M.add(result, buffer, position)
  local line = vim.api.nvim_buf_get_lines(buffer, position.line, position.line + 1, false)[1] or ""
  if not line:sub(1, position.character):match("^%s*[%w_]*$") then
    return result
  end
  result = result or {}
  vim.list_extend(result.items or result, vim.deepcopy(M.items()))
  return result
end

return M
