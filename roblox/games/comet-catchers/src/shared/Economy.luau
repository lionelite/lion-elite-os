--!strict
-- Pure economy math. No Roblox APIs and no sibling requires: callers pass
-- Config in, so the same file runs in Roblox and under Lune.

export type Profile = {
	version: number,
	stardust: number,
	lifetimeStardust: number,
	observatory: number,
	rebirths: number,
	starlings: { string }, -- species ids
	boosts: { doubleUntil: number, luckUntil: number },
	daily: { lastDay: number, streak: number },
	receipts: { [string]: boolean },
	receiptOrder: { string },
	lastSeen: number,
	tutorialDone: boolean,
	passGrants: { [string]: boolean }, -- one-time pass items already handed out
	lastShowerAt: number,
	ftue: { [string]: boolean }, -- onboarding steps already reached (logged once)
	sky: any, -- sky songs, marks, chart claims and index (rules in Songs.luau)
	level: number, -- player level (rules in Levels.luau)
	xp: number, -- progress inside the current level
	zones: { [string]: boolean }, -- galaxy zone runs cleared at least once
}

export type Perks = {
	incomeMult: number, -- product of owned income passes (VIP, 2x)
	extraSlots: number,
	luck: number,
	vip: boolean,
}

local Economy = {}

function Economy.newProfile(config: any, now: number): Profile
	return {
		version = config.DATA_VERSION,
		stardust = 0,
		lifetimeStardust = 0,
		observatory = 0,
		rebirths = 0,
		starlings = { "glimmer" },
		boosts = { doubleUntil = 0, luckUntil = 0 },
		daily = { lastDay = 0, streak = 0 },
		receipts = {},
		receiptOrder = {},
		lastSeen = now,
		tutorialDone = false,
		passGrants = {},
		lastShowerAt = 0,
		ftue = {},
		sky = {
			cleared = {},
			marks = 0,
			practice = { day = -1, ripple = false, spark = false },
			chart = { glimmer = true },
			index = { glimmer = true },
		},
		level = 1,
		xp = 0,
		zones = {},
	}
end

-- Fill fields added after a profile was first saved. Profiles outlive the
-- code that wrote them; add new fields here, not as scattered `or` defaults.
function Economy.normalize(config: any, raw: any, now: number): Profile
	local fresh = Economy.newProfile(config, now)
	if type(raw) ~= "table" then
		return fresh
	end
	for key, value in fresh :: any do
		if raw[key] == nil then
			raw[key] = value
		end
	end
	for key, value in fresh.boosts :: any do
		if raw.boosts[key] == nil then
			raw.boosts[key] = value
		end
	end
	-- Starling Index backfill: every species already owned counts as seen.
	for _, species in raw.starlings do
		raw.sky.index[species] = true
	end
	raw.version = config.DATA_VERSION
	return raw
end

function Economy.noPerks(): Perks
	return { incomeMult = 1, extraSlots = 0, luck = 1, vip = false }
end

-- Friends-in-server bonus as an income multiplier.
function Economy.friendMult(config: any, friendsInServer: number): number
	return 1 + config.FRIENDS.perFriend * math.clamp(friendsInServer, 0, config.FRIENDS.maxFriends)
end

-- Marks an onboarding step reached. Returns its 1-based index the first time,
-- nil every time after, so the funnel counts each player once per step.
function Economy.reachStep(config: any, profile: Profile, step: string): number?
	if profile.ftue[step] then
		return nil
	end
	for i, name in config.FTUE_STEPS do
		if name == step then
			profile.ftue[step] = true
			return i
		end
	end
	error("unknown onboarding step " .. step)
end

-- A brand-new player: never earned anything and has not had the welcome gift.
function Economy.isFirstSession(profile: Profile): boolean
	return profile.lifetimeStardust == 0 and not profile.ftue.welcome_gift
end

function Economy.slots(config: any, profile: Profile, perks: Perks): number
	return config.BASE_SLOTS + perks.extraSlots + math.min(profile.rebirths, config.REBIRTH_SLOT_BONUS_MAX)
end

-- The Starlings that earn: the best `slots` of them, auto-placed.
function Economy.equipped(config: any, profile: Profile, perks: Perks): { string }
	local list = table.clone(profile.starlings)
	table.sort(list, function(a, b)
		return config.SPECIES[a].income > config.SPECIES[b].income
	end)
	local n = Economy.slots(config, profile, perks)
	local out = {}
	for i = 1, math.min(n, #list) do
		out[i] = list[i]
	end
	return out
end

function Economy.observatoryMult(config: any, level: number): number
	return 1 + config.OBSERVATORY.multPerLevel * level
end

function Economy.rebirthMult(config: any, rebirths: number): number
	return 1 + config.SUPERNOVA.multPerRebirth * rebirths
end

-- Stardust per second. `serverBoost` is the whole-server Meteor Shower.
function Economy.incomePerSecond(config: any, profile: Profile, perks: Perks, now: number, serverBoost: boolean?): number
	local base = 0
	for _, species in Economy.equipped(config, profile, perks) do
		base += config.SPECIES[species].income
	end
	local mult = Economy.observatoryMult(config, profile.observatory)
		* Economy.rebirthMult(config, profile.rebirths)
		* perks.incomeMult
	if profile.boosts.doubleUntil > now then
		mult *= 2
	end
	if serverBoost then
		mult *= 2
	end
	return base * mult
end

function Economy.upgradeCost(config: any, level: number): number?
	if level >= config.OBSERVATORY.maxLevel then
		return nil
	end
	return math.floor(config.OBSERVATORY.baseCost * config.OBSERVATORY.costGrowth ^ level)
end

function Economy.supernovaCost(config: any, rebirths: number): number
	return math.floor(config.SUPERNOVA.baseCost * config.SUPERNOVA.costGrowth ^ rebirths)
end

function Economy.add(profile: Profile, amount: number)
	assert(amount >= 0, "Economy.add takes a non-negative amount")
	profile.stardust += amount
	profile.lifetimeStardust += amount
end

function Economy.spend(profile: Profile, amount: number): boolean
	if amount < 0 or profile.stardust < amount then
		return false
	end
	profile.stardust -= amount
	return true
end

function Economy.buyUpgrade(config: any, profile: Profile): (boolean, string?)
	local cost = Economy.upgradeCost(config, profile.observatory)
	if not cost then
		return false, "MAX_LEVEL"
	end
	if not Economy.spend(profile, cost) then
		return false, "NOT_ENOUGH"
	end
	profile.observatory += 1
	return true, nil
end

-- Supernova: Stardust and the observatory reset; Starlings and the permanent
-- multiplier stay. That trade is the whole loop, so it is pinned by tests.
function Economy.supernova(config: any, profile: Profile): (boolean, string?)
	local cost = Economy.supernovaCost(config, profile.rebirths)
	if profile.stardust < cost then
		return false, "NOT_ENOUGH"
	end
	profile.stardust = 0
	profile.observatory = 0
	profile.rebirths += 1
	return true, nil
end

function Economy.offlineEarnings(config: any, profile: Profile, perks: Perks, now: number): number
	local away = math.clamp(now - profile.lastSeen, 0, config.OFFLINE.maxSeconds)
	local rate = if perks.vip then 0.75 else config.OFFLINE.rate
	-- Boosts do not apply offline: use income without timed boosts.
	local saved = profile.boosts.doubleUntil
	profile.boosts.doubleUntil = 0
	local income = Economy.incomePerSecond(config, profile, perks, now)
	profile.boosts.doubleUntil = saved
	return math.floor(away * income * rate)
end

-- Combo multiplier after `combo` consecutive catches (1 = no bonus).
function Economy.comboMult(config: any, combo: number): number
	local c = config.COMET.combo
	return 1 + math.min(math.max(combo - 1, 0) * c.step, c.maxBonus)
end

function Economy.cometReward(config: any, incomePerSecond: number, golden: boolean?, combo: number?): number
	local base = math.max(config.COMET.minReward, incomePerSecond * config.COMET.incomeSeconds)
	if golden then
		base *= config.COMET.golden.multiplier
	end
	return math.floor(base * Economy.comboMult(config, combo or 1))
end

function Economy.stardustPack(config: any, incomePerSecond: number, seconds: number): number
	return math.floor(math.max(incomePerSecond, config.STARDUST_PACK_FLOOR_PER_SECOND) * seconds)
end

function Economy.addStarling(config: any, profile: Profile, species: string): boolean
	assert(config.SPECIES[species], "unknown species " .. tostring(species))
	if #profile.starlings >= config.INVENTORY_CAP then
		return false
	end
	table.insert(profile.starlings, species)
	if profile.sky then
		profile.sky.index[species] = true
	end
	return true
end

-- Daily streak. Day index is whole UTC days since the epoch.
function Economy.claimDaily(config: any, profile: Profile, incomePerSecond: number, now: number): (number?, string?)
	local today = now // 86400
	if profile.daily.lastDay == today then
		return nil, "ALREADY_CLAIMED"
	end
	if profile.daily.lastDay == today - 1 then
		profile.daily.streak = math.min(profile.daily.streak + 1, config.DAILY.maxStreak)
	else
		profile.daily.streak = 1
	end
	profile.daily.lastDay = today
	local reward = math.max(config.DAILY.floor, math.floor(incomePerSecond * config.DAILY.incomeSecondsPerDay * profile.daily.streak))
	Economy.add(profile, reward)
	return reward, nil
end

return Economy
