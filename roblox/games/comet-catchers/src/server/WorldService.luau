--!strict
-- Builds the world from Roblox primitives (Parts, neon, built-in materials):
-- a central hub and six floating observatory islands. No uploaded meshes,
-- images or audio, so every asset in the place is original by construction.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Format = require(Shared.Format)

local WorldService = {}

local PLOT_COUNT = 6
local PLOT_RADIUS = 140
local ISLAND_SIZE = Vector3.new(70, 6, 70)
local PEDESTAL_GRID = 4 -- 4 × 4 = 16 pedestal spots, more than any player can fill

export type Plot = {
	index: number,
	model: Model,
	island: BasePart,
	spawnCFrame: CFrame,
	pedestals: { BasePart },
	observatory: BasePart,
	sign: TextLabel,
	levelLabel: TextLabel,
	owner: Player?,
}

local plots: { Plot } = {}
local worldFolder: Folder

local function part(props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		(p :: any)[k] = v
	end
	return p
end

local function billboard(parent: Instance, offset: Vector3, size: UDim2, text: string): TextLabel
	local gui = Instance.new("BillboardGui")
	gui.Size = size
	gui.StudsOffset = offset
	gui.AlwaysOnTop = true
	gui.MaxDistance = 200
	gui.Parent = parent
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.4
	label.Text = text
	label.Parent = gui
	return label
end

local function buildHub()
	local hub = part({
		Name = "Hub",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(6, 90, 90),
		CFrame = CFrame.new(0, 0, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Material = Enum.Material.Slate,
		Color = Color3.fromRGB(70, 75, 110),
		Parent = worldFolder,
	})
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "HubSpawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(12, 1, 12)
	spawn.CFrame = CFrame.new(0, 3.5, 0)
	spawn.Material = Enum.Material.Neon
	spawn.Color = Color3.fromRGB(120, 180, 255)
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Parent = worldFolder
	billboard(hub, Vector3.new(0, 16, 0), UDim2.fromOffset(420, 70), "COMET CATCHERS")
end

local function buildBridge(from: Vector3, to: Vector3)
	local mid = (from + to) / 2
	local length = (to - from).Magnitude
	part({
		Name = "Bridge",
		Size = Vector3.new(8, 1, length),
		CFrame = CFrame.lookAt(mid, to),
		Material = Enum.Material.Glass,
		Transparency = 0.35,
		Color = Color3.fromRGB(160, 200, 255),
		Parent = worldFolder,
	})
end

local function buildPlot(index: number): Plot
	local angle = (index - 1) / PLOT_COUNT * math.pi * 2
	local center = Vector3.new(math.cos(angle) * PLOT_RADIUS, 0, math.sin(angle) * PLOT_RADIUS)
	local facing = CFrame.lookAt(center, Vector3.new(0, 0, 0))

	local model = Instance.new("Model")
	model.Name = "Plot" .. index
	model.Parent = worldFolder

	local island = part({
		Name = "Island",
		Size = ISLAND_SIZE,
		CFrame = facing,
		Material = Enum.Material.Grass,
		Color = Color3.fromHSV((index - 1) / PLOT_COUNT, 0.35, 0.75),
		Parent = model,
	})
	part({
		Name = "Underside",
		Size = Vector3.new(ISLAND_SIZE.X - 8, 18, ISLAND_SIZE.Z - 8),
		CFrame = facing * CFrame.new(0, -12, 0),
		Material = Enum.Material.Rock,
		Color = Color3.fromRGB(90, 80, 100),
		Parent = model,
	})
	model.PrimaryPart = island

	-- Pedestals in a grid on the half of the island away from the hub.
	local pedestals = {}
	local spacing = 12
	for row = 1, PEDESTAL_GRID do
		for col = 1, PEDESTAL_GRID do
			local x = (col - (PEDESTAL_GRID + 1) / 2) * spacing
			local z = 6 + (row - 1) * 7
			table.insert(pedestals, part({
				Name = "Pedestal" .. #pedestals + 1,
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(2, 5, 5),
				CFrame = facing * CFrame.new(x, ISLAND_SIZE.Y / 2 + 1, z) * CFrame.Angles(0, 0, math.rad(90)),
				Material = Enum.Material.Marble,
				Color = Color3.fromRGB(230, 230, 245),
				Transparency = 0.6,
				Parent = model,
			}))
		end
	end

	local observatory = part({
		Name = "Observatory",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(14, 12, 12),
		CFrame = facing * CFrame.new(-24, ISLAND_SIZE.Y / 2 + 7, -20) * CFrame.Angles(0, 0, math.rad(90)),
		Material = Enum.Material.Metal,
		Color = Color3.fromRGB(200, 205, 225),
		Parent = model,
	})
	part({
		Name = "Dome",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(13, 13, 13),
		CFrame = observatory.CFrame * CFrame.new(7, 0, 0),
		Material = Enum.Material.Glass,
		Transparency = 0.3,
		Color = Color3.fromRGB(120, 160, 255),
		Parent = model,
	})

	local signPost = part({
		Name = "Sign",
		Size = Vector3.new(14, 4, 1),
		CFrame = facing * CFrame.new(0, ISLAND_SIZE.Y / 2 + 6, -ISLAND_SIZE.Z / 2 + 4),
		Material = Enum.Material.Wood,
		Color = Color3.fromRGB(120, 90, 60),
		Parent = model,
	})
	local sign = billboard(signPost, Vector3.new(0, 4, 0), UDim2.fromOffset(300, 50), "Empty observatory — walk in to claim")
	local levelLabel = billboard(observatory, Vector3.new(0, 12, 0), UDim2.fromOffset(240, 40), "")

	buildBridge(Vector3.new(0, 2.5, 0) + (center.Unit * 45), center - center.Unit * (ISLAND_SIZE.Z / 2))

	return {
		index = index,
		model = model,
		island = island,
		spawnCFrame = facing * CFrame.new(0, ISLAND_SIZE.Y / 2 + 4, -ISLAND_SIZE.Z / 2 + 10),
		pedestals = pedestals,
		observatory = observatory,
		sign = sign,
		levelLabel = levelLabel,
		owner = nil,
	}
end

function WorldService.build()
	worldFolder = Instance.new("Folder")
	worldFolder.Name = "World"
	worldFolder.Parent = workspace
	workspace.FallenPartsDestroyHeight = -120
	buildHub()
	for i = 1, PLOT_COUNT do
		plots[i] = buildPlot(i)
	end
end

function WorldService.claim(player: Player): Plot?
	for _, plot in plots do
		if plot.owner == nil then
			plot.owner = player
			plot.sign.Text = player.DisplayName .. "'s Observatory"
			return plot
		end
	end
	return nil
end

function WorldService.release(plot: Plot)
	plot.owner = nil
	plot.sign.Text = "Empty observatory — walk in to claim"
	plot.levelLabel.Text = ""
	for _, pedestal in plot.pedestals do
		pedestal:ClearAllChildren()
		pedestal.Transparency = 0.6
	end
	for _, child in plot.model:GetChildren() do
		if child.Name == "Comet" then
			child:Destroy()
		end
	end
end

function WorldService.updateObservatory(plot: Plot, level: number, rebirths: number)
	plot.levelLabel.Text = ("Observatory Lv %d%s"):format(level, if rebirths > 0 then ("  ✦%d"):format(rebirths) else "")
end

-- Show the equipped Starlings on pedestals; unlocked-but-empty pedestals glow faintly.
function WorldService.showStarlings(plot: Plot, equipped: { string }, slots: number)
	for i, pedestal in plot.pedestals do
		pedestal:ClearAllChildren()
		pedestal.Transparency = if i <= slots then 0 else 0.6
		local species = equipped[i]
		if species then
			local def = Config.SPECIES[species]
			local orb = part({
				Name = "Starling",
				Shape = Enum.PartType.Ball,
				Size = Vector3.new(3, 3, 3),
				CFrame = CFrame.new(pedestal.Position + Vector3.new(0, 3.5, 0)),
				Material = Enum.Material.Neon,
				Color = Color3.fromRGB(def.color[1], def.color[2], def.color[3]),
				CanCollide = false,
				Parent = pedestal,
			})
			billboard(orb, Vector3.new(0, 2.6, 0), UDim2.fromOffset(150, 34), ("%s  +%s/s"):format(def.name, Format.short(def.income)))
			TweenService:Create(orb, TweenInfo.new(1.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {
				CFrame = orb.CFrame * CFrame.new(0, 0.8, 0),
			}):Play()
		end
	end
end

-- Drop one comet onto a random spot of the plot. `onCollect(player, position)` fires
-- once, for the plot owner only, when they touch it (or immediately on
-- landing if `magnet` is true).
function WorldService.dropComet(plot: Plot, magnet: boolean, onCollect: (Player, Vector3) -> (), color: Color3?)
	local half = ISLAND_SIZE / 2 - Vector3.new(6, 0, 6)
	local hx, hz = math.floor(half.X), math.floor(half.Z)
	local localPos = Vector3.new(math.random(-hx, hx), ISLAND_SIZE.Y / 2 + 1.5, math.random(-hz, hz))
	local landing = plot.island.CFrame * CFrame.new(localPos)

	local comet = part({
		Name = "Comet",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(2.5, 2.5, 2.5),
		CFrame = landing * CFrame.new(20, 90, 0),
		Material = Enum.Material.Neon,
		Color = color or Color3.fromRGB(255, 220, 120),
		CanCollide = false,
		Parent = plot.model,
	})
	if color then
		comet.Size = Vector3.new(4, 4, 4) -- a special comet should look special
	end
	local trail = Instance.new("Fire")
	trail.Color = Color3.fromRGB(255, 180, 80)
	trail.SecondaryColor = Color3.fromRGB(255, 255, 200)
	trail.Size = 4
	trail.Parent = comet

	local collected = false
	local function collect(player: Player)
		if collected or player ~= plot.owner then
			return
		end
		collected = true
		local position = comet.Position
		comet:Destroy()
		onCollect(player, position)
	end

	local fall = TweenService:Create(comet, TweenInfo.new(1.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = landing })
	fall.Completed:Connect(function()
		if collected or not comet.Parent then
			return
		end
		trail.Size = 2
		if magnet and plot.owner then
			collect(plot.owner)
			return
		end
		comet.Touched:Connect(function(hit)
			local character = hit:FindFirstAncestorOfClass("Model")
			local player = character and Players:GetPlayerFromCharacter(character)
			if player then
				collect(player)
			end
		end)
	end)
	fall:Play()

	task.delay(Config.COMET.despawnSeconds, function()
		if not collected and comet.Parent then
			comet:Destroy()
		end
	end)
end

return WorldService
