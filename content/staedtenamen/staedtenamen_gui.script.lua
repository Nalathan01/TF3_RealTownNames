local react = ug_require "::/gui/main/react.lua"
local builtin = ug_require "::/gui/main/builtin.lua"
local engine_react_util = ug_require "::/gui/main/engine_react_util.tl"
local game_bar_widgets = ug_require "::/gui/game_bar/game_bar_widgets.tl"

local SCRIPT_NAMES = { "nalathan_staedtenamen::/staedtenamen/staedtenamen.gs", "::/staedtenamen/staedtenamen.gs" }

local function sendAnswer(choice)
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
			return { question = result.question }
		end
	end
	return { question = nil }
end

local StaedtenamenPlugin = react.RegisterPluginRecipe(game_bar_widgets.GameBarInfoDisplayExtension, "NalathanStaedtenamenPlugin", function()
	local status = engine_react_util.useStepState(readQuestion)
	local q = status:old().question

	local children = {}
	if q ~= nil and q.options ~= nil then
		children[#children + 1] = builtin.TextView{
			meta = { class = "font-scale-body" },
			text = string.format(_("STAEDTE_FRAGE"), tostring(q.name)),
		}
		for index, option in ipairs(q.options) do
			children[#children + 1] = builtin.Button{
				meta = { class = "primary" },
				content = builtin.TextView{ meta = { class = "font-scale-body" }, text = tostring(option.label) },
				onClick = function()
					sendAnswer(index)
				end,
			}
		end
		children[#children + 1] = builtin.Button{
			meta = { class = "secondary" },
			content = builtin.TextView{ meta = { class = "font-scale-body" }, text = _("STAEDTE_NEIN") },
			onClick = function()
				sendAnswer(0)
			end,
		}
	end

	return builtin.BoxLayout{
		orientation = builtin.type.Orientation.Horizontal,
		children = children,
	}
end)

function data()
	return {
		StaedtenamenPlugin = StaedtenamenPlugin,
	}
end
