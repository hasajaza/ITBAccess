-- ITB Access - UI probe (0.81.0)
--
-- Groundwork for a generic reader for the game's screens (not the board).
--
-- The game builds its buttons in Lua: scripts/images.lua fills a global
-- Buttons table with 127 entries, each carrying a rect and the text id of
-- its label, for example
--     Buttons["hangar_start"] = Button(Rect2D(...), "Button_Hangar_Start", 18)
-- and the mod loader already trusts those positions, using
-- Buttons["done_testing"].pos to place its own button "maintained by the
-- game itself... whenever the screen is resized" (modui/tests_console.lua).
--
-- If those rects are live and their labels can be tied to the text the
-- game is drawing, then most screens can be read and operated without any
-- per-screen measurement. This module measures how true that is, and
-- changes nothing else.
--
-- Shift F10 reports, for the screen in front of you:
--   * every line of text drawn, with its id
--   * every button whose label is one of those ids, with its live rect
--   * whether that rect looks sane for the current screen size
--   * the ids that match no button
--   * the modal box rect, if a window is open
--
-- The label ids are read from the Button objects if they expose them, and
-- otherwise from images.lua itself, which is a plain file on disk.

ITBUiProbe = {
	labels = nil,     -- Buttons key -> label text id
	source = nil,     -- how those labels were obtained
}

local P = ITBUiProbe

-- ---------------------------------------------------------------- labels

--[[
	Ask a Button object for its label id.

	The constructor takes one, but whether the object keeps it where Lua can
	see it is exactly what this probe is here to find out, so every
	plausible field is tried and whatever works is reported.
--]]
local function labelFromObject(btn)
	if type(btn) ~= "table" and type(btn) ~= "userdata" then return nil end

	for _, field in ipairs({ "text", "label", "title", "id", "name", "tip" }) do
		local ok, v = pcall(function() return btn[field] end)
		if ok and type(v) == "string" and v ~= "" then return v, field end
	end
	return nil
end

--[[
	Read the label ids out of the game's own source file.

	images.lua is a plain script in the game folder, so the mapping from a
	button's key to its label id can be taken from the line that built it.
--]]
local function labelsFromSource()
	local out, count = {}, 0
	local f = io.open("scripts/images.lua", "r")
	if f == nil then return nil, 0 end

	for line in f:lines() do
		local key, rest = line:match('Buttons%s*%[%s*"([^"]+)"%s*%]%s*=%s*Button%s*%((.*)')
		if key and rest then
			-- The label is the first quoted string after the rect.
			local label = rest:match('"([^"]*)"')
			if label and label ~= "" then
				out[key] = label
				count = count + 1
			end
		end
	end
	f:close()

	return out, count
end

function ITBUiProbe.buildLabels()
	if P.labels ~= nil then return end

	local fromSource, n = labelsFromSource()
	if fromSource and n > 0 then
		P.labels, P.source = fromSource, string.format("images.lua (%d labels)", n)
	else
		P.labels, P.source = {}, "not available"
	end
	LOGF("ITB UiProbe: button labels from %s", P.source)
end

-- ----------------------------------------------------------------- probe

local function rectOf(btn)
	local ok, x, y, w, h = pcall(function()
		return btn.pos.x, btn.pos.y, btn.hitstats.w, btn.hitstats.h
	end)
	if ok and type(x) == "number" then return x, y, w, h end
	return nil
end

local function onScreen(x, y, w, h)
	if x == nil then return false end
	if w == nil or w <= 0 or h == nil or h <= 0 then return false end
	return x > -200 and y > -200
		and x < ScreenSizeX() + 200 and y < ScreenSizeY() + 200
end

function ITBUiProbe.report()
	ITBUiProbe.buildLabels()

	local buttons = rawget(_G, "Buttons")
	if type(buttons) ~= "table" then
		ITBSpeech.say("The game's button table is not available")
		LOG("ITB UiProbe: no Buttons table")
		return
	end

	-- What is written on screen right now.
	local drawn = {}
	if ITBScreenText and ITBScreenText.prev then
		for _, e in pairs(ITBScreenText.prev) do
			if type(e.id) == "string" then drawn[e.id] = e.text end
		end
	end

	LOGF("ITB UiProbe: ---- screen %dx%d ----", ScreenSizeX(), ScreenSizeY())

	-- A sample object, to learn what a Button exposes at runtime.
	local sampleKey, sample = next(buttons)
	if sample ~= nil then
		local fields = {}
		local ok = pcall(function()
			for k, v in pairs(sample) do
				fields[#fields + 1] = tostring(k) .. "=" ..
					(type(v) == "table" and "<table>" or type(v))
			end
		end)
		local label, field = labelFromObject(sample)
		LOGF("ITB UiProbe: a Button is a %s; fields %s; label from object: %s%s",
			type(sample),
			ok and (#fields > 0 and table.concat(fields, " ") or "(none listed)") or "(not listable)",
			tostring(label), field and (" via ." .. field) or "")
		LOGF("ITB UiProbe: sample key %s", tostring(sampleKey))
	end

	-- Every button, matched against the text on screen.
	local total, withRect, visible, matched = 0, 0, 0, 0
	local lines = {}

	for key, btn in pairs(buttons) do
		total = total + 1
		local label = labelFromObject(btn) or P.labels[key]
		local x, y, w, h = rectOf(btn)
		if x then withRect = withRect + 1 end

		local isDrawn = label ~= nil and drawn[label] ~= nil
		if isDrawn then
			visible = visible + 1
			if x then matched = matched + 1 end
			lines[#lines + 1] = string.format(
				"%s label=%s text=%q rect=%s%s",
				key, tostring(label), tostring(drawn[label]),
				x and string.format("(%d,%d) %dx%d", x, y, w or 0, h or 0) or "none",
				(x and not onScreen(x, y, w, h)) and " OFF-SCREEN" or "")
		end
	end

	table.sort(lines)
	for _, l in ipairs(lines) do LOGF("ITB UiProbe: %s", l) end

	-- Text that matched no button: static text, or an unlabelled control.
	local unmatched = {}
	for id, text in pairs(drawn) do
		local found = false
		for key, btn in pairs(buttons) do
			local label = labelFromObject(btn) or P.labels[key]
			if label == id then found = true break end
		end
		if not found then unmatched[#unmatched + 1] = id .. "=" .. tostring(text) end
	end
	table.sort(unmatched)
	LOGF("ITB UiProbe: text with no button: %s",
		table.concat(unmatched, " | "):sub(1, 900))

	-- The modal box, when one is open.
	local ok, wx, wy, ww, wh = pcall(function() return sdlext.getShadowSurfaceRect() end)
	if ok and type(wx) == "number" then
		LOGF("ITB UiProbe: modal box (%d,%d) %dx%d", wx, wy, ww, wh)
	else
		LOG("ITB UiProbe: no modal box drawn")
	end

	--[[
		2.10.83: LOCATION AND BOXES TOO, WHICH IS WHERE THE ANSWERS ARE.

		    "tell me where the mod is guessing untill now"
		    "so how to start ?"

		Twenty-four of the mod's thirty-two stops are aimed at a number
		read off a screenshot, with nothing to check them against. That
		is the class that produced the weapon-power saga, where the aim
		and the check came from one measurement and agreed with each
		other for four builds.

		They do not all have to stay that way. images.lua declares a
		great deal of this screen itself, computed at run time from the
		real screen size:

		    Buttons["upgrade_health"]  = Button(Rect2D(health_loc,
		                                        Point(122, 32)))
		    Buttons["upgrade_move"]    = ...
		    Location["upgrade_skillbutton0"]  the first weapon
		    Location["upgrade_skillbutton1"]  the second
		    Location["upgrade_skillbutton2"]  the pilot portrait
		    Location["upgrade_upgrade_0"]     an upgrade row
		    Location["upgrade_upgrade_1"]     the one below it

		This probe has only ever read Buttons, so none of that has been
		visible. It reads all three tables now, with their live values,
		which is the measurement needed to re-aim a stop at something
		the game says rather than something I remember seeing.

		It reports; it changes no aim. Which stop matches which entry is
		decided from a log, against the mod's own numbers, and only
		then.
	--]]
	for _, which in ipairs({ "Location", "Boxes" }) do
		local t = rawget(_G, which)
		if type(t) ~= "table" then
			LOGF("ITB UiProbe: no %s table on this install", which)
		else
			local lines, n = {}, 0
			for key, v in pairs(t) do
				local bit = nil
				pcall(function()
					if v.x ~= nil and v.y ~= nil then
						local w = (type(v.w) == "function") and v:w() or v.w
						local h = (type(v.h) == "function") and v:h() or v.h
						if w ~= nil and h ~= nil then
							bit = string.format("%s (%d,%d) %sx%s", key,
								v.x, v.y, tostring(w), tostring(h))
						else
							bit = string.format("%s (%d,%d)", key, v.x, v.y)
						end
					end
				end)
				if bit ~= nil then n = n + 1 lines[#lines + 1] = bit end
			end
			table.sort(lines)
			LOGF("ITB UiProbe: %d %s entr(ies) with a position: %s",
				n, which, table.concat(lines, " | "))
		end
	end

	--[[
		And the stops the mod is aiming, so a log carries both sides of
		the comparison and neither has to be remembered.
	--]]
	for _, mod in ipairs({ "ITBMechScreen", "ITBStore" }) do
		local m = rawget(_G, mod)
		local f = (type(m) == "table") and m.stopPoints or nil
		if type(f) == "function" then
			local ok, list = pcall(f)
			if ok and type(list) == "table" then
				local bits = {}
				for _, e in ipairs(list) do
					bits[#bits + 1] = string.format("%s (%d,%d)%s",
						e.name, e.sx, e.sy, e.measured and "" or " *")
				end
				LOGF("ITB UiProbe: %s aims at %d stop(s), * = from a "
					.. "screenshot alone: %s", mod, #bits,
					table.concat(bits, " | "))
			end
		end
	end

	LOGF("ITB UiProbe: %d buttons, %d with a rect, %d drawn now, %d of those usable",
		total, withRect, visible, matched)
	LOG("ITB UiProbe: ---- end ----")

	ITBSpeech.sayf("%d buttons on this screen, %d with positions. Written to the log.",
		visible, matched)
end

function ITBUiProbe.install()
	ITBUiProbe.buildLabels()
	LOG("ITB UiProbe: installed")
end

return ITBUiProbe
