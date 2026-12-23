-- Seeded blockout generation: every server builds the same world.
local RS = game:GetService("ReplicatedStorage")
local Config = require(RS.Shared.Config)
local World = { pois = {}, prompts = {} }

local folder = Instance.new("Folder"); folder.Name = "World"; folder.Parent = workspace
World.folder = folder

local function part(props, parent)
	local p = Instance.new(props.class or "Part")
	props.class = nil
	p.Anchored = true
	for k, v in pairs(props) do p[k] = v end
	p.Parent = parent or folder
	return p
end
World.part = part

local function disc(pos, radius, top, color, material, parent)
	local height = top + 34
	return part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(height, radius * 2, radius * 2),
		CFrame = CFrame.new(pos.X, top - height / 2, pos.Z) * CFrame.Angles(0, 0, math.pi / 2),
		Color = color, Material = material }, parent)
end

local function prompt(parent, text, hold, handler)
	local p = Instance.new("ProximityPrompt")
	p.ActionText, p.HoldDuration, p.RequiresLineOfSight, p.Parent = text, hold, false, parent
	p.Triggered:Connect(function(player)
		if World.onPrompt then World.onPrompt(player, handler) end
	end)
	return p
end
World.prompt = prompt

local function sign(pos, text)
	local post = part({ Size = Vector3.new(1, 6, 1), Position = pos + Vector3.new(0, 3, 0), CanCollide = false })
	local gui = Instance.new("BillboardGui")
	gui.Size, gui.StudsOffset, gui.MaxDistance, gui.Parent = UDim2.fromOffset(220, 40), Vector3.new(0, 5, 0), 300, post
	local label = Instance.new("TextLabel")
	label.Size, label.BackgroundTransparency, label.Text = UDim2.fromScale(1, 1), 1, text
	label.TextScaled, label.TextColor3, label.Font, label.Parent = true, Color3.new(1, 1, 1), Enum.Font.GothamBold, gui
end

local themes = {
	{ Color3.fromRGB(106, 170, 90), Enum.Material.Grass },
	{ Color3.fromRGB(225, 196, 140), Enum.Material.Sand },
	{ Color3.fromRGB(110, 100, 95), Enum.Material.Slate },
	{ Color3.fromRGB(90, 130, 100), Enum.Material.LeafyGrass },
	{ Color3.fromRGB(200, 215, 225), Enum.Material.Snow },
}

local function addPoi(id, name, kind, pos, radius, hidden)
	local poi = { id = id, name = name, kind = kind, pos = pos, radius = radius, hidden = hidden or false }
	table.insert(World.pois, poi)
	return poi
end

local function chest(poi, pos, tier)
	local c = part({ Size = Vector3.new(4, 3, 3), Position = pos, Color = Color3.fromRGB(140, 90, 40), Material = Enum.Material.Wood })
	prompt(c, "Open treasure", 1, { kind = "chest", id = "chest_" .. poi.id, tier = tier, pos = pos })
end

local function buildings(rng, pos, count, spread, color)
	for _ = 1, count do
		local off = Vector3.new(rng:NextNumber(-spread, spread), 0, rng:NextNumber(-spread, spread))
		local h = rng:NextInteger(10, 26)
		part({ Size = Vector3.new(16, h, 16), Position = pos + off + Vector3.new(0, 6 + h / 2, 0), Color = color, Material = Enum.Material.WoodPlanks })
		part({ Size = Vector3.new(19, 3, 19), Position = pos + off + Vector3.new(0, 7.5 + h, 0), Color = Color3.fromRGB(150, 50, 45) })
	end
end

local function freeSpot(rng, sea, radius)
	local best
	for _ = 1, 60 do
		local x = (sea - 1) * Config.SeaWidth + rng:NextNumber(radius, Config.SeaWidth - radius)
		local z = rng:NextNumber(-Config.SeaDepth / 2 + radius, Config.SeaDepth / 2 - radius)
		best = Vector3.new(x, 0, z)
		local clear = true
		for _, p in ipairs(World.pois) do
			if (p.pos - best).Magnitude < p.radius + radius + 40 then clear = false; break end
		end
		if clear then break end
	end
	return best
end

local function ruin(poi, rng)
	local order = { 1, 2, 3, 4 }
	for i = 4, 2, -1 do local j = rng:NextInteger(1, i); order[i], order[j] = order[j], order[i] end
	local names = { "Sun", "Tide", "Gale", "Moon" }
	for i = 1, 4 do
		local pos = poi.pos + Vector3.new(-30 + i * 12, 12, 60)
		local p = part({ Size = Vector3.new(4, 12, 4), Position = pos, Color = Color3.fromRGB(170, 165, 140), Material = Enum.Material.Cobblestone })
		prompt(p, "Touch " .. names[i] .. " pillar", 0.3, { kind = "pillar", id = poi.id, index = i, order = order, pos = pos })
	end
	local words = {}
	for i, v in ipairs(order) do words[i] = names[v] end
	sign(poi.pos + Vector3.new(-50, 6, -50), "Carving: " .. table.concat(words, ", then "))
end

function World.build()
	local rng = Random.new(20261222)
	local W, D = Config.SeaWidth, Config.SeaDepth
	local total = W * #Config.Seas
	for x = 0, total - 1, 2000 do
		for z = -D / 2, D / 2 - 1, 1500 do
			local w, d = math.min(2000, total - x), math.min(1500, D / 2 - z)
			part({ Size = Vector3.new(w, 4, d), Position = Vector3.new(x + w / 2, -34, z + d / 2), Color = Color3.fromRGB(150, 130, 95), Material = Enum.Material.Sand })
		end
	end
	if Config.FillTerrainWater then
		for x = 0, total - 1, 500 do
			for z = -D / 2, D / 2 - 1, 500 do
				workspace.Terrain:FillBlock(CFrame.new(x + 250, -16, z + 250), Vector3.new(500, 32, 500), Enum.Material.Water)
			end
			task.wait()
		end
	end

	for sea, names in ipairs(Config.MajorIslands) do
		local theme = themes[sea]
		for i, name in ipairs(names) do
			local pos = (sea == 1 and i == 1) and Vector3.new(350, 0, 0) or freeSpot(rng, sea, 220)
			local poi = addPoi("major_" .. sea .. "_" .. i, name, "major", pos, 220)
			disc(pos, 220, 6, theme[1], theme[2])
			buildings(rng, pos, 6 + i, 110, Color3.fromHSV((sea * 5 + i) / 31 % 1, 0.3, 0.85))
			part({ Size = Vector3.new(14, 2, 90), Position = pos + Vector3.new(0, 4, -245), Material = Enum.Material.Wood })
			sign(pos + Vector3.new(0, 6, -190), name)
			chest(poi, pos + Vector3.new(150, 7.5, 40), 2)
			local flag = part({ Size = Vector3.new(2, 24, 2), Position = pos + Vector3.new(-140, 18, 0), Color = Color3.new(1, 1, 1) })
			poi.flag = flag.Position
			if i == 3 then ruin(poi, rng) end
		end
		local fort = addPoi("fort_" .. sea, "Marine Bastion " .. sea, "fortress", freeSpot(rng, sea, 130), 130)
		disc(fort.pos, 130, 8, Color3.fromRGB(200, 205, 215), Enum.Material.Concrete)
		for _, o in ipairs({ { 90, 0, 6, 180 }, { -90, 0, 6, 180 }, { 0, 90, 180, 6 } }) do
			part({ Size = Vector3.new(o[3], 30, o[4]), Position = fort.pos + Vector3.new(o[1], 23, o[2]), Color = Color3.fromRGB(215, 220, 230) })
		end
		sign(fort.pos, fort.name)
		for i = 1, 10 do
			local r = rng:NextInteger(50, 90)
			local poi = addPoi("small_" .. sea .. "_" .. i, "Cay " .. sea .. "-" .. i, "small", freeSpot(rng, sea, r), r)
			local t = themes[rng:NextInteger(1, 5)]
			disc(poi.pos, r, 5, t[1], t[2])
			if rng:NextNumber() < 0.5 then chest(poi, poi.pos + Vector3.new(0, 6.5, 0), 1) end
		end
		for i = 1, 4 do
			local poi = addPoi("hidden_" .. sea .. "_" .. i, "Lost Isle " .. sea .. "-" .. i, "hidden", freeSpot(rng, sea, 90), 90, true)
			disc(poi.pos, 90, 5, Color3.fromRGB(60, 110, 80), Enum.Material.LeafyGrass)
			chest(poi, poi.pos + Vector3.new(0, 6.5, 0), 3)
		end
		for i = 1, 2 do
			local poi = addPoi("deep_" .. sea .. "_" .. i, "Drowned Ruin " .. sea .. "-" .. i, "underwater", freeSpot(rng, sea, 50), 50, true)
			for k = 1, 6 do
				local a = k / 6 * math.pi * 2
				part({ Size = Vector3.new(5, 18, 5), Position = poi.pos + Vector3.new(math.cos(a) * 30, -23, math.sin(a) * 30), Material = Enum.Material.Cobblestone, Color = Color3.fromRGB(80, 110, 120) })
			end
			chest(poi, poi.pos + Vector3.new(0, -30, 0), 3)
		end
		for i = 1, 6 do
			local poi = addPoi("wreck_" .. sea .. "_" .. i, "Wreck " .. sea .. "-" .. i, "wreck", freeSpot(rng, sea, 30), 30, true)
			part({ Size = Vector3.new(14, 10, 40), CFrame = CFrame.new(poi.pos + Vector3.new(0, -27, 0)) * CFrame.Angles(0.2, rng:NextNumber(0, 6), 0.4), Material = Enum.Material.Wood, Color = Color3.fromRGB(80, 55, 35) })
			part({ Size = Vector3.new(2, 36, 2), Position = poi.pos + Vector3.new(0, -12, 0), Material = Enum.Material.Wood })
			chest(poi, poi.pos + Vector3.new(12, -30, 0), 2)
		end
	end

	World.hq = Vector3.new(1500, 6, -D / 2 - 600)
	-- ocean and seabed around the HQ, which lies north of the five seas
	part({ Size = Vector3.new(2000, 4, 1000), Position = Vector3.new(1500, -34, -D / 2 - 500), Color = Color3.fromRGB(150, 130, 95), Material = Enum.Material.Sand })
	if Config.FillTerrainWater then
		workspace.Terrain:FillBlock(CFrame.new(1500, -16, -D / 2 - 500), Vector3.new(2000, 32, 1000), Enum.Material.Water)
	end
	disc(World.hq, 300, 6, Color3.fromRGB(120, 120, 130), Enum.Material.Cobblestone)
	sign(World.hq, "Marine Invasion HQ")
	World.safe = { { pos = World.pois[1].pos, radius = 240 } }

	local spawnPoint = part({ class = "SpawnLocation", Size = Vector3.new(16, 1, 16), Position = World.pois[1].pos + Vector3.new(0, 7, -130), Neutral = true })
	spawnPoint.Transparency = 0.5
end

function World.navigable(pos, margin)
	local W, D, m = Config.SeaWidth * #Config.Seas, Config.SeaDepth / 2, margin or 0
	if pos.X >= m and pos.X <= W - m and pos.Z >= -D + m and pos.Z <= D - m then return true end
	return pos.X >= 500 + m and pos.X <= 2500 - m and pos.Z >= -D - 1000 + m and pos.Z <= -D + m
end

function World.inSafeZone(pos)
	for _, z in ipairs(World.safe) do
		if (Vector3.new(pos.X, 0, pos.Z) - z.pos).Magnitude < z.radius then return true end
	end
	return false
end
return World
