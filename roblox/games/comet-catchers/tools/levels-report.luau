-- lune run tools/levels-report: time to clear each level (course) and reach each rank.
local Config = require("../src/shared/Config")
local Levels = require("../src/shared/Levels")
local clear, hoursTo = require("../tests/levelsim")(Config)
for _, z in Levels.courses(Config) do
	print(("Level %d %-16s cleared after %6.1f min"):format(z.course, z.name, clear[z.course]))
end
for _, r in { 5, 10, 20, 30, 40, 50 } do
	print(("rank %d after %.1f h  (walk speed %.1f)"):format(r, hoursTo[r], Levels.walkSpeed(Config, r)))
end
