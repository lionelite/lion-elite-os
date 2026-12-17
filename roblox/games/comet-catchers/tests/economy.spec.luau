local Config = require("../src/shared/Config")
local Economy = require("../src/shared/Economy")
local Format = require("../src/shared/Format")

return function(t)
	local NOW = 1_800_000_000

	t.test("a new profile starts with one Glimmer and earns 1/s", function()
		local p = Economy.newProfile(Config, NOW)
		t.eq(#p.starlings, 1)
		t.eq(Economy.incomePerSecond(Config, p, Economy.noPerks(), NOW), 1)
	end)

	t.test("only the best `slots` Starlings earn", function()
		local p = Economy.newProfile(Config, NOW)
		p.starlings = { "glimmer", "glimmer", "nebulynx", "driftwing", "auroraptor" }
		local eq = Economy.equipped(Config, p, Economy.noPerks())
		t.eq(#eq, Config.BASE_SLOTS)
		t.eq(eq[1], "auroraptor")
		t.eq(eq[3], "driftwing")
		t.eq(Economy.incomePerSecond(Config, p, Economy.noPerks(), NOW), 90 + 22 + 5)
		local perks = Economy.noPerks()
		perks.extraSlots = 3
		t.eq(#Economy.equipped(Config, p, perks), 5)
	end)

	t.test("multipliers stack: observatory × supernova × passes × boosts", function()
		local p = Economy.newProfile(Config, NOW)
		p.observatory = 4 -- ×2
		p.rebirths = 2 -- ×2, and +2 pedestals
		p.boosts.doubleUntil = NOW + 60 -- ×2
		local perks = Economy.noPerks()
		perks.incomeMult = 2 * 1.2
		t.near(Economy.incomePerSecond(Config, p, perks, NOW), 1 * 2 * 2 * 2.4 * 2, 1e-9)
		t.near(Economy.incomePerSecond(Config, p, perks, NOW, true), 1 * 2 * 2 * 2.4 * 2 * 2, 1e-9)
		t.near(Economy.incomePerSecond(Config, p, perks, NOW + 61), 1 * 2 * 2 * 2.4, 1e-9, "expired boost")
	end)

	t.test("upgrades spend exactly their cost and stop at max level", function()
		local p = Economy.newProfile(Config, NOW)
		Economy.add(p, 49)
		t.eq(select(2, Economy.buyUpgrade(Config, p)), "NOT_ENOUGH")
		Economy.add(p, 1)
		t.ok(Economy.buyUpgrade(Config, p))
		t.eq(p.stardust, 0)
		t.eq(p.observatory, 1)
		p.observatory = Config.OBSERVATORY.maxLevel
		t.eq(Economy.upgradeCost(Config, p.observatory), nil)
		t.eq(select(2, Economy.buyUpgrade(Config, p)), "MAX_LEVEL")
	end)

	t.test("supernova resets Stardust and observatory, keeps Starlings and lifetime total", function()
		local p = Economy.newProfile(Config, NOW)
		p.starlings = { "quasarkoi", "glimmer" }
		p.observatory = 10
		Economy.add(p, Economy.supernovaCost(Config, 0) + 5)
		local lifetime = p.lifetimeStardust
		t.ok(Economy.supernova(Config, p))
		t.eq(p.stardust, 0)
		t.eq(p.observatory, 0)
		t.eq(p.rebirths, 1)
		t.eq(#p.starlings, 2)
		t.eq(p.lifetimeStardust, lifetime)
		t.eq(select(2, Economy.supernova(Config, p)), "NOT_ENOUGH")
		t.ok(Economy.supernovaCost(Config, 1) > Economy.supernovaCost(Config, 0))
	end)

	t.test("spend refuses negatives and overdrafts; add refuses negatives", function()
		local p = Economy.newProfile(Config, NOW)
		Economy.add(p, 10)
		t.eq(Economy.spend(p, 11), false)
		t.eq(Economy.spend(p, -5), false)
		t.eq(p.stardust, 10)
		t.throws(function()
			Economy.add(p, -1)
		end)
	end)

	t.test("offline earnings: capped at 8h, half rate, VIP 75%, timed boosts excluded", function()
		local p = Economy.newProfile(Config, NOW)
		p.lastSeen = NOW - 3600
		t.eq(Economy.offlineEarnings(Config, p, Economy.noPerks(), NOW), 1800)
		p.lastSeen = NOW - 100 * 3600
		t.eq(Economy.offlineEarnings(Config, p, Economy.noPerks(), NOW), 8 * 3600 / 2)
		p.lastSeen = NOW - 3600
		p.boosts.doubleUntil = NOW + 9999
		t.eq(Economy.offlineEarnings(Config, p, Economy.noPerks(), NOW), 1800, "boost must not apply offline")
		t.eq(p.boosts.doubleUntil, NOW + 9999, "boost restored after the calculation")
		local vip = Economy.noPerks()
		vip.vip = true
		t.eq(Economy.offlineEarnings(Config, p, vip, NOW), 2700)
		p.lastSeen = NOW + 50 -- clock skew between servers
		t.eq(Economy.offlineEarnings(Config, p, Economy.noPerks(), NOW), 0)
	end)

	t.test("daily streak grows on consecutive days, resets on a gap, pays once a day", function()
		local p = Economy.newProfile(Config, NOW)
		local day = 86400
		t.eq(Economy.claimDaily(Config, p, 10, NOW), 600)
		t.eq(select(2, Economy.claimDaily(Config, p, 10, NOW + 60)), "ALREADY_CLAIMED")
		t.eq(Economy.claimDaily(Config, p, 10, NOW + day), 1200)
		t.eq(p.daily.streak, 2)
		t.eq(Economy.claimDaily(Config, p, 10, NOW + 3 * day), 600, "gap resets")
		t.eq(p.daily.streak, 1)
		t.eq(Economy.claimDaily(Config, p, 0, NOW + 4 * day), Config.DAILY.floor * 1 > 0 and Config.DAILY.floor or 0)
	end)

	t.test("stardust packs scale with income and have a floor", function()
		t.eq(Economy.stardustPack(Config, 0, 600), Config.STARDUST_PACK_FLOOR_PER_SECOND * 600)
		t.eq(Economy.stardustPack(Config, 1000, 600), 600000)
	end)

	t.test("inventory cap is enforced", function()
		local p = Economy.newProfile(Config, NOW)
		for _ = 2, Config.INVENTORY_CAP do
			t.ok(Economy.addStarling(Config, p, "glimmer"))
		end
		t.eq(Economy.addStarling(Config, p, "celestoad"), false)
		t.throws(function()
			Economy.addStarling(Config, Economy.newProfile(Config, NOW), "not_a_species")
		end)
	end)

	t.test("normalize upgrades an old save without losing progress", function()
		local old = { stardust = 777, observatory = 3, rebirths = 1, starlings = { "nebulynx" }, boosts = { doubleUntil = 5 }, receipts = {}, receiptOrder = {} }
		local p = Economy.normalize(Config, old, NOW)
		t.eq(p.stardust, 777)
		t.eq(p.observatory, 3)
		t.eq(p.starlings[1], "nebulynx")
		t.eq(p.boosts.doubleUntil, 5)
		t.eq(p.boosts.luckUntil, 0, "field added later is filled")
		t.ok(p.passGrants ~= nil)
		t.eq(p.version, Config.DATA_VERSION)
		t.eq(Economy.normalize(Config, nil, NOW).stardust, 0)
	end)

	t.test("friends bonus: +10% each, capped at three", function()
		t.eq(Economy.friendMult(Config, 0), 1)
		t.near(Economy.friendMult(Config, 2), 1.2, 1e-9)
		t.near(Economy.friendMult(Config, 9), 1.3, 1e-9)
		t.eq(Economy.friendMult(Config, -1), 1)
	end)

	t.test("onboarding steps are reached once each, in the declared order", function()
		local p = Economy.newProfile(Config, NOW)
		t.ok(Economy.isFirstSession(p))
		t.eq(Economy.reachStep(Config, p, "joined"), 1)
		t.eq(Economy.reachStep(Config, p, "joined"), nil, "second time is not logged")
		t.eq(Economy.reachStep(Config, p, "welcome_gift"), 2)
		t.eq(Economy.isFirstSession(p), false)
		t.throws(function()
			Economy.reachStep(Config, p, "made_up_step")
		end)
		local old = Economy.normalize(Config, { stardust = 5, boosts = {}, receipts = {}, receiptOrder = {} }, NOW)
		t.ok(old.ftue ~= nil, "old saves get the funnel field")
	end)

	t.test("comet combos and golden comets pay more, within their caps", function()
		t.eq(Economy.comboMult(Config, 0), 1)
		t.eq(Economy.comboMult(Config, 1), 1, "a single catch is not a combo")
		t.near(Economy.comboMult(Config, 4), 1.3, 1e-9)
		t.near(Economy.comboMult(Config, 500), 1 + Config.COMET.combo.maxBonus, 1e-9)
		local plain = Economy.cometReward(Config, 100)
		t.eq(plain, 100 * Config.COMET.incomeSeconds)
		t.eq(Economy.cometReward(Config, 100, true), plain * Config.COMET.golden.multiplier)
		t.ok(Economy.cometReward(Config, 100, false, 11) > plain)
		t.eq(Economy.cometReward(Config, 0), Config.COMET.minReward, "a new player still gets the floor")
	end)

	t.test("number formatting", function()
		t.eq(Format.short(999), "999")
		t.eq(Format.short(1234), "1.23K")
		t.eq(Format.short(12345), "12.3K")
		t.eq(Format.short(123456), "123K")
		t.eq(Format.short(4.56e9), "4.56B")
		t.eq(Format.duration(65), "1:05")
		t.eq(Format.duration(3725), "1h 02m")
	end)
end
