--!strict
-- Comet Catchers: every tunable number in one place.
--
-- Store prices come from the 2026-12-01 Simulation/Tycoon blueprint (median
-- of what that genre's top earners charge for the same kind of item, rounded
-- to a store price). Ids here stay 0: the live ids come from StoreIds.luau,
-- which the publisher regenerates from the live store before every build.
-- PurchaseService refuses to sell an id of 0.
--
-- Pure data: no Roblox API calls, so Lune tests require it directly.

local Config = {}

Config.CURRENCY = "Stardust"
Config.DATA_VERSION = 1
Config.DATASTORE_NAME = "CometCatchers_Profiles_v1"

-- Economy ---------------------------------------------------------------
Config.BASE_SLOTS = 3 -- pedestals a new player has
Config.REBIRTH_SLOT_BONUS_MAX = 3 -- +1 pedestal per Supernova, up to this
Config.INVENTORY_CAP = 150

Config.OBSERVATORY = {
	baseCost = 50,
	costGrowth = 1.55,
	multPerLevel = 0.25, -- income × (1 + 0.25 × level)
	maxLevel = 60,
}

-- Chosen by tools/sweep against the greedy-player simulation: first Supernova
-- ~15 min free / ~8 min with 2x, second ~70 min later. Starlings survive a
-- Supernova, so income snowballs; a gentle cost curve (2.5–4x) let the second
-- arrive in under 5 minutes and solved the game in one sitting.
Config.SUPERNOVA = {
	baseCost = 600000,
	costGrowth = 20,
	multPerRebirth = 0.5, -- income × (1 + 0.5 × rebirths)
}

Config.OFFLINE = {
	maxSeconds = 8 * 60 * 60,
	rate = 0.5, -- share of income earned while away
}

Config.COMET = {
	-- Frequent, small comets: there is always something on the island to run
	-- to. incomeSeconds chosen with golden comets and combos in the balance
	-- sim (first Supernova ~11 min free, ~7 min with 2x).
	intervalSeconds = 4, -- one comet lands on each claimed plot this often
	incomeSeconds = 4, -- a comet is worth this many seconds of income…
	minReward = 5, -- …but never less than this
	starlingChance = 0.04, -- chance a comet carries a Starling (rolled on the Dusk table)
	despawnSeconds = 24,
	maxActive = 10, -- comets lying on one plot at once
	golden = { chance = 0.06, multiplier = 5 }, -- rare, bigger, louder
	-- Catching comets back to back builds a combo: +10% per catch, up to +100%.
	-- Missing the window resets it, so it rewards moving, not idling.
	combo = { windowSeconds = 6, step = 0.1, maxBonus = 1 },
}

-- Movement: faster than the Roblox default (16) because the islands are big
-- and running to comets is the minute-to-minute action. Double jump and
-- launch pads are client-side feel; they grant nothing.
Config.MOVEMENT = {
	walkSpeed = 24,
	magnetWalkSpeed = 34, -- Comet Magnet pass: keeps its +40% promise (24 × 1.4)
	doubleJumpPower = 55,
	launchSeconds = 2.2, -- flight time hub ⇄ island on a launch pad
}

-- Rank: catching comets, clearing courses and playing sky songs give XP.
-- Every rank makes you faster and jump higher (players see "Rank"; courses
-- are the "Levels"). Rules in Levels.luau; pacing pinned by
-- tests/levels.spec.luau.
Config.LEVELS = {
	maxLevel = 50,
	xpBase = 40, -- XP from level n to n+1 = xpBase * n ^ xpGrowth
	xpGrowth = 2.2, -- tools/levels-sweep: ~6 min to zone 2, ~2 h to zone 4, ~8 h to max
	speedPerLevel = 0.6, -- walk speed + this per level above 1…
	maxWalkSpeed = 52, -- …up to this
	jumpPerLevel = 0.5, -- double jump power + this per level above 1
	levelUpSeconds = 30, -- a level-up pays this many seconds of income
	songXp = 120, -- first clear of a sky song
	practiceXp = 30, -- a practice replay that earned a mark
	beaconCooldown = 30, -- seconds before the same zone's beacon pays again
}

-- The galaxy: six courses ("Level 1" to "Level 6") heading out from the hub.
-- Level 1 is open from the start; reaching a course's beacon opens the next.
-- Every hop is jumpable at the starting walk speed, so no course is walled
-- off by grinding: difficulty comes from smaller platforms, sliding and
-- fading platforms and meteors. Rank (XP) makes you faster, which makes every
-- course easier and quicker, and higher courses pay more, so they are worth
-- grinding. Zone 1 ("home") is your own island, not a course.
Config.ZONES = {
	{ id = "home", name = "Home Orbit", reward = 1, xp = 10 },
	{
		id = "steps", course = 1, name = "Starlight Steps", reward = 2, xp = 15,
		distance = 250, height = 25, platforms = 7, gap = 5, platformSize = 24,
		moving = 0, fading = 0, meteors = false,
		cometSeconds = 2.5, despawnSeconds = 18, beaconXp = 100, beaconSeconds = 60,
		color = { 140, 220, 255 },
	},
	{
		id = "nebula", course = 2, name = "Nebula Reef", reward = 4, xp = 20,
		distance = 350, height = 40, platforms = 9, gap = 7, platformSize = 20,
		moving = 0, fading = 0, meteors = false,
		cometSeconds = 2.4, despawnSeconds = 16, beaconXp = 180, beaconSeconds = 90,
		color = { 200, 120, 255 },
	},
	{
		id = "belt", course = 3, name = "Asteroid Belt", reward = 7, xp = 30,
		distance = 460, height = 60, platforms = 10, gap = 8, platformSize = 18,
		moving = 0.45, fading = 0, meteors = false,
		cometSeconds = 2.2, despawnSeconds = 14, beaconXp = 320, beaconSeconds = 150,
		color = { 255, 170, 90 },
	},
	{
		id = "tail", course = 4, name = "Comet Tail", reward = 12, xp = 45,
		distance = 580, height = 85, platforms = 11, gap = 9, platformSize = 16,
		moving = 0.15, fading = 0.4, meteors = false,
		cometSeconds = 2.1, despawnSeconds = 12, beaconXp = 600, beaconSeconds = 240,
		color = { 120, 255, 180 },
	},
	{
		id = "pulsar", course = 5, name = "Pulsar Rift", reward = 20, xp = 65,
		distance = 710, height = 110, platforms = 12, gap = 10, platformSize = 15,
		moving = 0.25, fading = 0.3, meteors = true,
		cometSeconds = 2, despawnSeconds = 11, beaconXp = 1200, beaconSeconds = 330,
		color = { 90, 220, 255 },
	},
	{
		id = "horizon", course = 6, name = "Event Horizon", reward = 35, xp = 100,
		distance = 850, height = 140, platforms = 14, gap = 11, platformSize = 13,
		moving = 0.3, fading = 0.35, meteors = true,
		cometSeconds = 1.8, despawnSeconds = 9, beaconXp = 2500, beaconSeconds = 450,
		color = { 255, 90, 140 },
	},
}

-- Sky songs (pure rules in Songs.luau). Six route markers sit on every
-- island around ROUTE.center (island-local studs); a song is an ordered walk
-- through them. Pitches are semitones above D4. Songs grant stamps and marks,
-- never Stardust.
Config.ROUTE = {
	center = { 10, -12 }, -- x, z on the island, clear of pedestals and spawn
	markers = {
		A = { -9, 6, 0 }, -- x, z, semitones (D4)
		B = { 0, 10, 3 }, -- F4
		C = { 9, 6, 5 }, -- G4
		D = { 9, -6, 7 }, -- A4
		E = { 0, -10, 10 }, -- C5
		F = { -9, -6, 12 }, -- D5
	},
	ringRadius = 3,
}

Config.SONGS = {
	order = { "ripple", "spark", "bell", "mast", "wake", "crossing" },
	list = {
		ripple = { name = "Ripple", route = { "A", "B", "C" }, hint = "gentle turns" },
		spark = { name = "Spark", route = { "A", "E", "C" }, hint = "zigzags" },
		bell = { name = "Bell", route = { "A", "B", "D", "E" }, requires = { any = { "ripple", "spark" } }, hint = "clear Ripple or Spark" },
		mast = { name = "Mast", route = { "F", "A", "B", "C", "D" }, requires = { all = { "bell" } }, hint = "clear Bell" },
		wake = { name = "Wake", route = { "F", "E", "D", "C", "B", "A" }, requires = { all = { "mast", "ripple", "spark" } }, hint = "clear Mast, Ripple and Spark" },
		crossing = { name = "Crossing", route = { "A", "D", "B", "E", "C", "F", "B", "A" }, requires = { all = { "wake" } }, hint = "clear Wake" },
	},
}

-- Guaranteed Star Chart: one free copy of each Starling at these mark totals.
-- Marks come only from first clears and daily practice, never from Robux,
-- Stardust, boosts or ads. Everyone starts with the first row claimed.
Config.CHART = {
	{ species = "glimmer", marks = 1 },
	{ species = "driftwing", marks = 3 },
	{ species = "nebulynx", marks = 6 },
	{ species = "auroraptor", marks = 15 },
	{ species = "quasarkoi", marks = 35 },
	{ species = "celestoad", marks = 60 },
}

-- The sky whale drawn above each island: 12 points on a 10 x 8 grid, two lit
-- per stamp; all six stamps complete it. The last point is the eye.
Config.WHALE = {
	points = { { 0, 4 }, { 2, 7 }, { 6, 8 }, { 8, 6 }, { 10, 8 }, { 9, 4 }, { 10, 1 }, { 8, 3 }, { 5, 0 }, { 2, 1 }, { 0, 4 }, { 2, 5 } },
	height = 32,
	scale = 4, -- studs per grid unit
}

-- Music: original tracks composed for the game (music/compose.py). `theme`
-- is the Roblox audio asset id after upload; 0 means no music yet. Quiet by
-- design: the game is meant to be a calm place to unwind.
Config.MUSIC = {
	theme = 0,
	volume = 0.3,
}

-- Starlings: original creatures. id → definition. -----------------------
Config.SPECIES = {
	glimmer = { name = "Glimmer", rarity = "Common", income = 1, color = { 255, 244, 180 } },
	driftwing = { name = "Driftwing", rarity = "Uncommon", income = 5, color = { 150, 220, 255 } },
	nebulynx = { name = "Nebulynx", rarity = "Rare", income = 22, color = { 180, 120, 255 } },
	auroraptor = { name = "Auroraptor", rarity = "Epic", income = 90, color = { 90, 255, 170 } },
	quasarkoi = { name = "Quasarkoi", rarity = "Legendary", income = 400, color = { 255, 170, 60 } },
	celestoad = { name = "Celestoad", rarity = "Mythic", income = 2000, color = { 255, 80, 160 } },
}

-- Rarity order, most common first. Luck boosts every tier above the first in a capsule.
Config.RARITY_ORDER = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic" }

-- Star Capsules. `weights` are relative; displayed odds are computed from the
-- same table the roll uses (Capsules.odds), so they can never disagree.
Config.CAPSULES = {
	dusk = {
		name = "Dusk Capsule",
		cost = 150,
		currency = "Stardust",
		weights = { glimmer = 70, driftwing = 25, nebulynx = 5 },
	},
	twilight = {
		name = "Twilight Capsule",
		cost = 3000,
		currency = "Stardust",
		weights = { driftwing = 55, nebulynx = 35, auroraptor = 9, quasarkoi = 1 },
	},
	eclipse = {
		name = "Eclipse Capsule",
		cost = 60000,
		currency = "Stardust",
		weights = { nebulynx = 50, auroraptor = 38, quasarkoi = 11, celestoad = 1 },
	},
	-- Bought with Robux → a paid random item: odds shown before purchase, and
	-- refused wherever PolicyService says paid random items are restricted.
	cometcore = {
		name = "Comet Core Capsule",
		currency = "Robux",
		productKey = "cometCoreCapsule",
		weights = { auroraptor = 70, quasarkoi = 27, celestoad = 3 },
	},
}

Config.LUCK = {
	telescopePass = 1.5, -- Lucky Telescope game pass
	boostProduct = 2, -- 15-minute Luck Boost
}

-- Store -----------------------------------------------------------------
-- Game passes: one-time, owned forever. `kind` drives the grant.
Config.PASSES = {
	vip = { id = 0, price = 249, name = "VIP", kind = "incomeMult", value = 1.2, perks = { "+20% Stardust", "VIP chat tag", "75% offline earnings" },
		description = "+20% Stardust forever, a VIP chat tag, and 75% offline earnings instead of 50%." },
	doubleStardust = { id = 0, price = 249, name = "2x Stardust", kind = "incomeMult", value = 2,
		description = "Doubles all Stardust you earn, forever." },
	extraPedestals = { id = 0, price = 299, name = "+3 Pedestals", kind = "slots", value = 3,
		description = "Three more pedestals, so three more Starlings earn for you at once." },
	cometMagnet = { id = 0, price = 189, name = "Comet Magnet", kind = "magnet", value = 1, perks = { "Comets on your plot fly to you", "+40% walk speed" },
		description = "Comets that land on your island fly straight to you, plus 40% faster walking." },
	luckyTelescope = { id = 0, price = 399, name = "Lucky Telescope", kind = "luck", value = 1.5,
		description = "1.5x luck on every capsule, forever. Odds are shown in game before every capsule." },
	auroraTrail = { id = 0, price = 139, name = "Aurora Trail", kind = "cosmetic", value = 1,
		description = "A shimmering aurora trail that follows you everywhere. Cosmetic only." },
	starterPack = { id = 0, price = 199, name = "Starter Pack", kind = "starter", value = 1, perks = { "2,500 Stardust", "A Driftwing" },
		description = "2,500 Stardust and a Driftwing Starling to start strong." },
	instantShower = { id = 0, price = 99, name = "Comet Shower Button", kind = "shower", value = 1, perks = { "Call a 10-comet shower once every 10 minutes" },
		description = "Call a 10-comet shower onto your island once every 10 minutes." },
}

-- Developer products: repeatable purchases. `name` is the store listing and
-- must be unique per experience (the publisher matches live products by it).
Config.PRODUCTS = {
	stardust1 = { id = 0, price = 69, kind = "stardustSeconds", value = 10 * 60, label = "10 minutes of income",
		name = "Stardust Pouch", description = "Stardust equal to 10 minutes of your current income." },
	stardust2 = { id = 0, price = 179, kind = "stardustSeconds", value = 30 * 60, label = "30 minutes of income",
		name = "Stardust Sack", description = "Stardust equal to 30 minutes of your current income." },
	stardust3 = { id = 0, price = 349, kind = "stardustSeconds", value = 75 * 60, label = "75 minutes of income",
		name = "Stardust Crate", description = "Stardust equal to 75 minutes of your current income." },
	stardust4 = { id = 0, price = 899, kind = "stardustSeconds", value = 4 * 60 * 60, label = "4 hours of income",
		name = "Stardust Vault", description = "Stardust equal to 4 hours of your current income." },
	stardust5 = { id = 0, price = 1799, kind = "stardustSeconds", value = 10 * 60 * 60, label = "10 hours of income",
		name = "Stardust Galaxy", description = "Stardust equal to 10 hours of your current income." },
	cometCoreCapsule = { id = 0, price = 249, kind = "capsule", value = "cometcore", label = "Comet Core Capsule", paidRandom = true,
		name = "Comet Core Capsule", description = "One Starling from the Comet Core Capsule. The odds of every Starling are shown in game before you buy." },
	luckBoost = { id = 0, price = 249, kind = "luckBoost", value = 15 * 60, label = "2x Luck for 15 minutes",
		name = "2x Luck (15 min)", description = "Doubles capsule luck for 15 minutes." },
	doubleBoost = { id = 0, price = 189, kind = "doubleBoost", value = 30 * 60, label = "2x Stardust for 30 minutes",
		name = "2x Stardust (30 min)", description = "Doubles your Stardust for 30 minutes." },
	meteorShower = { id = 0, price = 199, kind = "serverShower", value = 10 * 60, label = "2x Stardust for the whole server, 10 minutes",
		name = "Meteor Shower", description = "2x Stardust for everyone in the server for 10 minutes." },
	skipShower = { id = 0, price = 99, kind = "shower", value = 10, label = "Instant 10-comet shower",
		name = "Instant Comet Shower", description = "10 comets crash onto your island right now." },
	-- Also the rewarded-video reward: Roblox requires that reward to be a
	-- product sold in the store, not random, and not a currency grant.
	adBoost = { id = 0, price = 39, kind = "doubleBoost", value = 5 * 60, label = "2x Stardust for 5 minutes",
		name = "2x Stardust (5 min)", description = "Doubles your Stardust for 5 minutes." },
}

-- Rewarded video ads (Roblox AdService). Opt-in only: the player presses a
-- button that says exactly what they get; never a progress gate. Serving is
-- switched on in the Creator Hub and needs 2,000+ monthly visitors.
Config.ADS = {
	rewardedProduct = "adBoost",
	cooldownSeconds = 15 * 60,
}

-- Stardust packs pay out a duration of the buyer's current income (with a
-- floor), so a pack stays worth buying at every stage instead of becoming
-- pocket change after the first Supernova.
Config.STARDUST_PACK_FLOOR_PER_SECOND = 5

-- Playing with friends pays: +10% Stardust per friend in the server, capped.
-- Makes co-play the rational choice (and co-play is a discovery signal).
Config.FRIENDS = {
	perFriend = 0.1,
	maxFriends = 3,
}

-- Onboarding funnel steps, logged once per player (AnalyticsService).
Config.FTUE_STEPS = {
	"joined",
	"welcome_gift",
	"first_comet",
	"first_upgrade",
	"first_capsule",
	"tutorial_done",
	"first_supernova",
}

-- Daily login streak: day N pays N × this many seconds of income (floor 100).
Config.DAILY = {
	incomeSecondsPerDay = 60,
	floor = 100,
	maxStreak = 7,
}

return Config
