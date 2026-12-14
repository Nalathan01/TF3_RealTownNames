local react = ug_require "::/gui/main/react.lua"
local builtin = ug_require "::/gui/main/builtin.lua"
local engine_react_util = ug_require "::/gui/main/engine_react_util.tl"
local game_react_globals = ug_require "::/gui/main/game_react_globals.tl"
local main_mod_button_area = ug_require "::/gui/main/main_mod_button_area.tl"

local SCRIPT_NAMES = { "nalathan_staedtenamen::/staedtenamen/staedtenamen.gs", "::/staedtenamen/staedtenamen.gs" }

local shownFor = nil
local shownLogged = false

local function guiLog(text)
	pcall(function() log.warning("[Staedtenamen] " .. text) end)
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
	if not ok then guiLog("Senden fehlgeschlagen: " .. tostring(err)) end
	closeWindow()
end

local answered = false

QuestionWindow = react.RegisterWrapperRecipe("NalathanStaedtenamenWindow", builtin.Window, function(_params)
	local status = engine_react_util.useStepState(readQuestion)
	local q = status:old().question

	local rows = {}
	if q ~= nil then
		rows[#rows + 1] = builtin.Button{
			meta = { class = "primary" },
			content = builtin.TextView{ meta = { class = "font-scale-body" }, text = _("STAEDTE_KNOPF") },
			onClick = function()
				answered = true
				answer(1)
			end,
		}
	end

	return builtin.Window{
		title = _("STAEDTE_TITEL"),
		closable = true,
		movable = true,
		initialX = 0.5,
		initialY = 0.2,
		alwaysOnTop = true,
		id = "nalathanStaedtenamenWindow",
		onClose = function()
			if not answered then
				answered = true
				pcall(sendAnswer, 0)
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
		windowApi.removeAllWindows(QuestionWindow)
		windowApi.addSingletonWindow(QuestionWindow, {})
	end
end

local StaedtenamenPlugin = react.RegisterPluginRecipe(main_mod_button_area.MainModButtonAreaExtension, "NalathanStaedtenamenPlugin", function()
	local status = engine_react_util.useStepState(readQuestion)
	local q = status:old().question

	local children = {}
	if q ~= nil then
		local token = tostring(q.token)
		if shownFor ~= token then
			shownFor = token
			if not q.dismissed then
				pcall(openWindow)
			end
		end
		children[#children + 1] = builtin.Button{
			meta = { tooltip = _("STAEDTE_TITEL") },
			content = builtin.TextView{ meta = { class = "font-scale-body" }, text = _("STAEDTE_TITEL") },
			onClick = function()
				pcall(openWindow)
			end,
		}
	else
		shownFor = nil
	end

	return builtin.BoxLayout{
		orientation = builtin.type.Orientation.Vertical,
		children = children,
	}
end)

function data()
	return {
		StaedtenamenPlugin = StaedtenamenPlugin,
	}
end
