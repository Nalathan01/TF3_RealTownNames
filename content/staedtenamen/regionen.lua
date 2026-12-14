local M = {}

local MARGIN = 0.96
local KM_PER_LAT = 110.57
local K_NEAREST = 6

function M.normalize(name)
	local n = tostring(name or "")
	n = n:gsub("/.*$", ""):gsub("%s*%b()", ""):gsub("^%s+", ""):gsub("%s+$", "")
	return n
end

function M.anchoredProjector(extent, info, ax, ay, lon0, lat0)
	local scale = math.min(extent.w / info.w, extent.h / info.h) * MARGIN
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
	table.sort(items, function(a, b) return a.id < b.id end)

	local used = {}
	for name in pairs(excluded) do
		used[name] = true
	end

	local names, lons, lats, pops = places.names, places.lons, places.lats, places.pops
	local total = #names
	local result = {}
	local missing = 0
	for _, it in ipairs(items) do
		local kLon = 111.32 * math.cos(math.rad(it.lat))
		local best, bestD, count = {}, {}, 0
		for i = 1, total do
			if not used[names[i]] then
				local dx = (lons[i] - it.lon) * kLon
				local dy = (lats[i] - it.lat) * KM_PER_LAT
				local d = dx * dx + dy * dy
				if count < K_NEAREST or d < bestD[count] then
					local pos = count
					if count < K_NEAREST then
						count = count + 1
						pos = count
					end
					while pos > 1 and bestD[pos - 1] > d do
						bestD[pos] = bestD[pos - 1]
						best[pos] = best[pos - 1]
						pos = pos - 1
					end
					bestD[pos] = d
					best[pos] = i
				end
			end
		end
		local pick = nil
		for k = 1, count do
			if pick == nil or pops[best[k]] > pops[pick] then
				pick = best[k]
			end
		end
		if pick ~= nil then
			used[names[pick]] = true
			result[#result + 1] = { key = it.key, id = it.id, name = names[pick], land = opts.country, source = "ort", lon = it.lon, lat = it.lat, x = it.x, y = it.y, pop = pops[pick] }
		else
			missing = missing + 1
		end
	end
	return result, { missing = missing, places = total, anchorKey = opts.anchorKey }
end

return M
