-- Crews, duels, secret alliances, trading, recruitment, defection, territory.
local DataStoreService = game:GetService("DataStoreService")
local MessagingService = game:GetService("MessagingService")
local TextService = game:GetService("TextService")
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Config = require(RS.Shared.Config)
local Data = require(script.Parent.Data)
local Core = require(script.Parent.Core)
local Guard = require(script.Parent.Guard)
local Combat = require(script.Parent.Combat)
local World = require(script.Parent.World)

local Social = { crews = {}, territory = {}, offers = {}, onDefect = nil, onCapture = nil }
local crewStore = DataStoreService:GetDataStore(Config.DataPrefix .. "Crews")
local globalStore = DataStoreService:GetDataStore(Config.DataPrefix .. "Global")

-- All player-written text shown to others must pass Roblox filtering.
function Social.filter(player, text)
	local ok, out = pcall(function()
		return TextService:FilterStringAsync(text, player.UserId):GetNonChatStringForBroadcastAsync()
	end)
	if ok and not out:find("#") then return out end
end

function Social.crewPower(id)
	local c = Social.crews[id]
	if not c then return 0 end
	local n = 0
	for _ in pairs(c.members) do n = n + 1 end
	return n * 50 + math.floor((c.xp or 0) / 10)
end

local function editCrew(id, fn)
	local ok, crew = pcall(function()
		return crewStore:UpdateAsync(id, function(old) if old then return fn(old) end end)
	end)
	if ok and crew then Social.crews[id] = crew; return crew end
end

local function loadCrew(id)
	local ok, crew = pcall(function() return crewStore:GetAsync(id) end)
	if ok and crew then Social.crews[id] = crew end
	return ok, crew
end

local pendingXp = {}
function Social.addCrewXp(data, amount)
	if data.crewId ~= "" then pendingXp[data.crewId] = (pendingXp[data.crewId] or 0) + amount end
end

local function leaveCrew(player, data)
	local id, uid = data.crewId, tostring(player.UserId)
	if id == "" then return end
	editCrew(id, function(c)
		c.members[uid] = nil
		if c.leader == uid then c.leader = next(c.members) or "" end
		return c
	end)
	data.crewId = ""
end

Core.action("createCrew", { "string" }, 10, function(player, data, raw)
	if data.crewId ~= "" or #raw < 3 or #raw > 24 or data.berries < 1000 then
		Core.notify(player, "Need 1,000 berries, no crew, and a 3-24 letter name."); return
	end
	local name = Social.filter(player, raw)
	if not name then Core.notify(player, "That name was not allowed."); return end
	local id, uid = game:GetService("HttpService"):GenerateGUID(false), tostring(player.UserId)
	local crew = { id = id, name = name, faction = data.faction, leader = uid, members = { [uid] = true }, xp = 0 }
	if not Core.spend(player, data, 1000) then return end -- pay first, refund on failure
	if pcall(function() crewStore:SetAsync(id, crew) end) then
		Social.crews[id], data.crewId = crew, id
	else
		Core.addBerries(data, 1000)
	end
end)

local function offer(kind, from, to, payload)
	Social.offers[to] = { kind = kind, from = from, payload = payload, expires = os.clock() + 60 }
	Core.notify(to, from.Name .. " sent you a " .. kind .. " request. Open the Social tab.")
	Core.push(to)
end

local function other(player, id)
	local p = Players:GetPlayerByUserId(id)
	local d = p and Data.get(p)
	if p and p ~= player and d then return p, d end
end

Core.action("inviteCrew", { "number" }, 3, function(player, data, id)
	local p, d = other(player, id)
	local crew = Social.crews[data.crewId]
	if p and crew and crew.leader == tostring(player.UserId) and d.crewId == "" and d.faction == crew.faction then offer("crew", player, p, data.crewId) end
end)
Core.action("leaveCrew", {}, 5, function(player, data) leaveCrew(player, data) end)
Core.action("duel", { "number" }, 3, function(player, _, id) local p = other(player, id); if p then offer("duel", player, p) end end)
Core.action("ally", { "number" }, 3, function(player, _, id) local p = other(player, id); if p then offer("alliance", player, p) end end)
Core.action("breakAlly", { "number" }, 1, function(player, data, id)
	data.allies[tostring(id)] = nil
	local p, d = other(player, id)
	if p then d.allies[tostring(player.UserId)] = nil; Core.notify(p, player.Name .. " betrayed your alliance!"); Core.push(p) end
	data.reputation = math.max(0, data.reputation - 50)
end)

-- Trade: give `item` x qty, asking `price` berries.
Core.action("trade", { "number", "string", "number", "number" }, 5, function(player, data, id, item, qty, price)
	local p = other(player, id)
	qty, price = math.floor(qty), math.floor(price)
	if p and Config.Items[item] and qty > 0 and (data.inventory[item] or 0) >= qty and price >= 0 and price <= 50000 then
		offer("trade", player, p, { item = item, qty = qty, price = price })
	end
end)

Core.action("recruit", { "number" }, 10, function(player, data, id)
	local p, d = other(player, id)
	if not p then return end
	if data.faction ~= "Marine" or data.reputation < 1500 then Core.notify(player, "Lieutenants and above can recruit."); return end
	if d.faction ~= "Pirate" or d.level < 15 or d.bounty >= 10000 then Core.notify(player, "They are not eligible (level 15+, bounty under 10,000)."); return end
	offer("recruitment", player, p)
end)

local function changeFaction(player, data, faction)
	if (data.cooldowns.defect or 0) > os.time() then Core.notify(player, "You can change faction once a week."); return false end
	leaveCrew(player, data)
	if Social.onDefect then Social.onDefect(player, data.faction) end
	data.faction, data.reputation, data.bounty = faction, 0, 0
	data.defections = data.defections + 1
	data.cooldowns.defect = os.time() + 7 * 86400
	Core.broadcast(player.Name .. " has joined the " .. faction .. "s.")
	return true
end

Core.action("defect", {}, 5, function(player, data) if data.faction == "Marine" then changeFaction(player, data, "Pirate") end end)
Core.action("useContract", {}, 5, function(player, data)
	if data.faction == "Pirate" and data.contract and changeFaction(player, data, "Marine") then data.contract = false end
end)

Core.action("respond", { "boolean" }, 1, function(player, data, accept)
	local o = Social.offers[player]
	Social.offers[player] = nil
	if not o or not accept or os.clock() > o.expires then return end
	local from, fd = o.from, Data.get(o.from)
	if not from.Parent or not fd then return end
	if o.kind == "duel" then
		Combat.duels[player], Combat.duels[from] = from, player
	elseif o.kind == "alliance" then
		data.allies[tostring(from.UserId)], fd.allies[tostring(player.UserId)] = true, true
	elseif o.kind == "crew" and data.crewId == "" then
		local crew = editCrew(o.payload, function(c)
			local n = 0
			for _ in pairs(c.members) do n = n + 1 end
			if n >= 30 or c.faction ~= data.faction then return nil end
			c.members[tostring(player.UserId)] = true
			return c
		end)
		if crew and crew.members[tostring(player.UserId)] then data.crewId = o.payload end
	elseif o.kind == "trade" then
		local t = o.payload
		if (fd.inventory[t.item] or 0) < t.qty or data.berries < t.price then Core.notify(player, "Trade no longer possible."); return end
		local day = math.floor(os.time() / 86400)
		if fd.cooldowns.tradeDay ~= day then fd.cooldowns.tradeDay, fd.cooldowns.tradeSum = day, 0 end
		if fd.cooldowns.tradeSum + t.price > 100000 then Core.notify(player, "Seller hit the daily trade limit."); return end
		fd.cooldowns.tradeSum = fd.cooldowns.tradeSum + t.price
		fd.inventory[t.item] = fd.inventory[t.item] - t.qty
		data.inventory[t.item] = (data.inventory[t.item] or 0) + t.qty
		Core.addBerries(data, -t.price)
		Core.addBerries(fd, t.price)
		task.spawn(Data.save, player, false)
		task.spawn(Data.save, from, false)
	elseif o.kind == "recruitment" and data.faction == "Pirate" then
		if changeFaction(player, data, "Marine") then
			local year = os.date("!*t").year
			if data.cooldowns.recruitedYear ~= year then
				data.cooldowns.recruitedYear = year
				Core.stat(fd, "recruits", 1)
			end
		end
	end
	Core.push(from)
end)

Core.snapshotHooks[#Core.snapshotHooks + 1] = function(player, data, snap)
	local o = Social.offers[player]
	if o and os.clock() < o.expires then
		local t = o.payload
		snap.offer = { kind = o.kind, from = o.from.Name, detail = o.kind == "trade" and (t.qty .. " " .. t.item .. " for " .. t.price) or "" }
	end
	snap.crew = Social.crews[data.crewId]
	snap.crewPower = Social.crewPower(data.crewId)
	snap.players = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= player and Data.get(p) then table.insert(snap.players, { id = p.UserId, name = p.Name, faction = Data.get(p).faction }) end
	end
	snap.territory = Social.territory
end

function Social.start()
	Combat.contested = function(a, b) -- rival crews may fight at a territory flag
		local da, db = Data.get(a), Data.get(b)
		local ra, rb = Combat.rootOf(a), Combat.rootOf(b)
		if not (da and db and ra and rb) or da.crewId == "" or db.crewId == "" or da.crewId == db.crewId then return false end
		for _, poi in ipairs(World.pois) do
			if poi.flag and (ra.Position - poi.flag).Magnitude < 80 and (rb.Position - poi.flag).Magnitude < 80 then return true end
		end
		return false
	end
	Data.onLoaded[#Data.onLoaded + 1] = function(player, data)
		if data.crewId ~= "" then
			local ok, crew = loadCrew(data.crewId)
			if ok and (not crew or not crew.members[tostring(player.UserId)]) then data.crewId = "" end
		end
		Core.push(player)
	end
	pcall(function() Social.territory = globalStore:GetAsync("territory") or {} end)
	pcall(function()
		MessagingService:SubscribeAsync("territory", function(msg) Social.territory[msg.Data.poi] = msg.Data.owner end)
	end)
	Players.PlayerRemoving:Connect(function(p) Social.offers[p] = nil end)

	task.spawn(function() -- territory capture: 20 uncontested seconds at a flag
		local progress = {}
		while true do
			task.wait(2)
			for _, poi in ipairs(World.pois) do
				if poi.flag and poi.id ~= "major_1_1" then
					local crews, count, who = {}, 0, nil
					for _, p in ipairs(Players:GetPlayers()) do
						local d, hrp = Data.get(p), Combat.rootOf(p)
						if d and hrp and not Guard.flagged(p) and d.crewId ~= "" and (hrp.Position - poi.flag).Magnitude < 30 then
							if not crews[d.crewId] then crews[d.crewId], count = true, count + 1 end
							who = d
						end
					end
					local owner = Social.territory[poi.id]
					if count == 1 and (not owner or owner.crewId ~= who.crewId) then
						local pr = progress[poi.id]
						if not pr or pr.crew ~= who.crewId then pr = { crew = who.crewId, t = 0 }; progress[poi.id] = pr end
						pr.t = pr.t + 2
						if pr.t >= 20 then
							progress[poi.id] = nil
							local crew = Social.crews[who.crewId]
							local entry = { crewId = who.crewId, name = crew and crew.name or "Crew" }
							Social.territory[poi.id] = entry
							pcall(function()
								globalStore:UpdateAsync("territory", function(old) old = old or {}; old[poi.id] = entry; return old end)
								MessagingService:PublishAsync("territory", { poi = poi.id, owner = entry })
							end)
							Social.addCrewXp(who, 500)
							if Social.onCapture then Social.onCapture(who.crewId) end
							Core.broadcast(entry.name .. " conquered " .. poi.name .. "!")
						end
					else
						progress[poi.id] = nil
					end
				end
			end
		end
	end)

	task.spawn(function() -- secret alliances can be witnessed
		while true do
			task.wait(30)
			for _, a in ipairs(Players:GetPlayers()) do
				local da, ra = Data.get(a), Combat.rootOf(a)
				if da and ra and da.faction == "Marine" then
					for _, b in ipairs(Players:GetPlayers()) do
						local db, rb = Data.get(b), Combat.rootOf(b)
						if db and rb and db.faction == "Pirate" and da.allies[tostring(b.UserId)] and (ra.Position - rb.Position).Magnitude < 30 then
							for _, w in ipairs(Players:GetPlayers()) do
								local rw = Combat.rootOf(w)
								if w ~= a and w ~= b and rw and (rw.Position - ra.Position).Magnitude < 60 and math.random() < 0.1 then
									da.reputation = math.max(0, da.reputation - 100)
									db.reputation = math.max(0, db.reputation - 100)
									Core.broadcast("Scandal! " .. a.Name .. " and " .. b.Name .. " were seen conspiring.")
									break
								end
							end
						end
					end
				end
			end
		end
	end)

	task.spawn(function()
		local ticks = 0
		while true do
			task.wait(30)
			ticks = ticks + 1
			for id, xp in pairs(pendingXp) do
				pendingXp[id] = nil
				editCrew(id, function(c) c.xp = (c.xp or 0) + xp; return c end)
			end
			if ticks % 4 == 0 then
				pcall(function() Social.territory = globalStore:GetAsync("territory") or Social.territory end)
				for id in pairs(Social.crews) do loadCrew(id) end
			end
			if ticks % 20 == 0 then -- territory income every 10 minutes
				for _, p in ipairs(Players:GetPlayers()) do
					local d, held = Data.get(p), 0
					if d and d.crewId ~= "" then
						for _, t in pairs(Social.territory) do if t.crewId == d.crewId then held = held + 1 end end
						if held > 0 then Core.reward(p, d, held * 250) end
					end
				end
			end
		end
	end)
end
return Social
