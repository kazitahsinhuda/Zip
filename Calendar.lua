-- Pure UTC calendar rules. Every server computes the same answer from the clock.
local Calendar = {}
local DAY = 86400

local function days(y, m, d) -- days since 1970-01-01
	if m <= 2 then y = y - 1 end
	local era = math.floor(y / 400)
	local yoe = y - era * 400
	local mp = (m + 9) % 12
	local doy = math.floor((153 * mp + 2) / 5) + d - 1
	local doe = yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy
	return era * 146097 + doe - 719468
end

local function civil(z)
	z = z + 719468
	local era = math.floor(z / 146097)
	local doe = z - era * 146097
	local yoe = math.floor((doe - math.floor(doe / 1460) + math.floor(doe / 36524) - math.floor(doe / 146096)) / 365)
	local doy = doe - (365 * yoe + math.floor(yoe / 4) - math.floor(yoe / 100))
	local mp = math.floor((5 * doy + 2) / 153)
	local d = doy - math.floor((153 * mp + 2) / 5) + 1
	local m = mp < 10 and mp + 3 or mp - 9
	local y = yoe + era * 400 + (m <= 2 and 1 or 0)
	return y, m, d
end

local function weekday(z) return (z + 3) % 7 end -- 0 = Monday

function Calendar.year(now) local y = civil(math.floor(now / DAY)); return y end
function Calendar.dayNumber(now) return math.floor(now / DAY) end

Calendar.Rotation = { "PirateWars", "GrandBountyHunt", "LostCivilization", "WrathOfTheOcean" }

function Calendar.invasion(now)
	local z = math.floor(now / DAY)
	local w = weekday(z)
	local saturday = z + (5 - w)
	if w == 6 then saturday = z - 1 end
	local y, m, d = civil(saturday)
	return { kind = "MarineInvasion", id = string.format("invasion:%04d-%02d-%02d", y, m, d),
		start = saturday * DAY, finish = (saturday + 2) * DAY }
end

local function grandFor(y, m)
	local ny, nm = y, m + 1
	if nm == 13 then ny, nm = y + 1, 1 end
	local last = days(ny, nm, 1) - 1
	local sunday = last - ((weekday(last) - 6) % 7)
	local start = (sunday - 6) * DAY
	return { kind = Calendar.Rotation[(y * 12 + m - 1) % 4 + 1], id = string.format("grand:%04d-%02d", y, m),
		start = start, finish = (sunday + 1) * DAY }
end

-- Current month's grand event, or next month's once this one is over.
function Calendar.grand(now)
	local y, m = civil(math.floor(now / DAY))
	local e = grandFor(y, m)
	if now >= e.finish then
		m = m + 1
		if m == 13 then y, m = y + 1, 1 end
		e = grandFor(y, m)
	end
	return e
end

-- Same weather on every server: changes every 10 minutes.
function Calendar.weather(now)
	local kinds = { "Clear", "Clear", "Clear", "Fog", "Rain", "Storm" }
	local speed = { Clear = 1, Fog = 0.9, Rain = 0.85, Storm = 0.65 }
	local kind = kinds[(math.floor(now / 600) * 7919) % 10007 % #kinds + 1]
	return kind, speed[kind]
end

function Calendar.isActive(e, now) return now >= e.start and now < e.finish end

function Calendar.finalPeriod(now, lengthDays)
	local y = Calendar.year(now)
	local finish = days(y + 1, 1, 1) * DAY
	return now >= finish - lengthDays * DAY, finish
end

function Calendar.yearEnd(y) return days(y + 1, 1, 1) * DAY end
return Calendar
