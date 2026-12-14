local RULES = {
	{ match = "mr1_koblenz_hbf", name = "Koblenz" },
	{ match = "mr1_hamm_hbf", name = "Hamm" },
	{ match = "mr1_anhalter_bhf", name = "Berlin" },
	{ match = "mr1_stadtbauten", name = "Münster" },
	{ match = "magdeburg_hbf_v4", name = "Magdeburg" },
	{ match = "ftg_kiel_central_station", name = "Kiel" },
	{ match = "cologne_dom", name = "Köln" },
	{ match = "berlin_rathaus", name = "Berlin" },
	{ match = "thomaskirche", name = "Leipzig" },
	{ match = "fstberlin", name = "Berlin" },
}

local SCAN_TICKS = 60
local MAX_TRIES = 30
local MAX_ERRORS = 2

local seen = {}
local tries = {}
local errors = {}
local lastTick = nil

local VERSION = "4.4.0"
local GRACE_TICKS = 300
local currentTick = 0
local announced = false
local firstScanDone = false

local DEBUG = false
local function say(text)
	if DEBUG then pcall(function() log.warning("[Staedtenamen] " .. text) end) end
end
local function sayErr(text)
	pcall(function() (log.error or log.warning)("[Staedtenamen] " .. text) end)
end

local function ct()
	return api.type.ComponentType
end

local function findRule(fileName)
	if fileName == nil then
		return nil
	end
	local low = string.lower(tostring(fileName))
	for _, rule in ipairs(RULES) do
		if string.find(low, rule.match, 1, true) then
			return rule
		end
	end
	return nil
end

local function exists(entity)
	if type(entity) ~= "number" or entity < 0 then
		return false
	end
	local ok, res = pcall(api.engine.entityExists, entity)
	if not ok then
		return true
	end
	return res == true
end

local function validName(name)
	return type(name) == "string" and string.len(name) >= 1 and string.len(name) <= 120 and string.find(name, "[%c]") == nil
end

local function nameOf(entity)
	if not exists(entity) then
		return nil
	end
	local ok, name = pcall(api.engine.util.getEntityName, entity)
	if ok then
		return name
	end
	return nil
end

local pending = {}

local SUFFIX = " Station"
local retryCount = 0
local lastExpected = {}
local shared = nil

local function addAlias(old, new)
	if shared == nil or old == nil or new == nil or old == new or string.len(old) < 3 then
		return
	end
	shared.alias = shared.alias or {}
	shared.alias[old] = new
end

local function isProtected(entity)
	if shared == nil then
		return false
	end
	local key = tostring(entity)
	return (shared.manual ~= nil and shared.manual[key] == true) or (shared.fixed ~= nil and shared.fixed[key] == true)
end

local function sameName(a, b)
	if a == nil or b == nil then
		return false
	end
	return a == b or a .. SUFFIX == b or b .. SUFFIX == a
end

local function rename(entity, name, retried)
	if not exists(entity) or not validName(name) then
		say("Umbenennen uebersprungen " .. tostring(entity) .. ": Entity fehlt oder Name ungueltig (" .. tostring(name) .. ")")
		return false
	end
	if isProtected(entity) then
		say("geschuetzt " .. tostring(entity) .. ": Spielername " .. tostring(nameOf(entity)) .. " bleibt, " .. name .. " nicht gesendet")
		return false
	end
	api.cmd.sendCommand(api.cmd.makeEntitySetNameCmd(entity, name))
	local expected = name
	if retried then
		expected = name .. SUFFIX
	end
	lastExpected[entity] = expected
	if shared ~= nil then
		shared.set = shared.set or {}
		shared.set[tostring(entity)] = expected
		shared.setTick = shared.setTick or {}
		shared.setTick[tostring(entity)] = currentTick
		shared.watch = shared.watch or {}
		shared.watch[tostring(entity)] = expected
	end
	pending[#pending + 1] = { entity = entity, name = name, expected = expected, checks = 0, retried = retried }
	say("Umbenennen gesendet " .. tostring(entity) .. " -> " .. name)
	return true
end

local function checkOne(p)
	local now = nameOf(p.entity)
	if lastExpected[p.entity] ~= p.expected or (shared ~= nil and shared.set ~= nil and shared.set[tostring(p.entity)] ~= p.expected) then
		say("ueberholt " .. tostring(p.entity) .. ": " .. p.expected .. " wurde danach erneut umbenannt, ist " .. tostring(now))
		return
	end
	if sameName(now, p.expected) then
		return
	end
	if now ~= p.expected then say("geprueft " .. tostring(p.entity) .. ": soll " .. p.expected .. ", ist " .. tostring(now) .. " -> false, Wiederholung " .. tostring(p.retried == true) .. ", Wiederholungen gesamt " .. tostring(retryCount)) end
	if now ~= p.expected and not p.retried then
		local okSt, stem = pcall(api.engine.util.getEntityNameStem, p.entity)
		say("Stamm " .. tostring(p.entity) .. ": " .. tostring(okSt and stem or nil))
		if now == p.name .. SUFFIX and string.sub(p.name, -string.len(SUFFIX)) == SUFFIX then
			local short = string.sub(p.name, 1, string.len(p.name) - string.len(SUFFIX))
			retryCount = retryCount + 1
			say("Suffix doppelt, neuer Versuch mit " .. short .. " (Wiederholung " .. tostring(retryCount) .. ")")
			rename(p.entity, short, true)
		end
	end
end

local function verifyPending()
	local before = retryCount
	local keep = {}
	for _, p in ipairs(pending) do
		p.checks = p.checks + 1
		if p.checks >= 2 then
			checkOne(p)
		else
			keep[#keep + 1] = p
		end
	end
	pending = keep
	return retryCount ~= before
end

local function isBoundary(ch)
	return ch == "" or ch == " " or ch == "-" or ch == "/" or ch == "," or ch == "(" or ch == ")"
end

local function replaceName(text, old, new)
	local init = 1
	while true do
		local from, to = string.find(text, old, init, true)
		if from == nil then
			return nil
		end
		local before = ""
		if from > 1 then
			before = string.sub(text, from - 1, from - 1)
		end
		local after = ""
		if to < string.len(text) then
			after = string.sub(text, to + 1, to + 1)
		end
		if isBoundary(before) and isBoundary(after) then
			return string.sub(text, 1, from - 1) .. new .. string.sub(text, to + 1)
		end
		init = to + 1
	end
end

local function renameBulk(changes)
	local valid = {}
	for _, c in ipairs(changes) do
		if c.old ~= nil and string.len(c.old) >= 3 and c.old ~= c.new then
			valid[#valid + 1] = c
		end
	end
	if #valid == 0 then
		return 0
	end
	local targets = {}
	local function add(entity, idx)
		if entity ~= nil then
			targets[entity] = targets[entity] or {}
			targets[entity][idx] = true
		end
	end
	local byTown = {}
	for i, c in ipairs(valid) do
		byTown[c.town] = byTown[c.town] or {}
		byTown[c.town][#byTown[c.town] + 1] = i
	end

	local okSt, stationMap = pcall(api.engine.system.stationSystem.getTown2StationsMap)
	for i, c in ipairs(valid) do
		if okSt and stationMap ~= nil and stationMap[c.town] ~= nil then
			for _, station in ipairs(stationMap[c.town]) do
				add(station, i)
			end
		end
		local okCo, constructions = pcall(api.engine.system.streetConnectorSystem.getTownClosestConstructions, c.town)
		if okCo and constructions ~= nil then
			for _, con in ipairs(constructions) do
				local comp = api.engine.getComponent(con, ct().CONSTRUCTION)
				if comp ~= nil then
					local conName = nameOf(con)
					if conName ~= nil and string.find(conName, c.old, 1, true) ~= nil then
						add(con, i)
					end
					for _, list in ipairs({ comp.industries or {}, comp.depots or {}, comp.stations or {} }) do
						for _, entity in ipairs(list) do
							add(entity, i)
						end
					end
				end
			end
		end
	end

	for _, con in ipairs(api.engine.getEntitiesWithComponent(ct().CONSTRUCTION)) do
		local comp = api.engine.getComponent(con, ct().CONSTRUCTION)
		if comp ~= nil and string.find(string.lower(tostring(comp.fileName)), "landmarks/hq/", 1, true) ~= nil then
			local okT, closest = pcall(api.engine.system.streetConnectorSystem.getConstructionClosestTown, con)
			if okT and byTown[closest] ~= nil then
				for _, i in ipairs(byTown[closest]) do add(con, i) end
			end
		end
	end

	local okLn, lines = pcall(api.engine.system.lineSystem.getLines)
	if okLn and lines ~= nil then
		for _, line in ipairs(lines) do
			for i = 1, #valid do add(line, i) end
		end
	else
		sayErr("Linien nicht lesbar: " .. tostring(lines))
	end

	local sent = 0
	local ordered = {}
	for entity in pairs(targets) do ordered[#ordered + 1] = entity end
	table.sort(ordered, function(a, b) return a < b end)
	for _, entity in ipairs(ordered) do
		local current = nil
		if not isProtected(entity) then
			current = nameOf(entity)
		end
		if current ~= nil then
			local name = current
			local idxs = {}
			for i in pairs(targets[entity]) do idxs[#idxs + 1] = i end
			table.sort(idxs)
			for _, i in ipairs(idxs) do
				local changed = replaceName(name, valid[i].old, valid[i].new)
				if changed ~= nil then
					name = changed
				end
			end
			if name ~= current then
				local cut = string.len(SUFFIX)
				local ok
				if string.len(current) > cut and string.sub(current, -cut) == SUFFIX and string.len(name) > cut and string.sub(name, -cut) == SUFFIX then
					ok = rename(entity, string.sub(name, 1, string.len(name) - cut), true)
				else
					ok = rename(entity, name)
				end
				if ok then
					sent = sent + 1
				end
			end
		end
	end
	say("Folgenamen gebuendelt: " .. tostring(#valid) .. " Staedte, " .. tostring(sent) .. " Umbenennungen")
	return sent
end

local function renameFollowers(town, oldName, newName)
	renameBulk({ { town = town, old = oldName, new = newName } })
end

local function findOtherTown(town, name)
	for _, other in ipairs(api.engine.getEntitiesWithComponent(ct().TOWN)) do
		if other ~= town and nameOf(other) == name then
			return other
		end
	end
	return nil
end

local function apply(s, construction, rule)
	local town = api.engine.system.streetConnectorSystem.getConstructionClosestTown(construction)
	if town == nil or town == -1 or api.engine.getComponent(town, ct().TOWN) == nil then
		return false
	end

	local townKey = tostring(town)
	local oldName = nameOf(town)
	say("Bauwerk " .. tostring(construction) .. " (" .. rule.match .. ") naechste Stadt " .. townKey .. " heisst " .. tostring(oldName) .. ", Wunsch " .. rule.name)

	if s.fixed[townKey] then
		say("Stadt " .. townKey .. " vom Spieler benannt, Bauwerk-Regel uebersprungen")
		return true
	end
	if s.towns[townKey] ~= nil and s.towns[townKey] ~= rule.name then
		say("Stadt schon mit " .. s.towns[townKey] .. " belegt, uebersprungen")
		return true
	end
	if oldName == rule.name then
		s.towns[townKey] = rule.name
		return true
	end

	local other = findOtherTown(town, rule.name)
	if other ~= nil and (s.towns[tostring(other)] ~= nil or s.fixed[tostring(other)]) then
		say("Name " .. rule.name .. " gehoert schon einer verwalteten Stadt, uebersprungen")
		return true
	end

	if other ~= nil then
		rename(other, rule.name .. " (alt)")
		rename(town, rule.name)
		rename(other, oldName)
	else
		rename(town, rule.name)
	end
	s.towns[townKey] = rule.name
	renameFollowers(town, oldName, rule.name)
	return true
end

local regionen = nil
local namen = nil
local REGION_BATCH = 4
local knownNames = {}

local function loadModules()
	if regionen ~= nil and namen ~= nil then
		return true
	end
	local okR, r = pcall(require, "nalathan_staedtenamen::/staedtenamen/regionen.lua")
	local okN, n = pcall(require, "nalathan_staedtenamen::/staedtenamen/namen.lua")
	if okR and okN then
		regionen = r
		namen = n
		return true
	end
	sayErr("Regionsmodule nicht ladbar: " .. tostring(r) .. " / " .. tostring(n))
	return false
end

local function townPosition(entity)
	local bb = api.engine.getComponent(entity, ct().BOUNDING_VOLUME)
	if bb == nil or bb.bbox == nil then
		return nil
	end
	return (bb.bbox.min.x + bb.bbox.max.x) / 2, (bb.bbox.min.y + bb.bbox.max.y) / 2
end

local function mapExtent(towns)
	local minX, maxX, minY, maxY = nil, nil, nil, nil
	for _, t in ipairs(towns) do
		if minX == nil or t.x < minX then minX = t.x end
		if maxX == nil or t.x > maxX then maxX = t.x end
		if minY == nil or t.y < minY then minY = t.y end
		if maxY == nil or t.y > maxY then maxY = t.y end
	end
	local fromTowns = {
		cx = (minX + maxX) / 2,
		cy = (minY + maxY) / 2,
		w = math.max((maxX - minX) * 1.1, 1000),
		h = math.max((maxY - minY) * 1.1, 1000),
	}
	local okT, terrain = pcall(api.engine.getComponent, api.engine.util.getWorld(), ct().TERRAIN)
	if okT and terrain ~= nil and terrain.size ~= nil and terrain.baseResolution ~= nil then
		local w0 = terrain.size.x * terrain.baseResolution.x
		local h0 = terrain.size.y * terrain.baseResolution.y
		local w, h = w0, h0
		for _, scale in ipairs({ 1, 64 }) do
			w, h = w0 * scale, h0 * scale
			if minX >= -w / 2 and maxX <= w / 2 and minY >= -h / 2 and maxY <= h / 2 then
				say("Terrain Faktor " .. tostring(scale) .. " passt zu den Staedten")
				break
			end
		end
		say("Terrain size " .. tostring(terrain.size.x) .. "x" .. tostring(terrain.size.y) .. " res " .. tostring(terrain.baseResolution.x) .. "/" .. tostring(terrain.baseResolution.y) .. " -> " .. tostring(w) .. "x" .. tostring(h))
		if w > 0 and h > 0 and minX >= -w / 2 and maxX <= w / 2 and minY >= -h / 2 and maxY <= h / 2 then
			return { cx = 0, cy = 0, w = w, h = h }, "terrain"
		end
		say("Staedte liegen ausserhalb der Terrain-Ausdehnung, nutze Staedte-Rahmen")
	end
	return fromTowns, "staedte"
end

local function gatherTowns()
	local towns = {}
	for _, town in ipairs(api.engine.getEntitiesWithComponent(ct().TOWN)) do
		local x, y = townPosition(town)
		if x ~= nil then
			towns[#towns + 1] = { key = tostring(town), id = town, x = x, y = y }
		else
			say("Stadt " .. tostring(town) .. " ohne Position, uebersprungen")
		end
	end
	return towns
end

local function capitalKey()
	local ok, key = pcall(function()
		local pl = api.engine.getComponent(api.engine.util.getPlayer(), ct().PLAYER)
		if pl ~= nil and pl.headquarters ~= nil and pl.headquarters >= 0 then
			local town = api.engine.system.streetConnectorSystem.getConstructionClosestTown(pl.headquarters)
			if town ~= nil and town >= 0 and api.engine.getComponent(town, ct().TOWN) ~= nil then
				return tostring(town), town
			end
		end
		return nil
	end)
	if ok then return key end
	return nil
end

local function capitalEntity()
	local ok, town = pcall(function()
		local pl = api.engine.getComponent(api.engine.util.getPlayer(), ct().PLAYER)
		if pl ~= nil and pl.headquarters ~= nil and pl.headquarters >= 0 then
			local t = api.engine.system.streetConnectorSystem.getConstructionClosestTown(pl.headquarters)
			if t ~= nil and t >= 0 and api.engine.getComponent(t, ct().TOWN) ~= nil then
				return t
			end
		end
		return nil
	end)
	if ok then return town end
	return nil
end

local function offerCapital(s)
	local town = capitalEntity()
	if town == nil then
		return false
	end
	local key = tostring(town)
	local name = nameOf(town)
	if name == nil then
		return false
	end
	local token = key .. ":" .. name
	if s.adapted ~= nil or s.neverAsk then
		if s.question ~= nil then
			s.question = nil
			return true
		end
		return false
	end
	if s.question ~= nil and s.question.token == token then
		return false
	end
	if s.noGeo == token then
		return false
	end
	if not loadModules() then
		return false
	end
	local others = {}
	for _, t in ipairs(gatherTowns()) do
		if t.key ~= key then
			local n = nameOf(t.id)
			if n ~= nil then
				others[#others + 1] = { key = t.key, name = n }
			end
		end
	end
	local geo = namen.detect(name, others)
	if geo == nil then
		s.noGeo = token
		say("Hauptstadt " .. key .. " heisst " .. name .. ", kein europaeisches Land erkannt, kein Hinweis")
		return true
	end
	s.question = { key = key, id = town, name = name, token = token, geo = geo }
	say("Hauptstadt " .. key .. " heisst " .. name .. ", Land " .. geo.cc .. " erkannt (" .. geo.source .. "), Hinweis angeboten")
	return true
end

local function onUserRename(s, town, key, oldName, newName)
	say("Spieler benennt Stadt " .. key .. " um: " .. tostring(oldName) .. " -> " .. newName)
	s.fixed[key] = true
	addAlias(oldName, newName)
	renameFollowers(town, oldName, newName)
end

local function detectRenames(s)
	local dirty = false
	s.known = s.known or {}
	s.set = s.set or {}
	for _, town in ipairs(api.engine.getEntitiesWithComponent(ct().TOWN)) do
		local key = tostring(town)
		local now = nameOf(town)
		if now ~= nil then
			local prev = s.known[key]
			if prev == nil then
				s.known[key] = now
				dirty = true
			elseif prev ~= now then
				s.known[key] = now
				dirty = true
				if s.set[key] == now or lastExpected[town] == now then
					say("Stadt " .. key .. ": eigene Umbenennung bestaetigt " .. now)
				else
					onUserRename(s, town, key, prev, now)
				end
			end
		end
	end
	return dirty
end

local waitLogged = {}

local function followedAlias(s, prev, now)
	for old, new in pairs(s.alias or {}) do
		if replaceName(prev, old, new) == now then
			return true
		end
	end
	return false
end

local function splitSegments(name)
	local segs, seps = {}, {}
	local start = 1
	while true do
		local f1, t1 = string.find(name, " - ", start, true)
		local f2, t2 = string.find(name, " <-> ", start, true)
		local from, to, sep = nil, nil, nil
		if f1 ~= nil and (f2 == nil or f1 < f2) then
			from, to, sep = f1, t1, " - "
		elseif f2 ~= nil then
			from, to, sep = f2, t2, " <-> "
		end
		if from == nil then
			break
		end
		segs[#segs + 1] = string.sub(name, start, from - 1)
		seps[#seps + 1] = sep
		start = to + 1
	end
	segs[#segs + 1] = string.sub(name, start)
	return segs, seps
end

local function stripStation(text)
	local cut = string.len(SUFFIX)
	if string.len(text) > cut and string.sub(text, -cut) == SUFFIX then
		return string.sub(text, 1, string.len(text) - cut)
	end
	return text
end

local function changedPair(prev, now)
	if string.find(prev, " - ", 1, true) ~= nil or string.find(prev, " <-> ", 1, true) ~= nil then
		local ps, pseps = splitSegments(prev)
		local ns, nseps = splitSegments(now)
		if #ps == #ns and #ps > 1 then
			local diff = nil
			for i = 1, #ps do
				if ps[i] ~= ns[i] then
					if diff ~= nil then
						return nil, nil
					end
					diff = i
				end
			end
			if diff ~= nil then
				return ps[diff], ns[diff]
			end
		end
	end
	return stripStation(prev), stripStation(now)
end

local function newTownName(prev, now, oldName)
	if prev == oldName then
		return now
	end
	if string.sub(now, 1, string.len(oldName)) == oldName and isBoundary(string.sub(now, string.len(oldName) + 1, string.len(oldName) + 1)) then
		return nil
	end
	local rest = string.sub(prev, string.len(oldName) + 1)
	if string.len(rest) > 0 and string.len(now) > string.len(rest) and string.sub(now, -string.len(rest)) == rest then
		return string.sub(now, 1, string.len(now) - string.len(rest))
	end
	return nil
end

local function prefixRename(s, key, prev, now)
	local segPrev, segNow = changedPair(prev, now)
	if segPrev == nil or segNow == nil or segPrev == segNow then
		say("Namensteil " .. key .. ": kein einzelner Stadtteil erkennbar, nur der Einzelname bleibt")
		return false
	end
	local owner, ownerName = nil, nil
	local names = {}
	for _, t in ipairs(api.engine.getEntitiesWithComponent(ct().TOWN)) do
		local n = nameOf(t)
		if n ~= nil then
			names[n] = t
			if string.len(n) >= 3 and (segPrev == n or (string.sub(segPrev, 1, string.len(n)) == n and isBoundary(string.sub(segPrev, string.len(n) + 1, string.len(n) + 1)))) then
				if ownerName == nil or string.len(n) > string.len(ownerName) then
					owner, ownerName = t, n
				end
			end
		end
	end
	if owner == nil then
		say("Namensteil " .. key .. ": " .. segPrev .. " beginnt mit keiner Stadt, nur der Einzelname bleibt")
		return false
	end
	local ownerKey = tostring(owner)
	local newName = newTownName(segPrev, segNow, ownerName)
	if newName ~= nil then
		newName = string.gsub(string.gsub(newName, "^%s+", ""), "[%s%-]+$", "")
	end
	if newName == nil or string.len(newName) < 3 or string.len(newName) > 40 or newName == ownerName then
		say("Namensteil " .. key .. ": kein neuer Stadtname erkennbar in " .. segNow .. ", nur der Einzelname bleibt")
		return false
	end
	if names[newName] ~= nil then
		say("Namensteil " .. key .. ": " .. newName .. " ist schon eine Stadt, Stadt " .. ownerName .. " bleibt, nur der Einzelname bleibt")
		return false
	end
	if s.fixed[ownerKey] then
		say("Namensteil " .. key .. ": Stadt " .. ownerName .. " wurde schon vom Spieler benannt, nur der Einzelname bleibt")
		return false
	end
	say("Namensteil " .. key .. ": Stadt " .. ownerKey .. " " .. ownerName .. " -> " .. newName .. " wie vom Spieler benannt")
	rename(owner, newName)
	s.fixed[ownerKey] = true
	s.known = s.known or {}
	s.known[ownerKey] = newName
	addAlias(ownerName, newName)
	renameFollowers(owner, ownerName, newName)
	return true
end

local function watchNames(s)
	s.watch = s.watch or {}
	s.manual = s.manual or {}
	s.set = s.set or {}
	s.setTick = s.setTick or {}
	s.known = s.known or {}
	local keys = {}
	local okSt, stationMap = pcall(api.engine.system.stationSystem.getTown2StationsMap)
	if okSt and stationMap ~= nil then
		for _, list in pairs(stationMap) do
			for _, station in ipairs(list) do keys[tostring(station)] = station end
		end
	end
	local okLn, lines = pcall(api.engine.system.lineSystem.getLines)
	if okLn and lines ~= nil then
		for _, line in ipairs(lines) do keys[tostring(line)] = line end
	end
	for key in pairs(s.hqDone or {}) do keys[key] = tonumber(key) end
	for key in pairs(s.set) do
		if s.known[key] == nil then keys[key] = tonumber(key) end
	end
	local dirty = false
	for key, entity in pairs(keys) do
		if entity ~= nil and not s.manual[key] then
			local now = nameOf(entity)
			local prev = s.watch[key]
			if now ~= nil and prev ~= now then
				local mine = sameName(now, s.set[key])
				local recent = s.setTick[key] ~= nil and currentTick - s.setTick[key] >= 0 and currentTick - s.setTick[key] < GRACE_TICKS
				if mine then
					s.watch[key] = now
					dirty = true
				elseif prev == nil then
					s.watch[key] = now
					dirty = true
				elseif recent then
					if not waitLogged[key] then
						waitLogged[key] = true
						say("Namensaenderung " .. key .. ": " .. prev .. " -> " .. now .. ", kurz nach eigener Umbenennung, wird spaeter geprueft")
					end
				elseif followedAlias(s, prev, now) then
					say("Namensaenderung " .. key .. ": " .. prev .. " -> " .. now .. ", folgt einer Stadtumbenennung")
					s.watch[key] = now
					dirty = true
				else
					s.manual[key] = true
					say("Spieler benennt " .. key .. " selbst um: " .. prev .. " -> " .. now .. ", Name bleibt geschuetzt")
					local okP, errP = pcall(prefixRename, s, key, prev, now)
					if not okP then sayErr("Fehler Namensteil: " .. tostring(errP)) end
					s.watch[key] = now
					dirty = true
				end
			end
		end
	end
	return dirty
end

local function startRegions(s, q)
	if not loadModules() then
		error("Regionsmodule nicht ladbar")
	end
	local towns = gatherTowns()
	if #towns == 0 then
		say("Keine Staedte mit Position, Regionsnamen abgebrochen")
		return
	end
	local extent, extentSource = mapExtent(towns)
	say("Karte " .. extentSource .. " Mitte " .. string.format("%.0f/%.0f", extent.cx, extent.cy) .. " Groesse " .. string.format("%.0f x %.0f", extent.w, extent.h) .. ", " .. tostring(#towns) .. " Staedte")

	local geo = q.geo
	if geo == nil then
		error("kein Land fuer " .. q.name)
	end
	local info = namen.countries()[geo.cc]
	local places = namen.places(geo.cc)
	if info == nil or places == nil then
		error("Ortsliste " .. tostring(geo.cc) .. " nicht lesbar")
	end
	local excluded = {}
	for _, rule in ipairs(RULES) do
		excluded[rule.name] = true
	end
	for _, t in ipairs(towns) do
		local current = nameOf(t.id)
		if current ~= nil then
			excluded[current] = true
		end
	end
	local anchorKey = geo.anchorKey or q.key
	say(string.format("Anker Stadt %s bei lon %.2f lat %.2f, Land %s (%s), %d Orte, Ausschnitt %d km", tostring(anchorKey), geo.lon, geo.lat, geo.cc, geo.source, #places.names, regionen.spanKm(info)))
	local keep = {}
	keep[q.key] = true
	local opts = { anchorKey = anchorKey, anchorLon = geo.lon, anchorLat = geo.lat, fixed = s.fixed, keep = keep, country = geo.cc }
	local plan, planInfo = regionen.plan(towns, extent, places, info, excluded, opts)
	say("Plan: " .. tostring(#plan) .. " Namen aus " .. geo.cc .. ", ohne Name " .. tostring(planInfo.missing) .. ", Kartenausschnitt " .. tostring(planInfo.span) .. " km, groesster Suchradius " .. tostring(planInfo.maxRadius) .. " km")
	s.regional = { plan = plan, nextIndex = 1 }
	s.regionStarted = true
	s.adapted = { token = q.token }
end

local function processAnswer(s)
	if s.answer == nil then
		return false
	end
	local choice = tonumber(s.answer.choice) or 0
	s.answer = nil
	local q = s.question
	if q == nil then
		say("Antwort ohne offene Frage ignoriert")
		return true
	end
	if choice == 3 then
		s.neverAsk = true
		s.question = nil
		say("Nicht mehr anzeigen fuer diesen Spielstand")
		return true
	end
	if choice ~= 1 then
		say("Spaeter: Hinweis erst nach dem naechsten Laden wieder")
		return true
	end
	s.question = nil
	say("Antwort Ja: Staedtenamen an Hauptstadt " .. q.name .. " anpassen")
	local ok, err = pcall(startRegions, s, q)
	if not ok then
		sayErr("Fehler Regionsplan: " .. tostring(err))
	end
	return true
end

local function applyRegions(s)
	local r = s.regional
	if r == nil or r.failed or r.plan == nil or r.nextIndex > #r.plan then
		return false
	end
	local changes = {}
	for i = r.nextIndex, #r.plan do
		local entry = r.plan[i]
		local town = entry.id
		if api.engine.getComponent(town, ct().TOWN) == nil then
			say("Region " .. entry.key .. ": Stadt nicht mehr vorhanden")
		elseif s.fixed[entry.key] then
			say("Region " .. entry.key .. ": vom Spieler benannt, uebersprungen")
		elseif s.towns[entry.key] ~= nil then
			say("Region " .. entry.key .. ": durch Regel belegt (" .. s.towns[entry.key] .. "), uebersprungen")
		else
			local current = nameOf(town)
			if current == entry.name then
				say("Region " .. entry.key .. ": heisst schon " .. entry.name)
			else
				say(string.format("Region %s %s lon %.2f lat %.2f: %s -> %s", entry.land, entry.key, entry.lon, entry.lat, tostring(current), entry.name))
				addAlias(current, entry.name)
				rename(town, entry.name)
				changes[#changes + 1] = { town = town, old = current, new = entry.name }
			end
		end
	end
	r.nextIndex = #r.plan + 1
	local ok, err = pcall(renameBulk, changes)
	if not ok then sayErr("Fehler Folgenamen: " .. tostring(err)) end
	say("Regionsnamen fertig: " .. tostring(#r.plan) .. " Staedte")
	return true
end

local hqSeen = {}
local HQ_SUFFIX = " Hauptquartier"

local function syncHeadquarters(s)
	s.hqDone = s.hqDone or {}
	local changed = false
	for _, con in ipairs(api.engine.getEntitiesWithComponent(ct().CONSTRUCTION)) do
		local key = tostring(con)
		if not hqSeen[key] then
			local comp = api.engine.getComponent(con, ct().CONSTRUCTION)
			if comp ~= nil and string.find(string.lower(tostring(comp.fileName)), "landmarks/hq/", 1, true) ~= nil then
				local okT, town = pcall(api.engine.system.streetConnectorSystem.getConstructionClosestTown, con)
				local hqName = nameOf(con)
				local townName = okT and town ~= nil and town ~= -1 and nameOf(town) or nil
				local decision
				if hqName == nil or townName == nil then
					decision = "nicht lesbar"
				else
					local first = nil
					if string.sub(hqName, -string.len(HQ_SUFFIX)) == HQ_SUFFIX then
						first = string.sub(hqName, 1, string.len(hqName) - string.len(HQ_SUFFIX))
					end
					if first == nil then
						decision = "uebersprungen, Name endet nicht auf" .. HQ_SUFFIX
					elseif first == townName then
						decision = "uebersprungen, Name stimmt schon"
					else
						decision = "umbenannt, " .. first .. " ist nicht der aktuelle Stadtname"
						rename(con, townName .. HQ_SUFFIX)
					end
				end
				say("Hauptquartier " .. key .. " Name " .. tostring(hqName) .. " naechste Stadt " .. tostring(townName) .. ": " .. decision)
				hqSeen[key] = true
				if not s.hqDone[key] then
					s.hqDone[key] = true
					changed = true
				end
			end
		end
	end
	return changed
end

local function editDistance(a, b)
	local la, lb = #a, #b
	if math.abs(la - lb) > 2 then return 3 end
	local prev = {}
	for j = 0, lb do prev[j] = j end
	for i = 1, la do
		local cur = { [0] = i }
		for j = 1, lb do
			local cost = (string.byte(a, i) == string.byte(b, j)) and 0 or 1
			cur[j] = math.min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cost)
		end
		prev = cur
	end
	return prev[lb]
end

local function loadAliases(s)
	s.alias = s.alias or {}
	if not s.aliasSeeded then
		local ok, seed = pcall(require, "nalathan_staedtenamen::/staedtenamen/alias_seed.lua")
		if ok and type(seed) == "table" then
			for old, new in pairs(seed) do
				if s.alias[old] == nil then s.alias[old] = new end
			end
		end
		s.aliasSeeded = true
	end
	return s.alias
end

local function translateSegment(segment, alias, current)
	local words = {}
	for w in string.gmatch(segment, "%S+") do words[#words + 1] = w end
	for n = math.min(3, #words), 1, -1 do
		for i = 1, #words - n + 1 do
			local cand = table.concat(words, " ", i, i + n - 1)
			if not current[cand] then
				local target = alias[cand]
				if target == nil and string.len(cand) >= 6 then
					local best, bestD, unique = nil, 3, true
					for old, new in pairs(alias) do
						local d = editDistance(cand, old)
						if d <= 2 and d < bestD then best, bestD, unique = new, d, true
						elseif d <= 2 and d == bestD and new ~= best then unique = false end
					end
					if unique then target = best end
				end
				if target ~= nil and target ~= cand then
					local out = {}
					for k = 1, i - 1 do out[#out + 1] = words[k] end
					out[#out + 1] = target
					for k = i + n, #words do out[#out + 1] = words[k] end
					return table.concat(out, " ")
				end
			end
		end
	end
	return nil
end

local function translateName(name, alias, current)
	local seps = { " <-> ", " - " }
	local parts, seplist = { name }, {}
	for _, sep in ipairs(seps) do
		local nextParts, nextSeps = {}, {}
		for idx, part in ipairs(parts) do
			local start = 1
			while true do
				local from, to = string.find(part, sep, start, true)
				if from == nil then break end
				nextParts[#nextParts + 1] = string.sub(part, start, from - 1)
				nextSeps[#nextSeps + 1] = sep
				start = to + 1
			end
			nextParts[#nextParts + 1] = string.sub(part, start)
			nextSeps[#nextSeps + 1] = (idx < #parts) and (seplist[idx] or "") or ""
		end
		parts, seplist = nextParts, nextSeps
	end
	local changed = false
	local out = {}
	for i, part in ipairs(parts) do
		local t = translateSegment(part, alias, current)
		if t ~= nil then changed = true part = t end
		out[#out + 1] = part
		if i < #parts then out[#out + 1] = seplist[i] or " - " end
	end
	if changed then return table.concat(out) end
	return nil
end

local lineMiss = {}
local lineMissSig = nil

local function syncLines(s)
	local alias = loadAliases(s)
	if next(alias) == nil then return false end
	local okLn, lines = pcall(api.engine.system.lineSystem.getLines)
	if not okLn or lines == nil then return false end
	local aliasCount = 0
	for _ in pairs(alias) do aliasCount = aliasCount + 1 end
	local current = {}
	local townNames = {}
	for _, t in ipairs(api.engine.getEntitiesWithComponent(ct().TOWN)) do
		local n = nameOf(t)
		if n ~= nil then current[n] = true townNames[#townNames + 1] = n end
	end
	table.sort(townNames)
	local sig = tostring(aliasCount) .. "|" .. table.concat(townNames, ",")
	if lineMissSig ~= sig then
		lineMissSig = sig
		lineMiss = {}
	end
	s.lineDone = s.lineDone or {}
	local changed = false
	for _, line in ipairs(lines) do
		local name = nameOf(line)
		if name ~= nil and not lineMiss[name] and not (s.manual ~= nil and s.manual[tostring(line)]) then
			local new = translateName(name, alias, current)
			if new == nil or new == name then lineMiss[name] = true end
			local key = tostring(line)
			if new ~= nil and new ~= name and s.lineDone[key] ~= new then
				say("Linie " .. key .. ": " .. name .. " -> " .. new)
				rename(line, new)
				s.lineDone[key] = new
				changed = true
			end
		end
	end
	return changed
end

local function scan(state)
	if not announced then
		announced = true
		say("version " .. VERSION .. " running")
	end
	local s = state:get() or {}
	shared = s
	local retried = verifyPending()
	s.towns = s.towns or {}
	s.handled = s.handled or {}
	s.fixed = s.fixed or {}
	s.manual = s.manual or {}
	local changed = retried
	local count = 0

	for _, entity in ipairs(api.engine.getEntitiesWithComponent(ct().CONSTRUCTION)) do
		count = count + 1
		if not seen[entity] then
			local key = tostring(entity)
			local comp = api.engine.getComponent(entity, ct().CONSTRUCTION)
			local rule = nil
			if comp ~= nil then
				rule = findRule(comp.fileName)
			end
			if rule == nil or s.handled[key] then
				seen[entity] = true
				if firstScanDone and comp ~= nil and rule == nil and #(comp.townBuildings or {}) == 0 then
					say("neues Bauwerk " .. key .. ": " .. tostring(comp.fileName) .. " (keine Regel)")
				end
			else
				local ok, done = pcall(apply, s, entity, rule)
				tries[entity] = (tries[entity] or 0) + 1
				if not ok then
					sayErr("Fehler: " .. tostring(done))
					done = false
					errors[entity] = (errors[entity] or 0) + 1
				end
				if done or tries[entity] >= MAX_TRIES or (errors[entity] or 0) >= MAX_ERRORS then
					if not done then
						sayErr("Bauwerk " .. key .. " aufgegeben nach " .. tostring(tries[entity]) .. " Versuchen, davon " .. tostring(errors[entity] or 0) .. " Fehler")
					end
					seen[entity] = true
					s.handled[key] = true
					changed = true
				end
			end
		end
	end

	if not firstScanDone then
		firstScanDone = true
		say("erster Durchlauf fertig, " .. tostring(count) .. " Konstruktionen gesehen")
	end

	if firstScanDone then
		local okD, resD = pcall(detectRenames, s)
		if not okD then
			sayErr("Fehler Namenserkennung: " .. tostring(resD))
		elseif resD then
			changed = true
		end
		local okW, resW = pcall(watchNames, s)
		if not okW then
			sayErr("Fehler Namensschutz: " .. tostring(resW))
		elseif resW then
			changed = true
		end
		if processAnswer(s) then
			changed = true
		end
		local okO, resO = pcall(offerCapital, s)
		if not okO then
			sayErr("Fehler Hauptstadt: " .. tostring(resO))
		elseif resO then
			changed = true
		end
		local okL, resL = pcall(syncLines, s)
		if not okL then
			sayErr("Fehler Linien: " .. tostring(resL))
		elseif resL then
			changed = true
		end
		local okH, resH = pcall(syncHeadquarters, s)
		if not okH then
			sayErr("Fehler Hauptquartier: " .. tostring(resH))
		elseif resH then
			changed = true
		end
		local okA, resA = pcall(applyRegions, s)
		if not okA then
			sayErr("Fehler Regionsnamen: " .. tostring(resA))
			if s.regional ~= nil then
				s.regional.nextIndex = (s.regional.nextIndex or 1) + 1
			end
			changed = true
		elseif resA then
			changed = true
		end
	end

	if changed then
		state:set(s)
	end
end

local function update(_userParams, state, _dt)
	pcall(function() state:subscribeToEvent("Antwort") end)
	local time = api.engine.getComponent(api.engine.util.getWorld(), ct().GAME_TIME)
	if time == nil then
		return
	end
	if lastTick ~= nil and time.tickCount - lastTick < SCAN_TICKS then
		return
	end
	lastTick = time.tickCount
	currentTick = time.tickCount
	local ok, err = pcall(scan, state)
	if not ok then
		sayErr("Fehler im Scan: " .. tostring(err))
	end
end

local function handleEvent(_userParams, state, _src, id, name, param)
	if id == "Staedtenamen" then say("Ereignis empfangen " .. tostring(id) .. "/" .. tostring(name)) end
	if id ~= "Staedtenamen" or name ~= "Antwort" then
		return
	end
	local s = state:get() or {}
	local choice = 0
	if param ~= nil and param.choice ~= nil then
		choice = param.choice
	end
	s.answer = { choice = choice }
	state:set(s)
	say("Ereignis Antwort " .. tostring(choice))
end

function data()
	return {
		update = update,
		handleEvent = handleEvent,
	}
end
