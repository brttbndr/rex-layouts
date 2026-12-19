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
rex.bind("alt+shift+space", "layout_cycle_prev")
rex.bind("alt+z", "layout_zen")
rex.bind("alt+shift+enter", "layout_promote")
-- The rest use tmux's prefix, ctrl+a here, and tmux's keys where tmux has
-- one: prefix ctrl+o rotate-window, prefix { and } swap-pane.
rex.bind("ctrl+a>ctrl+o", "layout_rotate_next")
rex.bind("ctrl+a>alt+o", "layout_rotate_prev")
rex.bind("ctrl+a>shift+]", "layout_swap_next")
rex.bind("ctrl+a>shift+[", "layout_swap_prev")
rex.bind("ctrl+a>m", "layout_focus_main")
rex.bind("ctrl+a>shift+.", "layout_main_grow")
rex.bind("ctrl+a>shift+,", "layout_main_shrink")
rex.bind("ctrl+a>b", "layout_balance")
```

These keys are suggestions. Most alt keys already do something at a shell
prompt, such as alt+b and alt+f for word motion, so the rarer actions sit
behind a prefix. Check `rex keymap` for clashes with your own bindings.

Then run `rex config reload`. To update, `git pull` and reload.

## Actions

All of them are in the command palette too, under Layout.

### Layouts

| Action | What it does |
| --- | --- |
| `layout_main_vertical` | First pane on the left, the rest stacked on the right |
| `layout_main_horizontal` | First pane on top, the rest side by side below |
| `layout_dwindle` | Each pane takes half of the space left: 1/2, 1/4, 1/8 … |
| `layout_grid` | Rows of panes, as close to square as the count allows (tmux's `tiled`) |
| `layout_three_column` | First pane on the left half, the rest in two stacks on the right half |
| `layout_even_horizontal` | Side by side, equal widths |
| `layout_even_vertical` | Stacked, equal heights |
| `layout_cycle` | Rearranges the tab as the next layout in `cycle` |
| `layout_cycle_prev` | Rearranges the tab as the previous layout in `cycle` |

When a tab already has a layout's splits and only the sizes differ, as after
you drag a border, the layout action resizes the splits instead of moving
panes.

### Moving panes

A tab's panes have an order: left to right, top to bottom. The first pane is
the main pane. These actions move panes through the places of the current
layout and keep its splits. Focus stays with the pane you were in.

| Action | What it does | Elsewhere |
| --- | --- | --- |
| `layout_rotate_next` | Moves every pane one place forward; the last becomes the first | tmux `rotate-window` |
| `layout_rotate_prev` | Moves every pane one place back; the first becomes the last | tmux `rotate-window -U` |
| `layout_swap_next` | Swaps the pane with the next one, wrapping around | tmux `swap-pane -D`, XMonad `swapDown` |
| `layout_swap_prev` | Swaps the pane with the previous one, wrapping around | tmux `swap-pane -U`, XMonad `swapUp` |
| `layout_promote` | Swaps the pane with the main pane. On the main pane, swaps it with the second and focuses that | dwm `zoom`, XMonad `swapMaster` |
| `layout_focus_main` | Focuses the main pane | XMonad `focusMaster` |

### Sizes

| Action | What it does | Elsewhere |
| --- | --- | --- |
| `layout_main_grow` | Gives the outermost split's first side `main_step` more of the tab | XMonad `Expand`, dwm `setmfact` |
| `layout_main_shrink` | Gives it `main_step` less | XMonad `Shrink` |
| `layout_balance` | Gives every pane the same area, keeping the splits | bspwm `node -B` |

When the tab has a layout that `main_ratio` shapes, such as `main_vertical`,
`layout_main_grow` and `layout_main_shrink` change `main_ratio` too, so the
cycle keeps the new size. The change lasts until Rex reloads the config.

### Zen

| Action | What it does |
| --- | --- |
| `layout_zen` | Floats the pane over the tab, keeping its place; run it again to put it back |

## Options

These are the defaults:

```lua
require("rex-layouts").setup({
  cycle = { "main_vertical", "dwindle", "even_horizontal" },
  main_ratio = 0.6, -- the main pane's share in the main_* layouts
  main_step = 0.05, -- how much layout_main_grow and layout_main_shrink change it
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

Each layout gets a `layout_<name>` action. A layout can't use a name that a
helper action has, such as `balance` or `promote`.

Rex has no tabbed or stacked containers, so there's no monocle or deck
layout; Rex's own zoom (`rex zoom`) fills the tab with one pane. Layouts that
put the main pane in the middle or on the right, like XMonad's ThreeColMid or
tmux's `main-vertical-mirrored`, aren't built in: they would take the main
pane out of reading order, so cycling to another layout would shuffle panes.

## Development

The checks run in Docker, so the only tools you need are `just` and Docker:

```sh
just check   # format, lint, type-check, 100% coverage, Lua 5.1 and LuaJIT
just e2e     # against your running Rex server, in a scratch session
```

## License

[MIT](LICENSE). The zen idea comes from
[LockeAG/rex-config](https://github.com/LockeAG/rex-config).
