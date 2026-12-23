local DataStoreService = game:GetService("DataStoreService")
local MessagingService = game:GetService("MessagingService")
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Config = require(RS.Shared.Config)
local Calendar = require(RS.Shared.Calendar)
local Data = require(script.Parent.Data)
local Core = require(script.Parent.Core)
local Guard = require(script.Parent.Guard)
local World = require(script.Parent.World)
local NPCs = require(script.Parent.NPCs)
local Ships = require(script.Parent.Ships)
local Combat = require(script.Parent.Combat)
local Social = require(script.Parent.Social)
local Activities = require(script.Parent.Activities)

local Events = { active = {}, sides = {}, overrides = { force = {}, stop = {} }, scores = {} }
local store = DataStoreService:GetDataStore(Config.DataPrefix .. "Global")
local spawned = {} -- [eventId] = { npcs, ships, parts, timers }
local pendingScore = {}

function Events.log(key, text)
	pcall(function()
		store:UpdateAsync("eventLog", function(old)
			old = old or {}
			for _, e in ipairs(old) do if e.key == key then return nil end end
			table.insert(old, { key = key, text = text, t = os.time() })
			while #old > 200 do table.remove(old, 1) end
			return old
		end)
	end)
end

function Events.current(now)
	local list = {}
	for _, e in ipairs({ Calendar.invasion(now), Calendar.grand(now) }) do
		if Calendar.isActive(e, now) and not Events.overrides.stop[e.id] then list[e.id] = e end
	end
	for _, e in pairs(Events.overrides.force) do
		if Calendar.isActive(e, now) and not Events.overrides.stop[e.id] then
			for id, other in pairs(list) do if other.kind == e.kind then list[id] = nil end end
			list[e.id] = e
		end
	end
	return list
end

local function atHQ(player)
	local hrp = Combat.rootOf(player)
	return hrp and (hrp.Position - World.hq).Magnitude < 450
end

local function invasionActive()
	for _, e in pairs(Events.active) do if e.kind == "MarineInvasion" then return e end end
end

NPCs.sideOf = function(player)
	if invasionActive() and Events.sides[player] and atHQ(player) then return Events.sides[player] end
end
Combat.sides = function(a, b)
	local x, y = NPCs.sideOf(a), NPCs.sideOf(b)
	if x and y then return x ~= y end
	return nil
end

function Events.contribute(player, event, points)
	local data = Data.get(player)
	if not data or not Events.active[event.id] or os.time() >= event.finish or points <= 0 then return end
	local c = data.contrib[event.id] or { points = 0, kind = event.kind, finish = event.finish }
	c.points = c.points + points
	data.contrib[event.id] = c
	Core.stat(data, data.faction == "Marine" and "operations" or "legacy", points)
	if event.kind == "MarineInvasion" then
		local side = Events.sides[player] or data.faction
		local key = event.id .. "_" .. side
		pendingScore[key] = (pendingScore[key] or 0) + points
		if c.points >= Config.EventMinContribution and not data.rolled[event.id] then
			data.rolled[event.id] = true
			if data.faction == "Pirate" and math.random() < Config.RecruitChance then
				data.contract = true
				Core.notify(player, "RARE: you received a Marine Recruitment Contract!")
			end
		end
	end
end

-- Idempotent: the claim flag and reward are saved in the same profile write.
function Events.settle(player, data)
	for id, c in pairs(data.contrib) do
		if os.time() >= c.finish or Events.overrides.stop[id] then
			data.contrib[id] = nil
			if not data.claimed[id] and c.points >= Config.EventMinContribution then
				data.claimed[id] = true
				local points = math.floor(c.points)
				Core.notify(player, "Event reward for " .. c.kind)
				if points >= 500 then Core.title(player, data, c.kind .. " Veteran") end
				Core.reward(player, data, math.min(50000, 1000 + points * 10), math.min(5000, points), math.min(1000, points / 2))
				task.spawn(Data.save, player, false)
			end
		end
	end
end

local function bag(e)
	spawned[e.id] = spawned[e.id] or { npcs = {}, ships = {}, parts = {}, timers = {} }
	return spawned[e.id]
end

local function npc(e, key, respawn, spec)
	local b = bag(e)
	local slot = b.npcs[key]
	if slot and NPCs.alive[slot.model] then return end
	if (b.timers[key] or 0) > os.time() then return end
	b.timers[key] = os.time() + respawn
	spec.event = e.kind == "MarineInvasion"
	spec.onHit = function(player, amount) Events.contribute(player, e, amount / 10) end
	b.npcs[key] = NPCs.spawn(spec)
	return b.npcs[key]
end

local tick = {}

function tick.MarineInvasion(e)
	local hq = World.hq
	npc(e, "gate", 900, { name = "Fortress Gate", faction = "Marine", hp = 20000, damage = 0, scale = 8, static = true, blockout = true, pos = hq + Vector3.new(0, 0, -80), reward = { berries = 3000, xp = 800, rep = 100 } })
	for i = 1, 3 do
		npc(e, "mc" .. i, 120, { name = "Marine Commander", faction = "Marine", boss = true, hp = 1500, damage = 20, scale = 1.6, pos = hq + Vector3.new(i * 40 - 80, 0, -130), reward = { berries = 800, xp = 300, rep = 60 } })
		npc(e, "pc" .. i, 120, { name = "Raider Commander", faction = "Pirate", boss = true, hp = 1500, damage = 20, scale = 1.6, pos = hq + Vector3.new(i * 40 - 80, 0, 130), reward = { berries = 800, xp = 300, rep = 60 } })
	end
	local b = bag(e)
	for i, side in ipairs({ "Marine", "Pirate", "Marine", "Pirate" }) do
		local ship = b.ships[i]
		if not ship or not Ships.active[ship.model] then
			local pos = Vector3.new(hq.X - 500 + i * 200, 2, hq.Z + 380)
			ship = Ships.create(nil, Config.Ships.Brigantine, 0, CFrame.new(pos), side, side .. " Warship")
			ship.ai = true
			ship.onHit = function(player, amount) Events.contribute(player, e, amount / 10) end
			b.ships[i] = ship
		end
	end
	for _, s in pairs(b.ships) do
		for model, target in pairs(Ships.active) do
			if target.owner and Events.sides[target.owner] and Events.sides[target.owner] ~= s.faction and Ships.active[s.model] then
				Ships.fire(s.model:GetPivot().Position, target, 40)
				break
			end
		end
	end
end

function tick.GrandBountyHunt(e)
	for i = 1, 3 do
		local poi = World.pois[(i * 37 + tonumber(os.date("!%j"))) % #World.pois + 1]
		if poi.kind == "underwater" or poi.kind == "wreck" then poi = World.pois[i + 1] end
		local n = npc(e, "f" .. i, 600, { name = "Legendary Fugitive " .. i, faction = "Beast", boss = true, fugitive = true, hp = 5000, damage = 30, scale = 1.8, pos = poi.pos + Vector3.new(20, 8, 20), reward = { berries = 8000, xp = 1500, rep = 200 } })
		if n then Core.broadcast("Rumour: a legendary fugitive was seen near " .. poi.name) end
	end
end

function tick.WrathOfTheOcean(e)
	local n = 0
	for model, ship in pairs(Ships.active) do
		if ship.owner then
			n = n + 1
			local key = "s" .. ship.owner.UserId
			local beast = npc(e, key, 180, { name = "Abyss Serpent", faction = "Beast", hp = 2500, damage = 25, scale = 5, static = true, pos = model:GetPivot().Position + Vector3.new(90, -6, 0), reward = { berries = 4000, xp = 900, rep = 100 } })
			local live = bag(e).npcs[key]
			if not beast and live and NPCs.alive[live.model] and (live.root.Position - model:GetPivot().Position).Magnitude < 150 then
				Ships.fire(live.root.Position, ship, 30)
			end
		end
	end
end

function tick.LostCivilization(e)
	local b = bag(e)
	if #b.parts > 0 then return end
	for _, poi in ipairs(World.pois) do
		if poi.id:match("^major_%d_3$") then
			local pos = poi.pos + Vector3.new(0, 9, 90)
			local p = World.part({ Size = Vector3.new(3, 6, 3), Position = pos, Material = Enum.Material.Neon, Color = Color3.fromRGB(90, 230, 210) })
			World.prompt(p, "Study relic", 3, { kind = "relic", id = e.id .. poi.id, event = e, pos = pos })
			table.insert(b.parts, p)
		end
	end
end

function tick.PirateWars() end -- scored by territory captures and PvP victories

local basePrompt
local function onPrompt(player, h)
	if h.kind ~= "relic" then return basePrompt(player, h) end
	local data, hrp = Data.get(player), Combat.rootOf(player)
	if not data or not hrp or (hrp.Position - h.pos).Magnitude > 20 or data.claimed[h.id] then return end
	data.claimed[h.id] = true
	Events.contribute(player, h.event, 150)
	Core.notify(player, "Relic recorded in your journal.")
	table.insert(data.journal, "Studied a relic of the Lost Civilization.")
	Core.push(player)
end

local function begin(e)
	Events.active[e.id] = e
	Core.broadcast("Event started: " .. e.kind)
	task.spawn(Events.log, "start:" .. e.id, e.kind .. " started")
end

local function finish(e)
	Events.active[e.id] = nil
	local b = spawned[e.id]
	if b then
		for _, n in pairs(b.npcs) do NPCs.remove(n) end
		for _, s in pairs(b.ships) do if Ships.active[s.model] then Ships.active[s.model] = nil; s.model:Destroy() end end
		for _, p in pairs(b.parts) do p:Destroy() end
		spawned[e.id] = nil
	end
	if e.kind == "MarineInvasion" then Events.sides, Events.scores = {}, {} end
	Core.broadcast("Event ended: " .. e.kind)
	task.spawn(Events.log, "end:" .. e.id, e.kind .. " ended")
end

function Events.reload()
	pcall(function()
		local o = store:GetAsync("overrides")
		if o then Events.overrides = { force = o.force or {}, stop = o.stop or {} } end
	end)
end

function Events.setOverride(fn)
	local ok = pcall(function()
		Events.overrides = store:UpdateAsync("overrides", function(o)
			o = o or {}; o.force = o.force or {}; o.stop = o.stop or {}
			fn(o)
			return o
		end)
		Events.overrides.force = Events.overrides.force or {}
		Events.overrides.stop = Events.overrides.stop or {}
		MessagingService:PublishAsync("events", "reload")
	end)
	return ok
end

Core.action("joinInvasion", { "string" }, 5, function(player, data, side)
	if not invasionActive() or (side ~= "Marine" and side ~= "Pirate") then return end
	Events.sides[player] = Events.sides[player] or side
	if player.Character then
		local z = Events.sides[player] == "Marine" and -220 or 220
		Guard.allow(player, 3)
		player.Character:PivotTo(CFrame.new(World.hq + Vector3.new(0, 10, z)))
	end
end)

Core.snapshotHooks[#Core.snapshotHooks + 1] = function(_, data, snap)
	local now = os.time()
	local final, yearEnd = Calendar.finalPeriod(now, Config.FinalPeriodDays)
	local inv, grand = Calendar.invasion(now), Calendar.grand(now)
	snap.events, snap.scores = {}, Events.scores
	for _, e in pairs(Events.active) do table.insert(snap.events, { kind = e.kind, finish = e.finish, points = data.contrib[e.id] and math.floor(data.contrib[e.id].points) or 0 }) end
	snap.upcoming = { { kind = inv.kind, start = inv.start }, { kind = grand.kind, start = grand.start },
		{ kind = "Final competition", start = yearEnd - Config.FinalPeriodDays * 86400 } }
	snap.now = now
end

function Events.start()
	basePrompt = World.onPrompt
	World.onPrompt = onPrompt
	table.insert(Combat.defeatHooks, function(attacker, victim)
		local key = "evt_" .. victim.UserId
		local data = Data.get(attacker)
		if not data or (data.cooldowns[key] or 0) > os.time() then return end
		data.cooldowns[key] = os.time() + 3600
		for _, e in pairs(Events.active) do
			if e.kind == "PirateWars" or (e.kind == "MarineInvasion" and atHQ(attacker)) then Events.contribute(attacker, e, 100) end
		end
	end)
	Social.onCapture = function(crewId)
		for _, p in ipairs(Players:GetPlayers()) do
			local d = Data.get(p)
			if d and d.crewId == crewId then
				for _, e in pairs(Events.active) do if e.kind == "PirateWars" then Events.contribute(p, e, 200) end end
			end
		end
	end
	Data.onLoaded[#Data.onLoaded + 1] = Events.settle
	Players.PlayerRemoving:Connect(function(p) Events.sides[p] = nil end)
	Events.reload()
	pcall(function() MessagingService:SubscribeAsync("events", Events.reload) end)

	game:BindToClose(function()
		for key, value in pairs(pendingScore) do
			pcall(function() store:IncrementAsync("score_" .. key, math.floor(value)) end)
		end
	end)
	task.spawn(function()
		local n = 0
		local function step()
			local now = os.time()
			local current = Events.current(now)
			for id, e in pairs(Events.active) do if not current[id] then finish(e) end end
			for id, e in pairs(current) do if not Events.active[id] then begin(e) end end
			for _, e in pairs(Events.active) do
				local ok, err = pcall(tick[e.kind], e)
				if not ok then warn("[Events] " .. tostring(err)) end
			end
			Activities.finalPeriod = Calendar.finalPeriod(now, Config.FinalPeriodDays)
			n = n + 1
			local _, speed = Calendar.weather(now)
			Ships.speedFactor = speed
			if n % 6 == 0 then
				for _, p in ipairs(Players:GetPlayers()) do
					local d = Data.get(p)
					if d then Events.settle(p, d); Core.push(p) end
				end
				local inv = invasionActive()
				if inv then
					for _, side in ipairs({ "Marine", "Pirate" }) do
						local key = inv.id .. "_" .. side
						local add = math.floor(pendingScore[key] or 0)
						pendingScore[key] = nil
						pcall(function() Events.scores[side] = store:IncrementAsync("score_" .. key, add) end)
					end
				end
			end
			if n % 12 == 0 then Events.reload() end
		end
		while true do
			local ok, err = pcall(step)
			if not ok then warn("[Events] " .. tostring(err)) end
			task.wait(5)
		end
	end)
end
return Events
