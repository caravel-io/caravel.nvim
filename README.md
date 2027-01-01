# caravel.nvim

Neovim support for [Caravel](https://caravel-io.github.io/caravel/) manifests (`*.cvl`):

- highlighting;
- completion, with a description of each parameter;
- documentation when you hover over a resource, a parameter, a returned property or a fact;
- errors for wrong types, values and property names;
- what `caravel lint` finds in the whole project, each time you save;
- formatting, with `caravel fmt`;
- [snippets](#snippets) for common code;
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

## Snippets

Type a prefix at the start of a line, and choose the snippet from the completion menu. The values in it are examples: type over
each, and press `<Tab>` for the next one.

They come with the completion of luau-lsp, so no snippet plugin is needed. A completion plugin that expands the snippets of
language servers shows them without further setup. For Neovim's own completion, put this in your configuration, and press
`<C-x><C-o>` to complete and `<C-y>` to accept:

```lua
vim.o.completeopt = "menuone,popup"
vim.api.nvim_create_autocmd("LspAttach", {
  callback = function(event)
    local client = vim.lsp.get_client_by_id(event.data.client_id)
    if client and client.name == "caravel_luau" then
      vim.lsp.completion.enable(true, client.id, event.buf)
    end
  end,
})
```

| Prefix | What it is |
|---|---|
| `package` | Package: install one |
| `packages` | Package: install several |
| `file` | File with its content in the manifest |
| `filesource` | File copied from the project |
| `filetemplate` | File made from a template |
| `filedir` | File: a directory |
| `filelink` | File: a symbolic link |
| `fileabsent` | File that must not exist |
| `fileline` | FileLine: one line in a file that something else owns |
| `service` | Service that runs, also after a reboot |
| `pfs` | Package, File and Service, with a restart when the file changes |
| `pfsreload` | Package, File and Service, with a reload when the file changes |
| `user` | User |
| `group` | Group |
| `authorizedkey` | AuthorizedKey: an SSH key of a user |
| `exec` | Exec that runs until a file exists |
| `execunless` | Exec that runs unless a command succeeds |
| `timer` | Timer: a command on a schedule of systemd |
| `cron` | Cron: a command on a schedule of cron |
| `mount` | Mount, with its directory |
| `sysctl` | Sysctl: a setting of the kernel |
| `gitrepo` | GitRepo: a checkout of a repository |
| `role` | Role: a list of profiles |
| `profile` | Profile with its own values |
| `data` | Data file: values for a profile or a host |
| `hostdata` | Values from the data file of this host |
| `foreach` | Loop over a list |
| `ifos` | Code for each family of systems |
| `try` | caravel.try: do something when a part of the run fails |
| `moduleresource` | Resource of a module, in a file such as modules/motd/Banner.cvl |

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
- `:lua vim.lsp.buf.format()` formats a file as `caravel fmt` does, which needs Caravel 0.9.0. If your configuration formats files when
  you save them, it does this too. A file with a mistake in it stays as it is, and a message says where the mistake is.
- When you save a file, `caravel lint` runs in the background, and its errors appear at their lines, also in other files of the project. Until
  the next time you save, they stay where they are. `:lua vim.diagnostic.setqflist()` lists all of them. To turn this off, set
  `vim.g.caravel_lint = false`.
- `require` is not followed: no completion for what another file returns.

See `:help caravel`.

## Development

`snippets/caravel.json` must be the same as in [caravel.zed](https://github.com/caravel-io/caravel.zed): change it here, and copy it
there. The lists of prefixes are written by hand, in both READMEs and in `doc/caravel.txt`.

```sh
nvim -l tests/format.lua
nvim -l tests/lint.lua
nvim -l tests/snippets.lua
```

The last one checks each snippet with `caravel validate`, that the lists are complete, and that the file is the same in
`../caravel.zed`, if that folder is there.

## License

[Apache-2.0](LICENSE).
