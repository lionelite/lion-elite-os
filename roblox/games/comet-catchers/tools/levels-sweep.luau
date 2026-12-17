-- lune run tools/levels-sweep: tries XP curves against the progression sim.
local Config = require("../src/shared/Config")
local sim = require("../tests/levelsim")
for _, growth in { 1.8, 2.0, 2.2, 2.4 } do
	for _, base in { 20, 30, 40 } do
		Config.LEVELS.xpGrowth = growth
		Config.LEVELS.xpBase = base
		local clear, h = sim(Config)
		print(("growth %.1f base %d: all levels %.0fm  R10 %.1fh  R30 %.1fh  R50 %.1fh"):format(growth, base, clear[#clear], h[10], h[30], h[50]))
	end
end
