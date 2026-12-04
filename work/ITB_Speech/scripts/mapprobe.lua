-- ITB Access - does the island map answer the keyboard? (2.11.52)
--
--     "general assessment, I am happy with the mod except one screen
--      whihc is the regions map screen, give me alternative methods we
--      can use to improve this screen"
--
-- The regions map is the one screen the mod does not READ so much as
-- OPERATE. To learn anything about a region it moves the pointer onto
-- it, waits for the panel to draw, and harvests the text three times
-- over 1.1 seconds. Eight regions, measured coordinates, a second each.
--
-- THE QUESTION THIS MODULE ASKS. If the game moves the selection
-- itself, none of that is needed: the mod sends the game's own
-- navigation and reads whichever region the game has highlighted.
--
--     "why don't you keep the game mecanics control the game and you
--      make the mod just report the screen?"
--
-- which is the rule, and this would be it exactly. The game has
-- IsGamepad() among its globals, so navigation of some kind exists
-- somewhere; whether the strategy map takes it is not something any
-- log so far can answer.
--
-- So this asks. It is PASSIVE: it never speaks, never presses anything,
-- and always lets the key through to the game and to every other hook.
-- All it does is write down what changed in the moments after a press.
--
-- WHAT COUNTS AS AN ANSWER. Three things are sampled before and after:
--
--   * the GetText ids on screen - a region panel appearing, or its
--     name changing, is the clearest possible yes
--   * the images the game drew - a highlight moving shows here even if
--     no text changes
--   * the pointer, from the companion's own log of where it last was,
--     so a change the MOD caused is not read as one the game made
--
-- If a key moves the selection, the line for it will say so. If every
-- key changes nothing, that is an answer too, and the map stays on the
-- route it has.

ITBMapProbe = {
	active    = false,
	armed     = false,
	presses   = 0,
	--[[
		2.11.54: while this is on, islandmap's own key hook stands
		aside and the arrows reach the game untouched. Off by
		default; Shift F2 toggles it. See ITBMapProbe.toggle.
	--]]
	observing = false,
}

local P = ITBMapProbe

-- At most this many presses are written down per visit to the map.
-- A probe that fills the log is a probe that gets switched off.
local MAX_PRESSES = 40

local function onMap()
	local ok, v = pcall(function()
		return ITBIslandMap ~= nil and ITBIslandMap.isActive ~= nil
			and ITBIslandMap.isActive() == true
	end)
	if ok and v == true then return true end
	-- isActive stands down for panels; the game's own state is the
	-- wider test, so the probe keeps working behind a briefing.
	local ok2, st = pcall(function() return GAME and GAME.currentGameState end)
	return ok2 and tostring(st) == "Island"
end

--[[
	The ids the game fetched on the last frame, as one sorted string.
	Comparing two of these says whether the screen's TEXT moved.
--]]
local function textNow()
	local ids = {}
	pcall(function()
		for _, e in pairs(ITBScreenText.prev or {}) do
			if type(e.id) == "string" then ids[#ids + 1] = e.id end
		end
	end)
	table.sort(ids)
	return table.concat(ids, " ")
end

--[[
	What is drawn, as one sorted string. A highlight moving from one
	region to another changes this even when no word changes.
--]]
--[[
	2.11.53: A WIDE WINDOW, OR THE BACKGROUND LOOKS LIKE NEWS.

	At half a second his 15:25 log reported the water, the island
	shapes and the options cog as "art gained" on press after press:

	    5. page up -> art gained [island1x_0.png@588,315
	       island1x_1.png@672,455 island1x_2.png@821,396 ...]
	    8. page down -> art gained [waterbg.png@0,-180
	       watertile.png@0,0 options.png@27,17]

	None of that moved. uiscan keeps the last moment each image was
	drawn, so a half-second window is narrow enough that an image the
	game redraws less often than every frame falls out of it and
	comes back - and a press that happened to straddle that looked
	like a change. Two seconds holds everything a static screen draws,
	so what is left is what actually appeared.
--]]
local ART_WINDOW = 2.0

local function artNow()
	local paths = {}
	pcall(function()
		if ITBUiScan == nil or ITBUiScan.drawn == nil then return end
		for _, e in ipairs(ITBUiScan.drawn(ART_WINDOW) or {}) do
			paths[#paths + 1] = string.format("%s@%d,%d",
				e.path, e.x or 0, e.y or 0)
		end
	end)
	table.sort(paths)
	return table.concat(paths, " ")
end

--[[
	Only the part of a change that is new, so a line reads as "this
	appeared" rather than as two walls of text to diff by eye.
--]]
local function added(before, after)
	local had = {}
	for w in tostring(before):gmatch("%S+") do had[w] = true end
	local out = {}
	for w in tostring(after):gmatch("%S+") do
		if not had[w] then out[#out + 1] = w end
	end
	return out
end

local function keyName(code)
	local n = tonumber(code)
	if n == nil then return "?" end
	--[[
		Built a pair at a time, NOT as one table of [SDLKeycodes.X] =
		keys. A field this install does not have is nil, and a nil key
		in a table constructor is a runtime error - which, inside the
		pcall this runs under, would have made the whole probe silent
		while looking installed. The harness caught exactly that.
	--]]
	local known = {
		{ "ARROW_UP", "up" }, { "ARROW_DOWN", "down" },
		{ "ARROW_LEFT", "left" }, { "ARROW_RIGHT", "right" },
		{ "TAB", "tab" }, { "RETURN", "enter" }, { "RETURN2", "enter" },
		{ "SPACE", "space" }, { "ESCAPE", "escape" },
		{ "HOME", "home" }, { "END", "end" },
		{ "PAGEUP", "page up" }, { "PAGEDOWN", "page down" },
	}
	for _, pair in ipairs(known) do
		local code2 = rawget(SDLKeycodes or {}, pair[1])
		if code2 ~= nil and n == code2 then return pair[2] end
	end
	if n >= 32 and n <= 126 then
		return string.format("%q", string.char(n))
	end
	return tostring(n)
end

--[[
	Look once, a short time after the press. 250 ms is long enough for
	the game to have redrawn and short enough that the next press has
	not arrived.
--]]
--[[
	2.11.53: WHO ELSE WANTED THIS KEY.

	"nothing on the screen changed" means two very different things
	depending on whether the mod's own reader had the arrows at the
	time. His two "down" presses at 15:25:04 and :06 got through only
	because a tutorial box had islandmap standing aside; every later
	arrow went to islandmap and the probe never saw it. Now the probe
	runs first, so it sees every key - and the line says who would
	otherwise have taken it, so a dead key and a key the mod ate are
	never confused again.
--]]
local function holder()
	local who = {}
	for _, pair in ipairs({
		{ "ITBIslandMap", "the map reader" },
		{ "ITBCeo", "the head office" },
		{ "ITBTips", "a tutorial tip" },
		{ "ITBTutorialPrompt", "a tutorial prompt" },
		{ "ITBPod", "a pod" },
		{ "ITBMechScreen", "the mech screen" },
		{ "ITBPauseMenu", "the pause menu" },
		{ "ITBDialog", "a dialog" },
	}) do
		pcall(function()
			local m = rawget(_G, pair[1])
			if type(m) ~= "table" then return end
			local on = m.active
			if on == nil and type(m.isOpen) == "function" then on = m.isOpen() end
			if on == true then who[#who + 1] = pair[2] end
		end)
	end
	if #who == 0 then return "nothing in the mod" end
	return table.concat(who, " and ")
end

local function sample(code, beforeText, beforeArt, n, held, beforeMoves)
	local afterText, afterArt = textNow(), artNow()

	--[[
		2.11.54: DID THE MOD MOVE THE POINTER IN BETWEEN?

		His 15:35 log has a region panel appearing on nearly every
		arrow press - Mission_Dam_Obj, Bonus_Simple_Vek,
		Mission_Satellite_Obj - which reads like the game moving its
		own selection, and is not. Every one of those lines also says
		"the map reader had the keys": islandmap took the arrow and
		hovered the pointer over the next region itself, and the
		panel that appeared was its own doing.

		ITBSpeech counts every hover and click now, so a press that
		the mod answered with a pointer move is marked and proves
		nothing about the keyboard either way.
	--]]
	local moves = (tonumber(rawget(ITBSpeech, "pointerMoves")) or 0)
		- (tonumber(beforeMoves) or 0)
	local mine = ""
	if moves > 0 then
		mine = string.format(" [the MOD moved the pointer %d time(s) "
			.. "here, so this press proves nothing]", moves)
	end

	local newText = added(beforeText, afterText)
	local goneText = added(afterText, beforeText)
	local newArt = added(beforeArt, afterArt)

	if #newText == 0 and #goneText == 0 and #newArt == 0 then
		LOGF("ITB MapProbe: %d. %s - nothing on the screen changed "
			.. "(%s had the keys)%s", n, keyName(code), tostring(held), mine)
		return
	end

	local function few(t, cap)
		local out = {}
		for i = 1, math.min(#t, cap) do out[#out + 1] = t[i] end
		if #t > cap then out[#out + 1] = string.format("(+%d more)", #t - cap) end
		return table.concat(out, " ")
	end

	LOGF("ITB MapProbe: %d. %s (%s had the keys)%s -> text gained [%s] "
		.. "lost [%s]; art gained [%s]", n, keyName(code), tostring(held),
		mine, few(newText, 12), few(goneText, 12), few(newArt, 8))
end

--[[
	2.11.54: hand the arrows to the game for a while.

	The one thing this module says out loud, because a mode the
	player has switched on has to be audible or it is a trap. It also
	resets the press counter, so a run of presses made in this mode
	is a clean block in the log.
--]]
function ITBMapProbe.toggle()
	P.observing = not P.observing
	P.presses = 0
	LOGF("ITB MapProbe: observe mode %s - the map reader %s the arrows",
		P.observing and "ON" or "off",
		P.observing and "is standing aside from" or "has")
	if P.observing then
		ITBSpeech.say("Observe mode on. The map reader is standing aside, "
			.. "so the arrows go to the game. Shift F2 turns it off.", false)
	else
		ITBSpeech.say("Observe mode off. The map reader has the arrows "
			.. "again.", false)
	end
end

function ITBMapProbe.install()
	--[[
		The probe is only awake on the island map, and it resets its
		counter each time the map is entered so a long session does
		not run it out on the first visit.
	--]]
	modApi.events.onFrameDrawStart:subscribe(function()
		pcall(function()
			local here = onMap()
			if here and not P.active then
				P.presses = 0
				if P.observing then
					LOG("ITB MapProbe: back on the island map, still observing")
				end
			end
			--[[
				2.11.55: LEAVING THE MAP TURNS IT OFF.

				He never switched it back - his 15:45 log has forty
				presses in observe mode and no "observe mode off" line
				at all - so the map reader stayed silent for the rest
				of that session with nothing to say why. A diagnostic
				that can be left on by accident is a bug waiting to be
				reported as a different bug.
			--]]
			if P.active and not here and P.observing then
				P.observing = false
				LOG("ITB MapProbe: left the island map, so observe mode "
					.. "is off again")
				pcall(function()
					ITBSpeech.say("Observe mode off. The map reader has the "
						.. "arrows again.", false)
				end)
			end
			P.active = here
		end)
	end)

	sdlext.addPreKeyDownHook(function(keycode)
		--[[
			ALWAYS false. The key belongs to the game and to whichever
			module already handles it; this one is only watching.
		--]]
		pcall(function()
			if not P.active then return end
			--[[
				2.11.55: dormant unless asked for.

				The question this module was built for is answered -
				forty arrow presses in observe mode, not one change -
				so it no longer watches ordinary play. Shift F2 wakes
				it for the next question.
			--]]
			if not P.observing then return end
			if P.presses >= MAX_PRESSES then return end
			P.presses = P.presses + 1
			local n = P.presses
			local beforeText, beforeArt = textNow(), artNow()
			local held = holder()
			local beforeMoves = tonumber(rawget(ITBSpeech, "pointerMoves")) or 0
			modApi:scheduleHook(250, function()
				pcall(sample, keycode, beforeText, beforeArt, n, held,
					beforeMoves)
			end)
		end)
		return false
	end)

	LOG("ITB MapProbe: installed - passive, writes to the log only")
end

return ITBMapProbe
