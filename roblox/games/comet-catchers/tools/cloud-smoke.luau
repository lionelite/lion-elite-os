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
	for _, name in { "Economy", "Receipts", "SessionLock", "Format", "Songs", "Levels" } do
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

check("galaxy zones build and can be crossed", function()
	local WorldService = require(Server:WaitForChild("WorldService"))
	local Levels = require(Shared:WaitForChild("Levels"))
	local zones = WorldService.getZones()
	local expected = 0
	for _, def in Config.ZONES do
		if def.platforms then
			expected += 1
		end
	end
	assert(#zones == expected, ("%d zones built, %d configured"):format(#zones, expected))
	-- Hub pads: one per course, tagged with the course it launches to.
	local pads = {}
	for _, d in workspace.World:GetDescendants() do
		if d.Name == "LaunchPad" and d:GetAttribute("Zone") then
			pads[d:GetAttribute("Zone")] = d:GetAttribute("Course")
		end
	end
	-- Every hop is within reach at Rank 1 (run-up jump + double jump), so a
	-- brand-new player can clear every level.
	local reach = Levels.walkSpeed(Config, 1) * (2 * 53 + 2 * Levels.doubleJumpPower(Config, 1)) / workspace.Gravity
	for _, zone in zones do
		local def = zone.def
		assert(#zone.platforms == def.platforms, def.id .. ": platform count")
		assert(pads[def.id] == def.course, def.id .. ": no hub pad for Level " .. tostring(def.course))
		assert(zone.beacon:GetAttribute("Beacon") == def.id, def.id .. ": beacon not tagged")
		for i = 2, #zone.platforms do
			local a, b = zone.platforms[i - 1], zone.platforms[i]
			local centre = Vector3.new(b.Position.X - a.Position.X, 0, b.Position.Z - a.Position.Z).Magnitude
			local edge = centre - (a.Size.X + b.Size.X) / 2 + 6 -- + worst-case slide of a moving platform
			assert(edge < reach * 0.75, ("%s hop %d: %.0f studs vs reach %.0f"):format(def.id, i, edge, reach))
		end
		assert(WorldService.inZone(zone, zone.platforms[3].Position + Vector3.new(0, 4, 0)), def.id .. ": run not inside its own zone")
		assert(not WorldService.inZone(zone, Vector3.new(0, 4, 0)), def.id .. ": hub counted as inside the zone")
	end
	-- Engine-side: a zone comet and a meteor spawn without errors.
	local caught = false
	WorldService.dropZoneComet(zones[1], function()
		return true
	end, function()
		caught = true
	end, true)
	if zones[#zones].def.meteors then
		WorldService.dropMeteor(zones[#zones])
	end
	task.wait(2)
	local comets = 0
	for _, c in zones[1].model:GetChildren() do
		if c.Name == "Comet" then
			comets += 1
		end
	end
	assert(comets == 1 and not caught, "zone comet did not land")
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
