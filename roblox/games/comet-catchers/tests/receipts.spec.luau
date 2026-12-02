local Config = require("../src/shared/Config")
local Economy = require("../src/shared/Economy")
local Receipts = require("../src/shared/Receipts")

return function(t)
	local function profile()
		return Economy.newProfile(Config, 0)
	end
	local function grant100(p)
		Economy.add(p, 100)
		return true
	end
	local saveOk = function()
		return true
	end

	t.test("a purchase is granted once, however many times Roblox retries it", function()
		local p = profile()
		t.eq(Receipts.process(p, "A", grant100, saveOk), "granted")
		t.eq(Receipts.process(p, "A", grant100, saveOk), "already_granted")
		t.eq(Receipts.process(p, "A", grant100, saveOk), "already_granted")
		t.eq(p.stardust, 100)
		t.eq(Receipts.process(p, "B", grant100, saveOk), "granted")
		t.eq(p.stardust, 200)
	end)

	t.test("a failed save rolls the grant back so the retry grants it exactly once", function()
		local p = profile()
		t.eq(Receipts.process(p, "A", grant100, function()
			return false
		end), "not_processed")
		t.eq(p.stardust, 0, "grant rolled back")
		t.eq(p.receipts.A, nil, "receipt not recorded")
		t.eq(#p.receiptOrder, 0)
		t.eq(Receipts.process(p, "A", grant100, saveOk), "granted")
		t.eq(p.stardust, 100)
	end)

	t.test("a grant that errors or refuses is not processed and leaves no trace", function()
		local p = profile()
		t.eq(Receipts.process(p, "A", function(q)
			Economy.add(q, 50)
			error("boom")
		end, saveOk), "not_processed")
		t.eq(p.stardust, 0)
		t.eq(Receipts.process(p, "B", function(q)
			table.insert(q.starlings, "celestoad")
			return false -- e.g. inventory full
		end, saveOk), "not_processed")
		t.eq(#p.starlings, 1)
	end)

	t.test("no loaded profile means not processed (player left; Roblox retries later)", function()
		t.eq(Receipts.process(nil, "A", grant100, saveOk), "not_processed")
	end)

	t.test("remembered receipts are bounded, oldest dropped first", function()
		local p = profile()
		for i = 1, Receipts.MAX_REMEMBERED + 10 do
			Receipts.process(p, "r" .. i, grant100, saveOk)
		end
		t.eq(#p.receiptOrder, Receipts.MAX_REMEMBERED)
		t.eq(p.receipts.r1, nil)
		t.eq(p.receipts["r" .. (Receipts.MAX_REMEMBERED + 10)], true)
	end)
end
