local Config = require("../src/shared/Config")
local Capsules = require("../src/shared/Capsules")

return function(t)
	t.test("every capsule's displayed odds sum to 100%", function()
		for capsuleId in Config.CAPSULES do
			for _, luck in { 1, 1.5, 2, 3 } do
				local sum = 0
				for _, o in Capsules.odds(Config, capsuleId, luck) do
					sum += o.chance
				end
				t.near(sum, 1, 1e-9, capsuleId .. " luck " .. luck)
			end
		end
	end)

	t.test("the roll uses exactly the displayed odds (bucket boundaries)", function()
		local odds = Capsules.odds(Config, "dusk", 1)
		t.eq(odds[1].species, "glimmer")
		t.near(odds[1].chance, 0.70, 1e-9)
		t.eq(Capsules.roll(Config, "dusk", 1, 0), "glimmer")
		t.eq(Capsules.roll(Config, "dusk", 1, 0.6999), "glimmer")
		t.eq(Capsules.roll(Config, "dusk", 1, 0.7001), "driftwing")
		t.eq(Capsules.roll(Config, "dusk", 1, 0.9499), "driftwing")
		t.eq(Capsules.roll(Config, "dusk", 1, 0.9501), "nebulynx")
		t.eq(Capsules.roll(Config, "dusk", 1, 0.9999999), "nebulynx")
		t.throws(function()
			Capsules.roll(Config, "dusk", 1, 1)
		end)
	end)

	t.test("empirical frequencies match displayed odds over 200k rolls", function()
		math.randomseed(42)
		for capsuleId in Config.CAPSULES do
			local odds = Capsules.odds(Config, capsuleId, 1.5)
			local counts = {}
			local n = 200000
			for _ = 1, n do
				local s = Capsules.roll(Config, capsuleId, 1.5, math.random())
				counts[s] = (counts[s] or 0) + 1
			end
			for _, o in odds do
				t.near((counts[o.species] or 0) / n, o.chance, 0.005, capsuleId .. "/" .. o.species)
			end
		end
	end)

	t.test("luck raises every tier above the capsule's most common, never the common one", function()
		for capsuleId in Config.CAPSULES do
			local base = Capsules.odds(Config, capsuleId, 1)
			local lucky = Capsules.odds(Config, capsuleId, 2)
			t.ok(lucky[1].chance < base[1].chance, capsuleId .. " common tier should fall")
			for i = 2, #base do
				t.ok(lucky[i].chance > base[i].chance, capsuleId .. " tier " .. i .. " should rise")
			end
		end
		t.throws(function()
			Capsules.odds(Config, "dusk", 0.5)
		end, "luck below 1 would secretly worsen odds")
	end)

	t.test("rare odds never display as 0%", function()
		t.eq(Capsules.formatChance(0.0033), "0.33%")
		t.eq(Capsules.formatChance(0.25), "25.0%")
		for capsuleId in Config.CAPSULES do
			for _, o in Capsules.odds(Config, capsuleId, 1) do
				t.ok(Capsules.formatChance(o.chance) ~= "0.00%", capsuleId .. "/" .. o.species)
			end
		end
	end)

	t.test("the Robux capsule is flagged paid-random and wired to a product", function()
		local capsule = Config.CAPSULES.cometcore
		t.eq(capsule.currency, "Robux")
		local product = Config.PRODUCTS[capsule.productKey]
		t.ok(product, "product exists")
		t.eq(product.paidRandom, true)
		t.eq(product.kind, "capsule")
		t.eq(product.value, "cometcore")
	end)
end
