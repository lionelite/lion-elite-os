local SessionLock = require("../src/shared/SessionLock")

return function(t)
	local NOW = 1_800_000_000

	-- A fake DataStore key with UpdateAsync semantics: the transform returning
	-- nil cancels the write.
	local function store()
		local value = nil
		return {
			update = function(transform)
				local nextValue = transform(value)
				if nextValue ~= nil then
					value = nextValue
				end
				return value
			end,
			peek = function()
				return value
			end,
		}
	end

	t.test("first join creates a locked record", function()
		local s = store()
		local status
		s.update(function(cur)
			local r, st = SessionLock.claim(cur, "A", NOW)
			status = st
			return r
		end)
		t.eq(status, "new")
		t.eq(s.peek().lock.jobId, "A")
	end)

	t.test("a second server cannot load or save while the first holds a fresh lock", function()
		local s = store()
		s.update(function(cur)
			return (SessionLock.claim(cur, "A", NOW))
		end)
		s.update(function(cur)
			return (SessionLock.save(cur, "A", { stardust = 10 }, NOW, false))
		end)

		local status
		s.update(function(cur)
			local r, st = SessionLock.claim(cur, "B", NOW + 5)
			status = st
			return r
		end)
		t.eq(status, "locked")
		t.eq(s.peek().lock.jobId, "A")

		s.update(function(cur)
			local r, st = SessionLock.save(cur, "B", { stardust = 999999 }, NOW + 6, false)
			status = st
			return r
		end)
		t.eq(status, "lost_lock")
		t.eq(s.peek().data.stardust, 10, "B's write must not land")
	end)

	t.test("after release, the next server claims and keeps the saved data", function()
		local s = store()
		s.update(function(cur)
			return (SessionLock.claim(cur, "A", NOW))
		end)
		s.update(function(cur)
			return (SessionLock.save(cur, "A", { stardust = 42 }, NOW + 1, true))
		end)
		t.eq(s.peek().lock, nil)
		local status
		s.update(function(cur)
			local r, st = SessionLock.claim(cur, "B", NOW + 2)
			status = st
			return r
		end)
		t.eq(status, "claimed")
		t.eq(s.peek().data.stardust, 42)
		t.eq(s.peek().lock.jobId, "B")
	end)

	t.test("a crashed server's stale lock is taken over after the timeout", function()
		local s = store()
		s.update(function(cur)
			return (SessionLock.claim(cur, "A", NOW))
		end)
		local status
		s.update(function(cur)
			local r, st = SessionLock.claim(cur, "B", NOW + SessionLock.STALE_SECONDS + 1)
			status = st
			return r
		end)
		t.eq(status, "stolen_stale")
		t.eq(s.peek().lock.jobId, "B")
	end)

	t.test("the same server re-claiming (rejoin to same server) is fine", function()
		local s = store()
		s.update(function(cur)
			return (SessionLock.claim(cur, "A", NOW))
		end)
		local status
		s.update(function(cur)
			local r, st = SessionLock.claim(cur, "A", NOW + 3)
			status = st
			return r
		end)
		t.eq(status, "claimed")
	end)
end
