# Agent Guide

rex-layouts is a Lua module for Rex. Rex loads it from
`~/.config/rex/rex-layouts/` with `require("rex-layouts")` and runs it in
Lua 5.1.

## Files

- `init.lua`: options, `setup`, `register`, the actions, and the cycle.
- `tree.lua`: pure functions on split trees and `session.view` results. No
  Rex calls.
- `layouts.lua`: the built-in layouts.
- `zen.lua`: the zen pane.
- `call.lua`: calls a Rex method and raises its error.
- `types/rex.lua`: types for the Rex API, for lua-language-server.
- `spec/`: busted specs. `spec/helpers/fake_rex.lua` keeps a tab's split
  tree and changes it the way Rex does. `spec/fixtures/` holds views
  recorded from Rex. `spec/e2e/` runs against a real Rex server.

## Rules

- Files load each other through the module's own name (`...`), so the
  module works under any directory name. Keep it that way.
- A layout's tree must list panes in the order `build` got them.
- Rex API calls return `nil, err` and don't raise. Make them through
  `call.lua`.
- Every line of the module must run in the specs. `just coverage` fails
  below 100%.

## Commands

The checks run in Docker. Run `just check` before every commit. It runs
`fmt-check`, `lint`, `typecheck`, `coverage`, and `test-luajit`. Use
`just fmt` to format and `just e2e` to test against a running Rex server.
