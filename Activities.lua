-- Exploration, treasure, puzzles, quests, shops, bounties and defeat rewards.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Config = require(RS.Shared.Config)
local Data = require(script.Parent.Data)
local Core = require(script.Parent.Core)
local Guard = require(script.Parent.Guard)
local World = require(script.Parent.World)
local Combat = require(script.Parent.Combat)
local NPCs = require(script.Parent.NPCs)
local Ships = require(script.Parent.Ships)
local Social = require(script.Parent.Social)

local A = { finalPeriod = false }

A.Quests = {
	hunt = { name = "Clear 10 enemies", counter = "npc", need = 10, berries = 800, xp = 300 },
	chart = { name = "Visit 3 new places", counter = "discover", need = 3, berries = 1000, xp = 250 },
	plunder = { name = "Open 5 treasures", counter = "treasure", need = 5, berries = 1500, xp = 250 },
	warden = { name = "Defeat a boss", counter = "boss", need = 1, berries = 2500, xp = 600 },
	navy = { name = "Sink 3 enemy ships", counter = "ship", need = 3, berries = 3000, xp = 700 },
	finale = { name = "Final Tide: clear 30 enemies", counter = "npc", need = 30, berries = 10000, xp = 3000, final = true },
}

function A.bump(player, data, counter)
	for id, q in pairs(data.quests) do
		local def = A.Quests[id]
		if def and def.counter == counter then
			q.n = q.n + 1
			if q.n >= def.need then
				data.quests[id] = nil
				data.questsDone = data.questsDone + 1
				Core.stat(data, data.faction == "Marine" and "operations" or "legacy", 25)
				Core.notify(player, "Quest complete: " .. def.name)
				Core.reward(player, data, def.berries, def.xp, 50)
			end
		end
	end
end

Core.action("quest", { "string" }, 1, function(player, data, id)
	local def = A.Quests[id]
	if not def or (def.final and not A.finalPeriod) or data.quests[id] then return end
	local key = "q_" .. id
	if (data.cooldowns[key] or 0) > os.time() then Core.notify(player, "Come back later for that quest."); return end
	data.cooldowns[key] = os.time() + 3600
	data.quests[id] = { n = 0 }
end)

local function give(data, item, n) data.inventory[item] = (data.inventory[item] or 0) + n end

local clueNames = {}
World.onPrompt = function(player, h)
	local data, hrp = Data.get(player), Combat.rootOf(player)
	if not data or not hrp or Guard.flagged(player) or (hrp.Position - h.pos).Magnitude > 20 then return end
	if h.kind == "chest" then
		if (data.cooldowns[h.id] or 0) > os.time() then Core.notify(player, "Already looted. It refills daily."); return end
		data.cooldowns[h.id] = os.time() + 86400
		local bonus = (A.finalPeriod and data.faction == "Pirate") and 2 or 1
		give(data, "AncientCoin", h.tier)
		if math.random() < 0.08 * h.tier then give(data, "SeaPearl", 1) end
		if h.tier == 3 and math.random() < 0.15 then give(data, "RoyalIdol", 1) end
		if math.random() < 0.3 then
			local hidden = {}
			for _, p in ipairs(World.pois) do if p.hidden and not data.discovered[p.id] then table.insert(hidden, p) end end
			if #hidden > 0 then
				local p = hidden[math.random(#hidden)]
				local clue = string.format("A torn chart marks something near X %d, Z %d.", math.floor(p.pos.X / 100) * 100, math.floor(p.pos.Z / 100) * 100)
				table.insert(data.journal, clue)
				if #data.journal > 40 then table.remove(data.journal, 1) end
				Core.notify(player, clue)
			end
		end
		A.bump(player, data, "treasure")
		Core.reward(player, data, 150 * h.tier * h.tier * bonus, 40 * h.tier, 5)
	elseif h.kind == "pillar" then
		local key = player.UserId .. h.id
		local step = clueNames[key] or 1
		if h.order[step] ~= h.index then clueNames[key] = 1; Core.notify(player, "The stones go silent."); return end
		clueNames[key] = step + 1
		if step == #h.order then
			clueNames[key] = 1
			if (data.cooldowns["ruin_" .. h.id] or 0) > os.time() then return end
			data.cooldowns["ruin_" .. h.id] = os.time() + 7 * 86400
			give(data, "RoyalIdol", 1)
			table.insert(data.journal, "Solved the ruin of " .. h.id .. ".")
			Core.title(player, data, "Ruin Reader")
			Core.reward(player, data, 3000, 500, 50)
		end
	end
end

local function killRewards(player, npc)
	local data = Data.get(player)
	if not data then return end
	local r = npc.spec.reward or {}
	A.bump(player, data, "npc")
	if npc.spec.boss then
		A.bump(player, data, "boss")
		Core.title(player, data, "Warden Breaker")
		Core.stat(data, data.faction == "Marine" and "operations" or "legacy", 50)
	end
	if data.faction == "Marine" and (npc.spec.fugitive or (npc.spec.boss and npc.spec.faction == "Pirate")) then Core.stat(data, "captures", 1) end
	if data.faction == "Pirate" and npc.spec.faction == "Marine" then data.bounty = data.bounty + (npc.spec.boss and 2000 or 50) end
	Social.addCrewXp(data, npc.spec.boss and 200 or 10)
	local hrp = Combat.rootOf(player)
	if hrp and data.crewId ~= "" then -- crewmates nearby share experience
		for _, p in ipairs(Players:GetPlayers()) do
			local d, o = Data.get(p), Combat.rootOf(p)
			if p ~= player and d and o and d.crewId == data.crewId and (o.Position - hrp.Position).Magnitude < 100 then
				Core.reward(p, d, 0, math.floor((r.xp or 0) * 0.3))
			end
		end
	end
	Core.reward(player, data, r.berries, r.xp, r.rep)
end

local function defeat(attacker, victim, duel)
	local a, v = Data.get(attacker), Data.get(victim)
	if not a or not v then return end
	Core.broadcast(attacker.Name .. " defeated " .. victim.Name)
	local key = "kill_" .. victim.UserId
	if (a.cooldowns[key] or 0) > os.time() then return end -- anti win-trading: once a day per victim
	a.cooldowns[key] = os.time() + 86400
	if duel then Core.reward(attacker, a, 0, 100, 20); return end
	if a.faction == "Pirate" and v.faction == "Marine" then
		a.bounty = a.bounty + 1000
		Core.stat(a, "legacy", 20)
	elseif a.faction == "Marine" and v.faction == "Pirate" and v.bounty > 0 then
		Core.stat(a, "captures", 1)
		Core.reward(attacker, a, v.bounty, 0, 100)
		v.bounty = 0
		Core.title(attacker, a, "First Arrest")
	end
	Core.reward(attacker, a, 0, 200, 40)
end

Core.action("buySword", { "string" }, 1, function(player, data, name)
	local s = Config.Swords[name]
	if s and not data.swords[name] and Core.spend(player, data, s.price) then data.swords[name] = true end
end)
Core.action("equipSword", { "string" }, 0.5, function(_, data, name) if data.swords[name] then data.sword = name end end)
Core.action("buyPower", { "string" }, 1, function(player, data, name)
	local p = Config.Powers[name]
	if p and not data.powers[name] and Core.spend(player, data, p.price) then data.powers[name] = true; data.power = name end
end)
Core.action("equipPower", { "string" }, 0.5, function(_, data, name) if data.powers[name] then data.power = name end end)
Core.action("buyTonic", {}, 0.5, function(player, data) if Core.spend(player, data, Config.Items.Tonic.price) then give(data, "Tonic", 1) end end)
Core.action("useTonic", {}, 5, function(player, data)
	local _, hum = Combat.rootOf(player)
	if hum and (data.inventory.Tonic or 0) > 0 then data.inventory.Tonic = data.inventory.Tonic - 1; hum.Health = math.min(hum.MaxHealth, hum.Health + 50) end
end)
Core.action("sell", { "string" }, 0.3, function(_, data, name)
	local item = Config.Items[name]
	if item and item.value and (data.inventory[name] or 0) > 0 then
		data.inventory[name] = data.inventory[name] - 1
		Core.addBerries(data, item.value)
	end
end)
local function marketOffer()
	local day = math.floor(os.time() / 86400)
	local name = Config.BlackMarket[day % #Config.BlackMarket + 1]
	return name, math.floor(Config.Items[name].value * 1.6), day
end
Core.action("blackMarket", {}, 2, function(player, data)
	local name, price, day = marketOffer()
	if data.faction ~= "Pirate" or data.cooldowns.market == day then Core.notify(player, "Nothing for you today."); return end
	if Core.spend(player, data, price) then data.cooldowns.market = day; give(data, name, 1) end
end)

Core.snapshotHooks[#Core.snapshotHooks + 1] = function(player, data, snap)
	snap.questDefs = A.Quests
	snap.finalPeriod = A.finalPeriod
	local name, price = marketOffer()
	snap.market = { name = name, price = price }
	snap.map = {}
	for _, p in ipairs(World.pois) do
		if not p.hidden or data.discovered[p.id] then
			table.insert(snap.map, { name = p.name, x = p.pos.X, z = p.pos.Z, kind = p.kind, seen = data.discovered[p.id] ~= nil, id = p.id })
		end
	end
	snap.intel = {}
	local hrp = Combat.rootOf(player)
	for _, p in ipairs(Players:GetPlayers()) do
		local d, o = Data.get(p), Combat.rootOf(p)
		if d and o and d.faction == "Pirate" and d.bounty > 0 then
			local line = p.Name .. ": bounty " .. d.bounty
			if A.finalPeriod and data.faction == "Marine" then line = line .. string.format(" at X %d, Z %d", math.floor(o.Position.X), math.floor(o.Position.Z)) end
			table.insert(snap.intel, line)
		end
	end
	if A.finalPeriod and data.faction == "Pirate" and hrp then
		local best, dist = nil, math.huge
		for _, p in ipairs(World.pois) do
			local d = (p.pos - hrp.Position).Magnitude
			if d < dist and (data.cooldowns["chest_" .. p.id] or 0) <= os.time() and p.kind ~= "fortress" then best, dist = p, d end
		end
		if best then table.insert(snap.intel, string.format("Treasure chart: possible haul at %s (X %d, Z %d)", best.name, math.floor(best.pos.X), math.floor(best.pos.Z))) end
	end
end

function A.start()
	NPCs.onKill = killRewards
	table.insert(Combat.defeatHooks, defeat)
	Ships.onSink = function(player, ship)
		local data = Data.get(player)
		if not data then return end
		A.bump(player, data, "ship")
		if not ship.owner then Core.reward(player, data, 1000, 250, 30) end
	end
	task.spawn(function()
		while true do
			task.wait(2)
			local year = os.date("!*t").year
			for _, player in ipairs(Players:GetPlayers()) do
				local data, hrp = Data.get(player), Combat.rootOf(player)
				if data and hrp and not Guard.flagged(player) then
					for _, p in ipairs(World.pois) do
						if data.discovered[p.id] ~= year and (hrp.Position - p.pos).Magnitude < p.radius + 20 then
							local first = data.discovered[p.id] == nil
							data.discovered[p.id] = year
							Core.stat(data, "exploration", p.hidden and 3 or 1)
							if first then
								A.bump(player, data, "discover")
								Core.notify(player, "Discovered " .. p.name)
								Core.reward(player, data, p.hidden and 750 or 100, p.hidden and 200 or 40, 10)
							end
						end
					end
				end
			end
		end
	end)
end
return A
