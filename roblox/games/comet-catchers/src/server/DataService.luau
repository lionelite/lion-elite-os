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

local IS_STUDIO = RunService:IsStudio()
-- pcall: in Studio with "Enable Studio Access to API Services" off this can
-- throw, and a throw here used to stop the whole server script.
local storeOk, storeOrErr = pcall(function()
	return DataStoreService:GetDataStore(Config.DATASTORE_NAME)
end)
local store: DataStore = if storeOk then storeOrErr else nil :: any
local jobId = if RunService:IsStudio() then "studio-" .. tostring(math.random(1e9)) else game.JobId

local profiles: { [Player]: Economy.Profile } = {}
-- Studio-only profiles used when DataStores are unreachable. They are never
-- written anywhere, so they can never overwrite a real save.
local scratch: { [Player]: boolean } = {}

local function studioScratch(player: Player, why: string): Economy.Profile
	warn(("[DataService] Studio: DataStores unavailable (%s). Playing on a fresh profile that will NOT be saved. Turn on Game Settings > Security > Enable Studio Access to API Services to test saving."):format(why))
	local profile = Economy.normalize(Config, nil, os.time())
	profiles[player] = profile
	scratch[player] = true
	return profile
end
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
	if not store then
		if IS_STUDIO then
			return studioScratch(player, tostring(storeOrErr))
		end
		player:Kick("Saving is unavailable right now. Please rejoin in a minute.")
		return nil
	end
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
		if IS_STUDIO and status ~= "locked" then
			-- Studio without API access: don't make the tester wait a minute
			-- and get kicked; give them an unsaved profile instead.
			return studioScratch(player, tostring(record))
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
	if not profile or scratch[player] then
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
	scratch[player] = nil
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
