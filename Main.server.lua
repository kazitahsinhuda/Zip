local Players = game:GetService("Players")
local S = script.Parent.Services
Players.CharacterAutoLoads = false

local Data = require(S.Data)
require(S.Core)
local World = require(S.World)
local NPCs = require(S.NPCs)
local Combat = require(S.Combat)
local Ships = require(S.Ships)
local Social = require(S.Social)
local Activities = require(S.Activities)
local Events = require(S.Events)
local Competition = require(S.Competition)
local Admin = require(S.Admin)

World.build()
Players.CharacterAutoLoads = true
Social.start()
Activities.start()
Events.start() -- after Activities: wraps its prompt handler
Competition.start()
Admin.start()
NPCs.start(World)
Ships.start()
Combat.start()
require(S.Guard).start()
Data.start() -- last, so every load hook is registered
print("[MrOtaku] server ready")
