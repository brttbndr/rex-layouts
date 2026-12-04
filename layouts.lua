-- The built-in layouts. Each build gets the tab's panes in order and returns
-- a tree that lists them in the same order, so switching layouts never
-- swaps panes.

local tree = require((...):gsub("%.layouts$", "") .. ".tree")

---@class rex_layouts.Layout
---@field title string shown in the command palette as "Layout: <title>"
---@field build fun(ids: string[], opts: rex_layouts.Options): rex_layouts.Tree called with 2 or more panes

---@type table<string, rex_layouts.Layout>
return {
  main_vertical = {
    title = "Main Vertical",
    build = function(ids, opts)
      return tree.split("horizontal", opts.main_ratio, ids[1], tree.even(ids, "vertical", 2))
    end,
  },

  main_horizontal = {
    title = "Main Horizontal",
    build = function(ids, opts)
      return tree.split("vertical", opts.main_ratio, ids[1], tree.even(ids, "horizontal", 2))
    end,
  },

  -- Each pane takes half of the space left, alternating sideways and
  -- downward toward the bottom right: 1/2, 1/4, 1/8 ... XMonad's Spiral
  -- turns back toward the top left instead, which would reorder the panes.
  dwindle = {
    title = "Dwindle",
    build = function(ids)
      local function step(i, direction)
        if i == #ids then
          return ids[i]
        end
        local turn = direction == "horizontal" and "vertical" or "horizontal"
        return tree.split(direction, 0.5, ids[i], step(i + 1, turn))
      end
      return step(1, "horizontal")
    end,
  },

  even_horizontal = {
    title = "Even Horizontal",
    build = function(ids)
      return tree.even(ids, "horizontal")
    end,
  },

  even_vertical = {
    title = "Even Vertical",
    build = function(ids)
      return tree.even(ids, "vertical")
    end,
  },
}
