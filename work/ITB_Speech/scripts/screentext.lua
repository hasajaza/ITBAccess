-- ITB Access - on-screen text (0.13.0)
--
-- Reads the game's dialogs and screens without OCR.
--
-- The game's C++ interface does not hold its own text: every localised
-- string it draws is fetched by calling Lua's GetText(id), on every frame
-- the string is on screen. The mod loader relies on exactly this to detect
-- its known dialogs (modui/windows.lua wraps GetText and treats a title id
-- being requested as "that window is visible").
--
-- This module generalises that. It records every string requested during
-- each frame. Strings that were not on screen the previous frame are new;
-- new strings arriving together within a quarter of a second form one
-- "burst" - a dialog's title, body and buttons - and are spoken in the
-- order the game drew them.
--
-- Known limit: text the game does not route through GetText cannot be
-- seen. The loader notes that the New Game settings screen is one such
-- case (modui/windows.lua line 93). Numbers drawn directly as graphics,
-- such as health pips, are not text at all.

ITBScreenText = {
	enabled   = true,     -- automatic reading of new dialogs
	muted     = 0,        -- >0 while our own code calls GetText
	frame     = {},       -- strings requested in the frame being drawn
	prev      = {},       -- strings from the last complete frame
	order     = 0,
	burst     = nil,
	lastSaid  = {},       -- id -> time, to stop flicker repeating
	MAX_AUTO  = 12,       -- bigger bursts are screen changes, not dialogs
	lastBurst = {},       -- entries of the most recent burst, for F8
	quietUntil = 0,       -- automatic reading paused until this time
	pendingHint = nil,    -- spoken after the next burst (dialog answer keys)
	forceUntil = 0,       -- until then, repeats are read (hover tooltips)
	ownedObjectiveUntil = {}, -- island-map objective ids, including forced-hover bursts
	ownedTextUntil = {}, -- exact normalized island-map text, across changing ids
}

local ST = ITBScreenText
local now = function() return os.clock() end

local function ownedTextKey(value)
    if type(value) ~= "string" then return nil end
    local key = value:gsub("[\r\n]+", " "):gsub("%s+", " ")
        :gsub("^%s+", ""):gsub("%s+$", ""):lower()
    if key == "" then return nil end
    return key
end


--[[
	GRID DEFENSE: THE NUMBER HE ACTUALLY WANTS.

	    "look how grid defence is read, is there a way to read it in a
	     better way to give also the final %?"

	What the stop reads out today is the whole tooltip, twice over:

	    Grid defense
	    The percentage chance any building will resist damage. Gain Power
	    when your Power Grid is full to upgrade its Defense. Grid Defense.
	    Base Defense: 15. Overpower Bonus: +2 / 25 (Next: +2). Pilot Bonus: +3
	    Base Defense: 15. Overpower Bonus: +2 / 25 (Next: +2). Pilot Bonus: +3

	- three parts and no total, with the sentence he already knows in
	front of them. The figure that decides whether a building survives is
	the sum, and the game never writes it in this panel.

	Those three lines are drawn by the engine, not by any Lua the mod can
	read, so there is no field to ask for. Adding them is all there is -
	and the sum is said as a sum, with its parts after it, so that if the
	game ever disagrees the disagreement is audible rather than hidden.
--]]
function ITBScreenText.gridDefence(text)
	if type(text) ~= "string" then return nil end

	local base = tonumber(text:match("Base Defense:%s*(%-?%d+)"))
	if base == nil then return nil end

	local over = tonumber(text:match("Overpower Bonus:%s*%+?(%-?%d+)"))
	local cap  = tonumber(text:match("Overpower Bonus:%s*%+?%-?%d+%s*/%s*(%d+)"))
	local nxt  = tonumber(text:match("Next:%s*%+?(%-?%d+)"))
	local pilot = tonumber(text:match("Pilot Bonus:%s*%+?(%-?%d+)"))

	local total = base + (over or 0) + (pilot or 0)

	local bits = { string.format("%d base", base) }
	if over and over ~= 0 then
		bits[#bits + 1] = string.format("%d from overpowering the grid", over)
	end
	if pilot and pilot ~= 0 then
		bits[#bits + 1] = string.format("%d from pilots", pilot)
	end

	local line = string.format("Grid defense %d percent: %s",
		total, table.concat(bits, ", plus "))

	--[[
		What the next overpower is worth is the one thing here he can act
		on, so it is kept - briefly, and only while there is room to grow.
	--]]
	if nxt and nxt ~= 0 and (cap == nil or (over or 0) < cap) then
		line = line .. string.format(". The next overpower adds %d", nxt)
		if cap then line = line .. string.format(", up to %d", cap) end
	elseif cap and over and over >= cap then
		line = line .. ". Overpowering is at its maximum"
	end

	--[[
		2.13.45: the parts are kept, because this is the GAME'S OWN
		figure for grid defence and the island map needs it.

		His 18:44 log had the two answers side by side:

		    grid defence is 0 per cent, from the game's own GetResist
		    grid defense 15 = base 15, overpower 0, pilot 0

		so he was told nought per cent and then fifteen. The tooltip is
		the game writing its own number on the screen; it wins.
	--]]
	ITBScreenText.lastGrid = {
		base = base, over = over, pilot = pilot, total = total,
		at = os.clock(),
	}

	LOGF("ITB ScreenText: grid defense %d = base %s, overpower %s, pilot %s",
		total, tostring(base), tostring(over), tostring(pilot))
	return line .. "."
end

--[[
	Say a panel better than the game wrote it, where the mod can.

	One place, so every reader of that panel benefits - the island map,
	the world map and the automatic reader itself - rather than one
	screen module at a time. Returns nil for anything it has nothing
	better to say about, and the caller uses the original.
--]]
function ITBScreenText.tidy(text)
	local ok, better = pcall(ITBScreenText.gridDefence, text)
	if ok and type(better) == "string" then return better end
	return nil
end

-- --------------------------------------------------------------- capture

local originalGetText = nil

--[[
	Call GetText for our own purposes without it being mistaken for text
	the game has just put on screen.
--]]
function ITBScreenText.raw(id, ...)
	ST.muted = ST.muted + 1
	local ok, result = pcall(originalGetText or GetText, id, ...)
	ST.muted = ST.muted - 1
	if ok then return result end
	return nil
end

local function record(id, r1, text)
	if ST.muted > 0 then return end
	if type(id) ~= "string" or type(text) ~= "string" then return end

	local key = id
	if r1 ~= nil and r1 ~= "" then key = id .. "|" .. tostring(r1) end

	if ST.frame[key] == nil then
		ST.order = ST.order + 1
		-- When this line first appeared, so a reader can put the newest
		-- text first: on the results screen the panel matters, not the
		-- squad name sitting behind it.
		local firstSeen = ST.prev[key] and ST.prev[key].firstSeen or now()
		ST.frame[key] = { key = key, id = id, text = text,
			order = ST.order, firstSeen = firstSeen }
	end
end

function ITBScreenText.install()
	if originalGetText ~= nil then return end

	originalGetText = GetText

	-- Wraps whatever GetText is current, including the mod loader's own
	-- wrappers, and always returns exactly what they return.
	GetText = function(id, ...)
		local result = originalGetText(id, ...)
		pcall(record, id, (select(1, ...)), result)
		return result
	end

	modApi.events.onFrameDrawStart:subscribe(function()
		pcall(ITBScreenText.onFrame)
	end)

	LOG("ITB ScreenText: installed - reading dialogs through GetText")
end

-- Is a string with this id on screen right now?
--[[
	The words the game last drew for a text id, with any placeholders
	already filled in by the game itself.
--]]
function ITBScreenText.textFor(id)
	local e = ST.prev[id]
	if e and type(e.text) == "string" and e.text ~= "" and e.text ~= id then
		-- The game draws some lines twice: once as a template still
		-- holding "$1", once with the value filled in. Only the filled-in
		-- one is any use.
		if e.text:find("%$%d") then return nil end
		return e.text
	end
	return nil
end

function ITBScreenText.visible(id)
	for _, e in pairs(ST.prev) do
		if e.id == id then return true end
	end
	return false
end

--[[
	The game's own words for something, found by what they SAY.

	2.10.8. When the game refuses an action it usually explains itself on
	screen - "Units in Smoke cannot attack or repair.", "SMOKE BLOCKING!" -
	and those lines are the honest thing to repeat back. Matching on the
	wording rather than on an id means a status effect the mod has never
	heard of still gets its reason read out, which is the whole point:
	the mod is not keeping a list of what blocks an attack.

	Returns the drawn line, or nil.
--]]
function ITBScreenText.saying(pattern)
	if type(pattern) ~= "string" then return nil end
	local best = nil
	for _, e in pairs(ST.prev) do
		local t = e.text
		if type(t) == "string" and t ~= "" and t ~= e.id
			and not t:find("%$%d") and t:lower():find(pattern) then
			--[[ The fullest line wins: "Units in Smoke cannot attack or
			     repair." says more than "Smoke". --]]
			if best == nil or #t > #best then best = t end
		end
	end
	return best
end

-- ---------------------------------------------------------------- output

local function clean(text)
	text = text:gsub("[\r\n]+", " "):gsub("%s+", " ")
	text = text:gsub("^%s+", ""):gsub("%s+$", "")
	return text
end

local function sortedVisible(tbl)
	local list = {}
	for _, e in pairs(tbl) do list[#list + 1] = e end
	table.sort(list, function(a, b) return a.order < b.order end)
	return list
end

-- Turn a list of entries into one utterance, dropping repeats and blanks.
local function joinEntries(list)
	local seen, parts = {}, {}
	for _, e in ipairs(list) do
		local t = clean(e.text)
		if t ~= "" and t ~= e.id and not seen[t] then
			seen[t] = true
			parts[#parts + 1] = t
		end
	end
	return parts
end

-- Join spoken pieces without doubling punctuation ("Continue?." etc).
local function speakable(parts)
	local out = {}
	for i, t in ipairs(parts) do
		if i < #parts and not t:find("[%.%?!:,]$") then t = t .. "." end
		out[#out + 1] = t
	end
	return table.concat(out, " ")
end

local function isConfirmDialog(list)
	for _, e in ipairs(list) do
		if e.id:find("^Button_Confirm") or e.id == "Confirm_Header" then
			return true
		end
	end
	return false
end

local function flushBurst()
	local b = ST.burst
	ST.burst = nil
	if b == nil then return end

	--[[
		2.10.19: a developer tool's buttons are not the game talking.

		memedit draws two buttons on the mission screen at all times,
		and they turned up in 41 text bursts of his 10:13 log - in the
		middle of a board read, an end-turn dialog, and worst of all in
		the pod contents:

		    ITB Pod: contents read as DEFENSE, Equipped, GRID, GRID,
		      Inspect Board, Opens up the memory of Board for
		      inspection, POWER

		Their ids give them away. memedit's own english.lua:

		    ["MemInspect_Board_Title"]   = "Inspect Board",
		    ["MemInspect_Board_Tooltip"] = "Opens up the memory of
		                                    Board for inspection",
		    ["MemInspect_Pawn_Tooltip"]  = "Opens up the memory of
		                                    selected Pawn for inspection",

		Matched on the id, not the words, so nothing the GAME says can
		be caught by it. memedit itself stays - the threat report reads
		the vek's real attack queue through it.
	--]]
	--[[
		2.10.68: AND THE COMBAT ALERTS ARE NOT THIS SCREEN TALKING.

		    "16 of 25. Weapon 2
		     Mechs no longer take damage when blocking emerging Vek.
		     Passive Effect. costs 1 power
		     BLOCKED ENEMY
		     WARNING!
		     BLOCKED ENEMY
		     WARNING!
		     17 of 25. Weapon 2 power
		     BLOCKED ENEMY
		     BLOCKED ENEMY
		     WARNING!"

		text.lua keeps these together under one heading:

		    --Alerts
		    Alert_Blocked = "BLOCKED ENEMY",
		    Alert_Warning = "WARNING!",
		    Alert_Fire    = "FIRE DAMAGE", ...

		They are the floating labels the mission HUD throws over the
		board. On the mech customisation screen they are leftovers
		from the battle behind it and mean nothing about the weapon
		he is standing on.

		Twice per stop because of the three-second repeat guard below:
		it is deliberately bypassed straight after a hover, so that
		going back to a stop re-reads it - and every arrow press is a
		hover. So the one mechanism that would have held these back is
		switched off at exactly the moment he moves.

		Matched on the id, like the memedit buttons above, so nothing
		the game SAYS can be swallowed by the wording. On the board
		these alerts are real news and are left alone.
	--]]
	local onMechScreen = false
	pcall(function()
		onMechScreen = (ITBMechScreen ~= nil) and (ITBMechScreen.active == true)
	end)

	-- V19 quiet map: a secured/destroyed/locked region has no active
	-- mission tooltip. The game may still draw historical objective lines;
	-- do not announce them through the generic automatic text reader.
	-- This is confined to the island map, never to combat or pod dialogs.
	local quietRegionTooltip = false
    pcall(function()
        local m = ITBIslandMap
        if m and type(m.focusedRegionState) == "function" then
            local state = m.focusedRegionState()
            quietRegionTooltip = (state == 0 or state == 2 or state == 3)
        end
    end)
	local still = {}
	for _, e in ipairs(b.items) do
		local keep = ST.prev[e.key]
		if keep and type(keep.id) == "string"
			and keep.id:find("^MemInspect_") then
			keep = nil
		end
		if keep and onMechScreen and type(keep.id) == "string"
			and keep.id:find("^Alert_") then
			keep = nil
		end
		if keep and quietRegionTooltip and type(keep.id) == "string" then
			local id = keep.id
			-- Old mission descriptions, mission targets and bonus objectives.
			-- Keep generic map status and unrelated dialogs untouched.
			if id:find("^Mission_") or id:find("^Misison_")
				or id:find("^Bonus_") or id:find("^Str_.*_Name")
				or id:find("^Str_.*_Obj") then
				keep = nil
			end
		end
        -- V21: these are objective descriptions from old region panels,
        -- not new pod interactions. Suppress by exact text only while
        -- focused on an inactive island-map region. Never on battle screens.
        if keep and quietRegionTooltip and type(keep.text) == "string" then
            local phrase = keep.text:lower():gsub("^%s+", ""):gsub("%s+$", "")
            if phrase == "protect the time pod" then keep = nil end
        end
		if keep then still[#still + 1] = keep end
	end
	table.sort(still, function(a, c) return a.order < c.order end)

	-- Drop ids already spoken in the last few seconds - except straight
	-- after a deliberate hover, when going back to a squad must re-read it.
	local t = now()
	local forced = t < ST.forceUntil
	local fresh = {}
	for _, e in ipairs(still) do
		if (not ST.ownedObjectiveUntil[e.id] or t >= ST.ownedObjectiveUntil[e.id])
            and (not ST.ownedTextUntil[ownedTextKey(e.text)] or t >= ST.ownedTextUntil[ownedTextKey(e.text)])
			and (forced or not ST.lastSaid[e.id] or (t - ST.lastSaid[e.id]) > 3) then
			fresh[#fresh + 1] = e
		end
	end

	local parts = joinEntries(fresh)
	if #parts == 0 then return end

	LOGF("ITB ScreenText: new text burst of %d strings: %s",
		#parts, table.concat(parts, " | "):sub(1, 400))

	ST.lastBurst = fresh
	--[[
		2.11.65: WHEN it arrived.

		lastBurst is a cache, and a verdict about the present must
		not be taken from it without knowing how old it is. His 20:16
		log is the cost of not knowing:

		    20:16:08  burst: Mech can act twice if it does not move.
		              | (Unpowered)
		    20:16:10  (he presses the pilot's power node)
		    20:16:12  the screen says the pilot's ability is not
		              powered

		- the same burst, four seconds stale, read as though it were
		now. See ITBMechScreen.pilotPowerState.
	--]]
	ST.lastBurstAt = now()

	-- A confirmation dialog must be able to receive Enter, so step out of
	-- any targeting or deployment mode that would otherwise take the key.
	if isConfirmDialog(fresh) then
		if ITBWeapons and ITBWeapons.isActive() then ITBWeapons.cancel(nil) end
		if ITBDeploy and ITBDeploy.active then ITBDeploy.cancel() end
	end

	if not ST.enabled then return end

	-- Selecting a mech opens its pilot panel ("Skills, None, Experience,
	-- 0 / 25 xp"). The selection is already announced by the hotkeys
	-- module, so the panel is not read on top of it.
	if now() < ST.quietUntil then return end

	if #parts > ST.MAX_AUTO then
		-- A whole screen changed, not a dialog. Reading it all would bury
		-- everything else; it stays available on F8.
		return
	end

	for _, e in ipairs(fresh) do ST.lastSaid[e.id] = t end

	-- A dialog's answer keys belong after its text, not before it.
	if ST.pendingHint then
		parts[#parts + 1] = ST.pendingHint
		ST.pendingHint = nil
	end

	-- Remember what was just spoken, so other parts of the mod do not
	-- repeat it: the environment warning was read twice in the 0.60.0
	-- session, once by the tooltip and once by the island map.
	ST.lastSpokenIds = {}
	for _, e in ipairs(still) do ST.lastSpokenIds[e.id] = now() end

	--[[
		A panel the mod can state better than the game wrote it is stated
		better - the grid defense breakdown above all, which gave three
		parts and never their sum. See ITBScreenText.gridDefence.
	--]]
	local whole = speakable(parts)
	ITBSpeech.say(ITBScreenText.tidy(whole) or whole, false)
end

--[[
	Another part of the mod has just read these lines out.

	1.79.0. This module reads a burst of new text aloud, and a screen
	module that hovers something reads whatever the hover produced. When
	the hover's answer arrives first - which it does, because the burst is
	noticed on a later frame - the same tooltip is spoken twice, once with
	the screen module's punctuation and once with this one's. A session
	caught it word for word on the mech screen.

	So a module that has already said a line says so, and the burst reader
	treats it as said.
--]]
function ITBScreenText.markSpoken(ids, islandObjectives)
	ST.lastSpokenIds = ST.lastSpokenIds or {}
	local t = now()
	for _, id in ipairs(ids or {}) do
		ST.lastSaid[id] = t
		ST.lastSpokenIds[id] = t
		if islandObjectives then ST.ownedObjectiveUntil[id] = t + 2 end
	end
end

-- Island-map announcements own their exact objective/status wording for a short
-- interval, even if the game reuses or replaces the underlying GetText ID.
function ITBScreenText.markSpokenText(lines, seconds)
    local untilTime = now() + (seconds or 2)
    for _, value in ipairs(lines or {}) do
        local key = ownedTextKey(value)
        if key then ST.ownedTextUntil[key] = untilTime end
    end
end

--[[
	2.11.70: CLAIM A PANEL'S LINES FROM THE AUTOMATIC READER ONLY.

	markSpoken sets three things: ownedObjectiveUntil, which is what
	stops the automatic reader repeating a line, and lastSaid plus
	lastSpokenIds, which feed spokenRecently - and spokenRecently is
	consulted by the ISLAND MAP's own panel reader when it decides which
	lines are new.

	So 2.11.69, claiming every id a region's panel used in order to stop
	the reader echoing the dropped ones, also told the map's reader to
	skip those ids for the next three seconds. Two regions sharing an id
	- Bonus_Simple_Asset is on every structure-defence mission - and the
	second one arrowed to within three seconds would lose its objective
	line entirely. Fixing an echo by creating a silence.

	This sets only the part that concerns the reader. The map's own
	freshness test is left alone, because the map has a better one: the
	before-snapshot and the hover timestamp.
--]]
function ITBScreenText.ownPanel(ids, seconds)
	local untilTime = now() + (seconds or 3)
	for _, id in ipairs(ids or {}) do
		ST.ownedObjectiveUntil[id] = untilTime
	end
end

--[[
	2.11.95: THE GATE HAS TO CLOSE BEFORE THE DOOR OPENS.

	    "the squads are still read 2 times"

	and on the achievements screen, between the mod's own numbered
	lines, JAWS said:

	    1 of 18. Rift Walkers, 2 of 3 done
	    Ramming Speed. Kill an enemy 5 or more tiles away with a Dash
	        Punch                                   <- nothing numbered it
	    1 of 3. Watery Grave ... done. 2 of 3 ... 3 of 3 ... done
	    Watery Grave. Drown 3 enemies in water in a single battle
	                                                <- nor this
	    1 of 3. Drown 3 enemies in water ... Watery Grave

	Every line this mod speaks on those screens is numbered. The
	unnumbered ones are the AUTOMATIC reader, speaking the same panel.

	Two modules hover a box so the game will draw its panel and then
	read that panel themselves. Both tried to keep the automatic reader
	off it by claiming the ids with ownPanel AFTER reading - squadselect
	500 ms after its hover, the achievements sweep 1400 ms after its
	own. onFrame flushes a burst 0.25 s after the text appears, so in
	both cases the reader had already spoken by the time the claim
	landed. A claim cannot un-say a line; that is why 2.11.93 changed
	nothing he could hear.

	quietUntil is the only gate that applies here, because flushBurst
	tests it on the way to speaking. hotkeys.lua already uses it for
	this exact purpose - keeping a pilot panel off a selection
	announcement. The one thing missing was a window that starts at the
	HOVER, before the game has drawn anything, which is what this sets.

	ST.prev and ST.lastBurst are both assigned before that test, so the
	text is still captured while the reader is quiet - which is what
	the two callers read. Quieting loses nothing but the second voice.

	A force left over from an earlier key press is cleared with it: his
	transcript's first duplicate is move()'s forceUntil still running
	when Enter arrived, making the reader say a tooltip over the list.
--]]
function ITBScreenText.hush(seconds)
	local untilTime = now() + (seconds or 1.2)
	if untilTime > ST.quietUntil then ST.quietUntil = untilTime end
	ST.forceUntil = 0
	return ST.quietUntil
end

--[[
	2.11.70: RUN SOMETHING WITHOUT RECORDING WHAT IT ASKS FOR.

	    "in the defence shield region, the mod was reading that on e of
	     the objective is to kill at least 5 veks although that is not
	     right"

	It was reading it because the mod had put it there itself. His 08:39
	log, in order:

	    08:39:24  R.S.T. Quake Fence ... Kill at least 5 Enemies
	    08:39:33  (R pressed) an objective reads as { text=
	              Bonus_Simple_Kill_Five param1=5 ... }
	    08:39:44  burst: Kill at least 5 Enemies | Emergency Batteries |
	              Protect the Emergency Batteries | CATACLYSM | ...
	    08:39:56  arrow objective set for Fox Plateau: Kill at least 5
	              Enemies | Protect the Emergency Batteries

	Asking a Mission for its objective list builds Objective values, and
	turning "Bonus_Simple_Kill_Five" with its count into "Kill at least
	5 Enemies" is a GetText call. This module wraps GetText to learn
	what is ON SCREEN, so the mod's own question was recorded as though
	the game had drawn it - and from then on it was read against every
	region he arrowed to.

	ITBScreenText.raw has guarded against this since it was written, by
	bumping the same counter. This exposes it, so any call INTO the game
	that may resolve text can be wrapped the same way.
--]]
function ITBScreenText.quiet(fn, ...)
	ST.muted = ST.muted + 1
	local ok, a, b, c = pcall(fn, ...)
	ST.muted = ST.muted - 1
	if not ok then return nil end
	return a, b, c
end

--[[
	Was this text id spoken in the last few seconds?
--]]
function ITBScreenText.spokenRecently(id, within)
	local at = ST.lastSpokenIds and ST.lastSpokenIds[id]
	return at ~= nil and (now() - at) <= (within or 4)
end

function ITBScreenText.onFrame()
	local done = ST.frame
	ST.frame = {}
	ST.order = 0

	for key, e in pairs(done) do
		if ST.prev[key] == nil then
			if ST.burst == nil then
				ST.burst = { items = {}, seen = {}, started = now() }
			end
			if not ST.burst.seen[key] then
				ST.burst.seen[key] = true
				ST.burst.items[#ST.burst.items + 1] = e
			end
		end
	end

	ST.prev = done

	if ST.burst and (now() - ST.burst.started) > 0.25 then
		flushBurst()
	end
end

-- ------------------------------------------------------------------ keys

-- The most recent window or message that is still on screen - what F8
-- reads. Much shorter than the whole screen.
function ITBScreenText.readLatest()
	local still = {}
	for _, e in ipairs(ST.lastBurst or {}) do
		if ST.prev[e.key] then still[#still + 1] = e end
	end
	table.sort(still, function(a, b) return a.order < b.order end)

	local parts = joinEntries(still)
	if #parts == 0 then
		ITBSpeech.say("No new window on screen. Shift F8 reads the whole screen.")
		return
	end
	ITBSpeech.say(speakable(parts))
end

-- Everything the game is drawing right now, in drawing order.
function ITBScreenText.readScreen()
	local parts = joinEntries(sortedVisible(ST.prev))
	if #parts == 0 then
		ITBSpeech.say("No readable text on screen")
		return
	end
	ITBSpeech.say(speakable(parts))
end

function ITBScreenText.toggle()
	ST.enabled = not ST.enabled
	ITBSpeech.say(ST.enabled and "Automatic dialog reading on"
	                         or  "Automatic dialog reading off")
end

return ITBScreenText
