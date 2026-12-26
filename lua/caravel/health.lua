-- `:checkhealth caravel`
local M = {}

local function run(cmd)
  local ok, result = pcall(function()
    return vim.system(cmd, { text = true }):wait()
  end)
  return ok and result.code == 0, ok and vim.trim(result.stdout or "") or ""
end

function M.check()
  local health = vim.health
  health.start("caravel")

  if vim.lsp.config then
    health.ok("Neovim " .. tostring(vim.version()))
  else
    health.error("Neovim 0.11 or newer is needed for completion and checking")
  end

  if vim.fn.executable("caravel") == 0 then
    health.error("`caravel` is not on your PATH", "Without it, resources are not completed or checked")
  else
    local _, version = run({ "caravel", "--version" })
    health.ok(version)
    if not run({ "caravel", "editor", "types" }) then
      health.error("`caravel editor types` failed", "Update caravel")
    elseif not run({ "caravel", "editor", "types", "--docs" }) then
      health.warn("`caravel editor types --docs` failed, so completion has no descriptions", "Update caravel")
    end
  end

  if vim.fn.executable("luau-lsp") == 0 then
    health.error("`luau-lsp` is not on your PATH", {
      "With Mason: :MasonInstall luau-lsp",
      "On a Mac: brew install luau-lsp",
      "Otherwise: https://github.com/JohnnyMorganz/luau-lsp/releases",
      "Restart Neovim afterwards",
    })
  else
    local _, version = run({ "luau-lsp", "--version" })
    health.ok("luau-lsp " .. version)
  end

  if pcall(vim.treesitter.language.inspect, "luau") then
    health.ok("Tree-sitter parser for luau")
  else
    health.info("No Tree-sitter parser for luau: plain syntax highlighting is used")
  end
end

return M
