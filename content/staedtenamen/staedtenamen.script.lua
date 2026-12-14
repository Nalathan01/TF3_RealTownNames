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

local VERSION = "3.0.0"
local announced = false
local firstScanDone = false

local function say(text)
	pcall(function() log.warning("[Staedtenamen] " .. text) end)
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

local function nameOf(entity)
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

local function rename(entity, name, retried)
	api.cmd.sendCommand(api.cmd.makeEntitySetNameCmd(entity, name))
	local expected = name
	if retried then
		expected = name .. SUFFIX
	end
	lastExpected[entity] = expected
	pending[#pending + 1] = { entity = entity, name = name, expected = expected, checks = 0, retried = retried }
	say("Umbenennen gesendet " .. tostring(entity) .. " -> " .. name)
end

local function checkOne(p)
	local now = nameOf(p.entity)
	if lastExpected[p.entity] ~= p.expected then
		say("ueberholt " .. tostring(p.entity) .. ": " .. p.expected .. " wurde danach erneut umbenannt, ist " .. tostring(now))
		return
	end
	say("geprueft " .. tostring(p.entity) .. ": soll " .. p.expected .. ", ist " .. tostring(now) .. " -> " .. tostring(now == p.expected) .. ", Wiederholung " .. tostring(p.retried == true) .. ", Wiederholungen gesamt " .. tostring(retryCount))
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

local function renameFollowers(town, oldName, newName)
	if oldName == nil or string.len(oldName) < 3 or oldName == newName then
		return
	end
	local targets = {}
	local function add(entity)
		if entity ~= nil then
			targets[entity] = true
		end
	end

	local okSt, stationMap = pcall(api.engine.system.stationSystem.getTown2StationsMap)
	if okSt and stationMap ~= nil and stationMap[town] ~= nil then
		for _, station in ipairs(stationMap[town]) do
			add(station)
		end
	end

	local okCo, constructions = pcall(api.engine.system.streetConnectorSystem.getTownClosestConstructions, town)
	if okCo and constructions ~= nil then
		for _, con in ipairs(constructions) do
			local comp = api.engine.getComponent(con, ct().CONSTRUCTION)
			if comp ~= nil then
				local conName = nameOf(con)
				if conName ~= nil and string.find(conName, oldName, 1, true) ~= nil then
					say("Bauwerk im Umfeld " .. tostring(con) .. " " .. tostring(comp.fileName) .. " heisst " .. conName)
					add(con)
				end
				for _, list in ipairs({ comp.industries or {}, comp.depots or {}, comp.stations or {} }) do
					for _, entity in ipairs(list) do
						add(entity)
					end
				end
			end
		end
	end

	for _, con in ipairs(api.engine.getEntitiesWithComponent(ct().CONSTRUCTION)) do
		local comp = api.engine.getComponent(con, ct().CONSTRUCTION)
		if comp ~= nil and string.find(string.lower(tostring(comp.fileName)), "landmarks/hq/", 1, true) ~= nil then
			local okT, closest = pcall(api.engine.system.streetConnectorSystem.getConstructionClosestTown, con)
			if okT and closest == town then add(con) end
		end
	end

	local okLn, lines = pcall(api.engine.system.lineSystem.getLines)
	if okLn and lines ~= nil then
		for _, line in ipairs(lines) do
			add(line)
		end
	else
		say("Linien nicht lesbar: " .. tostring(lines))
	end

	for entity in pairs(targets) do
		local current = nameOf(entity)
		if current ~= nil then
			local changed = replaceName(current, oldName, newName)
			if changed ~= nil and changed ~= current then
				say("Umfeld " .. tostring(entity) .. ": " .. current .. " -> " .. changed)
				rename(entity, changed)
			end
		end
	end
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

	if s.towns[townKey] ~= nil and s.towns[townKey] ~= rule.name then
		say("Stadt schon mit " .. s.towns[townKey] .. " belegt, uebersprungen")
		return true
	end
	if oldName == rule.name then
		s.towns[townKey] = rule.name
		return true
	end

	local other = findOtherTown(town, rule.name)
	if other ~= nil and s.towns[tostring(other)] ~= nil then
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
	say("Regionsmodule nicht ladbar: " .. tostring(r) .. " / " .. tostring(n))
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

local poolCache = nil

local function loadPools()
	if poolCache == nil then
		local pools, sources, raws, big = namen.load(say)
		local counts = {}
		for _, land in ipairs(regionen.LANDS) do
			counts[#counts + 1] = land .. "=" .. tostring(#pools[land]) .. "/" .. tostring(sources[land])
		end
		say("Namenslisten: " .. table.concat(counts, " "))
		poolCache = { pools = pools, raws = raws, big = big }
	end
	return poolCache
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

local function buildQuestion(s, town, key, newName)
	if not loadModules() then
		return
	end
	local cache = loadPools()
	local found = regionen.candidates(newName, cache.raws)
	local options = {}
	local origin = "name"
	if #found == 0 then
		origin = "ort"
		local towns = gatherTowns()
		local extent = mapExtent(towns)
		local project = regionen.projector(extent)
		for _, t in ipairs(towns) do
			if t.key == key then
				local lon, lat = project(t.x, t.y)
				found = { regionen.landAt(lon, lat) }
			end
		end
	end
	if #found == 1 then
		options[1] = { land = found[1], mode = "karte", label = regionen.LAND_NAMES[found[1]] }
		options[2] = { land = found[1], mode = "nur", label = "Nur " .. regionen.LAND_NAMES[found[1]] }
		options[3] = { land = found[1], mode = "karte", big = true, label = "Nur Kreisstädte" }
	else
		for i, land in ipairs(found) do
			if i <= 4 then
				options[#options + 1] = { land = land, mode = "karte", label = regionen.LAND_NAMES[land] }
			end
		end
	end
	if #options == 0 then
		say("Keine Region fuer " .. newName .. " ableitbar, keine Frage")
		return
	end
	local labels = {}
	for _, o in ipairs(options) do
		labels[#labels + 1] = o.mode .. ":" .. o.land
	end
	say("Frage fuer Stadt " .. key .. " (" .. newName .. "), Herkunft " .. origin .. ", Optionen " .. table.concat(labels, ", "))
	s.question = { key = key, id = town, name = newName, options = options }
end

local function onUserRename(s, town, key, oldName, newName)
	say("Spieler benennt Stadt " .. key .. " um: " .. tostring(oldName) .. " -> " .. newName)
	s.fixed[key] = true
	renameFollowers(town, oldName, newName)
	if s.declined or s.regionStarted then
		say("Keine neue Frage (declined " .. tostring(s.declined == true) .. ", gestartet " .. tostring(s.regionStarted == true) .. ")")
		return
	end
	buildQuestion(s, town, key, newName)
end

local function detectRenames(s)
	local dirty = false
	for _, town in ipairs(api.engine.getEntitiesWithComponent(ct().TOWN)) do
		local key = tostring(town)
		local now = nameOf(town)
		if now ~= nil then
			local prev = knownNames[key]
			if prev == nil then
				knownNames[key] = now
			elseif prev ~= now then
				knownNames[key] = now
				if lastExpected[town] == now then
					say("Stadt " .. key .. ": eigene Umbenennung bestaetigt " .. now)
				else
					onUserRename(s, town, key, prev, now)
					dirty = true
				end
			end
		end
	end
	return dirty
end

local function capitalKey()
	local ok, key = pcall(function()
		local pl = api.engine.getComponent(api.engine.util.getPlayer(), ct().PLAYER)
		if pl ~= nil and pl.headquarters ~= nil and pl.headquarters >= 0 then
			local town = api.engine.system.streetConnectorSystem.getConstructionClosestTown(pl.headquarters)
			if town ~= nil and town >= 0 and api.engine.getComponent(town, ct().TOWN) ~= nil then
				return tostring(town)
			end
		end
		return nil
	end)
	if ok then return key end
	return nil
end

local function startRegions(s, q, option)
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

	local cache = loadPools()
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

	local lon, lat, geoSource = regionen.anchorGeo(q.name, option.land)
	say(string.format("Anker Stadt %s (%s) liegt bei lon %.2f lat %.2f (%s), Modus %s, Region %s", q.key, q.name, lon, lat, geoSource, option.mode, option.land))

	local capKey = capitalKey()
	local anchorKey = capKey or q.key
	say("Anker Hauptstadt " .. tostring(capKey) .. ", Frage kam von Stadt " .. q.key .. ", genommen " .. anchorKey)
	if anchorKey ~= q.key then
		s.fixed[q.key] = true
	end
	local pools = cache.pools
	local opts = { anchorKey = anchorKey, anchorLon = lon, anchorLat = lat, fixed = s.fixed }
	if option.big then
		pools = {}
		for _, land in ipairs(regionen.LANDS) do
			local merged = {}
			local inBig = {}
			local bigList = regionen.shuffled(cache.big[land] or {}, 11)
			for _, n in ipairs(bigList) do merged[#merged + 1] = n inBig[n] = true end
			local fill = {}
			for _, n in ipairs(cache.pools[land] or {}) do if not inBig[n] then fill[#fill + 1] = n end end
			for _, n in ipairs(regionen.shuffled(fill, 12)) do merged[#merged + 1] = n end
			pools[land] = merged
		end
		opts.ordered = true
		say("Modus Kreisstaedte: je Land zuerst die Staedteliste, danach Auffuellen aus der Namensliste")
	end
	if option.mode == "nur" then
		opts.single = option.land
	end
	local plan, info = regionen.plan(towns, extent, pools, excluded, 1926, opts)
	local perLand = {}
	for _, land in ipairs(regionen.LANDS) do
		perLand[#perLand + 1] = land .. "=" .. tostring(info.perLand[land] or 0)
	end
	say("Plan: " .. tostring(#plan) .. " Namen, je Land " .. table.concat(perLand, " ") .. ", Reserve " .. tostring(info.shortages))
	s.regional = { plan = plan, nextIndex = 1 }
	s.regionStarted = true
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
	s.question = nil
	if choice < 1 or q.options[choice] == nil then
		s.declined = true
		say("Antwort Nein, keine weitere Frage")
		return true
	end
	say("Antwort Ja: Option " .. tostring(choice) .. " " .. q.options[choice].mode .. ":" .. q.options[choice].land)
	local ok, err = pcall(startRegions, s, q, q.options[choice])
	if not ok then
		say("Fehler Regionsplan: " .. tostring(err))
	end
	return true
end

local function applyRegions(s)
	local r = s.regional
	if r == nil or r.failed or r.plan == nil or r.nextIndex > #r.plan then
		return false
	end
	local last = math.min(r.nextIndex + REGION_BATCH - 1, #r.plan)
	for i = r.nextIndex, last do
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
				rename(town, entry.name)
				renameFollowers(town, current, entry.name)
			end
		end
	end
	r.nextIndex = last + 1
	if r.nextIndex > #r.plan then
		say("Regionsnamen fertig: " .. tostring(#r.plan) .. " Staedte")
	end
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

local function scan(state)
	if not announced then
		announced = true
		say("version " .. VERSION .. " running")
	end
	verifyPending()
	local s = state:get() or {}
	s.towns = s.towns or {}
	s.handled = s.handled or {}
	s.fixed = s.fixed or {}
	local changed = false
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
					say("Fehler: " .. tostring(done))
					done = false
					errors[entity] = (errors[entity] or 0) + 1
				end
				if done or tries[entity] >= MAX_TRIES or (errors[entity] or 0) >= MAX_ERRORS then
					if not done then
						say("Bauwerk " .. key .. " aufgegeben nach " .. tostring(tries[entity]) .. " Versuchen, davon " .. tostring(errors[entity] or 0) .. " Fehler")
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
			say("Fehler Namenserkennung: " .. tostring(resD))
		elseif resD then
			changed = true
		end
		if processAnswer(s) then
			changed = true
		end
		local okH, resH = pcall(syncHeadquarters, s)
		if not okH then
			say("Fehler Hauptquartier: " .. tostring(resH))
		elseif resH then
			changed = true
		end
		local okA, resA = pcall(applyRegions, s)
		if not okA then
			say("Fehler Regionsnamen: " .. tostring(resA))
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
	local ok, err = pcall(scan, state)
	if not ok then
		say("Fehler im Scan: " .. tostring(err))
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
