--!strict
-- Loads, autosaves and releases player profiles through the session lock.
-- All DataStore writes go through UpdateAsync with SessionLock transforms,
-- never SetAsync, so a server that lost the lock can never overwrite.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Economy = require(Shared.Economy)
local SessionLock = require(Shared.SessionLock)

local DataService = {}

local AUTOSAVE_SECONDS = 60
local CLAIM_ATTEMPTS = 5
local CLAIM_WAIT = 6 -- seconds between attempts while another server holds the lock

local store = DataStoreService:GetDataStore(Config.DATASTORE_NAME)
local jobId = if RunService:IsStudio() then "studio-" .. tostring(math.random(1e9)) else game.JobId

local profiles: { [Player]: Economy.Profile } = {}
local saving: { [Player]: boolean } = {}

local function key(player: Player): string
	return "u_" .. player.UserId
end

local function withRetries<T>(fn: () -> T, attempts: number): (boolean, T | string)
	local lastErr = ""
	for attempt = 1, attempts do
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		lastErr = tostring(result)
		task.wait(2 ^ attempt * 0.5)
	end
	return false, lastErr
end

-- Returns the profile, or nil after kicking the player if it could not be
-- loaded safely. Playing on an unloaded profile would later overwrite their
-- real save, so failing closed (kick, retry later) is the correct behaviour.
function DataService.load(player: Player): Economy.Profile?
	for attempt = 1, CLAIM_ATTEMPTS do
		local status = "error"
		local ok, record = withRetries(function()
			return store:UpdateAsync(key(player), function(current)
				local nextRecord, s = SessionLock.claim(current, jobId, os.time())
				status = s
				return nextRecord
			end)
		end, 3)
		if ok and status ~= "locked" then
			local data = if type(record) == "table" then (record :: any).data else nil
			local profile = Economy.normalize(Config, data, os.time())
			profiles[player] = profile
			if not player.Parent then
				-- They left while we were claiming: give the lock straight back,
				-- or their next join would wait out the stale-lock timeout.
				DataService.release(player)
				return nil
			end
			return profile
		end
		if not player.Parent then
			return nil
		end
		if attempt < CLAIM_ATTEMPTS then
			task.wait(CLAIM_WAIT)
		end
	end
	player:Kick("Your save is still in use by another server. Please rejoin in a minute.")
	return nil
end

function DataService.get(player: Player): Economy.Profile?
	return profiles[player]
end

-- Durable save. Returns true only when the write landed with our lock.
function DataService.save(player: Player, release: boolean?): boolean
	local profile = profiles[player]
	if not profile then
		return false
	end
	if saving[player] and not release then
		return false
	end
	saving[player] = true
	profile.lastSeen = os.time()
	local status = "error"
	local ok = withRetries(function()
		return store:UpdateAsync(key(player), function(current)
			local nextRecord, s = SessionLock.save(current, jobId, profile, os.time(), release == true)
			status = s
			return nextRecord
		end)
	end, 3)
	saving[player] = nil
	if status == "lost_lock" then
		-- Another server owns this save now; keep nothing from this session.
		warn(("[DataService] %s lost their session lock; dropping local copy"):format(player.Name))
		profiles[player] = nil
		return false
	end
	return ok and (status == "saved" or status == "released")
end

function DataService.release(player: Player)
	DataService.save(player, true)
	profiles[player] = nil
end

function DataService.start()
	task.spawn(function()
		while true do
			task.wait(AUTOSAVE_SECONDS)
			for player in profiles do
				task.spawn(DataService.save, player)
			end
		end
	end)

	game:BindToClose(function()
		local pending = 0
		for player in profiles do
			pending += 1
			task.spawn(function()
				DataService.release(player)
				pending -= 1
			end)
		end
		local deadline = os.clock() + 25
		while pending > 0 and os.clock() < deadline do
			task.wait(0.2)
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		DataService.release(player)
	end)
end

return DataService
