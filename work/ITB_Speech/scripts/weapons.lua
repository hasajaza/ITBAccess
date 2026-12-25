-- ITB Access - weapons, attack preview and movement (1.12.0)
--
-- 0.41.0: the board cursor is now the single point of truth. The arrows
-- roam the WHOLE board at all times, so the map can be examined freely
-- while deciding, and one key acts on the tile under the cursor. When an
-- action is not allowed the mod says why, rather than the tile simply not
-- existing:
--   "Mountain. Trying anyway."
--   "5 tiles away, move is 3. Trying anyway."
--
-- Those read as refusals until 2.10.0 and now read as advice: the reason
-- is said and the press still reaches the game, because every pilot
-- ability in this game changes what a legal move is. See act.lua.
--   "Out of range for Titan Fist."
-- Page up and page down still step through the legal tiles, which is
-- quicker once the decision is made.
--
-- Nothing here recalculates the game's combat. Previews come from the
-- game's own Skill:GetSkillEffect, and legal moves from Board:GetReachable.
--
-- SpaceDamage encoding, confirmed against a live Artemis Artillery shot
-- from (2,1) to (4,1) on this install:
--   * entries with loc = (-1,-1) are script-only (Board:Bounce) and are
--     skipped - they describe animation, not outcome
--   * iDamage is the damage applied at loc
--   * iPush 0..3 is a push direction; DIR_UP is 0, so zero is a REAL push
--     and must not be treated as absent. The observed "no push" value is 4
--   * iTerrain 10 and iPawnTeam 2 appear on every entry as no-change
--     sentinels
-- Cross-checked against global.lua: PUSH_ANIMS[DIR_UP] = "airpush_0",
-- PUSH_ANIMS[DIR_DOWN] = "airpush_2", and the observed loc offsets match
-- DIR_VECTORS exactly.

ITBWeapons = {
	mode    = nil,    -- nil, "target" or "move"
	pawn    = nil,
	index   = nil,    -- 1 primary, 2 secondary
	skill   = nil,
	targets = {},
	ti      = 1,

	--[[
		2.10.40: WHICH MECHS HAVE ALREADY ATTACKED THIS TURN.

		His 20 October log, the first turn of the last mission:

		    08:11:51  click move landed, Combat Mech now at (4,4)
		    08:12:26  FireWeapon(4,3) index 1 on pawn 0
		    08:12:26  new text burst of 1 strings: Turn Over
		    08:13:34  undo pressed for Artillery Mech at (4,6) ...
		              noted, not acted on
		    08:13:35  the undo key moved the mech back on its own
		    08:14:10  move asked for Combat Mech, IsActive true
		    08:14:11  click move landed, Combat Mech now at (4,3)
		    08:14:15  FireWeapon(4,2) index 1 on pawn 0

		Pawn 0 moved, fired, and the game said "Turn Over". Two Shift
		presses later the game said IsActive true about that same pawn
		and let it move and fire a second time, hitting the same
		FireflyBoss twice (6 -> 4, then 4 -> 2).

		The mod did not do it. "pressing the game's own UNDO MOVE
		button" appears nowhere in those 1894 lines, and no click was
		sent between 08:13:29 and 08:14:10 - the 2.10.35 guard held.
		The game revived the mech on its own after his own Shift
		presses, and under the rule this file is held to, a thing the
		game allows is not the mod's to refuse.

		What the mod owes him instead is to SAY it, which is the whole
		of what these two tables are for. fired remembers who has
		attacked; revived remembers who has already been told about,
		so the warning is given once and not every frame.
	--]]
	fired   = {},
	revived = {},
}

local say  = function(t, i) ITBSpeech.say(t, i) end
local sayf = function(...)  ITBSpeech.sayf(...) end
-- Automatic attack events queue speech; manual targeting still interrupts.
local eventSayf = function(fmt, ...)
	ITBSpeech.say(string.format(fmt, ...), false)
end

local function label(p)  return ITBBoard.label(p)    end
local function pname(p)  return ITBBoard.pawnName(p) end

--[[
	Which way a push goes, in the player's words.

	1.48.0: the old table read the game's direction numbers as screen
	directions - DIR_UP meant "up" - but DIR_UP is y minus one, and y is
	the COLUMN axis running backwards, so DIR_UP actually moves a unit
	one column toward H. Every push was named ninety degrees out.

	The word is worked out from the game's own DIR_VECTORS rather than
	from the direction number, so it stays right whatever those numbers
	are on a given install, and the letter or number it heads toward is
	said as well: "left" alone is ambiguous on a board drawn as a diamond.
--]]
local DIR_WORDS = { [0] = "right, toward H", [1] = "down, toward 1",
                    [2] = "left, toward A",  [3] = "up, toward 8" }

local function pushWord(dir)
	local vec = DIR_VECTORS and DIR_VECTORS[dir]
	local ok, x, y = pcall(function() return vec.x, vec.y end)
	if not ok or type(x) ~= "number" or type(y) ~= "number" then
		return DIR_WORDS[dir] or "somewhere"
	end
	if y < 0 then return "right, toward H" end
	if y > 0 then return "left, toward A" end
	if x < 0 then return "up, toward 8" end
	if x > 0 then return "down, toward 1" end
	return DIR_WORDS[dir] or "somewhere"
end

-- 2.10.49: board.lua names a conveyor's direction with this, rather
-- than keeping a second table of its own.
ITBWeapons.pushWord = pushWord

local function inMission() return ITBBoard.inMission() end

local function validPush(v)
	return type(v) == "number" and v >= 0 and v <= 3
end

-- What is standing on, or making up, a tile.
local function occupantWord(p)
	if p == nil then return nil end

	local pawn = ITBBoard.boardGet("GetPawn", p)
	if pawn then return pname(pawn) end

	if ITBBoard.boardIs("IsBuilding", p) then return "a building" end

	local t = ITBBoard.boardGet("GetTerrain", p)
	if t ~= nil and t ~= TERRAIN_ROAD and t ~= TERRAIN_SAND then
		return ITBBoard.terrainWord(t)
	end

	return nil
end

-- ------------------------------------------------------------ turn rules
--
-- 0.24.0. FireWeapon runs a weapon without the game's turn rules. In the
-- 0.23.0 session the Combat Mech was moved six times in one turn; after
-- the second move the game showed "Turn Over" for it, yet the mod kept
-- moving it and then fired its weapon. The game allows repositioning only
-- through Undo Move (Left Shift), so the mod now does the same:
--   * Pawn:IsActive() is the game's own "can still act this turn" (the
--     game re-enables units with SetActive(true), missions/acid/
--     mission_respawn.lua). Nothing is done with an inactive mech.
--   * One move per mech per turn, tracked here, because "movement spent"
--     is only readable through memedit, which is disabled. Cleared at the
--     start of the player's turn, by Undo Move for that mech, and by Reset
--     Turn.
-- IsActive is logged before and after every action to confirm this
-- against the real game.

ITBWeapons.moved = {}

function ITBWeapons.canAct(pawn)
	if pawn == nil then return nil end
	local ok, v = pcall(function() return pawn:IsActive() end)
	if ok and type(v) == "boolean" then return v end
	return nil     -- not readable: do not block on a guess
end

--[[
	Can this unit attack from where it is standing?

	Pawn:IsActive() is "has this unit's turn finished", which is not the
	same question. A mech standing in water is still active - it can move
	out - but it cannot fire, and the game says so itself in its UNIT
	STATUS panel, captured word for word in the 1.32.0 log:

	  "Massive units can walk in Water (but Water will prevent attacking
	   or repairing)."

	The wiki agrees: "Massive units ... can stand in water but cannot
	attack." The game enforces this on its own buttons, but the mod does
	not go through those buttons - it calls Pawn:FireWeapon, which runs a
	weapon WITHOUT the game's rules (the same hole that let 0.23.0 move
	one mech six times in a turn). So a submerged mech could be made to
	fire, which the game would never allow and which quietly breaks the
	mission. The rule has to be enforced here instead.

	Returns a reason to refuse, or nil when the attack is legal. Moving
	is deliberately NOT covered: moving out of the water is the whole way
	to recover from being in it.
--]]
--[[
	2.11.81: HOW MANY USES THE GAME SAYS ARE LEFT.

	    "in weapons that have one use, when I use it once and than try
	     to use it again it doesn't work (right behavior), but if I
	     install the update to get an extra use, I will be to use it
	     more than 2 times and as much as I want"

	He is right, and the hole is the one this whole function exists to
	plug. 0.24.0 wrote it down at the top of this file:

	    FireWeapon runs a weapon without the game's turn rules

	and so each rule the game keeps on its own buttons has had to be
	re-kept here by hand: IsActive for the turn, water and smoke for the
	terrain. The USES PER BATTLE limit never was. The mod's own
	availability test cannot see it either - the mod loader's
	getPoweredWeapon (modapi/pawn.lua:285) begins and ends on power,

	    if not isPowered(ptable[weapon.."_power"] or {1}) then return nil end

	so GetPoweredWeapons lists a spent weapon exactly as it lists a
	fresh one.

	WHY ONE USE LOOKED RIGHT. Firing ends the mech's turn, so canAct is
	false and the immediate retry is refused - for the turn, not for the
	limit. The limit was never being checked at all. Two uses simply
	made it visible, because the second use lands on a later turn where
	IsActive is true again and nothing remembered the first.

	The counters exist and are the game's own. memedit adds them
	(functions/pawn.lua:484 and :503):

	    BoardPawn.GetWeaponLimitedRemaining(self, weaponIndex)
	    BoardPawn.GetWeaponLimitedUses(self, weaponIndex)

	and until now the mod had never called either; the only two mentions
	anywhere in it were comments listing them as things memedit offers.

	THE LIMIT IS ASKED FOR BEFORE THE REMAINDER, and that order is not
	cosmetic. global.lua:272 gives the Skill base class Limited = 0, and
	0 means UNLIMITED - so a Titan Fist can report 0 remaining for ever.
	Refusing on the remainder alone would have blocked every ordinary
	weapon in the game. Only a weapon the game says HAS a limit can run
	out of it.

	And when nothing can be read - memedit off, the scan uncalibrated -
	nothing is refused, exactly as canAct returning nil blocks nothing.
	THE RULE, both halves: the game refusing is not the mod's to grant,
	and the game allowing is not the mod's to refuse.

	Returns limit, left - either may be nil, meaning unreadable.
--]]
function ITBWeapons.usesOf(pawn, index)
	if pawn == nil or type(index) ~= "number" then return nil, nil end
	if index ~= 1 and index ~= 2 then return nil, nil end

	local okL, limit = pcall(function()
		return pawn:GetWeaponLimitedUses(index)
	end)
	local okR, left = pcall(function()
		return pawn:GetWeaponLimitedRemaining(index)
	end)

	return (okL and type(limit) == "number") and limit or nil,
	       (okR and type(left)  == "number") and left  or nil
end

-- The words for a weapon with a limit, or nil when it has none.
function ITBWeapons.usesPhrase(pawn, index)
	local limit, left = ITBWeapons.usesOf(pawn, index)
	if limit == nil or limit <= 0 then return nil end
	if left == nil then
		return string.format("%d use%s per battle",
			limit, (limit == 1) and "" or "s")
	end
	return string.format("%d of %d use%s left",
		left, limit, (limit == 1) and "" or "s")
end

function ITBWeapons.attackRefusal(pawn, index)
	if pawn == nil then return nil end

	--[[
		The use limit first, because it is the one rule that does not
		care where the mech is standing: a spent weapon is spent in the
		air, in the water and on dry ground alike.
	--]]
	local limit, left = ITBWeapons.usesOf(pawn, index)
	if limit ~= nil and limit > 0 and left ~= nil and left <= 0 then
		LOGF("ITB Weapons: weapon %s on %s is spent - the game says %d of "
			.. "%d use(s) left, so it is not fired",
			tostring(index), ITBBoard.pawnName(pawn), left, limit)
		return string.format("Weapon %d has no uses left this battle. "
			.. "The game allows %d per battle.", index, limit)
	end

	local flying = ITBBoard.pawnIs(pawn, "IsFlying")
	if flying then return nil end

	local ok, terrain = pcall(function()
		return ITBBoard.boardGet("GetTerrain", pawn:GetSpace())
	end)
	if ok and terrain == TERRAIN_WATER then
		return ITBBoard.pawnName(pawn) .. " is in the water and cannot attack or "
			.. "repair until it moves out. Press V to move it."
	end

	return nil
end

--[[
	Has this mech already moved this turn? (2.4.0)

	The mod has kept its own record of this since the beginning, for one
	reason: "movement spent" was not readable from the game. With memedit
	enabled it is. The extension adds BoardPawn.IsMovementSpent, straight
	out of the game's own memory:

		BoardPawn.IsMovementSpent = function(self)
			result = memedit:require().pawn.isMovementSpent(self)

	13 October, memedit's own lines in the log:

		08:13:39  Memedit - Successfully loaded fully calibrated
		          memedit.dll!
		08:14:06  Loaded mod [memedit] with id [memedit] successfully!

	So the game is asked first and the mod's record is only a fallback for
	a machine where memedit is off. That record has been wrong before -
	a click on the UNDO MOVE button cleared it while the game ignored the
	click entirely - and a second copy of a rule the game already keeps is
	exactly what should not exist here.
--]]
function ITBWeapons.hasMoved(pawn)
	if pawn == nil then return false end

	local okGame, spent = pcall(function() return pawn:IsMovementSpent() end)
	if okGame and type(spent) == "boolean" then return spent end

	local ok, id = pcall(function() return pawn:GetId() end)
	return ok and ITBWeapons.moved[id] == true
end

function ITBWeapons.clearMoved(pawn)
	if pawn == nil then ITBWeapons.moved = {} return end
	local ok, id = pcall(function() return pawn:GetId() end)
	if ok then ITBWeapons.moved[id] = nil end
end

--[[
	2.10.40: A MECH THAT ATTACKED AND IS SOMEHOW READY AGAIN.

	    "undoing movement is still bugged where I was able to use my
	     combat mech in the 1st turn 2 times to attack"

	He is right that it happened, and the log above the fired table says
	so in the game's own lines. What the log also says is that the mod
	never pressed UNDO MOVE and never sent a click: the game itself made
	pawn 0 active again, and the mod then did what he asked with a mech
	the game said was ready.

	So this does not block anything. Refusing an action the game permits
	is the half of the rule that would make the mod wrong in the other
	direction, and he would be left unable to move a mech the game is
	perfectly happy to move. It tells him instead, once, the moment it
	happens, so the choice of whether to use the second action is his
	and not an accident.

	Two states, because a mech is still briefly active in the frames
	right after it fires. A mech counts as revived only once the game
	has been seen to mark it spent and then unmark it.
--]]
function ITBWeapons.watchRevival()
	if Board == nil then return end

	local now = os.clock()
	if (now - (ITBWeapons.revivalAt or 0)) < 0.25 then return end
	ITBWeapons.revivalAt = now

	-- A new turn wipes the slate, on the game's own count of turns.
	local turn = nil
	pcall(function() turn = Game:GetTurnCount() end)
	if turn ~= nil and turn ~= ITBWeapons.firedTurn then
		ITBWeapons.firedTurn = turn
		ITBWeapons.fired     = {}
		ITBWeapons.revived   = {}
		return
	end

	for id, rec in pairs(ITBWeapons.fired) do
		local pawn = Board:GetPawn(id)
		if pawn ~= nil then
			local active = ITBWeapons.canAct(pawn)
			if rec == true then
				-- Waiting for the game to mark it spent.
				if active == false then ITBWeapons.fired[id] = "spent" end
			elseif rec == "spent" and active == true
				and not ITBWeapons.revived[id] then
				--[[
					2.10.90: AN UNDO IS NOT A REVIVAL.

					His 20:04 log, three lines, one second apart:

					    20:04:30  undo pressed for Artillery Mech
					    20:04:30  Artillery Mech (pawn 2) attacked this
					              turn, was marked spent by the game,
					              and is active again
					    20:04:31  the undo key moved the mech back on
					              its own

					Putting a mech back where it started makes it active
					again - that is what an undo IS. Calling it out as
					the game handing back a turn, in the same second he
					pressed undo, describes his own keypress back to him
					as something suspicious.

					A mech that comes back to life within a couple of
					seconds of the undo key is recorded as revived, so
					the warning is not repeated later, but nothing is
					said.
				--]]
				ITBWeapons.revived[id] = true
				--[[
					2.11.9: A RESET IS NOT A SECOND ACTION EITHER.

					    "after resetting a turn, I got a message that x
					     mech has already... that is wrong warning
					     because reset my turn is part of the game and
					     I am not doing something wrong"

					He is right, and 2.10.95 fixed this in the wrong
					place. That build emptied the record of who had
					fired inside onResetHappened - but that runs on the
					game's PostLoadGame, and his 21:45 log shows the
					warnings landing first:

					    21:45:23  Triggering voice id Mission_ResetTurn
					    21:45:23  Cannon Mech (pawn 1) attacked this
					              turn ... and is active again
					    21:45:23  Combat Mech (pawn 0) ... active again
					    21:45:24  burst: RESET USED

					The mechs come back to life as the turn is rewound,
					which is several frames before the load hook that
					was supposed to have cleared them. Emptying the
					record afterwards cannot unsay a sentence.

					So the warning now stands down while a reset is in
					flight - from the moment the key is pressed until a
					few seconds after it lands - exactly as it already
					does for an undo. Both are the player using the
					game, and neither is a second action.
				--]]
				local byUndo = ITBHotkeys ~= nil
					and type(ITBHotkeys.undoPressedAt) == "number"
					and (now - ITBHotkeys.undoPressedAt) < 2.5
				local byReset = ITBHotkeys ~= nil
					and (ITBHotkeys.resetAsked ~= nil
						or (type(ITBHotkeys.resetAt) == "number"
							and (now - ITBHotkeys.resetAt) < 4.0))
				if byReset then
					LOGF("ITB Weapons: %s (pawn %s) is active again, but a "
						.. "turn reset is in flight, so that is the reset "
						.. "and not a second turn", pname(pawn), tostring(id))
				elseif byUndo then
					LOGF("ITB Weapons: %s (pawn %s) is active again, but "
						.. "the undo key was pressed %.1f seconds ago, so "
						.. "that is the undo and not a second turn",
						pname(pawn), tostring(id),
						now - ITBHotkeys.undoPressedAt)
				else
				LOGF("ITB Weapons: %s (pawn %s) attacked this turn, was "
					.. "marked spent by the game, and is active again",
					pname(pawn), tostring(id))
				-- 2.11.68: queued. watchRevival rides the frame hook, so
				-- this arrives with no key press of his behind it.
				eventSayf("Careful. %s has already attacked this turn, and the "
					.. "game has made it active again. Anything you do with "
					.. "it now is a second action.", pname(pawn))
				end
			end
		end
	end
end

local function turnOverMessage(pawn)
	return ITBBoard.pawnName(pawn) .. "'s turn is over."
end

--[[
	Undo Move belongs to hotkeys.lua alone (1.96.0).

	This file used to carry ITBWeapons.undoMoveWatch, a second handler for
	the same key: it logged the mech before and after, then 800 ms later
	said either "Move undone" or "did not move back". ITBHotkeys was
	doing the same job, so one Shift press produced three contradictory
	sentences in a row:

		Cannon Mech has nothing to undo
		Move undone
		Cannon Mech did not move back.

	One key, one module. ITBHotkeys asks Pawn:IsUndoPossible(), reports
	the game's answer, and only claims an undo after comparing where the
	mech stood. When the game does give the move back it calls
	ITBWeapons.clearMoved, which is this file's part of the work.
--]]

-- ------------------------------------------------------------ unit pick

--[[
	Is this unit yours to command?

	"Is it a mech" was the test, which is not the same question: the
	Terraformer is on TEAM_PLAYER with a weapon of its own, and pressing W
	on it answered "not one of your mechs" - true, and unhelpful. Anything
	on your team counts, and so does whatever the game itself has selected,
	because the game only lets you select your own units.
--]]
local function ours(pawn)
	if pawn == nil then return false end
	if ITBBoard.pawnIs(pawn, "IsMech") then return true end

	local okTeam, team = pcall(function() return pawn:GetTeam() end)
	if okTeam and team ~= nil then
		local mine = rawget(_G, "TEAM_PLAYER")
		local mechs = rawget(_G, "TEAM_MECH")
		if team == mine or team == mechs then return true end
	end

	local okSel, sel = pcall(function() return Board:GetSelectedPawn() end)
	if okSel and sel ~= nil then
		local okId, a = pcall(function() return sel:GetId() end)
		local okId2, b = pcall(function() return pawn:GetId() end)
		if okId and okId2 and a == b then return true end
	end

	return false
end

local function isMech(pawn)
	return ours(pawn)
end

local function alive(pawn)
	if pawn == nil then return false end
	local ok, dead = pcall(function() return pawn:IsDead() end)
	return not (ok and dead == true)
end

--[[
	Which mech a weapon key should apply to.
	  "cursor" order (the w key): unit under the board cursor, then the
	           game's selected unit, then the last unit we acted with
	  "game"   order (1 / 2 / R): the game's selected unit first
	Needed because moving with v goes through FireWeapon, which never
	SELECTS the mech in the game - and the game's own 1 and 2 only arm a
	weapon on a selected mech.
--]]
function ITBWeapons.pickPawn(order)
	local underCursor = ITBBoard.cursor and ITBBoard.boardGet("GetPawn", ITBBoard.cursor)
	local okSel, selected = pcall(function() return Board:GetSelectedPawn() end)
	if not okSel then selected = nil end
	local last = ITBWeapons.lastPawn

	local candidates
	if order == "game" then
		candidates = { selected, last, underCursor }
	else
		candidates = { underCursor, selected, last }
	end

	for _, c in ipairs(candidates) do
		if isMech(c) and alive(c) then return c end
	end
	return nil
end

-- ------------------------------------------------------- legal tiles

local function samePoint(a, b)
	return a and b and a.x == b.x and a.y == b.y
end

local function contains(list, p)
	for _, q in ipairs(list or {}) do
		if samePoint(q, p) then return true end
	end
	return false
end

function ITBWeapons.reachable(pawn)
	local ok, tiles = pcall(function()
		return extract_table(Board:GetReachable(
			pawn:GetSpace(), pawn:GetMoveSpeed(), pawn:GetPathProf()))
	end)
	if ok and tiles then return tiles end
	return {}
end

function ITBWeapons.targetsOf(pawn, skill)
	if type(skill) ~= "table" then return {} end
	local oldPawn = rawget(_G, "Pawn")
	_G.Pawn = pawn
	local ok, tiles = pcall(function()
		return extract_table(skill:GetTargetArea(pawn:GetSpace()))
	end)
	_G.Pawn = oldPawn
	if ok and tiles then return tiles end
	return {}
end

--[[
	Why a mech cannot move to this tile, or nil when it can. The legal set
	comes from the game (GetReachable); the wording is worked out from the
	board so the answer is useful rather than just "no".
--]]
--[[
	Why moving here would be dangerous, or nil when it is safe.

	Water drowns anything that cannot fly, a chasm swallows it, and fire or
	acid can finish a mech that is already hurt. A flying mech is safe over
	water and chasms.
--]]
function ITBWeapons.moveDanger(pawn, p)
	local flying = ITBBoard.pawnIs(pawn, "IsFlying")
	local terrain = ITBBoard.boardGet("GetTerrain", p)
	local hp = ITBBoard.pawnGet(pawn, "GetHealth")

	--[[
		Water does not drown a mech, but it does disarm it.

		0.71.0 warned that a mech would "drown", which was wrong: mechs
		are Massive (pawns.lua sets Massive = true on every one) and a
		massive unit survives water. 0.72.0 then removed the warning
		altogether and the comment here claimed a submerged mech "can
		still attack". That half of it was wrong too.

		The game states the rule itself. Its UNIT STATUS panel, captured
		verbatim in the 1.32.0 log, reads:

		  "Massive units can walk in Water (but Water will prevent
		   attacking or repairing)."

		and the Into the Breach wiki agrees: "Massive units, which
		include all player Mechs and boss Vek, can stand in water but
		cannot attack." So moving into water costs the mech its turn's
		attack and its repair, which is worth hearing BEFORE the move,
		not after.

		A chasm is different again: global.lua destroys anything not
		flying that ends up on TERRAIN_HOLE, mechs included.
	--]]
	if not flying and terrain == TERRAIN_HOLE then
		return ITBBoard.pawnName(pawn) .. " would fall into the chasm"
	end

	if not flying and terrain == TERRAIN_WATER then
		if ITBBoard.trait(pawn, "IsMassive", "Massive") then
			return "That tile is water. " .. ITBBoard.pawnName(pawn)
				.. " can stand there, but while it is in the water it cannot "
				.. "attack or repair"
		end
		return ITBBoard.pawnName(pawn) .. " would drown in that water"
	end

	if ITBBoard.boardIs("IsFire", p) then
		if type(hp) == "number" and hp <= 1 then
			return ITBBoard.pawnName(pawn) .. " would catch fire and has only 1 health"
		end
		return "That tile is on fire"
	end

	if ITBBoard.boardIs("IsAcid", p) then
		return "That tile has acid, which doubles damage taken"
	end

	--[[
		1.99.0: ask the question the game answers.

		This used to ask IsDangerous only, which the game reserves for a
		mission's own custom marks - "generic danger marked custom in
		missions", in its own comment. The flag for "a queued attack will
		land here" is IsTargeted, and the game's AI reads it first of all
		(global.lua, ScorePositioning). Asking the wrong one is why an
		Artillery Mech was moved onto a laser tile at 22:08:44 on 12
		October and destroyed in the same second with no warning.

		Note the order: targeted first, because it is the one that kills.
	--]]
	if ITBBoard.boardIs("IsTargeted", p) == true then
		local who = ITBBoard.pawnName(pawn)
		if type(hp) == "number" and hp <= 2 then
			return "That tile is about to be attacked and " .. who
				.. " has only " .. tostring(hp) .. " health"
		end
		return "That tile is about to be attacked"
	end

	if ITBBoard.boardIs("IsSpawning", p) == true then
		return "A vek is emerging on that tile"
	end

	if ITBBoard.boardIs("IsDangerousItem", p) == true then
		return "That tile has a mine buried in it"
	end

	if ITBBoard.boardIs("IsDangerous", p) then
		return "That tile is marked dangerous by the mission"
	end

	return nil
end

--[[
	2.10.13: ASK THE PAWN WHAT IT IS CARRYING, BEFORE ASKING WHERE IT CAN GO.

	    "I found the problem, kennen can't move because it's in the web
	     of the spider, let the mod told me that"

	He was right and the mod said nothing. The Scorpion Boss was standing
	on E3, next to his mech on E2, and missions/bosses/scorpion.lua is
	explicit about what that costs:

	    function ScorpionAtkB:GetSkillEffect(p1,p2)
	        for dir = DIR_START, DIR_END do
	            ...
	            ret:AddGrapple(p1, p1 + DIR_VECTORS[dir], "hold")

	Four directions: standing beside it IS being webbed.

	The game already owns the sentence. text_tooltips.lua:

	    STATUS_TOOLTIPS.grapple  = {"Webbed",
	        "Units Webbed by the Vek cannot move, but they can still
	         attack."}
	    STATUS_TOOLTIPS.frozen   = {"Frozen",
	        "Invincible but unable to move or attack. Any damage will
	         free the unit."}
	    STATUS_TOOLTIPS.poweroff = {"Not Powered",
	        "Units without power are inactive and cannot move or
	         attack."}

	So the mod writes no rulebook of its own here. It asks the pawn which
	status it carries and reads back the game's own line, word for word.
	A status the game adds later is one row away from being spoken.

	WHY THIS IS ASKED FIRST, BEFORE Board:GetReachable.

	A reachable list is not proof that the unit may move. The game's own
	code treats the two as separate questions - weapons_snow.lua returns
	GetReachable straight out of GetTargetArea and then refuses
	separately inside GetSkillEffect:

	    function SnowmineAtk1:GetSkillEffect(p1,p2)
	        local ret = SkillEffect()
	        if Pawn:IsGrappled() then
	            return ret
	        end

	That second check would be dead code if GetReachable already knew
	about the web. It is not dead, so GetReachable does not know, and a
	status check placed after it can be skipped over by its own answer.
	Placed first it is right whichever way GetReachable behaves.

	Returns the game's sentence and the status key, or nil when nothing
	is holding the unit still.
--]]
local IMMOBILE = {
	{ test = "IsGrappled", key = "grapple",
	  plain = "Webbed. Webbed units cannot move, but they can still attack" },
	{ test = "IsFrozen",   key = "frozen",
	  plain = "Frozen. Unable to move or attack until something damages it" },
}

--[[
	The game's own words for a status, or the fallback when this build
	has no STATUS_TOOLTIPS to read.
--]]
local function statusLine(key, fallback)
	local t = rawget(_G, "STATUS_TOOLTIPS")
	local entry = (type(t) == "table") and t[key] or nil
	if type(entry) == "table" then
		local title, body = entry[1], entry[2]
		if type(title) == "string" and type(body) == "string" then
			return title .. ". " .. body:gsub("%.%s*$", "")
		end
		if type(title) == "string" then return title end
	end
	return fallback
end
ITBWeapons.statusLine = statusLine

function ITBWeapons.immobile(pawn)
	if pawn == nil then return nil end

	for _, s in ipairs(IMMOBILE) do
		if ITBBoard.pawnIs(pawn, s.test) then
			return statusLine(s.key, s.plain), s.key
		end
	end

	--[[
		Only false counts. pawnGet returns nil when the build has no
		IsPowered at all, and "the question could not be asked" is not
		the same answer as "it has no power".
	--]]
	if ITBBoard.pawnGet(pawn, "IsPowered") == false then
		return statusLine("poweroff",
			"Not Powered. Units without power are inactive and cannot "
			.. "move or attack"), "poweroff"
	end

	--[[
		GetMoveSpeed of 0 is deliberately NOT treated as immobile. A mech
		that has already moved reads 0 too, and that has its own message
		further up ("already moved this turn, Left Shift undoes the
		move"). Guessing between the two would make one of them wrong.
	--]]

	return nil
end

--[[
	Every status the mod can see on a pawn, for the log. Written at the
	moment a move is asked for and again when one fails, so the next log
	answers "what was holding it?" without anybody having to reason it
	out from where the vek were standing.
--]]
function ITBWeapons.statusDump(pawn)
	local names = { "IsGrappled", "IsFrozen", "IsShield", "IsAcid",
	                "IsFire", "IsBoosted", "IsGuarding", "IsFlying",
	                "IsPowered", "IsActive" }
	local out = {}
	for _, n in ipairs(names) do
		local v = ITBBoard.pawnGet(pawn, n)
		if v ~= nil then
			out[#out + 1] = string.format("%s=%s", n:sub(3), tostring(v))
		end
	end
	out[#out + 1] = string.format("move=%s",
		tostring(ITBBoard.pawnGet(pawn, "GetMoveSpeed")))
	return table.concat(out, " ")
end

function ITBWeapons.moveRefusal(pawn, p)
	-- Asked before the reachable list, for the reason written above it.
	local held = ITBWeapons.immobile(pawn)
	if held then return held end

	if contains(ITBWeapons.reachable(pawn), p) then return nil end

	local other = ITBBoard.boardGet("GetPawn", p)
	if other and not samePoint(pawn:GetSpace(), p) then
		return ITBBoard.pawnName(other) .. " is standing there"
	end

	if ITBBoard.boardIs("IsBuilding", p) then return "a building is there" end

	local terrain = ITBBoard.boardGet("GetTerrain", p)
	if terrain ~= nil and terrain ~= TERRAIN_ROAD and terrain ~= TERRAIN_SAND then
		local word = ITBBoard.terrainWord(terrain)
		if terrain == TERRAIN_MOUNTAIN or terrain == TERRAIN_BUILDING then
			return word
		end
		-- Water and chasms are passable for some mechs, so only mention
		-- them once the range has been ruled out.
		local sp = pawn:GetSpace()
		local dist = math.abs(sp.x - p.x) + math.abs(sp.y - p.y)
		local move = ITBBoard.pawnGet(pawn, "GetMoveSpeed") or 0
		if dist > move then
			return string.format("%d tiles away, move is %d", dist, move)
		end
		return word
	end

	local sp = pawn:GetSpace()
	local dist = math.abs(sp.x - p.x) + math.abs(sp.y - p.y)
	local move = ITBBoard.pawnGet(pawn, "GetMoveSpeed") or 0
	if dist > move then
		return string.format("%d tiles away, move is %d", dist, move)
	end
	return "no path to it"
end

-- ------------------------------------------------------------- preview

--[[
	2.12.0: WHAT THE GAME SAYS THE WEAPON DOES.

	Lifted out of the arming announcement, which has read this since
	1.78.0, so the aim preview can fall back on it.

	Some weapons do their work in ways the effect list does not carry.
	The Teleporter is the plainest case: its whole effect is two
	AddTeleport calls (weapons_science.lua:248), and a teleport is not
	damage, a push, fire, smoke, acid, ice, a shield or a terrain write -
	so walking the SpaceDamage list finds nothing to say about the one
	thing it is for.

	The game has the answer in its own words, and has all along:

	    Science_Swap_Description = "Swap places with a nearby tile."

	That holds for every weapon and every item, whatever it does and
	however it does it, which is why the preview asks the game rather
	than growing a branch per weapon.

	The id may carry its fitted upgrades as a suffix, "_A", "_B" or
	"_AB", and the description belongs to the base id, so the suffix
	comes off before asking. The upgrade names are worth hearing too,
	since they are what the suffix means.
--]]
function ITBWeapons.weaponBlurb(pawn, index)
	local blurb = nil
	pcall(function()
		--[[ weaponsOf is declared further down this file, so naming
		     it here would be a nil global at run time - and silently
		     so, inside this pcall. The pawn is asked directly. --]]
		local wid = nil
		if index == 50 then
			wid = "Skill_Repair"
		else
			local okw, w = pcall(function()
				return pawn:GetPoweredWeapons()
			end)
			if okw and type(w) == "table" then wid = w[index] end
		end
		if type(wid) ~= "string" then return end

		local base, suffix = wid:match("^(.-)_(A?B?)$")
		base = base or wid

		local bits = {}
		local d = ITBScreenText and ITBScreenText.raw(base .. "_Description")
		if type(d) == "string" and d ~= "" and d ~= (base .. "_Description") then
			bits[#bits + 1] = d:gsub("[\r\n]+", " ")
		end
		if suffix and suffix ~= "" then
			local fitted = {}
			if suffix:find("A") then fitted[#fitted + 1] = 1 end
			if suffix:find("B") then fitted[#fitted + 1] = 2 end
			for _, n in ipairs(fitted) do
				local u = ITBScreenText.raw(base .. "_Upgrade" .. n)
				if type(u) == "string" and u ~= ""
					and u ~= (base .. "_Upgrade" .. n) then
					bits[#bits + 1] = u
				end
			end
		end
		-- The game's descriptions end in a full stop of their own, and
		-- another one after it reads as a stumble out loud.
		for i, v in ipairs(bits) do bits[i] = (v:gsub("%.%s*$", "")) end
		if #bits > 0 then blurb = table.concat(bits, ". ") end
	end)
	return blurb
end

--[[
	2.12.1: a field is written down the first time it is ever seen.

	iTerrain held 10 on every SpaceDamage of a weapon that changes no
	ground, and the mod read that default as an instruction for three
	builds. These notes are the guard against the same mistake in the
	five fields added below: if one of them turns out to be a default
	rather than an effect, it will appear in the log on the first shot
	of the game and every weapon after it, which is unmistakable.
--]]
local fieldSeen = {}
local function noteField(name, value)
	if fieldSeen[name] then return end
	fieldSeen[name] = true
	LOGF("ITB Weapons: a SpaceDamage carried %s = %s - the first one this "
		.. "run. If this field is a default rather than an effect it will "
		.. "be on every weapon, as iTerrain was.", name, tostring(value))
end

--[[
	Describe what firing skill from origin at target will do, using the
	game's own effect list.
--]]
function ITBWeapons.previewText(pawn, skill, origin, target, verbose)
	local oldPawn = rawget(_G, "Pawn")
	_G.Pawn = pawn

	local okfx, fx = pcall(function()
		return skill:GetSkillEffect(origin, target)
	end)

	_G.Pawn = oldPawn

	if not okfx or fx == nil then
		return label(target) .. ". Preview unavailable."
	end

	local parts = { label(target) }

	local occ = occupantWord(target)
	if occ then parts[#parts + 1] = occ end

	local lines  = {}
	local anyHit = false
	local movesSelf = false
	--[[
		2.11.99: ONE ENTRY PER TILE, AND PER TERRAIN.

		    "turns F4, F4, G4, G4 to terrain 10"

		Two tiles, named four times. 1.83.0 appended a label for every
		SpaceDamage carrying an iTerrain, and a weapon writes more than
		one for the same tile: the mod loader's own addSafeDamage pushes
		up to three for a single square (modapi/skills.lua:100-131),
		each one an iTerrain write, so a duplicate was certain.

		It also kept a single groundTo, overwritten by whichever tile
		came last, so a weapon that turned one tile to water and another
		to rubble would have claimed both went wherever the last one
		did. Tiles are now gathered per destination: a set of labels, so
		a tile cannot be named twice, keyed by the terrain it becomes.
	--]]
	local ground = {}

	local ok = pcall(function()
		for i = 1, fx.effect:size() do
			local sd  = fx.effect:index(i)
			local loc = sd.loc

			-- Script-only entries carry no location.
			if loc ~= nil and loc.x >= 0 and loc.y >= 0 then
				local bits = {}
				local onOwnTile = origin ~= nil
					and loc.x == origin.x and loc.y == origin.y

				if type(sd.iDamage) == "number" and sd.iDamage > 0 then
					local victim = ITBBoard.boardGet("GetPawn", loc)

					--[[
						1.83.0: lethal damage is not a number.

						DAMAGE_DEATH is the game's "whatever is here dies",
						and reading its raw value out as "a hundred and
						eleven damage" says nothing. Worse, a weapon that
						sweeps six tiles with it filled the preview with
						six such lines about empty ground. Only what is
						actually standing there is worth naming; the
						ground itself is covered by the line below.
					--]]
					if sd.iDamage == DAMAGE_DEATH then
						if victim then
							anyHit = true
							bits[#bits + 1] = "kills " .. pname(victim)
								.. " at " .. label(loc)
						elseif ITBBoard.boardIs("IsBuilding", loc) then
							anyHit = true
							bits[#bits + 1] = "destroys the building at " .. label(loc)
						end
					else
						anyHit = true
						local dmgTxt = string.format("%d damage to %s",
							sd.iDamage, victim and pname(victim)
								or (occupantWord(loc) or label(loc)))

						-- Lethality, where health is readable.
						if victim then
							local hp = ITBBoard.pawnGet(victim, "GetHealth")
							if type(hp) == "number" and sd.iDamage >= hp then
								dmgTxt = dmgTxt .. ", destroying it"
							end
						end
						bits[#bits + 1] = dmgTxt
					end
				end

				if validPush(sd.iPush) then
					local word = pushWord(sd.iPush)
					local who  = ITBBoard.boardGet("GetPawn", loc)

					if who or verbose then
						local subject = who and pname(who) or label(loc)
						local txt = subject .. " pushed " .. word

						-- Where the push lands.
						local vec = DIR_VECTORS and DIR_VECTORS[sd.iPush]
						if vec ~= nil then
							local dest = Point(loc.x + vec.x, loc.y + vec.y)
							local okv, valid = pcall(function()
								return Board:IsValid(dest)
							end)
							if okv and valid then
								local into = occupantWord(dest)
								if into then
									txt = txt .. " into " .. into
								end
							else
								txt = txt .. " off the board"
							end
						end

						bits[#bits + 1] = txt
						anyHit = true
					end
				end

				--[[
					1.83.0: creating and REMOVING are opposites.

					iFire and iSmoke carry EFFECT_CREATE or EFFECT_REMOVE,
					and both are non-zero, so "greater than zero" read a
					weapon that puts fire OUT as one that starts it. The
					Terraformer does exactly that - its own script sets
					damage.iSmoke = EFFECT_REMOVE and
					damage.iFire = EFFECT_REMOVE on every tile it sweeps -
					so aiming it was announced as setting six tiles alight.
				--]]
				if sd.iFire == EFFECT_CREATE then
					bits[#bits + 1] = "fire at " .. label(loc)
				elseif sd.iFire == EFFECT_REMOVE and ITBBoard.boardIs("IsFire", loc) then
					bits[#bits + 1] = "puts out the fire at " .. label(loc)
				end
				if sd.iSmoke == EFFECT_CREATE then
					bits[#bits + 1] = "smoke at " .. label(loc)
				elseif sd.iSmoke == EFFECT_REMOVE and ITBBoard.boardIs("IsSmoke", loc) then
					bits[#bits + 1] = "clears the smoke at " .. label(loc)
				end
				if type(sd.iAcid) == "number" and sd.iAcid > 0 then
					bits[#bits + 1] = "acid at " .. label(loc)
				end
				if type(sd.iFrozen) == "number" and sd.iFrozen > 0 then
					bits[#bits + 1] = "freezes " .. label(loc)
				end
				if type(sd.iShield) == "number" and sd.iShield > 0 then
					bits[#bits + 1] = "shields " .. label(loc)
				end

				--[[
					2.12.1: THE FIVE FIELDS THE WALK NEVER OPENED.

					    "and this fix will work for all weapons?"

					It did not, and this is half of why. A SpaceDamage
					carries fourteen fields and this loop read eight of
					them, so an effect that lived in one of the other
					six was dropped whenever the same shot also did
					something readable - silently, and with no way to
					tell from the speech that anything was missing.

					What each one is, from where the game sets it:

					  sPawn     a unit the shot puts on the board -
					            "RockThrown" (weapons_ranged.lua:143),
					            "Wall" (weapons_support.lua:638)
					  sItem     an item it leaves behind -
					            "Freeze_Mine" (weapons_snow.lua:178)
					  iCrack    EFFECT_CREATE, cracking ice
					            (advanced/ae_weapons.lua:818)
					  iInjure   EFFECT_REMOVE heals an injured pilot -
					            Skill_Repair does exactly this
					            (advanced/ae_weapons_base.lua:9) - so
					            EFFECT_CREATE is the injury itself
					  bEvacuate true, a building being evacuated
					            (missions/missions.lua:1072)

					iPawnTeam is the sixth and is left alone: nothing in
					the game ever sets it, so there is no use of it to
					read the meaning off, and guessing one is how
					"terrain 10" happened.

					Which is also why each of these is logged the first
					time it is ever seen. iTerrain taught that a field
					can hold a default that looks like an instruction -
					if one of these fires on every weapon, the log will
					say so plainly instead of the mod announcing five
					things a shot was never going to do.
				--]]
				if type(sd.sPawn) == "string" and sd.sPawn ~= "" then
					noteField("sPawn", sd.sPawn)
					bits[#bits + 1] = "puts "
						.. (ITBBoard.typeName(sd.sPawn) or sd.sPawn)
						.. " on " .. label(loc)
					anyHit = true
				end
				if type(sd.sItem) == "string" and sd.sItem ~= "" then
					noteField("sItem", sd.sItem)
					bits[#bits + 1] = "leaves "
						.. (ITBBoard.itemName(sd.sItem) or sd.sItem)
						.. " on " .. label(loc)
					anyHit = true
				end
				if sd.iCrack == EFFECT_CREATE then
					noteField("iCrack", tostring(sd.iCrack))
					bits[#bits + 1] = "cracks the ice at " .. label(loc)
					anyHit = true
				end
				if sd.iInjure == EFFECT_CREATE then
					noteField("iInjure", "create")
					bits[#bits + 1] = "injures the pilot at " .. label(loc)
					anyHit = true
				elseif sd.iInjure == EFFECT_REMOVE then
					noteField("iInjure", "remove")
					bits[#bits + 1] = "heals the injured pilot at "
						.. label(loc)
					anyHit = true
				end
				if sd.bEvacuate == true then
					noteField("bEvacuate", "true")
					bits[#bits + 1] = "evacuates the building at "
						.. label(loc)
					anyHit = true
				end

				--[[
					1.83.0: the ground it changes.

					A weapon that reshapes the board writes iTerrain, and
					nothing here ever looked at it - so the Terraformer,
					whose whole purpose is to turn grass into sand, could
					be aimed with no word about what it would do to the
					ground. Gathered rather than said tile by tile: six
					separate "turns B2 to sand" would bury everything
					else.
				--]]
				--[[
					2.12.0: and only a terrain the game has named.

					iTerrain is 10 on every SpaceDamage of a weapon that
					changes no ground at all - the Teleporter, which
					writes none (weapons_science.lua:248). So an id the
					game never named is the field's default, meaning
					"leave it alone", and reporting it as a terrain
					change announced four changes that were not going to
					happen. See ITBBoard.terrainName.
				--]]
				if ITBBoard.terrainName(sd.iTerrain) ~= nil then
					local was = ITBBoard.boardGet("GetTerrain", loc)
					if was ~= sd.iTerrain then
						local to = sd.iTerrain
						ground[to] = ground[to] or {}
						ground[to][label(loc)] = true
					end
				end

				if #bits > 0 then
					lines[#lines + 1] = table.concat(bits, ", ")
				elseif onOwnTile then
					--[[
						2.12.1: AND THE MECH'S OWN TILE, WHICH MEANS IT
						MOVES.

						The other half of "will this work for all
						weapons". A teleport or a leap is none of the
						fourteen fields, so the only trace it leaves in
						this list is an entry with nothing in it - and
						the Teleporter proved where those entries sit:
						one at each end, the mech's own tile among them.

						That was caught only while the whole list was
						empty. A weapon that leaps AND damages has a
						full list, so the leap went unmentioned:
						weapons_brute.lua:130 is a charge that does
						both, and weapons_prime.lua:607 punches and then
						leaps.

						An entry on the firing mech's own tile carrying
						no effect of its own is that trace. Damage to
						one's own tile fills bits, so it does not come
						here. What it means cannot be read off the
						entry, so the weapon's own description is used
						for it, which is the game's words for whatever
						this weapon does.
					--]]
					movesSelf = true
				end
			end
		end
	end)

	if not ok then
		return label(target) .. ". Could not read the effect list."
	end

	local destinations = {}
	for to in pairs(ground) do destinations[#destinations + 1] = to end
	table.sort(destinations)
	for _, to in ipairs(destinations) do
		local tiles = {}
		for lab in pairs(ground[to]) do tiles[#tiles + 1] = lab end
		table.sort(tiles)
		lines[#lines + 1] = string.format("turns %s to %s",
			table.concat(tiles, ", "), ITBBoard.terrainWord(to))
		anyHit = true
	end

	if #lines == 0 then
		--[[
			2.12.0: and the weapon's own words when the effect list has
			nothing.

			    "this last message I sent was a weapon from a science
			     mech which will transport its place with the vek and
			     the target said nothing about that"

			"no effect" was never true of the Teleporter - it was true
			of the list the mod was reading. A teleport is none of the
			things a SpaceDamage records, so the game's description is
			the only place the swap is written down, and it is written
			down for every weapon and item there is. See weaponBlurb.
		--]]
		local blurb = ITBWeapons.weaponBlurb(pawn,
			ITBWeapons.index or 0)
		if blurb ~= nil then
			parts[#parts + 1] = blurb
		else
			parts[#parts + 1] = anyHit and "no readable effect" or "no effect"
		end
	else
		parts[#parts + 1] = table.concat(lines, ". ")

		--[[ 2.12.1: and the move it makes on top of all that, which the
		     effect list cannot express. See movesSelf above. --]]
		if movesSelf then
			local blurb = ITBWeapons.weaponBlurb(pawn,
				ITBWeapons.index or 0)
			if blurb ~= nil then parts[#parts + 1] = blurb end
		end
	end

	return table.concat(parts, ". ")
end

-- ------------------------------------------------------- target mode

local function weaponsOf(pawn)
	local ok, w = pcall(function() return pawn:GetPoweredWeapons() end)
	if ok and type(w) == "table" then return w end
	return {}
end

--[[
	What is in a weapon slot, powered or not.

	1.75.0. A player fitted a bought weapon into the second slot, pressed
	2 in the virtual simulator and was told "Weapon 2 armed, but it is not
	readable" - which is nonsense dressed as a fault. The weapon was
	perfectly readable; it had no reactor power, and an unpowered weapon
	does not exist as far as the game is concerned.

	The mod loader's own pawn code is explicit about it. GetPoweredWeapons
	calls getPoweredWeapon, which begins:

	    if not isPowered(ptable[weapon.."_power"] or {1}) then return nil end

	while GetEquippedWeapons returns ptable.primary and ptable.secondary
	whatever their power. So asking both questions tells the slot apart
	from the power, and the player can be told which one is the problem.
--]]
local function equippedOf(pawn)
	local ok, w = pcall(function() return pawn:GetEquippedWeapons() end)
	if ok and type(w) == "table" then return w end
	return {}
end

--[[
	What a weapon costs in reactor power, from the game's own data.

	1.85.0, and the end of the contradiction that stood for three
	sessions: Weapon 1 said "not powered" while Weapon 1 power said
	"nothing to power here". Both came from one wrong assumption.

	The game's weapons_prime.lua defines Titan Fist as

	    Prime_Punchmech = Skill:new{ Class = "Prime", Damage = 2, ... }

	with no PowerCost at all, and global.lua gives the Skill base class
	PowerCost = 0. Skill:new does setmetatable(o, self); self.__index =
	self, so the field resolves through to zero. Titan Fist costs NOTHING
	to run - it is the starting weapon, it has no power pips, and it is
	always ready. "Nothing to power here" was right; "not powered" was a
	lie about the same fact.

	It came about because the mod loader's getPoweredWeapon begins

	    if not isPowered(ptable[weapon.."_power"] or {1}) then return nil end

	and the 8 October log shows primary_power as an EMPTY table. An empty
	power table means the weapon needs no power, not that it has none, so
	GetPoweredWeapons leaves a free weapon out exactly as it leaves an
	unpowered one out. The two cases are only distinguishable from
	PowerCost, which is why it is read here.

	Returns the cost, or nil when the weapon is not a known definition.
--]]
local function powerCostOf(wid)
	if type(wid) ~= "string" or wid == "" then return nil end
	local def = rawget(_G, wid)
	if type(def) ~= "table" then return nil end
	local ok, c = pcall(function() return def.PowerCost end)
	if ok and type(c) == "number" then return c end
	return nil
end

ITBWeapons.powerCostOf = powerCostOf

--[[
	The class penalty, decided rather than overheard.

	The mech screen read "Prime Class Weapon" and "No matching Mech class.
	1 Power penalty applies." out in one breath, which cannot both be
	true. The game's text.lua holds

	    Skill_WrongClass = " No matching Mech class. \n 1 Power penalty
	    applies."
	    TipText_MechClass = "... Weapons not in the same class will cost
	    1 extra Reactor Power."

	so the penalty is real, but it applies only when the weapon's Class
	differs from the mech's. On that mech neither weapon differed:
	pawns.lua gives PunchMech Class = "Prime", and weapons_prime.lua
	gives both Prime_Punchmech and Prime_Lightning Class = "Prime". The
	line had been picked up from the frame's text and pinned on a weapon
	it did not belong to.

	Returns true only when the two classes are known AND differ.
--]]
function ITBWeapons.classPenalty(wid, mechClass)
	if type(mechClass) ~= "string" or mechClass == "" then return false end
	local def = type(wid) == "string" and rawget(_G, wid) or nil
	if type(def) ~= "table" then return false end
	local ok, wclass = pcall(function() return def.Class end)
	if not ok or type(wclass) ~= "string" or wclass == "" then return false end
	return wclass ~= mechClass
end

local function skillName(wid, skill)
	if type(skill) == "table" and type(skill.GetName) == "function" then
		local ok, n = pcall(function() return skill:GetName() end)
		if ok and n and n ~= "" then return tostring(n) end
	end
	return tostring(wid)
end

local function announceTarget()
	local st = ITBWeapons
	if #st.targets == 0 then
		say("No valid targets")
		return
	end

	local t = st.targets[st.ti]
	sayf("Target %d of %d. %s", st.ti, #st.targets,
		ITBWeapons.previewText(st.pawn, st.skill, st.pawn:GetSpace(), t, false))
end

--[[
	Pick the weapon on the pawn under the cursor and enter target mode.
	Repeated presses cycle primary, secondary, then off.
--]]
function ITBWeapons.cycleWeapon()
	if not inMission() then say("Not in a mission") return end
	if ITBDeploy and ITBDeploy.isActive() then
		say("Deployment first: arrows and Enter place your mechs.")
		return
	end

	local st = ITBWeapons

	-- Already targeting: advance to the next weapon or exit.
	local pawn
	if st.mode == "target" and st.pawn then
		pawn = st.pawn
	else
		pawn = ITBWeapons.pickPawn("cursor")
		st.index = 0
	end

	if pawn == nil then
		say("No mech to arm. Select one with A, S or D, or put the cursor on it.")
		return
	end

	if ITBWeapons.canAct(pawn) == false then
		say(turnOverMessage(pawn))
		return
	end

	local refusal = ITBWeapons.attackRefusal(pawn)
	if refusal then say(refusal) return end

	local weapons = weaponsOf(pawn)
	local nextIndex = (st.index or 0) + 1

	--[[
		2.11.81: a spent weapon is cycled past, not armed.

		Cycling is choosing, not refusing - the game greys a spent
		weapon out on its own bar, so W landing on something usable is
		the same behaviour, and the one that was skipped is named so
		the silence is never unexplained.
	--]]
	local skipped = {}
	while nextIndex <= 2 do
		if weapons[nextIndex] == nil then
			nextIndex = nextIndex + 1
		else
			local limit, left = ITBWeapons.usesOf(pawn, nextIndex)
			if limit ~= nil and limit > 0 and left ~= nil and left <= 0 then
				skipped[#skipped + 1] = nextIndex
				LOGF("ITB Weapons: weapon %d on %s is spent (%d of %d "
					.. "use(s) left), so cycling past it",
					nextIndex, ITBBoard.pawnName(pawn), left, limit)
				nextIndex = nextIndex + 1
			else
				break
			end
		end
	end

	if nextIndex > 2 then
		local msg = "Weapon deselected"
		if #skipped > 0 then
			msg = string.format("Weapon %s has no uses left this battle. "
				.. "Weapon deselected.", table.concat(skipped, " and "))
		end
		-- cancel() stays silent when nothing was armed, and the reason
		-- must be heard either way.
		if not ITBWeapons.cancel(msg) then say(msg) end
		return
	end

	local wid   = weapons[nextIndex]
	local skill = rawget(_G, wid)

	if type(skill) ~= "table" then
		sayf("Weapon %s is not readable", tostring(wid))
		return
	end

	local origin = pawn:GetSpace()

	local oldPawn = rawget(_G, "Pawn")
	_G.Pawn = pawn
	local okT, targets = pcall(function()
		return extract_table(skill:GetTargetArea(origin))
	end)
	_G.Pawn = oldPawn

	st.mode    = "target"
	st.pawn    = pawn
	st.index   = nextIndex
	st.skill   = skill
	st.targets = (okT and targets) or {}
	st.ti      = 1

	--[[
		2.11.81: and how many uses are left, when the weapon has a
		limit at all. Said at ARMING, because "no uses left" arriving
		only when the shot is taken is a turn already spent deciding.
		A weapon with no limit says nothing extra.
	--]]
	local uses = ITBWeapons.usesPhrase(pawn, nextIndex)
	sayf("%s, weapon %d, %s.%s %d targets.",
		pname(pawn), nextIndex, skillName(wid, skill),
		uses and (" " .. uses .. ".") or "", #st.targets)

	if #st.targets > 0 then announceTarget() end
end

--[[
	Enter targeting for a weapon the GAME has just armed - via its own
	1 / 2 / Repair hotkeys or a mouse click. This is the main route into
	targeting; nothing here arms anything itself.
--]]
function ITBWeapons.enterTarget(pawn, index, name)
	if pawn == nil then return end
	-- 2.11.81: the index is already a parameter here, so a spent weapon
	-- is refused when it is armed rather than when the shot is taken.
	local refusal = ITBWeapons.attackRefusal(pawn, index)
	if refusal then say(refusal) return end
	if ITBWeapons.canAct(pawn) == false then
		say(turnOverMessage(pawn))
		return
	end

	local skill
	if index == 50 then
		skill = rawget(_G, "Skill_Repair")
	else
		local w = weaponsOf(pawn)
		skill = w[index] and rawget(_G, w[index]) or nil
	end

	--[[
		Nothing to arm. Which of the two reasons it is matters a great
		deal to a player holding a weapon he has just paid for.
	--]]
	if type(skill) ~= "table" then
		local fitted = (index ~= 50) and equippedOf(pawn)[index] or nil

		if fitted == nil then
			LOGF("ITB Weapons: slot %s is empty on this mech", tostring(index))
			sayf("This mech has nothing in weapon slot %s.", tostring(index))
			return
		end

		local wname = skillName(fitted, rawget(_G, tostring(fitted)))
		local cost  = powerCostOf(tostring(fitted))

		--[[
			1.85.0: a weapon that costs no power is left out of
			GetPoweredWeapons exactly as an unpowered one is, so a slot
			must not be refused on that evidence alone. Titan Fist is such
			a weapon - PowerCost 0, inherited from the Skill base class -
			and refusing it told a player his starting weapon could not be
			fired. It is armed from the equipped slot instead.
		--]]
		if cost == 0 then
			LOGF("ITB Weapons: slot %d holds %s, which costs no power - arming it",
				index, tostring(fitted))
			skill = rawget(_G, tostring(fitted))
		end

		if type(skill) ~= "table" then
			LOGF("ITB Weapons: slot %d holds %s but it is not powered (cost %s)",
				index, tostring(fitted), tostring(cost))
			sayf("%s is fitted in that slot but has no reactor power, so it "
				.. "cannot be fired. It needs %s. Give it power on the mech screen.",
				wname, (cost and cost > 0)
					and string.format("%d power", cost) or "reactor power")
			return
		end
	end

	local origin = pawn:GetSpace()
	local oldPawn = rawget(_G, "Pawn")
	_G.Pawn = pawn
	local okT, targets = pcall(function()
		return extract_table(skill:GetTargetArea(origin))
	end)
	_G.Pawn = oldPawn

	local st = ITBWeapons
	st.mode    = "target"
	st.pawn    = pawn
	st.index   = index
	st.skill   = skill
	ITBWeapons.lastPawn = pawn
	st.targets = (okT and targets) or {}
	st.ti      = 1

	--[[
		What the weapon DOES, not only what it is called.

		1.78.0, asked for directly: "can't you make 1 and 2 tell me which
		weapon that is and what it does?" The game keeps a one-line
		description against every weapon id - Prime_Lightning_Description
		is "Chain damage through adjacent targets." - and the mod has had
		the id in hand the whole time.

		2.12.0: the lookup itself now lives in weaponBlurb, so the
		aim preview can fall back on the same words. The note above is
		kept here because this is where it was asked for.
	--]]
	local blurb = ITBWeapons.weaponBlurb(pawn, index)

	if blurb then
		sayf("%s armed. %s. %d targets. Arrows to choose, Enter to fire.",
			tostring(name), blurb, #st.targets)
	else
		sayf("%s armed. %d targets. Arrows to choose, Enter to fire.",
			tostring(name), #st.targets)
	end

	if #st.targets > 0 then
		ITBBoard.cursor = st.targets[1]
		announceTarget()
	end
end

function ITBWeapons.nextTarget(step)
	local st = ITBWeapons
	if st.mode ~= "target" or #st.targets == 0 then return false end

	st.ti = st.ti + step
	if st.ti > #st.targets then st.ti = 1 end
	if st.ti < 1            then st.ti = #st.targets end

	-- Keep the board cursor on the target being described.
	ITBBoard.cursor = st.targets[st.ti]

	announceTarget()
	return true
end

function ITBWeapons.describeTargetFully()
	local st = ITBWeapons
	if st.mode ~= "target" or #st.targets == 0 then return false end

	local t = st.targets[st.ti]
	say(ITBWeapons.previewText(st.pawn, st.skill, st.pawn:GetSpace(), t, true))
	return true
end

-- --------------------------------------------------------- move mode

--[[
	Movement uses the game's own pathfinding. Weapon index 0 is the Move
	skill, per the mod loader's own mapping in modapi/pawn.lua.
--]]
function ITBWeapons.startMove()
	if not inMission() then say("Not in a mission") return end
	if ITBDeploy and ITBDeploy.isActive() then
		say("Deployment first: arrows and Enter place your mechs.")
		return
	end

	local pawn = ITBBoard.boardGet("GetPawn", ITBBoard.cursor)
	if pawn == nil then
		say("No unit under the cursor")
		return
	end

	-- Only your own units take orders. 0.12 let v start a move for
	-- whatever stood under the cursor, including vek (pawn 15 in the log).
	if not ours(pawn) then
		sayf("%s is not one of yours", ITBBoard.pawnName(pawn))
		return
	end

	if ITBWeapons.canAct(pawn) == false then
		say(turnOverMessage(pawn))
		return
	end
	--[[
		2.10.0: advice. Post_Move ("move again after shooting") and Shifty
		("after attacking, gain 1 free tile movement") both hand a mech a
		second move that IsMovementSpent does not know about, so refusing
		here would lock a pilot out of their own ability.
	--]]
	if ITBWeapons.hasMoved(pawn) then
		sayf("%s has already moved this turn. Left Shift undoes it.",
			ITBBoard.pawnName(pawn))
	end

	local ok, tiles = pcall(function()
		return extract_table(Board:GetReachable(
			pawn:GetSpace(), pawn:GetMoveSpeed(), pawn:GetPathProf()))
	end)

	--[[
		2.10.0: said, not obeyed. An empty reachable list is the game's
		answer for an ordinary mech; a mech that can fly or walk through
		Vek may still have somewhere to go.
	--]]
	if not ok or tiles == nil or #tiles == 0 then
		say("The game lists no moves for this mech. Arrows still reach "
			.. "every tile, and Enter will try.", false)
		tiles = tiles or {}
	end

	local st = ITBWeapons
	st.mode    = "move"
	st.pawn    = pawn
	st.skill   = nil
	st.index   = 0
	st.targets = tiles
	st.ti      = 1

	sayf("Move %s. %d destinations. %s",
		pname(pawn), #tiles, label(tiles[1]))
	ITBBoard.cursor = tiles[1]
end

local function announceMoveTarget()
	local st = ITBWeapons
	local t  = st.targets[st.ti]
	sayf("%d of %d. %s", st.ti, #st.targets, ITBBoard.tileBrief(t))
end

function ITBWeapons.nextMove(step)
	local st = ITBWeapons
	if st.mode ~= "move" or #st.targets == 0 then return false end

	st.ti = st.ti + step
	if st.ti > #st.targets then st.ti = 1 end
	if st.ti < 1            then st.ti = #st.targets end

	ITBBoard.cursor = st.targets[st.ti]
	announceMoveTarget()
	return true
end

-- ----------------------------------------------------------- confirm

--[[
	Execute. Pawn:FireWeapon(point, weaponIndex) is used by memedit's own
	scanners, so the call is real - but whether the game accepts it from a
	hotkey, and whether the move stays undoable, is NOT yet verified. The
	result is logged either way.
--]]
--[[
	Check afterwards what actually changed, and say it.

	FireWeapon returning cleanly is not proof that anything happened, so
	the state around the action is captured first and compared once the
	board has settled. This doubles as the player's confirmation that the
	action landed.
--]]
local function verifyAction(pawn, mode, target, before, attempt)
	local okBusy, busy = pcall(function() return Board:GetBusyState() end)
	if okBusy and busy ~= 0 and (attempt or 0) < 8 then
		-- Still animating; look again shortly.
		modApi:scheduleHook(400, function()
			verifyAction(pawn, mode, target, before, (attempt or 0) + 1)
		end)
		return
	end

	if mode == "move" then
		local okp, now = pcall(function() return pawn:GetSpace() end)
		if not okp or now == nil then
			say("Could not confirm the move", false)
			return
		end

		if now.x == before.x and now.y == before.y then
			--[[
				1.95.0: the move was attempted and the game declined it.
				Where the mod's record says this mech has already moved,
				that is the likely reason and is worth saying - but it is
				said AFTER the game has had its say, never instead of
				letting it answer.
			--]]
			if ITBWeapons.hasMoved(pawn) then
				sayf("Did not move. %s has already moved this turn. "
					.. "Left Shift undoes the move.", ITBBoard.pawnName(pawn))
			else
				--[[
					2.10.12: "DID NOT MOVE" IS HALF AN ANSWER.

					    "I am trying to move my mech to tile g3 but I
					     can't because of a smoke message"

					There was no smoke. His log, 21:00:21 onward:

					    click move - Cannon Mech to G3
					    Sand Tile | If damaged, turns into Smoke. Units
					      in Smoke cannot attack or repair.
					    click move did not take, Cannon Mech still at (6,3)
					    move to (5,1) had NO effect

					The sand tooltip is what the mod's own click raised
					under the cursor, and the automatic reader read it
					out. It is the description of the tile he was aiming
					AT, not a reason - sand only becomes smoke if it is
					damaged. He heard it, then heard "Did not move", and
					joined the two. Six more presses followed.

					The mod could have told him. moveRefusal already asks
					the game, through Board:GetReachable, and would have
					answered "no path to it" or named what is in the way.
					It is said before the press as advice; now the game
					has refused, the same words are the ANSWER, and they
					are worth more here than there.
				--]]
				local why = nil
				pcall(function() why = ITBWeapons.moveRefusal(pawn, target) end)

				--[[
					And where it CAN get to, which is the part he can act
					on. The game's own list, nearest the tile he wanted.
				--]]
				--[[
					2.10.13: but NOT when the unit cannot move at all.

					A webbed mech still has a reachable list - the game
					keeps the web as a separate question, see immobile() -
					so this search happily finds a tile and the mod would
					follow "Webbed, it cannot move" with "the closest the
					game will take it is F3". Offering somewhere to go to
					a unit that is going nowhere is worse than silence.
				--]]
				local held = nil
				pcall(function() held = ITBWeapons.immobile(pawn) end)

				local best, bestD = nil, nil
				if held == nil then
					pcall(function()
						for _, q in ipairs(ITBWeapons.reachable(pawn) or {}) do
							local d = math.abs(q.x - target.x)
								+ math.abs(q.y - target.y)
							if bestD == nil or d < bestD then best, bestD = q, d end
						end
					end)
				end

				local line = "Did not move"
				if why then
					line = line .. ". " .. why:sub(1, 1):upper() .. why:sub(2)
				end
				if held ~= nil then
					-- The status is the whole answer; nothing to add.
				elseif best ~= nil and bestD ~= nil and bestD > 0 then
					line = line .. string.format(
						". The closest the game will take it is %s, %d tile%s short",
						label(best), bestD, (bestD == 1) and "" or "s")
				elseif best == nil then
					line = line .. ". The game lists nowhere for it to go"
				end
				say(line .. ".", false)
				LOGF("ITB Weapons: refused move to %s - %s; held=%s; "
					.. "nearest reachable %s; status %s",
					label(target), tostring(why), tostring(held),
					best and label(best) or "none",
					ITBWeapons.statusDump(pawn))
			end
			LOGF("ITB Weapons: move to (%d,%d) had NO effect - still at (%d,%d), "
				.. "IsActive %s, mod's record moved=%s",
				target.x, target.y, now.x, now.y,
				tostring(ITBWeapons.canAct(pawn)),
				tostring(ITBWeapons.hasMoved(pawn)))
		else
			sayf("Now at %s", label(now))
			ITBWeapons.lastPawn = pawn
			ITBBoard.cursor     = now
			LOGF("ITB Weapons: move confirmed, pawn now at (%d,%d), IsActive after %s",
				now.x, now.y, tostring(ITBWeapons.canAct(pawn)))
		end
		return
	end

	-- Attack: compare the victim.
	local victim = ITBBoard.boardGet("GetPawn", target)

	if before.victimName == nil then
		say("Attack resolved", false)
		return
	end

	--[[
		1.53.0: an empty tile does not mean a dead unit.

		"I hit a vek and always get a message that it was destroyed,
		although sometimes the vek is still there." This is the mod, not
		the game. The check was simply "is there still a pawn on the tile
		I aimed at", and a great many attacks in this game move their
		victim - a punch knocks it back, an artillery shell pushes
		everything around the blast, the Vek itself may leap away as the
		shot lands. The tile is then empty and the unit is alive one
		square further on, which was reported as a kill.

		The unit is now followed by its id instead of by the tile. It is
		dead only if the board no longer has it anywhere, or if the game
		says IsDead; otherwise the mod says where it ended up and what
		health it has left.
	--]]
	local still = victim
	if still == nil and before.victimId ~= nil then
		pcall(function() still = Board:GetPawn(before.victimId) end)
	end

	local dead = (still == nil)
	if not dead then
		local okd, d = pcall(function() return still:IsDead() end)
		if okd and d == true then dead = true end
	end

	if dead then
		eventSayf("%s destroyed", before.victimName)
		LOGF("ITB Weapons: attack confirmed, %s (id %s) is gone from the board",
			before.victimName, tostring(before.victimId))
		return
	end

	if victim == nil then
		--[[
			Alive, but no longer where it was aimed at: the attack moved
			it. Where it went matters as much as the damage.
		--]]
		local oks, now = pcall(function() return still:GetSpace() end)
		local hp = ITBBoard.pawnGet(still, "GetHealth")
		local moved = (oks and now) and (", now at " .. label(now)) or ""
		local hurt  = ""
		if type(hp) == "number" and type(before.victimHp) == "number" then
			hurt = (hp < before.victimHp)
				and string.format(", %d health left", hp)
				or ", unharmed"
		end
		eventSayf("%s survived%s%s", before.victimName, moved, hurt)
		LOGF("ITB Weapons: %s left the target tile but is alive%s, health %s -> %s",
			before.victimName, moved, tostring(before.victimHp), tostring(hp))
		return
	end

	local hp = ITBBoard.pawnGet(victim, "GetHealth")
	if type(hp) == "number" and type(before.victimHp) == "number" then
		if hp < before.victimHp then
			eventSayf("%s now %d health", pname(victim), hp)
			LOGF("ITB Weapons: attack confirmed, health %d -> %d",
				before.victimHp, hp)
		else
			--[[
				2.10.19: A REPAIR IS NOT A FAILED ATTACK.

				His 09:50:48 log, four lines in the same second:

				    FireWeapon returned without error
				    Triggering voice id Mech_Repaired
				    new text burst of 2 strings: UNIT REPAIRED | Turn Over
				    attack had NO effect on health (4)

				and again at 09:51:27. He repaired a mech, the game
				said so out loud, and the mod answered "unharmed" -
				measuring an attack's damage against a heal. Health
				does not move when the mech is already at full, and
				repair also clears fire, acid and smoke, so health was
				the wrong question to be asking at all.

				The game draws its own word for it, text.lua:

				    Alert_Healed = "UNIT REPAIRED",

				so the mod reads that rather than guessing from a
				number. If the game did not say it, nothing changes.
			--]]
			local healed = false
			pcall(function()
				healed = ITBScreenText ~= nil
					and ITBScreenText.visible("Alert_Healed") == true
			end)

			if healed then
				eventSayf("%s repaired, %d health", pname(victim), hp)
				LOGF("ITB Weapons: the game drew Alert_Healed, so this was a "
					.. "repair, not a miss (health %d)", hp)
			else
				eventSayf("%s unharmed", pname(victim))
				LOGF("ITB Weapons: attack had NO effect on health (%d)", hp)
			end
		end
	else
		say("Attack resolved", false)
	end
end

--[[
	MOVE THE WAY A PLAYER MOVES (2.0.0).

	Every move this mod has ever made went through pawn:FireWeapon(p, 0),
	the move skill. The mech arrives, the turn accounting is right, and
	two things the game offers the player never work:

	  * Pawn:IsUndoPossible() has returned false twelve times out of
	    twelve across every log of this project, and no mech has ever
	    moved back.
	  * RESET TURN is drawn greyed out even after a mech has moved and
	    attacked. The 12 October screenshot shows UNDO MOVE and RESET
	    TURN both dim while End Turn is lit, and the game's own tooltip
	    for the greyed button reads "Available after taking at least one
	    action" - so the game did not count the actions as actions.

	One cause explains both: the engine fills its undo buffer, and counts
	the turn as having begun, from the player's own input - select the
	mech, click the tile. FireWeapon walks in through a side door.

	So a move is now made the way a player makes it, with the click
	machinery this mod already uses for deployment
	(ITBBoard.clickTile / tileToScreen, which the deployment logs show
	landing on the right tile). FireWeapon stays as the fallback for the
	cases a click cannot cover, and the log records which route was used
	and what the game then said about undoing it - so the next log either
	proves this or kills it.

	Not attempted while a weapon is armed: a click on a tile would FIRE
	it, not move there. That case goes straight to FireWeapon.
--]]
--[[
	2.11.84: HAS THE GAME REFUSED THIS MOVE?

	    "I discovered a bug with seleka pilot: if the mech didn't move
	     he can attack twice, I attacked the 1st time but I was able to
	     move later"

	Silica's ability is "Mech can act twice if it does not move", so
	once it has attacked, moving is no longer hers to do - and the game
	knows. His 15:50 log, the whole thing:

	    15:49:47  Weapon 1 pressed - selected pawn 2, game armed 1
	    15:49:54  click attack - Artillery Mech weapon 1 at E2
	    15:49:55  click attack settled - Artillery Mech active TRUE
	    15:50:38  click move - clicking Artillery Mech on E6 first to
	              arm Move (game had 2 selected, armed id nil)
	    15:50:38  click move - Artillery Mech to G6 (armed id nil,
	              selected 2)
	    15:50:43  click move did not take, still at (2,3) - falling
	              back to FireWeapon
	    15:50:43  move confirmed, pawn now at (2,1)

	"active TRUE" after the attack is the ability itself: the mech may
	act again, because it had not moved. Then the game declined the
	move - for five seconds, across two clicks - and the fallback walked
	round the refusal through FireWeapon, which runs a weapon without
	the game's rules. The same hole that moved one mech six times in a
	turn in 0.23.0 and fired from smoke in 2.10.8.

	The signal is the one 2.10.8 found for attacks, and the split in his
	log is just as total:

	    15:49:00  armed id 0,   selected 0  -> the move landed
	    15:50:38  armed id nil, selected 2  -> it never took

	Clicking a mech's own tile is what arms Move, and the game arms it
	as weapon 0 when the move is legal. A mech the game HAS SELECTED and
	still will not arm Move for is a refusal. With nothing selected, nil
	means only that there was nothing to arm - which is why the
	selection is half the test, exactly as in hotkeys.lua.

	This asks the game now rather than trusting a value read before the
	clicks, because arming can simply be slower than the first look. It
	decides nothing itself: no list of abilities, no model of what Double
	Shot means. Road_Runner, Flying, Post_Move and whatever is added
	later all come out right because the answer is the game's.

	Returns refused, selectedId, armedId.
--]]
function ITBWeapons.moveRefusedByGame(pawn)
	if pawn == nil then return false, nil, nil end

	local id, sel, armed = nil, nil, nil
	pcall(function() id = pawn:GetId() end)
	pcall(function() sel = Board:GetSelectedPawnId() end)
	pcall(function()
		if pawn:IsWeaponArmed() then armed = pawn:GetArmedWeaponId() end
	end)

	if id == nil or sel ~= id or armed == 0 then
		return false, sel, armed
	end

	LOGF("ITB Weapons: the game would not arm Move for %s, which it has "
		.. "selected (armed id %s) - not overriding it",
		ITBBoard.pawnName(pawn), tostring(armed))
	return true, sel, armed
end

local function clickMove(pawn, target, before)
	if ITBBoard == nil or ITBBoard.clickTile == nil then return false end
	if ITBBoard.tileToScreen(target) == nil then
		LOG("ITB Weapons: no screen position for the target tile, using FireWeapon")
		return false
	end

	--[[
		2.0.2: ARMED ID 0 IS "MOVE", NOT A WEAPON.

		2.0.0 refused to click whenever anything was armed, and the 12
		October log shows that refusing in exactly the state where
		clicking is right:

			22:29:40  ITB Hotkeys: armed weapon changed nil -> 0
			22:29:49  move asked for Cannon Mech, IsActive true
			22:29:49  a weapon is armed, so a tile click would fire it
			22:29:49  FireWeapon(1,2) index 0 on pawn 1

		so every move still went the old way and nothing was tested. The
		mod loader names the ids itself (modapi/pawn.lua, GetArmedWeapon):

			if armedWeaponId == 0 then return "Move"
			elseif armedWeaponId == 1 ... "primary"
			elseif armedWeaponId == 2 ... "secondary"
			elseif armedWeaponId == 50 ... "Skill_Repair"

		Id 0 means the game is already waiting for a tile to move to,
		which is the best possible moment to click one. A real weapon -
		1, 2 or 50 - is the case where a click would fire, and that one
		still goes to FireWeapon.
	--]]
	local armedId = nil
	pcall(function()
		if pawn:IsWeaponArmed() == true then
			armedId = pawn:GetArmedWeaponId()
		end
	end)

	if armedId ~= nil and armedId ~= 0 then
		LOGF("ITB Weapons: weapon %s is armed, so a tile click would fire "
			.. "it - moving with FireWeapon instead", tostring(armedId))
		return false
	end

	local id = nil
	pcall(function() id = pawn:GetId() end)
	if id == nil then return false end

	--[[
		2.10.12: the tile tooltip this click raises is not the answer.

		Clicking a destination parks the cursor on it, the game draws
		that tile's description, and the automatic reader speaks it. On
		his G3 attempt that description was

		    Sand Tile | If damaged, turns into Smoke. Units in Smoke
		    cannot attack or repair.

		which he reasonably took for the reason the move failed. It is
		not a reason at all - it is what sand does if something damages
		it. The move's own report follows a few seconds later and is the
		answer, so the reader is held off until it has spoken.
	--]]
	if ITBScreenText then ITBScreenText.quietUntil = os.clock() + 5.5 end

	-- Is the game's own selection already on this mech? If not, select it
	-- first, exactly as a player would, and give the click time to land.
	local selectedId = nil
	pcall(function()
		local sel = Board:GetSelectedPawn()
		if sel then selectedId = sel:GetId() end
	end)

	--[[
		2.2.0: NOTHING ARMED MEANS THE GAME IS NOT WAITING FOR A TILE.

		Armed id 0 is Move - the game is asking which tile, and a click
		answers it. Armed id nil is a mech that is merely selected, and
		the 13 October log shows the difference exactly:

			07:19:55  click move - Combat Mech to D5 (armed id 0,
			          selected 0)
			07:19:58  click move landed, now at (3,4),
			          IsUndoPossible true

			07:21:23  click move - Combat Mech to C5 (armed id nil,
			          selected 0)
			07:21:26  click move did not take, still at (3,4)

		Clicking the mech's own tile is what arms Move, so that is done
		first whenever the game is not already waiting - whether because
		another mech is selected, or because nothing is armed.
	--]]
	local delay = 0
	if selectedId ~= id or armedId ~= 0 then
		local okHere, here = pcall(function() return pawn:GetSpace() end)
		if not okHere or here == nil then return false end
		LOGF("ITB Weapons: click move - clicking %s on %s first to arm "
			.. "Move (game had %s selected, armed id %s)",
			ITBBoard.pawnName(pawn), label(here), tostring(selectedId),
			tostring(armedId))
		ITBBoard.clickTile(here, false)
		delay = 1400
	end

	LOGF("ITB Weapons: click move - %s to %s, the player's own route "
		.. "(armed id %s, selected %s)",
		ITBBoard.pawnName(pawn), label(target),
		tostring(armedId), tostring(selectedId))
	ITBWeapons.justFired = os.clock()
	ITBWeapons.lastPawn  = pawn

	sayf("Moving to %s", label(target))

	modApi:scheduleHook(delay, function()
		pcall(function() ITBBoard.clickTile(target, false) end)
	end)

	--[[
		2.2.0: WATCH FOR THE ARRIVAL, AND NEVER FIGHT AN UNDO.

		2.1.0 looked once, 2.6 s after the click, and a single look is
		not enough to tell "never arrived" from "arrived and the player
		has since undone it". The 13 October log caught the mod undoing
		the player's own undo:

			07:15:35  click move - Cannon Mech to F4
			07:15:37  undo pressed ... IsUndoPossible true
			07:15:37  the undo key moved the mech back on its own
			07:15:38  click move did not take, still at (3,2)
			          - falling back to FireWeapon
			07:15:38  move confirmed, pawn now at (4,2)

		The mech had arrived, Shift put it back exactly as asked, and
		then this fallback dragged it out again - by FireWeapon, which
		is why every undo after that failed. That is the "after moving
		it again the old behaviour starts" in one sequence.

		So the mech is watched every 600 ms: the first sight of it on
		the target tile is the move, and the watch stops there. The
		fallback only runs if it never arrived at all AND no undo was
		pressed in the meantime.
	--]]
	local startedAt = os.clock()
	ITBWeapons.clickMoveAt = startedAt

	local function undoPressedSince()
		local at = ITBHotkeys and ITBHotkeys.undoPressedAt
		return type(at) == "number" and at >= startedAt
	end

	local watch
	watch = function(tries)
		local okp, now = pcall(function() return pawn:GetSpace() end)
		local arrived = okp and now ~= nil
			and now.x == target.x and now.y == target.y

		if arrived then
			ITBWeapons.moved[id] = true

			-- The whole point of the change, recorded either way.
			local undo = nil
			pcall(function() undo = pawn:IsUndoPossible() end)
			LOGF("ITB Weapons: click move landed, %s now at (%d,%d), "
				.. "IsUndoPossible %s", ITBBoard.pawnName(pawn),
				now.x, now.y, tostring(undo))

			--[[
				2.10.65: and EVERY mech's undo state, not just this
				one's. The other candidate for what retires a mech's
				undo is the NEXT mech moving, and a line about the
				pawn that just moved can never show that.
			--]]
			pcall(function()
				if ITBHotkeys and ITBHotkeys.undoAudit then
					ITBHotkeys.undoAudit(string.format(
						"after %s landed its move",
						ITBBoard.pawnName(pawn)))
				end
			end)

			verifyAction(pawn, "move", target, before, 0)
			return
		end

		if undoPressedSince() then
			LOGF("ITB Weapons: click move - undo was pressed since, so %s "
				.. "is left where the game put it", ITBBoard.pawnName(pawn))
			return
		end

		if tries > 1 then
			modApi:scheduleHook(600, function() pcall(watch, tries - 1) end)
			return
		end

		--[[
			2.11.84: A GAME THAT WILL NOT ARM MOVE IS SAYING NO.

			    "I discovered a bug with seleka pilot: if the mech
			     didn't move he can attack twice, I attacked the 1st
			     time but I was able to move later"

			Silica's ability is "Mech can act twice if it does not
			move", so once it has attacked, moving is no longer hers to
			do - and the game knows. His 15:50 log, the whole thing:

			    15:49:47  Weapon 1 pressed - selected pawn 2, game armed 1
			    15:49:54  click attack - Artillery Mech weapon 1 at E2
			    15:49:55  click attack settled - active TRUE
			    15:50:38  click move - clicking Artillery Mech on E6
			              first to arm Move (selected 2, armed id nil)
			    15:50:38  click move - Artillery Mech to G6
			              (armed id nil, selected 2)
			    15:50:43  click move did not take, still at (2,3)
			              - falling back to FireWeapon
			    15:50:43  move confirmed, pawn now at (2,1)

			"active TRUE" after the attack is the ability: it may act
			again, because it had not moved. Then the game declined the
			move - for five seconds, through two clicks - and this
			fallback walked round the refusal through FireWeapon, which
			runs a weapon without the game's rules.

			The signal is the one 2.10.8 found for attacks, and the
			split in this log is just as total:

			    15:49:00  armed id 0,   selected 0  -> move landed
			    15:50:38  armed id nil, selected 2  -> never took

			Clicking a mech's own tile is what arms Move, and the game
			arms it as weapon 0 when the move is legal. A mech the game
			has SELECTED and still will not arm Move for is a refusal.
			With nothing selected, nil means only that there was
			nothing to arm - which is why the selection is half the
			test, exactly as it is in hotkeys.lua.

			Asked again here rather than trusting the value read before
			the clicks, because the arming may simply have been slower
			than the first look.
		--]]
		local refused, selNow, armNow = ITBWeapons.moveRefusedByGame(pawn)
		if refused then
			sayf("The game will not let %s move now.",
				ITBBoard.pawnName(pawn))
			return
		end

		LOGF("ITB Weapons: click move did not take, %s still at (%s,%s) "
			.. "- falling back to FireWeapon (selected %s, armed id %s)",
			ITBBoard.pawnName(pawn),
			okp and tostring(now.x) or "?", okp and tostring(now.y) or "?",
			tostring(selNow), tostring(armNow))

		local ok = pcall(function() pawn:FireWeapon(target, 0) end)
		if ok then
			ITBWeapons.moved[id] = true
			modApi:scheduleHook(500, function()
				pcall(function() verifyAction(pawn, "move", target, before, 0) end)
			end)
		else
			say("That move failed. Check the log.")
		end
	end

	-- First look once the click has had time to travel (about 1.3 s),
	-- then every 600 ms up to roughly four seconds.
	modApi:scheduleHook(delay + 1400, function() pcall(watch, 5) end)

	return true
end

--[[
	2.10.92: ATTACK THE WAY A PLAYER ATTACKS, FOR THE SAME REASON MOVES
	WERE CHANGED IN 2.0.0.

	    "I used undo a lot of times and I used my mech many times in the
	     1st turn to show you how bad is this bug"

	His 21:03 log, six undos, six allowed, every one after the mech had
	fired, and after each one the mech was active and attacked again:

	    21:03:29  after FireWeapon on pawn 0 settled - Combat Mech at D4
	              [active false, undoPossible true]
	    21:03:35  undo pressed - noted, not acted on
	    21:03:36  the undo key moved the mech back on its own
	    21:03:38  after undo, pawn 0 at (3,3), IsActive true
	    21:03:46  click move landed, Combat Mech now at (5,4)
	    21:03:52  after FireWeapon on pawn 0 settled

	This is the disease his MOVES had, and the note above clickMove says
	what cured it: "the engine fills its undo buffer, and counts the turn
	as having begun, from the player's own input - select the mech, click
	the tile. FireWeapon walks in through a side door." Moves went
	through the front door in 2.0.0 and their undo has behaved since.
	Attacks never did.

	The front door for an attack is: arm the weapon, then click the
	target. Arming cannot be clicked - his in-mission probe lists two
	placed buttons on the whole combat screen, UNDO MOVE and RESET TURN,
	and no weapon box - but it can be typed, and the game holds the key
	itself in settings.hotkeys (modapi/hotkey.lua: WEAPON1 = 19,
	WEAPON2 = 20). So the mod presses the player's own binding.

	Nothing here is assumed. The chain stops at the first step that
	cannot be proven, and every stop falls back to FireWeapon, which is
	exactly what this build did before:

	  1. the game must have a key stored for this weapon
	  2. it must be a letter or a digit, so the virtual-key code is
	     certain rather than guessed
	  3. the target tile must have a screen position
	  4. after the key, the game must report that very weapon armed -
	     pawn:GetArmedWeaponId() - or nothing is clicked

	Only then is the tile clicked, and the game resolves the attack
	under its own rules, including whatever it decides about the undo.
	The mod is not enforcing a rule here; it is stopping its own side
	door from suspending one.
--]]
local WEAPON_HOTKEY = { [1] = 19, [2] = 20 }

local function gameHotkey(index)
	local slot = WEAPON_HOTKEY[index]
	if slot == nil then return nil, "weapon " .. tostring(index)
		.. " has no hotkey slot the game names" end

	local keys = nil
	pcall(function() keys = modApi and modApi.hotkey and modApi.hotkey.keys end)
	if type(keys) ~= "table" then
		return nil, "the game's hotkey table is not readable"
	end

	local code = keys[slot]
	if code == nil then
		return nil, string.format("the game has no key stored in slot %d", slot)
	end

	local vk = ITBSpeech.keyCodeFor(code)
	if vk == nil then
		return nil, string.format("the game's key for slot %d is %s, which "
			.. "is not a letter or a digit", slot, tostring(code))
	end
	return vk, string.format("slot %d holds %s", slot, tostring(code))
end
ITBWeapons.gameHotkey = gameHotkey

local function clickAttack(pawn, target, index, before)
	if ITBSpeech == nil or ITBSpeech.key == nil then return false end
	if ITBBoard == nil or ITBBoard.clickTile == nil then return false end
	if ITBBoard.tileToScreen(target) == nil then
		LOG("ITB Weapons: click attack - no screen position for the target")
		return false
	end

	local vk, why = gameHotkey(index)
	if vk == nil then
		LOGF("ITB Weapons: click attack - not possible, %s", why)
		return false
	end

	local id, selectedId, armedId = nil, nil, nil
	pcall(function() id = pawn:GetId() end)
	pcall(function()
		local sel = Board:GetSelectedPawn()
		if sel then selectedId = sel:GetId() end
	end)
	pcall(function() armedId = pawn:GetArmedWeaponId() end)

	-- The game must be looking at this mech before its weapon key means
	-- anything, the same first step clickMove takes.
	local delay = 0
	if selectedId ~= id then
		local okHere, here = pcall(function() return pawn:GetSpace() end)
		if not okHere or here == nil then return false end
		LOGF("ITB Weapons: click attack - clicking %s on %s first to select "
			.. "it (game had %s selected)", pname(pawn), label(here),
			tostring(selectedId))
		ITBBoard.clickTile(here, false)
		delay = 1400
	end

	--[[
		2.10.93: IF HE ARMED IT HIMSELF, DO NOT TOUCH THE KEY.

		    "btw I am using 1,2 to select weapon and not w. does it make
		     any diffrence ?"

		It does, and 2.10.92 got it wrong. When he arms weapon 1 with
		the game's own 1 key, the game is already in exactly the state
		this function was trying to reach - and tapping that key a
		second time is not a second arming, it is whatever the game
		does to a key pressed twice. The game's own disarm line, in his
		probe, is "[ Right Click ] or [ Q ]", so the weapon keys are
		the toggle's other half and pressing one again is not safe to
		assume harmless.

		So the key is only sent when the game is NOT already holding
		the weapon the mod is about to fire. His way round - arm with
		1 or 2, then let the mod click the target - is the shortest
		path through the front door there is, and it now costs no
		keystroke at all.
	--]]
	local already = (armedId == index)

	LOGF("ITB Weapons: click attack - %s weapon %d at %s, the player's own "
		.. "route (%s, armed id %s, selected %s)%s", pname(pawn), index,
		label(target), why, tostring(armedId), tostring(selectedId),
		already and " - already armed, no key needed" or "")

	ITBWeapons.justFired = os.clock()
	ITBWeapons.lastPawn  = pawn
	eventSayf("Firing at %s", label(target))

	modApi:scheduleHook(delay, function()
		pcall(function()
			if not already then ITBSpeech.key(vk) end

			modApi:scheduleHook(already and 50 or 600, function()
				pcall(function()
					local now = nil
					pcall(function() now = pawn:GetArmedWeaponId() end)
					if now ~= index then
						--[[
							The key did not arm it, so the front door is
							shut and the mod goes back through the side
							one rather than clicking a tile with nothing
							armed - which would move the mech there.
						--]]
						LOGF("ITB Weapons: click attack - the key left armed "
							.. "id %s, not %d, so falling back to FireWeapon",
							tostring(now), index)
						pcall(function()
							ITBWeapons.fired[pawn:GetId()]   = true
							ITBWeapons.revived[pawn:GetId()] = nil
						end)
						-- Bracketed like the main route, so a fallback
						-- shot is not a hole in the record.
						pcall(function()
							if ITBHotkeys and ITBHotkeys.undoAudit then
								ITBHotkeys.undoAudit(string.format(
									"before the fallback FireWeapon index %d "
									.. "on pawn %s", index,
									tostring(pawn:GetId())))
							end
						end)
						pcall(function() pawn:FireWeapon(target, index) end)
						modApi:scheduleHook(900, function()
							pcall(function()
								if ITBHotkeys and ITBHotkeys.undoAudit then
									ITBHotkeys.undoAudit(
										"after the fallback FireWeapon settled")
								end
							end)
						end)
						return
					end

					LOGF("ITB Weapons: click attack - the game armed weapon "
						.. "%d, clicking %s", index, label(target))
					--[[
						2.10.93: the clock is set again here, not only at
						the top. The disarm that follows a shot is
						expected and stays quiet for 1.5 seconds after
						justFired (see onArmedChanged); on the slow path -
						1400 ms to select the mech, then 600 for the key -
						the top-of-function stamp has already expired by
						the time the click lands, and he would hear
						"Weapon disarmed" after a shot that worked.
					--]]
					ITBWeapons.justFired = os.clock()
					pcall(function()
						ITBWeapons.fired[pawn:GetId()]   = true
						ITBWeapons.revived[pawn:GetId()] = nil
					end)
					ITBBoard.clickTile(target, false)

					modApi:scheduleHook(900, function()
						pcall(function()
							local undo = nil
							pcall(function() undo = pawn:IsUndoPossible() end)
							LOGF("ITB Weapons: click attack settled - %s "
								.. "active %s, IsUndoPossible %s",
								pname(pawn), tostring(ITBWeapons.canAct(pawn)),
								tostring(undo))
						end)
					end)
				end)
			end)
		end)
	end)

	return true
end

function ITBWeapons.confirm()
	local st = ITBWeapons
	if st.mode == nil then return false end

	if #st.targets == 0 then
		say("Nothing selected")
		return true
	end

	local target = st.targets[st.ti]
	local index  = (st.mode == "move") and 0 or st.index
	local pawn   = st.pawn
	local mode   = st.mode

	-- Last line of defence. Everything else can be bypassed by a route
	-- into targeting this module did not open; FireWeapon cannot.
	if mode ~= "move" then
		-- 2.11.81: with the index, so the use limit is checked here too.
		-- This is the last line of defence and the only point every
		-- route into firing must pass.
		local refusal = ITBWeapons.attackRefusal(pawn, index)
		if refusal then
			LOGF("ITB Weapons: refused to fire - %s", refusal)
			say(refusal)
			ITBWeapons.cancel(nil)
			return true
		end
	end

	-- Snapshot before acting, so the outcome can be verified.
	local before = {}
	pcall(function()
		local sp = pawn:GetSpace()
		before.x, before.y = sp.x, sp.y
	end)

	local victim = ITBBoard.boardGet("GetPawn", target)
	if victim then
		before.victimName = pname(victim)
		before.victimHp   = ITBBoard.pawnGet(victim, "GetHealth")
		-- 1.53.0: the unit's id, so it can be found again wherever the
		-- attack leaves it. See verifyAction.
		pcall(function() before.victimId = victim:GetId() end)
	end

	if ITBWeapons.canAct(pawn) == false then
		say(turnOverMessage(pawn))
		st.mode = nil
		return true
	end

	--[[
		2.11.84: the refusal test is NOT made here.

		It would be wrong here, and his own log says why. Before the
		arming click, a legal move looks identical to a refused one:

		    15:50:38  click move - clicking Artillery Mech on E6 first
		              to arm Move (game had 2 selected, armed id nil)

		selected, armed nil - and that was the state of a move the mod
		was about to make legally, because clicking the mech's tile is
		what arms Move in the first place. The test only means anything
		once the game has been given the click and the time to answer,
		which is inside clickMove's watch. A move a click cannot make
		at all has never had that chance, so it keeps the old route.
	--]]
	-- A move goes the player's own way first (see clickMove); everything
	-- else, and any move a click cannot make, goes through FireWeapon.
	if mode == "move" and clickMove(pawn, target, before) then
		st.mode    = nil
		st.targets = {}
		st.skill   = nil
		return true
	end

	-- 2.10.92: and an attack goes the player's way too, when every step
	-- of it can be proven. See clickAttack.
	if mode ~= "move" and clickAttack(pawn, target, index, before) then
		st.mode    = nil
		st.targets = {}
		st.skill   = nil
		return true
	end

	LOGF("ITB Weapons: FireWeapon(%d,%d) index %d on pawn %s, IsActive before %s",
		target.x, target.y, index, tostring(pawn:GetId()), tostring(ITBWeapons.canAct(pawn)))

	ITBWeapons.justFired = os.clock()
	ITBWeapons.lastPawn  = pawn

	--[[
		2.10.65: every mech's undo state either side of this call.

		His report is that the first mech of a turn loses its undo
		when it attacks and the later ones do not, and the audit on
		the undo key cannot see which call is responsible because it
		only runs once the turn is over. This one brackets the mod's
		own attack, which is the suspect named in hotkeys.lua's Reset
		Turn note: a direct pawn:FireWeapon does not fill the undo
		buffer the way the game's UI attack does.

		Getters only, on every mech, before and after. Nothing here
		changes anything - if the game is leaving the move undoable
		that is the game's to leave, and the mod says so rather than
		refusing it.
	--]]
	pcall(function()
		if ITBHotkeys and ITBHotkeys.undoAudit then
			ITBHotkeys.undoAudit(string.format(
				"before FireWeapon index %d on pawn %s",
				index, tostring(pawn:GetId())))
		end
	end)

	local ok, err = pcall(function()
		pawn:FireWeapon(target, index)
	end)

	if ok then
		if mode == "move" then
			pcall(function() ITBWeapons.moved[pawn:GetId()] = true end)
			sayf("Moving to %s", label(target))
		else
			-- 2.10.40: written down before the shot resolves, because
			-- the only thing that matters later is that it happened.
			pcall(function()
				local id = pawn:GetId()
				ITBWeapons.fired[id]   = true
				ITBWeapons.revived[id] = nil
			end)
			eventSayf("Firing at %s", label(target))
		end
		LOG("ITB Weapons: FireWeapon returned without error")

		--[[ 2.10.65: and once the shot has settled. --]]
		local firedId = nil
		pcall(function() firedId = pawn:GetId() end)
		modApi:scheduleHook(900, function()
			pcall(function()
				if ITBHotkeys and ITBHotkeys.undoAudit then
					ITBHotkeys.undoAudit(string.format(
						"after FireWeapon on pawn %s settled",
						tostring(firedId)))
				end
			end)
		end)

		modApi:scheduleHook(500, function()
			pcall(function()
				verifyAction(pawn, mode, target, before, 0)
			end)
		end)
	else
		say("That action failed. Check the log.")
		LOGF("ITB Weapons: FireWeapon FAILED: %s", tostring(err))
	end

	st.mode    = nil
	st.targets = {}
	st.skill   = nil
	return true
end

--[[
	Move the chosen mech to the tile under the cursor, or say why not.
--]]
function ITBWeapons.moveHere()
	if not inMission() then say("Not in a mission") return end
	if ITBDeploy and ITBDeploy.isActive() then
		say("Deployment: Enter places the mech on the tile under the cursor.")
		return
	end

	local pawn = ITBWeapons.pickPawn("game")
	if pawn == nil then
		say("No mech chosen. Press A, S or D first.")
		return
	end
	LOGF("ITB Weapons: move asked for %s, IsActive %s, mod's record moved=%s, %s",
		ITBBoard.pawnName(pawn), tostring(ITBWeapons.canAct(pawn)),
		tostring(ITBWeapons.hasMoved(pawn)),
		ITBWeapons.statusDump(pawn))

	if ITBWeapons.canAct(pawn) == false then
		say(ITBBoard.pawnName(pawn) .. "'s turn is over.")
		return
	end
	--[[
		1.95.0: THE MOD NO LONGER REFUSES A MOVE THE GAME WOULD ALLOW.

		This used to stop here whenever the mod's own record said the mech
		had moved. That record is the mod's bookkeeping, not the game's
		rule, and the 8 October log shows it forbidding something perfectly
		legal:

		    20:57:19  attack confirmed, Hornet (id 49) is gone from the board
		    20:57:38  move asked ... IsActive true, mod's record moved=true

		The mech's pilot is Archimedes, whose skill is Fire-and-Forget -
		move again after shooting - and the game agreed the mech was still
		active. Only the mod said no, because the mod had decided that one
		move per turn is the rule. It is not always the rule, and the mod
		has no business holding a second copy of it.

		So the refusal is gone. What remains is the game's own pair of
		questions, both asked above and below: is the pawn active
		(Pawn:IsActive), and is the tile reachable
		(Board:GetReachable with the pawn's own move speed and path
		profile). If both say yes, the move is attempted - and confirm()
		reports what actually happened, including "Did not move", so a
		move the game refuses is still reported honestly rather than
		faked. The record is kept only to explain such a refusal.
	--]]

	local p = ITBBoard.cursor
	if p == nil then say("No tile selected") return end

	--[[
		2.10.0: THIS IS ADVICE NOW, NOT A REFUSAL.

		moveRefusal starts from Board:GetReachable, which is the game's
		own answer and usually right - but "usually" is the problem. Every
		pilot ability in this game changes what a legal move is:
		Road_Runner moves through enemy units, Flying over anything,
		Freeze_Walk stops on water, Shifty and Post_Move grant another
		move after an attack. A mod that decides legality is wrong once
		per ability, forever, and the player meets each one by being
		stopped from playing.

		So the reason is spoken and the press goes through. If the game
		agrees with the mod it will refuse, and confirm() reports that it
		did not move - which is the honest answer either way.
	--]]
	local why = ITBWeapons.moveRefusal(pawn, p)
	if why then
		sayf("%s. Trying anyway.", why:sub(1, 1):upper() .. why:sub(2))
	end

	--[[
		Warn before a move that kills.

		The game lets a mech walk into water, a chasm, fire or acid, and
		then applies the consequence: two mechs were lost that way in the
		0.70.0 session, each destroyed the instant the move landed. The
		game allows it, so the mod does too - but only on a second press.
	--]]
	local danger = ITBWeapons.moveDanger(pawn, p)
	if danger then
		local t = os.clock()
		local key = p.x .. "," .. p.y
		if ITBWeapons.dangerAt ~= key or (t - (ITBWeapons.dangerAt2 or 0)) > 6 then
			ITBWeapons.dangerAt, ITBWeapons.dangerAt2 = key, t
			sayf("%s. Press again to move there anyway.", danger)
			return
		end
		ITBWeapons.dangerAt = nil
	end

	local st = ITBWeapons
	st.mode, st.pawn, st.index = "move", pawn, 0
	st.targets, st.ti = { p }, 1
	ITBWeapons.confirm()
end

--[[
	Fire the armed weapon at the tile under the cursor, or say why not.
--]]
function ITBWeapons.fireHere()
	if not inMission() then say("Not in a mission") return end

	local st = ITBWeapons
	if st.mode ~= "target" or st.skill == nil or st.pawn == nil then
		say("No weapon armed. Press 1, 2 or R first.")
		return
	end
	if ITBWeapons.canAct(st.pawn) == false then
		say(ITBBoard.pawnName(st.pawn) .. "'s turn is over.")
		return
	end

	local refusal = ITBWeapons.attackRefusal(st.pawn, st.index)
	if refusal then say(refusal) return end

	local p = ITBBoard.cursor
	if p == nil then say("No tile selected") return end

	--[[
		2.10.0: advice, for the same reason as the move above.

		The target list comes from the weapon's own GetTargetArea, which
		is the game speaking - but a weapon the mod resolved wrongly, or
		an ability applied when the shot is taken, makes it an opinion.
		It is said and the shot is attempted; confirm() reports what the
		game actually did.
	--]]
	if not contains(ITBWeapons.targetsOf(st.pawn, st.skill), p) then
		sayf("%s is outside %s's usual range. Trying anyway.",
			label(p), ITBBoard.pawnName(st.pawn))
	end

	st.targets, st.ti = { p }, 1
	ITBWeapons.confirm()
end

-- Is the tile under the cursor a legal move or target right now? Used when
-- roaming so each tile says whether it can be acted on.
function ITBWeapons.cursorNote(p)
	local st = ITBWeapons

	if st.mode == "target" and st.skill and st.pawn then
		if contains(ITBWeapons.targetsOf(st.pawn, st.skill), p) then
			-- What the shot would actually do. Cycling targets said this
			-- all along; roaming with the arrows only said "valid target",
			-- which is the useless half.
			local ok, words = pcall(ITBWeapons.previewText,
				st.pawn, st.skill, st.pawn:GetSpace(), p, false)
			if ok and type(words) == "string" and words ~= "" then return words end
			return "valid target"
		end
		return "not a target"
	end

	local pawn = ITBWeapons.pickPawn("game")
	if pawn and ITBWeapons.canAct(pawn) ~= false and not ITBWeapons.hasMoved(pawn) then
		if ITBWeapons.moveRefusal(pawn, p) == nil then return "can move here" end
	end
	return nil
end

function ITBWeapons.cancel(message)
	local st = ITBWeapons
	if st.mode == nil then return false end

	st.mode    = nil
	st.targets = {}
	st.skill   = nil
	st.index   = 0

	say(message or "Cancelled")
	return true
end

function ITBWeapons.isActive()
	return ITBWeapons.mode ~= nil
end

function ITBWeapons.modeWord()
	if ITBWeapons.mode == "target" then return "targeting" end
	if ITBWeapons.mode == "move"   then return "choosing a move" end
	return "normal"
end

--[[
	2.10.48: WHAT A WEAPON IS, FROM THE GAME'S OWN TABLES.

	    "do the same for weapons and passive"

	The same move as the shop prices: stop reading the screen for
	something the game already holds in memory. Every weapon in this
	install is a Lua table, and across weapons_*.lua the fields are
	there in quantity - 171 carry Damage, 130 an Icon, 108 a Class, 98 a
	PowerCost, 89 Upgrades, 74 UpgradeCost, 48 Rarity, 32 Limited.

	One of them, verbatim:

	    Prime_Punchmech = Skill:new{
	        Class = "Prime",  Rarity = 3,  Damage = 2,  Range = 1,
	        PowerCost = 0,  Upgrades = 2,  UpgradeCost = { 2, 3 },
	    }

	and its words, in text_weapons.lua 267:

	    Prime_Punchmech_Name = "Titan Fist",
	    Prime_Punchmech_Description = "Punch an adjacent tile, ...",
	    Prime_Punchmech_Upgrade1 = "Dash",
	    Prime_Punchmech_Upgrade2 = "+2 Damage",
	    Prime_Punchmech_A_UpgradeDescription = "Charge any distance ...",
	    Prime_Punchmech_B_UpgradeDescription = "Increases damage by 2.",

	THE UPGRADE VARIANTS ARE TABLES TOO, which closes the oldest open
	question in this project - the tank he bought whose uses per battle
	the mod could not find:

	    Grenade_Force   = ... Limited = 1, UpgradeList = {"+1 Use", ...}
	    Grenade_Force_A = Grenade_Force:new{ Limited = 2, ... }

	So "2 uses per battle" is not something to read off a tooltip. It is
	Grenade_Force_A.Limited, sitting in memory.

	EVERY FIELD IS READ DEFENSIVELY, because weapons_base.lua says so on
	its second line:

	    --Note: *ANY* variable (Name / Cost / etc.) can be replaced by
	    --a function

	so a field is used only when it is actually a number, and a weapon
	that computes its damage is described without a damage figure rather
	than with a wrong one.
--]]
local CLASS_TEXT = {
	Prime     = "Skill_ClassPrime",
	Brute     = "Skill_ClassBrute",
	Ranged    = "Skill_ClassRanged",
	Science   = "Skill_ClassScience",
	Passive   = "Skill_ClassPassive",
	Any       = "Skill_ClassAny",
	TechnoVek = "Skill_ClassTechnoVek",
	Enemy     = "Skill_ClassEnemy",
}

local function wtext(id)
	if ITBScreenText == nil or ITBScreenText.raw == nil then return nil end
	local ok, t = pcall(ITBScreenText.raw, id)
	if ok and type(t) == "string" and t ~= "" and t ~= id then return t end
	return nil
end

-- A field only counts when it really is a number on this install.
local function wnum(def, key)
	local v = rawget(def, key)
	if v == nil then v = def[key] end
	if type(v) == "number" then return v end
	return nil
end

-- The game's own sentences end in a full stop; joining them with
-- another gives "pushing it.. 2 damage" in the middle of every weapon.
local function trimStop(t)
	return (tostring(t):gsub("%s*%.%s*$", ""))
end

local function plural(n, one, many)
	return tostring(n) .. " " .. ((n == 1) and one or (many or (one .. "s")))
end

--[[
	The weapon id whose name the game shows as this text.

	The mech screen reads names off the screen rather than ids, so the
	lookup has to run the other way. getWeaponList() is the game's own
	list, so nothing is assumed about what exists.
--]]
function ITBWeapons.weaponByName(name)
	if type(name) ~= "string" or name == "" then return nil end
	local want = name:lower()
	local found = nil
	pcall(function()
		local list = rawget(_G, "getWeaponList")
		if type(list) ~= "function" then return end
		for _, base in ipairs(list() or {}) do
			local bid = tostring(base)
			local n = wtext(bid .. "_Name")
			if n ~= nil and n:lower() == want then found = bid return end
		end
	end)
	return found
end

--[[
	What one upgrade does and what it costs, read off the variant table
	rather than off a tooltip.
--]]
local function upgradeLine(id, def, n)
	local letter = (n == 1) and "A" or "B"
	local title = wtext(id .. "_Upgrade" .. n)
	local cost  = nil
	local uc = rawget(def, "UpgradeCost")
	if type(uc) == "table" and type(uc[n]) == "number" then cost = uc[n] end

	local bits = {}
	bits[#bits + 1] = title or ("upgrade " .. letter)
	if cost ~= nil then bits[#bits + 1] = plural(cost, "core") end

	local what = wtext(id .. "_" .. letter .. "_UpgradeDescription")
	if what == nil then
		local variant = rawget(_G, id .. "_" .. letter)
		if type(variant) == "table" then
			local vd = rawget(variant, "UpgradeDescription")
			if type(vd) == "string" and vd ~= "" then what = vd end
		end
	end
	local line = table.concat(bits, ", ")
	if what then line = line .. ", " .. trimStop(what) end
	return line
end

--[[
	2.15.0: the same facts as separate lines, for the review buffers: the
	lines about the weapon, then one line for each upgrade.
--]]
function ITBWeapons.weaponLines(id)
	if type(id) ~= "string" or id == "" then return nil end
	local def = rawget(_G, id)
	if type(def) ~= "table" then return nil end

	local out = { wtext(id .. "_Name") or id }
	local cls = rawget(def, "Class")
	if type(cls) == "string" and cls ~= "" and CLASS_TEXT[cls] then
		out[#out + 1] = trimStop(wtext(CLASS_TEXT[cls]) or cls)
	elseif rawget(def, "Passive") ~= nil then
		out[#out + 1] = trimStop(wtext("Skill_ClassPassive") or "Passive")
	end
	local desc = wtext(id .. "_Description")
	if desc then out[#out + 1] = trimStop((desc:gsub("[\r\n]+", " "))) end

	local d, r = wnum(def, "Damage"), wnum(def, "Range")
	if d ~= nil and d > 0 then out[#out + 1] = "Damage " .. d end
	if r ~= nil and r > 0 then out[#out + 1] = "Range " .. r end
	local self = wnum(def, "SelfDamage")
	if self ~= nil and self > 0 then out[#out + 1] = "Damage to itself " .. self end
	local lim = wnum(def, "Limited")
	if lim ~= nil and lim > 0 then
		out[#out + 1] = plural(lim, "use") .. " per battle"
	end

	local ups = {}
	for n = 1, wnum(def, "Upgrades") or 0 do
		ups[n] = upgradeLine(id, def, n)
	end
	return out, ups
end

--[[
	Everything the game holds about a weapon, in one spoken line.

	Returns the sentence, or nil when there is no such table - in which
	case the caller says so rather than inventing a description.
--]]
function ITBWeapons.describeWeapon(id)
	if type(id) ~= "string" or id == "" then return nil end
	local def = rawget(_G, id)
	if type(def) ~= "table" then return nil end

	local parts = {}
	parts[#parts + 1] = wtext(id .. "_Name") or id

	local cls = rawget(def, "Class")
	if type(cls) == "string" and cls ~= "" and CLASS_TEXT[cls] then
		parts[#parts + 1] = wtext(CLASS_TEXT[cls]) or cls
	elseif rawget(def, "Passive") ~= nil then
		parts[#parts + 1] = wtext("Skill_ClassPassive") or "Passive"
	end

	local desc = wtext(id .. "_Description")
	if desc then parts[#parts + 1] = (desc:gsub("[\r\n]+", " ")) end

	local stats = {}
	local d = wnum(def, "Damage")
	if d ~= nil and d > 0 then stats[#stats + 1] = plural(d, "damage", "damage") end
	local r = wnum(def, "Range")
	if r ~= nil and r > 0 then stats[#stats + 1] = "range " .. r end
	local lim = wnum(def, "Limited")
	if lim ~= nil and lim > 0 then
		stats[#stats + 1] = plural(lim, "use") .. " per battle"
	end
	if #stats > 0 then parts[#parts + 1] = table.concat(stats, ", ") end

	local pc = wnum(def, "PowerCost")
	if pc ~= nil then
		parts[#parts + 1] = (pc == 0) and "needs no power"
			or (plural(pc, "core") .. " to power")
	end

	local ups = wnum(def, "Upgrades")
	if ups ~= nil and ups > 0 then
		local lines = {}
		for n = 1, ups do lines[#lines + 1] = upgradeLine(id, def, n) end
		parts[#parts + 1] = plural(ups, "upgrade") .. ". "
			.. table.concat(lines, ". ")
	end

	for i = 1, #parts do parts[i] = trimStop(parts[i]) end
	return table.concat(parts, ". ")
end

--[[
	Say it, or say plainly that the game has no table for it.
--]]
function ITBWeapons.sayWeapon(id, fallbackName)
	local line = ITBWeapons.describeWeapon(id)
	if line ~= nil then
		LOGF("ITB Weapons: %s described from the game's own table - %s",
			tostring(id), line)
		ITBSpeech.say(line)
		return true
	end
	LOGF("ITB Weapons: no table for %s, so nothing is described",
		tostring(id))
	ITBSpeech.sayf("The game has no entry for %s, so there is nothing to "
		.. "read about it.", tostring(fallbackName or id))
	return false
end

return ITBWeapons
