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

	t.test("Level 1 is open from the start; each clear opens the next level", function()
		t.eq(Config.ZONES[1].id, "home")
		local courses = Levels.courses(Config)
		t.eq(#courses, #Config.ZONES - 1)
		for i, z in courses do
			t.eq(z.course, i)
		end
		local p = Economy.newProfile(Config, NOW)
		t.ok(Levels.isOpen(Config, p, courses[1].id), "Level 1 open for a brand-new player")
		for i = 2, #courses do
			t.ok(not Levels.isOpen(Config, p, courses[i].id), courses[i].id .. " locked at first")
		end
		t.ok(not Levels.isOpen(Config, p, "home"))
		for i, z in courses do
			t.eq(Levels.nextCourse(Config, p).id, z.id)
			t.ok(Levels.isOpen(Config, p, z.id))
			local opened = Levels.opens(Config, z.id)
			t.eq(opened and opened.id, courses[i + 1] and courses[i + 1].id)
			p.zones[z.id] = true
			if courses[i + 1] then
				t.ok(Levels.isOpen(Config, p, courses[i + 1].id), courses[i + 1].id .. " opens after " .. z.id)
			end
		end
		t.eq(Levels.nextCourse(Config, p), nil)
		-- Rank never opens a level on its own.
		local ranked = Economy.newProfile(Config, NOW)
		ranked.level = Config.LEVELS.maxLevel
		t.ok(not Levels.isOpen(Config, ranked, courses[2].id))
	end)

	t.test("each level is harder and better paid than the last", function()
		local courses = Levels.courses(Config)
		for i = 2, #courses do
			local a, b = courses[i - 1], courses[i]
			t.ok(b.reward > a.reward and b.xp > a.xp and b.beaconXp > a.beaconXp, b.id .. " pays more")
			t.ok(b.gap > a.gap and b.platformSize <= a.platformSize, b.id .. " is harder to cross")
			t.ok(b.distance > a.distance and b.height > a.height, b.id .. " is further out")
			t.ok(b.platforms >= a.platforms, b.id .. " is at least as long")
		end
		t.ok((courses[1].moving or 0) == 0 and (courses[1].fading or 0) == 0 and not courses[1].meteors, "Level 1 has no hazards")
	end)

	t.test("every gap can be jumped at Rank 1 (base speed)", function()
		-- Run-up jump (Roblox default jump ~53 studs/s up) plus the double jump.
		local g = 196.2
		local reach = Levels.walkSpeed(Config, 1) * (2 * 53 + 2 * Levels.doubleJumpPower(Config, 1)) / g
		for _, z in Levels.courses(Config) do
			-- gap + sideways zigzag (≤ half a platform) + a moving platform's slide (6)
			local worst = math.sqrt((z.gap + z.platformSize) ^ 2 + (0.5 * z.platformSize) ^ 2) - z.platformSize + 6
			t.ok(worst < reach * 0.75, ("%s: worst hop %.1f vs reach %.1f"):format(z.id, worst, reach))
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

	t.test("pacing: levels come fast, Rank is the long grind (tools/levels-sweep)", function()
		local clear, h = levelSim(Config)
		local function between(name, value, lo, hi)
			t.ok(value >= lo and value <= hi, ("%s: %.2f not in [%.2f, %.2f]"):format(name, value, lo, hi))
		end
		between("minutes to clear Level 1", clear[1], 0.1, 2)
		between("minutes to clear every level", clear[#clear], 1, 15)
		between("hours to Rank 30", h[30], 1, 3)
		between("hours to max Rank", h[Config.LEVELS.maxLevel], 6, 12)
	end)
end
