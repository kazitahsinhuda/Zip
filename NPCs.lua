local Players = game:GetService("Players")
local Data = require(script.Parent.Data)
local NPCs = { alive = {} }

function NPCs.hostile(player, npc)
	local data = Data.get(player)
	if not data then return false end
	local side = (npc.spec.event and NPCs.sideOf and NPCs.sideOf(player)) or data.faction
	return npc.spec.faction == "Beast" or npc.spec.faction ~= side
end
local folder = Instance.new("Folder"); folder.Name = "NPCs"; folder.Parent = workspace

local colors = { Pirate = Color3.fromRGB(150, 50, 50), Marine = Color3.fromRGB(230, 235, 245), Beast = Color3.fromRGB(50, 90, 80) }

local function limb(model, name, size, pos, color)
	local p = Instance.new("Part")
	p.Name, p.Size, p.CFrame, p.Color, p.Parent = name, size, CFrame.new(pos), color, model
	return p
end

-- Roblox default R15 animations. Check they play in Studio.
local ANIMS = { idle = 507766388, walk = 507777826, attack = 522635514 }
local templates = {}
NPCs.behaviours = {} -- name -> function(npc); return true to replace the default think step

function NPCs.register(name, think) NPCs.behaviours[name] = think end

-- Build real R15 rigs once, then clone them. Yields, so run at startup.
function NPCs.prepare()
	for faction, color in pairs(colors) do
		if faction ~= "Beast" then
			local ok, model = pcall(function()
				local d = Instance.new("HumanoidDescription")
				for _, part in ipairs({ "HeadColor", "LeftArmColor", "RightArmColor" }) do d[part] = Color3.fromRGB(230, 185, 150) end
				for _, part in ipairs({ "TorsoColor", "LeftLegColor", "RightLegColor" }) do d[part] = color end
				return Players:CreateHumanoidModelFromDescription(d, Enum.HumanoidRigType.R15)
			end)
			if ok then templates[faction] = model else warn("[NPCs] rig failed, using blockout: " .. tostring(model)) end
		end
	end
end

local function blockout(spec, s)
	local model = Instance.new("Model")
	local color = colors[spec.faction]
	local root = limb(model, "HumanoidRootPart", Vector3.new(2, 2, 1) * s, spec.pos + Vector3.new(0, 3 * s, 0), color)
	local head = limb(model, "Head", Vector3.new(1.4, 1.4, 1.4) * s, root.Position + Vector3.new(0, 1.7 * s, 0), Color3.fromRGB(230, 185, 150))
	local weld = Instance.new("WeldConstraint"); weld.Part0, weld.Part1, weld.Parent = root, head, root
	local hum = Instance.new("Humanoid")
	hum.RequiresNeck, hum.HipHeight, hum.Parent = false, 2 * s, model
	model.PrimaryPart = root
	return model
end

local function play(npc, name)
	local track = npc.tracks[name]
	if track == nil then
		local ok, loaded = pcall(function()
			local animator = npc.hum:FindFirstChildOfClass("Animator") or Instance.new("Animator", npc.hum)
			local a = Instance.new("Animation"); a.AnimationId = "rbxassetid://" .. ANIMS[name]
			return animator:LoadAnimation(a)
		end)
		track = ok and loaded or false
		npc.tracks[name] = track
	end
	return track
end

local function loop(npc, name)
	if npc.pose == name then return end
	local old = npc.pose and npc.tracks[npc.pose]
	if old then old:Stop() end
	npc.pose = name
	local track = play(npc, name)
	if track then track.Looped = true; track:Play() end
end

-- spec: name, faction, hp, damage, pos, scale, reward, onDeath, static, blockout, behaviour
function NPCs.spawn(spec)
	local s = spec.scale or 1
	local template = not spec.blockout and templates[spec.faction]
	local model
	if template then
		model = template:Clone()
		if s ~= 1 then model:ScaleTo(s) end
		model:PivotTo(CFrame.new(spec.pos + Vector3.new(0, 3.5 * s, 0)))
	else
		model = blockout(spec, s)
	end
	model.Name = spec.name
	local hum, root = model:FindFirstChildOfClass("Humanoid"), model:FindFirstChild("HumanoidRootPart")
	hum.WalkSpeed, hum.BreakJointsOnDeath = 14, true
	hum.MaxHealth, hum.Health, hum.DisplayName = spec.hp, spec.hp, spec.name
	root.Anchored = spec.static or false
	model.Parent = folder
	if not root.Anchored then root:SetNetworkOwner(nil) end
	local npc = { model = model, hum = hum, root = root, spec = spec, home = spec.pos, hits = {}, next = 0, tracks = {}, rigged = template ~= nil and template ~= false }
	NPCs.alive[model] = npc
	return npc
end

-- Walk straight when the way is clear, otherwise follow a computed path.
local function moveTo(npc, goal)
	if npc.path and os.clock() < npc.path.expires then
		local point = npc.path.points[npc.path.i]
		if point then
			if (point.Position - npc.root.Position).Magnitude < 5 then npc.path.i = npc.path.i + 1 end
			npc.hum:MoveTo(point.Position)
			return
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { folder }
	local hit = workspace:Raycast(npc.root.Position, goal - npc.root.Position, params)
	if hit and not hit.Instance.Parent:FindFirstChildOfClass("Humanoid") and not npc.pathing then
		npc.pathing = true
		task.spawn(function()
			pcall(function()
				local path = game:GetService("PathfindingService"):CreatePath({ AgentRadius = 2, AgentHeight = 5 })
				path:ComputeAsync(npc.root.Position, goal)
				if path.Status == Enum.PathStatus.Success then npc.path = { points = path:GetWaypoints(), i = 2, expires = os.clock() + 4 } end
			end)
			npc.pathing = false
		end)
	end
	npc.hum:MoveTo(goal)
end

function NPCs.remove(npc)
	if npc then NPCs.alive[npc.model] = nil; npc.model:Destroy() end
end

function NPCs.damage(npc, player, amount)
	if not NPCs.alive[npc.model] then return end
	amount = math.min(amount, npc.hum.Health)
	npc.hits[player] = (npc.hits[player] or 0) + amount
	npc.hum.Health = npc.hum.Health - amount
	if npc.spec.onHit then npc.spec.onHit(player, amount) end
	if npc.hum.Health <= 0 then
		NPCs.alive[npc.model] = nil
		game:GetService("Debris"):AddItem(npc.model, 2)
		for p, dealt in pairs(npc.hits) do
			if p.Parent and dealt >= npc.spec.hp * 0.15 and NPCs.onKill then NPCs.onKill(p, npc) end
		end
		if npc.spec.onDeath then npc.spec.onDeath(npc) end
	end
end

local function nearestTarget(npc, range)
	local best, bestDist
	for _, p in ipairs(Players:GetPlayers()) do
		local char = p.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hrp and hum and hum.Health > 0 and NPCs.hostile(p, npc) then
			local d = (hrp.Position - npc.root.Position).Magnitude
			if d < (bestDist or range) then best, bestDist = hum, d end
		end
	end
	return best, bestDist
end

function NPCs.think(npc, World, now)
	local s = npc.spec.scale or 1
	local hum, dist = nearestTarget(npc, 60 * s)
	local leashed = (npc.root.Position - npc.home).Magnitude > 140
	if hum and not leashed then
		if dist > 6 * s then
			if not npc.spec.static then moveTo(npc, hum.Parent.HumanoidRootPart.Position); if npc.rigged then loop(npc, "walk") end end
		elseif now > npc.next and not World.inSafeZone(npc.root.Position) then
			npc.next = now + 1.2
			if npc.rigged then local t = play(npc, "attack"); if t then t:Play() end end
			NPCs.hurtPlayer(hum, npc.spec.damage)
		end
	elseif not npc.spec.static and (npc.root.Position - npc.home).Magnitude > 12 then
		moveTo(npc, npc.home)
		if npc.rigged then loop(npc, "walk") end
	elseif npc.rigged then
		loop(npc, "idle")
	end
end

function NPCs.start(World)
	NPCs.prepare()
	task.spawn(function()
		while true do
			task.wait(0.35)
			local now = os.clock()
			for _, npc in pairs(NPCs.alive) do
				local custom = NPCs.behaviours[npc.spec.behaviour or ""]
				if not (custom and custom(npc)) then NPCs.think(npc, World, now) end
			end
		end
	end)
	-- Camps exist only while a player is near.
	task.spawn(function()
		local camps = {}
		while true do
			for _, poi in ipairs(World.pois) do
				if poi.kind == "major" or poi.kind == "fortress" then
					local near = false
					for _, p in ipairs(Players:GetPlayers()) do
						local hrp = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
						if hrp and (hrp.Position - poi.pos).Magnitude < poi.radius + 250 then near = true end
					end
					local camp = camps[poi.id]
					if near and poi.id ~= "major_1_1" then
						camp = camp or { units = {}, ready = {} }
						camps[poi.id] = camp
						local sea = tonumber(poi.id:match("_(%d)"))
						for i = 1, 5 do
							local boss = i == 5
							local unit = camp.units[i]
							if (not unit or not NPCs.alive[unit.model]) and os.clock() >= (camp.ready[i] or 0) then
								camp.ready[i] = os.clock() + (boss and 600 or 45)
								local faction = poi.kind == "fortress" and "Marine" or "Pirate"
								camp.units[i] = NPCs.spawn({
									name = boss and (poi.name .. " Warden") or (faction .. " Grunt"), faction = faction, boss = boss,
									hp = (boss and 1200 or 90) * sea, damage = (boss and 18 or 7) + sea * 2, scale = boss and 2 or 1,
									pos = poi.pos + Vector3.new(i * 14 - 40, poi.kind == "fortress" and 8 or 6, -60),
									reward = { berries = (boss and 2000 or 60) * sea, xp = (boss and 500 or 30) * sea, rep = boss and 100 or 8 },
								})
							end
						end
					elseif camp then
						for _, unit in pairs(camp.units) do NPCs.remove(unit) end
						camps[poi.id] = nil
					end
				end
			end
			task.wait(3)
		end
	end)
end
return NPCs
