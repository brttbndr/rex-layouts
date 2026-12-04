-- session.view from Rex 1.0.0, recorded with `rex do -e 'return rex.session.view{}'`.
-- IDs are replaced with fake ones; host_id, owner, and creator_name are removed.
return {
  active_window_id = "window:00000000-0000-0000-0000-000000000001",
  label = "fx",
  revision = 14,
  session_id = "session:00000000-0000-0000-0000-000000000001",
  windows = {
    {
      focused_block_id = "block:00000000-0000-0000-0000-000000000001",
      label = "Window 1",
      layers = {
        {
          blocks = {
            {
              block_id = "block:00000000-0000-0000-0000-000000000002",
              flavor = "com.superlogical.terminal.shell",
              label = "shell",
            },
            {
              block_id = "block:00000000-0000-0000-0000-000000000003",
              flavor = "com.superlogical.terminal.shell",
              label = "zen · 000001",
            },
            {
              block_id = "block:00000000-0000-0000-0000-000000000004",
              flavor = "com.superlogical.terminal.shell",
              label = "shell",
            },
            {
              block_id = "block:00000000-0000-0000-0000-000000000005",
              flavor = "com.superlogical.terminal.shell",
              label = "shell",
            },
          },
          bounds = { 0, 0, 1, 1 },
          kind = "tiled",
          layer_id = "layer:00000000-0000-0000-0000-000000000001",
          layout = {
            rect = { 0, 0, 1, 1 },
            split = {
              after = {
                rect = { 0.6, 0, 0.4, 1 },
                split = {
                  after = {
                    rect = { 0.6, 0.3333333333333333, 0.4, 0.6666666666666667 },
                    split = {
                      after = {
                        block_id = "block:00000000-0000-0000-0000-000000000005",
                        rect = { 0.6, 0.6666666666666667, 0.4, 0.33333333333333337 },
                      },
                      before = {
                        block_id = "block:00000000-0000-0000-0000-000000000004",
                        rect = { 0.6, 0.3333333333333333, 0.4, 0.33333333333333337 },
                      },
                      direction = "vertical",
                      ratio = 0.5,
                      split_id = "split:00000000-0000-0000-0000-000000000001",
                    },
                  },
                  before = {
                    block_id = "block:00000000-0000-0000-0000-000000000003",
                    rect = { 0.6, 0, 0.4, 0.3333333333333333 },
                  },
                  direction = "vertical",
                  ratio = 0.3333333333333333,
                  split_id = "split:00000000-0000-0000-0000-000000000002",
                },
              },
              before = {
                block_id = "block:00000000-0000-0000-0000-000000000002",
                rect = { 0, 0, 0.6, 1 },
              },
              direction = "horizontal",
              ratio = 0.6,
              split_id = "split:00000000-0000-0000-0000-000000000003",
            },
          },
        },
        {
          blocks = {
            {
              block_id = "block:00000000-0000-0000-0000-000000000001",
              flavor = "com.superlogical.terminal.shell",
              label = "shell",
            },
          },
          bounds = { 0.05, 0.03, 0.9, 0.94 },
          kind = "floating",
          layer_id = "layer:00000000-0000-0000-0000-000000000002",
          layout = {
            block_id = "block:00000000-0000-0000-0000-000000000001",
            rect = { 0.05, 0.03, 0.9, 0.94 },
          },
        },
      },
      window_id = "window:00000000-0000-0000-0000-000000000001",
    },
  },
}
