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

local VERSION = "2.0.0"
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
				for _, list in ipairs({ comp.industries or {}, comp.depots or {}, comp.stations or {} }) do
					for _, entity in ipairs(list) do
						add(entity)
					end
				end
			end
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
		local w = terrain.size.x * terrain.baseResolution.x
		local h = terrain.size.y * terrain.baseResolution.y
		say("Terrain size " .. tostring(terrain.size.x) .. "x" .. tostring(terrain.size.y) .. " res " .. tostring(terrain.baseResolution.x) .. "/" .. tostring(terrain.baseResolution.y) .. " -> " .. tostring(w) .. "x" .. tostring(h))
		if w > 0 and h > 0 and minX >= -w / 2 and maxX <= w / 2 and minY >= -h / 2 and maxY <= h / 2 then
			return { cx = 0, cy = 0, w = w, h = h }, "terrain"
		end
		say("Staedte liegen ausserhalb der Terrain-Ausdehnung, nutze Staedte-Rahmen")
	end
	return fromTowns, "staedte"
end

local function planRegions(s)
	if not loadModules() then
		s.regional = { failed = true }
		return
	end
	local towns = {}
	for _, town in ipairs(api.engine.getEntitiesWithComponent(ct().TOWN)) do
		local x, y = townPosition(town)
		if x ~= nil then
			towns[#towns + 1] = { key = tostring(town), id = town, x = x, y = y }
		else
			say("Stadt " .. tostring(town) .. " ohne Position, uebersprungen")
		end
	end
	if #towns == 0 then
		say("Keine Staedte mit Position, Regionsnamen warten")
		return
	end

	local extent, extentSource = mapExtent(towns)
	say("Karte " .. extentSource .. " Mitte " .. string.format("%.0f/%.0f", extent.cx, extent.cy) .. " Groesse " .. string.format("%.0f x %.0f", extent.w, extent.h) .. ", " .. tostring(#towns) .. " Staedte")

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

	local pools, sources = namen.load(say)
	local counts = {}
	for _, land in ipairs(regionen.LANDS) do
		counts[#counts + 1] = land .. "=" .. tostring(#pools[land]) .. "/" .. tostring(sources[land])
	end
	say("Namenslisten: " .. table.concat(counts, " "))

	local plan, info = regionen.plan(towns, extent, pools, excluded, 1926)
	local perLand = {}
	for _, land in ipairs(regionen.LANDS) do
		perLand[#perLand + 1] = land .. "=" .. tostring(info.perLand[land] or 0)
	end
	say("Plan: " .. tostring(#plan) .. " Namen, je Land " .. table.concat(perLand, " ") .. ", Reserve " .. tostring(info.shortages) .. ", Anker Stadt " .. tostring(info.anchorKey))

	s.regional = { plan = plan, nextIndex = 1 }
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

local function scan(state)
	if not announced then
		announced = true
		say("version " .. VERSION .. " running")
	end
	verifyPending()
	local s = state:get() or {}
	s.towns = s.towns or {}
	s.handled = s.handled or {}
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
		if s.regional == nil then
			local okP, errP = pcall(planRegions, s)
			if not okP then
				say("Fehler Regionsplan: " .. tostring(errP))
				s.regional = { failed = true }
			end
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

local function handleEvent()
end

function data()
	return {
		update = update,
		handleEvent = handleEvent,
	}
end
