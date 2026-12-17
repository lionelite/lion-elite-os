local Config = require("../src/shared/Config")
local Economy = require("../src/shared/Economy")
local Songs = require("../src/shared/Songs")

local NOW = 1_800_000_000
local DAY = NOW // 86400

return function(t)
	t.test("songs unlock in the documented order from either starter", function()
		for _, starter in { "ripple", "spark" } do
			local s = Songs.newState()
			t.ok(Songs.isUnlocked(Config, s, "ripple") and Songs.isUnlocked(Config, s, "spark"))
			t.ok(not Songs.isUnlocked(Config, s, "bell"))
			Songs.complete(Config, s, starter, DAY)
			t.ok(Songs.isUnlocked(Config, s, "bell"), "bell after " .. starter)
			t.ok(not Songs.isUnlocked(Config, s, "mast"))
			Songs.complete(Config, s, "bell", DAY)
			Songs.complete(Config, s, "mast", DAY)
			t.ok(not Songs.isUnlocked(Config, s, "wake"), "wake needs both starters")
			Songs.complete(Config, s, if starter == "ripple" then "spark" else "ripple", DAY)
			Songs.complete(Config, s, "wake", DAY)
			Songs.complete(Config, s, "crossing", DAY)
			t.eq(Songs.stamps(s), 6)
			t.eq(s.marks, 6, "one mark per distinct first clear")
		end
	end)

	t.test("a locked song cannot be completed (no skipping ahead)", function()
		t.throws(function()
			Songs.complete(Config, Songs.newState(), "crossing", DAY)
		end)
	end)

	t.test("practice marks: first replay of each starter per UTC day, nothing more", function()
		local s = Songs.newState()
		Songs.complete(Config, s, "ripple", DAY)
		Songs.complete(Config, s, "spark", DAY)
		t.eq(s.marks, 2)
		t.eq(Songs.complete(Config, s, "ripple", DAY).marksGained, 1)
		t.eq(Songs.complete(Config, s, "spark", DAY).marksGained, 1)
		t.eq(Songs.complete(Config, s, "ripple", DAY).marksGained, 0, "third run that day")
		Songs.complete(Config, s, "bell", DAY)
		t.eq(Songs.complete(Config, s, "bell", DAY).marksGained, 0, "only starters practise")
		t.eq(Songs.complete(Config, s, "ripple", DAY + 1).marksGained, 1, "new day")
	end)

	t.test("the whole chart is reachable with no purchase: 6 songs + 54 practice marks over 27 days", function()
		local s = Songs.newState()
		for _, id in { "ripple", "bell", "mast", "spark", "wake", "crossing" } do
			Songs.complete(Config, s, id, DAY)
		end
		for d = 1, 27 do
			Songs.complete(Config, s, "ripple", DAY + d)
			Songs.complete(Config, s, "spark", DAY + d)
		end
		t.eq(s.marks, 60)
		for _, row in Songs.chart(Config, s) do
			if not row.claimed then
				t.ok(row.claimable, row.species .. " claimable")
				t.eq(Songs.claim(Config, s, row.species), row.species)
			end
		end
		local again, why = Songs.claim(Config, s, "celestoad")
		t.eq(again, nil)
		t.eq(why, "ALREADY_CLAIMED")
	end)

	t.test("chart claims need the marks and never repeat; the starter is slot one", function()
		local s = Songs.newState()
		t.ok(s.chart.glimmer)
		local got, why = Songs.claim(Config, s, "driftwing")
		t.eq(got, nil)
		t.eq(why, "NOT_ENOUGH_MARKS")
		s.marks = 3
		t.eq(Songs.claim(Config, s, "driftwing"), "driftwing")
		t.eq(select(2, Songs.claim(Config, s, "driftwing")), "ALREADY_CLAIMED")
		t.eq(select(2, Songs.claim(Config, s, "nope")), "UNKNOWN")
	end)

	t.test("chart thresholds rise with rarity and cover every species once", function()
		local seen, last = {}, 0
		for i, row in Config.CHART do
			t.ok(Config.SPECIES[row.species] ~= nil)
			t.ok(not seen[row.species])
			seen[row.species] = true
			t.ok(row.marks > last, "row " .. i)
			last = row.marks
			t.eq(Config.SPECIES[row.species].rarity, Config.RARITY_ORDER[i])
		end
	end)

	t.test("every song route uses real markers; the whale lights two points per stamp", function()
		for id, song in Config.SONGS.list do
			for _, m in song.route do
				t.ok(Config.ROUTE.markers[m] ~= nil, id .. " marker " .. m)
			end
		end
		local s = Songs.newState()
		t.eq(Songs.whalePoints(Config, s), 0)
		Songs.complete(Config, s, "ripple", DAY)
		t.eq(Songs.whalePoints(Config, s), 2)
	end)

	t.test("profiles carry the sky state; old saves get it and backfill the Index", function()
		local p = Economy.newProfile(Config, NOW)
		t.ok(p.sky.chart.glimmer and p.sky.index.glimmer)
		local old = Economy.normalize(Config, { stardust = 5, starlings = { "glimmer", "nebulynx" }, boosts = {}, receipts = {}, receiptOrder = {} }, NOW)
		t.ok(old.sky ~= nil)
		t.ok(old.sky.index.nebulynx, "owned species backfilled")
		Economy.addStarling(Config, old, "auroraptor")
		t.ok(old.sky.index.auroraptor)
	end)
end
