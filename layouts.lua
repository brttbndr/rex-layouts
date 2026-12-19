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

  -- Rows of panes, as close to square as the count allows; tmux calls this
  -- tiled. Rows that can't be the same length differ by one pane, and the
  -- longer ones come first: 3 panes are 2 over 1, and 7 are 3, 2, 2.
  grid = {
    title = "Grid",
    build = function(ids)
      local n = #ids
      local cols = math.ceil(math.sqrt(n))
      local rows = math.ceil(n / cols)
      local short, extra = math.floor(n / rows), n % rows
      local out, i = {}, 1
      for r = 1, rows do
        local len = short + (r <= extra and 1 or 0)
        out[r] = tree.even(ids, "horizontal", i, i + len - 1)
        i = i + len
      end
      return tree.even(out, "vertical")
    end,
  },

  -- The first pane on the left half, and the rest in two stacks on the right
  -- half, the first stack taking the extra pane; XMonad calls this ThreeCol.
  -- XMonad's ThreeColMid puts the main pane in the middle instead, which
  -- would take it out of reading order.
  three_column = {
    title = "Three Column",
    build = function(ids)
      local n = #ids
      if n == 2 then
        return tree.split("horizontal", 0.5, ids[1], ids[2])
      end
      local last = 1 + math.ceil((n - 1) / 2)
      local stacks = tree.split(
        "horizontal",
        0.5,
        tree.even(ids, "vertical", 2, last),
        tree.even(ids, "vertical", last + 1, n)
      )
      return tree.split("horizontal", 0.5, ids[1], stacks)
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
