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

local releasing, inflight = {}, 0

local function load(player)
	local data, locked
	-- A server hop can arrive before the old server releases the lock, so wait for it.
	for _ = 1, 5 do
		local ok, result = retry(function()
			return store:UpdateAsync("p_" .. player.UserId, function(old)
				old = old or template()
				local lock = old.lock
				locked = lock ~= nil and lock.server ~= server and os.time() - lock.time < LOCK_SECONDS
				if locked then return nil end
				old.lock = { server = server, time = os.time() }
				return old
			end)
		end)
		data = ok and result or nil
		if not ok or not locked or not player.Parent then break end
		task.wait(7)
	end
	if not data or locked then
		player:Kick("Your save could not be opened safely. Please rejoin in a few minutes.")
		return
	end
	for k, v in pairs(template()) do
		if data[k] == nil then data[k] = v end
	end
	Data.profiles[player] = data
	if not player.Parent then Data.save(player, true); return end
	for _, fn in ipairs(Data.onLoaded) do task.spawn(fn, player, data) end
end

function Data.save(player, release)
	local data = Data.profiles[player]
	if not data then return false end
	if releasing[data] and not release then return false end -- never re-lock a released profile
	if release then releasing[data] = true end
	for _, fn in ipairs(Data.beforeSave) do pcall(fn, player, data) end
	inflight = inflight + 1
	local stolen = false
	local ok = retry(function()
		store:UpdateAsync("p_" .. player.UserId, function(old)
			stolen = old ~= nil and old.lock ~= nil and old.lock.server ~= server
			if stolen or (releasing[data] and not release) then return nil end
			data.lock = (not release) and { server = server, time = os.time() } or nil
			return data
		end)
	end)
	inflight = inflight - 1
	if release then Data.profiles[player] = nil end
	if stolen and player.Parent then
		Data.profiles[player] = nil
		player:Kick("Your save is open on another server.")
	end
	return ok and not stolen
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
		while (pending > 0 or inflight > 0) and os.clock() - t < 25 do task.wait(0.2) end
	end)
end
return Data
