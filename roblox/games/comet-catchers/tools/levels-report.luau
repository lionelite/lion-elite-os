-- lune run tools/levels-report: prints the time to each zone and level.
local Config = require("../src/shared/Config")
local Levels = require("../src/shared/Levels")
local hoursTo = require("../tests/levelsim")(Config)
for _, z in Config.ZONES do
	print(("%-14s level %2d  reached after %6.1f min  (walk speed %.1f)"):format(z.name, z.level, hoursTo[z.level] * 60, Levels.walkSpeed(Config, z.level)))
end
for _, l in { 10, 20, 30, 40, 50 } do
	print(("level %d after %.1f h"):format(l, hoursTo[l]))
end
