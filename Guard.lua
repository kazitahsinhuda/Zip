-- Server-side movement checks. Corrects and logs; kicks only on repeated abuse, never bans.
local Players = game:GetService("Players")
local Guard = {}
local track = {}

local FOOT_SPEED, SEAT_SPEED, SLACK = 30, 110, 14 -- studs/s (walk speed is 16), studs
local KICK_STRIKES, WINDOW = 12, 300

local function state(player)
	track[player] = track[player] or { strikes = {}, bad = 0, air = 0, grace = 0, flagged = false }
	return track[player]
end

-- Call before any server-caused teleport.
function Guard.allow(player, seconds)
	local s = state(player)
	s.grace, s.good, s.bad, s.flagged = os.clock() + seconds, nil, 0, false
end

function Guard.flagged(player) return track[player] ~= nil and track[player].flagged end

local function correct(player, s, reason)
	local now = os.clock()
	table.insert(s.strikes, now)
	while s.strikes[1] and now - s.strikes[1] > WINDOW do table.remove(s.strikes, 1) end
	warn(string.format("[Guard] %s (%d): %s, strike %d", player.Name, player.UserId, reason, #s.strikes))
	if s.good then player.Character:PivotTo(s.good) end
	s.bad, s.air, s.flagged = 0, 0, false
	if #s.strikes >= KICK_STRIKES then player:Kick("Disconnected: repeated abnormal movement. Please rejoin.") end
end

function Guard.check(player, dt)
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hrp or not hum or hum.Health <= 0 then return end
	local s, now = state(player), os.clock()
	if not s.good or now < s.grace then s.good, s.at, s.flagged, s.bad, s.air = hrp.CFrame, now, false, 0, 0; return end
	local move = hrp.Position - s.good.Position
	local flat = Vector3.new(move.X, 0, move.Z).Magnitude
	local limit = (hum.SeatPart and SEAT_SPEED or FOOT_SPEED) * math.min(now - s.at, 2) + SLACK
	if flat > limit then
		s.flagged, s.bad = true, s.bad + 1
		if s.bad >= 2 then correct(player, s, "moved " .. math.floor(flat) .. " studs") end
		return
	end
	-- hovering: high above anything solid and not falling
	if not hum.SeatPart and hrp.Position.Y > 10 then
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { char }
		if not workspace:Raycast(hrp.Position, Vector3.new(0, -30, 0), params) and move.Y > -1 then
			s.air = s.air + dt
			s.flagged = true
			if s.air > 4 then correct(player, s, "hovering") end
			return
		end
	end
	s.good, s.at, s.flagged, s.bad, s.air = hrp.CFrame, now, false, 0, 0
end

function Guard.start()
	Players.PlayerAdded:Connect(function(p) p.CharacterAdded:Connect(function() Guard.allow(p, 5) end) end)
	for _, p in ipairs(Players:GetPlayers()) do p.CharacterAdded:Connect(function() Guard.allow(p, 5) end) end
	Players.PlayerRemoving:Connect(function(p) track[p] = nil end)
	task.spawn(function()
		while true do
			local dt = task.wait(0.5)
			for _, p in ipairs(Players:GetPlayers()) do Guard.check(p, dt) end
		end
	end)
end
return Guard
