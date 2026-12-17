--!strict
-- Session lifecycle, the income tick, comets, client actions and product
-- grants. The client only ever *asks*; every rule is checked here.

local AnalyticsService = game:GetService("AnalyticsService")
local AdService = game:GetService("AdService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Economy = require(Shared.Economy)
local Capsules = require(Shared.Capsules)
local Songs = require(Shared.Songs)
local Levels = require(Shared.Levels)

local DataService = require(script.Parent.DataService)
local PurchaseService = require(script.Parent.PurchaseService)
local WorldService = require(script.Parent.WorldService)

local GameService = {}

type Session = {
	profile: Economy.Profile,
	plot: WorldService.Plot?,
	actionTimes: { number },
	lastEquippedKey: string,
	lastAdAt: number?,
	combo: number,
	lastCatchAt: number,
	song: { id: string, index: number }?,
	beaconAt: { [string]: number }, -- os.clock() of the last paid beacon per zone
}

local sessions: { [Player]: Session } = {}
local dropZoneComet: (WorldService.Zone) -> ()
local onBeacon: (Player, WorldService.Zone) -> ()
local rng = Random.new()
local serverBoostUntil = 0
local SHOWER_COOLDOWN = 10 * 60
local ACTIONS_PER_SECOND = 8

local remotes = Instance.new("Folder")
remotes.Name = "Remotes"
local actionRemote = Instance.new("RemoteFunction")
actionRemote.Name = "Action"
actionRemote.Parent = remotes
local stateRemote = Instance.new("RemoteEvent")
stateRemote.Name = "State"
stateRemote.Parent = remotes
local toastRemote = Instance.new("RemoteEvent")
toastRemote.Name = "Toast"
toastRemote.Parent = remotes
-- A new Starling gets a reveal card, not a line of text: it is the game's
-- main "something happened" moment.
local revealRemote = Instance.new("RemoteEvent")
revealRemote.Name = "Reveal"
revealRemote.Parent = remotes
-- Floating "+N" where a comet was caught.
local popRemote = Instance.new("RemoteEvent")
popRemote.Name = "Pop"
popRemote.Parent = remotes
-- Big moments the client celebrates (Supernova, level-ups).
local celebrateRemote = Instance.new("RemoteEvent")
celebrateRemote.Name = "Celebrate"
celebrateRemote.Parent = remotes
-- One note of a sky song: pitch, progress and the next target ring.
local noteRemote = Instance.new("RemoteEvent")
noteRemote.Name = "Note"
noteRemote.Parent = remotes

-- Friends in the same server (computed at join, symmetric). IsFriendsWith
-- yields and can fail; a failure just means no bonus for that pair.
local friendsHere: { [Player]: { [Player]: boolean } } = {}

local function recountFriends(player: Player)
	friendsHere[player] = friendsHere[player] or {}
	for _, other in Players:GetPlayers() do
		if other ~= player then
			local ok, isFriend = pcall(player.IsFriendsWith, player, other.UserId)
			if ok and isFriend then
				friendsHere[player][other] = true
				friendsHere[other] = friendsHere[other] or {}
				friendsHere[other][player] = true
			end
		end
	end
end

local function friendCount(player: Player): number
	local n = 0
	for other in friendsHere[player] or {} do
		if other.Parent then
			n += 1
		end
	end
	return n
end

-- Pass perks plus the friends-in-server bonus.
local function perksFor(player: Player): Economy.Perks
	local perks = PurchaseService.perks(player)
	perks.incomeMult *= Economy.friendMult(Config, friendCount(player))
	return perks
end

local function analytics(fn: () -> ())
	-- Analytics must never break gameplay.
	pcall(fn)
end

local function luckFor(player: Player, profile: Economy.Profile): number
	local luck = perksFor(player).luck
	if profile.boosts.luckUntil > os.time() then
		luck *= Config.LUCK.boostProduct
	end
	return luck
end

local function income(player: Player, profile: Economy.Profile): number
	return Economy.incomePerSecond(Config, profile, perksFor(player), os.time(), serverBoostUntil > os.time())
end

local function toast(player: Player, text: string)
	toastRemote:FireClient(player, text)
end

local function pushState(player: Player)
	local session = sessions[player]
	if not session then
		return
	end
	local profile = session.profile
	local perks = perksFor(player)
	local now = os.time()
	local equipped = Economy.equipped(Config, profile, perks)
	local slots = Economy.slots(Config, profile, perks)

	-- Redraw pedestals only when the lineup actually changed.
	local equippedKey = table.concat(equipped, ",") .. "|" .. slots
	if session.plot and equippedKey ~= session.lastEquippedKey then
		session.lastEquippedKey = equippedKey
		WorldService.showStarlings(session.plot, equipped, slots)
	end
	if session.plot then
		WorldService.updateObservatory(session.plot, profile.observatory, profile.rebirths)
	end

	local counts = {}
	for _, species in profile.starlings do
		counts[species] = (counts[species] or 0) + 1
	end

	stateRemote:FireClient(player, {
		stardust = profile.stardust,
		income = income(player, profile),
		observatory = profile.observatory,
		upgradeCost = Economy.upgradeCost(Config, profile.observatory),
		rebirths = profile.rebirths,
		supernovaCost = Economy.supernovaCost(Config, profile.rebirths),
		rebirthMult = Economy.rebirthMult(Config, profile.rebirths + 1),
		starlings = counts,
		inventory = #profile.starlings,
		inventoryCap = Config.INVENTORY_CAP,
		equipped = equipped,
		slots = slots,
		doubleLeft = math.max(0, profile.boosts.doubleUntil - now),
		luckLeft = math.max(0, profile.boosts.luckUntil - now),
		serverBoostLeft = math.max(0, serverBoostUntil - now),
		dailyReady = profile.daily.lastDay ~= now // 86400,
		dailyStreak = profile.daily.streak,
		showerReady = PurchaseService.owns(player, "instantShower") and now - profile.lastShowerAt >= SHOWER_COOLDOWN,
		paidRandomRestricted = PurchaseService.isPaidRandomRestricted(player),
		friends = friendCount(player),
		friendBonus = Economy.friendMult(Config, friendCount(player)),
		plot = if session.plot then session.plot.index else nil,
		marks = profile.sky.marks,
		stamps = Songs.stamps(profile.sky),
		chartReady = (function()
			local n = 0
			for _, row in Songs.chart(Config, profile.sky) do
				if row.claimable then
					n += 1
				end
			end
			return n
		end)(),
		song = if session.song
			then {
				id = session.song.id,
				name = Config.SONGS.list[session.song.id].name,
				index = session.song.index,
				total = #Config.SONGS.list[session.song.id].route,
				target = Config.SONGS.list[session.song.id].route[session.song.index],
			}
			else nil,
		combo = if os.clock() - session.lastCatchAt <= Config.COMET.combo.windowSeconds then session.combo else 0,
		level = profile.level,
		xp = profile.xp,
		xpToNext = Levels.xpToNext(Config, profile.level),
		-- Courses: which are open (launch pads check this) and the next to clear.
		courseOpen = (function()
			local open = {}
			for _, z in Levels.courses(Config) do
				open[z.id] = Levels.isOpen(Config, profile, z.id)
			end
			return open
		end)(),
		nextCourse = (function()
			local z = Levels.nextCourse(Config, profile)
			return if z then { name = z.name, course = z.course } else nil
		end)(),
		zonesCleared = (function()
			local n = 0
			for _ in profile.zones do
				n += 1
			end
			return n
		end)(),
	})
end

local function giveStarling(player: Player, profile: Economy.Profile, species: string, source: string): boolean
	if not Economy.addStarling(Config, profile, species) then
		toast(player, "Your Starling collection is full!")
		return false
	end
	local def = Config.SPECIES[species]
	revealRemote:FireClient(player, { species = species, name = def.name, rarity = def.rarity, income = def.income, color = def.color, source = source })
	return true
end

-- Logs an onboarding funnel step the first time this player reaches it.
local function reachStep(player: Player, profile: Economy.Profile, step: string)
	local index = Economy.reachStep(Config, profile, step)
	if index then
		analytics(function()
			AnalyticsService:LogOnboardingFunnelStepEvent(player, index, step)
		end)
	end
end

local WELCOME_COLOR = Color3.fromRGB(120, 220, 255)

-- Walk speed comes from level (and the Comet Magnet pass on top).
local function applySpeed(player: Player)
	local session = sessions[player]
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if session and humanoid then
		humanoid.WalkSpeed = Levels.walkSpeed(Config, session.profile.level, PurchaseService.owns(player, "cometMagnet"))
	end
end

-- All XP goes through here, so every level-up is paid and celebrated once.
local function grantXp(player: Player, amount: number)
	local session = sessions[player]
	if not session then
		return
	end
	local up = Levels.addXp(Config, session.profile, amount)
	if not up then
		return
	end
	local profile = session.profile
	local payout = math.floor(math.max(income(player, profile), 5) * Config.LEVELS.levelUpSeconds * (up.to - up.from))
	Economy.add(profile, payout)
	applySpeed(player)
	celebrateRemote:FireClient(player, {
		kind = "levelup",
		level = up.to,
		payout = payout,
		speed = Levels.walkSpeed(Config, up.to),
	})
	analytics(function()
		AnalyticsService:LogProgressionEvent(player, "level", Enum.AnalyticsProgressionType.Complete, up.to)
	end)
end

-- Combo: consecutive catches inside the window stack a bonus.
local function registerCatch(s: Session): number
	local now = os.clock()
	s.combo = if now - s.lastCatchAt <= Config.COMET.combo.windowSeconds then s.combo + 1 else 1
	s.lastCatchAt = now
	return s.combo
end

-- `gift` makes every comet in this drop carry that Starling (welcome comet).
local function dropCometsFor(player: Player, count: number, gift: string?)
	local session = sessions[player]
	if not session or not session.plot then
		return
	end
	local magnet = PurchaseService.owns(player, "cometMagnet")
	for _ = 1, count do
		local golden = gift == nil and rng:NextNumber() < Config.COMET.golden.chance
		WorldService.dropComet(session.plot, magnet, function(collector, position, wasGolden)
			local s = sessions[collector]
			if not s then
				return
			end
			registerCatch(s)
			local reward = Economy.cometReward(Config, income(collector, s.profile), wasGolden, s.combo)
			Economy.add(s.profile, reward)
			grantXp(collector, Levels.cometXp(Config, "home", wasGolden))
			popRemote:FireClient(collector, { amount = reward, position = position, golden = wasGolden, combo = s.combo })
			reachStep(collector, s.profile, "first_comet")
			if gift then
				if giveStarling(collector, s.profile, gift, "your welcome comet") then
					reachStep(collector, s.profile, "welcome_gift")
				end
			elseif rng:NextNumber() < Config.COMET.starlingChance * (if wasGolden then 3 else 1) then
				giveStarling(collector, s.profile, Capsules.roll(Config, "dusk", 1, rng:NextNumber()), if wasGolden then "a golden comet" else "a comet")
			end
			analytics(function()
				AnalyticsService:LogEconomyEvent(collector, Enum.AnalyticsEconomyFlowType.Source, Config.CURRENCY, reward, s.profile.stardust, Enum.AnalyticsEconomyTransactionType.Gameplay.Name, if wasGolden then "golden_comet" else "comet")
			end)
			pushState(collector)
		end, if gift then WELCOME_COLOR else nil, golden)
		task.wait(0.15)
	end
end

-- Galaxy zones ----------------------------------------------------------------

local function canCatchIn(zone: WorldService.Zone): (Player) -> boolean
	return function(player)
		local s = sessions[player]
		return s ~= nil and Levels.isOpen(Config, s.profile, zone.def.id)
	end
end

function dropZoneComet(zone: WorldService.Zone)
	local golden = rng:NextNumber() < Config.COMET.golden.chance
	WorldService.dropZoneComet(zone, canCatchIn(zone), function(collector, position, wasGolden)
		local s = sessions[collector]
		if not s then
			return
		end
		registerCatch(s)
		local reward = Economy.cometReward(Config, income(collector, s.profile), wasGolden, s.combo) * zone.def.reward
		Economy.add(s.profile, reward)
		popRemote:FireClient(collector, { amount = reward, position = position, golden = wasGolden, combo = s.combo })
		grantXp(collector, Levels.cometXp(Config, zone.def.id, wasGolden))
		if rng:NextNumber() < Config.COMET.starlingChance * (if wasGolden then 3 else 1) then
			giveStarling(collector, s.profile, Capsules.roll(Config, "dusk", 1, rng:NextNumber()), "a " .. zone.def.name .. " comet")
		end
		analytics(function()
			AnalyticsService:LogEconomyEvent(collector, Enum.AnalyticsEconomyFlowType.Source, Config.CURRENCY, reward, s.profile.stardust, Enum.AnalyticsEconomyTransactionType.Gameplay.Name, "zone_comet_" .. zone.def.id)
		end)
		pushState(collector)
	end, golden)
end

function onBeacon(player: Player, zone: WorldService.Zone)
	local session = sessions[player]
	if not session or not Levels.isOpen(Config, session.profile, zone.def.id) then
		return
	end
	local id = zone.def.id
	local last = session.beaconAt[id]
	if last and os.clock() - last < Config.LEVELS.beaconCooldown then
		return
	end
	session.beaconAt[id] = os.clock()
	local stardust, xp, first = Levels.beaconReward(Config, session.profile, id, income(player, session.profile))
	session.profile.zones[id] = true
	Economy.add(session.profile, stardust)
	local opened = if first then Levels.opens(Config, id) else nil
	celebrateRemote:FireClient(player, {
		kind = "beacon",
		zone = zone.def.name,
		course = zone.def.course,
		stardust = stardust,
		xp = xp,
		first = first,
		opened = if opened then { name = opened.name, course = opened.course } else nil,
	})
	grantXp(player, xp)
	analytics(function()
		AnalyticsService:LogProgressionEvent(player, "zone_" .. id, Enum.AnalyticsProgressionType.Complete, 1)
	end)
	pushState(player)
end

-- Client actions -----------------------------------------------------------

local actions: { [string]: (Player, Session, any) -> (boolean, any) } = {}

function actions.buyUpgrade(player, session)
	local cost = Economy.upgradeCost(Config, session.profile.observatory)
	local ok, err = Economy.buyUpgrade(Config, session.profile)
	if ok then
		celebrateRemote:FireClient(player, { kind = "upgrade", level = session.profile.observatory })
		reachStep(player, session.profile, "first_upgrade")
		analytics(function()
			AnalyticsService:LogEconomyEvent(player, Enum.AnalyticsEconomyFlowType.Sink, Config.CURRENCY, cost, session.profile.stardust, Enum.AnalyticsEconomyTransactionType.Shop.Name, "observatory_" .. session.profile.observatory)
		end)
	end
	return ok, err
end

function actions.openCapsule(player, session, capsuleId)
	local capsule = Config.CAPSULES[capsuleId]
	if type(capsuleId) ~= "string" or not capsule or capsule.currency ~= "Stardust" then
		return false, "BAD_CAPSULE"
	end
	-- Stardust can be bought with Robux, so a Stardust capsule is a paid
	-- random item too: refused wherever they are restricted, and when the
	-- policy lookup failed. The Star Chart is the guaranteed route there.
	if PurchaseService.isPaidRandomRestricted(player) then
		return false, "RESTRICTED_REGION"
	end
	if #session.profile.starlings >= Config.INVENTORY_CAP then
		return false, "INVENTORY_FULL"
	end
	if not Economy.spend(session.profile, capsule.cost) then
		return false, "NOT_ENOUGH"
	end
	local species = Capsules.roll(Config, capsuleId, luckFor(player, session.profile), rng:NextNumber())
	giveStarling(player, session.profile, species, capsule.name)
	reachStep(player, session.profile, "first_capsule")
	analytics(function()
		AnalyticsService:LogEconomyEvent(player, Enum.AnalyticsEconomyFlowType.Sink, Config.CURRENCY, capsule.cost, session.profile.stardust, Enum.AnalyticsEconomyTransactionType.Shop.Name, capsuleId)
	end)
	return true, species
end

function actions.supernova(player, session)
	local ok, err = Economy.supernova(Config, session.profile)
	if ok then
		celebrateRemote:FireClient(player, { kind = "supernova", mult = Economy.rebirthMult(Config, session.profile.rebirths), rebirths = session.profile.rebirths })
		reachStep(player, session.profile, "first_supernova")
		analytics(function()
			AnalyticsService:LogCustomEvent(player, "supernova", session.profile.rebirths)
		end)
	end
	return ok, err
end

function actions.claimDaily(player, session)
	local reward, err = Economy.claimDaily(Config, session.profile, income(player, session.profile), os.time())
	if reward then
		toast(player, ("Day %d streak: +%d %s"):format(session.profile.daily.streak, reward, Config.CURRENCY))
	end
	return reward ~= nil, err
end

function actions.callShower(player, session)
	if not PurchaseService.owns(player, "instantShower") then
		return false, "NOT_OWNED"
	end
	if os.time() - session.profile.lastShowerAt < SHOWER_COOLDOWN then
		return false, "COOLDOWN"
	end
	session.profile.lastShowerAt = os.time()
	task.spawn(dropCometsFor, player, 10)
	return true, nil
end

-- Back to your own island from anywhere (also the fix for "I'm lost").
function actions.goHome(player, session)
	local character = player.Character
	if not session.plot or not character then
		return false, "NO_PLOT"
	end
	character:PivotTo(session.plot.spawnCFrame)
	return true, nil
end

-- Sky songs -------------------------------------------------------------------

local function songRoute(id: string): { string }
	return Config.SONGS.list[id].route
end

local function startSong(player: Player, session: Session, id: string): (boolean, string?)
	if not session.plot then
		return false, "NO_PLOT"
	end
	if not Config.SONGS.list[id] then
		return false, "UNKNOWN"
	end
	if not Songs.isUnlocked(Config, session.profile.sky, id) then
		return false, "SONG_LOCKED"
	end
	session.song = { id = id, index = 1 }
	WorldService.clearSongLines(session.plot)
	WorldService.showRoute(session.plot, songRoute(id), 1)
	WorldService.setPostText(session.plot, ("♪ %s  0/%d"):format(Config.SONGS.list[id].name, #songRoute(id)))
	analytics(function()
		AnalyticsService:LogCustomEvent(player, "song_start", 1, { [Enum.AnalyticsCustomFieldKeys.CustomField01.Name] = id })
	end)
	pushState(player)
	return true, nil
end

local function stopSong(session: Session)
	session.song = nil
	if session.plot then
		WorldService.clearSongLines(session.plot)
		WorldService.showRoute(session.plot, nil, 1)
		WorldService.setPostText(session.plot, "Sky Songs")
	end
end

local function onMarker(player: Player, plot: WorldService.Plot, letter: string)
	local session = sessions[player]
	if not session or session.plot ~= plot or not session.song then
		return
	end
	local song = session.song
	local route = songRoute(song.id)
	if route[song.index] ~= letter then
		return -- only the expected ring counts; wrong rings never advance
	end
	local semis = Config.ROUTE.markers[letter][3]
	if song.index > 1 then
		WorldService.drawSongLine(plot, route[song.index - 1], letter)
	end
	song.index += 1
	local done = song.index > #route
	noteRemote:FireClient(player, { letter = letter, semitones = semis, index = song.index - 1, total = #route, done = done, next = route[song.index] })
	if not done then
		WorldService.showRoute(plot, route, song.index)
		WorldService.setPostText(plot, ("♪ %s  %d/%d"):format(Config.SONGS.list[song.id].name, song.index - 1, #route))
		pushState(player)
		return
	end

	local result = Songs.complete(Config, session.profile.sky, song.id, os.time() // 86400)
	if result.firstClear then
		grantXp(player, Config.LEVELS.songXp)
	elseif result.marksGained > 0 then
		grantXp(player, Config.LEVELS.practiceXp)
	end
	WorldService.showWhale(plot, Songs.whalePoints(Config, session.profile.sky))
	celebrateRemote:FireClient(player, {
		kind = "song",
		name = Config.SONGS.list[song.id].name,
		route = (function()
			local notes = {}
			for _, l in route do
				table.insert(notes, Config.ROUTE.markers[l][3])
			end
			return notes
		end)(),
		firstClear = result.firstClear,
		marksGained = result.marksGained,
		stamps = result.stamps,
		marks = session.profile.sky.marks,
	})
	analytics(function()
		AnalyticsService:LogCustomEvent(player, "song_finish", 1, { [Enum.AnalyticsCustomFieldKeys.CustomField01.Name] = song.id })
	end)
	task.delay(1.5, function()
		if session.song == song then
			stopSong(session)
			pushState(player)
		end
	end)
	pushState(player)
end

local function onPost(player: Player)
	local session = sessions[player]
	if not session then
		return
	end
	startSong(player, session, Songs.suggested(Config, session.profile.sky))
end

function actions.startSong(player, session, id)
	if type(id) ~= "string" then
		return false, "UNKNOWN"
	end
	return startSong(player, session, id)
end

function actions.leaveSong(_player, session)
	stopSong(session)
	return true, nil
end

function actions.getSky(_player, session)
	local sky = session.profile.sky
	local counts = {}
	for _, species in session.profile.starlings do
		counts[species] = (counts[species] or 0) + 1
	end
	local index = {}
	for _, row in Config.CHART do
		local def = Config.SPECIES[row.species]
		table.insert(index, {
			species = row.species,
			seen = sky.index[row.species] == true,
			name = if sky.index[row.species] then def.name else "???",
			rarity = def.rarity,
			income = def.income,
			owned = counts[row.species] or 0,
			color = def.color,
		})
	end
	local chart = Songs.chart(Config, sky)
	for _, row in chart do
		row.name = Config.SPECIES[row.species].name
		row.rarity = Config.SPECIES[row.species].rarity
	end
	return true, { songs = Songs.list(Config, sky), chart = chart, index = index, marks = sky.marks, stamps = Songs.stamps(sky) }
end

function actions.claimChart(player, session, species)
	if type(species) ~= "string" then
		return false, "UNKNOWN"
	end
	if #session.profile.starlings >= Config.INVENTORY_CAP then
		return false, "INVENTORY_FULL" -- checked first so a full inventory never burns a claim
	end
	local got, why = Songs.claim(Config, session.profile.sky, species)
	if not got then
		return false, why
	end
	giveStarling(player, session.profile, got, "the Star Chart")
	analytics(function()
		AnalyticsService:LogCustomEvent(player, "chart_claim", 1, { [Enum.AnalyticsCustomFieldKeys.CustomField01.Name] = got })
	end)
	return true, got
end

function actions.getOdds(player, session, capsuleId)
	if type(capsuleId) ~= "string" or not Config.CAPSULES[capsuleId] then
		return false, "BAD_CAPSULE"
	end
	local list = {}
	for _, o in Capsules.odds(Config, capsuleId, luckFor(player, session.profile)) do
		local def = Config.SPECIES[o.species]
		table.insert(list, { name = def.name, rarity = def.rarity, income = def.income, chance = Capsules.formatChance(o.chance) })
	end
	return true, list
end

function actions.getCatalog(player, session)
	local catalog = PurchaseService.catalog(player)
	local reward = Config.PRODUCTS[Config.ADS.rewardedProduct]
	local remaining = if session.lastAdAt then math.max(0, Config.ADS.cooldownSeconds - (os.time() - session.lastAdAt)) else 0
	catalog.ad = { live = reward ~= nil and reward.id ~= 0, cooldown = remaining, label = reward and reward.label or "" }
	return true, catalog
end

-- Rewarded video: the reward is a developer product, so it arrives through
-- ProcessReceipt and the same idempotent receipt path as a purchase.
function actions.watchAd(player, session)
	local reward = Config.PRODUCTS[Config.ADS.rewardedProduct]
	if not reward or reward.id == 0 then
		return false, "NOT_LIVE"
	end
	local now = os.time()
	if session.lastAdAt and now - session.lastAdAt < Config.ADS.cooldownSeconds then
		return false, "AD_COOLDOWN"
	end
	session.lastAdAt = now -- set before the ad yields, so a double tap cannot start two
	local ok, result = pcall(function()
		local adReward = AdService:CreateAdRewardFromDevProductId(reward.id)
		return AdService:ShowRewardedVideoAdAsync(player, adReward)
	end)
	if not ok or result ~= Enum.ShowAdResult.ShowCompleted then
		session.lastAdAt = nil -- not watched to the end: no reward, no cooldown
		return false, "AD_NOT_SHOWN"
	end
	return true, nil
end

function actions.buyPass(player, _, passKey)
	if type(passKey) ~= "string" then
		return false, "UNKNOWN"
	end
	return PurchaseService.promptPass(player, passKey)
end

function actions.buyProduct(player, session, productKey)
	if type(productKey) ~= "string" then
		return false, "UNKNOWN"
	end
	local product = Config.PRODUCTS[productKey]
	if product and product.kind == "capsule" and #session.profile.starlings >= Config.INVENTORY_CAP then
		return false, "INVENTORY_FULL" -- never take Robux for a Starling we cannot store
	end
	return PurchaseService.promptProduct(player, productKey)
end

function actions.finishTutorial(player, session)
	session.profile.tutorialDone = true
	reachStep(player, session.profile, "tutorial_done")
	return true, nil
end

actionRemote.OnServerInvoke = function(player: Player, name: any, arg: any)
	local session = sessions[player]
	if not session or type(name) ~= "string" or not actions[name] then
		return false, "BAD_REQUEST"
	end
	-- Rate limit: a sliding one-second window.
	local now = os.clock()
	local times = session.actionTimes
	while #times > 0 and now - times[1] > 1 do
		table.remove(times, 1)
	end
	if #times >= ACTIONS_PER_SECOND then
		return false, "SLOW_DOWN"
	end
	table.insert(times, now)

	local ok, result, detail = pcall(actions[name], player, session, arg)
	if not ok then
		warn(("[GameService] action %s failed: %s"):format(name, tostring(result)))
		return false, "ERROR"
	end
	pushState(player)
	return result, detail
end

-- Product grants (called from PurchaseService inside an idempotent receipt) --

local function currentIncome(player: Player, profile: Economy.Profile): number
	return Economy.incomePerSecond(Config, profile, PurchaseService.perks(player), os.time(), false)
end

local grantHandlers = {
	stardustSeconds = function(player, profile, product)
		local amount = Economy.stardustPack(Config, currentIncome(player, profile), product.value)
		Economy.add(profile, amount)
		toast(player, ("+%d %s"):format(amount, Config.CURRENCY))
		return true
	end,
	capsule = function(player, profile, product)
		local species = Capsules.roll(Config, product.value, luckFor(player, profile), rng:NextNumber())
		return giveStarling(player, profile, species, Config.CAPSULES[product.value].name)
	end,
	luckBoost = function(_, profile, product)
		profile.boosts.luckUntil = math.max(os.time(), profile.boosts.luckUntil) + product.value
		return true
	end,
	doubleBoost = function(_, profile, product)
		profile.boosts.doubleUntil = math.max(os.time(), profile.boosts.doubleUntil) + product.value
		return true
	end,
	serverShower = function(player, _, product)
		serverBoostUntil = math.max(os.time(), serverBoostUntil) + product.value
		for _, other in Players:GetPlayers() do
			toast(other, ("%s started a Meteor Shower: 2x Stardust for everyone!"):format(player.DisplayName))
		end
		return true
	end,
	shower = function(player, _, product)
		task.spawn(dropCometsFor, player, product.value)
		return true
	end,
	["pass:starter"] = function(player, profile)
		if profile.passGrants.starterPack then
			return true
		end
		profile.passGrants.starterPack = true
		Economy.add(profile, 2500)
		giveStarling(player, profile, "driftwing", "the Starter Pack")
		return true
	end,
	["pass:magnet"] = function(player)
		applySpeed(player)
		return true
	end,
}

-- Lifecycle ------------------------------------------------------------------

local function onCharacter(player: Player, character: Model)
	local session = sessions[player]
	if session and session.plot then
		character:PivotTo(session.plot.spawnCFrame)
	end
	character:WaitForChild("Humanoid")
	applySpeed(player)
end

local function onPlayerAdded(player: Player)
	PurchaseService.onPlayerAdded(player)
	local profile = DataService.load(player)
	if not profile or not player.Parent then
		return
	end
	reachStep(player, profile, "joined")
	local firstSession = Economy.isFirstSession(profile)

	local session: Session = { profile = profile, plot = WorldService.claim(player), actionTimes = {}, lastEquippedKey = "", combo = 0, lastCatchAt = 0, song = nil, beaconAt = {} }
	sessions[player] = session
	if session.plot then
		-- The client's fall rescue returns the player here.
		player:SetAttribute("HomeSpawn", session.plot.spawnCFrame)
	end

	-- One-time pass items bought outside the game (website, another server).
	if PurchaseService.owns(player, "starterPack") then
		grantHandlers["pass:starter"](player, profile, Config.PASSES.starterPack)
	end

	local away = Economy.offlineEarnings(Config, profile, PurchaseService.perks(player), os.time())
	if away > 0 then
		Economy.add(profile, away)
		task.delay(3, toast, player, ("Your Starlings earned %d %s while you were away."):format(away, Config.CURRENCY))
	end
	profile.lastSeen = os.time()

	player.CharacterAdded:Connect(function(character)
		onCharacter(player, character)
	end)
	if player.Character then
		onCharacter(player, player.Character)
	end
	if session.plot then
		WorldService.showWhale(session.plot, Songs.whalePoints(Config, profile.sky))
	end
	if not session.plot then
		toast(player, "This server's observatories are all taken. You can still collect in a friend's server!")
	end

	-- Friends bonus applies both ways, so refresh everyone it touches.
	recountFriends(player)
	for other in friendsHere[player] or {} do
		if friendCount(other) <= Config.FRIENDS.maxFriends then
			toast(other, ("%s joined: +%d%% Stardust for playing together!"):format(player.DisplayName, math.floor(Config.FRIENDS.perFriend * 100)))
		end
		pushState(other)
	end
	if friendCount(player) > 0 then
		task.delay(4, toast, player, ("%d friend(s) here: +%d%% Stardust!"):format(friendCount(player), math.floor((Economy.friendMult(Config, friendCount(player)) - 1) * 100 + 0.5)))
	end

	-- First session: a guaranteed, unmissable welcome comet a few seconds in,
	-- carrying a Driftwing (5x their starting Glimmer). The first reward lands
	-- inside the first minute and is a real one.
	if firstSession then
		task.delay(3, dropCometsFor, player, 1, "driftwing")
	end
	pushState(player)
end

local function onPlayerRemoving(player: Player)
	local session = sessions[player]
	if session and session.plot then
		session.song = nil
		WorldService.release(session.plot)
	end
	sessions[player] = nil
	for other in friendsHere[player] or {} do
		if friendsHere[other] then
			friendsHere[other][player] = nil
			pushState(other)
		end
	end
	friendsHere[player] = nil
end

function GameService.start()
	remotes.Parent = ReplicatedStorage
	PurchaseService.setGrantHandlers(grantHandlers, pushState)
	WorldService.setRouteHandlers(onMarker, onPost)

	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end

	-- Galaxy zones: comets (and meteors) fall only while someone is there.
	WorldService.setZoneHandlers(onBeacon)
	for _, zone in WorldService.getZones() do
		task.spawn(function()
			while true do
				task.wait(zone.def.cometSeconds)
				local present, eligible = false, false
				for player, session in sessions do
					local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
					if root and WorldService.inZone(zone, root.Position) then
						present = true
						eligible = eligible or Levels.isOpen(Config, session.profile, zone.def.id)
					end
				end
				if eligible then
					dropZoneComet(zone)
				end
				if present and zone.def.meteors and rng:NextNumber() < 0.8 then
					WorldService.dropMeteor(zone)
				end
			end
		end)
	end

	-- Income tick: once a second for everyone.
	task.spawn(function()
		while true do
			task.wait(1)
			for player, session in sessions do
				Economy.add(session.profile, income(player, session.profile))
				pushState(player)
			end
		end
	end)

	-- Comets: one per claimed plot every interval.
	task.spawn(function()
		while true do
			task.wait(Config.COMET.intervalSeconds)
			for player in sessions do
				task.spawn(dropCometsFor, player, 1)
			end
		end
	end)
end

return GameService
