-- ITB Access - the game's own hotkeys (0.92.0)
--
-- Principle: the game's hotkeys are never intercepted. The game performs
-- the action exactly as it always does; this module then reads what
-- changed and says it.
--
-- Bindings are read live from Settings.hotkeys through the HOTKEY enum,
-- not hardcoded, so a rebound key keeps working.
--
-- Sources, all base game or core loader - not memedit:
--   * selection: the core loader fires PawnSelected every frame the value
--     of Board:GetSelectedPawnId() changes (altered/skills.lua), so it
--     catches A S D, Tab, Z X, F G H and mouse clicks alike
--   * arming: pawn:IsWeaponArmed() and pawn:GetArmedWeaponId(), as used by
--     the game's own tutorial (missions/mission_tutorial.lua). Id 0 is
--     Move, 1 and 2 are the weapons, 50 is Repair (modapi/pawn.lua)

ITBHotkeys = {
	lastPawnId   = nil,
	lastArmed    = nil,
	held         = {},
}

local say  = function(t, i) ITBSpeech.say(t, i) end
local sayf = function(...)  ITBSpeech.sayf(...) end

local function inMission()
	return ITBBoard ~= nil and ITBBoard.inMission()
end

-- Live keycode for a named game hotkey, or nil.
local function hk(name)
	local ok, code = pcall(function()
		return Settings.hotkeys[HOTKEY[name]]
	end)
	if ok and type(code) == "number" and code ~= 0 then return code end
	return nil
end

--[[
	2.10.64: EVERY KEY THE GAME HAS BOUND, FROM HIS OWN SETTINGS.

	    "no also f,g,h are used by the game to select deploid units,
	     and m is used to mute so stop using keys that the game uses"

	Three times now a mod key has landed on a game key, and every time
	I picked it by looking at what the MOD had already taken. That is
	the wrong table. This one reads the right table - his own
	Settings.hotkeys, through the HOTKEY enum the loader exposes - so
	the clash list comes from his install rather than from my memory
	of a wiki page.

	It only REPORTS. Unbinding a mod key the player may be relying on,
	on the strength of a list read at load, is the mod deciding
	something that is his to decide; and a key the game has bound still
	reaches the game whenever the mod's handler returns false. So the
	log names them and the next session settles what moves.
--]]
--[[
	2.13.0: A KEYCODE SAID OUT LOUD.

	    "make the hot keys screen accessible"

	That screen is a list of twenty actions and the key each one is on,
	and the key is the whole point of it. "Select Mech 1, 97" is no use;
	"Select Mech 1, A" is the answer to the question he opened the screen
	to ask.

	Names come out of SDLKeycodes rather than from a table of numbers
	here, so this follows whatever the loader's own lookup says. Built a
	pair at a time, as mapprobe's keyName is and for the reason recorded
	there: a field this install does not have is nil, and a nil key in a
	table constructor is a runtime error that a surrounding pcall would
	turn into silence.
--]]
local NAMED_KEYS = {
	{ "BACKSPACE", "Backspace" }, { "TAB", "Tab" },
	{ "RETURN", "Enter" }, { "RETURN2", "Enter" },
	{ "ESCAPE", "Escape" }, { "SPACE", "Space" },
	{ "DELETE", "Delete" }, { "INSERT", "Insert" },
	{ "HOME", "Home" }, { "END", "End" },
	{ "PAGEUP", "Page Up" }, { "PAGEDOWN", "Page Down" },
	{ "ARROW_UP", "Up arrow" }, { "ARROW_DOWN", "Down arrow" },
	{ "ARROW_LEFT", "Left arrow" }, { "ARROW_RIGHT", "Right arrow" },
	{ "CTRL_LEFT", "Left Ctrl" }, { "CTRL_RIGHT", "Right Ctrl" },
	{ "SHIFT_LEFT", "Left Shift" }, { "SHIFT_RIGHT", "Right Shift" },
	{ "ALT_LEFT", "Left Alt" }, { "ALT_RIGHT", "Right Alt" },
	{ "GUI_LEFT", "Left Windows" }, { "GUI_RIGHT", "Right Windows" },
	{ "CAPSLOCK", "Caps Lock" },
}

function ITBHotkeys.keyWord(code)
	local n = tonumber(code)
	if n == nil or n == 0 then return "nothing" end

	local keys = rawget(_G, "SDLKeycodes")
	if type(keys) == "table" then
		for _, pair in ipairs(NAMED_KEYS) do
			local c = rawget(keys, pair[1])
			if c ~= nil and n == c then return pair[2] end
		end
		-- F1 to F12, by name, so no arithmetic on a base that could move.
		for i = 1, 12 do
			local c = rawget(keys, "F" .. i)
			if c ~= nil and n == c then return "F" .. i end
		end
	end

	-- Anything printable is said as the character itself, and a letter
	-- is said as a capital because that is how the screen prints it.
	if n >= 33 and n <= 126 then
		return string.upper(string.char(n))
	end

	return "key number " .. tostring(n)
end

--[[ The keycode a named game action is on, or nil. hk is local; this is
     the same thing for the hotkey screen module to use. --]]
function ITBHotkeys.binding(name)
	return hk(name)
end

function ITBHotkeys.gameBoundKeys()
	local out = {}
	local names = rawget(_G, "HOTKEY")
	if type(names) ~= "table" then return out, "HOTKEY enum not available" end

	for name in pairs(names) do
		local code = hk(name)
		if code ~= nil then
			out[code] = out[code] and (out[code] .. ", " .. name) or name
		end
	end
	return out, nil
end

--[[
	The mod's own plain-letter bindings, named where they are declared
	so this list cannot drift away from the chain it describes. The
	Ctrl layer is deliberately absent: the game binds nothing to Ctrl.
--]]
ITBHotkeys.MOD_PLAIN_KEYS = {
	"i", "b", "u", "e", "t", "o", "w", "p", "y", "v", "k", "l", "n",
}

--[[
	2.13.48: AND THE FUNCTION KEYS, WHICH THIS CHECK USED TO SKIP.

	It reported "no plain mod key collides with one of them" in the same
	log that listed "1073741892=TOGGLE_FULLSCREEN" among the game's
	bindings - and 1073741892 is F11, which the mod was using for the
	screen-text toggle. The check was right about the letters and blind
	to everything else, so the one clash that could put the game into
	full screen, and with it stop every reading taken off the screen,
	went unnamed through every log it appeared in.

	A list of which function keys the mod claims, so this cannot drift
	from the chain in init.lua either.
--]]
ITBHotkeys.MOD_FUNCTION_KEYS = {
	"F1", "F2", "F3", "F4", "F5", "F6", "F7", "F8", "F9", "F10",
}

function ITBHotkeys.reportKeyClashes()
	local bound, why = ITBHotkeys.gameBoundKeys()
	if why ~= nil then
		LOGF("ITB Hotkeys: the game's bindings could not be read (%s), so "
			.. "no clash list this session", why)
		return
	end

	local taken = {}
	local function sweep(list, upper)
		for _, name in ipairs(list) do
			local code = SDLKeycodes and SDLKeycodes[name]
			if type(code) == "number" and bound[code] ~= nil then
				taken[#taken + 1] = string.format(
					"%s (the game uses it for %s)",
					upper and name:upper() or name, bound[code])
			end
		end
	end
	sweep(ITBHotkeys.MOD_PLAIN_KEYS, true)
	sweep(ITBHotkeys.MOD_FUNCTION_KEYS, false)

	local all = {}
	for code, name in pairs(bound) do
		all[#all + 1] = string.format("%s=%s", tostring(code), name)
	end
	table.sort(all)

	LOGF("ITB Hotkeys: the game has %d key(s) bound: %s",
		#all, table.concat(all, " "))

	if #taken == 0 then
		LOGF("ITB Hotkeys: no mod key, letter or function key, collides with one of them")
	else
		LOGF("ITB Hotkeys: %d mod key(s) COLLIDE with the game: %s",
			#taken, table.concat(taken, "; "))
	end
end

local function isPlayerTurn()
	local ok, v = pcall(function() return Game:GetTeamTurn() == TEAM_PLAYER end)
	return ok and v == true
end

local function selectedPawn()
	local ok, p = pcall(function() return Board:GetSelectedPawn() end)
	if ok then return p end
	return nil
end

--[[
	Does the game say this mech's move can be taken back?

	1.96.0: this used to be declared at line 247, BELOW describeUnit, which
	calls it. A Lua local is only visible after its declaration, so inside
	describeUnit the name resolved to the global undoPossible, which is
	nil - and describeUnit is always called inside pcall, so the error was
	swallowed and the player simply heard nothing. Across the logs that is
	300-odd pawn selections that said nothing at all. Declared here, above
	its only two users.
--]]
local function undoPossible(pawn)
	if pawn == nil then return nil end
	local ok, v = pcall(function() return pawn:IsUndoPossible() end)
	if ok and type(v) == "boolean" then return v end
	return nil
end

local function describeUnit(pawn)
	local parts = { ITBBoard.pawnName(pawn) }

	local ok, sp = pcall(function() return pawn:GetSpace() end)
	if ok and sp then parts[#parts + 1] = ITBBoard.label(sp) end

	parts[#parts + 1] = ITBBoard.healthPhrase(pawn)

	local mv = ITBBoard.pawnGet(pawn, "GetMoveSpeed")
	if mv then parts[#parts + 1] = "move " .. tostring(mv) end

	if undoPossible(pawn) == true then parts[#parts + 1] = "move can be undone" end

	if ITBBoard.pawnIs(pawn, "IsGrappled") then
		parts[#parts + 1] = "webbed, cannot move but can still attack"
	end

	-- Turn state, from the game (IsActive) and the mod's move record.
	if ITBWeapons then
		if ITBWeapons.canAct(pawn) == false then
			parts[#parts + 1] = "turn over"
		elseif ITBWeapons.hasMoved(pawn) then
			parts[#parts + 1] = "has moved, can still attack"
		end
	end

	return table.concat(parts, ", ")
end

-- ------------------------------------------------------------ selection

local function deploying()
	return ITBDeploy ~= nil and ITBDeploy.isActive()
end

local function onPawnSelected(pawn)
	if pawn == nil or not inMission() then return end

	-- During deployment a selected mech is the one about to be placed, and
	-- is usually still off the board, so its position means nothing.
	if deploying() then
		ITBSpeech.say(ITBDeploy.statusLine())
		return
	end

	pcall(function()
		LOGF("ITB Hotkeys: game selected pawn %s (%s)",
			tostring(pawn:GetId()), ITBBoard.pawnName(pawn))
	end)

	local ok, sp = pcall(function() return pawn:GetSpace() end)
	if ok and sp then ITBBoard.cursor = sp end

	-- A different unit ends any targeting that belonged to the old one.
	if ITBWeapons and ITBWeapons.isActive() and ITBWeapons.pawn ~= pawn then
		ITBWeapons.cancel(nil)
	end

	say(describeUnit(pawn))

	-- The pilot panel that opens with the selection repeats this.
	if ITBScreenText then ITBScreenText.quietUntil = os.clock() + 0.8 end
end

-- -------------------------------------------------------------- arming

local function weaponLabel(pawn, id)
	if id == 50 then return "Repair" end

	local ok, w = pcall(function() return pawn:GetPoweredWeapons() end)
	if ok and type(w) == "table" and w[id] then
		local wid   = w[id]
		local skill = rawget(_G, wid)
		if type(skill) == "table" and type(skill.GetName) == "function" then
			local okn, n = pcall(function() return skill:GetName() end)
			if okn and n and n ~= "" then return tostring(n) end
		end
		return tostring(wid)
	end
	return "weapon " .. tostring(id)
end

local function onArmedChanged(pawn, id, previous)
	if pawn == nil then return end

	LOGF("ITB Hotkeys: armed weapon changed %s -> %s",
		tostring(previous), tostring(id))

	-- Weapon armed: 1 or 2 from the game's number keys, 50 from Repair.
	if id == 1 or id == 2 or id == 50 then
		if ITBWeapons then
			ITBWeapons.enterTarget(pawn, id, weaponLabel(pawn, id))
		end
		return
	end

	-- Back to Move (0) or nothing armed: a weapon was put away.
	local wasWeapon = (previous == 1 or previous == 2 or previous == 50)
	if wasWeapon then
		local justFired = ITBWeapons and ITBWeapons.justFired
			and (os.clock() - ITBWeapons.justFired) < 1.5

		if ITBWeapons and ITBWeapons.isActive() then
			ITBWeapons.cancel(nil)
		end

		-- After our own confirm the disarm is expected; stay quiet.
		if not justFired then say("Weapon disarmed", false) end
	end
end

--[[
	Arming has no event of its own, so it is watched once per frame. The
	calls are two cheap reads on the selected pawn.
--]]
local function watchFrame()
	if not inMission() then
		ITBHotkeys.lastPawnId = nil
		ITBHotkeys.lastArmed  = nil
		-- One reset per BATTLE, so what was seen in the last battle must
		-- not be believed in the next one.
		ITBHotkeys.resetSeen  = nil
		return
	end

	--[[
		When a mission was last on screen. Reset Turn is a game load from
		inside a mission, so this is how the PostLoadGame hook tells a
		reset from loading a saved game off the main menu: a reset has a
		mission still being drawn a fraction of a second earlier, a load
		from the menu does not. It is the mod loader's own test for the
		same thing, kept to a clock reading rather than its mission table.
	--]]
	ITBHotkeys.inMissionAt = os.clock()

	local pawn = selectedPawn()
	local pid, aid = nil, nil

	if pawn then
		pcall(function()
			pid = pawn:GetId()
			if pawn:IsWeaponArmed() then aid = pawn:GetArmedWeaponId() end
		end)
	end

	if pid ~= ITBHotkeys.lastPawnId then
		-- Selection changes are announced by the PawnSelected hook; just
		-- resynchronise the arming state without speaking.
		ITBHotkeys.lastPawnId = pid
		ITBHotkeys.lastArmed  = aid
		if aid == 1 or aid == 2 or aid == 50 then
			onArmedChanged(pawn, aid, nil)
		end
		return
	end

	if aid ~= ITBHotkeys.lastArmed then
		local previous = ITBHotkeys.lastArmed
		ITBHotkeys.lastArmed = aid
		onArmedChanged(pawn, aid, previous)
	end
end

-- ------------------------------------------------ keys without an event

--[[
	Weapon 1 / Weapon 2 / Repair.

	The key still goes to the game untouched. If the game arms the weapon,
	the frame watcher picks that up and targeting starts from there. But
	the game only arms a weapon on a SELECTED mech, and moving with v does
	not select anything - so if nothing has been armed shortly after the
	key, targeting starts anyway on the most sensible mech.
--]]
--[[
	Why the game said no, in the game's own words.

	It explains itself on screen when it blocks an attack - his log has
	"Units in Smoke cannot attack or repair." and "SMOKE BLOCKING!" within
	a second of the refusal - so the explanation is found by what the
	words SAY, not by an id. A status the mod has never heard of still
	gets its reason read out, and the mod keeps no list of what blocks an
	attack, which is the point.
--]]
function ITBHotkeys.refusalReason()
	if ITBScreenText == nil or ITBScreenText.saying == nil then return nil end
	for _, phrase in ipairs({ "cannot attack", "can't attack", "blocking",
		"cannot use", "unable to attack" }) do
		local ok, said = pcall(ITBScreenText.saying, phrase)
		if ok and type(said) == "string" then return said end
	end
	return nil
end

local function afterWeaponKey(index, keyName)
	local sel = selectedPawn()
	local armed = nil
	pcall(function()
		if sel and sel:IsWeaponArmed() then armed = sel:GetArmedWeaponId() end
	end)

	LOGF("ITB Hotkeys: %s pressed - selected pawn %s, game armed %s",
		keyName,
		sel and tostring(sel:GetId()) or "none",
		tostring(armed))

	if ITBWeapons == nil then return end
	if deploying() then return end   -- no weapons before the battle starts
	if ITBWeapons.isActive() and ITBWeapons.index == index then return end

	--[[
		2.10.8: A GAME THAT WILL NOT ARM THE WEAPON IS SAYING NO.

		    "my mech was on a smoke tile, the game should prevent him from
		     attacking or reparing, but it was able to attack"

		It was, and this is where. His log:

		    18:41:48  Smoke Tile | Units in Smoke cannot attack or repair.
		    18:41:49  Weapon 1 pressed - selected pawn 0, game armed nil
		    18:41:49  game did not arm Weapon 1, starting targeting on pawn 0
		    18:41:49  SMOKE BLOCKING!
		    18:41:53  FireWeapon(6,2) index 1 on pawn 0
		    18:41:54  attack confirmed, Scarab (id 70) is gone

		The game refused, said why twice, and the mod started its own
		targeting anyway - then fired through Board:FireWeapon, which does
		not go near the interface the refusal lives in.

		The fallback itself is still needed: the game only arms a weapon on
		a SELECTED mech, and moving with v selects nothing, so a press with
		nothing selected has to be picked up here. What tells the two apart
		is whether the game had a mech in hand when it declined. Across the
		fourteen presses in that log the split is total:

		    thirteen  a pawn selected  ->  game armed 1    (or 50 for repair)
		    18:39:36  pawn none        ->  game armed nil  - nothing to arm
		    18:41:49  pawn 0           ->  game armed nil  - a real refusal

		So: no selection, carry on as before. A selection and still no
		weapon armed, and the game has said no - which is its word, not the
		mod's model of smoke, and so covers freezing, a spent turn and
		whatever is added later.

		Asked once more first, a beat later, in case the arming is simply
		slower than this key handler.
	--]]
	if sel ~= nil and armed == nil then
		modApi:scheduleHook(250, function()
			pcall(function()
				local nowArmed = nil
				pcall(function()
					if sel:IsWeaponArmed() then nowArmed = sel:GetArmedWeaponId() end
				end)
				if nowArmed ~= nil then
					LOGF("ITB Hotkeys: %s armed late (%s), leaving it to the "
						.. "frame watcher", keyName, tostring(nowArmed))
					return
				end

				local why = ITBHotkeys.refusalReason()
				LOGF("ITB Hotkeys: the game would not arm %s for the selected "
					.. "pawn %s - not overriding it%s", keyName,
					tostring(sel:GetId()),
					why and (" (" .. why .. ")") or "")
				if why then
					sayf("%s %s", why, "The game will not let this mech attack.")
				else
					sayf("The game will not arm %s for this mech.", keyName)
				end
			end)
		end)
		return
	end

	local pawn = ITBWeapons.pickPawn("game")
	if pawn == nil then
		say("No mech selected. Press A, S or D first.")
		return
	end

	LOGF("ITB Hotkeys: nothing selected and no weapon armed, starting "
		.. "targeting on pawn %s", tostring(pawn:GetId()))
	ITBWeapons.enterTarget(pawn, index, weaponLabel(pawn, index))
end

-- undoPossible is declared near the top of the file, above describeUnit,
-- which also calls it. Pawn:IsUndoPossible() is the game's own answer,
-- used by its tutorial (missions/mission_tutorial.lua). It matters here
-- because the mod moves mechs with FireWeapon rather than by clicking, and
-- the game does not record such a move as undoable.

--[[
	After an undo, read the mech once the game has finished undoing.

	Reading it immediately caught the mech mid-undo and announced "turn
	over" when the turn was not over at all (0.91.0 session). The game
	needs a moment to put the mech back and restore what it can do, so the
	state is read after that, not during it.
--]]
--[[
	1.96.0: afterUndo must CHECK before it claims anything.

	It used to say "Move undone" the moment it ran, which is how a player
	heard that his move had been undone while the mech had not moved an
	inch. Where the mech was standing when the key was pressed is recorded
	by the handler, and this compares it.
--]]
--[[
	The game's own UNDO MOVE button, pressed when the key alone did
	nothing (2.1.0).

	Same shape as Reset Turn, and for the same reason: the key is the
	player's normal way in, the button is the game's own control, and
	between the two of them the game has had every chance to act before
	the mod says a word about what happened. Buttons["undo"] is the
	game's (images.lua: Button(Rect2D(Location["undo_loc"], ...),
	"Button_Undo")), labelled "UNDO MOVE".
--]]
--[[
	2.7.0: THE BUTTON FALLBACK IS BACK, AIMED PROPERLY THIS TIME.

	2.4.0 removed it on the strength of a probe that had been missing the
	button by three pixels. With the measured aim point, the very first
	gesture worked (13 October):

		16:01:47  undo has a bad rectangle, aiming at the measured point
		          (287,87) instead of (233,88)
		16:01:47  BUTTON PROBE - gesture 1, a plain click
		16:01:50  BUTTON PROBE RESULT - gesture 1 (a plain click)
		          WORKED, Combat Mech now at (3,5)

	So a plain click presses the combat HUD's buttons after all, and the
	key is no longer the only way in. The key still goes first, because
	it is instant and needs no companion; the button is what happens when
	the key changes nothing.
--]]
--[[
	2.10.35: HAS **THIS** MECH GOT A MOVE TO TAKE BACK?

	    "pressing shift I can undo the movement correctly but press it a
	     2nd time will undo the movement of my previous mech who already
	     used his action which will allow me to use him again and again
	     for ever"

	An infinite-action exploit, and the mod is the whole of it.

	UNDO MOVE is one button for the whole board: it takes back whatever
	the game currently holds in its undo buffer, which is not necessarily
	the mech you have selected. tryUndoButton pressed it whenever the
	SELECTED mech had not moved back - and after the first undo that is
	exactly the state the board is in. So the second press found a mech
	sitting still, concluded the key had been ignored, and pressed the
	game's button, which obligingly took back the previous mech's move
	and handed that mech its turn again. Repeat forever.

	"Did the selected mech move back" was never the right question. The
	right one is whether the game is holding a move OF THIS MECH'S, and
	the game answers it: memedit exposes BoardPawn.GetUndoLoc, the tile
	the engine would put this pawn back on. No undo point, or an undo
	point where the pawn already stands, means there is nothing of its
	own to take back and the button must not be touched.

	Without memedit there is no such getter, so the question falls to
	ITBWeapons.hasMoved - which asks the game's IsMovementSpent first and
	only then the mod's own record. A mech that has not moved this turn
	has no move to undo either way.

	THE RULE, second half: the game refusing something is not the mod's
	to grant. It refused the second undo; the mod granted it.
--]]
local function ownUndoLoc(pawn)
	if pawn == nil then return nil, "no pawn" end

	local okl, lx, ly = pcall(function()
		local p = pawn:GetUndoLoc()
		return p.x, p.y
	end)
	if okl and type(lx) == "number" and type(ly) == "number"
		and lx >= 0 and ly >= 0 then
		return { x = lx, y = ly }, "GetUndoLoc"
	end
	return nil, "GetUndoLoc unavailable"
end

local function hasOwnUndo(pawn)
	local loc, how = ownUndoLoc(pawn)

	if loc ~= nil then
		local okp, now = pcall(function() return pawn:GetSpace() end)
		if okp and now ~= nil and now.x == loc.x and now.y == loc.y then
			return false, string.format(
				"%s says the undo tile is (%d,%d), where it already "
				.. "stands", how, loc.x, loc.y)
		end
		return true, string.format("%s says it would go back to (%d,%d)",
			how, loc.x, loc.y)
	end

	--[[
		No getter. A mech that has not moved has nothing to take back,
		and hasMoved asks the game before it asks the mod.
	--]]
	if ITBWeapons == nil or ITBWeapons.hasMoved == nil then
		return false, how .. " and no movement record either"
	end
	local moved = ITBWeapons.hasMoved(pawn) == true
	return moved, string.format("%s; this mech has%s moved this turn",
		how, moved and "" or " not")
end

--[[
	2.10.40: every mech's state on one line, for the undo question.

	Asked twice per press - immediately and a second later - so the two
	lines can be read against each other. Nothing here changes anything;
	it is all getters, and every one of them is the game's own answer.
--]]
local function undoAudit(why)
	if Board == nil then return end

	local ids = {}
	pcall(function()
		for _, id in ipairs(extract_table(Board:GetPawns(TEAM_MECH))) do
			ids[#ids + 1] = id
		end
	end)
	if #ids == 0 then return end

	local parts = {}
	for _, id in ipairs(ids) do
		local pawn = Board:GetPawn(id)
		if pawn then
			local tile = "?"
			pcall(function() tile = ITBBoard.label(pawn:GetSpace()) end)

			local undoLoc = "none"
			pcall(function()
				local p = pawn:GetUndoLoc()
				undoLoc = string.format("(%d,%d)", p.x, p.y)
			end)

			local spent = "?"
			pcall(function()
				spent = tostring(pawn:IsMovementSpent())
			end)

			parts[#parts + 1] = string.format(
				"%s id %s at %s [active %s, undoPossible %s, undoLoc %s, "
				.. "moveSpent %s, fired %s]",
				ITBBoard.pawnName(pawn), tostring(id), tile,
				tostring(ITBWeapons and ITBWeapons.canAct(pawn)),
				tostring(undoPossible(pawn)), undoLoc, spent,
				tostring(ITBWeapons ~= nil
					and ITBWeapons.fired[id] ~= nil))
		end
	end

	LOGF("ITB Hotkeys: undo audit %s - %s", tostring(why),
		table.concat(parts, " | "))
end

--[[
	2.10.65: SHARED, BECAUSE THE UNDO KEY IS THE WRONG PLACE TO WATCH.

	    "if in my turn I move a mech the 1st time than I use an action
	     with it, pressing shift will behave correctly and it will
	     prevent me form undoing the move or to hit again, but if I
	     move my 2nd mech and my 3rd and I use action shift will let me
	     undo the move although the action is done"

	His 09:4x turn has it exactly, and the audit on the key cannot see
	why, because by then the damage is done. What it DOES show:

	    Combat Mech    id 0 at B2 [active false, undoPossible TRUE,
	                   undoLoc (6,4), moveSpent true,  fired true]
	    Cannon Mech    id 1 at E3 [active false, undoPossible false,
	                   undoLoc (4,3), moveSpent false, fired true]
	    Artillery Mech id 2 at E7 [active false, undoPossible TRUE,
	                   undoLoc (0,4), moveSpent true,  fired true]

	and a second later the Artillery Mech is back at D8, its undoLoc,
	active again. All three had fired. Two were still undoable.

	Two things follow from those three lines alone:

	  undoPossible is exactly moveSpent, in every mech, every time.
	  Whether the mech has FIRED does not enter into it. So the game
	  is not failing to notice the attack - it is failing to retire
	  the MOVE, and the attack was never what cleared it.

	  The mod does not do this. "undo pressed ... noted, not acted on"
	  is in the same log, and "the undo key moved the mech back on its
	  own" is the mod finding out afterwards. THE RULE holds: the game
	  is allowing it, so the mod warns and does not refuse.

	What is missing is WHEN each mech's undo stops being possible, and
	the undo key is far too late to see it. So the audit now runs
	around the mod's own FireWeapon as well - before, and after it
	settles - and the next log will name the call that clears it for
	one mech and not the others.

	The suspect is written down already, in the Reset Turn note further
	down this file: the mod's attacks go through pawn:FireWeapon
	directly, and that note records them as failing to fill the undo
	buffer the way the game's own UI attack does.
--]]
ITBHotkeys.undoAudit = undoAudit

local function tryUndoButton()
	local pawn = selectedPawn()
	local was  = ITBHotkeys.undoFrom
	if pawn == nil or was == nil then return end

	-- Already back? Then the key did it and the button is not needed.
	local okp, now = pcall(function() return pawn:GetSpace() end)
	if okp and now ~= nil and (now.x ~= was.x or now.y ~= was.y) then
		LOG("ITB Hotkeys: the undo key moved the mech back on its own")
		return
	end

	--[[
		The mech sitting still is not proof the key was ignored. It is
		also what a mech with nothing to undo looks like, and pressing
		the board's UNDO MOVE then takes back somebody else's move.
	--]]
	local mine, why = hasOwnUndo(pawn)
	if not mine then
		LOGF("ITB Hotkeys: not pressing UNDO MOVE - %s, so there is no "
			.. "move of this mech's to take back and the button would "
			.. "undo another mech's", why)
		ITBHotkeys.undoRefused = true
		return
	end
	LOGF("ITB Hotkeys: this mech does have a move to take back (%s)", why)

	if ITBUiButtons == nil or ITBUiButtons.liveByKey == nil then return end
	local ok, entry = pcall(ITBUiButtons.liveByKey, "undo")
	if not ok or entry == nil then
		LOG("ITB Hotkeys: the UNDO MOVE button has no usable rect")
		return
	end

	LOG("ITB Hotkeys: the undo key changed nothing, pressing the game's "
		.. "own UNDO MOVE button")
	pcall(function() ITBUiButtons.press(entry) end)
end

local function afterUndo()
	local pawn = selectedPawn()
	if pawn == nil then
		say("Undo")
		return
	end

	local id = pawn:GetId()
	local okp, now = pcall(function() return pawn:GetSpace() end)
	local was = ITBHotkeys.undoFrom

	LOGF("ITB Hotkeys: after undo, pawn %s at (%s,%s), was at (%s,%s), "
		.. "IsActive %s",
		tostring(id),
		okp and tostring(now.x) or "?", okp and tostring(now.y) or "?",
		was and tostring(was.x) or "?", was and tostring(was.y) or "?",
		tostring(ITBWeapons and ITBWeapons.canAct(pawn)))

	if okp and now ~= nil and was ~= nil
		and now.x == was.x and now.y == was.y then
		--[[
			2.10.35: say WHICH of the two silences this is.

			The mech standing still means one of two quite different
			things, and running them together is what hid the exploit:
			either the game was asked and declined, or this mech had
			nothing to undo in the first place and the mod rightly did
			not press the board's button on its behalf.
		--]]
		if ITBHotkeys.undoRefused then
			sayf("%s has no move to take back. Anything you undo now "
				.. "would be another mech's, so the mod left it alone.",
				ITBBoard.pawnName(pawn))
		else
			-- Nothing moved, so nothing is claimed. The game was given
			-- the key and its own button and did not put the mech back;
			-- that is the whole of what the mod knows, and all it says.
			sayf("%s is still at %s. The game did not undo the move.",
				ITBBoard.pawnName(pawn), ITBBoard.label(now))
		end
		return
	end

	--[[
		2.10.90: AND WHETHER THAT MECH HAD ALREADY ATTACKED.

		    "I moved my ranger mech and I hit, I pressed shift the game
		     undo the move (wrong behavior)"

		His 20:04 log, the whole press:

		    20:04:25  after FireWeapon on pawn 2 settled - Artillery
		              Mech id 2 at E8 [active false, undoPossible true,
		              undoLoc (1,3), moveSpent true, fired true]
		    20:04:30  undo pressed for Artillery Mech at (0,3); the game
		              says IsUndoPossible true - noted, not acted on
		    20:04:31  the undo key moved the mech back on its own
		    20:04:33  after undo, pawn 2 at (1,3), was at (0,3)

		The mod pressed nothing. The game took the key and put the mech
		back by itself, so refusing it is not this mod's to do - that is
		the half of the rule that would leave him unable to use a thing
		the game is offering.

		What the mod can do is stop leaving out the part he cannot see.
		"Move undone, back at E7" is true and incomplete: the mech has
		already fired this turn, which is the whole reason he thinks the
		undo should not have been allowed. So the sentence says it.

		The same audit kills the signal this was going to be built on:
		undoPossible reads TRUE after firing, for both mechs, so it
		never distinguished a mech that may undo from one that may not.
	--]]
	local firedToo = false
	pcall(function()
		local rec = ITBWeapons and ITBWeapons.fired and ITBWeapons.fired[id]
		firedToo = rec ~= nil
	end)

	-- The game gave the move back, so the mod does too.
	if ITBWeapons then ITBWeapons.clearMoved(pawn) end
	sayf("Move undone. %s is back at %s.%s", ITBBoard.pawnName(pawn),
		(okp and now) and ITBBoard.label(now) or "its starting tile",
		firedToo and " It has already attacked this turn." or "")

	modApi:scheduleHook(500, function()
		pcall(function()
			local now = Board and Board:GetPawn(id)
			if now == nil then return end
			LOGF("ITB Hotkeys: after undo settled, pawn %s IsActive %s",
				tostring(id), tostring(ITBWeapons and ITBWeapons.canAct(now)))
			say(describeUnit(now), false)
		end)
	end)
end

-- ------------------------------------------------------------ reset turn

--[[
	Reset Turn, 1.97.0.

	This used to say "Turn reset" 400 ms after the key, whatever had
	happened - the same lie that was removed from Undo Move, on a key that
	had never once been seen to work in any log of this project.

	What the game actually does, in its own words (text.lua):

		TipText_ResetTurn = "Go back in time to the start of the current
		turn. Available after taking at least one action. You can only do
		this once per battle."

	So three things are true of it, and the mod now respects all three.

	1. IT IS RATIONED, and the game says so on its own button: the label
	   is Button_UndoTurn ("RESET TURN") while it is there and
	   Button_UndoTurnUsed ("RESET USED") once it is spent. Both go
	   through GetText every frame, which screentext records - the
	   8 October log has "Button_UndoTurn=RESET TURN" sitting in a text
	   burst. Asking the screen is asking the game.

	2. IT ASKS FIRST. The confirmation is the standard Yes/No box
	   (Reset_Turn, title "Reset Time"), which dialog.lua already finds
	   and answers, so Enter means yes here as everywhere else.

	3. THE GAME ANNOUNCES IT. Reset Turn is not a rewind of the mod's
	   bookkeeping, it is the engine RELOADING the start of the turn. The
	   mod loader relies on exactly that:

		-- modApiExt_internal.mission is only updated in missionUpdateHook
		-- ... So if it's available, we must be loading from inside of a
		-- mission, which only happens when the player uses reset turn.

	   So a PostLoadGame while a mission is on screen IS the reset, and
	   that - not a timer - is what the mod waits for before saying a
	   word. Which is also why Reset Turn works at all even though Undo
	   Move does not: it never consults the undo buffer that the mod's
	   FireWeapon moves fail to fill.
--]]
--[[
	1.99.0: remembered, not asked on the spot.

	ITBScreenText.visible only covers the ids the game fetched on the LAST
	frame, and the combat HUD's text is cached - so asking at the moment
	the key is pressed usually answers "unknown" even though the button is
	plainly there. watchFrame records whichever of the two labels it sees
	while a mission is on screen, and the memory is dropped when the
	mission ends, so it can never carry into the next battle.
--]]
local function resetState()
	local seen = ITBHotkeys.resetSeen
	if seen == nil then return "unknown" end
	return seen.state
end

-- Called every frame of a mission; cheap, two table lookups.
local function noteResetButton()
	if ITBScreenText == nil then return end
	if ITBScreenText.visible("Button_UndoTurnUsed") then
		ITBHotkeys.resetSeen = { state = "used", at = os.clock() }
	elseif ITBScreenText.visible("Button_UndoTurn") then
		ITBHotkeys.resetSeen = { state = "available", at = os.clock() }
	end
end

-- The engine has reloaded the turn. Said once, by the game's own event.
local function onResetHappened()
	ITBHotkeys.resetAsked = nil
	-- 2.11.9: when it landed, so the revival warning can stay quiet
	-- for the frames after it. See watchRevival in weapons.lua.
	ITBHotkeys.resetAt = os.clock()
	if ITBWeapons then pcall(ITBWeapons.clearMoved, nil) end
	--[[
		2.10.95: AND THE ATTACKS ARE UNDONE TOO.

		His 21:45 log, the moment the reset landed:

		    21:45:23  Triggering voice id Mission_ResetTurn
		    21:45:23  Cannon Mech (pawn 1) attacked this turn, was marked
		              spent by the game, and is active again
		    21:45:23  Combat Mech (pawn 0) attacked this turn, was marked
		              spent by the game, and is active again
		    21:45:24  burst: RESET USED

		Both warnings are false. A reset is the engine putting the whole
		turn back, so those mechs have not attacked this turn any more -
		and telling him that moving one now would be "a second action" is
		the opposite of true.

		watchRevival clears its record when Game:GetTurnCount() changes,
		and a reset returns to the SAME turn, so the record survived the
		one event that should empty it. It is emptied here, where the
		game has just said the turn is back.
	--]]
	if ITBWeapons then
		pcall(function()
			ITBWeapons.fired   = {}
			ITBWeapons.revived = {}
		end)
	end
	LOG("ITB Hotkeys: PostLoadGame inside a mission - the turn was reset")
	say("Turn reset. Every mech is back where it started this turn.")
	if ITBBoard then pcall(ITBBoard.readUnits) end
end

--[[
	1.98.0: THE RESET KEY DOES NOT REACH THE GAME, SO THE BUTTON IS USED.

	The 12 October log settles it. The mech had moved and attacked, so the
	game's "available after taking at least one action" rule was satisfied,
	and the game was still drawing RESET TURN rather than RESET USED:

		21:55:29  FireWeapon(4,3) index 0 ... move confirmed at (4,3)
		21:55:34  FireWeapon(5,3) index 1 ... Scorpion health 3 -> 1
		21:55:41  Reset Turn pressed, the game's button says available
		21:55:42  reset asked but no box and no reload

	No Reset Time box, no reload, twice in one mission. Nothing in the
	game's Lua or the loader's handles that hotkey, so whatever the engine
	does with it, it is not opening the reset. Guessing at a reason - which
	1.97.0 did, out loud, and got wrong - is no good to anybody.

	What the game certainly does accept is its own button. The mod already
	finds it exactly: the probe reported

		undoTurn label=Button_UndoTurn text="RESET TURN" rect=(452,10) 140x40

	and clicks on buttons found that way work in the same logs
	(escape_menu at (490,414) opened the main menu). So the key is given
	its chance first, and if the game has not responded, the mod presses
	the game's own RESET TURN button.
--]]
--[[
	2.7.0: RESET TURN is pressed again, at its measured centre.

	Ctrl L settled the question this rested on: a plain click DOES press
	these buttons, once it lands on them. So the mod gives the key its
	moment and then presses the game's own button, aimed at the centre of
	the frame the game draws rather than the registry's rectangle.

	If the box still does not open with a click landing on the button,
	then the button is disabled and the game is refusing the reset - and
	that is worth knowing plainly rather than guessing at.
--]]
local function clickResetButton()
	if ITBUiButtons == nil or ITBUiButtons.liveByKey == nil then return false end

	local ok, entry = pcall(ITBUiButtons.liveByKey, "undoTurn")
	if not ok or entry == nil then
		LOG("ITB Hotkeys: the RESET TURN button has no usable rect in the "
			.. "game's button registry")
		return false
	end

	LOG("ITB Hotkeys: the key did nothing, pressing the game's own "
		.. "RESET TURN button")
	local pressed = false
	pcall(function() pressed = ITBUiButtons.press(entry) == true end)
	return pressed
end

local function tryResetButton()
	if ITBHotkeys.resetAsked == nil then return end
	if ITBDialog and ITBDialog.isOpen() then
		LOG("ITB Hotkeys: reset asked, the Reset Time box is open")
		return
	end

	if not clickResetButton() then
		ITBHotkeys.resetAsked = nil
		say("The reset did not open, and the game's RESET TURN button "
			.. "is not reachable from here.")
	end
end

--[[
	Last word, after the button has had its chance too. Still nothing is
	claimed: this only reports what the game did not do.
--]]
local function afterReset()
	if ITBHotkeys.resetAsked == nil then return end
	if ITBDialog and ITBDialog.isOpen() then return end

	ITBHotkeys.resetAsked = nil
	local state = resetState()
	LOGF("ITB Hotkeys: reset asked, key and button both tried, no box "
		.. "and no reload; the game's button says %s", state)
	if state == "used" then
		say("Reset already used this battle.")
	else
		say("The game did not open the reset, even with its own button "
			.. "pressed. The reset is not available right now.")
	end
end

--[[
	Runs AFTER the game has had the key. Nothing is consumed: every branch
	returns false so the game's own handling is untouched.
--]]
local function onKeyDown(keycode)
	if sdlext.isConsoleOpen() then return false end
	if not inMission() then return false end

	-- Held modifier keys repeat; announce once per press.
	if ITBHotkeys.held[keycode] then return false end

	if keycode == hk("WEAPON1") then
		ITBHotkeys.held[keycode] = true
		modApi:scheduleHook(200, function() pcall(afterWeaponKey, 1, "Weapon 1") end)

	elseif keycode == hk("WEAPON2") then
		ITBHotkeys.held[keycode] = true
		modApi:scheduleHook(200, function() pcall(afterWeaponKey, 2, "Weapon 2") end)

	elseif keycode == hk("REPAIR") then
		ITBHotkeys.held[keycode] = true
		modApi:scheduleHook(200, function() pcall(afterWeaponKey, 50, "Repair") end)

	elseif keycode == hk("END_TURN") then
		ITBHotkeys.held[keycode] = true
		-- The same key confirms deployment (EndTurn_Description, text.lua).
		if deploying() then
			say("Confirming deployment")
		elseif isPlayerTurn() then
			say("Ending turn")
		end

	elseif keycode == hk("UNDO_MOVE") then
		--[[
			1.96.0: the game's answer is the only answer, and it is given
			once.

			Pawn:IsUndoPossible() is the game saying whether this move can
			be taken back. When it says no, that is the end of it: the mod
			used to say so and then schedule afterUndo anyway, which
			announced "Move undone" 300 ms later whether anything had been
			undone or not.

			Across every log of this project that call has returned false
			twelve times out of twelve, and no mech has ever actually
			moved back. The reason is in how the mod moves: it moves
			through FireWeapon, the skill pathway, and the engine's undo
			buffer is filled by the player's own click-and-drag pathway.
			So there is genuinely nothing to undo - the mod's own way of
			moving never created an undo point.

			That is a real limitation, not something to paper over, so the
			player is told plainly rather than told "Move undone".
		--]]
		--[[
			2.1.0: THE GAME DECIDES, THE MOD REPORTS. NOTHING IS JUDGED
			IN ADVANCE.

			2.0.2 moved a mech by clicking the tile - the player's own
			route, the game's own input - and the answer did not change
			(12 October, the test simulator):

				22:46:36  click move - Cannon Mech to G7 (armed id 0)
				22:46:36  click requested at render (640,160)
				22:46:38  click move landed, now at (1,1),
				          IsUndoPossible false

			Three click moves, three times false. So "FireWeapon never
			creates an undo point" was wrong, and the mod has no business
			deciding on the strength of it whether an undo is possible.

			What it does now is what it should have done from the start:
			the key goes to the game untouched, the game's own UNDO MOVE
			button is pressed if the key alone changes nothing, and then
			the mech is looked at. Moved back is an undo. Not moved is
			not. Nothing else is claimed, and IsUndoPossible is written to
			the log as information rather than used as a verdict.
		--]]
		local pawn = selectedPawn()

		--[[
			2.2.0: when the key was pressed, so a move still being
			watched does not undo the undo. weapons.lua reads this: a
			click move that sees its mech back where it started, with an
			undo pressed since, leaves the mech alone instead of
			dragging it out again with FireWeapon.
		--]]
		ITBHotkeys.undoPressedAt = os.clock()

		-- Where it stands now, so afterUndo can tell whether it moved.
		ITBHotkeys.undoFrom = nil
		if pawn then
			pcall(function()
				local sp = pawn:GetSpace()
				ITBHotkeys.undoFrom = { x = sp.x, y = sp.y }
			end)
			LOGF("ITB Hotkeys: undo pressed for %s at (%s,%s); the game "
				.. "says IsUndoPossible %s - noted, not acted on",
				ITBBoard.pawnName(pawn),
				ITBHotkeys.undoFrom and tostring(ITBHotkeys.undoFrom.x) or "?",
				ITBHotkeys.undoFrom and tostring(ITBHotkeys.undoFrom.y) or "?",
				tostring(undoPossible(pawn)))
		end

		ITBHotkeys.held[keycode] = true
		-- Cleared per press: it records what THIS press decided.
		ITBHotkeys.undoRefused = false

		--[[
			2.10.40: THE WHOLE BOARD, BEFORE AND AFTER.

			His 20 October log proves what the mod did NOT do on the
			press that revived a spent mech - no button press, no click
			- but it cannot show what the GAME did, because the only
			mech it described was the selected one. One mech's state is
			not enough to see another mech being handed its turn back.

			So every mech is written down on the press and again a
			second later. The difference between the two lines names
			the mech that changed and what changed about it, which is
			the measurement this question has been missing.
		--]]
		pcall(undoAudit, "on the undo key")
		modApi:scheduleHook(1000, function()
			pcall(undoAudit, "one second after the undo key")
		end)

		modApi:scheduleHook(600,  function() pcall(tryUndoButton) end)
		modApi:scheduleHook(3000, function() pcall(afterUndo) end)

	elseif keycode == hk("RESET_TURN") then
		ITBHotkeys.held[keycode] = true

		local state = resetState()
		-- The keycode and the binding it matched, so a log settles which
		-- key the game was actually given rather than leaving it to be
		-- worked out from what happened next.
		LOGF("ITB Hotkeys: Reset Turn pressed (keycode %s, bound to "
			.. "Settings.hotkeys[%s]), the game's button says %s",
			tostring(keycode), tostring(HOTKEY and HOTKEY.RESET_TURN),
			state)

		if state == "used" then
			-- The game's own label says it is spent, so the key will do
			-- nothing and the player is told why instead of waiting.
			say("Reset already used. The game allows one reset per "
				.. "battle, and this battle's is spent.")
			return false
		end

		ITBHotkeys.resetAsked = os.clock()
		-- The key first, the game's own button if the key is ignored.
		--[[
			700 ms is the key's chance: the engine answers a key in the
			same frame, so a box would already be up.

			4 s for the last word, because the fallback click is not
			instant - it travels to the companion and back. The 12
			October log times one: "click requested at render (490,414)"
			at 21:54:16, the companion's "click: game(490,414)" at
			21:54:17.213. So the click lands about 1.3 s after it is
			asked for, and a box that opens after that must still be
			seen before anything is said about it.
		--]]
		modApi:scheduleHook(700,  function() pcall(tryResetButton) end)
		modApi:scheduleHook(4000, function() pcall(afterReset) end)

	elseif keycode == hk("MUTE") then
		ITBHotkeys.held[keycode] = true
		say("Mute toggled", false)

	elseif keycode == hk("INFO_OVERLAY") then
		-- The info overlay is visual; the spoken equivalent is full
		-- detail on the tile under the board cursor.
		ITBHotkeys.held[keycode] = true
		if ITBBoard then ITBBoard.readCursor(true) end

	elseif keycode == hk("ATTACK_ORDER_OVERLAY") then
		-- The attack order overlay shows every queued vek attack; the
		-- spoken equivalent is the threat list. NOT YET VERIFIED that the
		-- list order matches the game's actual attack order.
		ITBHotkeys.held[keycode] = true
		if ITBBoard then ITBBoard.readThreats() end
	end

	return false
end

local function onKeyUp(keycode)
	ITBHotkeys.held[keycode] = nil
	return false
end

-- ------------------------------------------------------------- install

--[[
	Ctrl L: does a synthetic click work on the combat HUD's own buttons?
	(2.3.0)

	This is the question under every reset attempt, and it has never been
	measured. On 13 October a click move stood untouched for fourteen
	seconds, the game saying IsUndoPossible true the whole time, and the
	reset still refused:

		07:49:57  click move landed, now at (0,3), IsUndoPossible true
		07:50:11  Reset Turn pressed, the game's button says available
		07:50:12  pressing the game's own undoTurn button at (522,30)
		07:50:15  no box and no reload

	The tooltip appears when the mod clicks there, so the cursor reaches
	the button. What nobody knows is whether the CLICK does - every click
	the mod has ever landed on a working control was on a menu or a board
	tile, never on a combat HUD button.

	UNDO MOVE is the button that can answer it, because its effect is
	visible: the mech moves or it does not. Move a mech, press Ctrl L,
	and the mod clicks that button without the key being involved at all.

	  * the mech goes back  -> clicks DO work on these buttons, so RESET
	    TURN is genuinely disabled by the game and the mod should report
	    that rather than keep pressing it
	  * the mech stays put, though Shift works -> clicks do NOT reach
	    these buttons, every "press the game's button" fallback in the
	    mod is worthless, and the reset may be available but unreachable
--]]
function ITBHotkeys.buttonProbe()
	if not inMission() then say("Not in a mission") return end

	local pawn = selectedPawn()
	if pawn == nil then
		say("No mech selected. Pick one and move it first.")
		return
	end

	local okp, was = pcall(function() return pawn:GetSpace() end)
	if not okp or was == nil then
		say("Cannot read where that mech is standing")
		return
	end
	was = { x = was.x, y = was.y }

	local undo = nil
	pcall(function() undo = pawn:IsUndoPossible() end)

	local entry = nil
	if ITBUiButtons and ITBUiButtons.liveByKey then
		local ok, e = pcall(ITBUiButtons.liveByKey, "undo")
		if ok then entry = e end
	end

	if entry == nil then
		say("The UNDO MOVE button cannot be found on screen.")
		LOG("ITB Hotkeys: button probe - no usable rect for Buttons.undo")
		return
	end

	if undo ~= true then
		sayf("The game says this move cannot be undone, so the test would "
			.. "prove nothing. Move %s first, wait, then try again.",
			ITBBoard.pawnName(pawn))
		LOGF("ITB Hotkeys: button probe refused, IsUndoPossible %s",
			tostring(undo))
		return
	end

	--[[
		2.6.0: aim where the button actually is.

		The 13 October probe used entry.cx/cy straight from the game's
		registry, which for this button is wrong in x: the three
		gestures all landed three pixels outside its left edge and the
		run proved nothing. ITBUiButtons.aimPoint applies the measured
		correction.
	--]]
	local ax, ay = ITBUiButtons.aimPoint(entry)
	if ax == nil then ax, ay = entry.cx, entry.cy end

	LOGF("ITB Hotkeys: BUTTON PROBE - three gestures on UNDO MOVE at "
		.. "(%d,%d), registry said (%d,%d). %s at (%d,%d), "
		.. "IsUndoPossible true",
		ax, ay, entry.cx, entry.cy, ITBBoard.pawnName(pawn), was.x, was.y)

	sayf("Testing three ways of pressing the game's UNDO MOVE button. "
		.. "%s is at %s. This takes about ten seconds.",
		ITBBoard.pawnName(pawn), ITBBoard.label(was))

	--[[
		Three gestures, stopping at the first that moves the mech
		(2.5.0).

		A plain click is already known not to work here (13 October,
		08:18:02). The other two are not guesses: this mod has met a
		control in this very game that ignored clicks and answered a
		press-and-drag - the weapon shelf on the mech screen, which is
		why ITBSpeech.drag exists at all. So the question is whether the
		HUD buttons want a longer press, or a press with movement in it.
	--]]
	local gestures = {
		{ name = "a plain click", run = function()
			ITBSpeech.click(ax, ay)
		end },
		{ name = "a long press", run = function()
			ITBSpeech.clickHold(ax, ay, 450)
		end },
		{ name = "a press with movement", run = function()
			ITBSpeech.drag(ax, ay, ax + 6, ay + 4)
		end },
	}

	local moved = function()
		local ok2, now = pcall(function() return pawn:GetSpace() end)
		if ok2 and now ~= nil and (now.x ~= was.x or now.y ~= was.y) then
			return now
		end
		return nil
	end

	local step
	step = function(i)
		if i > #gestures then
			LOG("ITB Hotkeys: BUTTON PROBE RESULT - none of the three "
				.. "gestures pressed the button")
			say("None of the three worked. The combat buttons cannot be "
				.. "pressed by this mod at all.")
			return
		end

		local g = gestures[i]
		LOGF("ITB Hotkeys: BUTTON PROBE - gesture %d, %s", i, g.name)
		pcall(g.run)

		modApi:scheduleHook(2600, function()
			pcall(function()
				local now = moved()
				if now then
					LOGF("ITB Hotkeys: BUTTON PROBE RESULT - gesture %d "
						.. "(%s) WORKED, %s now at (%d,%d)",
						i, g.name, ITBBoard.pawnName(pawn), now.x, now.y)
					sayf("%s worked. %s is back at %s.",
						g.name, ITBBoard.pawnName(pawn), ITBBoard.label(now))
					if ITBWeapons then pcall(ITBWeapons.clearMoved, pawn) end
					return
				end
				LOGF("ITB Hotkeys: BUTTON PROBE - gesture %d (%s) did "
					.. "nothing", i, g.name)
				step(i + 1)
			end)
		end)
	end

	step(1)
end

function ITBHotkeys.install()
	modApi:addPawnSelectedHook(function(pawn)
		pcall(onPawnSelected, pawn)
	end)

	modApi.events.onFrameDrawStart:subscribe(function()
		pcall(watchFrame)
		-- Called from here rather than from inside watchFrame, which is
		-- declared above it: a local is invisible above its declaration,
		-- and that mistake already cost this file every spoken pawn
		-- description for weeks.
		pcall(noteResetButton)
	end)

	sdlext.addPostKeyDownHook(onKeyDown)
	sdlext.addPreKeyUpHook(onKeyUp)

	--[[
		The engine's own notice that a turn was reset: a game load while a
		mission is on screen. Pressing the key is not required - the mouse
		and the RESET TURN button reach the same place - so this hook, not
		the key, is what reports it.
	--]]
	modApi:addPostLoadGameHook(function()
		pcall(function()
			local seen = ITBHotkeys.inMissionAt
			local age  = seen and (os.clock() - seen) or nil

			if age == nil or age > 2 then
				LOGF("ITB Hotkeys: game loaded, but no mission was on "
					.. "screen (last seen %s s ago) - not a reset",
					age and string.format("%.1f", age) or "never")
				return
			end

			onResetHappened()
		end)
	end)

	-- Deployment: F G H and the Select Mech keys pick the mech to land.
	modApi.events.onPawnSelectedForDeployment:subscribe(function(pawnId)
		pcall(function()
			local pawn = Game:GetPawn(pawnId)
			if pawn then
				sayf("Placing %s", ITBBoard.pawnName(pawn))
			end
		end)
	end)

	LOG("ITB Hotkeys: installed - game hotkeys pass through and are announced")
end

return ITBHotkeys
