# rex-layouts

Tiling layouts and a zen pane for [Rex](https://www.superlogical.com/rex), the
terminal and multiplexer from Superlogical.

Rex keeps each tab's panes in a tree of splits and has no layout presets.
rex-layouts adds them. One key rearranges the tab's panes into the next
layout, the way `next-layout` does in tmux or `mod-space` does in XMonad.
Every pane keeps running, and the panes stay in the same order.

## Install

Rex loads Lua modules from `~/.config/rex`, so clone the repo there:

```sh
git clone https://github.com/brttbndr/rex-layouts ~/.config/rex/rex-layouts
```

Then load it in `~/.config/rex/init.lua` and bind keys to its actions:

```lua
require("rex-layouts").setup {}

rex.bind("alt+space", "layout_cycle")
rex.bind("alt+f", "layout_zen")
```

Run `rex config check`, then `rex config reload`. To update, run `git pull`
in the clone and reload again.

## Layouts

| Action | Layout |
| --- | --- |
| `layout_main_vertical` | The first pane on the left, the rest stacked on the right |
| `layout_main_horizontal` | The first pane on top, the rest side by side below |
| `layout_dwindle` | Each pane takes half of the space left: 1/2, 1/4, 1/8 … |
| `layout_even_horizontal` | Side by side, equal widths |
| `layout_even_vertical` | Stacked, equal heights |
| `layout_cycle` | The next layout in `cycle` |

Each action is also in the command palette, as "Layout: …".

`layout_cycle` works out which layout the tab is in from the shape of its
splits, so it works after you rearrange panes by hand or reload the config.
It skips any layout that would look the same as the current one. With two
panes, for example, main-vertical and dwindle differ only in width.

Dwindle is the order-keeping relative of XMonad's Spiral. Spiral turns back
toward the top left, which would reorder the panes each time you switch
layouts. Dwindle always continues toward the bottom right.

## Zen

`layout_zen` floats the focused pane over the tab. A placeholder pane holds
its place in the layout and says which pane is floating. Run `layout_zen`
again, in either pane, to put the pane back where it was.

## Options

Every option is optional. These are the defaults:

```lua
require("rex-layouts").setup {
  -- Layouts that layout_cycle steps through, in order.
  cycle = { "main_vertical", "dwindle", "even_horizontal" },
  -- Share of the tab the main pane gets in the main_* layouts.
  main_ratio = 0.6,
  zen = {
    -- Where the zen pane floats, as { x, y, w, h } fractions of the tab.
    bounds = { 0.05, 0.03, 0.9, 0.94 },
    -- The placeholder's last line. Name your key here.
    hint = "run Zen Pane again to put it back",
    -- Placeholder text colors. The defaults are from Dracula.
    colors = { title = "#bd93f9", text = "#f8f8f2", hint = "#6272a4" },
  },
}
```

## Writing a layout

A layout is a table with a `title` and a `build` function. `build` gets the
tab's pane IDs in the order Rex lists them, left to right and top to bottom,
and returns the tree to arrange them in. A tree is a pane ID, or a split made
with `split(direction, ratio, before, after)`:

- `direction` is `"horizontal"` (before on the left) or `"vertical"` (before
  on top).
- `ratio` is the share of the space that `before` gets.
- `even(ids, direction, i, j)` lays out `ids[i..j]` in equal sizes.

The tree must list the panes in the order `build` got them. That keeps
panes from swapping places when you change layouts. `build` is only called
with two or more panes.

This layout puts the first two panes side by side on top, with the rest in a
row along the bottom:

```lua
local layouts = require("rex-layouts")

layouts.setup {
  layouts = {
    two_up = {
      title = "Two Up",
      build = function(ids)
        if #ids == 2 then return layouts.even(ids, "horizontal") end
        return layouts.split("vertical", 0.7,
          layouts.split("horizontal", 0.5, ids[1], ids[2]),
          layouts.even(ids, "horizontal", 3))
      end,
    },
  },
  cycle = { "main_vertical", "two_up" },
}
```

`layouts.register(name, layout)` adds one after `setup` as well. Each layout
gets a `layout_<name>` action.

## How it works

`session.view` gives the tab's tree of splits. For the target tree, the
module works down from the top. At each split it moves the first pane of the
after side next to the first pane of the before side, with
`session.move_block`. Moving a pane closes the split it left, so the new tree
grows in the first pane's old place and replaces the old tree once every pane
has moved. No pane is detached or restarted.

Zen splits the pane, so a placeholder takes half its space, then floats the
pane with `session.float_block`. The placeholder fills the pane's old spot
exactly. To come back, the pane splits the placeholder's spot and the
placeholder closes. Nothing is stored in Lua, so zen also survives a config
reload.

## Tests

The tests use a fake `rex` that changes a split tree the way Rex does, and
check every layout from many random starting trees:

```sh
lua test/run.lua
luacheck .
```

## Credits

The zen pane's idea comes from the zen action in
[LockeAG/rex-config](https://github.com/LockeAG/rex-config). The code here is
a separate implementation.

## License

[MIT](LICENSE)
