-- ITB Access - tutorial tips (1.32.0)
--
-- The yellow boxes that appear during a battle ("Time Pods... This Pod
-- contains equipment from the future!") end with "(Click to Dismiss)" and
-- can only be closed with a click, so they were the last thing in a battle
-- that needed the mouse.
--
-- Recognised by Tutorial_Dismiss (text.lua line 243).
--
-- 1.31.0 reads the tip here instead of leaving it to the screen text
-- module. That module reads strings in the order the game DRAWS them, and
-- the 1.30.0 log caught what that sounds like on the Combat Simulation
-- board:
--
--     "VEK SPAWNING | GRID | Ground Tile | No special effect. |
--      This is the Power Grid. Whenever a building is damaged ... |
--      Power Grid"
--
-- - the tip's body arrived before its heading, with the tile tooltip in
-- between, and "(Click to Dismiss)" followed in a burst of its own.
--
-- Every tip is a pair of ids, Tutorial_<name>_Title and
-- Tutorial_<name>_Text (Tutorial_CombatPower_Title "Power Grid" in that
-- same log), so the pair is found by its shape and no tip has to be known
-- in advance. The two ids are marked as already spoken, which makes the
-- screen text module skip them while leaving the rest of the burst - the
-- tile under the cursor, VEK SPAWNING - still audible.
--
-- Where to click: the box moves with whatever it points at, so no fixed
-- position would do. The mod loader can report the rectangle of a
-- tooltip-style box that is currently drawn (sdlext.getShadowSurfaceRect,
-- modui/root.lua 207), and these tips are drawn that way, so the tip is
-- clicked wherever it happens to be. If the rectangle is not available the
-- middle of the tip's own text area is not known, so the mod says so
-- rather than clicking somewhere random on the board, where a stray click
-- could order a mech.
--
-- These tips can be turned off entirely: Options, Tutorial Tips.

ITBTips = {
	active    = false,
	wasActive = false,
	lastTitle = nil,
}

local T = ITBTips

--[[
	2.11.19: THE OTHER KIND OF TUTORIAL WINDOW.

	    "notice that the mod didn't have the option to press on this
	     message to continue, is this the problem?"

	It is. A tip carries Tutorial_Dismiss - "(Click to Dismiss)" - and
	everything below watches for that one string. The MISSION REWARDS
	window has no dismiss line; it has the game's CONTINUE button, which
	his 22:50 probe caught as the only usable button on the whole screen:

	    victory_done label=Button_Victory_Done text="CONTINUE"
	    114 buttons, 114 with a rect, 1 drawn now, 1 of those usable

	So nothing in the mod knew it was there, nothing offered him a way
	past it, and it is modal - his 06:22 log has it still drawn forty
	seconds later, over a map that was taking no hover and no click.

	Its own strings name it. They are read from the game's text rather
	than matched by what they say, so a translated game is the same.
--]]
local BUTTON_WINDOWS = {
	-- heading id -> the game's own button that closes it
	{ ids = { "Tutorial_Rewards", "Tutorial_Rewards_Cores",
	          "Tutorial_Rewards_Power", "Tutorial_Rewards_Reputation",
	          "Tutorial_Rewards_Difficulty" },
	  button = "victory_done", name = "Mission rewards" },
}

-- Which button window is up, if any.
local function buttonWindow()
	if ITBScreenText == nil then return nil end
	for _, w in ipairs(BUTTON_WINDOWS) do
		for _, id in ipairs(w.ids) do
			if ITBScreenText.visible(id) then return w end
		end
	end
	return nil
end
ITBTips.buttonWindow = buttonWindow

local function visible()
	if ITBScreenText == nil then return false end
	if ITBScreenText.visible("Tutorial_Dismiss") then return true end
	return buttonWindow() ~= nil
end

--[[
	The tip's heading and body, found by the shape of their ids.

	Tutorial_Combat_* is left alone: that is the Combat Simulation offer,
	which is a prompt with choices and has its own module.
--]]
local function tipText()
	if ITBScreenText == nil then return nil, nil end

	local titleId
	for _, e in pairs(ITBScreenText.prev) do
		local name = type(e.id) == "string" and e.id:match("^Tutorial_(.+)_Title$")
		if name and name ~= "Combat" then titleId = e.id break end
	end
	if titleId == nil then return nil, nil end

	local textId = titleId:gsub("_Title$", "_Text")
	return titleId, textId
end

--[[
	Read the tip in one piece, and keep the screen text module from
	reading the same strings out of order underneath.
--]]
local function readTip()
	local titleId, textId = tipText()

	local parts = {}
	local title = titleId and ITBScreenText.textFor(titleId)
	local body  = textId  and ITBScreenText.textFor(textId)

	if title then parts[#parts + 1] = title end
	if body then
		-- The game's tip text carries a blank line in the middle.
		parts[#parts + 1] = body:gsub("[\r\n]+", " "):gsub("%s+", " ")
	end

	--[[
		2.11.19: the window with a button reads its own lines, in the
		order they are written down, and is closed with Enter like
		everything else in this mod.
	--]]
	local w = buttonWindow()
	if #parts == 0 and w ~= nil then
		for _, id in ipairs(w.ids) do
			local t = ITBScreenText.textFor(id)
			if type(t) == "string" and t ~= "" and t ~= id then
				parts[#parts + 1] = t:gsub("[\r\n]+", " "):gsub("%s+", " ")
			end
		end
		local region = ITBScreenText.textFor("Tutorial_RegionName")
		if type(region) == "string" and region ~= ""
			and region ~= "Tutorial_RegionName" then
			table.insert(parts, math.min(2, #parts + 1), region)
		end
		parts[#parts + 1] = "Press Enter to continue."
		LOGF("ITB Tips: %s, %d line(s)", w.name, #parts - 1)
		ITBSpeech.say(table.concat(parts, " "), false)
		return
	end

	if #parts == 0 then
		ITBSpeech.say("Tutorial tip. Press Enter to dismiss it.", false)
		LOG("ITB Tips: a tip is showing but neither its heading nor its body was readable")
		return
	end

	parts[#parts + 1] = "Press Enter to dismiss."

	local out = {}
	for i, p in ipairs(parts) do
		if i < #parts and not p:find("[%.%?!:,]$") then p = p .. "." end
		out[#out + 1] = p
	end

	LOGF("ITB Tips: %s", tostring(title))
	ITBSpeech.say(table.concat(out, " "), false)
end

-- The harness reads the same function the window's own hook calls.
ITBTips.readTipForTest = readTip

-- Tell the screen text module these were already said, so its own burst
-- drops them and keeps everything else.
local function claimStrings()
	if ITBScreenText == nil or type(ITBScreenText.lastSaid) ~= "table" then return end
	local titleId, textId = tipText()
	local now = os.clock()
	for _, id in ipairs({ titleId, textId, "Tutorial_Dismiss" }) do
		if id then ITBScreenText.lastSaid[id] = now end
	end

	-- And the window with a button, whose lines readTip says in one go.
	local w = buttonWindow()
	if w ~= nil then
		for _, id in ipairs(w.ids) do ITBScreenText.lastSaid[id] = now end
		ITBScreenText.lastSaid["Tutorial_RegionName"] = now
	end
end

--[[
	Where the tip box is.

	The loader's own getShadowSurfaceRect() was the obvious answer and it
	simply does not work for these: the 1.31.0 log has four attempts, all
	"no shadow rect while a tip was showing", so no click was ever sent -
	the mod was not missing the box, it was never aiming at it.

	The same log shows the box is perfectly visible by another route. The
	game draws the tip's frame as five nine-slice pieces, and the image
	scanner caught every one of them:

	  tooltipshadow_0 at (93,292)  23x24     tooltipshadow_4 at (389,104) 18x19
	  tooltipshadow_1 at (116,292)  1x24     tooltipshadow_3 at (389,123) 18x1
	  tooltipshadow_2 at (389,292) 18x24

	Their bounding box is x 93 to 407, y 104 to 316, which is the tip.
	These five are measured here directly rather than waiting for the
	scanner's sweep to come round to them, so the answer is this frame's.
--]]
local SHADOWS = {
	"img/ui/tooltipshadow_0.png", "img/ui/tooltipshadow_1.png",
	"img/ui/tooltipshadow_2.png", "img/ui/tooltipshadow_3.png",
	"img/ui/tooltipshadow_4.png",
}

local surfaces = nil
local lastBox  = nil

-- Only read inside a draw hook: wasDrawn() is a flag for the frame being
-- drawn and is false everywhere else, including in a key handler.
local function measureBox()
	if surfaces == nil then
		surfaces = {}
		for _, p in ipairs(SHADOWS) do
			pcall(function() surfaces[p] = sdlext.getSurface({ path = p }) end)
		end
	end

	local x0, y0, x1, y1
	for _, p in ipairs(SHADOWS) do
		local srf = surfaces[p]
		if srf then
			local ok, drawn = pcall(function() return srf:wasDrawn() end)
			if ok and drawn then
				local okr, x, y, w, h = pcall(function()
					return srf.x, srf.y, srf:w(), srf:h()
				end)
				if okr and type(x) == "number" and type(y) == "number" then
					w = w or 0
					h = h or 0
					if x0 == nil or x < x0 then x0 = x end
					if y0 == nil or y < y0 then y0 = y end
					if x1 == nil or (x + w) > x1 then x1 = x + w end
					if y1 == nil or (y + h) > y1 then y1 = y + h end
				end
			end
		end
	end

	if x0 and (x1 - x0) > 40 and (y1 - y0) > 40 then
		lastBox = { x = x0, y = y0, w = x1 - x0, h = y1 - y0, at = os.clock() }
	end
end

local function tipRect()
	-- Measured from the tip's own frame on a recent frame.
	if lastBox and (os.clock() - lastBox.at) < 2 then return lastBox end

	-- The loader's version, in case a future build starts answering.
	local ok, x, y, w, h = pcall(function() return sdlext.getShadowSurfaceRect() end)
	if ok and type(x) == "number" and type(w) == "number" and w > 20 and h > 20 then
		return { x = x, y = y, w = w, h = h }
	end
	return nil
end

function ITBTips.dismiss()
	--[[
		2.11.19: a window with a button is closed with its button.

		Nothing is aimed at here. ITBUiButtons reads the rectangle out
		of the game's own Buttons registry, where this one is live and
		usable, so the press lands wherever the game has put it.
	--]]
	local w = buttonWindow()
	if w ~= nil then
		local e = ITBUiButtons and ITBUiButtons.liveByKey
			and ITBUiButtons.liveByKey(w.button)
		if type(e) == "table" then
			LOGF("ITB Tips: %s - pressing the game's own %s at (%d,%d)",
				w.name, w.button, e.cx, e.cy)
			ITBSpeech.say("Continuing", false)
			ITBUiButtons.press(e)
			ITBSpeech.waitUntilGone(function() return not visible() end, 4000,
				function(waited)
					LOGF("ITB Tips: %s closed after %d ms", w.name, waited)
				end,
				function()
					LOGF("ITB Tips: %s is still on screen after its own button",
						w.name)
					ITBSpeech.say("The window is still showing.", false)
				end)
			return
		end

		LOGF("ITB Tips: %s is up but the game has no usable %s rect",
			w.name, w.button)
		ITBSpeech.say("Cannot find the Continue button. Put the cursor on it "
			.. "and press Shift F9.", false)
		return
	end

	local r = tipRect()
	if r == nil then
		ITBSpeech.say("Cannot find the tip box to click. You can switch these tips off "
			.. "in Options, Tutorial Tips.")
		LOG("ITB Tips: no shadow rect while a tip was showing")
		return
	end

	--[[
		Aim at the "(Click to Dismiss)" line, not the middle of the box.

		Found by hand with OCR in the 1.31.0 session: a click at screen
		(370,410) dismisses the Power Grid tip. On that 1920 x 1080 screen
		the game renders at 1280 x 721, so that is render (247,274), and
		inside the measured box (93,104) 314 x 212 it sits at 49% across
		and 80% down - the dismiss line itself, which is the one part of
		the box certain to be clickable.
	--]]
	local point = {
		x = math.floor(r.x + r.w * 0.50 + 0.5),
		y = math.floor(r.y + r.h * 0.80 + 0.5),
	}
	LOGF("ITB Tips: box (%d,%d) %dx%d, clicking the dismiss line at (%d,%d)",
		r.x, r.y, r.w, r.h, point.x, point.y)
	ITBSpeech.click(point.x, point.y)

	-- Patient: the companion can be a second or two behind when speech is
	-- still playing, so a single quick check used to report a failure
	-- before the click had happened at all.
	ITBSpeech.waitUntilGone(function() return not visible() end, 4000,
		function(waited)
			LOGF("ITB Tips: dismissed after %d ms", waited)
			ITBSpeech.say("Dismissed", false)
		end,
		function()
			-- The dismiss line is where a click is known to work on the
			-- Power Grid tip. If some other tip is laid out differently,
			-- the middle of the box is the next thing to try.
			local mid = {
				x = math.floor(r.x + r.w / 2 + 0.5),
				y = math.floor(r.y + r.h / 2 + 0.5),
			}
			LOGF("ITB Tips: (%d,%d) did not dismiss it; trying the middle (%d,%d)",
				point.x, point.y, mid.x, mid.y)
			ITBSpeech.click(mid.x, mid.y)

			ITBSpeech.waitUntilGone(function() return not visible() end, 4000,
				function(waited)
					LOGF("ITB Tips: dismissed from the middle after %d ms", waited)
					ITBSpeech.say("Dismissed", false)
				end,
				function()
					LOGF("ITB Tips: neither (%d,%d) nor (%d,%d) dismissed the tip",
						point.x, point.y, mid.x, mid.y)
					ITBSpeech.say("The tip is still showing. You can switch these off "
						.. "in Options, Tutorial Tips.", false)
				end)
		end)
end

function ITBTips.install()
	modApi.events.onFrameDrawStart:subscribe(function()
		pcall(function()
			T.active = visible()

			-- Measured here because wasDrawn() only answers inside a draw
			-- hook; by the time Enter arrives the frame is long gone.
			if T.active then pcall(measureBox) end

			if T.active and not T.wasActive then
				-- Claimed on the first frame, before the screen text
				-- module flushes its burst a quarter of a second later.
				pcall(claimStrings)
				modApi:scheduleHook(500, function()
					if T.active then pcall(readTip) end
				end)
			end
			T.wasActive = T.active
		end)
	end)

	sdlext.addPreKeyDownHook(function(keycode)
		if not T.active then return false end
		if keycode == SDLKeycodes.RETURN or keycode == SDLKeycodes.RETURN2 then
			pcall(ITBTips.dismiss)
			return true
		end
		return false
	end)

	LOG("ITB Tips: installed")
end

return ITBTips
