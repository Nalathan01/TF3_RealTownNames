local regionen = require "nalathan_staedtenamen::/staedtenamen/regionen.lua"

local M = {}

local BASE = "nalathan_staedtenamen::/staedtenamen/orte/"
local index = nil

function M.countries()
	if index == nil then
		local ok, t = pcall(require, BASE .. "_laender.lua")
		if ok and type(t) == "table" then
			index = t
		else
			index = {}
		end
	end
	return index
end

local function raw(cc)
	local ok, s = pcall(require, BASE .. string.lower(cc) .. ".lua")
	if ok and type(s) == "string" then
		return "\n" .. string.gsub(s, "\r", "")
	end
	return nil
end

local function split(line)
	local f = {}
	for x in (line .. "|"):gmatch("([^|]*)|") do
		f[#f + 1] = x
	end
	return f
end

local function findIn(text, query)
	if query == nil or #query < 3 then
		return nil
	end
	local best = nil
	local from = 1
	local lowerQ = string.lower(query)
	while true do
		local a = string.find(text, query, from, true)
		if a == nil then
			break
		end
		local ls = a
		while ls > 1 and string.sub(text, ls - 1, ls - 1) ~= "\n" do
			ls = ls - 1
		end
		local le = string.find(text, "\n", a, true) or (#text + 1)
		local f = split(string.sub(text, ls, le - 1))
		local hit = f[1] == query
		if not hit then
			for k = 5, 6 do
				if f[k] ~= nil and (f[k] == query or string.lower(f[k]) == lowerQ) then
					hit = true
				end
			end
		end
		if hit then
			local pop = tonumber(f[4]) or 0
			if best == nil or pop > best.pop then
				best = { name = f[1], lon = tonumber(f[2]), lat = tonumber(f[3]), pop = pop }
			end
		end
		from = le
	end
	return best
end

function M.detect(capitalName, others)
	local idx = M.countries()
	local ccs = {}
	for cc in pairs(idx) do
		ccs[#ccs + 1] = cc
	end
	table.sort(ccs)
	local texts = {}
	for _, cc in ipairs(ccs) do
		texts[cc] = raw(cc)
	end
	local capKey = regionen.normalize(capitalName)
	local best, bestCc = nil, nil
	for _, cc in ipairs(ccs) do
		if texts[cc] ~= nil then
			local e = findIn(texts[cc], capKey)
			if e ~= nil and (best == nil or e.pop > best.pop) then
				best, bestCc = e, cc
			end
		end
	end
	if best ~= nil then
		return { cc = bestCc, lon = best.lon, lat = best.lat, source = "Hauptstadt", pop = best.pop }
	end
	local score, top = {}, {}
	for _, o in ipairs(others or {}) do
		local key = regionen.normalize(o.name)
		local hits = {}
		for _, cc in ipairs(ccs) do
			if texts[cc] ~= nil then
				local e = findIn(texts[cc], key)
				if e ~= nil then
					hits[#hits + 1] = { cc = cc, e = e }
				end
			end
		end
		for _, h in ipairs(hits) do
			score[h.cc] = (score[h.cc] or 0) + 1 / #hits
			if top[h.cc] == nil or h.e.pop > top[h.cc].e.pop then
				top[h.cc] = { e = h.e, key = o.key }
			end
		end
	end
	local winner, winnerScore = nil, 0
	for _, cc in ipairs(ccs) do
		if (score[cc] or 0) > winnerScore then
			winner, winnerScore = cc, score[cc]
		end
	end
	if winner ~= nil and winnerScore >= 2 then
		local t = top[winner]
		return { cc = winner, lon = t.e.lon, lat = t.e.lat, anchorKey = t.key, source = "Staedte", score = winnerScore }
	end
	return nil
end

function M.places(cc)
	local text = raw(cc)
	if text == nil then
		return nil
	end
	local names, lons, lats, pops = {}, {}, {}, {}
	for line in text:gmatch("\n([^\n]+)") do
		local n, lo, la, p = line:match("^([^|]+)|([^|]+)|([^|]+)|(%d+)")
		if n ~= nil then
			names[#names + 1] = n
			lons[#lons + 1] = tonumber(lo)
			lats[#lats + 1] = tonumber(la)
			pops[#pops + 1] = tonumber(p)
		end
	end
	return { names = names, lons = lons, lats = lats, pops = pops }
end

return M
