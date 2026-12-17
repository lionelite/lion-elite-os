--!strict
-- Sky songs, stamps, marks and the Guaranteed Star Chart. Pure rules: no
-- Roblox APIs, so Lune tests them directly and the server only applies them.
--
-- A song is an ordered walk through the six route markers on a player's own
-- island. Clearing a song for the first time earns its stamp and one mark.
-- Replaying Ripple or Spark earns a practice mark, at most once per song per
-- UTC day. Marks are permanent milestones, never spent or sold, and they
-- unlock one guaranteed copy of each Starling on the Chart: a way to every
-- species with no randomness and no purchase. Songs grant no Stardust.

local Songs = {}

-- Fields a profile carries for this system (Economy.normalize fills them).
function Songs.newState()
	return {
		cleared = {} :: { [string]: number }, -- song id -> times completed
		marks = 0,
		practice = { day = -1, ripple = false, spark = false },
		chart = { glimmer = true } :: { [string]: boolean }, -- the starter is chart slot one
		index = {} :: { [string]: boolean }, -- species ever owned
	}
end

function Songs.isUnlocked(config: any, state: any, songId: string): boolean
	local song = config.SONGS.list[songId]
	if not song then
		return false
	end
	local req = song.requires
	if req == nil then
		return true
	end
	if req.any then
		for _, id in req.any do
			if (state.cleared[id] or 0) > 0 then
				return true
			end
		end
		return false
	end
	for _, id in req.all do
		if (state.cleared[id] or 0) == 0 then
			return false
		end
	end
	return true
end

-- Songs in display order with their status, for the client panel.
function Songs.list(config: any, state: any)
	local out = {}
	for _, id in config.SONGS.order do
		local song = config.SONGS.list[id]
		table.insert(out, {
			id = id,
			name = song.name,
			notes = #song.route,
			unlocked = Songs.isUnlocked(config, state, id),
			cleared = state.cleared[id] or 0,
			hint = song.hint,
		})
	end
	return out
end

-- The song the post suggests: the first unlocked one not yet cleared, else
-- the first unlocked one.
function Songs.suggested(config: any, state: any): string
	local firstUnlocked = config.SONGS.order[1]
	for _, id in config.SONGS.order do
		if Songs.isUnlocked(config, state, id) then
			if (state.cleared[id] or 0) == 0 then
				return id
			end
		end
	end
	return firstUnlocked
end

export type Completion = { firstClear: boolean, marksGained: number, stamps: number }

-- Records a finished song. `day` is the UTC day number (os.time() // 86400).
function Songs.complete(config: any, state: any, songId: string, day: number): Completion
	assert(config.SONGS.list[songId], "unknown song " .. tostring(songId))
	assert(Songs.isUnlocked(config, state, songId), "song is locked: " .. songId)
	local before = state.cleared[songId] or 0
	state.cleared[songId] = before + 1
	local gained = 0
	if before == 0 then
		gained += 1
	elseif songId == "ripple" or songId == "spark" then
		if state.practice.day ~= day then
			state.practice = { day = day, ripple = false, spark = false }
		end
		if not state.practice[songId] then
			state.practice[songId] = true
			gained += 1
		end
	end
	state.marks += gained
	return { firstClear = before == 0, marksGained = gained, stamps = Songs.stamps(state) }
end

function Songs.stamps(state: any): number
	local n = 0
	for _, count in state.cleared do
		if count > 0 then
			n += 1
		end
	end
	return n
end

-- Chart rows in rarity order: species, marks needed, and whether it can be
-- claimed right now.
function Songs.chart(config: any, state: any)
	local out = {}
	for _, row in config.CHART do
		table.insert(out, {
			species = row.species,
			marks = row.marks,
			claimed = state.chart[row.species] == true,
			claimable = state.chart[row.species] ~= true and state.marks >= row.marks,
		})
	end
	return out
end

-- Claims one guaranteed Starling. Returns the species, or nil and a reason.
-- The caller adds the Starling to the inventory only on success, and checks
-- space first, so a full inventory never burns a claim.
function Songs.claim(config: any, state: any, species: string): (string?, string?)
	for _, row in config.CHART do
		if row.species == species then
			if state.chart[species] then
				return nil, "ALREADY_CLAIMED"
			end
			if state.marks < row.marks then
				return nil, "NOT_ENOUGH_MARKS"
			end
			state.chart[species] = true
			return species, nil
		end
	end
	return nil, "UNKNOWN"
end

-- Starling Index: species ever owned. Backfills from the current collection.
function Songs.recordOwned(state: any, starlings: { string })
	for _, species in starlings do
		state.index[species] = true
	end
end

-- How many of the whale's anchor points are lit: two per stamp.
function Songs.whalePoints(config: any, state: any): number
	return math.min(#config.WHALE.points, Songs.stamps(state) * 2)
end

return Songs
