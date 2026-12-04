-- Zen floats a pane over its tab and leaves a placeholder pane in its place.
--
-- Splitting the pane and then floating it leaves the placeholder in exactly
-- the pane's spot. On the way back, the pane splits the placeholder's spot
-- and the placeholder closes, so the pane gets its whole spot again. Nothing
-- is kept in Lua, so zen survives "rex config reload".

local base = (...):gsub("%.zen$", "")
local tree = require(base .. ".tree")
local call = require(base .. ".call")

local M = {}

---A placeholder's label is this prefix and the zen pane's short ID.
M.PREFIX = "zen · "

---@param hex string a color like "#bd93f9"
---@return string an SGR foreground parameter, or the default color for bad input
function M.sgr(hex)
  local r, g, b = hex:match("^#?(%x%x)(%x%x)(%x%x)$")
  if not r then
    return "39"
  end
  return ("38;2;%d;%d;%d"):format(tonumber(r, 16), tonumber(g, 16), tonumber(b, 16))
end

-- The placeholder's program draws a centered note and redraws it when the
-- pane is resized. sh runs a trap only once the command it waits on returns,
-- so it waits with "sleep & wait", which returns at once on a signal.
--
-- A watcher runs "rex wait" on the zen pane. It returns when the zen pane's
-- program exits or the pane closes, and then the placeholder exits, so Rex
-- closes it. Without rex on PATH, the placeholder stays until zen toggles.
M.SCRIPT = [[
title=$1 hint=$2 owner=$3 c_title=$4 c_text=$5 c_hint=$6
line() {
  col=$(( (cols - ${#2}) / 2 + 1 )); [ "$col" -lt 1 ] && col=1
  printf '\033[%d;%dH\033[%sm%s\033[0m' "$1" "$col" "$3" "$2"
}
draw() {
  size=$(stty size 2>/dev/null) || size="24 80"
  rows=${size% *}; cols=${size#* }; mid=$(( rows / 2 ))
  printf '\033[?25l\033[2J'
  line $(( mid - 1 )) "zen" "1;$c_title"
  line "$mid" "$title is floating" "$c_text"
  line $(( mid + 2 )) "$hint" "$c_hint"
}
trap draw WINCH
trap 'exit 0' HUP TERM
draw
if command -v rex >/dev/null 2>&1; then
  (rex wait "$owner" >/dev/null 2>&1; kill -TERM $$) &
fi
while :; do sleep 3600 & wait $!; kill $! 2>/dev/null; done
]]

---@param layer table a tiled layer from session.view
---@param block_id string the zen pane
---@return string? placeholder
function M.placeholder_for(layer, block_id)
  for _, b in ipairs(layer.blocks or {}) do
    if b.label == M.PREFIX .. tree.short_id(block_id) then
      return b.block_id
    end
  end
end

---@param layers table a window's layers from session.view
---@param label string a placeholder's label
---@return string? block_id the floating pane the placeholder stands for
function M.owner_of(layers, label)
  local short = label:sub(#M.PREFIX + 1)
  for i = 2, #layers do
    for _, b in ipairs(layers[i].blocks or {}) do
      if tree.short_id(b.block_id) == short then
        return b.block_id
      end
    end
  end
end

---@param ctx table the action's context
---@param opts rex_layouts.ZenOptions
local function float(ctx, opts)
  local t = rex.block.call("com.superlogical.terminal", "title", { block_id = ctx.block_id })
  local title = t and t.title ~= nil and t.title ~= "" and t.title or "a pane"
  call("session.new_split", {
    anchor_id = ctx.block_id,
    direction = "horizontal",
    side = "after",
    layout = rex.layout.block({
      flavor = "com.superlogical.terminal.shell",
      label = M.PREFIX .. tree.short_id(ctx.block_id),
      options = {
        shell = "none",
        login = false,
        command = {
          "/bin/sh",
          "-c",
          M.SCRIPT,
          "zen",
          title,
          opts.hint,
          ctx.block_id,
          M.sgr(opts.colors.title),
          M.sgr(opts.colors.text),
          M.sgr(opts.colors.hint),
        },
      },
    }),
  })
  call("session.float_block", { block_id = ctx.block_id, bounds = opts.bounds })
  call("session.focus_block", { block_id = ctx.block_id })
  return { zen = true, block_id = ctx.block_id }
end

---@param ctx table
---@param block_id string the floating pane
---@param tiled table the tab's tiled layer
local function restore(ctx, block_id, tiled)
  local placeholder = M.placeholder_for(tiled, block_id)
  local anchor = placeholder
  if anchor == nil then
    -- Someone closed the placeholder: put the pane back at the end.
    local ids = tree.panes(tree.from_view(tiled.layout))
    if #ids == 0 then
      error("rex-layouts: the tab has no tiled pane to put the zen pane next to", 0)
    end
    anchor = ids[#ids]
  end
  call("session.move_block", {
    block_id = block_id,
    anchor_block_id = anchor,
    direction = "horizontal",
    side = "after",
  })
  if placeholder then
    call("block.close", { session_id = ctx.session_id, block_id = placeholder })
  end
  call("session.focus_block", { block_id = block_id })
  return { zen = false, block_id = block_id }
end

---Floats the pane, or puts it back if it floats already. On a placeholder,
---puts back the pane it stands for.
---@param ctx table the action's context
---@param opts rex_layouts.ZenOptions
function M.toggle(ctx, opts)
  local layers, layer = tree.find_layer(call("session.view", {}), ctx.block_id)
  if layers == nil or layer == nil or ctx.block_id == nil then
    return nil
  end
  if layer.kind ~= "tiled" then
    return restore(ctx, ctx.block_id, layers[1])
  end
  for _, b in ipairs(layer.blocks or {}) do
    local label = b.label or ""
    if b.block_id == ctx.block_id and label:sub(1, #M.PREFIX) == M.PREFIX then
      local owner = M.owner_of(layers, label)
      return owner and restore(ctx, owner, layer)
    end
  end
  return float(ctx, opts)
end

return M
