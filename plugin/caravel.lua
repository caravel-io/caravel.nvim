-- Caravel support for Neovim 0.11+: the `caravel` filetype for *.cvl files, and
-- luau-lsp with type definitions from the installed `caravel`.
if vim.g.loaded_caravel then
  return
end
vim.g.loaded_caravel = true

vim.filetype.add({ extension = { cvl = "caravel" } })

-- Use a Luau Tree-sitter parser for highlighting if one is installed.
vim.treesitter.language.register("luau", "caravel")

-- The icon of *.cvl files, for whichever of these two is installed. Nerd Fonts has no icon for Caravel, so it is the
-- sailboat, `nf-md-sail_boat`. An icon that the user has set stays.
local function icon()
  local boat = vim.g.caravel_icon or vim.fn.nr2char(0xF0EC8)
  local found, devicons = pcall(require, "nvim-web-devicons")
  if found and devicons.get_icons_by_extension and not devicons.get_icons_by_extension().cvl then
    devicons.set_icon({ cvl = { icon = boat, color = "#00a0b4", cterm_color = "37", name = "Caravel" } })
  end
  pcall(require, "mini.icons")
  local mini = _G.MiniIcons
  if mini and not mini.config.extension.cvl then
    -- It only reads its settings in `setup`.
    local own = { glyph = boat, hl = "MiniIconsCyan" }
    local more = { extension = { cvl = own }, filetype = { caravel = own } }
    mini.setup(vim.tbl_deep_extend("keep", mini.config, more))
  end
end

-- After the user's configuration, which may set up those plugins later than this one.
if vim.v.vim_did_enter == 1 then
  icon()
else
  vim.api.nvim_create_autocmd("VimEnter", { once = true, callback = icon })
end

if not vim.lsp.config then
  return
end

local cache = vim.fn.stdpath("cache") .. "/caravel"

local function write(path, text)
  vim.fn.mkdir(vim.fs.dirname(path), "p")
  vim.fn.writefile(vim.split(text, "\n"), path)
  return path
end

-- Run in the project, so that its modules are included. The files are written on each start,
-- so that they always match the installed version.
local function types(root, args)
  local cmd = vim.list_extend({ "caravel", "editor", "types" }, args)
  local ok, result = pcall(function()
    return vim.system(cmd, { text = true, cwd = root }):wait()
  end)
  return ok and result.code == 0 and result.stdout or nil
end

-- What each project's server was started with, by root.
local started = {}
local with_more

local function export(root, name, args)
  local text = types(root, args)
  if not text then
    return nil
  end
  local folder = cache .. "/" .. vim.fn.sha256(root):sub(1, 16)
  return write(folder .. "/" .. name, text), text
end

-- luau-lsp only resolves require() to .lua and .luau files. Caravel resolves it at run
-- time, so drop those reports.
local function without_require_errors(items)
  return vim.tbl_filter(function(d)
    return not d.message:find("Unknown require", 1, true)
  end, items or {})
end

-- The nearest Caravel.toml marks the base. Without one, the highest init.cvl does,
-- because folders loaded with require() may have their own. A lone file uses its folder.
local function root(bufnr)
  local file = vim.api.nvim_buf_get_name(bufnr)
  local marked = vim.fs.root(file, "Caravel.toml")
  if marked then
    return marked
  end
  local found = vim.fs.find("init.cvl", { upward = true, limit = math.huge, path = vim.fs.dirname(file) })
  if #found > 0 then
    return vim.fs.dirname(found[#found])
  end
  return vim.fs.dirname(file)
end

-- Where a parameter is being set: its name, and the resource it is for, such as "core.File".
-- Nothing if the position is anywhere else, such as in a table that is itself a value.
local function parameter_at(buffer, position)
  local line = vim.api.nvim_buf_get_lines(buffer, position.line, position.line + 1, false)[1] or ""
  local col = vim.str_byteindex(line, "utf-16", position.character, false) + 1
  local from = col
  while from > 1 and line:sub(from - 1, from - 1):match("[%w_]") do
    from = from - 1
  end
  local name = line:sub(from):match("^([%a_][%w_]*)%s*=[^=]") or line:sub(from):match("^([%a_][%w_]*)%s*=$")
  if not name or col >= from + #name then
    return
  end
  local before = vim.api.nvim_buf_get_lines(buffer, 0, position.line, false)
  table.insert(before, line:sub(1, from - 1))
  local text = table.concat(before, "\n")

  -- The resource of each `{` still open, or false.
  local open = {}
  -- The last character that is not a space or in a comment. A name in a table follows one of
  -- `{`, `,` and `;`, unlike one in a function.
  local last
  local at = 1
  while at <= #text do
    local rest = text:match("^%-%-(%[=*%[)", at) or text:match("^(%[=*%[)", at)
    local char = text:sub(at, at)
    if rest then
      local _, stop = text:find("]" .. rest:sub(2, -2) .. "]", at, true)
      if not stop then
        return
      end
      at = stop
      last = char == "-" and last or "]"
    elseif text:find("^%-%-", at) then
      at = text:find("\n", at, true)
      if not at then
        return
      end
    elseif char == '"' or char == "'" or char == "`" then
      at = at + 1
      while at <= #text and text:sub(at, at) ~= char do
        at = at + (text:sub(at, at) == "\\" and 2 or 1)
      end
      last = char
    elseif char == "{" then
      local head = text:sub(math.max(1, at - 200), at - 1)
      table.insert(open, head:match("caravel%.([%w_]+%.[%w_]+)%s*%(?%s*$") or false)
    elseif char == "}" then
      table.remove(open)
    end
    if not rest and char:match("%S") and text:sub(at, at) ~= "\n" then
      last = text:sub(at, at)
    end
    at = at + 1
  end
  if last and last:match("[{,;]") then
    return name, open[#open] or nil
  end
end

-- The type and comment of a resource's parameter, from the definitions.
local function parameter_help(definitions, resource, name)
  local prefix = resource:gsub("^core%.", ""):gsub("%.", "_")
  local _, from = definitions:find("export type " .. prefix .. "Params = {\n", 1, true)
  local stop = from and definitions:find("\n}\n", from, true)
  if not stop then
    return
  end
  local comment = {}
  for line in vim.gsplit(definitions:sub(from + 1, stop - 1), "\n", { plain = true }) do
    local text = line:match("^%s*%-%-%- ?(.*)")
    local field, kind = line:match("^%s*([%a_][%w_]*): (.*),$")
    if text then
      table.insert(comment, text)
    elseif field == name then
      return ("```luau\n%s: %s\n```\n%s"):format(name, kind, table.concat(comment, "\n"))
    else
      comment = {}
    end
  end
end

-- The number of a request that is answered here. Those of luau-lsp begin at 1.
local answered = 1e9

-- What luau-lsp does not do well, or not at all.
-- It describes the name of a parameter as a string, with its length. For a resource, it starts with a signature that
-- says nothing which the text below it does not. It does not format, so `caravel fmt` does. It has no snippets for Caravel.
function with_more(client, dir)
  local request = client.request
  client.request = function(method, params, callback, done, ...)
    if method == "textDocument/formatting" then
      answered = answered + 1
      local id = answered
      local buffer = vim.uri_to_bufnr(params.textDocument.uri)
      local lines = vim.api.nvim_buf_get_lines(buffer, 0, -1, false)
      require("caravel.format").run(table.concat(lines, "\n"), function(err, edits)
        if err then
          -- Neovim says nothing about it.
          vim.notify("caravel: " .. err.message, vim.log.levels.WARN)
        end
        callback(err, edits)
        if done then
          done(id)
        end
      end)
      return true, id
    elseif method == "initialize" then
      local respond = callback
      callback = function(err, result, ...)
        if result and result.capabilities then
          result.capabilities.documentFormattingProvider = true
        end
        respond(err, result, ...)
      end
    elseif method == "textDocument/completion" then
      local respond = callback
      callback = function(err, result, ...)
        if not err then
          local buffer = vim.uri_to_bufnr(params.textDocument.uri)
          result = require("caravel.snippets").add(result, buffer, params.position)
        end
        respond(err, result, ...)
      end
    elseif method == "textDocument/hover" then
      local buffer = vim.uri_to_bufnr(params.textDocument.uri)
      local ok, name, resource = pcall(parameter_at, buffer, params.position)
      local help = ok and resource and parameter_help(started[dir] or "", resource, name)
      local respond = callback
      callback = function(err, result, ...)
        if help then
          result = { contents = { kind = "markdown", value = help } }
        elseif result and type(result.contents) == "table" and result.contents.value then
          result.contents.value =
            result.contents.value:gsub("^```luau\nfunction caravel%.[%w_]+%.%u.-\n```\n%-+\n", "")
        end
        respond(err, result, ...)
      end
    end
    return request(method, params, callback, done, ...)
  end
  return client
end

vim.lsp.config("caravel_luau", {
  cmd = function(dispatchers, config)
    -- Strict mode is what reports misspelled properties and wrong values. A
    -- .luaurc in the project, or --!nonstrict in a file, overrides it.
    local base = write(cache .. "/base.luaurc", '{ "languageMode": "strict" }')
    local dir = config.root_dir or vim.fn.getcwd()
    local cmd = { "luau-lsp", "lsp", "--base-luaurc=" .. base }
    if vim.fn.executable("caravel") == 1 then
      local definitions, text = export(dir, "caravel.d.luau", {})
      started[dir] = text
      if definitions then
        table.insert(cmd, "--definitions=@caravel=" .. definitions)
      end
      -- Older versions have no --docs; completion then just lacks descriptions.
      local docs = export(dir, "caravel.docs.json", { "--docs" })
      if docs then
        table.insert(cmd, "--docs=" .. docs)
      end
    else
      vim.notify("caravel: not found on PATH, so resources will not be completed", vim.log.levels.WARN)
    end
    return with_more(vim.lsp.rpc.start(cmd, dispatchers, { cwd = config.root_dir }), dir)
  end,
  filetypes = { "caravel" },
  get_language_id = function()
    return "luau"
  end,
  root_dir = function(bufnr, on_dir)
    -- Checked now, not at startup, as Mason may add it to the PATH after this file runs.
    -- Without a call to on_dir the server is not started.
    if vim.fn.executable("luau-lsp") == 1 then
      on_dir(root(bufnr))
    end
  end,
  handlers = {
    ["textDocument/publishDiagnostics"] = function(err, result, ctx)
      result.diagnostics = without_require_errors(result.diagnostics)
      vim.lsp.handlers["textDocument/publishDiagnostics"](err, result, ctx)
    end,
    ["textDocument/diagnostic"] = function(err, result, ctx)
      if result and result.items then
        result.items = without_require_errors(result.items)
      end
      vim.lsp.handlers["textDocument/diagnostic"](err, result, ctx)
    end,
  },
  settings = {
    ["luau-lsp"] = { platform = { type = "standard" } },
  },
})
vim.lsp.enable("caravel_luau")

-- luau-lsp reads the definitions only when it starts, so start it again when a module's
-- parameters or comments have changed, or another module was added.
local function refresh(dir)
  local text = types(dir, {})
  if not text or text == started[dir] then
    return
  end
  started[dir] = text
  for _, client in ipairs(vim.lsp.get_clients({ name = "caravel_luau" })) do
    if client.root_dir == dir then
      local buffers = vim.tbl_keys(client.attached_buffers)
      client:stop()
      local function again(tries)
        if not client:is_stopped() and tries > 0 then
          vim.defer_fn(function()
            again(tries - 1)
          end, 50)
          return
        end
        for _, buffer in ipairs(buffers) do
          if vim.api.nvim_buf_is_loaded(buffer) then
            -- As when the file was opened.
            vim.api.nvim_exec_autocmds("FileType", { group = "nvim.lsp.enable", buffer = buffer })
          end
        end
      end
      again(100)
    end
  end
end

local group = vim.api.nvim_create_augroup("caravel", {})

-- Newer versions of Neovim make `gq` ask any server that formats. It should go on wrapping comments.
vim.api.nvim_create_autocmd("LspAttach", {
  group = group,
  callback = function(event)
    local client = vim.lsp.get_client_by_id(event.data.client_id)
    if client and client.name == "caravel_luau" and vim.bo[event.buf].formatexpr:find("vim.lsp.formatexpr", 1, true) then
      vim.bo[event.buf].formatexpr = ""
    end
  end,
})

vim.api.nvim_create_autocmd("BufWritePost", {
  group = group,
  pattern = { "*.cvl", "Caravel.toml" },
  callback = function(event)
    local name = vim.fs.basename(event.file)
    -- Only these can change the types: `VirtualHost.cvl` is a resource of a module.
    if name == "Caravel.toml" or name:match("^%u") then
      refresh(root(event.buf))
    end
  end,
})

-- `caravel lint` finds what luau-lsp cannot know, such as a file that is missing, or a secret that was not opened. It checks the whole
-- project, as a change in one file can break another. It takes milliseconds, and changes nothing on this machine.
vim.api.nvim_create_autocmd("BufWritePost", {
  group = group,
  pattern = { "*.cvl", "*.tmpl", "Caravel.toml", "secrets.toml" },
  callback = function(event)
    if vim.g.caravel_lint == false or vim.fn.executable("caravel") == 0 then
      return
    end
    local file = vim.api.nvim_buf_get_name(event.buf)
    local project = vim.fs.root(file, "Caravel.toml")
    if project then
      require("caravel.lint").run(project, nil, event.buf)
    elseif file:match("%.cvl$") then
      require("caravel.lint").run(root(event.buf), file, event.buf)
    end
  end,
})
