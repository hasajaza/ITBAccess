--[[
	F7 says in one sentence whether every part works. Alt and F7 write the
	screen as the mod sees it to the log file, for a bug report.
--]]
local A = ...

local T = {}
A.selftest = T

--[[
	On what kind of screen the game runs. Nothing the mod does depends on it.
	It stands in the log, so that a report tells it, and F7 says the size. The
	size is the one the game draws in, before it or Windows stretches it.
--]]
local DISPLAY = { "fullscreen", "stretched", "large_font", "max_scale", "colorblind" }
local STEADY = 1             -- seconds; while a window is dragged the size changes all the time

local function size()
	if not ScreenSizeX or not ScreenSizeY then return nil end
	return ScreenSizeX(), ScreenSizeY()
end

function T.tick()
	local x, y = size()
	if not x then return end
	if x ~= T.x or y ~= T.y then T.x, T.y, T.since = x, y, A.now() end
	if not T.since or A.now() - T.since < STEADY then return end
	T.since = nil
	local out = { ("%d by %d"):format(x, y) }
	for _, name in ipairs(DISPLAY) do out[#out + 1] = name .. " " .. tostring(A.game.setting(name) or "?") end
	A.log("display: %s", table.concat(out, ", "))
end

function T.run()
	local n, s = A.native, A.scene
	local engine = n.ready and n.speech_state() or nil
	local x, y = size()
	A.speech.answer(A.join {
		A.text("selftest",
			A.speech.engine_name(engine), tostring(n.version or "-"),
			A.text(n.reading and "game_recognised" or "game_not_recognised", tostring(n.game_version or "-")),
			tostring(modApi.version),
			s.raw and #s.raw.windows or 0, s.raw and #s.raw.controls or 0, s.raw and #s.raw.texts or 0),
		x and A.text("selftest_size", x, y) or nil })
end

function T.dump()
	local raw = A.native.reading and A.native.scene(true)
	A.log("---- screen: %s", A.screens.current and A.screens.current.id or "none")
	if raw then
		for i, w in ipairs(raw.windows) do
			A.log("window %d %s, inside %d, open %s", i, w.class, w.parent, tostring(w.open))
		end
		for i, c in ipairs(raw.controls) do
			local w = raw.windows[c.window]
			A.log("control %d %s in %d, offset %x, at %d %d %d %d, focus %s, enabled %s, checked %s, value %s, id %s",
				i, c.class, c.window, w and c.object - w.object or 0, c.x, c.y, c.w, c.h,
				tostring(c.focus), tostring(c.enabled), tostring(c.checked), tostring(c.value), tostring(c.id))
		end
		for i, t in ipairs(raw.texts) do
			local from = {}
			for _, address in ipairs(t.callers) do from[#from + 1] = ("%x"):format(address) end
			A.log("text %d in %d, control %d, %s %s, at %.0f %.0f, size %d, colour %.0f %.0f %.0f, from %s: %s",
				i, t.window, t.control, t.role, tostring(t.button or ""), t.x, t.y, t.size, t.r, t.g, t.b,
				table.concat(from, " "), A.clean(t.s))
		end
	end
	A.log("---- end")
	A.flush_log()
	A.speech.answer(A.text("dumped"))
end
