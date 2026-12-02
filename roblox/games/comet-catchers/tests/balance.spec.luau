local Config = require("../src/shared/Config")
local Economy = require("../src/shared/Economy")
local simulate = require("./sim")

-- Pacing targets, checked by playing the real economy (tests/sim.luau).
-- These bounds are the design targets, so a config change that breaks the
-- pacing fails here instead of in front of players:
--   * first Supernova for a free player: 8–40 minutes (genre norm is a first
--     rebirth inside the first session)
--   * 2x Stardust makes it meaningfully faster (≥ 25%) but not trivial
--   * second Supernova takes longer than the first (the curve keeps going)
--     but stays reachable inside three hours of play

local function median(list)
	table.sort(list)
	return list[(#list + 1) // 2]
end

return function(t)
	local free = Economy.noPerks()
	local doubled = Economy.noPerks()
	doubled.incomeMult = 2

	local firstFree, firstDoubled, secondFree = {}, {}, {}
	for seed = 1, 7 do
		local times = simulate(Config, free, 4 * 3600, 2, seed)
		table.insert(firstFree, times[1] or math.huge)
		table.insert(secondFree, if times[2] and times[1] then times[2] - times[1] else math.huge)
		table.insert(firstDoubled, simulate(Config, doubled, 4 * 3600, 1, seed)[1] or math.huge)
	end
	local f, d, s = median(firstFree), median(firstDoubled), median(secondFree)
	print(("       balance: first Supernova free %.1f min, with 2x %.1f min; second Supernova free +%.1f min"):format(f / 60, d / 60, s / 60))

	t.test("a free player reaches the first Supernova in 8–40 minutes", function()
		t.ok(f >= 8 * 60 and f <= 40 * 60, ("got %.1f min"):format(f / 60))
	end)

	t.test("2x Stardust is worth buying: at least 25% faster, but not instant", function()
		t.ok(d <= f * 0.75, ("2x %.1f vs free %.1f min"):format(d / 60, f / 60))
		t.ok(d >= 4 * 60, ("2x took only %.1f min"):format(d / 60))
	end)

	t.test("the second Supernova takes longer than the first, but stays reachable (< 3 h)", function()
		t.ok(s > f, ("second %.1f vs first %.1f min"):format(s / 60, f / 60))
		t.ok(s < 3 * 3600, ("second took %.1f min"):format(s / 60))
	end)
end
