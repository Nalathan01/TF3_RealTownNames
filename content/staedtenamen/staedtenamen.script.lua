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

local VERSION = "1.0.5"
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

local function rename(entity, name, retried)
	api.cmd.sendCommand(api.cmd.makeEntitySetNameCmd(entity, name))
	local expected = name
	if retried then
		expected = name .. SUFFIX
	end
	pending[#pending + 1] = { entity = entity, name = name, expected = expected, checks = 0, retried = retried }
	say("Umbenennen gesendet " .. tostring(entity) .. " -> " .. name)
end

local function verifyPending()
	local keep = {}
	for _, p in ipairs(pending) do
		p.checks = p.checks + 1
		if p.checks >= 2 then
			local now = nameOf(p.entity)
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
		else
			keep[#keep + 1] = p
		end
	end
	pending = keep
end

local function replaceName(text, old, new)
	local from, to = string.find(text, old, 1, true)
	if from == nil then
		return nil
	end
	return string.sub(text, 1, from - 1) .. new .. string.sub(text, to + 1)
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
