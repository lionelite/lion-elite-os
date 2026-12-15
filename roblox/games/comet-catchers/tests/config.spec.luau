local Config = require("../src/shared/Config")

-- Store prices are taken from the 2026-12-01 Simulation/Tycoon blueprint
-- (roblox/output/blueprints/2026-12-01/simulation.json). A price change is a
-- deliberate decision; this spec makes it a visible one.
local BLUEPRINT_PRICES = {
	passes = { vip = 249, doubleStardust = 249, extraPedestals = 299, cometMagnet = 189, luckyTelescope = 399, auroraTrail = 139, starterPack = 199, instantShower = 99 },
	products = { cometCoreCapsule = 249, luckBoost = 249, doubleBoost = 189, meteorShower = 199, skipShower = 99 },
	ladder = { stardust1 = 69, stardust2 = 179, stardust3 = 349, stardust4 = 899, stardust5 = 1799 },
}

return function(t)
	t.test("store prices match the market blueprint", function()
		for key, price in BLUEPRINT_PRICES.passes do
			t.eq(Config.PASSES[key].price, price, "pass " .. key)
		end
		for key, price in BLUEPRINT_PRICES.products do
			t.eq(Config.PRODUCTS[key].price, price, "product " .. key)
		end
		for key, price in BLUEPRINT_PRICES.ladder do
			t.eq(Config.PRODUCTS[key].price, price, "ladder " .. key)
		end
	end)

	t.test("larger Stardust packs give more per Robux (the ladder rewards going up)", function()
		local order = { "stardust1", "stardust2", "stardust3", "stardust4", "stardust5" }
		local last = 0
		for _, key in order do
			local p = Config.PRODUCTS[key]
			local perRobux = p.value / p.price
			t.ok(perRobux > last, key .. " should beat the pack below it")
			last = perRobux
		end
	end)

	t.test("nothing is sold before it exists on Roblox (ids are 0 until created)", function()
		for key, p in Config.PASSES do
			t.eq(type(p.id), "number", key)
		end
		for key, p in Config.PRODUCTS do
			t.eq(type(p.id), "number", key)
		end
	end)

	t.test("every capsule species exists and every species is obtainable", function()
		local obtainable = {}
		for capsuleId, c in Config.CAPSULES do
			for species in c.weights do
				t.ok(Config.SPECIES[species], capsuleId .. " references " .. species)
				obtainable[species] = true
			end
		end
		for species in Config.SPECIES do
			t.ok(obtainable[species], species .. " cannot be obtained")
		end
	end)

	t.test("every developer product is repeatable by kind (no one-time unlocks sold as products)", function()
		local repeatable = { stardustSeconds = true, capsule = true, luckBoost = true, doubleBoost = true, serverShower = true, shower = true }
		for key, p in Config.PRODUCTS do
			t.ok(repeatable[p.kind], key .. " has kind " .. tostring(p.kind))
		end
	end)

	t.test("every store item has a unique listing name and a description Roblox accepts", function()
		local seen = {}
		for _, group in { Config.PASSES, Config.PRODUCTS } do
			for key, p in group do
				t.ok(type(p.name) == "string" and #p.name > 0 and #p.name <= 50, key .. " name")
				t.ok(type(p.description) == "string" and #p.description > 0 and #p.description <= 1000, key .. " description")
				t.ok(not seen[p.name], key .. " reuses the listing name " .. tostring(p.name))
				seen[p.name] = true
			end
		end
	end)

	t.test("paid random items say in their listing that odds are shown before purchase", function()
		for key, p in Config.PRODUCTS do
			if p.paidRandom then
				t.ok(string.find(p.description, "odds", 1, true) ~= nil, key)
			end
		end
	end)

	t.test("the committed StoreIds is empty: live ids are generated at publish, never committed", function()
		local StoreIds = require("../src/shared/StoreIds")
		t.eq(next(StoreIds.passes), nil, "passes")
		t.eq(next(StoreIds.products), nil, "products")
	end)

	t.test("the rewarded-ad reward follows Roblox's rules: a store product, not random, not a currency grant", function()
		local reward = Config.PRODUCTS[Config.ADS.rewardedProduct]
		t.ok(reward ~= nil, "reward product exists")
		t.ok(reward.paidRandom ~= true, "not randomized")
		t.ok(reward.kind ~= "stardustSeconds" and reward.kind ~= "capsule", "no currency or random item")
		t.ok(reward.price >= 1, "sold in the store too")
		t.ok(Config.ADS.cooldownSeconds >= 10 * 60, "a cooldown keeps it from replacing purchases")
	end)
end
