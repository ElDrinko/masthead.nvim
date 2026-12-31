-- What other code may use, next to masthead.buffers.
local bars = require("masthead.bars")

return {
  setup = bars.setup,
  toggle = bars.toggle, -- show or hide the header
  height = bars.height, -- rows it takes now
  without = bars.without, -- run a function while it is away
}
