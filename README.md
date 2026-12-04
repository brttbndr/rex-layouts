# rex-layouts

Tiling layouts and a zen pane for [Rex](https://www.superlogical.com/rex),
the terminal and multiplexer from Superlogical.

One key rearranges a tab's panes into the next layout, the way `next-layout`
does in tmux or `mod-space` does in XMonad. Panes keep running and keep their
order.

## Install

```sh
git clone https://github.com/brttbndr/rex-layouts ~/.config/rex/rex-layouts
```

In `~/.config/rex/init.lua`:

```lua
require("rex-layouts").setup({})

rex.bind("alt+space", "layout_cycle")
rex.bind("alt+f", "layout_zen")
```

Then run `rex config reload`. To update, `git pull` and reload.

## Actions

| Action | What it does |
| --- | --- |
| `layout_cycle` | Rearranges the tab as the next layout in `cycle` |
| `layout_main_vertical` | First pane on the left, the rest stacked on the right |
| `layout_main_horizontal` | First pane on top, the rest side by side below |
| `layout_dwindle` | Each pane takes half of the space left: 1/2, 1/4, 1/8 … |
| `layout_even_horizontal` | Side by side, equal widths |
| `layout_even_vertical` | Stacked, equal heights |
| `layout_zen` | Floats the pane over the tab, keeping its place; run it again to put it back |

All of them are in the command palette too.

## Options

These are the defaults:

```lua
require("rex-layouts").setup({
  cycle = { "main_vertical", "dwindle", "even_horizontal" },
  main_ratio = 0.6, -- the main pane's share in the main_* layouts
  zen = {
    bounds = { 0.05, 0.03, 0.9, 0.94 }, -- x, y, w, h as fractions of the tab
    hint = "run Zen Pane again to put it back", -- name your key here
    colors = { title = "#bd93f9", text = "#f8f8f2", hint = "#6272a4" },
  },
})
```

## Your own layouts

A layout's `build` function gets the tab's pane IDs, left to right and top to
bottom, and returns a tree. A tree is a pane ID or a split:
`split(direction, ratio, before, after)`, where `"horizontal"` puts `before`
on the left and `ratio` is its share. `even(ids, direction, i, j)` lays out
`ids[i..j]` in equal sizes. The tree must keep the panes in the order it got
them.

```lua
local layouts = require("rex-layouts")

layouts.setup({
  layouts = {
    two_up = {
      title = "Two Up",
      build = function(ids)
        if #ids == 2 then
          return layouts.even(ids, "horizontal")
        end
        return layouts.split("vertical", 0.7,
          layouts.split("horizontal", 0.5, ids[1], ids[2]),
          layouts.even(ids, "horizontal", 3))
      end,
    },
  },
  cycle = { "main_vertical", "two_up" },
})
```

Each layout gets a `layout_<name>` action.

## Development

The checks run in Docker, so the only tools you need are `just` and Docker:

```sh
just check   # format, lint, type-check, 100% coverage, Lua 5.1 and LuaJIT
just e2e     # against your running Rex server, in a scratch session
```

## License

[MIT](LICENSE). The zen idea comes from
[LockeAG/rex-config](https://github.com/LockeAG/rex-config).
