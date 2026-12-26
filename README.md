# caravel.nvim

Neovim support for [Caravel](https://caravel-io.github.io/caravel/) manifests (`*.cvl`):

- highlighting;
- completion, with a description of each parameter;
- documentation when you hover over a resource, a returned property or a fact;
- errors for wrong types, values and property names.

Caravel is in early development and not released yet.

## Install

You need Neovim 0.11 or newer, and on your `PATH`:

- `caravel`;
- [`luau-lsp`](https://github.com/JohnnyMorganz/luau-lsp). Install it from Neovim with
  [Mason](https://github.com/mason-org/mason.nvim) (`:MasonInstall luau-lsp`), or on a Mac
  with `brew install luau-lsp`.

With Neovim's own plugin manager (0.12 or newer):

```lua
vim.pack.add({ "https://github.com/caravel-io/caravel.nvim" })
```

With [lazy.nvim](https://lazy.folke.io):

```lua
{ "caravel-io/caravel.nvim", lazy = false }
```

There is nothing to configure. If something is missing, `:checkhealth caravel` says what.
For richer colours, install the `luau` Tree-sitter parser.

## Good to know

- Types and descriptions come from `caravel editor types`, so they match the version you
  have installed.
- They include the modules listed in the project's `Caravel.toml`. When you save a module's
  resource, its new parameters and comments show straight away.
- Files are checked in Luau's strict mode. Add `--!nonstrict` to a file, or a `.luaurc`
  to the project, to relax it.
- The project root is the nearest `Caravel.toml`, else the highest `init.cvl`.
- `require` is not followed: no completion for what another file returns.
- Hovering over a parameter inside `File{ ... }` shows only its type.

See `:help caravel`.

## License

[Apache-2.0](LICENSE).
