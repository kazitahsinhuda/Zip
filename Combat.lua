local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Config = require(RS.Shared.Config)
local Data = require(script.Parent.Data)
local Core = require(script.Parent.Core)
local Guard = require(script.Parent.Guard)
local NPCs = require(script.Parent.NPCs)
local World = require(script.Parent.World)

local Combat = { ward = {}, ready = {}, defeatHooks = {}, duels = {} }

local function rootOf(player)
	local c = player.Character
	local hum = c and c:FindFirstChildOfClass("Humanoid")
	local hrp = c and c:FindFirstChild("HumanoidRootPart")
	if hum and hrp and hum.Health > 0 then return hrp, hum end
end
Combat.rootOf = rootOf

local function reduction(player, data)
	local r = math.min(0.5, data.stats.defense * 0.01)
	if (Combat.ward[player] or 0) > os.clock() then r = r + (1 - r) * 0.5 end
	return r
end

-- pa/pb let ships be judged by their own position, even when the owner is away from them.
function Combat.hostile(a, b, pa, pb)
	local da, db = Data.get(a), Data.get(b)
	if not (da and db) or a == b then return false end
	if Combat.duels[a] == b then return true end
	if World.inSafeZone(pa) or World.inSafeZone(pb) then return false end
	if da.allies[tostring(b.UserId)] then return false end
	if da.crewId ~= "" and da.crewId == db.crewId then return false end
	local side
	if Combat.sides then side = Combat.sides(a, b) end
	if side ~= nil then return side end
	if Combat.contested and Combat.contested(a, b) then return true end
	return da.faction ~= db.faction
end

function Combat.canHarm(a, b)
	local ra, rb = rootOf(a), rootOf(b)
	return ra ~= nil and rb ~= nil and Combat.hostile(a, b, ra.Position, rb.Position)
end

local function hitPlayer(attacker, victim, amount)
	local data = Data.get(victim)
	local _, hum = rootOf(victim)
	if not hum then return end
	hum.Health = math.max(0, hum.Health - amount * (1 - reduction(victim, data)))
	if hum.Health <= 0 then
		local duel = Combat.duels[attacker] == victim
		Combat.duels[attacker], Combat.duels[victim] = nil, nil
		for _, fn in ipairs(Combat.defeatHooks) do fn(attacker, victim, duel) end
	end
end

local function strike(player, center, radius, damage, facing)
	local hit = false
	local function inArc(pos)
		local off = pos - center
		return off.Magnitude <= radius and (not facing or off.Magnitude < 3 or off.Unit:Dot(facing) > 0.2)
	end
	for _, npc in pairs(NPCs.alive) do
		if inArc(npc.root.Position) and NPCs.hostile(player, npc) then NPCs.damage(npc, player, damage); hit = true end
	end
	for _, other in ipairs(Players:GetPlayers()) do
		local hrp = rootOf(other)
		if hrp and inArc(hrp.Position) and Combat.canHarm(player, other) then hitPlayer(player, other, damage); hit = true end
	end
	return hit
end

local function ready(player, key, cd)
	local t = Combat.ready[player] or {}; Combat.ready[player] = t
	if (t[key] or 0) > os.clock() then return false end
	t[key] = os.clock() + cd
	return true
end

local function scale(data, key)
	return 1 + data.stats.strength * 0.03 + (data.mastery[key] or 0) * 0.005 + data.rebirths * 0.1
end

local function train(data, key) data.mastery[key] = math.min(500, (data.mastery[key] or 0) + 1) end

Core.action("attack", {}, 0.2, function(player, data)
	local hrp = rootOf(player)
	local w = Config.Swords[data.sword]
	if not hrp or not w or Guard.flagged(player) or not ready(player, "melee", w.cooldown) then return end
	if strike(player, hrp.Position, w.range, w.damage * scale(data, data.sword), hrp.CFrame.LookVector) then train(data, data.sword) end
end)

Core.action("power", {}, 0.5, function(player, data)
	local hrp = rootOf(player)
	local p = Config.Powers[data.power]
	if not hrp or not p or Guard.flagged(player) or not ready(player, "power", p.cooldown) then return end
	if p.dash then
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { player.Character }
		local hit = workspace:Raycast(hrp.Position, hrp.CFrame.LookVector * p.dash, params)
		Guard.allow(player, 1.5)
		local dist = hit and math.max(0, hit.Distance - 3) or p.dash
		player.Character:PivotTo(hrp.CFrame + hrp.CFrame.LookVector * dist)
	end
	if p.shield then Combat.ward[player] = os.clock() + p.shield end
	local fx = World.part({ Shape = Enum.PartType.Ball, Size = Vector3.one * p.radius * 2, Position = hrp.Position,
		CanCollide = false, CanQuery = false, Transparency = 0.6, Material = Enum.Material.Neon, Color = Color3.fromRGB(table.unpack(p.color)) })
	game:GetService("Debris"):AddItem(fx, 0.35)
	if strike(player, hrp.Position, p.radius, p.damage * scale(data, data.power)) then train(data, data.power) end
end)

Core.action("ward", {}, 1, function(player, data)
	if data.level >= 10 and ready(player, "ward", Config.ResolveCooldown) then
		Combat.ward[player] = os.clock() + 5 + (data.mastery.Resolve or 0) * 0.02
		train(data, "Resolve")
		Core.notify(player, "Resolve Ward active")
	else
		Core.notify(player, "Resolve Ward: level 10, 30s cooldown.")
	end
end)

Core.action("sense", {}, 1, function(player, data)
	local hrp = rootOf(player)
	if not hrp or data.level < 20 or not ready(player, "sense", Config.ResolveCooldown) then return end
	local found = 0
	for _, other in ipairs(Players:GetPlayers()) do
		local o = rootOf(other)
		if o and other ~= player and (o.Position - hrp.Position).Magnitude < 500 then found = found + 1 end
	end
	Core.notify(player, "Resolve Sense: " .. found .. " player(s) within 500 studs.")
end)

function NPCs.hurtPlayer(hum, damage)
	local player = Players:GetPlayerFromCharacter(hum.Parent)
	local data = player and Data.get(player)
	if data then hum:TakeDamage(damage * (1 - reduction(player, data))) end
end

function Combat.start()
	local function setup(player)
		player.CharacterAdded:Connect(function(char)
			local rival = Combat.duels[player]
			if rival then Combat.duels[rival] = nil end
			Combat.duels[player] = nil
			local hum = char:WaitForChild("Humanoid")
			local data = Data.get(player)
			while not data and player.Parent do task.wait(0.5); data = Data.get(player) end
			if data then hum.MaxHealth = 100 + data.stats.vitality * 10; hum.Health = hum.MaxHealth end
		end)
	end
	Players.PlayerAdded:Connect(setup)
	for _, p in ipairs(Players:GetPlayers()) do setup(p); task.spawn(p.LoadCharacter, p) end
	Players.PlayerRemoving:Connect(function(p)
		local other = Combat.duels[p]
		if other then Combat.duels[other] = nil end
		Combat.duels[p], Combat.ward[p], Combat.ready[p] = nil, nil, nil
	end)
end
return Combat
