local S = dofile("tests/sim.lua")
local root = S.env(S.server)
local function mod(n) return root.require(S.services[n]) end
local Config = root.require(S.shared.Config)
Config.AdminUserIds = { 1 }
Config.FillTerrainWater = true
local passed = 0
local function check(cond, what) if cond then passed = passed + 1 else S.errors[#S.errors+1] = "CHECK FAILED: " .. what end end

local main = S.new("Script", S.server)
S.exec("src/server/Main.server.lua", main)
S.run(5)
local a = S.addPlayer(1, "Otaku"); local b = S.addPlayer(2, "Bea"); S.run(10)
local Data, World, Ships, Events, Combat, Guard, NPCs = mod"Data", mod"World", mod"Ships", mod"Events", mod"Combat", mod"Guard", mod"NPCs"
local da, db = Data.get(a), Data.get(b)
check(da and db, "profiles load")
local remote = S.svc("ReplicatedStorage").Remotes.Action
local function act(p, ...) S.run(12); remote.OnServerEvent:Fire(p, ...) end
local function hrp(p) return p.Character.HumanoidRootPart end

check(next(Events.active) ~= nil, "23 Dec grand week is live")
da.berries = 5e6
act(a, "buyShip", "Sloop"); check(#da.ships == 2, "buy ship")
act(a, "upgradeShip", 2); check(da.ships[2].upgrade == 1, "upgrade ship")
act(a, "buySword", "Cutlass"); act(a, "buyPower", "Gloamstep"); act(a, "buyTonic"); act(a, "useTonic")
for _, n in ipairs({ "attack", "power", "ward", "sense", "rebirth", "boardShip", "refresh", "blackMarket", "leaveCrew", "defect", "useContract" }) do act(a, n) end
act(a, "quest", "hunt"); act(a, "allocate", "strength"); act(a, "setting", true); act(a, "sell", "AncientCoin")
act(a, "createCrew", "Night Tide"); check(da.crewId ~= "", "create crew")
act(a, "inviteCrew", 2); act(b, "respond", true); check(db.crewId == da.crewId, "join crew")
act(a, "leaveCrew"); act(a, "duel", 2); act(b, "respond", true); act(a, "ally", 2); act(b, "respond", true); act(a, "breakAlly", 2)
da.inventory.SeaPearl = 1; db.berries = 5000
act(a, "trade", 2, "SeaPearl", 1, 100); act(b, "respond", true); check(db.inventory.SeaPearl == 1 and db.berries >= 4900, "trade")
act(a, "spawnShip", 0.5); act(a, "cannon", S.vec(0, 0, 0))

act(a, "adminStop", "WrathOfTheOcean"); S.run(10)
-- ships: launch towards open water, stranger ejection, damage survives docking
local function shore(p) Guard.allow(p, 3); hrp(p).CFrame = S.cf(S.vec(350, 9, -200), 0) end
shore(a); act(a, "spawnShip", 2)
local ship; for _, s in pairs(Ships.active) do if s.owner == a then ship = s end end
check(ship ~= nil, "ship launches")
if ship then
  S.run(2)
  local seat; for _, c in ipairs(ship.model:GetChildren()) do if c.ClassName == "Seat" then seat = c break end end
  local hum = b.Character:FindFirstChildOfClass("Humanoid")
  Guard.allow(b, 3); seat:Sit(hum); S.run(1); check(rawget(hum, "__p").Sit == false, "stranger is ejected")
  seat.Occupant, hum.SeatPart = nil, nil
  local z = ship.model:GetPivot().Position.Z
  ship.helm.ThrottleFloat = 1; S.run(3, 0.1); ship.helm.ThrottleFloat = 0
  check(ship.model:GetPivot().Position.Z < z - 20, "ship moves")
  ship.hull = ship.maxHull / 2; S.run(20)
  act(a, "dock"); check(da.ships[2].damage and da.ships[2].damage > 0.4, "damage stored on dock")
end

-- movement guard
S.run(20); shore(a); S.run(5)
local before = hrp(a).Position
hrp(a).CFrame = S.cf(S.vec(9000, 9, 0)); S.run(1.5)
check((hrp(a).Position - before).Magnitude < 5, "teleport is reverted")

-- NPC combat
local npc = NPCs.spawn({ name = "Dummy", faction = "Marine", hp = 10, damage = 1, pos = hrp(a).Position, static = true, reward = { berries = 5, xp = 1, rep = 1 } })
npc.root.CFrame = S.cf(hrp(a).Position + hrp(a).CFrame.LookVector * 3)
act(a, "equipSword", "Fists"); da.sword = "Fists"; shore(a); npc.root.CFrame = S.cf(S.vec(350, 9, -204))
remote.OnServerEvent:Fire(a, "attack"); check(npc.hum.Health < 10, "melee damages NPC")

-- every event: start, contribute, stop, rewarded exactly once
for _, kind in ipairs({ "MarineInvasion", "PirateWars", "GrandBountyHunt", "LostCivilization", "WrathOfTheOcean" }) do
  shore(a); act(a, "spawnShip", 1)
  act(a, "adminStart", kind, 30); S.run(20)
  local ev; for _, e in pairs(Events.active) do if e.kind == kind then ev = e end end
  check(ev ~= nil, "start " .. kind)
  if ev then
    local n = 0; for _, e in pairs(Events.active) do if e.kind == kind then n = n + 1 end end
    check(n == 1, "no duplicate " .. kind)
    if kind == "MarineInvasion" then act(a, "joinInvasion", "Pirate") end
    Events.contribute(a, ev, 100)
    act(a, "adminStop", kind); S.run(45)
    check(da.claimed[ev.id] and not da.contrib[ev.id], "reward claimed for " .. kind)
    local money = da.berries; Events.settle(a, da); check(da.berries == money, "no double reward " .. kind)
  end
end
act(b, "adminStart", "PirateWars", 30); S.run(10)
for _, e in pairs(Events.active) do check(e.id:sub(1, 6) ~= "admin:", "non-admin cannot start events") end

-- weekend schedule, then restart recovery through a rejoin
S.setNow(os.time{year=2027,month=1,day=2,hour=10}); S.run(30)
local inv; for _, e in pairs(Events.active) do if e.kind == "MarineInvasion" then inv = e end end
check(inv ~= nil, "weekend invasion starts")
if inv then
  Events.contribute(a, inv, 80); S.removePlayer(a); S.run(5)
  S.setNow(os.time{year=2027,month=1,day=4,hour=10}); S.run(20)
  a = S.addPlayer(1, "Otaku"); S.run(30); da = Data.get(a)
  check(da and da.claimed[inv.id], "offline participant rewarded on return")
  check(da and #da.ships == 2, "progress preserved across rejoin")
end

-- annual titles from seeded 2027 rankings
for _, c in ipairs(Config.PirateCategories) do S.DB[Config.DataPrefix .. "R2027_Pirate_" .. c] = { ["2"] = Config.PirateMinimums[c] + 1 } end
S.setNow(os.time{year=2028,month=1,day=1,hour=3}); S.run(700)
local hist = S.DB[Config.DataPrefix .. "Global"].history
check(hist and hist["2027"] and hist["2027"].pirateKing and hist["2027"].pirateKing.id == "2", "Pirate King crowned")
check(Data.get(b).titles["Pirate King 2027"] ~= nil, "winner receives title")

-- client: run it and render every tab
local state; for _, m in ipairs(S.inbox) do if m.remote == "State" and m.p == a then state = m.args[1] end end
local players = S.svc("Players")
players.LocalPlayer = a
S.new("PlayerGui", a).Name = "PlayerGui"
local client = S.new("LocalScript"); S.exec("src/client/Main.client.lua", client); S.run(3)
local remotes = S.svc("ReplicatedStorage").Remotes
state.isAdmin = true
state.offer = { kind = "duel", from = "Bea", detail = "" }
remotes.State.OnClientEvent:Fire(state)
local gui = a.PlayerGui.MrOtakuUI
local menu, tabs, window
for _, c in ipairs(gui:GetChildren()) do
  if c.ClassName == "TextButton" then menu = c end
  if c.ClassName == "Frame" and c.Visible == false then window = c end
end
if not (menu and window) then for _, e in ipairs(S.errors) do io.write(e:sub(1,600), "\n") end io.flush() end
menu.Activated:Fire()
for _, c in ipairs(window:GetChildren()) do
  if c.ClassName == "ScrollingFrame" then for _, t in ipairs(c:GetChildren()) do if t.ClassName == "TextButton" then t.Activated:Fire(); tabs = (tabs or 0) + 1 end end end
end
check(tabs == 13, "all tabs render")
remotes.Notify.OnClientEvent:Fire("hello"); S.run(10)

local seen = {}
for _, e in ipairs(S.errors) do
  -- Guard's own log lines are expected
  if not e:find("[Guard]", 1, true) and not e:find("rejected", 1, true) and not seen[e:sub(1, 300)] then
    seen[e:sub(1, 300)] = true; io.write(e:sub(1, 700), "\n\n")
  end
end
local n = 0; for _ in pairs(seen) do n = n + 1 end
io.write(string.format("simulation: %d checks passed, %d problems\n", passed, n))
return n
