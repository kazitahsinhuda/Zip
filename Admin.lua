local DataStoreService = game:GetService("DataStoreService")
local MessagingService = game:GetService("MessagingService")
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Config = require(RS.Shared.Config)
local Data = require(script.Parent.Data)
local Core = require(script.Parent.Core)
local Social = require(script.Parent.Social)
local Events = require(script.Parent.Events)

local Admin = { gifts = {} }
local store = DataStoreService:GetDataStore(Config.DataPrefix .. "Global")
local MAX_REWARD = 100000

local function isAdmin(p) return table.find(Config.AdminUserIds, p.UserId) ~= nil end

local function action(name, types, fn)
	Core.action(name, types, 3, function(player, data, ...)
		if not isAdmin(player) then warn("[Admin] rejected " .. player.UserId); return end
		task.spawn(Events.log, "admin:" .. os.time() .. player.UserId .. name, player.Name .. " used " .. name)
		fn(player, data, ...)
	end)
end

local function announce(text)
	pcall(function() MessagingService:PublishAsync("announce", text) end)
end

local function claimGifts(player, data)
	for _, g in ipairs(Admin.gifts) do
		if g.expires > os.time() and not data.claimed["gift:" .. g.id] then
			data.claimed["gift:" .. g.id] = true
			Core.reward(player, data, g.berries)
			Core.notify(player, "Free reward: " .. g.berries .. " berries")
			task.spawn(Data.save, player, false)
		end
	end
end

local function loadGifts()
	pcall(function() Admin.gifts = store:GetAsync("gifts") or {} end)
	for _, p in ipairs(Players:GetPlayers()) do
		local d = Data.get(p)
		if d then claimGifts(p, d) end
	end
end

action("adminGiftAll", { "number" }, function(player, _, amount)
	amount = math.clamp(math.floor(amount), 1, MAX_REWARD)
	pcall(function()
		store:UpdateAsync("gifts", function(old)
			local keep = {}
			for _, g in ipairs(old or {}) do if g.expires > os.time() then table.insert(keep, g) end end
			table.insert(keep, { id = game:GetService("HttpService"):GenerateGUID(false), berries = amount, expires = os.time() + 7 * 86400 })
			return keep
		end)
		MessagingService:PublishAsync("gifts", "reload")
	end)
	Core.notify(player, "Gift created for everyone (7 days).")
end)

action("adminGive", { "number", "number" }, function(player, _, userId, amount)
	local target = Players:GetPlayerByUserId(userId)
	local d = target and Data.get(target)
	if d then Core.reward(target, d, math.clamp(math.floor(amount), 1, MAX_REWARD)) else Core.notify(player, "Player must be in this server.") end
end)

local kinds = { MarineInvasion = true, PirateWars = true, GrandBountyHunt = true, LostCivilization = true, WrathOfTheOcean = true }
action("adminStart", { "string", "number" }, function(player, _, kind, minutes)
	if not kinds[kind] then return end
	local now = os.time()
	local e = { kind = kind, id = "admin:" .. kind .. ":" .. now, start = now, finish = now + math.clamp(math.floor(minutes), 1, 2880) * 60 }
	if Events.setOverride(function(o) o.force[kind] = e end) then announce("Special event: " .. kind) end
end)

action("adminStop", { "string" }, function(_, _, kind)
	if not kinds[kind] then return end
	local ids = {}
	for id, e in pairs(Events.active) do if e.kind == kind then table.insert(ids, id) end end
	Events.setOverride(function(o)
		for _, id in ipairs(ids) do o.stop[id] = true end
		o.force[kind] = nil
	end)
end)

action("adminAnnounce", { "string" }, function(player, _, raw)
	local text = Social.filter(player, raw)
	if text then announce("[Announcement] " .. text) end
end)
action("adminStreamer", { "string" }, function(player, _, raw)
	local text = Social.filter(player, raw)
	if text then announce("[Streamer live] " .. text) end
end)

Core.snapshotHooks[#Core.snapshotHooks + 1] = function(player, _, snap) snap.isAdmin = isAdmin(player) end

function Admin.start()
	Data.onLoaded[#Data.onLoaded + 1] = claimGifts
	pcall(function()
		MessagingService:SubscribeAsync("announce", function(m) Core.broadcast(m.Data) end)
		MessagingService:SubscribeAsync("gifts", loadGifts)
	end)
	task.spawn(function() while true do loadGifts(); task.wait(120) end end)
end
return Admin
