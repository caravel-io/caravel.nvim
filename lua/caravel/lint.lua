-- What `caravel lint` finds, as diagnostics, each time a file is saved. What counts as a mistake is decided there, and not here.
local M = {}

M.namespace = vim.api.nvim_create_namespace("caravel_lint")

-- By root: the buffers that have diagnostics, and the `caravel lint` that is running.
local shown, running = {}, {}

-- The place that a message names first, such as in `File /etc/motd at manifests/profile/motd.cvl:3: ...`, or without a line in
-- `data/web1.cvl has a value that is not encrypted yet`. Files are named from the root.
local function place(message, root)
  local function there(file)
    return vim.uv.fs_stat(vim.fs.joinpath(root, file)) ~= nil
  end
  local first = message:match("^[^\n]*")
  local at = 1
  while true do
    local from, to, file, line = first:find("([^%s:]+):(%d+)", at)
    if not from then
      break
    end
    if there(file) then
      -- A mistake in a template comes after the place of the `File` that uses it.
      local inner, number = first:sub(to + 1):match("^: ([^%s:]+):(%d+): ")
      if inner and there(inner) then
        return inner, tonumber(number)
      end
      return file, tonumber(line)
    end
    at = to + 1
  end
  local file = first:match("^([^%s:]+)")
  if file and file:find("%.") and file:sub(1, 1) ~= "/" and there(file) then
    return file, 1
  end
end

-- What `caravel lint` printed, as a list with `file`, `line`, `severity` and `message`. Without a `file`, it is about the whole project.
function M.parse(text, root)
  local found = {}
  for line in vim.gsplit(vim.trim(text), "\n", { plain = true }) do
    local kind, message = line:match("^(%l+): (.*)$")
    if kind == "error" or kind == "warning" then
      table.insert(found, {
        severity = vim.diagnostic.severity[kind == "error" and "ERROR" or "WARN"],
        message = message,
      })
    elseif #found > 0 then
      found[#found].message = found[#found].message .. "\n" .. line
    end
  end
  for _, item in ipairs(found) do
    item.file, item.line = place(item.message, root)
    -- It is shown at that line anyway.
    local start = item.file and ("%s:%d: "):format(item.file, item.line)
    if start and vim.startswith(item.message, start) then
      item.message = item.message:sub(#start + 1)
    end
  end
  return found
end

local function show(root, buffer, found)
  for _, old in ipairs(shown[root] or {}) do
    if vim.api.nvim_buf_is_valid(old) then
      vim.diagnostic.reset(M.namespace, old)
    end
  end
  local by_buffer = {}
  for _, item in ipairs(found) do
    local at = item.file and vim.fn.bufadd(vim.fs.joinpath(root, item.file)) or buffer
    by_buffer[at] = by_buffer[at] or {}
    table.insert(by_buffer[at], {
      lnum = (item.line or 1) - 1,
      col = 0,
      severity = item.severity,
      message = item.message,
      source = "caravel lint",
    })
  end
  shown[root] = vim.tbl_keys(by_buffer)
  for at, items in pairs(by_buffer) do
    if vim.api.nvim_buf_is_valid(at) then
      vim.diagnostic.set(M.namespace, at, items)
    end
  end
end

-- Check the project in `root`, or only `file` if there is none, and show what was found. `buffer` is the one that was saved.
function M.run(root, file, buffer)
  if running[root] then
    running[root]:kill("sigterm")
    running[root] = nil
  end
  local job
  local function done(result)
    if running[root] ~= job then
      return
    end
    running[root] = nil
    -- Anything else is no answer, such as from a version without `lint`.
    if result.code == 0 or result.code == 1 then
      show(root, buffer, M.parse(result.stderr or "", root))
    end
  end
  local ok, started = pcall(vim.system, { "caravel", "lint", file or "." }, { text = true, cwd = root }, vim.schedule_wrap(done))
  if ok then
    job = started
    running[root] = job
  end
end

-- Whether an answer is still to come.
function M.busy(root)
  return running[root] ~= nil
end

return M
