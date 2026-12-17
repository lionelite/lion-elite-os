--!strict
-- Levels and galaxy zones. Pure rules: no Roblox APIs, Config passed in, so
-- Lune tests run this file directly.
--
-- Profile fields used: level (the player's Rank, 1..maxLevel), xp (progress
-- inside the current rank), zones { [id]: true } (courses cleared at least
-- once; clearing one opens the next).

local Levels = {}

export type LevelUp = { from: number, to: number }

function Levels.xpToNext(config: any, level: number): number?
	local L = config.LEVELS
	if level >= L.maxLevel then
		return nil
	end
	return math.floor(L.xpBase * level ^ L.xpGrowth)
end

-- Total XP needed to go from level 1 to `level`.
function Levels.totalXpFor(config: any, level: number): number
	local total = 0
	for n = 1, level - 1 do
		total += Levels.xpToNext(config, n) or 0
	end
	return total
end

function Levels.walkSpeed(config: any, level: number, magnet: boolean?): number
	local L = config.LEVELS
	local base = math.min(config.MOVEMENT.walkSpeed + (level - 1) * L.speedPerLevel, L.maxWalkSpeed)
	-- The Comet Magnet pass keeps its +40% promise on top of level speed.
	return if magnet then base * (config.MOVEMENT.magnetWalkSpeed / config.MOVEMENT.walkSpeed) else base
end

function Levels.doubleJumpPower(config: any, level: number): number
	return config.MOVEMENT.doubleJumpPower + (level - 1) * config.LEVELS.jumpPerLevel
end

-- Adds XP, carrying over into as many levels as it covers. Returns the
-- level-up (if any) so the caller can celebrate and pay it out once.
function Levels.addXp(config: any, profile: any, amount: number): LevelUp?
	if amount <= 0 then
		return nil
	end
	local from = profile.level
	profile.xp += math.floor(amount)
	while true do
		local need = Levels.xpToNext(config, profile.level)
		if not need then
			profile.xp = 0 -- max level: nothing left to fill
			break
		end
		if profile.xp < need then
			break
		end
		profile.xp -= need
		profile.level += 1
	end
	return if profile.level > from then { from = from, to = profile.level } else nil
end

function Levels.zone(config: any, id: string): (any, number?)
	for i, z in config.ZONES do
		if z.id == id then
			return z, i
		end
	end
	return nil, nil
end

-- Courses in order (the zones with a `course` number).
function Levels.courses(config: any): { any }
	local list = {}
	for _, z in config.ZONES do
		if z.course then
			table.insert(list, z)
		end
	end
	table.sort(list, function(a, b)
		return a.course < b.course
	end)
	return list
end

-- Course 1 is always open; each later course opens when the one before it
-- has been cleared (its beacon reached) once.
function Levels.isOpen(config: any, profile: any, zoneId: string): boolean
	local z = Levels.zone(config, zoneId)
	if not z or not z.course then
		return false
	end
	if z.course == 1 then
		return true
	end
	for _, other in config.ZONES do
		if other.course == z.course - 1 then
			return profile.zones[other.id] == true
		end
	end
	return false
end

-- The course to aim for next: the first open one not cleared yet, else nil
-- (everything cleared).
function Levels.nextCourse(config: any, profile: any): any?
	for _, z in Levels.courses(config) do
		if Levels.isOpen(config, profile, z.id) and not profile.zones[z.id] then
			return z
		end
	end
	return nil
end

-- The course a first clear of `zoneId` opens, if any.
function Levels.opens(config: any, zoneId: string): any?
	local z = Levels.zone(config, zoneId)
	if not z or not z.course then
		return nil
	end
	for _, other in config.ZONES do
		if other.course == z.course + 1 then
			return other
		end
	end
	return nil
end

-- Zone comets pay the zone's multiple of a home comet, in Stardust and XP.
function Levels.cometXp(config: any, zoneId: string, golden: boolean?): number
	local z = Levels.zone(config, zoneId) or config.ZONES[1]
	return z.xp * (if golden then 3 else 1)
end

-- Reaching a zone's beacon: run bonus in Stardust (seconds of income) and
-- XP. The first clear pays double; after that it is repeatable, with the
-- cooldown enforced by the caller (server clock).
function Levels.beaconReward(config: any, profile: any, zoneId: string, incomePerSecond: number): (number, number, boolean)
	local z = Levels.zone(config, zoneId)
	assert(z and z.beaconSeconds, "zone has no beacon: " .. zoneId)
	local first = not profile.zones[zoneId]
	local stardust = math.floor(math.max(incomePerSecond, 5) * z.beaconSeconds)
	local xp = z.beaconXp
	if first then
		stardust *= 2
		xp *= 2
	end
	return stardust, xp, first
end

return Levels
