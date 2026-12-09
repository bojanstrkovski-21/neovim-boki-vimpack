Session: neovim config sync + archboki-statusline (2026-12-06/07)
Resume:  cd ~ && claude --resume 792f3cb6-7dd3-4a53-8b77-0f324c16aa7d

# Plugins to replace with custom code

Survey of the current plugin list (neovim 0.12). Nothing here is applied yet.
Already done: `lualine.nvim` was replaced by `lua/archboki-statusline.lua`.

## Good candidates for a custom replacement

| Plugin | Why | Effort |
|---|---|---|
| `barbar.nvim` | Used as a plain tabline, with no keymaps in `keymaps.lua`. A custom tabline in the `archboki-statusline` style is feasible: mini.icons, modified marks, current-buffer highlight. | about 60 lines |
| `transparent.nvim` | The job is clearing backgrounds on a list of highlight groups, plus a toggle command. | about 15 lines |
| `fidget.nvim` | Only shows LSP progress. A `LspProgress` autocmd can show it as a statusline segment, with the attached LSP names. | about 30 lines, as a segment in `archboki-statusline` |
| `maximize.nvim` | A tab-split toggle you can write yourself. Installed only recently. | about 10 lines |

## Possible, but riskier or lower value

- `nvim-autopairs`: a basic custom version is about 30 lines. The treesitter checks and the nvim-cmp integration are the hard part, so edge-case handling would be lost.
- `alpha-nvim`: header and buttons are already custom, so a dashboard buffer of your own is 60-80 lines. Small gain.
- `nvim-colorizer`: hex colors via extmarks are about 40 lines. `rgb()`, named colors and Tailwind support would be lost.

## Built-ins that could replace whole stacks (0.12)

- nvim-cmp stack (`nvim-cmp`, `cmp-nvim-lsp`, `cmp-path`, `LuaSnip`, `cmp_luasnip`, `friendly-snippets`): nvim 0.12 has `vim.lsp.completion`, `vim.snippet` and an `autocomplete` option. Not tested against this setup. The biggest simplification and the biggest behavior change. The cmp config lists a `buffer` source, but `cmp-buffer` is not installed, so that entry does nothing.
- `noice.nvim` + `nui.nvim`: `vim._core.ui2` loads in this nvim and is believed to be the new built-in cmdline and message UI. It is experimental, so test it before dropping noice. Noice is hard to replace by hand.

## Consolidation (fewer plugins, no custom code)

- Two fuzzy finders: `telescope.lua` is almost entirely commented out, yet telescope is installed. It is used only by `<leader>fg` and `<leader>fb` in `keymaps.lua`. `fzf-lua` already owns `<leader>ff`. `telescope`, `telescope-fzf-native` and `telescope-themes` could go, with those two keys rebound to fzf-lua.
- Two file explorers: `oil.nvim` and `neo-tree`. Picking one also drops its extra dependencies.
- Two icon packs: `mini.icons` and `nvim-web-devicons`. mini.icons can stand in for devicons through `MiniIcons.mock_nvim_web_devicons()`. Neo-tree needs devicons or the mock.
- About 25 colorscheme plugins. Left alone.

## Keep

`nvim-surround` (used heavily, hard to replicate with dot-repeat), `render-markdown`, `markdown-preview`, treesitter, lspconfig and the mason trio, `lazydev` with `luvit-meta`, and `plenary` and `lush` as dependencies.

## Suggested order

1. `fidget` as a statusline segment.
2. Custom tabline replacing `barbar`.
3. `transparent.nvim`.
4. Telescope removal (cheapest win overall).
