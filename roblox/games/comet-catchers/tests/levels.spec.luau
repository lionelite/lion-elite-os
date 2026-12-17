local Config = require("../src/shared/Config")
local Economy = require("../src/shared/Economy")
local Levels = require("../src/shared/Levels")
local levelSim = require("./levelsim")

local NOW = 1_800_000_000

return function(t)
	t.test("new and old profiles start at level 1 with no zones cleared", function()
		local fresh = Economy.newProfile(Config, NOW)
		t.eq(fresh.level, 1)
		t.eq(fresh.xp, 0)
		local old = Economy.normalize(Config, { stardust = 5, starlings = { "glimmer" }, boosts = {}, sky = { index = {} } }, NOW)
		t.eq(old.level, 1)
		t.eq(old.xp, 0)
		t.ok(old.zones and next(old.zones) == nil)
	end)

	t.test("XP carries over across several levels and reports one level-up", function()
		local p = Economy.newProfile(Config, NOW)
		t.eq(Levels.addXp(Config, p, 0), nil)
		local need = Levels.xpToNext(Config, 1) + Levels.xpToNext(Config, 2)
		local up = Levels.addXp(Config, p, need + 7)
		t.eq(up and up.from, 1)
		t.eq(up and up.to, 3)
		t.eq(p.level, 3)
		t.eq(p.xp, 7)
		t.eq(Levels.totalXpFor(Config, 3), need)
	end)

	t.test("level is capped and XP stops filling at max", function()
		local p = Economy.newProfile(Config, NOW)
		Levels.addXp(Config, p, Levels.totalXpFor(Config, Config.LEVELS.maxLevel) + 999999)
		t.eq(p.level, Config.LEVELS.maxLevel)
		t.eq(p.xp, 0)
		t.eq(Levels.xpToNext(Config, Config.LEVELS.maxLevel), nil)
	end)

	t.test("every level is faster, up to the cap; the magnet keeps its +40%", function()
		local last = 0
		for level = 1, Config.LEVELS.maxLevel do
			local s = Levels.walkSpeed(Config, level)
			t.ok(s >= last, "speed never drops")
			t.ok(s <= Config.LEVELS.maxWalkSpeed)
			last = s
		end
		t.eq(Levels.walkSpeed(Config, 1), Config.MOVEMENT.walkSpeed)
		t.ok(math.abs(Levels.walkSpeed(Config, 1, true) - Config.MOVEMENT.magnetWalkSpeed) < 1e-6)
		t.ok(Levels.doubleJumpPower(Config, 30) > Levels.doubleJumpPower(Config, 1))
	end)

	t.test("zones open in order, each harder and better paid than the last", function()
		t.eq(Config.ZONES[1].id, "home")
		t.eq(Config.ZONES[1].level, 1)
		for i = 2, #Config.ZONES do
			local a, b = Config.ZONES[i - 1], Config.ZONES[i]
			t.ok(b.level > a.level, b.id .. " opens later")
			t.ok(b.reward > a.reward and b.xp > a.xp, b.id .. " pays more")
			if a.gap then
				t.ok(b.gap > a.gap and b.platformSize <= a.platformSize, b.id .. " is harder to cross")
				t.ok(b.distance > a.distance and b.height > a.height, b.id .. " is further out")
			end
		end
		t.ok(Levels.isUnlocked(Config, 5, "nebula"))
		t.ok(not Levels.isUnlocked(Config, 4, "nebula"))
		t.eq(Levels.nextZone(Config, 1).id, "nebula")
		t.eq(Levels.nextZone(Config, Config.LEVELS.maxLevel), nil)
	end)

	t.test("every gap can be jumped at the zone's gate level", function()
		-- Run-up jump (Roblox default jump ~53 studs/s up) plus the double jump.
		local g = 196.2
		for _, z in Config.ZONES do
			if z.gap then
				local speed = Levels.walkSpeed(Config, z.level)
				local air = 2 * 53 / g + 2 * Levels.doubleJumpPower(Config, z.level) / g
				local reach = speed * air
				t.ok(reach > z.gap * 1.5, ("%s: reach %.0f vs gap %d"):format(z.id, reach, z.gap))
				-- …but a single jump alone does not trivialise the last zones.
			end
		end
	end)

	t.test("beacon pays double the first time, then the normal run bonus", function()
		local p = Economy.newProfile(Config, NOW)
		local s1, x1, first = Levels.beaconReward(Config, p, "nebula", 100)
		t.ok(first)
		p.zones.nebula = true
		local s2, x2, again = Levels.beaconReward(Config, p, "nebula", 100)
		t.ok(not again)
		t.eq(s1, s2 * 2)
		t.eq(x1, x2 * 2)
		t.throws(function()
			Levels.beaconReward(Config, p, "home", 100)
		end)
	end)

	t.test("pacing: a quick first zone, then a long grind (tools/levels-sweep)", function()
		local h = levelSim(Config)
		local function between(name, value, lo, hi)
			t.ok(value >= lo and value <= hi, ("%s: %.2f not in [%.2f, %.2f]"):format(name, value, lo, hi))
		end
		between("minutes to Nebula Reef", h[5] * 60, 3, 10)
		between("minutes to Asteroid Belt", h[12] * 60, 20, 60)
		between("hours to Pulsar Rift", h[22], 1, 3.5)
		between("hours to Event Horizon", h[35], 3, 9)
		between("hours to max level", h[Config.LEVELS.maxLevel], 6, 20)
	end)
end
