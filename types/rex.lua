---@meta
-- Types for the parts of Rex's Lua API that rex-layouts uses, for
-- lua-language-server. See https://www.superlogical.com/rex/docs/reference/lua

---@class rex.Context
---@field session_id string
---@field block_id? string
---@field client_id? string
---@field origin? "key"|"palette"|"cli"|"api"|"script"

---@class rex.Action
---@field name string
---@field title string
---@field category? string
---@field description? string
---@field run fun(ctx: rex.Context, args: table): any

---@class rex.Session
---@field view fun(args: table): table?, string?
---@field move_block fun(args: table): table?, string?
---@field new_split fun(args: table): table?, string?
---@field float_block fun(args: table): table?, string?
---@field focus_block fun(args: table): table?, string?
---@field swap_blocks fun(args: table): table?, string?
---@field resize_pane fun(args: table): table?, string?
---@field [string] fun(args: table): table?, string?

---@class rex.Block
---@field call fun(creator: string, method: string, args?: table): table?, string?

---@class rex.LayoutBuilder
---@field block fun(spec: table): table

---@class rex.Api
---@field session rex.Session
---@field block rex.Block
---@field layout rex.LayoutBuilder
---@field action fun(spec: rex.Action)
---@field call fun(method: string, args?: table): any, string?
---@field args table
---@field session_id string
rex = {}
