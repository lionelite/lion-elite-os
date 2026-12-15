--!strict
-- Client UI, built in code (no uploaded images). The client renders state
-- the server pushes and sends requests; it decides nothing.

local AdService = game:GetService("AdService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Format = require(Shared.Format)

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local Action = remotes:WaitForChild("Action") :: RemoteFunction
local StateEvent = remotes:WaitForChild("State") :: RemoteEvent
local ToastEvent = remotes:WaitForChild("Toast") :: RemoteEvent
local RevealEvent = remotes:WaitForChild("Reveal") :: RemoteEvent
local PopEvent = remotes:WaitForChild("Pop") :: RemoteEvent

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
}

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
	b.Parent = parent
	return b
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
hud.Size = UDim2.fromOffset(300, 128)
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

local bar = Instance.new("Frame")
bar.BackgroundTransparency = 1
bar.AnchorPoint = Vector2.new(0.5, 1)
bar.Position = UDim2.new(0.5, 0, 1, -12)
bar.Size = UDim2.fromOffset(620, 54)
bar.Parent = gui

-- Phones: shrink the bar so it never reaches the thumbstick (bottom-left) or
-- jump button (bottom-right) zones — at most 55% of the screen width.
local barScale = Instance.new("UIScale")
barScale.Parent = bar
local function fitBar()
	local width = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize.X or 1280
	barScale.Scale = math.min(1, width * 0.55 / 620)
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

-- Buttons --------------------------------------------------------------------

upgradeBtn.Activated:Connect(function()
	request("buyUpgrade")
end)
capsulesBtn.Activated:Connect(function()
	storePanel.Visible = false
	capsulePanel.Visible = not capsulePanel.Visible
	if capsulePanel.Visible then
		renderCapsules()
	end
end)
storeBtn.Activated:Connect(function()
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

-- State --------------------------------------------------------------------

StateEvent.OnClientEvent:Connect(function(state)
	stardustLabel.Text = Format.short(state.stardust) .. " Stardust"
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
	novaBtn.BackgroundColor3 = if state.stardust >= state.supernovaCost then Color3.fromRGB(200, 100, 255) else Color3.fromRGB(90, 60, 120)
	dailyBtn.Text = if state.dailyReady then "Daily!" else ("Streak %d"):format(state.dailyStreak)
	dailyBtn.BackgroundColor3 = if state.dailyReady then THEME.accent else THEME.panel2
end)

-- Starling reveal: the game's main "something happened" moment. Rarer
-- Starlings get a bigger card and a longer hold.
local RARITY_TIER = { Common = 1, Uncommon = 2, Rare = 3, Epic = 4, Legendary = 5, Mythic = 6 }
local revealQueue = {}
local revealing = false

local function showReveal(info)
	local tier = RARITY_TIER[info.rarity] or 1
	local color = Color3.fromRGB(info.color[1], info.color[2], info.color[3])
	local card = Instance.new("Frame")
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.42)
	card.Size = UDim2.fromOffset(0, 0)
	card.BackgroundColor3 = THEME.panel
	corner(card, 18)
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = 2 + tier
	stroke.Parent = card
	card.Parent = gui
	local orb = Instance.new("Frame")
	orb.AnchorPoint = Vector2.new(0.5, 0.5)
	orb.Position = UDim2.fromScale(0.5, 0.36)
	orb.Size = UDim2.fromScale(0.34, 0.42)
	orb.BackgroundColor3 = color
	corner(orb, 999)
	local ratio = Instance.new("UIAspectRatioConstraint")
	ratio.Parent = orb
	orb.Parent = card
	label(card, info.rarity:upper(), UDim2.new(1, -20, 0.12, 0), UDim2.fromScale(0.03, 0.62), { TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = color })
	label(card, info.name, UDim2.new(1, -20, 0.14, 0), UDim2.fromScale(0.03, 0.73), { TextXAlignment = Enum.TextXAlignment.Center })
	label(card, ("+%s Stardust/s  ·  from %s"):format(Format.short(info.income), info.source), UDim2.new(1, -20, 0.08, 0), UDim2.fromScale(0.03, 0.88), { TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = THEME.muted })

	local size = UDim2.fromOffset(240 + tier * 20, 260 + tier * 20)
	TweenService:Create(card, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = size }):Play()
	TweenService:Create(orb, TweenInfo.new(0.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Size = UDim2.fromScale(0.4, 0.48) }):Play()
	task.wait(1.4 + tier * 0.35)
	TweenService:Create(card, TweenInfo.new(0.2), { Size = UDim2.fromOffset(0, 0) }):Play()
	task.wait(0.22)
	card:Destroy()
end

RevealEvent.OnClientEvent:Connect(function(info)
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

-- Floating "+N" at the spot the comet was caught, rising and fading in ~1 s.
PopEvent.OnClientEvent:Connect(function(info)
	local anchor = Instance.new("Part")
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Position = info.position
	anchor.Parent = workspace
	local board = Instance.new("BillboardGui")
	board.Size = UDim2.fromOffset(160, 44)
	board.AlwaysOnTop = true
	board.StudsOffset = Vector3.new(0, 2, 0)
	board.Parent = anchor
	local text = label(board, "+" .. Format.short(info.amount), UDim2.fromScale(1, 1), UDim2.new(), {
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = THEME.accent,
		TextStrokeTransparency = 0.3,
	})
	TweenService:Create(board, TweenInfo.new(1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { StudsOffset = Vector3.new(0, 6, 0) }):Play()
	TweenService:Create(text, TweenInfo.new(1, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	task.delay(1.05, function()
		anchor:Destroy()
	end)
end)

-- First-session hint, once.
task.delay(4, function()
	toast("Catch falling comets on your island for Stardust!")
	task.wait(4)
	toast("Starlings on your pedestals earn Stardust every second.")
	request("finishTutorial")
end)
