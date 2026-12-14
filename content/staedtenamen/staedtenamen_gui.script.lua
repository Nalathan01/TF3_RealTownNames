local react = ug_require "::/gui/main/react.lua"
local builtin = ug_require "::/gui/main/builtin.lua"
local engine_react_util = ug_require "::/gui/main/engine_react_util.tl"
local game_react_globals = ug_require "::/gui/main/game_react_globals.tl"
local main_mod_button_area = ug_require "::/gui/main/main_mod_button_area.tl"

local SCRIPT_NAMES = { "nalathan_staedtenamen::/staedtenamen/staedtenamen.gs", "::/staedtenamen/staedtenamen.gs" }

local shownLogged = false
local neverChecked = false

local DEBUG = false
local function guiLog(text)
	if DEBUG then pcall(function() log.warning("[Staedtenamen] " .. text) end) end
end
local function guiErr(text)
	pcall(function() (log.error or log.warning)("[Staedtenamen] " .. text) end)
end

local function sendAnswer(choice)
	guiLog("Klick Antwort " .. tostring(choice))
	api.cmd.sendCommand(api.cmd.makeScriptingSendEventCmd("", "Staedtenamen", "Antwort", { choice = choice }))
end

local function readQuestion()
	for __, scriptName in ipairs(SCRIPT_NAMES) do
		local ok, result = pcall(function()
			local entity = api.engine.system.gameScriptSystem.getEntityForGameScript(scriptName)
			local gameScript = api.engine.getComponent(entity, api.type.ComponentType.GAME_SCRIPT)
			return gameScript.state
		end)
		if ok and type(result) == "table" then
			if result.question ~= nil and not shownLogged then
				shownLogged = true
				guiLog("Frage im Fenster gelesen")
			end
			return { question = result.question }
		end
	end
	return { question = nil }
end

local QuestionWindow

local function closeWindow()
	local windowApi = game_react_globals.getDefaultWindowApi()
	if windowApi then
		windowApi.removeAllWindows(QuestionWindow)
	end
end

local function answer(choice)
	local ok, err = pcall(sendAnswer, choice)
	if not ok then guiErr("Senden fehlgeschlagen: " .. tostring(err)) end
	closeWindow()
end

local answered = false

local function laterChoice()
	if neverChecked then
		return 3
	end
	return 2
end

QuestionWindow = react.RegisterWrapperRecipe("NalathanStaedtenamenWindow", builtin.Window, function(_params)
	local status = engine_react_util.useStepState(readQuestion)
	local q = status:old().question

	local rows = {
		builtin.TextView{ meta = { class = "font-scale-body" }, text = _("STAEDTE_TEXT") },
	}
	if q ~= nil then
		rows[#rows + 1] = builtin.CheckBox{
			initialValue = neverChecked and 1 or 0,
			label = _("STAEDTE_NIE"),
			onValueChange = function(v)
				neverChecked = (v == 1)
			end,
		}
		rows[#rows + 1] = builtin.BoxLayout{
			orientation = builtin.type.Orientation.Horizontal,
			children = {
				builtin.Button{
					meta = { class = "primary" },
					content = builtin.TextView{ meta = { class = "font-scale-body" }, text = _("STAEDTE_KNOPF") },
					onClick = function()
						answered = true
						answer(1)
					end,
				},
				builtin.Button{
					content = builtin.TextView{ meta = { class = "font-scale-body" }, text = _("STAEDTE_SPAETER") },
					onClick = function()
						answered = true
						answer(laterChoice())
					end,
				},
			},
		}
	end

	return builtin.Window{
		title = _("STAEDTE_TITEL"),
		closable = true,
		movable = true,
		initialX = 0.5,
		initialY = 0.5,
		alwaysOnTop = true,
		id = "nalathanStaedtenamenWindow",
		onClose = function()
			if not answered then
				answered = true
				pcall(sendAnswer, laterChoice())
			end
			closeWindow()
		end,
		content = builtin.BoxLayout{
			orientation = builtin.type.Orientation.Vertical,
			children = rows,
		},
	}
end)

local function openWindow()
	local windowApi = game_react_globals.getDefaultWindowApi()
	if windowApi then
		answered = false
		neverChecked = false
		windowApi.removeAllWindows(QuestionWindow)
		windowApi.addSingletonWindow(QuestionWindow, {})
	end
end

local function stepQuestion(old)
	local result = readQuestion()
	if old == nil then return result end
	result.shown = old.shown
	local q = result.question
	if q ~= nil then
		local token = tostring(q.token)
		if result.shown ~= token then
			local ok, err = pcall(openWindow)
			if ok then
				result.shown = token
				guiLog("Hinweis geoeffnet")
			else
				guiErr("Fenster oeffnen fehlgeschlagen: " .. tostring(err))
			end
		end
	else
		if old.question ~= nil then
			pcall(closeWindow)
		end
		result.shown = nil
	end
	return result
end

local StaedtenamenPlugin = react.RegisterPluginRecipe(main_mod_button_area.MainModButtonAreaExtension, "NalathanStaedtenamenPlugin", function()
	engine_react_util.useStepState(stepQuestion)
	return builtin.BoxLayout{
		orientation = builtin.type.Orientation.Vertical,
		children = {},
	}
end)

function data()
	return {
		StaedtenamenPlugin = StaedtenamenPlugin,
	}
end
