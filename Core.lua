-- Networking, validation, currency and progression.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Config = require(RS.Shared.Config)
local Data = require(script.Parent.Data)

local Core = { actions = {}, snapshotHooks = {}, statHooks = {} }
local remotes = Instance.new("Folder"); remotes.Name = "Remotes"; remotes.Parent = RS
local function remote(name) local r = Instance.new("RemoteEvent"); r.Name = name; r.Parent = remotes; return r end
local actionRemote, stateRemote, notifyRemote = remote("Action"), remote("State"), remote("Notify")

function Core.notify(player, text) notifyRemote:FireClient(player, text) end
function Core.broadcast(text) notifyRemote:FireAllClients(text) end

-- Every client request goes through here: whitelist, types, rate limit, loaded profile.
function Core.action(name, types, cooldown, fn)
	Core.actions[name] = { types = types, cooldown = cooldown, fn = fn }
end

local last, busy = {}, {}
actionRemote.OnServerEvent:Connect(function(player, name, ...)
	if type(name) ~= "string" then return end
	local a, data = Core.actions[name], Data.get(player)
	if not a or not data or busy[player] then return end
	local args = { ... }
	for i, t in ipairs(a.types) do
		local v = args[i]
		if typeof(v) ~= t then return end
		if t == "number" and (v ~= v or math.abs(v) == math.huge) then return end
		if t == "string" and #v > 200 then return end
	end
	local mine = last[player] or {}; last[player] = mine
	if os.clock() - (mine[name] or 0) < a.cooldown then return end
	mine[name] = os.clock()
	-- one action at a time per player, so actions that yield cannot be double-spent
	if name ~= "attack" then busy[player] = true end
	local ok, err = pcall(a.fn, player, data, table.unpack(args, 1, #a.types))
	if name ~= "attack" then busy[player] = nil end
	if not ok then warn("[Action " .. name .. "] " .. tostring(err)) end
	if name ~= "attack" then Core.push(player) end
end)
Players.PlayerRemoving:Connect(function(p) last[p], busy[p] = nil, nil end)

function Core.push(player)
	local data = Data.get(player)
	if not data then return end
	local snap = {}
	for _, k in ipairs({ "faction", "berries", "xp", "level", "rebirths", "points", "stats", "inventory", "swords", "sword",
		"mastery", "powers", "power", "ships", "activeShip", "crewId", "bounty", "reputation", "titles", "journal",
		"quests", "contract", "allies", "settings", "discovered", "season" }) do
		snap[k] = data[k]
	end
	snap.rank = Core.rank(data)
	for _, fn in ipairs(Core.snapshotHooks) do
		local ok, err = pcall(fn, player, data, snap)
		if not ok then warn("[Snapshot] " .. tostring(err)) end
	end
	stateRemote:FireClient(player, snap)
end

function Core.rank(data)
	local list = data.faction == "Marine" and Config.MarineRanks or Config.PirateRanks
	local name = list[1][2]
	for _, r in ipairs(list) do
		if data.reputation >= r[1] then name = r[2] end
	end
	return name
end

function Core.addBerries(data, amount)
	data.berries = math.clamp(math.floor(data.berries + amount), 0, Config.MaxBerries)
end

function Core.spend(player, data, price)
	if data.berries < price then Core.notify(player, "Not enough berries."); return false end
	Core.addBerries(data, -price)
	return true
end

-- Season stats are the only input to annual titles. Kept per year and faction.
function Core.season(data)
	local key = tostring(os.date("!*t").year)
	if data.season.year ~= key then data.season = { year = key, Pirate = {}, Marine = {} } end
	return data.season[data.faction]
end

function Core.stat(data, name, amount)
	local s = Core.season(data)
	s[name] = (s[name] or 0) + amount
end

function Core.setStatMax(data, name, value)
	local s = Core.season(data)
	s[name] = math.max(s[name] or 0, math.floor(value))
end

function Core.reward(player, data, berries, xp, rep)
	Core.addBerries(data, berries or 0)
	data.reputation = data.reputation + (rep or 0)
	data.xp = data.xp + (xp or 0)
	while data.level < 100 and data.xp >= data.level * 100 do
		data.xp = data.xp - data.level * 100
		data.level = data.level + 1
		data.points = data.points + 3
		Core.notify(player, "Level " .. data.level .. "!")
	end
	Core.push(player)
end

function Core.title(player, data, title)
	local earned = data.titles[title]
	if not earned or os.date("!%Y", earned) ~= os.date("!%Y") then -- counts once per season
		data.titles[title] = os.time()
		Core.stat(data, "achievements", 1)
		Core.notify(player, "Title earned: " .. title)
	end
end

Core.action("allocate", { "string" }, 0.1, function(_, data, stat)
	if data.points > 0 and data.stats[stat] then
		data.points = data.points - 1
		data.stats[stat] = data.stats[stat] + 1
	end
end)

Core.action("rebirth", {}, 5, function(player, data)
	if data.level < 100 then Core.notify(player, "Rebirth needs level 100."); return end
	data.rebirths, data.level, data.xp, data.points = data.rebirths + 1, 1, 0, data.rebirths * 10 + 10
	data.stats = { strength = 0, defense = 0, vitality = 0 }
	Core.title(player, data, "Reborn " .. data.rebirths)
end)

Core.action("setting", { "boolean" }, 0.5, function(_, data, low) data.settings.lowGraphics = low end)
Core.action("refresh", {}, 1, function() end)
return Core
