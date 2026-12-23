local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local RS = game:GetService("ReplicatedStorage")
local Config = require(RS.Shared.Config)
local Data = require(script.Parent.Data)
local Core = require(script.Parent.Core)
local World = require(script.Parent.World)
local Combat = require(script.Parent.Combat)
local NPCs = require(script.Parent.NPCs)

local Ships = { active = {}, sunkUntil = {}, speedFactor = 1 }
local folder = Instance.new("Folder"); folder.Name = "Ships"; folder.Parent = workspace

local function build(spec, cf, name, color)
	local m = Instance.new("Model"); m.Name = name
	local L = spec.size
	local function add(size, offset, col, class)
		local p = World.part({ class = class, Size = size, CFrame = cf * CFrame.new(offset), Color = col, Material = Enum.Material.WoodPlanks }, m)
		return p
	end
	local hull = add(Vector3.new(L / 2.5, 4, L), Vector3.new(0, 0, 0), color)
	add(Vector3.new(1.5, L, 1.5), Vector3.new(0, L / 2 + 2, -4), Color3.fromRGB(100, 70, 40))
	add(Vector3.new(L / 2, L / 3, 0.5), Vector3.new(0, L * 0.7, -4), Color3.new(1, 1, 1)).CanCollide = false
	local helm = add(Vector3.new(2, 1, 2), Vector3.new(0, 2.5, L / 2 - 4), color, "VehicleSeat")
	for i = 1, spec.seats - 1 do
		local side = i % 2 == 0 and 1 or -1
		add(Vector3.new(2, 1, 2), Vector3.new(side * (L / 5 - 1.5), 2.5, L / 2 - 8 - math.floor((i - 1) / 2) * 4), color, "Seat")
	end
	m.PrimaryPart = hull
	m.Parent = folder
	return m, helm
end

function Ships.create(owner, spec, upgrade, cf, faction, name)
	local color = faction == "Marine" and Color3.fromRGB(220, 225, 235) or Color3.fromRGB(110, 70, 45)
	local model, helm = build(spec, cf, name, color)
	local bonus = 1 + upgrade * 0.1
	local ship = { model = model, helm = helm, owner = owner, faction = faction, spec = spec,
		hull = spec.hull * bonus, cannon = spec.cannon * bonus, speed = spec.speed * (1 + upgrade * 0.03), next = 0 }
	Ships.active[model] = ship
	return ship
end

function Ships.sink(ship)
	Ships.active[ship.model] = nil
	if ship.owner then
		Ships.sunkUntil[ship.owner] = os.clock() + 60
		Core.notify(ship.owner, "Your ship was sunk. Repairs take 60 seconds.")
	end
	ship.model:Destroy()
	if ship.onSunk then ship.onSunk(ship) end
end

local function dock(player)
	for _, ship in pairs(Ships.active) do
		if ship.owner == player then Ships.active[ship.model] = nil; ship.model:Destroy() end
	end
end

local function hostileShip(player, data, ship)
	if ship.owner then return Combat.canHarm(player, ship.owner) end
	return ship.faction ~= data.faction
end

function Ships.fire(from, target, damage, attacker)
	if (from - target.model:GetPivot().Position).Magnitude > 260 then return end
	local ball = World.part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 3, Position = target.model:GetPivot().Position,
		CanCollide = false, Color = Color3.fromRGB(255, 150, 40), Material = Enum.Material.Neon })
	game:GetService("Debris"):AddItem(ball, 0.3)
	target.hull = target.hull - damage
	if attacker and target.onHit then target.onHit(attacker, damage) end
	if target.hull <= 0 then
		if attacker and Ships.onSink then Ships.onSink(attacker, target) end
		Ships.sink(target)
	end
end

Core.action("spawnShip", { "number" }, 3, function(player, data, index)
	local owned = data.ships[index]
	local hrp = Combat.rootOf(player)
	if not owned or not hrp then return end
	if (Ships.sunkUntil[player] or 0) > os.clock() then Core.notify(player, "Still repairing."); return end
	local spec = Config.Ships[owned.class]
	local look = hrp.CFrame.LookVector * Vector3.new(1, 0, 1)
	if look.Magnitude < 0.1 then return end
	local pos = hrp.Position + look.Unit * (spec.size / 2 + 25)
	pos = Vector3.new(pos.X, 2, pos.Z)
	for _, poi in ipairs(World.pois) do
		if poi.kind ~= "underwater" and poi.kind ~= "wreck" and (poi.pos - Vector3.new(pos.X, 0, pos.Z)).Magnitude < poi.radius + spec.size / 2 then
			Core.notify(player, "Face open water to launch."); return
		end
	end
	dock(player)
	data.activeShip = index
	local ship = Ships.create(player, spec, owned.upgrade, CFrame.lookAt(pos, pos + look), data.faction, player.Name .. "'s " .. owned.class)
	task.wait()
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum and ship.model.Parent then ship.helm:Sit(hum) end
end)

Core.action("boardShip", {}, 2, function(player, data)
	local hrp, hum = Combat.rootOf(player)
	if not hrp then return end
	for model, ship in pairs(Ships.active) do
		local o = ship.owner and Data.get(ship.owner)
		if o and (ship.owner == player or (data.crewId ~= "" and o.crewId == data.crewId))
			and (model:GetPivot().Position - hrp.Position).Magnitude < ship.spec.size + 20 then
			for _, seat in ipairs(model:GetChildren()) do
				if (seat:IsA("Seat") or seat:IsA("VehicleSeat")) and not seat.Occupant then seat:Sit(hum); return end
			end
		end
	end
	Core.notify(player, "No crew ship nearby with a free seat.")
end)

Core.action("cannon", { "Vector3" }, 2, function(player, data, dir)
	local _, hum = Combat.rootOf(player)
	local seat = hum and hum.SeatPart
	local mine = seat and Ships.active[seat.Parent]
	if not mine or not (dir.Magnitude > 0.1 and dir.Magnitude < 10) then return end
	local from = mine.model:GetPivot().Position
	local best, bestDist = nil, 260
	for model, ship in pairs(Ships.active) do
		local off = model:GetPivot().Position - from
		if ship ~= mine and off.Magnitude < bestDist and off.Magnitude > 0 and off.Unit:Dot(dir.Unit) > 0.8 and hostileShip(player, data, ship) then
			best, bestDist = ship, off.Magnitude
		end
	end
	if not best and os.clock() > mine.next then -- sea creatures
		for _, npc in pairs(NPCs.alive) do
			local off = npc.root.Position - from
			if npc.spec.faction == "Beast" and off.Magnitude < 260 and off.Magnitude > 0 and off.Unit:Dot(dir.Unit) > 0.8 then
				mine.next = os.clock() + 2.5
				NPCs.damage(npc, player, mine.cannon)
				break
			end
		end
	end
	if best and os.clock() > mine.next then
		mine.next = os.clock() + 2.5
		Ships.fire(from, best, mine.cannon, player)
	end
end)

Core.action("buyShip", { "string" }, 1, function(player, data, class)
	local spec = Config.Ships[class]
	if not spec or spec.price <= 0 then return end
	if #data.ships >= Config.MaxFleet then Core.notify(player, "Fleet is full."); return end
	if Core.spend(player, data, spec.price) then table.insert(data.ships, { class = class, upgrade = 0 }) end
end)

Core.action("upgradeShip", { "number" }, 1, function(player, data, index)
	local s = data.ships[index]
	if s and s.upgrade < Config.MaxUpgrade and Core.spend(player, data, Config.UpgradeCost * (s.upgrade + 1)) then s.upgrade = s.upgrade + 1 end
end)

function Ships.start()
	Players.PlayerRemoving:Connect(function(p) dock(p); Ships.sunkUntil[p] = nil end)
	RunService.Heartbeat:Connect(function(dt)
		for model, ship in pairs(Ships.active) do
			local throttle, steer = ship.helm.ThrottleFloat, ship.helm.SteerFloat
			if not ship.helm.Occupant then throttle, steer = 0, 0 end
			if ship.ai then throttle, steer = 0.3, 0.4 end
			if throttle ~= 0 or steer ~= 0 then
				local cf = model:GetPivot() * CFrame.Angles(0, -steer * dt * 0.9, 0)
				local nextPos = cf.Position + cf.LookVector * throttle * ship.speed * Ships.speedFactor * dt
				local nose = nextPos + cf.LookVector * (throttle >= 0 and 1 or -1) * ship.spec.size / 2
				local blocked = false
				for _, poi in ipairs(World.pois) do
					if poi.kind ~= "underwater" and poi.kind ~= "wreck" and (poi.pos - Vector3.new(nose.X, 0, nose.Z)).Magnitude < poi.radius then blocked = true; break end
				end
				if not blocked then model:PivotTo(cf.Rotation + nextPos) else model:PivotTo(cf) end
			end
		end
	end)
end
return Ships
