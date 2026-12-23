-- Session-locked persistence. A profile that failed to load is never saved.
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Config = require(RS.Shared.Config)

local Data = { profiles = {}, onLoaded = {}, beforeSave = {} }
local store = DataStoreService:GetDataStore(Config.DataPrefix .. "Players")
local server = game.JobId ~= "" and game.JobId or ("studio-" .. tostring(math.random(1, 1e9)))
local LOCK_SECONDS = 180

local function template()
	return {
		version = Config.DataVersion, faction = "Pirate", berries = Config.StartingBerries,
		xp = 0, level = 1, rebirths = 0, points = 0, stats = { strength = 0, defense = 0, vitality = 0 },
		inventory = { Tonic = 3 }, swords = { Fists = true }, sword = "Fists", mastery = {},
		powers = {}, power = "", ships = { { class = "Dinghy", upgrade = 0 } }, activeShip = 1,
		crewId = "", bounty = 0, reputation = 0, titles = {}, discovered = {}, journal = {},
		quests = {}, questsDone = 0, claimed = {}, contrib = {}, rolled = {}, contract = false,
		allies = {}, defections = 0, season = {}, settings = { lowGraphics = false }, cooldowns = {},
		ledger = {},
	}
end

local function retry(fn)
	for attempt = 1, 4 do
		local ok, result = pcall(fn)
		if ok then return true, result end
		warn("[Data] " .. tostring(result))
		task.wait(2 ^ attempt)
	end
	return false
end

local function load(player)
	local locked = false
	local ok, data = retry(function()
		return store:UpdateAsync("p_" .. player.UserId, function(old)
			old = old or template()
			local lock = old.lock
			if lock and lock.server ~= server and os.time() - lock.time < LOCK_SECONDS then
				locked = true
				return nil
			end
			locked = false
			old.lock = { server = server, time = os.time() }
			return old
		end)
	end)
	if not ok or locked or not data then
		player:Kick("Your save could not be opened safely. Please rejoin in a few minutes.")
		return
	end
	for k, v in pairs(template()) do
		if data[k] == nil then data[k] = v end
	end
	if not player.Parent then
		Data.profiles[player] = data
		Data.save(player, true)
		return
	end
	Data.profiles[player] = data
	for _, fn in ipairs(Data.onLoaded) do task.spawn(fn, player, data) end
end

function Data.save(player, release)
	local data = Data.profiles[player]
	if not data then return false end
	for _, fn in ipairs(Data.beforeSave) do pcall(fn, player, data) end
	local ok = retry(function()
		store:UpdateAsync("p_" .. player.UserId, function(old)
			if old and old.lock and old.lock.server ~= server then return nil end
			data.lock = (not release) and { server = server, time = os.time() } or nil
			return data
		end)
	end)
	if release then Data.profiles[player] = nil end
	return ok
end

function Data.get(player) return Data.profiles[player] end

function Data.start()
	Players.PlayerAdded:Connect(load)
	for _, p in ipairs(Players:GetPlayers()) do task.spawn(load, p) end
	Players.PlayerRemoving:Connect(function(p) Data.save(p, true) end)
	task.spawn(function()
		while true do
			task.wait(60)
			for p in pairs(Data.profiles) do task.spawn(Data.save, p, false) end
		end
	end)
	game:BindToClose(function()
		local pending = 0
		for p in pairs(Data.profiles) do
			pending = pending + 1
			task.spawn(function() Data.save(p, true); pending = pending - 1 end)
		end
		local t = os.clock()
		while pending > 0 and os.clock() - t < 25 do task.wait(0.2) end
	end)
end
return Data
