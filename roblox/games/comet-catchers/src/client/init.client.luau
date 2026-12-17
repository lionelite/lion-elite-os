--!strict
-- Client UI, built in code (no uploaded images). The client renders state
-- the server pushes and sends requests; it decides nothing.

local AdService = game:GetService("AdService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Format = require(Shared.Format)
local Levels = require(Shared.Levels)

-- The server creates Remotes when GameService starts. Never hang silently:
-- if they are late, say so in Output so the cause is findable.
local remotes = ReplicatedStorage:WaitForChild("Remotes", 15)
if not remotes then
	warn("[CometCatchers] Still waiting for ReplicatedStorage.Remotes: the server failed to start; check the server Output for a [CometCatchers] error.")
	remotes = ReplicatedStorage:WaitForChild("Remotes")
end
local Action = remotes:WaitForChild("Action") :: RemoteFunction
local StateEvent = remotes:WaitForChild("State") :: RemoteEvent
local ToastEvent = remotes:WaitForChild("Toast") :: RemoteEvent
local RevealEvent = remotes:WaitForChild("Reveal") :: RemoteEvent
local PopEvent = remotes:WaitForChild("Pop") :: RemoteEvent
local CelebrateEvent = remotes:WaitForChild("Celebrate") :: RemoteEvent
local NoteEvent = remotes:WaitForChild("Note") :: RemoteEvent

local player = Players.LocalPlayer
local gui = Instance.new("ScreenGui")
gui.Name = "CometCatchersUI"
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = player:WaitForChild("PlayerGui")

local THEME = {
	panel = Color3.fromRGB(24, 26, 48),
	panel2 = Color3.fromRGB(38, 42, 74),
	accent = Color3.fromRGB(255, 205, 90),
	good = Color3.fromRGB(110, 220, 140),
	text = Color3.fromRGB(240, 240, 255),
	muted = Color3.fromRGB(160, 165, 200),
}

local ERRORS = {
	NOT_ENOUGH = "Not enough Stardust yet.",
	MAX_LEVEL = "Observatory is at max level.",
	INVENTORY_FULL = "Your Starling collection is full.",
	ALREADY_CLAIMED = "Come back tomorrow for your next daily reward.",
	NOT_LIVE = "This item isn't on sale yet.",
	RESTRICTED_REGION = "This item isn't available in your region.",
	COOLDOWN = "Your Comet Shower is recharging.",
	AD_COOLDOWN = "Your next free boost is recharging.",
	AD_NOT_SHOWN = "No ad right now. Try again later.",
	SLOW_DOWN = "Slow down a little!",
	SONG_LOCKED = "That song is still locked.",
	NOT_ENOUGH_MARKS = "Earn more marks by playing sky songs.",

}

-- Sound -----------------------------------------------------------------------
-- Built-in engine sounds only (rbxasset://), so nothing is uploaded and every
-- asset stays ours. Pitch is varied so repeated catches don't grate.

local SOUNDS = {
	catch = "rbxasset://sounds/electronicpingshort.wav",
	click = "rbxasset://sounds/clickfast.wav",
	jump = "rbxasset://sounds/action_jump.mp3",
	land = "rbxasset://sounds/action_jump_land.mp3",
}

local function play(name: string, pitch: number?, volume: number?)
	local sound = Instance.new("Sound")
	sound.SoundId = SOUNDS[name]
	sound.Volume = volume or 0.5
	sound.PlaybackSpeed = pitch or 1
	sound.Parent = SoundService
	sound:Play()
	sound.Ended:Once(function()
		sound:Destroy()
	end)
	task.delay(4, function()
		if sound.Parent then
			sound:Destroy()
		end
	end)
end

-- A rising arpeggio for big moments, built from the same ping.
local function fanfare(steps: number, base: number)
	task.spawn(function()
		for i = 0, steps - 1 do
			play("catch", base * (1 + i * 0.19), 0.6)
			task.wait(0.07)
		end
	end)
end

-- A musical note: semitones above D4, on the same built-in tone.
local NOTE_BASE = 0.8
local function note(semitones: number, volume: number?)
	play("catch", NOTE_BASE * 2 ^ (semitones / 12), volume or 0.7)
end

-- Camera juice: a short shake and an FOV punch. Small by default.
local camera = workspace.CurrentCamera
local shakeUntil, shakeStrength = 0, 0
local function shake(strength: number, seconds: number)
	shakeStrength = math.max(shakeStrength, strength)
	shakeUntil = math.max(shakeUntil, os.clock() + seconds)
end
local baseFov = 70
local punchFov, speedFov = 0, 0
local function fovPunch(amount: number)
	if not camera then
		return
	end
	punchFov = math.max(punchFov, amount)
end
-- The camera's FOV has one writer: base + speed rush + decaying punch.
RunService:BindToRenderStep("CometFov", Enum.RenderPriority.Camera.Value + 2, function(dt)
	punchFov *= math.exp(-dt * 7)
	if camera then
		camera.FieldOfView = math.clamp(baseFov + speedFov + punchFov, 40, 110)
	end
end)
RunService:BindToRenderStep("CometShake", Enum.RenderPriority.Camera.Value + 1, function()
	if os.clock() < shakeUntil and camera then
		local s = shakeStrength
		camera.CFrame *= CFrame.Angles(math.rad((math.random() - 0.5) * s), math.rad((math.random() - 0.5) * s), 0)
	else
		shakeStrength = 0
	end
end)

-- Particle burst at a world position (client-only, default particle texture).
local function burst(position: Vector3, color: Color3, count: number, speed: number)
	local anchor = Instance.new("Part")
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Position = position
	anchor.Parent = workspace
	local e = Instance.new("ParticleEmitter")
	e.Color = ColorSequence.new(color, Color3.new(1, 1, 1))
	e.LightEmission = 1
	e.Rate = 0
	e.Lifetime = NumberRange.new(0.5, 1.1)
	e.Speed = NumberRange.new(speed * 0.5, speed)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Acceleration = Vector3.new(0, -20, 0)
	e.Drag = 2
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8), NumberSequenceKeypoint.new(1, 0) })
	e.Transparency = NumberSequence.new(0, 1)
	e.Parent = anchor
	e:Emit(count)
	task.delay(1.5, function()
		anchor:Destroy()
	end)
end

local function characterRoot(): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- Small UI helpers ----------------------------------------------------------

local function corner(parent: Instance, radius: number?)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius or 10)
	c.Parent = parent
end

local function label(parent: Instance, text: string, size: UDim2, pos: UDim2, props: { [string]: any }?): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = size
	l.Position = pos
	l.Text = text
	l.TextColor3 = THEME.text
	l.Font = Enum.Font.GothamBold
	l.TextScaled = true
	l.TextXAlignment = Enum.TextXAlignment.Left
	for k, v in props or {} do
		(l :: any)[k] = v
	end
	l.Parent = parent
	return l
end

local function button(parent: Instance, text: string, size: UDim2, pos: UDim2, color: Color3?): TextButton
	local b = Instance.new("TextButton")
	b.Size = size
	b.Position = pos
	b.BackgroundColor3 = color or THEME.panel2
	b.Text = text
	b.TextColor3 = THEME.text
	b.Font = Enum.Font.GothamBold
	b.TextScaled = true
	b.AutoButtonColor = true
	corner(b, 8)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 6)
	pad.PaddingRight = UDim.new(0, 6)
	pad.PaddingTop = UDim.new(0, 4)
	pad.PaddingBottom = UDim.new(0, 4)
	pad.Parent = b
	-- Every press answers: a click and a quick squash.
	local scale = Instance.new("UIScale")
	scale.Parent = b
	b.Activated:Connect(function()
		play("click", 1 + math.random() * 0.1, 0.35)
		scale.Scale = 0.88
		TweenService:Create(scale, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end)
	b.Parent = parent
	return b
end

-- Pop a GUI object (counter bounce, combo text).
local function bounce(obj: GuiObject, amount: number)
	local scale = obj:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
	scale.Parent = obj
	scale.Scale = 1 + amount
	TweenService:Create(scale, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end

local function panel(name: string, size: UDim2): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromScale(0.5, 0.5)
	f.Size = size
	f.BackgroundColor3 = THEME.panel
	f.Visible = false
	corner(f, 14)
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(560, 520)
	limit.Parent = f
	f.Parent = gui
	label(f, name, UDim2.new(1, -70, 0, 40), UDim2.fromOffset(16, 10), { TextColor3 = THEME.accent })
	local close = button(f, "X", UDim2.fromOffset(40, 40), UDim2.new(1, -50, 0, 10), Color3.fromRGB(180, 70, 90))
	close.Activated:Connect(function()
		f.Visible = false
	end)
	return f
end

local function list(parent: Instance): ScrollingFrame
	local s = Instance.new("ScrollingFrame")
	s.Size = UDim2.new(1, -24, 1, -70)
	s.Position = UDim2.fromOffset(12, 60)
	s.BackgroundTransparency = 1
	s.ScrollBarThickness = 6
	s.AutomaticCanvasSize = Enum.AutomaticSize.Y
	s.CanvasSize = UDim2.new()
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = s
	s.Parent = parent
	return s
end

local function clear(container: Instance)
	for _, child in container:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

-- Toasts -------------------------------------------------------------------

local toastHolder = Instance.new("Frame")
toastHolder.BackgroundTransparency = 1
toastHolder.Size = UDim2.new(0.5, 0, 0.3, 0)
toastHolder.Position = UDim2.fromScale(0.25, 0.12)
toastHolder.Parent = gui
local toastLayout = Instance.new("UIListLayout")
toastLayout.Padding = UDim.new(0, 6)
toastLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
toastLayout.Parent = toastHolder

local function toast(text: string)
	local t = label(toastHolder, text, UDim2.new(1, 0, 0, 34), UDim2.new(), {
		BackgroundTransparency = 0.15,
		BackgroundColor3 = THEME.panel,
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	corner(t, 8)
	task.delay(3.5, function()
		TweenService:Create(t, TweenInfo.new(0.4), { TextTransparency = 1, BackgroundTransparency = 1 }):Play()
		task.wait(0.45)
		t:Destroy()
	end)
end
ToastEvent.OnClientEvent:Connect(toast)

local function request(name: string, arg: any?): (boolean, any)
	local ok, result, detail = pcall(function()
		return Action:InvokeServer(name, arg)
	end)
	if not ok then
		toast("Connection hiccup, try again.")
		return false, nil
	end
	if not result and type(detail) == "string" and ERRORS[detail] then
		toast(ERRORS[detail])
	end
	return result, detail
end

-- HUD ------------------------------------------------------------------------

local hud = Instance.new("Frame")
hud.Size = UDim2.fromOffset(300, 162)
hud.Position = UDim2.fromOffset(12, 12)
hud.BackgroundColor3 = THEME.panel
hud.BackgroundTransparency = 0.1
corner(hud, 12)
hud.Parent = gui
local stardustLabel = label(hud, "0 Stardust", UDim2.new(1, -20, 0, 40), UDim2.fromOffset(12, 8), { TextColor3 = THEME.accent })
local incomeLabel = label(hud, "+0/s", UDim2.new(1, -20, 0, 22), UDim2.fromOffset(12, 50))
local boostLabel = label(hud, "", UDim2.new(1, -20, 0, 16), UDim2.fromOffset(12, 72), { TextColor3 = THEME.good })

-- Always-visible goal: progress to the next Supernova, in exact numbers.
local novaTrack = Instance.new("Frame")
novaTrack.Size = UDim2.new(1, -24, 0, 26)
novaTrack.Position = UDim2.fromOffset(12, 94)
novaTrack.BackgroundColor3 = THEME.panel2
corner(novaTrack, 8)
novaTrack.Parent = hud
local novaFill = Instance.new("Frame")
novaFill.Size = UDim2.fromScale(0, 1)
novaFill.BackgroundColor3 = Color3.fromRGB(170, 100, 255)
corner(novaFill, 8)
novaFill.Parent = novaTrack
local novaText = label(novaTrack, "", UDim2.new(1, -12, 1, -6), UDim2.fromOffset(6, 3), { TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 2 })

-- Level: badge plus XP bar. Levels make you faster and open the galaxy.
local levelBadge = label(hud, "Rank 1", UDim2.fromOffset(58, 26), UDim2.fromOffset(12, 128), {
	TextXAlignment = Enum.TextXAlignment.Center,
	TextColor3 = Color3.fromRGB(20, 20, 40),
	BackgroundTransparency = 0,
	BackgroundColor3 = Color3.fromRGB(120, 230, 255),
	Font = Enum.Font.FredokaOne,
})
corner(levelBadge, 8)
local xpTrack = Instance.new("Frame")
xpTrack.Size = UDim2.new(1, -90, 0, 26)
xpTrack.Position = UDim2.fromOffset(78, 128)
xpTrack.BackgroundColor3 = THEME.panel2
corner(xpTrack, 8)
xpTrack.Parent = hud
local xpFill = Instance.new("Frame")
xpFill.Size = UDim2.fromScale(0, 1)
xpFill.BackgroundColor3 = Color3.fromRGB(120, 230, 255)
corner(xpFill, 8)
xpFill.Parent = xpTrack
local xpText = label(xpTrack, "", UDim2.new(1, -12, 1, -6), UDim2.fromOffset(6, 3), { TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 2 })

local bar = Instance.new("Frame")
bar.BackgroundTransparency = 1
bar.AnchorPoint = Vector2.new(0.5, 1)
bar.Position = UDim2.new(0.5, 0, 1, -12)
bar.Size = UDim2.fromOffset(720, 54)
bar.Parent = gui

-- Phones: shrink the bar so it never reaches the thumbstick (bottom-left) or
-- jump button (bottom-right) zones — at most 55% of the screen width.
local barScale = Instance.new("UIScale")
barScale.Parent = bar
local function fitBar()
	local width = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize.X or 1280
	barScale.Scale = math.min(1, width * 0.55 / 720)
end
fitBar()
if workspace.CurrentCamera then
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fitBar)
end
local barLayout = Instance.new("UIListLayout")
barLayout.FillDirection = Enum.FillDirection.Horizontal
barLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
barLayout.Padding = UDim.new(0, 8)
barLayout.Parent = bar

local upgradeBtn = button(bar, "Upgrade", UDim2.fromOffset(140, 54), UDim2.new(), THEME.good)
local capsulesBtn = button(bar, "Capsules", UDim2.fromOffset(110, 54), UDim2.new())
local storeBtn = button(bar, "Store", UDim2.fromOffset(90, 54), UDim2.new(), Color3.fromRGB(60, 140, 90))
local novaBtn = button(bar, "Supernova", UDim2.fromOffset(130, 54), UDim2.new(), Color3.fromRGB(150, 80, 200))
local dailyBtn = button(bar, "Daily", UDim2.fromOffset(90, 54), UDim2.new())
local songsBtn = button(bar, "Songs", UDim2.fromOffset(92, 54), UDim2.new(), Color3.fromRGB(200, 150, 60))

-- Prices --------------------------------------------------------------------
-- Robux prices are read live from Roblox, so regional (managed) pricing and
-- Roblox price tests show the price this player will actually pay. The config
-- price is only a fallback for items not live yet or a failed lookup.

local priceCache: { [string]: number } = {}

local function livePrice(id: number?, infoType: Enum.InfoType, fallback: number): number
	if not id or id == 0 then
		return fallback
	end
	local key = tostring(infoType) .. ":" .. id
	if priceCache[key] then
		return priceCache[key]
	end
	local ok, info = pcall(MarketplaceService.GetProductInfo, MarketplaceService, id, infoType)
	if ok and type(info) == "table" and type(info.PriceInRobux) == "number" then
		priceCache[key] = info.PriceInRobux
		return info.PriceInRobux
	end
	return fallback
end

local function rewardedAdAvailable(): boolean
	local ok, result = pcall(function()
		return AdService:GetAdAvailabilityNowAsync(Enum.AdFormat.RewardedVideo)
	end)
	return ok and result ~= nil and result.AdAvailabilityResult == Enum.AdAvailabilityResult.IsAvailable
end

-- Capsules panel: odds are listed BEFORE the buy button for every capsule.
local capsulePanel = panel("Star Capsules", UDim2.fromScale(0.6, 0.75))
local capsuleList = list(capsulePanel)

local CAPSULE_ORDER = { "dusk", "twilight", "eclipse", "cometcore" }

local function renderCapsules()
	clear(capsuleList)
	local productIds: { [string]: number } = {}
	local okCatalog, catalog = request("getCatalog")
	if okCatalog and catalog.paidRandomRestricted then
		-- Every capsule is a paid random item (Stardust can be bought), so none
		-- can be opened here. Point at the guaranteed route instead.
		label(capsuleList, "Capsules aren't available in your region. Play sky songs to earn marks and claim Starlings from the Star Chart (Songs button).",
			UDim2.new(1, 0, 0, 60), UDim2.new(), { TextColor3 = THEME.text, TextWrapped = true })
		return
	end
	if okCatalog then
		for _, product in catalog.products do
			productIds[product.key] = product.id
		end
	end
	for order, capsuleId in CAPSULE_ORDER do
		local capsule = Config.CAPSULES[capsuleId]
		local ok, odds = request("getOdds", capsuleId)
		if not ok then
			continue
		end
		local card = Instance.new("Frame")
		card.LayoutOrder = order
		card.Size = UDim2.new(1, 0, 0, 60 + #odds * 22)
		card.BackgroundColor3 = THEME.panel2
		corner(card)
		card.Parent = capsuleList
		local price = if capsule.currency == "Stardust"
			then Format.short(capsule.cost) .. " Stardust"
			else "R$" .. livePrice(productIds[capsule.productKey], Enum.InfoType.Product, Config.PRODUCTS[capsule.productKey].price)
		label(card, capsule.name .. "  —  " .. price, UDim2.new(1, -150, 0, 28), UDim2.fromOffset(10, 6))
		label(card, "Odds:", UDim2.new(0.5, 0, 0, 18), UDim2.fromOffset(10, 36), { TextColor3 = THEME.muted })
		for i, o in odds do
			label(card, ("%s  %s (%s, +%s/s)"):format(o.chance, o.name, o.rarity, Format.short(o.income)),
				UDim2.new(1, -150, 0, 18), UDim2.fromOffset(18, 36 + i * 22), { TextColor3 = THEME.text })
		end
		local buy = button(card, "Open", UDim2.fromOffset(120, 44), UDim2.new(1, -130, 0, 8), THEME.good)
		buy.Activated:Connect(function()
			if capsule.currency == "Stardust" then
				request("openCapsule", capsuleId)
			else
				request("buyProduct", capsule.productKey)
			end
		end)
	end
end

-- Store panel.
local storePanel = panel("Store", UDim2.fromScale(0.6, 0.75))
local storeList = list(storePanel)

local function renderStore()
	clear(storeList)
	local ok, catalog = request("getCatalog")
	if not ok then
		return
	end
	if catalog.paidRandomRestricted then
		label(storeList, "Some items are unavailable in your region.", UDim2.new(1, 0, 0, 20), UDim2.new(), { TextColor3 = THEME.muted })
	end
	local function row(order: number, title: string, detail: string, buttonText: string, enabled: boolean, onBuy: () -> ())
		local card = Instance.new("Frame")
		card.LayoutOrder = order
		card.Size = UDim2.new(1, 0, 0, 58)
		card.BackgroundColor3 = THEME.panel2
		corner(card)
		card.Parent = storeList
		label(card, title, UDim2.new(1, -140, 0, 26), UDim2.fromOffset(10, 4))
		label(card, detail, UDim2.new(1, -140, 0, 20), UDim2.fromOffset(10, 32), { TextColor3 = THEME.muted })
		local b = button(card, if enabled then buttonText else "—", UDim2.fromOffset(110, 42), UDim2.new(1, -120, 0, 8), if enabled then THEME.good else THEME.panel)
		b.Active = enabled
		b.Activated:Connect(function()
			if enabled then
				onBuy()
			end
		end)
	end
	-- Free boost for watching an ad: opt-in, and the button says exactly what it gives.
	if catalog.ad and catalog.ad.live and catalog.ad.cooldown == 0 and rewardedAdAvailable() then
		row(0, "Free: " .. catalog.ad.label, "Watch a short video ad to get it", "Watch ad", true, function()
			if request("watchAd") then
				toast("Boost incoming!")
			end
			renderStore()
		end)
	end
	for _, pass in catalog.passes do
		pass.price = livePrice(pass.id, Enum.InfoType.GamePass, pass.price)
	end
	for _, product in catalog.products do
		product.price = livePrice(product.id, Enum.InfoType.Product, product.price)
	end
	table.sort(catalog.passes, function(a, b)
		return a.price < b.price
	end)
	for i, pass in catalog.passes do
		local detail = if pass.owned then "Owned" else table.concat(pass.perks or {}, " · ")
		row(i, pass.name, detail, "R$" .. pass.price, pass.live and not pass.owned, function()
			request("buyPass", pass.key)
		end)
	end
	table.sort(catalog.products, function(a, b)
		return a.price < b.price
	end)
	for i, product in catalog.products do
		row(100 + i, product.label, if product.paidRandom then "Random reward — see odds in Capsules" else "", "R$" .. product.price, product.live and product.available, function()
			request("buyProduct", product.key)
		end)
	end
end

-- Songs, Star Chart and Starling Index ---------------------------------------

local songsPanel = panel("Sky Songs", UDim2.fromScale(0.6, 0.8))
local songsList = list(songsPanel)

local function renderSongs()
	clear(songsList)
	local ok, sky = request("getSky")
	if not ok then
		return
	end
	local order = 0
	local function heading(text: string)
		order += 1
		label(songsList, text, UDim2.new(1, 0, 0, 26), UDim2.new(), { TextColor3 = THEME.accent, LayoutOrder = order })
	end
	local function card(height: number): Frame
		order += 1
		local c = Instance.new("Frame")
		c.LayoutOrder = order
		c.Size = UDim2.new(1, 0, 0, height)
		c.BackgroundColor3 = THEME.panel2
		corner(c)
		c.Parent = songsList
		return c
	end

	heading(("Songs  ·  %d/6 stamps  ·  %d marks"):format(sky.stamps, sky.marks))
	for _, song in sky.songs do
		local c = card(54)
		local status = if not song.unlocked then "Locked: " .. song.hint
			elseif song.cleared > 0 then ("Stamped ✓  played %d×"):format(song.cleared)
			else ("New  ·  %d notes  ·  %s"):format(song.notes, song.hint)
		label(c, song.name, UDim2.new(1, -140, 0, 24), UDim2.fromOffset(10, 4))
		label(c, status, UDim2.new(1, -140, 0, 18), UDim2.fromOffset(10, 30), { TextColor3 = THEME.muted })
		local b = button(c, if song.unlocked then "Play" else "Locked", UDim2.fromOffset(110, 40), UDim2.new(1, -120, 0, 7), if song.unlocked then THEME.good else THEME.panel)
		b.Activated:Connect(function()
			if song.unlocked and request("startSong", song.id) then
				songsPanel.Visible = false
				toast(("Walk into the bright ring to play %s!"):format(song.name))
			end
		end)
	end

	heading("Star Chart  ·  free, guaranteed Starlings")
	label(songsList, "Earn a mark for each new song, and for your first replay of Ripple and Spark each day.",
		UDim2.new(1, 0, 0, 34), UDim2.new(), { TextColor3 = THEME.muted, TextWrapped = true, LayoutOrder = order + 1 })
	order += 1
	for _, row in sky.chart do
		local c = card(46)
		label(c, ("%s  (%s)"):format(row.name, row.rarity), UDim2.new(1, -140, 0, 22), UDim2.fromOffset(10, 4))
		label(c, ("%d marks"):format(row.marks), UDim2.new(1, -140, 0, 16), UDim2.fromOffset(10, 26), { TextColor3 = THEME.muted })
		local text = if row.claimed then "Claimed" elseif row.claimable then "Claim" else ("%d/%d"):format(sky.marks, row.marks)
		local b = button(c, text, UDim2.fromOffset(110, 36), UDim2.new(1, -120, 0, 5), if row.claimable then THEME.accent else THEME.panel)
		b.Activated:Connect(function()
			if row.claimable and request("claimChart", row.species) then
				renderSongs()
			end
		end)
	end

	heading("Starling Index")
	for _, entry in sky.index do
		local c = card(40)
		local dot = Instance.new("Frame")
		dot.Size = UDim2.fromOffset(24, 24)
		dot.Position = UDim2.fromOffset(10, 8)
		dot.BackgroundColor3 = if entry.seen then Color3.fromRGB(entry.color[1], entry.color[2], entry.color[3]) else Color3.fromRGB(60, 60, 80)
		corner(dot, 999)
		dot.Parent = c
		local detail = if entry.seen then ("%s · +%s/s · owned %d"):format(entry.rarity, Format.short(entry.income), entry.owned) else entry.rarity .. " · not found yet"
		label(c, entry.name .. "   " .. detail, UDim2.new(1, -50, 0, 22), UDim2.fromOffset(44, 9))
	end
end

-- Song HUD: which song, which note, and a way out.
local songHud = Instance.new("Frame")
songHud.AnchorPoint = Vector2.new(0.5, 0)
songHud.Position = UDim2.new(0.5, 0, 0, 70)
songHud.Size = UDim2.fromOffset(300, 46)
songHud.BackgroundColor3 = THEME.panel
songHud.BackgroundTransparency = 0.1
songHud.Visible = false
corner(songHud, 12)
songHud.Parent = gui
local songText = label(songHud, "", UDim2.new(1, -110, 1, -8), UDim2.fromOffset(12, 4), { TextColor3 = THEME.accent })
local leaveBtn = button(songHud, "Leave", UDim2.fromOffset(86, 34), UDim2.new(1, -94, 0, 6), Color3.fromRGB(150, 70, 90))
leaveBtn.Activated:Connect(function()
	request("leaveSong")
end)

-- Buttons --------------------------------------------------------------------

upgradeBtn.Activated:Connect(function()
	request("buyUpgrade")
end)
songsBtn.Activated:Connect(function()
	capsulePanel.Visible = false
	storePanel.Visible = false
	songsPanel.Visible = not songsPanel.Visible
	if songsPanel.Visible then
		renderSongs()
	end
end)
capsulesBtn.Activated:Connect(function()
	songsPanel.Visible = false
	storePanel.Visible = false
	capsulePanel.Visible = not capsulePanel.Visible
	if capsulePanel.Visible then
		renderCapsules()
	end
end)
storeBtn.Activated:Connect(function()
	songsPanel.Visible = false
	capsulePanel.Visible = false
	storePanel.Visible = not storePanel.Visible
	if storePanel.Visible then
		renderStore()
	end
end)
novaBtn.Activated:Connect(function()
	request("supernova")
end)
dailyBtn.Activated:Connect(function()
	request("claimDaily")
end)

-- Music --------------------------------------------------------------------
-- One looping theme, faded in. Players can switch it off (and back on); the
-- choice lasts for the session.

local music = Instance.new("Sound")
music.Name = "Theme"
music.Looped = true
music.Volume = 0
music.Parent = SoundService
local musicOn = true
if Config.MUSIC.theme ~= 0 then
	music.SoundId = "rbxassetid://" .. Config.MUSIC.theme
	music:Play()
	TweenService:Create(music, TweenInfo.new(4), { Volume = Config.MUSIC.volume }):Play()
end
local musicBtn = button(gui, "Music: On", UDim2.fromOffset(110, 40), UDim2.fromOffset(130, 148), THEME.panel2)
musicBtn.Visible = Config.MUSIC.theme ~= 0
musicBtn.Activated:Connect(function()
	musicOn = not musicOn
	musicBtn.Text = if musicOn then "Music: On" else "Music: Off"
	TweenService:Create(music, TweenInfo.new(0.6), { Volume = if musicOn then Config.MUSIC.volume else 0 }):Play()
end)

-- Home button and combo meter -------------------------------------------------

local homeBtn = button(gui, "Home", UDim2.fromOffset(110, 40), UDim2.fromOffset(12, 148), Color3.fromRGB(70, 110, 200))
homeBtn.Activated:Connect(function()
	if request("goHome") then
		play("jump", 1.3, 0.5)
		fovPunch(12)
	end
end)

local comboLabel = label(gui, "", UDim2.fromOffset(260, 60), UDim2.new(1, -280, 0.42, 0), {
	TextXAlignment = Enum.TextXAlignment.Right,
	TextColor3 = THEME.accent,
	TextStrokeTransparency = 0.2,
	Font = Enum.Font.FredokaOne,
	Visible = false,
})
local comboHideAt = 0
local function showCombo(combo: number)
	if combo < 2 then
		comboLabel.Visible = false
		return
	end
	comboLabel.Visible = true
	comboLabel.Text = ("COMBO x%d  +%d%%"):format(combo, math.floor(math.min((combo - 1) * Config.COMET.combo.step, Config.COMET.combo.maxBonus) * 100 + 0.5))
	comboLabel.TextColor3 = Color3.fromHSV((0.13 - math.min(combo, 11) * 0.012) % 1, 0.8, 1)
	comboLabel.Rotation = math.random(-6, 6)
	bounce(comboLabel, 0.35)
	comboHideAt = os.clock() + Config.COMET.combo.windowSeconds
end
task.spawn(function()
	while true do
		task.wait(0.25)
		if comboLabel.Visible and os.clock() > comboHideAt then
			comboLabel.Visible = false
		end
	end
end)

-- Goals: a short guided chain for the first session, then the Supernova
-- target. Steps already done (from saved progress) are skipped.

local goalFrame = Instance.new("Frame")
goalFrame.AnchorPoint = Vector2.new(1, 0)
goalFrame.Position = UDim2.new(1, -12, 0, 64)
goalFrame.Size = UDim2.fromOffset(250, 62)
goalFrame.BackgroundColor3 = THEME.panel
goalFrame.BackgroundTransparency = 0.1
corner(goalFrame, 12)
local goalStroke = Instance.new("UIStroke")
goalStroke.Color = THEME.accent
goalStroke.Thickness = 2
goalStroke.Parent = goalFrame
goalFrame.Parent = gui
label(goalFrame, "GOAL", UDim2.new(1, -20, 0, 18), UDim2.fromOffset(10, 4), { TextColor3 = THEME.accent })
local goalText = label(goalFrame, "", UDim2.new(1, -20, 0, 34), UDim2.fromOffset(10, 24))

type Goal = { text: (any) -> string, done: (any) -> boolean }
local caught, bestCombo, opened = 0, 0, 0
local lastState: any = nil
local GOALS: { Goal } = {
	{ text = function()
		return ("Catch 5 comets  (%d/5)"):format(math.min(caught, 5))
	end, done = function()
		return caught >= 5
	end },
	{ text = function()
		return "Open a Dusk Capsule (Capsules)"
	end, done = function(st)
		-- Skipped where capsules are restricted.
		return opened > 0 or (st and (st.inventory > 2 or st.paidRandomRestricted))
	end },
	{ text = function()
		return "Upgrade your Observatory"
	end, done = function(st)
		return st and st.observatory > 0
	end },
	{ text = function()
		return "Play a sky song at the glowing post"
	end, done = function(st)
		return st and st.stamps > 0
	end },
	{ text = function()
		return ("Hit a 5x combo  (best %d)"):format(bestCombo)
	end, done = function()
		return bestCombo >= 5
	end },
}
local goalIndex = 1

local function celebrateGoal()
	fanfare(4, 1.2)
	toast("Goal complete!")
	goalStroke.Color = THEME.good
	bounce(goalFrame, 0.2)
	task.delay(1.2, function()
		goalStroke.Color = THEME.accent
	end)
end

-- `silent` on the first state: goals already done from earlier sessions are
-- skipped without a celebration.
local function refreshGoals(silent: boolean?)
	while goalIndex <= #GOALS and GOALS[goalIndex].done(lastState) do
		goalIndex += 1
		if not silent then
			celebrateGoal()
		end
	end
	if goalIndex <= #GOALS then
		goalText.Text = GOALS[goalIndex].text(lastState)
	elseif lastState then
		if lastState.stardust >= lastState.supernovaCost then
			goalText.Text = "Press SUPERNOVA!"
		elseif lastState.nextCourse then
			goalText.Text = ("Launch to Level %d (%s) from the hub and reach its beacon"):format(lastState.nextCourse.course, lastState.nextCourse.name)
		else
			goalText.Text = "Reach Supernova for a permanent boost"
		end
	end
end

-- State --------------------------------------------------------------------

local shownStardust, targetStardust = 0, 0
local novaPulse: Tween? = nil

StateEvent.OnClientEvent:Connect(function(state)
	local first = lastState == nil
	lastState = state
	targetStardust = state.stardust
	if first then
		shownStardust = state.stardust
	end
	incomeLabel.Text = ("+%s/s   ·   %d/%d pedestals"):format(Format.short(state.income), #state.equipped, state.slots)
	local boosts = {}
	if state.doubleLeft > 0 then
		table.insert(boosts, "2x " .. Format.duration(state.doubleLeft))
	end
	if state.luckLeft > 0 then
		table.insert(boosts, "Luck " .. Format.duration(state.luckLeft))
	end
	if state.serverBoostLeft > 0 then
		table.insert(boosts, "Meteor Shower " .. Format.duration(state.serverBoostLeft))
	end
	if state.friends > 0 then
		table.insert(boosts, ("Friends +%d%%"):format(math.floor((state.friendBonus - 1) * 100 + 0.5)))
	end
	boostLabel.Text = table.concat(boosts, "  ·  ")

	local progress = math.clamp(state.stardust / state.supernovaCost, 0, 1)
	TweenService:Create(novaFill, TweenInfo.new(0.3), { Size = UDim2.fromScale(progress, 1) }):Play()
	novaText.Text = if progress >= 1 then "SUPERNOVA READY!"
		else ("Supernova  %s / %s"):format(Format.short(state.stardust), Format.short(state.supernovaCost))

	upgradeBtn.Text = if state.upgradeCost then ("Upgrade Lv%d\n%s"):format(state.observatory + 1, Format.short(state.upgradeCost)) else "Max level"
	upgradeBtn.BackgroundColor3 = if state.upgradeCost and state.stardust >= state.upgradeCost then THEME.good else THEME.panel2
	novaBtn.Text = ("Supernova x%.1f\n%s"):format(state.rebirthMult, Format.short(state.supernovaCost))
	local ready = state.stardust >= state.supernovaCost
	novaBtn.BackgroundColor3 = if ready then Color3.fromRGB(200, 100, 255) else Color3.fromRGB(90, 60, 120)
	-- A ready Supernova pulses until pressed.
	if ready and not novaPulse then
		local scale = novaBtn:FindFirstChildOfClass("UIScale") :: UIScale
		novaPulse = TweenService:Create(scale, TweenInfo.new(0.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Scale = 1.1 })
		novaPulse:Play()
	elseif not ready and novaPulse then
		novaPulse:Cancel()
		novaPulse = nil
		(novaBtn:FindFirstChildOfClass("UIScale") :: UIScale).Scale = 1
	end
	dailyBtn.Text = if state.dailyReady then "Daily!" else ("Streak %d"):format(state.dailyStreak)
	dailyBtn.BackgroundColor3 = if state.dailyReady then THEME.accent else THEME.panel2
	if state.song then
		songHud.Visible = true
		songText.Text = ("♪ %s   %d/%d"):format(state.song.name, state.song.index - 1, state.song.total)
	else
		songHud.Visible = false
	end
	songsBtn.Text = if state.chartReady > 0 then ("Songs\n%d to claim!"):format(state.chartReady) else ("Songs\n%d/6"):format(state.stamps)
	songsBtn.BackgroundColor3 = if state.chartReady > 0 then THEME.accent else Color3.fromRGB(200, 150, 60)
	levelBadge.Text = "Rank " .. state.level
	if state.xpToNext then
		TweenService:Create(xpFill, TweenInfo.new(0.3), { Size = UDim2.fromScale(math.clamp(state.xp / state.xpToNext, 0, 1), 1) }):Play()
		xpText.Text = ("XP %s / %s"):format(Format.short(state.xp), Format.short(state.xpToNext))
	else
		xpFill.Size = UDim2.fromScale(1, 1)
		xpText.Text = "MAX LEVEL"
	end
	refreshGoals(first)
end)

-- Counter rolls up instead of jumping, so income feels like it is flowing.
RunService.RenderStepped:Connect(function(dt)
	if shownStardust ~= targetStardust then
		local step = (targetStardust - shownStardust) * math.min(1, dt * 8)
		shownStardust = if math.abs(targetStardust - shownStardust) < 1 then targetStardust else shownStardust + step
		stardustLabel.Text = Format.short(math.floor(shownStardust)) .. " Stardust"
	end
end)

-- Starling reveal: the game's main "something happened" moment. Rarer
-- Starlings get a bigger card, spinning rays, a flash, more sound and a
-- longer hold.
local RARITY_TIER = { Common = 1, Uncommon = 2, Rare = 3, Epic = 4, Legendary = 5, Mythic = 6 }
local revealQueue = {}
local revealing = false

-- Comfort: flashes are tinted and capped well below full screen brightness
-- (never a full-screen white flash; the audience includes young children).
local function flash(color: Color3, alpha: number, seconds: number)
	alpha = math.min(alpha, 0.35)
	local f = Instance.new("Frame")
	f.Size = UDim2.fromScale(1, 1)
	f.BackgroundColor3 = color
	f.BackgroundTransparency = 1 - alpha
	f.BorderSizePixel = 0
	f.ZIndex = 20
	f.Parent = gui
	TweenService:Create(f, TweenInfo.new(seconds), { BackgroundTransparency = 1 }):Play()
	task.delay(seconds + 0.05, function()
		f:Destroy()
	end)
end

local function showReveal(info)
	local tier = RARITY_TIER[info.rarity] or 1
	local color = Color3.fromRGB(info.color[1], info.color[2], info.color[3])

	-- Build-up: the orb shakes before it opens (longer for rarer).
	local card = Instance.new("Frame")
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.42)
	card.Size = UDim2.fromOffset(0, 0)
	card.BackgroundColor3 = THEME.panel
	card.ZIndex = 10
	corner(card, 18)
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = 2 + tier
	stroke.Parent = card

	-- Rotating light rays behind the card for Rare and up.
	local rays = Instance.new("Frame")
	rays.AnchorPoint = Vector2.new(0.5, 0.5)
	rays.Position = UDim2.fromScale(0.5, 0.42)
	rays.Size = UDim2.fromOffset(520, 520)
	rays.BackgroundTransparency = 1
	rays.ZIndex = 9
	rays.Visible = tier >= 3
	rays.Parent = gui
	for i = 1, 8 do
		local ray = Instance.new("Frame")
		ray.AnchorPoint = Vector2.new(0.5, 0.5)
		ray.Position = UDim2.fromScale(0.5, 0.5)
		ray.Size = UDim2.new(0, 26, 1, 0)
		ray.Rotation = i * 22.5
		ray.BackgroundColor3 = color
		ray.BackgroundTransparency = 0.65
		ray.BorderSizePixel = 0
		ray.ZIndex = 9
		ray.Parent = rays
	end
	card.Parent = gui

	local orb = Instance.new("Frame")
	orb.AnchorPoint = Vector2.new(0.5, 0.5)
	orb.Position = UDim2.fromScale(0.5, 0.36)
	orb.Size = UDim2.fromScale(0.34, 0.42)
	orb.BackgroundColor3 = color
	orb.ZIndex = 11
	corner(orb, 999)
	local ratio = Instance.new("UIAspectRatioConstraint")
	ratio.Parent = orb
	orb.Parent = card
	local props = { TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 11 }
	local rarityText = label(card, info.rarity:upper(), UDim2.new(1, -20, 0.12, 0), UDim2.fromScale(0.03, 0.62), props)
	rarityText.TextColor3 = color
	local nameText = label(card, info.name, UDim2.new(1, -20, 0.14, 0), UDim2.fromScale(0.03, 0.73), props)
	local detail = label(card, ("+%s Stardust/s  ·  from %s"):format(Format.short(info.income), info.source), UDim2.new(1, -20, 0.08, 0), UDim2.fromScale(0.03, 0.88), props)
	detail.TextColor3 = THEME.muted
	rarityText.TextTransparency, nameText.TextTransparency, detail.TextTransparency = 1, 1, 1

	local size = UDim2.fromOffset(240 + tier * 20, 260 + tier * 20)
	TweenService:Create(card, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = size }):Play()
	local wobbleUntil = os.clock() + 0.4 + tier * 0.15
	while os.clock() < wobbleUntil do
		orb.Rotation = math.random(-12, 12)
		play("click", 1.4 + math.random() * 0.3, 0.2)
		task.wait(0.08)
	end
	orb.Rotation = 0

	-- The pop.
	flash(color, 0.25 + tier * 0.08, 0.4 + tier * 0.1)
	fanfare(2 + tier, 0.9)
	if tier >= 4 then
		shake(1.2 + (tier - 4), 0.6)
		local root = characterRoot()
		if root then
			burst(root.Position + Vector3.new(0, 3, 0), color, 40 * (tier - 2), 30)
		end
	end
	for _, t in { rarityText, nameText, detail } do
		TweenService:Create(t, TweenInfo.new(0.25), { TextTransparency = 0 }):Play()
	end
	bounce(card, 0.15)
	TweenService:Create(orb, TweenInfo.new(0.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Size = UDim2.fromScale(0.4, 0.48) }):Play()
	local spin = RunService.RenderStepped:Connect(function(dt)
		rays.Rotation += dt * 40
	end)
	task.wait(1.2 + tier * 0.35)
	spin:Disconnect()
	rays:Destroy()
	TweenService:Create(card, TweenInfo.new(0.2), { Size = UDim2.fromOffset(0, 0) }):Play()
	task.wait(0.22)
	card:Destroy()
end

RevealEvent.OnClientEvent:Connect(function(info)
	if type(info.source) == "string" and string.find(info.source, "Capsule") then
		opened += 1
	end
	table.insert(revealQueue, info)
	if revealing then
		return
	end
	revealing = true
	while #revealQueue > 0 do
		showReveal(table.remove(revealQueue, 1))
	end
	revealing = false
end)

-- Comet catch: burst, ping (higher with combo), floating number sized by
-- value, FOV punch; golden comets get all of it bigger.
PopEvent.OnClientEvent:Connect(function(info)
	caught += 1
	bestCombo = math.max(bestCombo, info.combo or 1)
	local golden = info.golden == true
	local color = if golden then Color3.fromRGB(255, 200, 40) else THEME.accent
	burst(info.position, color, if golden then 60 else 18, if golden then 40 else 22)
	play("catch", (if golden then 0.8 else 1) + math.min((info.combo or 1) - 1, 12) * 0.06 + math.random() * 0.05, if golden then 0.8 else 0.5)
	fovPunch(if golden then 8 else 3)
	if golden then
		shake(1.5, 0.35)
		fanfare(4, 1)
	end
	showCombo(info.combo or 1)
	bounce(stardustLabel, if golden then 0.3 else 0.12)

	local anchor = Instance.new("Part")
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Position = info.position
	anchor.Parent = workspace
	local big = if golden then 1.8 else 1 + math.min((info.combo or 1) - 1, 10) * 0.05
	local board = Instance.new("BillboardGui")
	board.Size = UDim2.fromOffset(160 * big, 44 * big)
	board.AlwaysOnTop = true
	board.StudsOffset = Vector3.new(0, 2, 0)
	board.Parent = anchor
	local text = label(board, (if golden then "GOLDEN +" else "+") .. Format.short(info.amount), UDim2.fromScale(1, 1), UDim2.new(), {
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = color,
		TextStrokeTransparency = 0.3,
		Font = Enum.Font.FredokaOne,
	})
	bounce(text, 0.5)
	TweenService:Create(board, TweenInfo.new(1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { StudsOffset = Vector3.new(0, 7, 0) }):Play()
	TweenService:Create(text, TweenInfo.new(1, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	task.delay(1.05, function()
		anchor:Destroy()
	end)
	refreshGoals()
end)

-- Sky song notes: the tone, a burst on the ring, a pop.
NoteEvent.OnClientEvent:Connect(function(info)
	note(info.semitones)
	local plotModel = lastState and lastState.plot and workspace:FindFirstChild("World") and (workspace :: any).World:FindFirstChild("Plot" .. lastState.plot)
	local ring = plotModel and plotModel:FindFirstChild("Marker_" .. info.letter)
	if ring then
		burst((ring :: BasePart).Position + Vector3.new(0, 1, 0), (ring :: BasePart).Color, 24, 18)
	end
	fovPunch(2)
end)

-- Supernova and upgrades.
CelebrateEvent.OnClientEvent:Connect(function(info)
	local root = characterRoot()
	if info.kind == "supernova" then
		flash(Color3.fromRGB(200, 140, 255), 0.35, 1.2)
		shake(3, 1.2)
		fovPunch(25)
		fanfare(8, 0.7)
		if root then
			burst(root.Position, Color3.fromRGB(200, 120, 255), 200, 60)
			burst(root.Position + Vector3.new(0, 6, 0), Color3.fromRGB(255, 220, 120), 120, 45)
		end
		local big = label(gui, ("SUPERNOVA!\nPermanent x%.1f Stardust"):format(info.mult), UDim2.fromScale(0.8, 0.25), UDim2.fromScale(0.1, 0.3), {
			TextXAlignment = Enum.TextXAlignment.Center,
			TextColor3 = Color3.fromRGB(255, 230, 255),
			TextStrokeColor3 = Color3.fromRGB(120, 40, 200),
			TextStrokeTransparency = 0,
			Font = Enum.Font.FredokaOne,
			ZIndex = 30,
		})
		bounce(big, 0.8)
		task.delay(2.5, function()
			TweenService:Create(big, TweenInfo.new(0.5), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
			task.wait(0.55)
			big:Destroy()
		end)
	elseif info.kind == "song" then
		-- Play the song back, then the reward.
		task.spawn(function()
			task.wait(0.3)
			for _, semis in info.route do
				note(semis, 0.6)
				task.wait(0.22)
			end
			note(info.route[#info.route] + 12, 0.5)
		end)
		flash(THEME.accent, 0.2, 0.6)
		if root then
			burst(root.Position + Vector3.new(0, 3, 0), THEME.accent, 60, 30)
		end
		if info.firstClear then
			toast(("New stamp: %s! (%d/6)  +1 mark"):format(info.name, info.stamps))
			toast("A new part of the sky whale lights up above your island.")
		elseif info.marksGained > 0 then
			toast(("%s again: +1 practice mark (%d marks)"):format(info.name, info.marks))
		else
			toast(("%s played! Marks from practice reset tomorrow."):format(info.name))
		end
	elseif info.kind == "levelup" then
		fanfare(6, 1)
		fovPunch(14)
		shake(1.2, 0.5)
		flash(Color3.fromRGB(120, 230, 255), 0.25, 0.8)
		if root then
			burst(root.Position, Color3.fromRGB(120, 230, 255), 120, 50)
		end
		local big = label(gui, ("RANK %d!"):format(info.level), UDim2.fromScale(0.8, 0.16), UDim2.fromScale(0.1, 0.28), {
			TextXAlignment = Enum.TextXAlignment.Center,
			TextColor3 = Color3.fromRGB(200, 250, 255),
			TextStrokeColor3 = Color3.fromRGB(20, 90, 160),
			TextStrokeTransparency = 0,
			Font = Enum.Font.FredokaOne,
			ZIndex = 30,
		})
		bounce(big, 0.8)
		task.delay(2, function()
			TweenService:Create(big, TweenInfo.new(0.5), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
			task.wait(0.55)
			big:Destroy()
		end)
		toast(("Rank %d: you're faster! Speed %d  ·  +%s %s"):format(info.level, math.floor(info.speed + 0.5), Format.short(info.payout), Config.CURRENCY))
	elseif info.kind == "beacon" then
		fanfare(if info.first then 8 else 5, 0.9)
		fovPunch(16)
		if root then
			burst(root.Position + Vector3.new(0, 3, 0), THEME.accent, if info.first then 160 else 70, 45)
		end
		toast(("Level %d %s! +%s %s, +%d XP"):format(info.course, if info.first then "cleared" else "run complete", Format.short(info.stardust), Config.CURRENCY, info.xp))
		if info.opened then
			task.delay(1.2, function()
				fanfare(8, 0.8)
				fovPunch(10)
				toast(("LEVEL %d UNLOCKED: %s! Its launch pad at the hub is open."):format(info.opened.course, info.opened.name))
			end)
		end
	elseif info.kind == "upgrade" then
		fanfare(3, 1.1)
		fovPunch(5)
		if root then
			burst(root.Position + Vector3.new(0, 2, 0), THEME.good, 30, 25)
		end
		toast(("Observatory Lv %d: +%d%% Stardust"):format(info.level, math.floor(Config.OBSERVATORY.multPerLevel * 100 + 0.5)))
	end
end)

-- Movement ------------------------------------------------------------------
-- Double jump and launch pads. Purely movement feel: the client owns its
-- character's physics, and none of this grants anything.

local function setupCharacter(character: Model)
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	local root = character:WaitForChild("HumanoidRootPart") :: BasePart
	local jumpsLeft = 1
	humanoid.StateChanged:Connect(function(_, new)
		if new == Enum.HumanoidStateType.Landed or new == Enum.HumanoidStateType.Running then
			jumpsLeft = 1
		end
	end)
	local jumpConn = UserInputService.JumpRequest:Connect(function()
		local state = humanoid:GetState()
		if jumpsLeft > 0 and (state == Enum.HumanoidStateType.Freefall or state == Enum.HumanoidStateType.Jumping) and root.AssemblyLinearVelocity.Y < 30 then
			jumpsLeft -= 1
			local v = root.AssemblyLinearVelocity
			root.AssemblyLinearVelocity = Vector3.new(v.X, Levels.doubleJumpPower(Config, if lastState then lastState.level else 1), v.Z)
			burst(root.Position - Vector3.new(0, 2.5, 0), Color3.fromRGB(180, 220, 255), 14, 14)
			play("jump", 1.25, 0.5)
		end
	end)
	-- Fall rescue: anyone who drops off the edge is put back home instead
	-- of falling until they die (or forever, if something below failed).
	local rescueConn: RBXScriptConnection
	rescueConn = RunService.Heartbeat:Connect(function()
		if not character.Parent then
			rescueConn:Disconnect()
			return
		end
		if root.Position.Y > -40 then
			return
		end
		local home = player:GetAttribute("HomeSpawn")
		local hub = workspace:FindFirstChild("HubSpawn", true)
		local target = if typeof(home) == "CFrame" then home elseif hub and hub:IsA("BasePart") then hub.CFrame + Vector3.new(0, 4, 0) else CFrame.new(0, 8, 0)
		root.AssemblyLinearVelocity = Vector3.zero
		character:PivotTo(target)
		toast("Whoops! Back to safety.")
	end)
	humanoid.Died:Once(function()
		jumpConn:Disconnect()
		rescueConn:Disconnect()
	end)

	local launchedAt, lockedToastAt, knockedAt = 0, 0, 0
	humanoid.Touched:Connect(function(hit)
		if hit.Name == "MeteorBlast" then
			if os.clock() - knockedAt < 0.8 then
				return
			end
			knockedAt = os.clock()
			local away = root.Position - (hit :: BasePart).Position
			away = Vector3.new(away.X, 0, away.Z)
			away = if away.Magnitude > 0.1 then away.Unit else Vector3.new(1, 0, 0)
			root.AssemblyLinearVelocity = away * 60 + Vector3.new(0, 45, 0)
			humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
			shake(2, 0.4)
			play("land", 0.7, 0.9)
			return
		end
		local target = hit.Name == "LaunchPad" and hit:GetAttribute("LaunchTarget")
		if typeof(target) ~= "Vector3" or os.clock() - launchedAt < 1.5 then
			return
		end
		local zoneId = hit:GetAttribute("Zone")
		local course = hit:GetAttribute("Course")
		if type(zoneId) == "string" and not (lastState and lastState.courseOpen and lastState.courseOpen[zoneId]) then
			if os.clock() - lockedToastAt > 3 then
				lockedToastAt = os.clock()
				toast(("Level %d is locked: reach the beacon at the end of Level %d first."):format(course or 0, (course or 2) - 1))
				play("click", 0.6, 0.6)
			end
			return
		end
		launchedAt = os.clock()
		-- Ballistic arc that lands on the target in this pad's flight time.
		local seconds = hit:GetAttribute("LaunchSeconds")
		local t = if type(seconds) == "number" then seconds else Config.MOVEMENT.launchSeconds
		local from = root.Position
		local delta = target - from
		local g = workspace.Gravity
		root.AssemblyLinearVelocity = Vector3.new(delta.X / t, (delta.Y + 0.5 * g * t * t) / t, delta.Z / t)
		humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
		jumpsLeft = 0
		play("jump", 0.8, 0.8)
		fovPunch(18)
		burst(from, (hit :: BasePart).Color, 40, 35)
	end)
end
player.CharacterAdded:Connect(setupCharacter)
if player.Character then
	task.spawn(setupCharacter, player.Character)
end

-- Spinning/bobbing decor (server tags it; motion is local so it costs no
-- network traffic).
local spinners: { { part: BasePart, base: CFrame, spin: number, bob: number, phase: number } } = {}
task.spawn(function()
	local world = workspace:WaitForChild("World", 30)
	if not world then
		return
	end
	task.wait(1)
	for _, d in world:GetDescendants() do
		if d:IsA("BasePart") and (d:GetAttribute("Spin") or d:GetAttribute("Bob")) then
			table.insert(spinners, { part = d, base = d.CFrame, spin = d:GetAttribute("Spin") or 0, bob = d:GetAttribute("Bob") or 0, phase = math.random() * 6 })
		end
	end
end)
RunService.RenderStepped:Connect(function()
	local now = os.clock()
	for _, sp in spinners do
		sp.part.CFrame = CFrame.new(0, math.sin(now + sp.phase) * sp.bob, 0) * sp.base * CFrame.Angles(0, math.rad(sp.spin * now), 0)
	end
end)

-- Guide beam: a line from you to the nearest comet on your island, so the
-- next thing to do is always visible.
local beamA0 = Instance.new("Attachment")
local beamA1 = Instance.new("Attachment")
local beam = Instance.new("Beam")
beam.Attachment0 = beamA0
beam.Attachment1 = beamA1
beam.Width0 = 0.5
beam.Width1 = 0.2
beam.FaceCamera = true
beam.LightEmission = 1
beam.Transparency = NumberSequence.new(0.2, 0.8)
beam.Color = ColorSequence.new(THEME.accent)
beam.Enabled = false
local beamHolder = Instance.new("Part")
beamHolder.Anchored = true
beamHolder.CanCollide = false
beamHolder.CanQuery = false
beamHolder.CanTouch = false
beamHolder.Transparency = 1
beamHolder.Size = Vector3.new(0.2, 0.2, 0.2)
beamHolder.Parent = workspace
beamA0.Parent = beamHolder
beamA1.Parent = beamHolder
beam.Parent = beamHolder

task.spawn(function()
	while true do
		task.wait(0.1)
		local root = characterRoot()
		local plotModel = lastState and lastState.plot and workspace:FindFirstChild("World") and (workspace :: any).World:FindFirstChild("Plot" .. lastState.plot)
		local nearest: BasePart? = nil
		if root and plotModel and lastState.song and lastState.song.target then
			nearest = plotModel:FindFirstChild("Marker_" .. lastState.song.target) :: BasePart?
		elseif root and plotModel then
			local best = math.huge
			for _, child in plotModel:GetChildren() do
				if child.Name == "Comet" and child:IsA("BasePart") then
					local d = (child.Position - root.Position).Magnitude
					local golden = child:GetAttribute("Golden") == true
					if golden then
						d *= 0.4 -- golden comets win ties
					end
					if d < best then
						best, nearest = d, child
					end
				end
			end
		end
		if root and nearest then
			beamA0.WorldPosition = root.Position - Vector3.new(0, 1.5, 0)
			beamA1.WorldPosition = nearest.Position
			beam.Color = ColorSequence.new(nearest.Color)
			beam.Enabled = true
		else
			beam.Enabled = false
		end
	end
end)

-- First-session hint, once.
task.delay(4, function()
	toast("Run into falling comets for Stardust! Chain catches for a combo.")
	task.wait(4)
	toast("Double jump in mid-air. Glowing pads launch you between islands.")
	task.wait(4)
	toast("Visit the glowing post on your island to play a sky song.")
	request("finishTutorial")
end)

-- Speed rush -------------------------------------------------------------------
-- Star streaks rush past you and the view widens, scaled by how fast you are
-- moving: a faint shimmer at a level-1 run, building as levels make you
-- faster, and a full warp on launch pads. Client-only; nothing replicates.

local STREAK_COUNT = 70
local STREAK_COLORS = { Color3.fromRGB(210, 235, 255), Color3.fromRGB(175, 150, 255), Color3.fromRGB(255, 225, 170) }
local streakFolder = Instance.new("Folder")
streakFolder.Name = "SpeedStreaks"
streakFolder.Parent = workspace
local streakRng = Random.new()
type Streak = { part: Part, pos: Vector3, live: boolean }
local streaks: { Streak } = {}
local streakParts: { BasePart } = {}
for i = 1, STREAK_COUNT do
	local p = Instance.new("Part")
	p.Name = "Streak"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = STREAK_COLORS[i % #STREAK_COLORS + 1]
	p.Size = Vector3.new(0.12, 0.12, 2)
	p.Transparency = 1
	p.Parent = streakFolder
	streaks[i] = { part = p, pos = Vector3.zero, live = false }
	streakParts[i] = p
end

-- A fresh streak somewhere ahead along the direction of travel.
local function spawnAhead(origin: Vector3, dir: Vector3): Vector3
	local up = if math.abs(dir.Y) > 0.9 then Vector3.new(1, 0, 0) else Vector3.new(0, 1, 0)
	local right = dir:Cross(up).Unit
	local upward = right:Cross(dir).Unit
	local angle = streakRng:NextNumber(0, math.pi * 2)
	local radius = streakRng:NextNumber(7, 45)
	return origin + dir * streakRng:NextNumber(20, 120) + (right * math.cos(angle) + upward * math.sin(angle)) * radius
end

local streaksVisible = false
RunService.RenderStepped:Connect(function(dt)
	local root = characterRoot()
	local velocity = if root then root.AssemblyLinearVelocity else Vector3.zero
	local speed = velocity.Magnitude
	-- 0 standing still … ~0.15 at a level-1 run … 1 on a launch.
	local intensity = math.clamp((speed - 14) / 70, 0, 1)
	speedFov += (intensity * 16 - speedFov) * math.min(1, dt * 4)

	if intensity <= 0.01 or not camera then
		if streaksVisible then
			streaksVisible = false
			for _, s in streaks do
				s.part.Transparency = 1
				s.live = false
			end
		end
		return
	end
	streaksVisible = true
	local dir = velocity.Unit
	local origin = camera.CFrame.Position
	local length = math.clamp(speed * 0.2, 1.5, 30)
	local cframes = table.create(STREAK_COUNT)
	for i, s in streaks do
		if not s.live then
			s.pos = spawnAhead(origin, dir)
			s.live = true
		end
		-- Streaks flow back past you faster than you move, which sells speed.
		s.pos -= dir * speed * 1.6 * dt
		local rel = s.pos - origin
		local along = rel:Dot(dir)
		if along < -8 or rel.Magnitude > 160 then
			s.pos = spawnAhead(origin, dir)
			rel = s.pos - origin
			along = rel:Dot(dir)
		end
		-- Brighter as they pass close by.
		local near = 1 - math.clamp(rel.Magnitude / 120, 0, 1)
		s.part.Transparency = 1 - math.clamp((0.15 + 0.7 * intensity) * (0.35 + 0.65 * near), 0, 0.9)
		s.part.Size = Vector3.new(0.12, 0.12, length * (0.6 + 0.4 * near))
		cframes[i] = CFrame.lookAt(s.pos, s.pos + dir)
	end
	workspace:BulkMoveTo(streakParts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
end)
