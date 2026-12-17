-- Progression simulation shared by levels.spec and tools/levels-*: a player
-- who clears Level 1, then Level 2, and so on (each opens when the one before
-- is cleared), retrying after falls, then grinds the best-paying course for
-- Rank. Deterministic: expected values, no randomness.
-- Returns clearMinutes[course] and hoursTo[rank].

local Economy = require("../src/shared/Economy")
local Levels = require("../src/shared/Levels")

local LAUNCH_SECONDS = 3 -- hub → course flight, and the beacon's flight back

local function runSeconds(Config: any, zone: any, rank: number): number
	local speed = Levels.walkSpeed(Config, rank)
	local path = zone.platforms * (zone.gap + zone.platformSize)
	-- Jumps, lining up and waiting on moving/fading platforms: 1.6x walking time.
	return path / speed * 1.6 + 2 * LAUNCH_SECONDS
end

-- Chance a run ends in a fall (back home, relaunch). Rank adds speed and
-- jump, so falls get rarer as it grows.
local function fallChance(zone: any, rank: number): number
	local base = 0.15 + 0.25 * zone.moving + 0.3 * zone.fading + (if zone.meteors then 0.1 else 0)
	return math.max(0.05, base - (rank - 1) * 0.01)
end

-- Expected seconds and XP of one attempt (a fall happens halfway on average).
local function attempt(Config: any, zone: any, rank: number): (number, number, number)
	local t = runSeconds(Config, zone, rank)
	local fall = fallChance(zone, rank)
	local time = (1 - fall) * t + fall * (t / 2 + LAUNCH_SECONDS)
	local cometXp = (time / zone.cometSeconds) * 0.5 * zone.xp
	return time, cometXp, fall
end

local function grindRate(Config: any, rank: number): number
	local home = Config.ZONES[1]
	local best = (1 / Config.COMET.intervalSeconds) * 0.8 * home.xp * (1 + 2 * Config.COMET.golden.chance)
	for _, zone in Levels.courses(Config) do
		local time, cometXp, fall = attempt(Config, zone, rank)
		local t = runSeconds(Config, zone, rank)
		local beacon = (1 - fall) * zone.beaconXp * math.min(1, t / Config.LEVELS.beaconCooldown)
		best = math.max(best, (cometXp + beacon) / time)
	end
	return best
end

return function(Config: any): ({ number }, { number })
	local profile = Economy.newProfile(Config, 0)
	local hoursTo = { 0 }
	local seconds = 0
	local function gain(xp: number)
		local up = Levels.addXp(Config, profile, xp)
		if up then
			for r = up.from + 1, up.to do
				hoursTo[r] = hoursTo[r] or seconds / 3600
			end
		end
	end
	-- Clear the courses in order.
	local clearMinutes = {}
	for _, zone in Levels.courses(Config) do
		assert(Levels.isOpen(Config, profile, zone.id), zone.id .. " not open in order")
		local time, cometXp, fall = attempt(Config, zone, profile.level)
		local tries = 1 / (1 - fall)
		seconds += time * tries
		gain(cometXp * tries)
		local _, beaconXp = Levels.beaconReward(Config, profile, zone.id, 5)
		profile.zones[zone.id] = true
		gain(beaconXp)
		clearMinutes[zone.course] = seconds / 60
	end
	-- Then grind for Rank.
	while profile.level < Config.LEVELS.maxLevel do
		local rate = grindRate(Config, profile.level)
		local need = (Levels.xpToNext(Config, profile.level) or 0) - profile.xp
		seconds += need / rate
		gain(need)
	end
	return clearMinutes, hoursTo
end
