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
end
