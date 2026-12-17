--!strict
-- Builds the world from Roblox primitives (Parts, neon, built-in materials):
-- a central hub and six floating observatory islands. No uploaded meshes,
-- images or audio, so every asset in the place is original by construction.

local Lighting = game:GetService("Lighting")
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
	route: { post: BasePart, prompt: ProximityPrompt, label: TextLabel, markers: { [string]: BasePart }, lines: Folder },
	whale: { BasePart },
	whaleLines: Folder,
}

local plots: { Plot } = {}
local markerHandler: (Player, Plot, string) -> () = function(_player, _plot, _letter) end
local postHandler: (Player, Plot) -> () = function(_player, _plot) end

function WorldService.setRouteHandlers(onMarker: (Player, Plot, string) -> (), onPost: (Player, Plot) -> ())
	markerHandler = onMarker
	postHandler = onPost
end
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

local function light(parent: Instance, color: Color3, range: number, brightness: number)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Shadows = false
	l.Parent = parent
end

local function sparkleEmitter(parent: Instance, color: Color3, rate: number): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Color = ColorSequence.new(color, Color3.new(1, 1, 1))
	e.LightEmission = 1
	e.Rate = rate
	e.Lifetime = NumberRange.new(0.6, 1.2)
	e.Speed = NumberRange.new(1, 3)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
	e.Transparency = NumberSequence.new(0, 1)
	e.Parent = parent
	return e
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

-- A launch pad flings the player along a ballistic arc to `target` (the
-- client applies the velocity; the server only places the pad).
local function launchPad(at: CFrame, target: Vector3, color: Color3, name: string)
	local pad = part({
		Name = "LaunchPad",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(1, 9, 9),
		CFrame = at * CFrame.Angles(0, 0, math.rad(90)),
		Material = Enum.Material.Neon,
		Color = color,
		Parent = worldFolder,
	})
	pad:SetAttribute("LaunchTarget", target)
	light(pad, color, 14, 2)
	sparkleEmitter(pad, color, 6)
	billboard(pad, Vector3.new(0, 5, 0), UDim2.fromOffset(160, 32), name)
	return pad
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
	-- The place file ships a HubSpawn so there is a floor even before (or
	-- without) this script; adopt it rather than adding a second spawn.
	local existing = workspace:FindFirstChild("HubSpawn")
	local spawn = if existing and existing:IsA("SpawnLocation") then existing else Instance.new("SpawnLocation")
	spawn.Name = "HubSpawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(12, 1, 12)
	spawn.CFrame = CFrame.new(0, 3.5, 0)
	spawn.Material = Enum.Material.Neon
	spawn.Color = Color3.fromRGB(120, 180, 255)
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Parent = worldFolder
	billboard(hub, Vector3.new(0, 22, 0), UDim2.fromOffset(420, 70), "COMET CATCHERS")

	-- Centrepiece: a slowly turning crystal over the spawn (the client spins
	-- anything with the Spin attribute, so the server sends no motion).
	local crystal = part({
		Name = "HubCrystal",
		Size = Vector3.new(5, 9, 5),
		CFrame = CFrame.new(0, 14, 0) * CFrame.Angles(0, 0, math.rad(45)),
		Material = Enum.Material.Neon,
		Color = Color3.fromRGB(140, 200, 255),
		CanCollide = false,
		Parent = worldFolder,
	})
	crystal:SetAttribute("Spin", 40)
	crystal:SetAttribute("Bob", 1.5)
	light(crystal, Color3.fromRGB(140, 200, 255), 40, 3)
	sparkleEmitter(crystal, Color3.fromRGB(180, 220, 255), 12)
	for i = 1, 3 do
		local ring = part({
			Name = "HubRing",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.6, 14 + i * 6, 14 + i * 6),
			CFrame = CFrame.new(0, 14, 0) * CFrame.Angles(math.rad(30 * i), 0, math.rad(90)),
			Material = Enum.Material.ForceField,
			Color = Color3.fromHSV(0.55 + i * 0.08, 0.6, 1),
			CanCollide = false,
			CastShadow = false,
			Parent = worldFolder,
		})
		ring:SetAttribute("Spin", (if i % 2 == 0 then -1 else 1) * (15 + i * 10))
	end
	-- Glowing rim so the hub edge reads at night.
	for i = 0, 23 do
		local a = i / 24 * math.pi * 2
		local pos = Vector3.new(math.cos(a) * 44, 3.6, math.sin(a) * 44)
		local lamp = part({
			Name = "RimLight",
			Size = Vector3.new(1.4, 1.2, 1.4),
			CFrame = CFrame.new(pos),
			Material = Enum.Material.Neon,
			Color = Color3.fromHSV(i / 24, 0.5, 1),
			CanCollide = false,
			CastShadow = false,
			Parent = worldFolder,
		})
		if i % 4 == 0 then
			light(lamp, lamp.Color, 16, 1)
		end
	end
end

-- Distant stars and drifting rocks: cheap (anchored, no collision, no shadow)
-- but they turn a black void into a place.
local function buildSky()
	local rng = Random.new(7)
	for _ = 1, 220 do
		local dir = rng:NextUnitVector()
		if dir.Y < -0.2 then
			dir = Vector3.new(dir.X, -dir.Y, dir.Z)
		end
		local size = rng:NextNumber(1.5, 4.5)
		part({
			Name = "Star",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(size, size, size),
			CFrame = CFrame.new(dir * rng:NextNumber(450, 600)),
			Material = Enum.Material.Neon,
			Color = Color3.fromHSV(rng:NextNumber(0.5, 0.75), rng:NextNumber(0, 0.4), 1),
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
			Parent = worldFolder,
		})
	end
	for i = 1, 14 do
		local a = i / 14 * math.pi * 2 + rng:NextNumber(-0.2, 0.2)
		local r = rng:NextNumber(220, 320)
		local size = rng:NextNumber(6, 18)
		local rock = part({
			Name = "Asteroid",
			Size = Vector3.new(size, size * rng:NextNumber(0.6, 1), size * rng:NextNumber(0.6, 1)),
			CFrame = CFrame.new(math.cos(a) * r, rng:NextNumber(-40, 70), math.sin(a) * r)
				* CFrame.Angles(rng:NextNumber(0, 6), rng:NextNumber(0, 6), rng:NextNumber(0, 6)),
			Material = Enum.Material.Basalt,
			Color = Color3.fromRGB(90, 85, 110),
			CanCollide = false,
			CastShadow = false,
			Parent = worldFolder,
		})
		rock:SetAttribute("Spin", rng:NextNumber(-12, 12))
		rock:SetAttribute("Bob", rng:NextNumber(2, 5))
	end
end

-- Night-sky look from built-in post effects only (no uploaded textures).
local function buildLighting()
	Lighting.ClockTime = 0
	Lighting.Brightness = 2
	Lighting.Ambient = Color3.fromRGB(70, 70, 110)
	Lighting.OutdoorAmbient = Color3.fromRGB(90, 90, 140)
	Lighting.EnvironmentDiffuseScale = 0.6
	Lighting.EnvironmentSpecularScale = 0.6
	local function effect(className: string, props: { [string]: any })
		local e = Lighting:FindFirstChildOfClass(className) or Instance.new(className)
		for k, v in props do
			(e :: any)[k] = v
		end
		e.Parent = Lighting
	end
	effect("Atmosphere", { Density = 0.12, Offset = 0, Color = Color3.fromRGB(110, 90, 190), Decay = Color3.fromRGB(40, 30, 90), Glare = 0.3, Haze = 0.6 })
	effect("BloomEffect", { Intensity = 1.1, Size = 30, Threshold = 0.85 })
	effect("ColorCorrectionEffect", { Saturation = 0.2, Contrast = 0.08, TintColor = Color3.fromRGB(235, 235, 255) })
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

	-- Glowing island rim, a light in the observatory and crystal clusters.
	local hue = (index - 1) / PLOT_COUNT
	local rimColor = Color3.fromHSV(hue, 0.6, 1)
	for _, side in { Vector3.new(0, 0, 1), Vector3.new(0, 0, -1), Vector3.new(1, 0, 0), Vector3.new(-1, 0, 0) } do
		local alongX = side.X == 0
		part({
			Name = "Rim",
			Size = if alongX then Vector3.new(ISLAND_SIZE.X, 0.6, 0.8) else Vector3.new(0.8, 0.6, ISLAND_SIZE.Z),
			CFrame = facing * CFrame.new(side * (ISLAND_SIZE.X / 2) + Vector3.new(0, ISLAND_SIZE.Y / 2, 0)),
			Material = Enum.Material.Neon,
			Color = rimColor,
			CanCollide = false,
			CastShadow = false,
			Parent = model,
		})
	end
	light(observatory, Color3.fromRGB(150, 180, 255), 30, 2)
	local rng = Random.new(index)
	for c = 1, 5 do
		local corner = facing * CFrame.new(rng:NextNumber(-30, 30), ISLAND_SIZE.Y / 2, if c % 2 == 0 then -30 else 31)
		for k = 1, 3 do
			local h = rng:NextNumber(3, 7)
			part({
				Name = "Crystal",
				Size = Vector3.new(1.4, h, 1.4),
				CFrame = corner * CFrame.new(k * 1.2 - 2.4, h / 2 - 0.5, 0) * CFrame.Angles(rng:NextNumber(-0.4, 0.4), rng:NextNumber(0, 3), rng:NextNumber(-0.4, 0.4)),
				Material = Enum.Material.Neon,
				Color = Color3.fromHSV((hue + rng:NextNumber(-0.06, 0.06)) % 1, 0.55, 1),
				CanCollide = false,
				CastShadow = false,
				Parent = model,
			})
		end
	end

	-- Sky song route: a post and six note rings around ROUTE.center.
	local rc = Config.ROUTE.center
	local routeCenter = facing * CFrame.new(rc[1], ISLAND_SIZE.Y / 2, rc[2])
	local post = part({
		Name = "SongPost",
		Size = Vector3.new(1.6, 7, 1.6),
		CFrame = routeCenter * CFrame.new(0, 3.5, 0),
		Material = Enum.Material.Neon,
		Color = Color3.fromRGB(255, 215, 120),
		Parent = model,
	})
	light(post, Color3.fromRGB(255, 215, 120), 14, 1.5)
	local routeLabel = billboard(post, Vector3.new(0, 5.5, 0), UDim2.fromOffset(220, 40), "Sky Songs")
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Play a song"
	prompt.ObjectText = "Sky Songs"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = post
	local markers: { [string]: BasePart } = {}
	local plotRef: Plot
	for letter, m in Config.ROUTE.markers do
		local ring = part({
			Name = "Marker_" .. letter,
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.4, Config.ROUTE.ringRadius * 2, Config.ROUTE.ringRadius * 2),
			CFrame = routeCenter * CFrame.new(m[1], 0.25, m[2]) * CFrame.Angles(0, 0, math.rad(90)),
			Material = Enum.Material.Neon,
			Color = Color3.fromHSV(m[3] / 14, 0.45, 1),
			Transparency = 0.85,
			CanCollide = false,
			CastShadow = false,
			Parent = model,
		})
		ring:SetAttribute("Marker", letter)
		local tall = part({
			Name = "MarkerHitbox",
			Size = Vector3.new(Config.ROUTE.ringRadius * 1.6, 6, Config.ROUTE.ringRadius * 1.6),
			CFrame = routeCenter * CFrame.new(m[1], 3, m[2]),
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			Parent = model,
		})
		tall.Touched:Connect(function(hit)
			local character = hit:FindFirstAncestorOfClass("Model")
			local player = character and Players:GetPlayerFromCharacter(character)
			if player and plotRef and player == plotRef.owner then
				markerHandler(player, plotRef, letter)
			end
		end)
		markers[letter] = ring
	end
	local lines = Instance.new("Folder")
	lines.Name = "SongLines"
	lines.Parent = model

	-- The sky whale: 12 dim anchor stars above the island, lit by stamps.
	local whale = {}
	local w = Config.WHALE
	for i, pt in w.points do
		local star = part({
			Name = "WhaleStar",
			Shape = Enum.PartType.Ball,
			Size = if i == #w.points then Vector3.new(2.4, 2.4, 2.4) else Vector3.new(1.6, 1.6, 1.6),
			CFrame = facing * CFrame.new((pt[1] - 5) * w.scale, w.height + (pt[2] - 4) * w.scale, 8),
			Material = Enum.Material.Neon,
			Color = Color3.fromRGB(170, 190, 255),
			Transparency = 0.8,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
			Parent = model,
		})
		table.insert(whale, star)
	end
	local whaleLines = Instance.new("Folder")
	whaleLines.Name = "WhaleLines"
	whaleLines.Parent = model

	-- Launch pads both ways: hub → this island, and this island → hub.
	local hubPadAt = CFrame.new(center.Unit * 32 + Vector3.new(0, 3.1, 0))
	launchPad(hubPadAt, (facing * CFrame.new(0, ISLAND_SIZE.Y / 2 + 3, -ISLAND_SIZE.Z / 2 + 14)).Position, rimColor, "Launch → Island " .. index)
	launchPad(facing * CFrame.new(16, ISLAND_SIZE.Y / 2 + 0.1, -ISLAND_SIZE.Z / 2 + 6), Vector3.new(0, 6, 0) + center.Unit * 12, Color3.fromRGB(140, 200, 255), "Launch → Hub")

	local plot: Plot = {
		index = index,
		model = model,
		island = island,
		spawnCFrame = facing * CFrame.new(0, ISLAND_SIZE.Y / 2 + 4, -ISLAND_SIZE.Z / 2 + 10),
		pedestals = pedestals,
		observatory = observatory,
		sign = sign,
		levelLabel = levelLabel,
		owner = nil,
		route = { post = post, prompt = prompt, label = routeLabel, markers = markers, lines = lines },
		whale = whale,
		whaleLines = whaleLines,
	}
	plotRef = plot
	prompt.Triggered:Connect(function(player)
		if player == plot.owner then
			postHandler(player, plot)
		end
	end)
	return plot
end

local buildZones: () -> () -- defined with the zones, below

function WorldService.build()
	worldFolder = Instance.new("Folder")
	worldFolder.Name = "World"
	worldFolder.Parent = workspace
	-- FallenPartsDestroyHeight is set in the place file (default.project.json):
	-- game scripts lack the PluginOrOpenCloud capability needed to write it.
	buildLighting()
	buildHub()
	buildSky()
	for i = 1, PLOT_COUNT do
		plots[i] = buildPlot(i)
	end
	buildZones()
end

-- Read-only access for the cloud smoke test.
function WorldService.getPlot(index: number): Plot?
	return plots[index]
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
	WorldService.clearSongLines(plot)
	WorldService.showRoute(plot, nil, 1)
	WorldService.showWhale(plot, 0)
	WorldService.setPostText(plot, "Sky Songs")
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

-- Route display: the target ring solid, the one after it half-lit, the rest
-- dim. `route` nil = no song playing.
function WorldService.showRoute(plot: Plot, route: { string }?, index: number)
	for letter, ring in plot.route.markers do
		local t = 0.85
		if route then
			if route[index] == letter then
				t = 0
			elseif route[index + 1] == letter then
				t = 0.5
			end
		end
		ring.Transparency = t
	end
end

local function beamBetween(a: BasePart, b: BasePart, color: Color3, width: number, parent: Instance)
	local a0 = Instance.new("Attachment")
	a0.Parent = a
	local a1 = Instance.new("Attachment")
	a1.Parent = b
	local beam = Instance.new("Beam")
	beam.Attachment0 = a0
	beam.Attachment1 = a1
	beam.Width0 = width
	beam.Width1 = width
	beam.FaceCamera = true
	beam.LightEmission = 1
	beam.Color = ColorSequence.new(color)
	beam.Parent = parent
	-- Attachments live on the parts; remember them so clearing removes them.
	a0:SetAttribute("SongLine", true)
	a1:SetAttribute("SongLine", true)
end

function WorldService.drawSongLine(plot: Plot, from: string, to: string)
	beamBetween(plot.route.markers[from], plot.route.markers[to], Color3.fromRGB(255, 225, 150), 0.6, plot.route.lines)
end

function WorldService.clearSongLines(plot: Plot)
	plot.route.lines:ClearAllChildren()
	for _, ring in plot.route.markers do
		for _, child in ring:GetChildren() do
			if child:IsA("Attachment") and child:GetAttribute("SongLine") then
				child:Destroy()
			end
		end
	end
end

function WorldService.setPostText(plot: Plot, text: string)
	plot.route.label.Text = text
end

-- Light `count` whale stars and join the lit ones.
function WorldService.showWhale(plot: Plot, count: number)
	plot.whaleLines:ClearAllChildren()
	for _, star in plot.whale do
		for _, child in star:GetChildren() do
			child:Destroy()
		end
	end
	for i, star in plot.whale do
		local lit = i <= count
		star.Transparency = if lit then 0 else 0.8
		star.Color = if lit then Color3.fromRGB(150, 220, 255) else Color3.fromRGB(170, 190, 255)
		-- The eye (last point) is detached: no line into it.
		if lit and i > 1 and i < #plot.whale then
			beamBetween(plot.whale[i - 1], star, Color3.fromRGB(140, 210, 255), 0.5, plot.whaleLines)
		end
	end
	if count >= #plot.whale then
		light(plot.whale[#plot.whale], Color3.fromRGB(150, 220, 255), 30, 3)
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
-- One comet: a telegraphed fall, a landing shockwave, an idle bob, and a
-- single collect. Shared by home islands and galaxy zones.
type CometOptions = {
	parent: Instance,
	landing: CFrame,
	golden: boolean?,
	color: Color3?,
	despawnSeconds: number,
	canCollect: (Player) -> boolean,
	onCollect: (Player, Vector3, boolean) -> (),
	autoCollect: Player?, -- Comet Magnet: collected for this player on landing
}

local function spawnComet(o: CometOptions)
	local landing = o.landing
	local golden = o.golden == true
	local special = golden or o.color ~= nil
	local tint = o.color or (if golden then Color3.fromRGB(255, 200, 40) else Color3.fromRGB(255, 225, 140))

	-- Telegraph: a glowing ring where it will land, so players run to it.
	local marker = part({
		Name = "CometMarker",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.2, 2, 2),
		CFrame = landing * CFrame.new(0, -1.6, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Material = Enum.Material.Neon,
		Color = tint,
		Transparency = 0.3,
		CanCollide = false,
		CanQuery = false,
		CastShadow = false,
		Parent = o.parent,
	})
	TweenService:Create(marker, TweenInfo.new(1.4), { Size = Vector3.new(0.2, if special then 10 else 7, if special then 10 else 7), Transparency = 0.6 }):Play()

	local comet = part({
		Name = "Comet",
		Shape = Enum.PartType.Ball,
		Size = if special then Vector3.new(4.5, 4.5, 4.5) else Vector3.new(3, 3, 3),
		CFrame = landing * CFrame.new(20, 90, 0),
		Material = Enum.Material.Neon,
		Color = tint,
		CanCollide = false,
		Parent = o.parent,
	})
	comet:SetAttribute("Golden", golden)
	light(comet, tint, if special then 22 else 12, if special then 4 else 2)
	local trail = Instance.new("Fire")
	trail.Color = if golden then Color3.fromRGB(255, 170, 30) else Color3.fromRGB(255, 180, 80)
	trail.SecondaryColor = Color3.fromRGB(255, 255, 200)
	trail.Size = if special then 7 else 4
	trail.Parent = comet
	if special then
		local sparkles = Instance.new("Sparkles")
		sparkles.SparkleColor = tint
		sparkles.Parent = comet
	end

	local collected = false
	local function collect(player: Player)
		if collected or not o.canCollect(player) then
			return
		end
		collected = true
		local position = comet.Position
		comet:Destroy()
		o.onCollect(player, position, golden)
	end

	local fall = TweenService:Create(comet, TweenInfo.new(1.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = landing })
	fall.Completed:Connect(function()
		marker:Destroy()
		if collected or not comet.Parent then
			return
		end
		trail.Size = if special then 3 else 1.5
		-- Impact shockwave.
		local wave = part({
			Name = "Shockwave",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.3, 2, 2),
			CFrame = landing * CFrame.new(0, -1.6, 0) * CFrame.Angles(0, 0, math.rad(90)),
			Material = Enum.Material.Neon,
			Color = tint,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
			Parent = o.parent,
		})
		TweenService:Create(wave, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.new(0.3, 16, 16), Transparency = 1 }):Play()
		task.delay(0.55, function()
			wave:Destroy()
		end)
		-- Idle bob so a landed comet looks alive.
		TweenService:Create(comet, TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {
			CFrame = landing * CFrame.new(0, 0.7, 0),
		}):Play()
		if o.autoCollect then
			collect(o.autoCollect)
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

	task.delay(o.despawnSeconds, function()
		if marker.Parent then
			marker:Destroy()
		end
		if not collected and comet.Parent then
			comet:Destroy()
		end
	end)
end

local function countComets(parent: Instance): number
	local active = 0
	for _, child in parent:GetChildren() do
		if child.Name == "Comet" then
			active += 1
		end
	end
	return active
end

function WorldService.dropComet(plot: Plot, magnet: boolean, onCollect: (Player, Vector3, boolean) -> (), color: Color3?, golden: boolean?)
	if countComets(plot.model) >= Config.COMET.maxActive then
		return
	end
	local half = ISLAND_SIZE / 2 - Vector3.new(6, 0, 6)
	local hx, hz = math.floor(half.X), math.floor(half.Z)
	local localPos = Vector3.new(math.random(-hx, hx), ISLAND_SIZE.Y / 2 + 1.8, math.random(-hz, hz))
	spawnComet({
		parent = plot.model,
		landing = plot.island.CFrame * CFrame.new(localPos),
		golden = golden,
		color = color,
		despawnSeconds = Config.COMET.despawnSeconds,
		canCollect = function(player)
			return player == plot.owner
		end,
		onCollect = onCollect,
		autoCollect = if magnet then plot.owner else nil,
	})
end

-- Galaxy zones -----------------------------------------------------------------
-- Each zone is a run of floating platforms heading outward from the hub,
-- reached by its own launch pad. Higher zones: further, higher, wider gaps,
-- smaller platforms, then moving and fading platforms and meteor strikes.
-- The beacon at the end pays the run bonus and launches you home.

export type Zone = {
	index: number,
	def: any,
	model: Model,
	platforms: { BasePart },
	center: Vector3,
	radius: number,
	beacon: BasePart,
}

local zones: { Zone } = {}
local beaconHandler: (Player, Zone) -> () = function(_player, _zone) end

function WorldService.setZoneHandlers(onBeacon: (Player, Zone) -> ())
	beaconHandler = onBeacon
end

local function zoneColor(def: any): Color3
	return Color3.fromRGB(def.color[1], def.color[2], def.color[3])
end

local function buildZone(index: number, def: any, hubSpawnTop: Vector3): Zone
	-- Each zone heads out through a gap between the six home islands (which
	-- sit every 60 degrees from 0).
	local GAP_DEGREES = { 30, 90, 150, 210, 270, 330 }
	local angle = math.rad(GAP_DEGREES[(def.course - 1) % #GAP_DEGREES + 1])
	local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
	local side = Vector3.new(-dir.Z, 0, dir.X)
	local color = zoneColor(def)
	local model = Instance.new("Model")
	model.Name = "Zone_" .. def.id
	model.Parent = worldFolder

	local step = def.gap + def.platformSize
	local platforms: { BasePart } = {}
	local trims: { BasePart } = {}
	local rng = Random.new(index * 7919)
	for i = 1, def.platforms do
		local zig = if i == 1 or i == def.platforms then 0 else (if i % 2 == 0 then 1 else -1) * rng:NextNumber(0.1, 0.25) * def.platformSize -- small, so a hop is never much longer than its gap
		local pos = dir * (def.distance + (i - 1) * step) + side * zig + Vector3.new(0, def.height + (i - 1) * 1.5, 0)
		local size = if i == 1 or i == def.platforms then def.platformSize + 10 else def.platformSize
		local platform = part({
			Name = "ZonePlatform",
			Size = Vector3.new(size, 3, size),
			CFrame = CFrame.lookAt(pos, pos + dir),
			Material = Enum.Material.Slate,
			Color = color:Lerp(Color3.fromRGB(40, 40, 60), 0.55),
			Parent = model,
		})
		-- Neon trim so the path reads at night and at speed.
		trims[i] = part({
			Name = "Trim",
			Size = Vector3.new(size + 0.6, 0.4, size + 0.6),
			CFrame = platform.CFrame * CFrame.new(0, -1.4, 0),
			Material = Enum.Material.Neon,
			Color = color,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
			Parent = model,
		})
		light(platform, color, 18, 1.2)
		table.insert(platforms, platform)
	end

	-- Hazards on the middle platforms only: the start and the beacon stay safe.
	for i = 2, def.platforms - 1 do
		local platform = platforms[i]
		local roll = rng:NextNumber()
		if roll < def.moving then
			-- Slide side to side; it will not carry you, so time the landing.
			local home = platform.CFrame
			local swing = rng:NextNumber(4, 6) * (if i % 2 == 0 then 1 else -1)
			local period = rng:NextNumber(3.5, 5.5)
			for _, piece in { platform, trims[i] } do
				TweenService:Create(piece, TweenInfo.new(period, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {
					CFrame = piece.CFrame * CFrame.new(swing, 0, 0),
				}):Play()
			end
			platform:SetAttribute("Moving", true)
			platform:SetAttribute("Home", home)
		elseif roll < def.moving + def.fading then
			-- Fades out on a cycle, with a flicker first as a warning.
			platform:SetAttribute("Fading", true)
			local offset = rng:NextNumber(0, 4)
			task.spawn(function()
				task.wait(offset)
				while platform.Parent do
					platform.Transparency = 0
					platform.CanCollide = true
					task.wait(3)
					for _ = 1, 4 do
						platform.Transparency = 0.5
						task.wait(0.12)
						platform.Transparency = 0
						task.wait(0.12)
					end
					platform.Transparency = 0.85
					platform.CanCollide = false
					task.wait(1.6)
				end
			end)
		end
	end

	-- Sign at the start of the run.
	billboard(platforms[1], Vector3.new(0, 9, 0), UDim2.fromOffset(320, 60), ("LEVEL %d\n%s"):format(def.course, def.name)).TextColor3 = color

	-- Beacon: a tall light at the end. Touching its pad pays the run bonus
	-- (server) and launches you back to the hub (client, as any launch pad).
	local last = platforms[#platforms]
	local pillar = part({
		Name = "BeaconPillar",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(60, 2.5, 2.5),
		CFrame = last.CFrame * CFrame.new(0, 31.5, 4) * CFrame.Angles(0, 0, math.rad(90)),
		Material = Enum.Material.Neon,
		Color = color,
		CanCollide = false,
		CanQuery = false,
		Parent = model,
	})
	light(pillar, color, 60, 5)
	sparkleEmitter(pillar, color, 20)
	local beacon = launchPad(last.CFrame * CFrame.new(0, 1.55, 0), hubSpawnTop, color, "Beacon: run bonus → Hub")
	beacon.Parent = model
	beacon:SetAttribute("Beacon", def.id)
	beacon:SetAttribute("LaunchSeconds", 3.5)

	-- Hub launch pad for this zone, locked below its level (client checks the
	-- level before launching; the server only pays players who qualify).
	local padAt = CFrame.new(dir * 24 + Vector3.new(0, 3.1, 0))
	local first = platforms[1]
	local pad = launchPad(padAt, first.Position + Vector3.new(0, 6, 0), color, ("Level %d · %s"):format(def.course, def.name))
	-- Locked until the previous course is cleared; the client checks before
	-- launching, and the server only pays players for whom it is open.
	pad:SetAttribute("Zone", def.id)
	pad:SetAttribute("Course", def.course)
	pad:SetAttribute("LaunchSeconds", math.clamp((first.Position - padAt.Position).Magnitude / 170, 2.2, 4.5))

	local center = (platforms[1].Position + last.Position) / 2
	local zone: Zone = {
		index = index,
		def = def,
		model = model,
		platforms = platforms,
		center = center,
		radius = (last.Position - platforms[1].Position).Magnitude / 2 + 60,
		beacon = beacon,
	}
	beacon.Touched:Connect(function(hit)
		local character = hit:FindFirstAncestorOfClass("Model")
		local player = character and Players:GetPlayerFromCharacter(character)
		if player then
			beaconHandler(player, zone)
		end
	end)
	return zone
end

function buildZones()
	local hubTop = Vector3.new(0, 8, 0)
	for i, def in Config.ZONES do
		if def.platforms then
			zones[i] = buildZone(i, def, hubTop)
		end
	end
end

function WorldService.getZones(): { Zone }
	local list = {}
	for _, z in zones do
		table.insert(list, z)
	end
	return list
end

-- True when this position is inside a zone's run (used to decide where
-- comets fall and who may catch them).
function WorldService.inZone(zone: Zone, position: Vector3): boolean
	local flat = Vector3.new(position.X - zone.center.X, 0, position.Z - zone.center.Z)
	return flat.Magnitude <= zone.radius and position.Y > zone.def.height - 40 and position.Y < zone.def.height + 120
end

function WorldService.dropZoneComet(zone: Zone, canCollect: (Player) -> boolean, onCollect: (Player, Vector3, boolean) -> (), golden: boolean)
	if countComets(zone.model) >= 8 then
		return
	end
	-- Not on the first platform (too easy) and never on a faded one.
	local choices = {}
	for i = 2, #zone.platforms do
		local p = zone.platforms[i]
		if not p:GetAttribute("Fading") then
			table.insert(choices, p)
		end
	end
	local platform = choices[math.random(1, #choices)]
	local half = platform.Size.X / 2 - 3
	local base = platform:GetAttribute("Home") or platform.CFrame
	spawnComet({
		parent = zone.model,
		landing = (base :: CFrame) * CFrame.new(math.random(-half, half), 3.3, math.random(-half, half)),
		golden = golden,
		despawnSeconds = zone.def.despawnSeconds,
		canCollect = canCollect,
		onCollect = onCollect,
	})
end

-- Meteor strike: a red telegraph, then a blast that knocks players back
-- (the client applies the push when it touches a "MeteorBlast").
function WorldService.dropMeteor(zone: Zone)
	local platform = zone.platforms[math.random(2, #zone.platforms - 1)]
	local half = platform.Size.X / 2 - 2
	local landing = platform.CFrame * CFrame.new(math.random(-half, half), 1.6, math.random(-half, half))
	local red = Color3.fromRGB(255, 70, 50)
	local warn = part({
		Name = "MeteorWarning",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.2, 10, 10),
		CFrame = landing * CFrame.Angles(0, 0, math.rad(90)),
		Material = Enum.Material.Neon,
		Color = red,
		Transparency = 0.4,
		CanCollide = false,
		CanQuery = false,
		CastShadow = false,
		Parent = zone.model,
	})
	local rock = part({
		Name = "Meteor",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(5, 5, 5),
		CFrame = landing * CFrame.new(-25, 110, 10),
		Material = Enum.Material.Basalt,
		Color = Color3.fromRGB(90, 40, 30),
		CanCollide = false,
		CanQuery = false,
		Parent = zone.model,
	})
	local fire = Instance.new("Fire")
	fire.Color = red
	fire.Size = 8
	fire.Parent = rock
	local fall = TweenService:Create(rock, TweenInfo.new(1.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = landing })
	fall.Completed:Connect(function()
		rock:Destroy()
		warn:Destroy()
		local blast = part({
			Name = "MeteorBlast",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(4, 4, 4),
			CFrame = landing,
			Material = Enum.Material.Neon,
			Color = red,
			Transparency = 0.3,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
			Parent = zone.model,
		})
		TweenService:Create(blast, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.new(16, 16, 16), Transparency = 1 }):Play()
		task.delay(0.5, function()
			blast:Destroy()
		end)
	end)
	fall:Play()
end

return WorldService
