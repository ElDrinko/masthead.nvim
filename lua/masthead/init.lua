-- What other code may use, next to masthead.buffers.
local bars = require("masthead.bars")

return {
  -- opts.palette: false keeps Neovim's own completion of commands
  setup = function(opts)
    bars.setup(opts)
    if (opts or {}).palette ~= false then require("masthead.palette").setup() end
  end,
  toggle = bars.toggle, -- show or hide the header
  height = bars.height, -- rows it takes now
  without = bars.without, -- run a function while it is away
}
