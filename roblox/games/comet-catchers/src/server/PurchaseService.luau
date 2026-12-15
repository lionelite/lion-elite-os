--!strict
-- Game passes, developer products and the paid-random-items policy.
--
-- Rules this file enforces:
--   * A product or pass whose id is still 0 (not created on Roblox) is never prompted.
--   * ProcessReceipt is idempotent (Shared.Receipts) and grants only after a durable save.
--   * Paid random items (the Comet Core Capsule) and the Stardust packs that
--     could fund Stardust capsules are refused for any player whose
--     PolicyService entry says paid random items are restricted. If the
--     policy lookup fails, the player is treated as restricted: fail closed.

local MarketplaceService = game:GetService("MarketplaceService")
local PolicyService = game:GetService("PolicyService")
local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Economy = require(Shared.Economy)
local Receipts = require(Shared.Receipts)
local StoreIds = require(Shared.StoreIds)

local DataService = require(script.Parent.DataService)

local PurchaseService = {}

local owned: { [Player]: { [string]: boolean } } = {}
local restricted: { [Player]: boolean } = {}
local grantHandlers: { [string]: (Player, any, any) -> boolean } = {}
local onChanged: (Player) -> () = function(_player: Player) end

-- Live ids come from StoreIds (generated at publish from the live store).
-- Anything without one keeps id 0 and is never prompted.
for passKey, pass in Config.PASSES do
	pass.id = StoreIds.passes[passKey] or 0
end
for productKey, product in Config.PRODUCTS do
	product.id = StoreIds.products[productKey] or 0
end

-- product id → key, built once (ids of 0 are skipped: not live yet)
local productById: { [number]: string } = {}
for productKey, product in Config.PRODUCTS do
	if product.id ~= 0 then
		productById[product.id] = productKey
	end
end

function PurchaseService.perks(player: Player): Economy.Perks
	local perks = Economy.noPerks()
	local mine = owned[player] or {}
	for passKey, pass in Config.PASSES do
		if mine[passKey] then
			if pass.kind == "incomeMult" then
				perks.incomeMult *= pass.value
			elseif pass.kind == "slots" then
				perks.extraSlots += pass.value
			elseif pass.kind == "luck" then
				perks.luck *= pass.value
			end
		end
	end
	perks.vip = mine.vip == true
	return perks
end

function PurchaseService.owns(player: Player, passKey: string): boolean
	return (owned[player] or {})[passKey] == true
end

function PurchaseService.isPaidRandomRestricted(player: Player): boolean
	local value = restricted[player]
	if value == nil then
		return true -- not looked up yet: fail closed
	end
	return value
end

-- Store listing for the client: what can be bought, at what price, and why not.
function PurchaseService.catalog(player: Player)
	local restrictedHere = PurchaseService.isPaidRandomRestricted(player)
	local passes, products = {}, {}
	for passKey, pass in Config.PASSES do
		table.insert(passes, {
			key = passKey,
			name = pass.name,
			id = pass.id,
			price = pass.price,
			perks = pass.perks,
			owned = PurchaseService.owns(player, passKey),
			live = pass.id ~= 0,
		})
	end
	for productKey, product in Config.PRODUCTS do
		local blocked = restrictedHere and (product.paidRandom or product.kind == "stardustSeconds")
		table.insert(products, {
			key = productKey,
			id = product.id,
			label = product.label,
			price = product.price,
			paidRandom = product.paidRandom == true,
			live = product.id ~= 0,
			available = not blocked,
		})
	end
	return { passes = passes, products = products, paidRandomRestricted = restrictedHere }
end

function PurchaseService.promptPass(player: Player, passKey: string): (boolean, string?)
	local pass = Config.PASSES[passKey]
	if not pass then
		return false, "UNKNOWN"
	end
	if pass.id == 0 then
		return false, "NOT_LIVE"
	end
	MarketplaceService:PromptGamePassPurchase(player, pass.id)
	return true, nil
end

function PurchaseService.promptProduct(player: Player, productKey: string): (boolean, string?)
	local product = Config.PRODUCTS[productKey]
	if not product then
		return false, "UNKNOWN"
	end
	if product.id == 0 then
		return false, "NOT_LIVE"
	end
	if PurchaseService.isPaidRandomRestricted(player) and (product.paidRandom or product.kind == "stardustSeconds") then
		return false, "RESTRICTED_REGION"
	end
	MarketplaceService:PromptProductPurchase(player, product.id)
	return true, nil
end

-- `handlers[kind](player, profile, product) -> boolean` applies one product.
function PurchaseService.setGrantHandlers(handlers: { [string]: (Player, any, any) -> boolean }, changed: (Player) -> ())
	grantHandlers = handlers
	onChanged = changed
end

local function refreshPasses(player: Player)
	local mine = {}
	for passKey, pass in Config.PASSES do
		if pass.id ~= 0 then
			local ok, has = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, pass.id)
			mine[passKey] = ok and has == true
		end
	end
	owned[player] = mine
end

local function refreshPolicy(player: Player)
	local ok, info = pcall(PolicyService.GetPolicyInfoForPlayerAsync, PolicyService, player)
	restricted[player] = not ok or (info :: any).ArePaidRandomItemsRestricted ~= false
end

function PurchaseService.onPlayerAdded(player: Player)
	refreshPolicy(player)
	refreshPasses(player)
end

local function processReceipt(receipt)
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	local productKey = productById[receipt.ProductId]
	if not player or not productKey then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local product = Config.PRODUCTS[productKey]
	local profile = DataService.get(player)
	if not profile then
		-- Still loading (a Join with Reward receipt arrives at join). Roblox retries.
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local handler = grantHandlers[product.kind]
	if not handler then
		warn("[PurchaseService] no grant handler for " .. product.kind)
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	-- Re-check policy at grant time, not only at prompt time.
	if (product.paidRandom or product.kind == "stardustSeconds") and PurchaseService.isPaidRandomRestricted(player) then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	local outcome = Receipts.process(profile, tostring(receipt.PurchaseId), function(p)
		return handler(player, p, product)
	end, function()
		return DataService.save(player)
	end)

	if outcome == "granted" or outcome == "already_granted" then
		onChanged(player)
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	return Enum.ProductPurchaseDecision.NotProcessedYet
end

function PurchaseService.start()
	MarketplaceService.ProcessReceipt = processReceipt

	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, purchased)
		if not purchased then
			return
		end
		for passKey, pass in Config.PASSES do
			if pass.id == passId then
				owned[player] = owned[player] or {}
				owned[player][passKey] = true
				local handler = grantHandlers["pass:" .. pass.kind]
				local profile = DataService.get(player)
				if handler and profile then
					handler(player, profile, pass)
				end
				onChanged(player)
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		owned[player] = nil
		restricted[player] = nil
	end)
end

return PurchaseService
