-- lune run tools/sweep
-- Tries economy settings against the greedy-player simulation and prints the
-- pacing each produces, so balance changes are chosen from numbers.

local Config = require("../src/shared/Config")
local Economy = require("../src/shared/Economy")
local simulate = require("../tests/sim")

local function deepCopy(v)
	if type(v) ~= "table" then
		return v
	end
	local out = {}
	for k, x in v do
		out[k] = deepCopy(x)
	end
	return out
end

local function median(list)
	table.sort(list)
	return list[(#list + 1) // 2]
end

local SEEDS = 5
local doubled = Economy.noPerks()
doubled.incomeMult = 2

print("novaBase  novaGrowth  obsGrowth  | first free  first 2x  2nd gap (min)")
for _, novaBase in { 300000, 600000, 1000000 } do
	for _, novaGrowth in { 10, 20, 40 } do
		for _, obsGrowth in { 1.55 } do
			local cfg = deepCopy(Config)
			cfg.SUPERNOVA.baseCost = novaBase
			cfg.SUPERNOVA.costGrowth = novaGrowth
			cfg.OBSERVATORY.costGrowth = obsGrowth
			local f, d, s = {}, {}, {}
			for seed = 1, SEEDS do
				local times = simulate(cfg, Economy.noPerks(), 3 * 3600, 2, seed)
				table.insert(f, times[1] or math.huge)
				table.insert(s, if times[1] and times[2] then times[2] - times[1] else math.huge)
				table.insert(d, simulate(cfg, doubled, 3 * 3600, 1, seed)[1] or math.huge)
			end
			print(("%8d  %10.1f  %9.2f  | %10.1f  %8.1f  %7.1f"):format(novaBase, novaGrowth, obsGrowth, median(f) / 60, median(d) / 60, median(s) / 60))
		end
	end
end
