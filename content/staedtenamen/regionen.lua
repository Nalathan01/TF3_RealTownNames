local M = {}

local KM_PER_LAT = 110.57
local SPAN_KM = 120
local MIN_SPAN_KM = 40
local TIERS = { 12, 20, 30, 45, 70, 110, 170, 260, 400, 1e9 }

function M.normalize(name)
	local n = tostring(name or "")
	n = n:gsub("/.*$", ""):gsub("%s*%b()", ""):gsub("^%s+", ""):gsub("%s+$", "")
	return n
end

function M.spanKm(info)
	local longest = math.max(info.w or 0, info.h or 0)
	return math.min(SPAN_KM, math.max(MIN_SPAN_KM, longest))
end

function M.anchoredProjector(extent, info, ax, ay, lon0, lat0)
	local span = M.spanKm(info)
	local scale = math.max(extent.w, extent.h) / span
	local kLon = 111.32 * math.cos(math.rad(lat0))
	return function(x, y)
		local lon = lon0 + ((x - ax) / scale) / kLon
		local lat = lat0 + ((y - ay) / scale) / KM_PER_LAT
		return lon, lat
	end, scale
end

function M.plan(towns, extent, places, info, excluded, opts)
	local ax, ay = nil, nil
	for _, t in ipairs(towns) do
		if t.key == opts.anchorKey then
			ax, ay = t.x, t.y
		end
	end
	local project = M.anchoredProjector(extent, info, ax or extent.cx, ay or extent.cy, opts.anchorLon, opts.anchorLat)
	local fixed = opts.fixed or {}
	local keep = opts.keep or {}

	local items = {}
	for _, t in ipairs(towns) do
		if not fixed[t.key] and not keep[t.key] and t.key ~= opts.anchorKey then
			local lon, lat = project(t.x, t.y)
			items[#items + 1] = { key = t.key, id = t.id, x = t.x, y = t.y, lon = lon, lat = lat }
		end
	end
	table.sort(items, function(a, b)
		local da = (a.x - (ax or extent.cx)) ^ 2 + (a.y - (ay or extent.cy)) ^ 2
		local db = (b.x - (ax or extent.cx)) ^ 2 + (b.y - (ay or extent.cy)) ^ 2
		if da ~= db then return da < db end
		return a.id < b.id
	end)

	local used = {}
	for name in pairs(excluded) do
		used[name] = true
	end

	local names, lons, lats, pops = places.names, places.lons, places.lats, places.pops
	local total = #names
	local tierSq = {}
	for t, r in ipairs(TIERS) do tierSq[t] = r * r end
	local result = {}
	local missing = 0
	local maxTier = 0
	for _, it in ipairs(items) do
		local kLon = 111.32 * math.cos(math.rad(it.lat))
		local bestIdx, bestPop, bestD = {}, {}, {}
		for i = 1, total do
			if not used[names[i]] then
				local dx = (lons[i] - it.lon) * kLon
				local dy = (lats[i] - it.lat) * KM_PER_LAT
				local d = dx * dx + dy * dy
				local t = 1
				while d > tierSq[t] do t = t + 1 end
				local p = pops[i]
				if bestIdx[t] == nil or p > bestPop[t] or (p == bestPop[t] and d < bestD[t]) then
					bestIdx[t], bestPop[t], bestD[t] = i, p, d
				end
			end
		end
		local pick, tier = nil, nil
		for t = 1, #TIERS do
			if bestIdx[t] ~= nil then
				pick, tier = bestIdx[t], t
				break
			end
		end
		if pick ~= nil then
			if tier > maxTier then maxTier = tier end
			used[names[pick]] = true
			result[#result + 1] = { key = it.key, id = it.id, name = names[pick], land = opts.country, source = "ort", lon = it.lon, lat = it.lat, x = it.x, y = it.y, pop = pops[pick], km = math.sqrt(bestD[tier]) }
		else
			missing = missing + 1
		end
	end
	return result, { missing = missing, places = total, anchorKey = opts.anchorKey, maxRadius = TIERS[math.max(maxTier, 1)], span = M.spanKm(info) }
end

return M
