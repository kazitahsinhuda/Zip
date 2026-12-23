-- Pure title rules. `entries` = { [userId] = { category = value } }
local Titles = {}

local function maxima(entries, cats)
	local best = {}
	for _, c in ipairs(cats) do
		best[c] = 0
		for _, s in pairs(entries) do best[c] = math.max(best[c], s[c] or 0) end
	end
	return best
end

local function meets(s, cats, mins)
	for _, c in ipairs(cats) do
		if (s[c] or 0) < math.max(mins[c] or 0, 1) then return false end
	end
	return true
end

local function score(s, cats, best)
	local total = 0
	for _, c in ipairs(cats) do
		if best[c] > 0 then total = total + (s[c] or 0) / best[c] end
	end
	return total / #cats
end

-- Strict: must be first (or tied first) in EVERY category. A full tie leaves it vacant.
function Titles.pirateKing(entries, cats, mins)
	local best, winners = maxima(entries, cats), {}
	for id, s in pairs(entries) do
		local ok = meets(s, cats, mins)
		for _, c in ipairs(cats) do
			if (s[c] or 0) < best[c] then ok = false end
		end
		if ok then table.insert(winners, id) end
	end
	if #winners == 1 then return winners[1] end
	return nil
end

-- Overall performance: floor in every category, highest average share of the leader.
function Titles.overall(entries, cats, mins)
	local best = maxima(entries, cats)
	local winner, top, tied = nil, 0, false
	for id, s in pairs(entries) do
		if meets(s, cats, mins) then
			local v = score(s, cats, best)
			if v > top + 1e-9 then winner, top, tied = id, v, false
			elseif math.abs(v - top) <= 1e-9 then tied = true end
		end
	end
	if tied then return nil end
	return winner
end
return Titles
