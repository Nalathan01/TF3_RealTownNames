local ssu = require "::/gui/main/stylesheetutil.lua"

function data()
	local result = { }

	local a = ssu.makeAdder(result)

	a("R::NalathanStaedtenamenPlugin", {
		gravity = { 0.5, 0.5 },
	})

	a("R::NalathanStaedtenamenPlugin Button", {
		gravity = { 0, 0.5 },
		padding = { 1, 10, 1, 10 },
	})

	a("R::NalathanStaedtenamenPlugin TextView", {
		gravity = { 0, 0.5 },
		padding = { 0, 8, 0, 8 },
	})

	return result
end
