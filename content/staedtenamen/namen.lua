local regionen = require "nalathan_staedtenamen::/staedtenamen/regionen.lua"

local M = {}

local FILES = {
	sh = "germany_sh", hh = "germany_hh", hb = "germany_hb", mv = "germany_mv", ni = "germany_ni", be = "germany_be",
	bb = "germany_bb", st = "germany_st", nw = "germany_nw", he = "germany_he", rp = "germany_rp", sl = "germany_sl",
	bw = "germany_bw", by = "germany_by", sn = "germany_sn", th = "germany_th",
}

local EXTRA = { by = { "germany_franken" } }

local function readList(file)
	local ok, list = pcall(require, "revyn112_towns_de::/names/" .. file .. "/de/towns.lua")
	if ok and type(list) == "table" and #list > 0 then
		return list
	end
	return nil, tostring(list)
end

function M.load(say)
	local okErsatz, ersatz = pcall(require, "nalathan_staedtenamen::/staedtenamen/namen_ersatz.lua")
	if not okErsatz then
		ersatz = {}
		say("Ersatzlisten nicht lesbar: " .. tostring(ersatz))
	end
	local pools = {}
	local sources = {}
	local raws = {}
	local big = {}
	for _, land in ipairs(regionen.LANDS) do
		big[land] = regionen.cleanNames(ersatz[land] or {})
	end
	for _, land in ipairs(regionen.LANDS) do
		local merged = {}
		local list, err = readList(FILES[land])
		if list ~= nil then
			for _, n in ipairs(list) do
				merged[#merged + 1] = n
			end
			for _, extra in ipairs(EXTRA[land] or {}) do
				local more = readList(extra)
				if more ~= nil then
					for _, n in ipairs(more) do
						merged[#merged + 1] = n
					end
				end
			end
			sources[land] = "mod"
		else
			for _, n in ipairs(ersatz[land] or {}) do
				merged[#merged + 1] = n
			end
			sources[land] = "ersatz"
			say("Namensliste " .. land .. " nicht lesbar (" .. tostring(err) .. "), Ersatz mit " .. tostring(#merged))
		end
		raws[land] = merged
		pools[land] = regionen.cleanNames(merged)
	end
	return pools, sources, raws, big
end

return M
