local M = {}

local LON0 = 10.45
local LAT0 = 51.17
local KM_PER_LAT = 110.57
local KM_PER_LON = 111.32 * math.cos(math.rad(LAT0))
local GERMANY_W_KM = 640
local GERMANY_H_KM = 861
local MARGIN = 0.96

M.ANCHOR = { name = "Mühlhausen/Thüringen", lon = 10.46, lat = 51.21, land = "th" }

M.LANDS = { "sh", "hh", "hb", "mv", "ni", "be", "bb", "st", "nw", "he", "rp", "sl", "bw", "by", "sn", "th" }

M.POINTS = {
	{ "sh", 9.5, 54.5 }, { "sh", 9.0, 54.0 }, { "sh", 10.2, 54.1 }, { "sh", 8.9, 54.7 }, { "sh", 10.6, 53.7 }, { "sh", 9.9, 54.3 },
	{ "hh", 10.0, 53.55 },
	{ "hb", 8.8, 53.08 }, { "hb", 8.58, 53.55 },
	{ "mv", 12.1, 54.1 }, { "mv", 11.4, 53.6 }, { "mv", 13.4, 53.6 }, { "mv", 13.4, 54.3 }, { "mv", 12.4, 53.4 }, { "mv", 14.0, 53.8 },
	{ "ni", 9.7, 52.4 }, { "ni", 8.2, 52.9 }, { "ni", 7.4, 52.8 }, { "ni", 10.5, 52.2 }, { "ni", 9.9, 51.55 }, { "ni", 10.2, 53.2 },
	{ "ni", 8.0, 53.5 }, { "ni", 9.0, 52.3 }, { "ni", 10.8, 52.7 }, { "ni", 7.2, 53.3 },
	{ "be", 13.4, 52.52 },
	{ "bb", 13.0, 52.4 }, { "bb", 14.3, 51.75 }, { "bb", 14.0, 52.95 }, { "bb", 13.7, 53.0 }, { "bb", 12.5, 52.7 }, { "bb", 14.5, 52.3 }, { "bb", 13.2, 51.9 },
	{ "st", 11.6, 52.13 }, { "st", 11.97, 51.48 }, { "st", 11.5, 51.9 }, { "st", 11.0, 52.7 }, { "st", 12.2, 51.85 }, { "st", 11.0, 51.9 },
	{ "nw", 7.0, 51.45 }, { "nw", 6.95, 50.94 }, { "nw", 7.6, 51.96 }, { "nw", 8.55, 52.02 }, { "nw", 6.1, 50.78 }, { "nw", 8.3, 51.3 },
	{ "nw", 8.8, 51.7 }, { "nw", 6.4, 51.6 }, { "nw", 7.9, 51.6 },
	{ "he", 8.68, 50.11 }, { "he", 9.5, 51.3 }, { "he", 8.77, 50.8 }, { "he", 8.65, 49.9 }, { "he", 9.4, 50.6 }, { "he", 8.25, 50.08 }, { "he", 9.1, 51.0 },
	{ "rp", 8.27, 49.99 }, { "rp", 7.6, 50.35 }, { "rp", 6.64, 49.75 }, { "rp", 8.4, 49.3 }, { "rp", 7.1, 50.0 }, { "rp", 7.9, 49.4 }, { "rp", 7.4, 49.9 },
	{ "sl", 7.0, 49.3 }, { "sl", 6.9, 49.45 },
	{ "bw", 9.18, 48.78 }, { "bw", 8.4, 49.0 }, { "bw", 8.7, 49.4 }, { "bw", 7.85, 48.0 }, { "bw", 9.2, 47.65 }, { "bw", 9.98, 48.4 },
	{ "bw", 9.2, 49.1 }, { "bw", 8.5, 47.9 }, { "bw", 9.7, 49.6 }, { "bw", 9.6, 48.7 },
	{ "by", 11.58, 48.14 }, { "by", 11.08, 49.45 }, { "by", 10.9, 48.37 }, { "by", 12.1, 49.0 }, { "by", 9.95, 49.8 }, { "by", 11.0, 50.0 },
	{ "by", 13.4, 48.6 }, { "by", 12.7, 47.9 }, { "by", 10.3, 47.6 }, { "by", 11.9, 50.3 }, { "by", 10.5, 49.0 }, { "by", 12.5, 49.9 },
	{ "by", 9.2, 50.0 }, { "by", 10.9, 47.7 },
	{ "sn", 13.74, 51.05 }, { "sn", 12.37, 51.34 }, { "sn", 12.9, 50.83 }, { "sn", 14.8, 51.15 }, { "sn", 12.3, 50.5 }, { "sn", 13.1, 51.4 },
	{ "th", 11.03, 50.98 }, { "th", 10.45, 51.21 }, { "th", 11.3, 50.9 }, { "th", 10.7, 50.6 }, { "th", 12.0, 50.9 }, { "th", 10.4, 50.55 },
	{ "th", 11.5, 50.5 }, { "th", 10.8, 51.5 }, { "th", 10.35, 50.9 },
}

function M.landAt(lon, lat)
	local best = nil
	local bestD = nil
	for _, p in ipairs(M.POINTS) do
		local dx = (lon - p[2]) * KM_PER_LON
		local dy = (lat - p[3]) * KM_PER_LAT
		local d = dx * dx + dy * dy
		if bestD == nil or d < bestD then
			bestD = d
			best = p[1]
		end
	end
	return best
end

function M.projector(extent)
	local scale = math.min(extent.w / GERMANY_W_KM, extent.h / GERMANY_H_KM) * MARGIN
	return function(x, y)
		local lon = LON0 + ((x - extent.cx) / scale) / KM_PER_LON
		local lat = LAT0 + ((y - extent.cy) / scale) / KM_PER_LAT
		return lon, lat
	end, scale
end

local function lcg(seed)
	local state = seed % 2147483647
	if state <= 0 then
		state = state + 2147483646
	end
	return function()
		state = (state * 48271) % 2147483647
		return state
	end
end

function M.shuffled(list, seed)
	local copy = {}
	for i, v in ipairs(list) do
		copy[i] = v
	end
	local rnd = lcg(seed)
	for i = #copy, 2, -1 do
		local j = rnd() % i + 1
		copy[i], copy[j] = copy[j], copy[i]
	end
	return copy
end

function M.cleanNames(list)
	local out = {}
	local seen = {}
	for _, name in ipairs(list) do
		if type(name) == "string" then
			local n = name:gsub("^%s+", ""):gsub("%s+$", "")
			local bad = #n < 3 or #n > 26 or n:find("%(") or n:find("%d") or n:find("^Amt ") or n:find("^Am ") or n:find("^Verband") or n:find("^Stadt ") or n:find("^Gemeinde ")
			if not bad and not seen[n] then
				seen[n] = true
				out[#out + 1] = n
			end
		end
	end
	return out
end

function M.plan(towns, extent, pools, excluded, seed)
	local project = M.projector(extent)
	local items = {}
	for _, t in ipairs(towns) do
		local lon, lat = project(t.x, t.y)
		items[#items + 1] = { key = t.key, id = t.id, x = t.x, y = t.y, lon = lon, lat = lat, land = M.landAt(lon, lat) }
	end
	table.sort(items, function(a, b) return a.id < b.id end)

	local anchor = nil
	local anchorD = nil
	for _, it in ipairs(items) do
		local dx = (it.lon - M.ANCHOR.lon) * KM_PER_LON
		local dy = (it.lat - M.ANCHOR.lat) * KM_PER_LAT
		local d = dx * dx + dy * dy
		if anchorD == nil or d < anchorD then
			anchorD = d
			anchor = it
		end
	end

	local used = {}
	for name in pairs(excluded) do
		used[name] = true
	end
	used[M.ANCHOR.name] = true

	local order = {}
	local cursor = {}
	for i, land in ipairs(M.LANDS) do
		order[land] = M.shuffled(pools[land] or {}, seed + i * 7919)
		cursor[land] = 1
	end
	local rest = {}
	for _, land in ipairs(M.LANDS) do
		for _, n in ipairs(order[land]) do
			rest[#rest + 1] = n
		end
	end
	rest = M.shuffled(rest, seed + 104729)
	local restCursor = 1

	local result = {}
	local perLand = {}
	local shortages = 0
	for _, it in ipairs(items) do
		local name = nil
		local source = it.land
		if it == anchor then
			name = M.ANCHOR.name
			source = "anker"
		else
			local list = order[it.land]
			local c = cursor[it.land]
			while c <= #list and used[list[c]] do
				c = c + 1
			end
			if c <= #list then
				name = list[c]
				cursor[it.land] = c + 1
			else
				cursor[it.land] = c
				while restCursor <= #rest and used[rest[restCursor]] do
					restCursor = restCursor + 1
				end
				if restCursor <= #rest then
					name = rest[restCursor]
					restCursor = restCursor + 1
					source = "reserve"
					shortages = shortages + 1
				end
			end
		end
		if name ~= nil then
			used[name] = true
			perLand[it.land] = (perLand[it.land] or 0) + 1
			result[#result + 1] = { key = it.key, id = it.id, name = name, land = it.land, source = source, lon = it.lon, lat = it.lat, x = it.x, y = it.y }
		end
	end
	return result, { perLand = perLand, shortages = shortages, anchorKey = anchor and anchor.key or nil }
end

return M
