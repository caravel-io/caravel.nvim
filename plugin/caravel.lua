-- Caravel support for Neovim 0.11+: the `caravel` filetype for *.cvl files, and
-- luau-lsp with type definitions from the installed `caravel`.
if vim.g.loaded_caravel then
  return
end
vim.g.loaded_caravel = true

vim.filetype.add({ extension = { cvl = "caravel" } })

-- Use a Luau Tree-sitter parser for highlighting if one is installed.
vim.treesitter.language.register("luau", "caravel")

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
    return vim.lsp.rpc.start(cmd, dispatchers, { cwd = config.root_dir })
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

vim.api.nvim_create_autocmd("BufWritePost", {
  group = vim.api.nvim_create_augroup("caravel", {}),
  pattern = { "*.cvl", "Caravel.toml" },
  callback = function(event)
    local name = vim.fs.basename(event.file)
    -- Only these can change the types: `VirtualHost.cvl` is a resource of a module.
    if name == "Caravel.toml" or name:match("^%u") then
      refresh(root(event.buf))
    end
  end,
})
