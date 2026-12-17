-- lune run tests/run
-- Runs every spec against the exact modules the game ships with.

local process = require("@lune/process")
local t = require("./harness")

local specs = {
	"./economy.spec",
	"./capsules.spec",
	"./receipts.spec",
	"./sessionlock.spec",
	"./balance.spec",
	"./config.spec",
	"./songs.spec",
	"./levels.spec",
}

for _, path in specs do
	print(path)
	require(path)(t)
end

print(("\n%d passed, %d failed"):format(t.passed, t.failed))
if t.failed > 0 then
	process.exit(1)
end
