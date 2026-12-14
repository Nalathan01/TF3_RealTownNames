local ssu = require "::/gui/main/stylesheetutil.lua"

function data()
	local result = { }

	local a = ssu.makeAdder(result)

	a("Window#nalathanStaedtenamenWindow", {
		minSize = { 460, -1 },
		anchorPoint = { 0.5, 0.5 },
		gravity = { 0.5, 0.5 },
	})

	a("Window#nalathanStaedtenamenWindow Window::Content", {
		padding = { 12, 14, 16, 14 },
	})

	a("Window#nalathanStaedtenamenWindow TextView", {
		maxSize = { 430, -1 },
		textAutoWrap = true,
	})

	a("Window#nalathanStaedtenamenWindow BoxLayout", {
		innerSpacing = { 10, 10 },
	})

	a("Window#nalathanStaedtenamenWindow Button", {
		padding = { 6, 12, 6, 12 },
	})

	return result
end
