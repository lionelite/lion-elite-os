--!strict
-- Runs inside a real Roblox server through Open Cloud Luau execution, against
-- a saved place version (`npm run roblox:publish -- smoke`). It checks what
-- Lune cannot: that every module loads in the real engine, the world builds
-- from real Instances, and the live store matches Config.
--
-- It does not replace a playtest: there are no players, so touch, UI,
-- DataStore saves and purchases are not exercised. Returns a table; the
-- publisher fails the release when `ok` is false.

local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local problems: { string } = {}
local checks: { string } = {}

local function check(name: string, fn: () -> ())
	local ok, err = pcall(fn)
	if ok then
		table.insert(checks, name)
	else
		table.insert(problems, name .. ": " .. tostring(err))
	end
end

local Shared = ReplicatedStorage:WaitForChild("Shared", 10)
local Server = ServerScriptService:WaitForChild("Server", 10)
if not Shared or not Server then
	return { ok = false, problems = { "Shared or Server folder missing from the place" }, checks = {} }
end

local Config, StoreIds, Capsules
check("shared modules load", function()
	Config = require(Shared:WaitForChild("Config"))
	StoreIds = require(Shared:WaitForChild("StoreIds"))
	Capsules = require(Shared:WaitForChild("Capsules"))
	for _, name in { "Economy", "Receipts", "SessionLock", "Format", "Songs" } do
		require(Shared:WaitForChild(name))
	end
end)

check("server modules load", function()
	for _, name in { "DataService", "PurchaseService", "WorldService", "GameService" } do
		require(Server:WaitForChild(name))
	end
end)

check("capsule odds sum to 100%", function()
	for capsuleId in Config.CAPSULES do
		local total = 0
		for _, entry in Capsules.odds(Config, capsuleId, 1) do
			total += entry.chance
		end
		assert(math.abs(total - 1) < 1e-6, capsuleId .. " odds sum to " .. total)
	end
end)

local worldBuiltBy = "server script"
check("world builds", function()
	if not workspace:FindFirstChild("World") then
		worldBuiltBy = "smoke test"
		require(Server:WaitForChild("WorldService")).build()
	end
	local world = workspace:FindFirstChild("World")
	assert(world, "no World folder")
	for i = 1, 6 do
		assert(world:FindFirstChild("Plot" .. i), "Plot" .. i .. " missing")
	end
end)

check("sky songs render (route, lines, whale)", function()
	local WorldService = require(Server:WaitForChild("WorldService"))
	local plot = WorldService.getPlot(1)
	assert(plot, "no plot 1")
	WorldService.showRoute(plot, { "A", "B", "C" }, 2)
	WorldService.drawSongLine(plot, "A", "B")
	assert(#plot.route.lines:GetChildren() == 1, "song line not drawn")
	WorldService.setPostText(plot, "smoke")
	WorldService.showWhale(plot, #Config.WHALE.points)
	assert(plot.whale[1].Transparency == 0, "whale not lit")
	WorldService.clearSongLines(plot)
	WorldService.showRoute(plot, nil, 1)
	WorldService.showWhale(plot, 0)
	assert(#plot.route.lines:GetChildren() == 0, "lines not cleared")
end)

local function checkItem(kind: string, key: string, id: number?, price: number, infoType: Enum.InfoType)
	if not id or id == 0 then
		table.insert(problems, kind .. " " .. key .. " has no live id")
		return
	end
	local ok, info = pcall(MarketplaceService.GetProductInfo, MarketplaceService, id, infoType)
	if not ok then
		table.insert(problems, kind .. " " .. key .. ": GetProductInfo failed: " .. tostring(info))
	elseif info.PriceInRobux ~= price then
		table.insert(problems, ("%s %s: live price %s, config %d"):format(kind, key, tostring(info.PriceInRobux), price))
	elseif not info.IsForSale then
		table.insert(problems, kind .. " " .. key .. " is not for sale")
	end
end

if Config and StoreIds then
	for key, pass in Config.PASSES do
		checkItem("pass", key, StoreIds.passes[key], pass.price, Enum.InfoType.GamePass)
	end
	for key, product in Config.PRODUCTS do
		checkItem("product", key, StoreIds.products[key], product.price, Enum.InfoType.Product)
	end
	table.insert(checks, "store ids and prices checked")
end

return {
	ok = #problems == 0,
	problems = problems,
	checks = checks,
	worldBuiltBy = worldBuiltBy,
	placeVersion = game.PlaceVersion,
}
