-- Global annual rankings, built only from real profile data.
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Config = require(RS.Shared.Config)
local Calendar = require(RS.Shared.Calendar)
local Titles = require(RS.Shared.Titles)
local Data = require(script.Parent.Data)
local Core = require(script.Parent.Core)
local Social = require(script.Parent.Social)

local C = { history = {}, leaders = {} }
local store = DataStoreService:GetDataStore(Config.DataPrefix .. "Global")
local written = {}

local function board(year, faction, cat)
	return DataStoreService:GetOrderedDataStore(Config.DataPrefix .. "R" .. year .. "_" .. faction .. "_" .. cat)
end

local function refresh(data)
	local wealth = data.berries
	for name, n in pairs(data.inventory) do
		local item = Config.Items[name]
		if item and item.value then wealth = wealth + item.value * n end
	end
	local fleet = 0
	for _, s in ipairs(data.ships) do fleet = fleet + Config.Ships[s.class].power * (1 + s.upgrade * 0.1) end
	local combat = data.level + data.rebirths * 100 + data.stats.strength + data.stats.defense + data.stats.vitality
	for _, m in pairs(data.mastery) do combat = combat + m / 10 end
	local s = Core.season(data)
	s.fleet, s.combat = math.floor(fleet), math.floor(combat)
	if data.faction == "Pirate" then
		s.wealth, s.crew = wealth, Social.crewPower(data.crewId)
	end
	return s
end

local function cats(faction) return faction == "Marine" and Config.MarineCategories or Config.PirateCategories end

function C.publish(player, data)
	local s = refresh(data)
	local year = tonumber(data.season.year)
	local cache = written[player] or {}; written[player] = cache
	for _, cat in ipairs(cats(data.faction)) do
		local v, key = math.floor(s[cat] or 0), year .. data.faction .. cat
		if cache[key] ~= v then
			if pcall(function() board(year, data.faction, cat):SetAsync(tostring(player.UserId), v) end) then cache[key] = v end
		end
	end
end

function C.remove(player, faction)
	local year = Calendar.year(os.time())
	for _, cat in ipairs(cats(faction)) do
		pcall(function() board(year, faction, cat):RemoveAsync(tostring(player.UserId)) end)
	end
	written[player] = nil
end

local function gather(year, faction, categories)
	local entries = {}
	for _, cat in ipairs(categories) do
		local page = board(year, faction, cat):GetSortedAsync(false, 100):GetCurrentPage()
		for _, row in ipairs(page) do
			entries[row.key] = entries[row.key] or {}
			entries[row.key][cat] = row.value
		end
	end
	for id, s in pairs(entries) do
		for _, cat in ipairs(categories) do
			if s[cat] == nil then s[cat] = board(year, faction, cat):GetAsync(id) or 0; task.wait(0.2) end
		end
	end
	return entries
end

local function winner(id)
	if not id then return false end
	local name = id
	pcall(function() name = Players:GetNameFromUserIdAsync(tonumber(id)) end)
	local entry = { id = id, name = name, members = {} }
	pcall(function()
		local profile = DataStoreService:GetDataStore(Config.DataPrefix .. "Players"):GetAsync("p_" .. id)
		if profile and profile.crewId ~= "" then
			local crew = DataStoreService:GetDataStore(Config.DataPrefix .. "Crews"):GetAsync(profile.crewId)
			if crew then entry.crewName, entry.members = crew.name, crew.members end
		end
	end)
	return entry
end

local function finalize(year)
	local pirates = gather(year, "Pirate", Config.PirateCategories)
	local marines = gather(year, "Marine", Config.MarineCategories)
	local result = {
		pirateKing = winner(Titles.pirateKing(pirates, Config.PirateCategories, Config.PirateMinimums)),
		marineKing = winner(Titles.overall(marines, Config.MarineCategories, Config.MarineMinimums)),
		marineHero = winner(Titles.overall(marines, Config.HeroCategories, { captures = 10, combat = 50, recruits = 1 })),
	}
	store:UpdateAsync("history", function(old)
		old = old or {}
		if old[tostring(year)] then return nil end
		old[tostring(year)] = result
		return old
	end)
end

local labels = { pirateKing = "Pirate King", marineKing = "Marine King", marineHero = "Marine Hero" }
function C.recognise(player, data)
	local uid = tostring(player.UserId)
	for year, result in pairs(C.history) do
		for key, label in pairs(labels) do
			local w = result[key]
			if w then
				if w.id == uid then data.titles[label .. " " .. year] = data.titles[label .. " " .. year] or os.time()
				elseif w.members and w.members[uid] then data.titles["Legacy of the " .. label .. " " .. year] = data.titles["Legacy of the " .. label .. " " .. year] or os.time() end
			end
		end
	end
end

Core.snapshotHooks[#Core.snapshotHooks + 1] = function(_, data, snap)
	refresh(data)
	snap.season, snap.history, snap.leaders = data.season, C.history, C.leaders[data.faction]
	snap.categories = cats(data.faction)
	snap.minimums = data.faction == "Marine" and Config.MarineMinimums or Config.PirateMinimums
end

function C.start()
	Social.onDefect = C.remove
	Data.beforeSave[#Data.beforeSave + 1] = function(_, data) refresh(data) end
	Data.onLoaded[#Data.onLoaded + 1] = function(player, data) C.recognise(player, data); C.publish(player, data) end
	Players.PlayerRemoving:Connect(function(p)
		local d = Data.get(p)
		if d then C.publish(p, d) end
		written[p] = nil
	end)
	task.spawn(function()
		while true do
			local ok, err = pcall(function()
				C.history = store:GetAsync("history") or {}
				local now = os.time()
				for year = Config.FirstSeasonYear, Calendar.year(now) - 1 do
					if not C.history[tostring(year)] and now >= Calendar.yearEnd(year) + Config.FinalizeGraceSeconds then
						finalize(year)
						C.history = store:GetAsync("history") or {}
						Core.broadcast("The titles of " .. year .. " have been decided!")
					end
				end
				for _, faction in ipairs({ "Pirate", "Marine" }) do
					local out = {}
					for _, cat in ipairs(cats(faction)) do
						local top = board(Calendar.year(now), faction, cat):GetSortedAsync(false, 1):GetCurrentPage()[1]
						out[cat] = top and top.value or 0
					end
					C.leaders[faction] = out
				end
				for _, p in ipairs(Players:GetPlayers()) do
					local d = Data.get(p)
					if d then C.recognise(p, d); C.publish(p, d) end
				end
			end)
			if not ok then warn("[Competition] " .. tostring(err)) end
			task.wait(300)
		end
	end)
end
return C
