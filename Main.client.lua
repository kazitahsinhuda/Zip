local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")
local CAS = game:GetService("ContextActionService")
local Lighting = game:GetService("Lighting")
local Config = require(RS:WaitForChild("Shared"):WaitForChild("Config"))
local Calendar = require(RS.Shared:WaitForChild("Calendar"))
local remotes = RS:WaitForChild("Remotes")
local Action, State, Notify = remotes:WaitForChild("Action"), remotes:WaitForChild("State"), remotes:WaitForChild("Notify")
local player = Players.LocalPlayer

local INK, PANEL, GOLD, TEXT = Color3.fromRGB(14, 22, 36), Color3.fromRGB(27, 42, 64), Color3.fromRGB(232, 184, 80), Color3.fromRGB(240, 236, 224)
local state, tab, inputs, clockOffset = nil, "Stats", {}, 0

local function make(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do o[k] = v end
	o.Parent = parent
	return o
end
local function round(o) make("UICorner", { CornerRadius = UDim.new(0, 10) }, o) end
local function frame(props, parent)
	local f = make("Frame", { BackgroundColor3 = INK, BorderSizePixel = 0 }, parent)
	for k, v in pairs(props) do f[k] = v end
	round(f)
	make("UIStroke", { Color = GOLD, Transparency = 0.6 }, f)
	return f
end
local function label(text, props, parent)
	local l = make("TextLabel", { BackgroundTransparency = 1, Text = text, TextColor3 = TEXT, Font = Enum.Font.GothamMedium,
		TextSize = 15, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left }, parent)
	for k, v in pairs(props or {}) do l[k] = v end
	return l
end
local function button(text, props, parent, fn)
	local b = make("TextButton", { BackgroundColor3 = GOLD, Text = text, TextColor3 = INK, Font = Enum.Font.GothamBold, TextSize = 14 }, parent)
	for k, v in pairs(props) do b[k] = v end
	round(b)
	b.Activated:Connect(fn)
	return b
end
local function send(...) Action:FireServer(...) end

local gui = make("ScreenGui", { Name = "MrOtakuUI", ResetOnSpawn = false }, player:WaitForChild("PlayerGui"))
local scale = make("UIScale", {}, gui)
local camera = workspace.CurrentCamera
local function rescale() scale.Scale = math.clamp(camera.ViewportSize.Y / 600, 0.7, 1.2) end
camera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
rescale()

local hud = frame({ Position = UDim2.fromOffset(12, 12), Size = UDim2.fromOffset(250, 108) }, gui)
local hudText = label("Loading...", { Position = UDim2.fromOffset(10, 6), Size = UDim2.new(1, -20, 0, 74), TextYAlignment = Enum.TextYAlignment.Top }, hud)
local barBack = frame({ Position = UDim2.fromOffset(10, 86), Size = UDim2.new(1, -20, 0, 12) }, hud)
local bar = frame({ BackgroundColor3 = Color3.fromRGB(200, 60, 60), Size = UDim2.fromScale(1, 1) }, barBack)
local banner = label("", { Position = UDim2.new(0.5, -170, 0, 8), Size = UDim2.fromOffset(340, 40), TextXAlignment = Enum.TextXAlignment.Center,
	TextColor3 = GOLD, TextStrokeTransparency = 0.3 }, gui)
local toasts = make("Frame", { BackgroundTransparency = 1, Position = UDim2.new(1, -310, 0, 60), Size = UDim2.fromOffset(300, 220) }, gui)
make("UIListLayout", { Padding = UDim.new(0, 6) }, toasts)

local window = frame({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0.82, 0, 0.78, 0), Visible = false, ZIndex = 5 }, gui)
local tabs = make("ScrollingFrame", { Position = UDim2.fromOffset(8, 8), Size = UDim2.new(0, 108, 1, -16), BackgroundTransparency = 1,
	AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), ScrollBarThickness = 3 }, window)
make("UIListLayout", { Padding = UDim.new(0, 4) }, tabs)
local body = make("ScrollingFrame", { Position = UDim2.fromOffset(124, 8), Size = UDim2.new(1, -132, 1, -16), BackgroundColor3 = PANEL,
	AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), ScrollBarThickness = 5 }, window)
round(body)

local order = 0
local function row(text, buttons, height)
	order = order + 1
	local r = make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -12, 0, height or 36), LayoutOrder = order }, body)
	local n = buttons and #buttons or 0
	label(text, { Size = UDim2.new(1, -n * 92 - 6, 1, 0), Position = UDim2.fromOffset(6, 0) }, r)
	for i, b in ipairs(buttons or {}) do
		button(b[1], { Position = UDim2.new(1, -(n - i + 1) * 92, 0.5, -15), Size = UDim2.fromOffset(86, 30) }, r, b[2])
	end
end
local function input(key, hint)
	order = order + 1
	local box = make("TextBox", { Size = UDim2.new(1, -12, 0, 34), LayoutOrder = order, PlaceholderText = hint, Text = inputs[key] or "",
		BackgroundColor3 = INK, TextColor3 = TEXT, ClearTextOnFocus = false, TextSize = 14, Font = Enum.Font.Gotham }, body)
	round(box)
	box:GetPropertyChangedSignal("Text"):Connect(function() inputs[key] = box.Text end)
end
local function keys(t)
	local out = {}
	for k in pairs(t) do table.insert(out, k) end
	table.sort(out)
	return out
end

local pages = {}
function pages.Stats(s)
	row(s.faction .. " " .. s.rank .. " | Level " .. s.level .. " | Rebirths " .. s.rebirths)
	row("XP " .. s.xp .. "/" .. s.level * 100 .. " | Reputation " .. math.floor(s.reputation) .. " | Bounty " .. s.bounty)
	row("Unspent points: " .. s.points)
	for _, k in ipairs({ "strength", "defense", "vitality" }) do row(k .. ": " .. s.stats[k], { { "+1", function() send("allocate", k) end } }) end
	for _, k in ipairs(keys(s.mastery)) do row(k .. " mastery: " .. s.mastery[k]) end
	row("Rebirth at level 100", { { "Rebirth", function() send("rebirth") end } })
end
function pages.Gear(s)
	for name, w in pairs(Config.Swords) do
		local owned = s.swords[name]
		row(name .. " (" .. w.damage .. " dmg)" .. (s.sword == name and " [equipped]" or owned and "" or " " .. w.price),
			{ { owned and "Equip" or "Buy", function() send(owned and "equipSword" or "buySword", name) end } })
	end
	for name, p in pairs(Config.Powers) do
		local owned = s.powers[name]
		row(name .. " power" .. (s.power == name and " [equipped]" or owned and "" or " " .. p.price),
			{ { owned and "Equip" or "Buy", function() send(owned and "equipPower" or "buyPower", name) end } })
	end
end
function pages.Inventory(s)
	row("Tonics " .. (s.inventory.Tonic or 0), { { "Use", function() send("useTonic") end }, { "Buy 200", function() send("buyTonic") end } })
	for _, k in ipairs(keys(s.inventory)) do
		if k ~= "Tonic" then row(k .. " x" .. s.inventory[k], { { "Sell 1", function() send("sell", k) end } }) end
	end
	if s.faction == "Pirate" then row("Black market: " .. s.market.name .. " for " .. s.market.price, { { "Buy", function() send("blackMarket") end } }) end
end
function pages.Ships(s)
	row("Your ship and crew ships", { { "Board", function() send("boardShip") end }, { "Dock", function() send("dock") end } })
	for i, ship in ipairs(s.ships) do
		row(ship.class .. " +" .. ship.upgrade .. ((ship.damage or 0) > 0 and " (damaged)" or "") .. (i == s.activeShip and " [last used]" or ""),
			{ { "Launch", function() send("spawnShip", i); window.Visible = false end }, { "Upgrade", function() send("upgradeShip", i) end } })
	end
	for _, name in ipairs({ "Sloop", "Brigantine", "Galleon", "Leviathan" }) do
		row(name .. " - " .. Config.Ships[name].price .. " berries", { { "Buy", function() send("buyShip", name) end } })
	end
end
function pages.Quests(s)
	for _, id in ipairs(keys(s.questDefs)) do
		local q, live = s.questDefs[id], s.quests[id]
		if not q.final or s.finalPeriod then
			row(q.name .. " - " .. q.berries .. " berries" .. (live and (" (" .. live.n .. "/" .. q.need .. ")") or ""),
				not live and { { "Accept", function() send("quest", id) end } } or nil)
		end
	end
end
function pages.Map(s)
	order = order + 1
	local chart = frame({ Size = UDim2.new(1, -12, 0, 220), LayoutOrder = order, BackgroundColor3 = Color3.fromRGB(20, 70, 110), ClipsDescendants = true }, body)
	local total = Config.SeaWidth * #Config.Seas
	local function dot(x, z, color, size)
		make("Frame", { Position = UDim2.new(x / total, -size / 2, (z + Config.SeaDepth / 2) / Config.SeaDepth, -size / 2),
			Size = UDim2.fromOffset(size, size), BackgroundColor3 = color, BorderSizePixel = 0 }, chart)
	end
	for _, p in ipairs(s.map) do dot(p.x, p.z, p.seen and GOLD or TEXT, p.kind == "major" and 8 or 4) end
	local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if hrp then dot(hrp.Position.X, hrp.Position.Z, Color3.new(1, 0, 0), 9) end
	row("Seas, west to east: " .. table.concat(Config.Seas, ", "), nil, 44)
	for _, line in ipairs(s.intel) do row(line, nil, 44) end
	row("Exploration journal")
	for i = #s.journal, 1, -1 do row(s.journal[i], nil, 44) end
end
function pages.Social(s)
	if s.offer then
		row(s.offer.from .. ": " .. s.offer.kind .. " " .. s.offer.detail, { { "Accept", function() send("respond", true) end }, { "Decline", function() send("respond", false) end } }, 48)
	end
	input("price", "Trade asking price in berries")
	for _, p in ipairs(s.players) do
		row(p.name .. " (" .. p.faction .. ")", { { "Duel", function() send("duel", p.id) end },
			s.allies[tostring(p.id)] and { "Betray", function() send("breakAlly", p.id) end } or { "Ally", function() send("ally", p.id) end } })
		row("  Offer 1 SeaPearl / recruit", { { "Trade", function() send("trade", p.id, "SeaPearl", 1, tonumber(inputs.price) or 0) end },
			{ "Recruit", function() send("recruit", p.id) end } })
	end
end
function pages.Crew(s)
	if s.crew then
		row(s.crew.name .. " | strength " .. s.crewPower, { { "Leave", function() send("leaveCrew") end } })
		for _, p in ipairs(s.players) do
			if p.faction == s.faction then row(p.name, { { "Invite", function() send("inviteCrew", p.id) end } }) end
		end
	else
		input("crew", "Crew or Marine unit name")
		row("Costs 1,000 berries", { { "Create", function() send("createCrew", inputs.crew or "") end } })
	end
	for id, t in pairs(s.territory) do row("Territory " .. id .. ": " .. t.name) end
end
function pages.Faction(s)
	row("You are a " .. s.faction .. " (" .. s.rank .. ")")
	if s.faction == "Marine" then
		row("Return to piracy (lose rank)", { { "Defect", function() send("defect") end } })
	elseif s.contract then
		row("Marine Recruitment Contract", { { "Join", function() send("useContract") end } })
	else
		row("Join via a rare Invasion contract or an officer's offer.", nil, 48)
	end
end
function pages.Events(s)
	for _, e in ipairs(s.events) do row("LIVE " .. e.kind .. " | your points " .. e.points, nil, 44) end
	if s.events[1] then
		row("Invasion battlefield", { { "As Marine", function() send("joinInvasion", "Marine") end }, { "As Pirate", function() send("joinInvasion", "Pirate") end } })
		row("Shared score: Marines " .. (s.scores.Marine or 0) .. " | Pirates " .. (s.scores.Pirate or 0))
	end
	for _, e in ipairs(s.upcoming) do row(e.kind .. ": " .. os.date("!%d %b %H:%M UTC", e.start)) end
end
function pages.Titles(s)
	row("Your titles")
	for _, t in ipairs(keys(s.titles)) do row("  " .. t) end
	row("Season " .. tostring(s.season.year) .. " (you / leader / minimum)")
	local mine = s.season[s.faction] or {}
	for _, c in ipairs(s.categories) do
		row("  " .. c .. ": " .. math.floor(mine[c] or 0) .. " / " .. (s.leaders and s.leaders[c] or 0) .. " / " .. s.minimums[c])
	end
	for _, year in ipairs(keys(s.history)) do
		for title, w in pairs(s.history[year]) do
			row(year .. " " .. title .. ": " .. (w and w.name or "vacant"), nil, 44)
		end
	end
end
function pages.Settings(s)
	row("Low graphics mode", { { s.settings.lowGraphics and "Turn off" or "Turn on", function() send("setting", not s.settings.lowGraphics) end } })
	row("PC: click/F attack, Q power, R ward, T sense, C cannon, M menu", nil, 48)
end
function pages.Admin()
	input("amount", "Berries, or event length in minutes")
	input("userid", "Target UserId (same server)")
	input("text", "Announcement or streamer name")
	row("Rewards", { { "Give one", function() send("adminGive", tonumber(inputs.userid) or 0, tonumber(inputs.amount) or 0) end },
		{ "Gift all", function() send("adminGiftAll", tonumber(inputs.amount) or 0) end } })
	row("Broadcast", { { "Announce", function() send("adminAnnounce", inputs.text or "") end },
		{ "Streamer", function() send("adminStreamer", inputs.text or "") end } })
	for _, kind in ipairs({ "MarineInvasion", "PirateWars", "GrandBountyHunt", "LostCivilization", "WrathOfTheOcean" }) do
		row(kind, { { "Start", function() send("adminStart", kind, tonumber(inputs.amount) or 60) end }, { "Stop", function() send("adminStop", kind) end } })
	end
end

local names = { "Stats", "Gear", "Inventory", "Ships", "Quests", "Map", "Social", "Crew", "Faction", "Events", "Titles", "Settings", "Admin" }
local tabButtons = {}
local function render()
	if not state or not window.Visible or UIS:GetFocusedTextBox() then return end
	local scroll = body.CanvasPosition
	body:ClearAllChildren()
	round(body)
	make("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, body)
	order = 0
	pages[tab](state)
	body.CanvasPosition = scroll
end
for _, name in ipairs(names) do
	tabButtons[name] = button(name, { Size = UDim2.new(1, -6, 0, 32) }, tabs, function() tab = name; body.CanvasPosition = Vector2.zero; render() end)
end

local function toggle() window.Visible = not window.Visible; send("refresh"); render() end
button("MENU", { Position = UDim2.fromOffset(12, 128), Size = UDim2.fromOffset(90, 36) }, gui, toggle)

local function bind(name, title, key, x, y, fn)
	CAS:BindAction(name, function(_, inputState)
		if inputState == Enum.UserInputState.Begin then fn() end
		return Enum.ContextActionResult.Pass
	end, true, key)
	CAS:SetTitle(name, title)
	CAS:SetPosition(name, UDim2.new(x, 0, y, 0))
end
bind("attack", "Hit", Enum.KeyCode.F, 0.6, 0.45, function() send("attack") end)
bind("power", "Power", Enum.KeyCode.Q, 0.35, 0.45, function() send("power") end)
bind("ward", "Ward", Enum.KeyCode.R, 0.1, 0.45, function() send("ward") end)
bind("sense", "Sense", Enum.KeyCode.T, 0.1, 0.1, function() send("sense") end)
bind("cannon", "Fire", Enum.KeyCode.C, 0.35, 0.1, function() send("cannon", camera.CFrame.LookVector) end)
bind("menu", "Menu", Enum.KeyCode.M, 0.6, 0.1, toggle)
UIS.InputBegan:Connect(function(i, processed)
	if not processed and i.UserInputType == Enum.UserInputType.MouseButton1 then send("attack") end
end)

Notify.OnClientEvent:Connect(function(text)
	local t = frame({ Size = UDim2.new(1, 0, 0, 48) }, toasts)
	label(text, { Position = UDim2.fromOffset(8, 0), Size = UDim2.new(1, -16, 1, 0) }, t)
	task.delay(6, function() t:Destroy() end)
	local all = {}
	for _, c in ipairs(toasts:GetChildren()) do if c:IsA("Frame") then table.insert(all, c) end end
	if #all > 4 then all[1]:Destroy() end
end)

State.OnClientEvent:Connect(function(s)
	state, clockOffset = s, s.now - os.time()
	tabButtons.Admin.Visible = s.isAdmin == true
	Lighting.GlobalShadows = not s.settings.lowGraphics
	workspace.Terrain.WaterReflectance = s.settings.lowGraphics and 0 or 0.6
	workspace.Terrain.WaterWaveSize = s.settings.lowGraphics and 0 or 0.3
	render()
end)

local function duration(sec)
	sec = math.max(0, math.floor(sec))
	return string.format("%dd %02d:%02d:%02d", sec // 86400, sec % 86400 // 3600, sec % 3600 // 60, sec % 60)
end

task.spawn(function()
	local n = 0
	while true do
		if n % 10 == 0 then send("refresh") end
		n = n + 1
		local now = os.time() + clockOffset
		local weather = Calendar.weather(now)
		Lighting.FogEnd = weather == "Fog" and 500 or weather == "Storm" and 700 or weather == "Rain" and 1200 or 5000
		Lighting.Brightness = weather == "Storm" and 0.8 or 2
		if state then
			local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			hudText.Text = string.format("%s %s  Lv %d\nBerries %d\nHP %d  |  %s\n%s / %s", state.faction, state.rank, state.level, state.berries,
				hum and math.ceil(hum.Health) or 0, weather, state.sword, state.power == "" and "no power" or state.power)
			bar.Size = UDim2.fromScale(hum and math.clamp(hum.Health / hum.MaxHealth, 0, 1) or 0, 1)
			local e, nextUp
			for _, v in ipairs(state.events) do if v.finish > now and (not e or v.finish < e.finish) then e = v end end
			for _, v in ipairs(state.upcoming) do if v.start > now and (not nextUp or v.start < nextUp.start) then nextUp = v end end
			if e then banner.Text = e.kind .. " ends in " .. duration(e.finish - now)
			elseif nextUp then banner.Text = nextUp.kind .. " in " .. duration(nextUp.start - now) end
		end
		task.wait(1)
	end
end)
