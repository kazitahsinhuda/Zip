local C = {}

-- REQUIRED BEFORE PUBLISHING: numeric Roblox UserIds of Otaku and KTHgamerz.
-- Empty means nobody is an admin (fails closed).
C.AdminUserIds = {}

C.DataVersion = 1
C.DataPrefix = "MrOtaku_v1_" -- change for a separate test database
C.FirstSeasonYear = 2027     -- no titles are crowned for earlier years
C.FinalPeriodDays = 21
C.FinalizeGraceSeconds = 3600
C.StartingBerries = 500
C.MaxBerries = 1e12

C.RecruitChance = 0.01
C.EventMinContribution = 50

-- Minimum values a candidate needs in EVERY category, besides the ranking rule.
C.PirateCategories = { "wealth", "fleet", "combat", "crew", "exploration", "legacy" }
C.PirateMinimums = { wealth = 100000, fleet = 500, combat = 100, crew = 200, exploration = 30, legacy = 500 }
C.MarineCategories = { "captures", "combat", "recruits", "fleet", "achievements", "operations" }
C.MarineMinimums = { captures = 25, combat = 100, recruits = 3, fleet = 500, achievements = 4, operations = 500 }
C.HeroCategories = { "captures", "combat", "recruits" }

C.Ships = {
	Dinghy     = { price = 0,       hull = 200,  speed = 40, cannon = 10, seats = 2,  size = 14, power = 50 },
	Sloop      = { price = 5000,    hull = 600,  speed = 55, cannon = 25, seats = 4,  size = 24, power = 150 },
	Brigantine = { price = 40000,   hull = 1500, speed = 60, cannon = 55, seats = 6,  size = 36, power = 400 },
	Galleon    = { price = 250000,  hull = 4000, speed = 50, cannon = 120, seats = 10, size = 52, power = 1000 },
	Leviathan  = { price = 1500000, hull = 9000, speed = 65, cannon = 260, seats = 14, size = 70, power = 2500 },
}
C.MaxFleet = 8
C.UpgradeCost = 2500
C.MaxUpgrade = 10

C.Swords = {
	Fists     = { price = 0,     damage = 8,  range = 7,  cooldown = 0.45 },
	Cutlass   = { price = 1500,  damage = 16, range = 9,  cooldown = 0.6 },
	Saber     = { price = 12000, damage = 24, range = 10, cooldown = 0.6 },
	Tidefang  = { price = 90000, damage = 40, range = 12, cooldown = 0.75 },
}

C.Powers = {
	Emberheart = { price = 25000, damage = 35, radius = 14, cooldown = 6, color = { 255, 110, 40 } },
	Tideweaver = { price = 25000, damage = 28, radius = 20, cooldown = 6, color = { 40, 170, 255 } },
	Stormcall  = { price = 40000, damage = 45, radius = 12, cooldown = 8, color = { 250, 230, 80 } },
	Stoneskin  = { price = 20000, damage = 20, radius = 10, cooldown = 10, shield = 6, color = { 140, 120, 100 } },
	Gloamstep  = { price = 30000, damage = 22, radius = 10, cooldown = 4, dash = 45, color = { 140, 70, 210 } },
}
C.ResolveCooldown = 30 -- "Resolve Ward" (damage reduction) and "Resolve Sense" (reveal)

C.Items = {
	SeaPearl    = { value = 800 },
	RoyalIdol   = { value = 6000 },
	AncientCoin = { value = 250 },
	VoidCompass = { value = 25000 },
	Tonic       = { price = 200, heal = 50 },
}
C.BlackMarket = { "VoidCompass", "RoyalIdol" } -- rotating daily offer

C.PirateRanks = { { 0, "Deckhand" }, { 200, "Raider" }, { 1500, "Captain" }, { 6000, "Warlord" }, { 20000, "Sea Tyrant" } }
C.MarineRanks = { { 0, "Recruit" }, { 200, "Ensign" }, { 1500, "Lieutenant" }, { 6000, "Commodore" }, { 20000, "Admiral" } }

C.Seas = { "Dawnwater", "Coral Reach", "Iron Current", "Veiled Expanse", "Worldsend Deep" }
C.SeaWidth = 3000
C.SeaDepth = 3000
C.FillTerrainWater = true

C.MajorIslands = {
	{ "Port Sunrise", "Lantern Cay", "Mangrove Market", "Gullhaven", "Orchard Isle" },
	{ "Coralspire", "Shellcrown", "Drumfire Atoll", "Pearl Terraces", "Kitewind" },
	{ "Ironmaw Citadel", "Cogwork Harbor", "Ashen Forge", "Redsail Bluffs", "Frostanchor" },
	{ "Mistveil Shogunate", "Glasswood", "Howling Steppe", "Sable Court", "Starfall Lab" },
	{ "Titan's Cradle", "Sunken Crown", "Tempest Throne", "Last Lighthouse", "Horizon's End" },
}
return C
