-- Progression simulation shared by levels.spec and tools/sweep: a player who
-- always grinds the best zone their level has opened. Returns the hours it
-- takes to reach each level. Deterministic (no randomness): expected values.

local Levels = require("../src/shared/Levels")

local LAUNCH_SECONDS = 3 -- hub → zone flight, and the beacon's flight back

local function runSeconds(Config: any, zone: any, level: number): number
	local speed = Levels.walkSpeed(Config, level)
	local path = zone.platforms * (zone.gap + zone.platformSize)
	-- Jumps, lining up and waiting on moving/fading platforms: 1.6x walking time.
	return path / speed * 1.6 + 2 * LAUNCH_SECONDS
end

-- Chance a run ends in a fall (back home, relaunch). Hard at the gate level,
-- easier as extra levels add speed and jump.
local function fallChance(zone: any, level: number): number
	local margin = level - zone.level
	local base = 0.15 + 0.25 * zone.moving + 0.3 * zone.fading + (if zone.meteors then 0.1 else 0)
	return math.max(0.05, base - margin * 0.02)
end

local function xpPerSecond(Config: any, level: number): number
	local home = Config.ZONES[1]
	local homeRate = (1 / Config.COMET.intervalSeconds) * 0.8 * home.xp * (1 + 2 * Config.COMET.golden.chance)
	local best = homeRate
	for _, zone in Config.ZONES do
		if zone.beaconXp and level >= zone.level then
			local t = runSeconds(Config, zone, level)
			local fall = fallChance(zone, level)
			-- A fall happens halfway on average and loses the beacon.
			local expectedTime = (1 - fall) * t + fall * (t / 2 + LAUNCH_SECONDS)
			local comets = (expectedTime / zone.cometSeconds) * 0.5 * zone.xp
			local beacon = (1 - fall) * zone.beaconXp * math.min(1, t / Config.LEVELS.beaconCooldown)
			best = math.max(best, (comets + beacon) / expectedTime)
		end
	end
	return best
end

-- hoursTo[level] for every level up to max.
return function(Config: any): { number }
	local hoursTo = { 0 }
	local seconds = 0
	for level = 1, Config.LEVELS.maxLevel - 1 do
		seconds += Levels.xpToNext(Config, level) / xpPerSecond(Config, level)
		hoursTo[level + 1] = seconds / 3600
	end
	return hoursTo
end
