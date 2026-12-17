-- lune run tools/levels-sweep: tries XP curves against the progression sim.
local Config = require("../src/shared/Config")
local sim = require("../tests/levelsim")
for _, growth in { 1.8, 2.0, 2.2, 2.4 } do
	for _, base in { 20, 30, 40 } do
		Config.LEVELS.xpGrowth = growth
		Config.LEVELS.xpBase = base
		local h = sim(Config)
		print(("growth %.1f base %d: L5 %.0fm  L12 %.0fm  L22 %.1fh  L35 %.1fh  L50 %.1fh"):format(growth, base, h[5] * 60, h[12] * 60, h[22], h[35], h[50]))
	end
end
