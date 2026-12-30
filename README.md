# caravel.nvim

Neovim support for [Caravel](https://caravel-io.github.io/caravel/) manifests (`*.cvl`):

- highlighting;
- completion, with a description of each parameter;
- documentation when you hover over a resource, a parameter, a returned property or a fact;
- errors for wrong types, values and property names;
- formatting, which aligns the `=` of the parameters of each resource;
- an icon for `*.cvl` files, with nvim-web-devicons or mini.icons.

Caravel is in early development.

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
For richer colors, install the `luau` Tree-sitter parser.

## Good to know

- Types and descriptions come from `caravel editor types`, so they match the version you
  have installed.
- They include the modules listed in the project's `Caravel.toml`. When you save a module's
  resource, its new parameters and comments show straight away.
- Files are checked in Luau's strict mode. Add `--!nonstrict` to a file, or a `.luaurc`
  to the project, to relax it.
- The project root is the nearest `Caravel.toml`, else the highest `init.cvl`.
- The icon is the sailboat of [Nerd Fonts](https://www.nerdfonts.com), as those have none for Caravel. For another
  character, set `vim.g.caravel_icon`. One that you set for `cvl` in the icon plugin itself stays.
- `:lua vim.lsp.buf.format()` aligns the parameters of the resources in a file, and changes nothing else. Data and other tables
  stay as they are. If your configuration formats files when you save them, it does this too.
- `require` is not followed: no completion for what another file returns.

See `:help caravel`.

## License

[Apache-2.0](LICENSE).
