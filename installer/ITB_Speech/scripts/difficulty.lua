-- ITB Access - Difficulty Setup window (0.17.0)
--
-- Opens when Start is pressed in the hangar (window id Toggle_NewEquipment).
-- Four difficulty buttons, four Advanced Content checkboxes, Cancel, Start.
--
-- State is read from the game, not from the picture:
--   * difficulty: GetDifficulty(), which the mod loader polls every frame
--     and reports through onDifficultyChanged (compat/difficulty.lua);
--     levels are DifficultyLevels = DIFF_EASY, NORMAL, HARD, UNFAIR
--   * Advanced Content: IsNewEnemies(), IsNewMissions(), IsNewEquipment()
--     are game functions used by the game's own scripts.
--   NOT YET VERIFIED: that these reflect this window's choices before the
--   run starts. Each click is therefore checked against them and logged.
--
-- 2.11.10: THE FOURTH BOX HAS A READER TOO; THE MOD WAS NOT ASKING FOR IT.
--
-- His 21:33 log, pressing Enter on the fourth box twice:
--
--     Advanced pilot abilities click at render (645,501), before nil
--         -> toggled, state unreadable
--
-- "before nil" because the box was built with fn = nil. The earlier note
-- above said no reader exists "anywhere in the scripts", and that much is
-- true - but the game's Lua scripts only call the three readers they
-- happen to need (drops.lua, islands.lua, game.lua). Nothing calling a
-- function is not the same as the function not existing: all four live in
-- the executable, and Lua only ever sees the three that got used.
--
-- The game names them by a rule, and localization/Global.csv shows it
-- whole - four labels, one per box:
--
--     Toggle_NewEquipment       ->  IsNewEquipment()     called in drops.lua
--     Toggle_NewMissions        ->  IsNewMissions()      called in islands.lua
--     Toggle_NewEnemies         ->  IsNewEnemies()       called in game.lua
--     Toggle_NewPilotAbilities  ->  IsNewPilotAbilities()  called nowhere
--
-- So readerFor() derives the name from the label id instead of three of
-- them being written out by hand - and the derivation is checked, because
-- it reproduces the three known-correct names exactly. The run time still
-- decides: a derived name that is not a function on this install reads as
-- nil and the box says "state not readable", exactly as before. The mod
-- asks the game; it does not assume the answer.
--
-- The window also logs, once, every global the game named Is..., so the
-- next log says what the executable really offers rather than what the
-- scripts happened to use.
--
-- Positions measured on a 1920 x 1080 screenshot (checkbox and button
-- frames), converted to render coordinates with ITBSpeech.shotPoint.
--
-- 1.28.0: nothing is focused when the screen opens, so the first arrow
-- press reads the first item instead of skipping it, and Enter before any
-- arrow reads the first item rather than pressing it unheard. Home and End
-- jump to the first and last item, as on the other screens.

ITBDifficulty = {
	active    = false,
	wasActive = false,
	focus     = 0,
	probed    = false,
	watching  = nil,   -- the checkbox column's artwork, on uiscan's watch list
	rowArt    = nil,   -- row number -> { [path] = true }, as last sampled
	onArt     = nil,   -- the picture a ticked box draws, once told apart
	offArt    = nil,   -- and the one an empty box draws
	nextSweep = nil,
	settings   = nil,  -- the settings file, re-read at most twice a second
	settingsAt = nil,
}

local D = ITBDifficulty

local LEVEL_NAMES = { [0] = "Easy", [1] = "Normal", [2] = "Hard", [3] = "Unfair" }

local function difficulty()
	local ok, v = pcall(function() return GetDifficulty() end)
	if ok then return v end
	return nil
end

local function flag(fnName)
	local fn = rawget(_G, fnName)
	if type(fn) ~= "function" then return nil end
	local ok, v = pcall(fn)
	if ok then return v == true end
	return nil
end

-- The game's own naming rule, read off localization/Global.csv: the label
-- id of a box and the function that answers for it differ by one word.
--     Toggle_NewEquipment -> IsNewEquipment
-- Three of the four are called by the game's scripts, which is how the
-- rule is known to be right; the fourth is derived the same way and then
-- checked against the run time before it is believed.
local function readerFor(toggleId)
	return "Is" .. string.gsub(toggleId, "^Toggle_", "")
end

local function items()
	local list = {
		{ kind = "level", level = 0, name = "Easy",   sx = 1522, sy = 385 },
		{ kind = "level", level = 1, name = "Normal", sx = 1522, sy = 497 },
		{ kind = "level", level = 2, name = "Hard",   sx = 1522, sy = 609 },
		{ kind = "level", level = 3, name = "Unfair", sx = 1522, sy = 722 },
		{ kind = "box", name = "Advanced enemy units",
		  id = "Toggle_NewEnemies",         sx = 968, sy = 414 },
		{ kind = "box", name = "Advanced missions",
		  id = "Toggle_NewMissions",        sx = 968, sy = 526 },
		{ kind = "box", name = "Advanced equipment",
		  id = "Toggle_NewEquipment",       sx = 968, sy = 639 },
		{ kind = "box", name = "Advanced pilot abilities",
		  id = "Toggle_NewPilotAbilities",  sx = 968, sy = 751 },
		{ kind = "start",  name = "Start the timeline",  sx = 1605, sy = 920 },
		{ kind = "cancel", name = "Cancel, back to the hangar", sx = 913, sy = 920 },
	}
	for _, it in ipairs(list) do
		if it.kind == "box" then it.fn = readerFor(it.id) end
	end
	return list
end

--[[
	2.11.11: THE FOURTH BOX IS ONLY A PICTURE, SO THE PICTURE IS READ.

	2.11.10 asked the game for every global it named Is..., and his 21:48
	log answered:

	    22 global Is... function(s): IsBomb IsColorEqual IsColorMapTest
	    IsGamepad IsHangarWindowState IsHangarWindowlessState
	    IsLanguageText IsLargeFont IsLocalizedText IsMutation IsNewEnemies
	    IsNewEquipment IsNewMissions IsPassiveSkill IsPhoneUI IsRelease
	    IsSecretPilotsUnlocked IsTestMechScenario IsText IsTouch
	    IsVanillaDifficultyLevel IsVanillaText

	Three box readers, and no fourth. The executable never hands that one
	to Lua under any name, so no amount of searching was going to find it
	and the derived name was wrong. That question is closed.

	What is left is the screen, which is where he said the answer should
	come from in the first place. A ticked box and an empty one are
	different pieces of artwork, so "is it ticked" is "which of the two is
	drawn here" - and the mod does not need to be told which artwork is
	which, because three boxes in the same column have states the game DOES
	report. Whatever is drawn in every box the game calls on and in none it
	calls off is the tick; the other way round is the empty box. The fourth
	box is then read with what the first three taught.

	Nothing here is special to pilot abilities. It is the general rule for
	a checkbox whose state the game keeps to itself, and it calibrates
	itself on every screen that has one box whose truth is known.

	uiscan keeps ONE position per image path, which is the trap the pod
	spent a week in: the same tick drawn four times reports one place. So
	the column's artwork goes on the watch list instead, where every
	distinct position is kept, and the list is re-watched every couple of
	seconds so a box that was just toggled does not keep its old picture.
--]]
local ART_DX, ART_DY = 70, 32   -- render px: half a box row
local SWEEP_EVERY     = 2.0     -- seconds between re-watches
local ART_FRESH       = 2.5     -- a position older than this is not now

local function boxRows()
	local rows = {}
	for _, it in ipairs(items()) do
		if it.kind == "box" then
			local x, y = ITBSpeech.shotPoint(it.sx, it.sy)
			rows[#rows + 1] = { item = it, x = x, y = y }
		end
	end
	return rows
end

local function rowAt(rows, x, y)
	for i, r in ipairs(rows) do
		if math.abs(x - r.x) <= ART_DX and math.abs(y - r.y) <= ART_DY then
			return i
		end
	end
	return nil
end

-- Which images are drawn in the checkbox column at all. Their recorded
-- position may be any one of the places they were drawn, which is exactly
-- why they then go on the watch list rather than being read from here.
local function columnArt()
	if ITBUiScan == nil or ITBUiScan.drawn == nil then return {} end
	ITBUiScan.hurry()
	local rows, want, already = boxRows(), {}, {}
	for _, e in ipairs(ITBUiScan.drawn(4) or {}) do
		local cx = e.x + (e.w or 0) / 2
		local cy = e.y + (e.h or 0) / 2
		if rowAt(rows, cx, cy) and not already[e.path] then
			already[e.path] = true
			want[#want + 1] = e.path
		end
	end
	table.sort(want)
	return want
end

local function sweep()
	if ITBUiScan == nil or ITBUiScan.watchAll == nil then return end
	if D.watching == nil or #D.watching == 0 then
		D.watching = columnArt()
		LOGF("ITB Difficulty: %d image(s) drawn in the checkbox column: %s",
			#D.watching, table.concat(D.watching, " "))
	end
	if #D.watching > 0 then ITBUiScan.watchAll(D.watching) end
end

-- row number -> { [path] = true }, from every position the watch kept.
local function artByRow()
	local rows, out = boxRows(), {}
	if ITBUiScan == nil or ITBUiScan.positionsOf == nil then return out end
	local now = os.clock()
	for _, path in ipairs(D.watching or {}) do
		for _, p in ipairs(ITBUiScan.positionsOf(path) or {}) do
			if (now - (p.at or 0)) <= ART_FRESH then
				local i = rowAt(rows, p.x + (p.w or 0) / 2, p.y + (p.h or 0) / 2)
				if i then
					out[i] = out[i] or {}
					out[i][path] = true
				end
			end
		end
	end
	return out
end

-- What the three boxes the game answers for say about the artwork.
local function calibrate()
	local rows   = boxRows()
	local byRow  = artByRow()
	D.rowArt = byRow

	local on, off = {}, {}
	for i, r in ipairs(rows) do
		local v = flag(r.item.fn)
		if v == true then on[#on + 1] = i
		elseif v == false then off[#off + 1] = i end
	end

	-- What each row is showing, beside what the game says it is. One line,
	-- and only when it changes, so a log shows the evidence without the
	-- window filling it frame after frame.
	local parts = {}
	for i, r in ipairs(rows) do
		local names = {}
		for path in pairs(byRow[i] or {}) do names[#names + 1] = path end
		table.sort(names)
		parts[#parts + 1] = string.format("%d %s=[%s]", i,
			tostring(flag(r.item.fn)), table.concat(names, ","))
	end
	local line = table.concat(parts, " ")
	if line ~= D.lastRowLine then
		D.lastRowLine = line
		LOGF("ITB Difficulty: checkbox rows, game state then artwork: %s", line)
	end
	if #on == 0 or #off == 0 then
		-- Once, not every sweep: his 21:59 log had forty copies of this
		-- line and nothing else to show for them.
		if D.onArt == nil and not D.saidOneState then
			D.saidOneState = true
			LOGF("ITB Difficulty: the boxes the game answers for are all %s, "
				.. "so the tick cannot be told from the empty box yet",
				(#on == 0) and "off" or "on")
		end
		return
	end
	D.saidOneState = false

	local function inAll(list, path)
		for _, i in ipairs(list) do
			if byRow[i] == nil or not byRow[i][path] then return false end
		end
		return true
	end
	local function inNone(list, path)
		for _, i in ipairs(list) do
			if byRow[i] ~= nil and byRow[i][path] then return false end
		end
		return true
	end

	local tick, empty
	for _, path in ipairs(D.watching or {}) do
		if tick == nil and inAll(on, path) and inNone(off, path) then tick = path end
		if empty == nil and inAll(off, path) and inNone(on, path) then empty = path end
	end

	if tick ~= D.onArt or empty ~= D.offArt then
		LOGF("ITB Difficulty: from %d box(es) the game calls on and %d it "
			.. "calls off - tick is %s, empty box is %s",
			#on, #off, tostring(tick), tostring(empty))
	end
	D.onArt, D.offArt = tick or D.onArt, empty or D.offArt
end

-- The window's frame hook and the harness drive these same two steps, so
-- what is tested is what runs rather than a copy of it.
ITBDifficulty.sweepNow     = sweep
ITBDifficulty.calibrateNow = calibrate

-- The state of one box from the picture alone. nil when the artwork has
-- not been told apart yet, or when neither piece is drawn in that row.
local function pictureState(it)
	local rows = boxRows()
	local which
	for i, r in ipairs(rows) do
		if r.item.id == it.id then which = i end
	end
	if which == nil then return nil end

	local row = (D.rowArt or {})[which]
	if row == nil then return nil end
	if D.onArt and row[D.onArt] then return true end
	if D.offArt and row[D.offArt] then return false end
	return nil
end

--[[
	2.11.12: IT IS WRITTEN DOWN AFTER ALL - IN THE SETTINGS FILE.

	2.11.11 dumped the game's Settings table on the way past, and his
	21:59 log has the answer in the middle of it:

	    Settings holds 47 key(s): ... mute=0 new_abilities=0 new_enemies=0
	    new_equip=0 new_missions=0 no_confirm=0 ...

	Four keys for four boxes. Three of them can be checked against the
	three readers the game does answer for, which is the whole point:
	this is not a key that looks right, it is a key that agrees with
	IsNewEnemies(), IsNewMissions() and IsNewEquipment() every time it is
	read, or it is not used at all.

	Settings is loaded from settings.lua once at startup and reloaded by
	the mod loader only around the profile and options windows
	(modui/root.lua 61, 89), so the copy sitting in memory can be from
	before this window opened. modApi:loadSettings() reads the file again
	(modapi/data.lua 26), and that fresh copy is what is used here - into
	a local, never over the global, which belongs to the loader.

	If the game has not written the file yet, the three known keys stop
	matching the three readers and the fourth box is not read from a
	stale file - it says so instead, and falls to the picture.
--]]
local SETTING_KEY = {
	Toggle_NewEnemies        = "new_enemies",
	Toggle_NewMissions       = "new_missions",
	Toggle_NewEquipment      = "new_equip",
	Toggle_NewPilotAbilities = "new_abilities",
}

local function asBool(v)
	if v == nil then return nil end
	if type(v) == "boolean" then return v end
	if type(v) == "number" then return v ~= 0 end
	return nil
end

local function freshSettings()
	local now = os.clock()
	if D.settingsAt ~= nil and (now - D.settingsAt) < 0.5 then
		return D.settings
	end
	D.settingsAt = now
	local ok, s = pcall(function() return modApi:loadSettings() end)
	D.settings = (ok and type(s) == "table") and s or nil
	return D.settings
end

-- The file is believed only while it still says what the game says about
-- the three boxes the game will answer for.
local function settingsAgree(s)
	if type(s) ~= "table" then return false end
	local checked = 0
	for _, it in ipairs(items()) do
		if it.kind == "box" then
			local game = flag(it.fn)
			local key  = SETTING_KEY[it.id]
			if game ~= nil and key ~= nil then
				if asBool(s[key]) ~= game then return false end
				checked = checked + 1
			end
		end
	end
	return checked > 0
end

local function boxState(it)
	-- The game first: a reader it does answer is the truth, and nothing
	-- else is allowed to argue with it.
	local v = flag(it.fn)
	if v ~= nil then return v, "game" end

	local key = SETTING_KEY[it.id]
	local s   = freshSettings()
	if key ~= nil and settingsAgree(s) then
		local w = asBool(s[key])
		if w ~= nil then return w, "settings file" end
	end

	local p = pictureState(it)
	if p ~= nil then return p, "picture" end
	return nil, "neither"
end

-- Whether the settings file is answering for the boxes the game will not.
-- While it is, there is no reason to watch the artwork at all.
local function settingsAnswering()
	local s = freshSettings()
	if not settingsAgree(s) then return false end
	for _, it in ipairs(items()) do
		if it.kind == "box" and flag(it.fn) == nil then
			local key = SETTING_KEY[it.id]
			if key == nil or asBool(s[key]) == nil then return false end
		end
	end
	return true
end

local function describe(it)
	if it.kind == "level" then
		local cur = difficulty()
		return it.name .. ((cur == it.level) and ", selected" or "")
	elseif it.kind == "box" then
		-- flag() answers nil both for a name this install does not have
		-- and for one that errors, and neither is a state worth reading
		-- out as if it were one; then the picture is asked.
		local v = boxState(it)
		if v == nil then return it.name .. ", checkbox, state not readable" end
		return it.name .. (v and ", checked" or ", not checked")
	end
	return it.name
end

-- Once per session, while the window is up: what the executable actually
-- offers. The scripts call three of these; the log says how many there
-- really are, so the next bug here is answered by a list rather than by
-- another round of searching the game's Lua for a function that was never
-- going to be in it.
local function logReaders()
	if D.probed then return end
	D.probed = true

	local names = {}
	for k, v in pairs(_G) do
		if type(k) == "string" and type(v) == "function"
			and string.match(k, "^Is") then
			names[#names + 1] = k
		end
	end
	table.sort(names)
	LOGF("ITB Difficulty: %d global Is... function(s): %s",
		#names, table.concat(names, " "))

	for _, it in ipairs(items()) do
		if it.kind == "box" then
			local there = type(rawget(_G, it.fn)) == "function"
			LOGF("ITB Difficulty: %s -> %s() %s", it.id, it.fn,
				there and ("exists, reads " .. tostring(flag(it.fn)))
				      or  "is not on this install")
		end
	end

	-- The settings file, which his 21:59 log showed is where the four
	-- boxes are actually written down. What matters is not that the keys
	-- are there but that they agree with the readers, so both go in the
	-- line together.
	local s = freshSettings()
	if type(s) == "table" then
		local parts = {}
		for _, it in ipairs(items()) do
			if it.kind == "box" then
				local key = SETTING_KEY[it.id]
				parts[#parts + 1] = string.format("%s=%s game=%s",
					tostring(key), tostring(key and s[key]), tostring(flag(it.fn)))
			end
		end
		LOGF("ITB Difficulty: settings file says %s -> %s",
			table.concat(parts, " | "),
			settingsAgree(s) and "agrees with the game, so the fourth box "
				.. "is read from it"
				or "does NOT agree with the game, so it is not used")
	else
		LOG("ITB Difficulty: the settings file could not be read")
	end
end

local function focusItem()
	local list = items()
	if D.focus > #list then D.focus = 1 end
	local it = list[D.focus]
	ITBSpeech.say(describe(it))

	-- Hover as well: if the game has a tooltip for it, it gets read.
	local x, y = ITBSpeech.shotPoint(it.sx, it.sy)
	if ITBScreenText then ITBScreenText.forceUntil = os.clock() + 1.0 end
	ITBSpeech.hover(x, y)
end

function ITBDifficulty.move(step)
	local n = #items()
	D.focus = D.focus + step
	if D.focus > n then D.focus = 1 end
	if D.focus < 1 then D.focus = n end
	focusItem()
end

local function windowVisible()
	return ITBScreenText ~= nil and ITBScreenText.visible("Toggle_NewEquipment")
end

local function verify(it, point, before)
	local outcome

	if it.kind == "level" then
		local now = difficulty()
		if now == it.level then
			outcome = "WORKED"
			-- onDifficultyChanged has usually said it already; say it here
			-- only if the level did not change (already selected).
			if before == it.level then ITBSpeech.say(it.name .. " selected", false) end
		else
			outcome = "difficulty is " .. tostring(now)
			ITBSpeech.say("The difficulty did not change.", false)
		end

	elseif it.kind == "box" then
		local now, from = boxState(it)
		if now == nil then
			outcome = "toggled, " .. it.fn .. "() is not on this install and "
				.. "the picture has not been told apart yet"
			ITBSpeech.say(it.name .. " toggled. The game does not report this one.", false)
		elseif now ~= before then
			outcome = "WORKED, now " .. tostring(now) .. " (from the " .. from .. ")"
			ITBSpeech.say(it.name .. (now and ", checked" or ", not checked"), false)
		else
			outcome = "no change reported (" .. tostring(now)
				.. ", from the " .. from .. ")"
			ITBSpeech.say(it.name .. ": no change reported by the game.", false)
		end

	elseif it.kind == "start" then
		local started = not sdlext.isHangar() or not windowVisible()
		outcome = started and "WORKED" or "window still open"
		if not started then ITBSpeech.say("Still on this window.", false) end

	elseif it.kind == "cancel" then
		outcome = windowVisible() and "window still open" or "window CLOSED"
		if windowVisible() then ITBSpeech.say("Still on this window.", false) end
	end

	LOGF("ITB Difficulty: %s click at render (%d,%d) of %dx%d, before %s -> %s",
		it.name, point.x, point.y, ScreenSizeX(), ScreenSizeY(),
		tostring(before), outcome)
end

function ITBDifficulty.activate()
	local it = items()[D.focus]
	-- Nothing reached yet: move onto the first item and read it, rather
	-- than acting on something the player has not heard.
	if it == nil then return ITBDifficulty.move(1) end

	local x, y = ITBSpeech.shotPoint(it.sx, it.sy)
	local point = { x = math.floor(x + 0.5), y = math.floor(y + 0.5) }

	local before
	if it.kind == "level" then before = difficulty()
	elseif it.kind == "box" then before = boxState(it) end

	if it.kind == "start" then ITBSpeech.say("Starting") end
	ITBSpeech.click(point.x, point.y)

	local wait = 700
	if it.kind == "start" then
		wait = 1500
	elseif it.kind == "box" then
		-- A box that just changed is still showing its old picture in the
		-- watch list, so throw that away, let the new one be sampled, and
		-- read the row after it has been.
		pcall(sweep)
		D.nextSweep = os.clock() + SWEEP_EVERY
		modApi:scheduleHook(700, function() pcall(calibrate) end)
		wait = 1100
	end
	modApi:scheduleHook(wait, function() pcall(verify, it, point, before) end)
end

function ITBDifficulty.install()
	modApi.events.onFrameDrawStart:subscribe(function()
		pcall(function()
			D.active = windowVisible()

			if D.active and not D.wasActive then
				-- Before the first item, so the first arrow press lands on it
				-- rather than skipping past it.

				D.focus = 0
				D.watching, D.nextSweep = nil, nil
				pcall(logReaders)
				local cur = LEVEL_NAMES[difficulty() or -1] or "unknown"
				modApi:scheduleHook(400, function()
					if D.active then
						ITBSpeech.say("Difficulty setup. Currently " .. cur
							.. ". Arrows move through difficulty, advanced content, Start and Cancel. Enter selects.", false)
					end
				end)
			end

			-- While the window is up, keep the column's artwork on the
			-- watch list and read the rows off it. Re-watching clears the
			-- positions, so a box toggled a moment ago stops reporting the
			-- picture it used to have.
			-- Only while the settings file is not answering. When it is,
			-- the fourth box already has a state and watching artwork
			-- would be work done for nothing.
			if D.active and not settingsAnswering() then
				local now = os.clock()
				if D.nextSweep == nil or now >= D.nextSweep then
					D.nextSweep = now + SWEEP_EVERY
					pcall(sweep)
					modApi:scheduleHook(700, function()
						if D.active then pcall(calibrate) end
					end)
				end
			end

			D.wasActive = D.active
		end)
	end)

	-- The game's own confirmation that the level changed.
	modApi.events.onDifficultyChanged:subscribe(function(level, previous)
		if D.active and LEVEL_NAMES[level] then
			ITBSpeech.say(LEVEL_NAMES[level] .. " selected")
		end
	end)

	sdlext.addPreKeyDownHook(function(keycode)
		if not D.active then return false end

		if keycode == SDLKeycodes.ARROW_UP or keycode == SDLKeycodes.ARROW_LEFT then
			pcall(ITBDifficulty.move, -1)   return true
		elseif keycode == SDLKeycodes.ARROW_DOWN or keycode == SDLKeycodes.ARROW_RIGHT then
			pcall(ITBDifficulty.move, 1)    return true
		elseif keycode == SDLKeycodes.HOME then
			D.focus = 0
			pcall(ITBDifficulty.move, 1)        return true
		elseif keycode == SDLKeycodes.END then
			D.focus = 0
			pcall(ITBDifficulty.move, -1)       return true
		elseif keycode == SDLKeycodes.RETURN or keycode == SDLKeycodes.RETURN2 then
			pcall(ITBDifficulty.activate)   return true
		end
		return false
	end)

	LOG("ITB Difficulty: installed")
end

-- 2.13.26: so Shift+F11 can ask this screen what it is still
-- guessing. Additive; nothing about the screen changes.
if ITBAim ~= nil and ITBAim.register then
	ITBAim.register("the difficulty window", function() return items() end, "centre",
		{
		  active = function() return ITBDifficulty.active end })
end

-- 2.17.0: what screenbuffers.lua reviews on this screen.
ITBDifficulty.review = { items = items, words = describe }

return ITBDifficulty
