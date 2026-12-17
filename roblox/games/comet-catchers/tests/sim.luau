-- Greedy-player economy simulation, shared by balance.spec and tools/sweep.
-- Plays second by second with the real Economy/Capsules code and the given
-- config: earn income, catch most comets, and every few seconds buy whichever
-- affordable option adds the most income per Stardust (an observatory level or
-- a capsule's expected improvement to the lineup). Supernova when affordable.

local Economy = require("../src/shared/Economy")
local Capsules = require("../src/shared/Capsules")

local function expectedGain(Config: any, profile, perks, capsuleId, now)
	local before = Economy.incomePerSecond(Config, profile, perks, now)
	local gain = 0
	for _, o in Capsules.odds(Config, capsuleId, perks.luck) do
		table.insert(profile.starlings, o.species)
		gain += o.chance * (Economy.incomePerSecond(Config, profile, perks, now) - before)
		table.remove(profile.starlings)
	end
	return gain
end

local function simulate(Config: any, perks, maxSeconds: number, targetRebirths: number, seed: number)
	math.randomseed(seed)
	local now = 1_800_000_000
	local profile = Economy.newProfile(Config, now)
	local catchRate = 0.8
	local times = {}
	local combo = 0
	for second = 1, maxSeconds do
		now += 1
		local income = Economy.incomePerSecond(Config, profile, perks, now)
		Economy.add(profile, income)
		if second % Config.COMET.intervalSeconds ~= 0 then
			-- no comet this second
		elseif math.random() >= catchRate then
			combo = 0 -- a missed comet breaks the combo
		else
			combo += 1
			local golden = math.random() < Config.COMET.golden.chance
			Economy.add(profile, Economy.cometReward(Config, income, golden, combo))
			if math.random() < Config.COMET.starlingChance then
				Economy.addStarling(Config, profile, Capsules.roll(Config, "dusk", 1, math.random()))
			end
		end

		if profile.stardust >= Economy.supernovaCost(Config, profile.rebirths) then
			Economy.supernova(Config, profile)
			table.insert(times, second)
			if #times >= targetRebirths then
				return times, profile
			end
		end

		-- Greedy shopping every few seconds: best income gain per Stardust among
		-- affordable options. Capsules are skipped once the collection is full,
		-- exactly as the server refuses them.
		while second % 3 == 0 do
			local best, bestRatio = nil, 0
			local up = Economy.upgradeCost(Config, profile.observatory)
			if up and up <= profile.stardust then
				local base = Economy.incomePerSecond(Config, profile, perks, now) / Economy.observatoryMult(Config, profile.observatory)
				local ratio = base * Config.OBSERVATORY.multPerLevel / up
				if ratio > bestRatio then
					best, bestRatio = "upgrade", ratio
				end
			end
			for capsuleId, c in Config.CAPSULES do
				if c.currency == "Stardust" and c.cost <= profile.stardust and #profile.starlings < Config.INVENTORY_CAP then
					local ratio = expectedGain(Config, profile, perks, capsuleId, now) / c.cost
					if ratio > bestRatio then
						best, bestRatio = capsuleId, ratio
					end
				end
			end
			if not best then
				break
			end
			if best == "upgrade" then
				Economy.buyUpgrade(Config, profile)
			else
				Economy.spend(profile, Config.CAPSULES[best].cost)
				Economy.addStarling(Config, profile, Capsules.roll(Config, best, perks.luck, math.random()))
			end
		end
	end
	return times, profile
end

return simulate
