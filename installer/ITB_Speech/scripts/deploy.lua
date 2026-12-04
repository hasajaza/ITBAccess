-- ITB Access - tile geometry and deployment (0.41.0)
--
-- TILE TO SCREEN
--
-- The mod loader converts screen points to tiles in modapi/global.lua.
-- That maths inverts cleanly, which lets us aim a click at any board tile.
--
-- From getScreenRefs(): tw = 28, th = 21, and the top corner of tile (0,0)
-- sits at screen:w()/2, screen:h()/2 - 8*th*scale + (30 - 10*scale).
-- From computeTile(): a tile's top corner in unscaled board space is
--   bx = tw * (x - y)
--   by = th * (x + y)
-- and computeClosestTileEdge shows the tile centre is one tile-height
-- below its top corner.
--
-- This also settles the coordinate question for good: increasing x moves
-- down and to the RIGHT, increasing y moves down and to the LEFT, and
-- tile (0,0) is the TOP corner of the diamond. That matches what we
-- inferred from the live board, where the mech at (2,1) read as upper
-- area and the vek at x = 6 and 7 read as the right-hand side.

ITBDeploy = {
	tiles = {},
	ti    = 1,
	active = false,
}

local say  = function(t, i) ITBSpeech.say(t, i) end
local sayf = function(...)  ITBSpeech.sayf(...) end

local TILE_W = 28
local TILE_H = 21

--[[
	Screen position, in render coordinates, of the centre of board tile p.
	Returns nil if the board geometry is not available.
--]]
function ITBBoard.tileToScreen(p)
	if p == nil then return nil end

	local ok, result = pcall(function()
		local scale = GetBoardScale()

		local originX = ScreenSizeX() / 2
		local originY = ScreenSizeY() / 2 - 8 * TILE_H * scale + (30 - 10 * scale)

		local bx = TILE_W * (p.x - p.y)
		local by = TILE_H * (p.x + p.y) + TILE_H   -- + TILE_H = tile centre

		return {
			x = originX + scale * bx,
			y = originY + scale * by,
		}
	end)

	if ok then return result end
	return nil
end

--[[
	Click a board tile. Used where the game has no Lua action for us -
	deployment being the main case. FireWeapon remains the route for moves
	and attacks, because it goes through the game's own logic rather than
	simulating a player click.
--]]
function ITBBoard.clickTile(p, announce)
	local s = ITBBoard.tileToScreen(p)
	if s == nil then
		say("Cannot work out where that tile is on screen")
		return false
	end

	LOGF("ITB Deploy: tile (%d,%d) -> render (%d,%d) at scale %s",
		p.x, p.y, s.x, s.y, tostring(GetBoardScale()))

	if announce then sayf("Clicking %s", ITBBoard.label(p)) end
	ITBSpeech.click(s.x, s.y)
	return true
end

-- --------------------------------------------------------- deployment
--
-- 0.23.0 rework, from the 0.22.0 session:
--   * getDeploymentZone() returns EVERY drop-zone tile, occupied or not, so
--     placed mechs stayed in the list and a second Enter on the same tile
--     picked a placed mech back up. Occupied tiles are now left out.
--   * The mech being placed is named, from getSelected(), after every
--     placement.
--   * Placing all three does not start the fight: the game's End Turn
--     button confirms deployment (EndTurn_Description, text.lua: "End your
--     turn, or confirm the end of deployment"). The player is now told to
--     press Space, the game's own End Turn key.
-- A mech that has not landed is off the board at (-1,-1); a placed mech's
-- position is its pawn's GetSpace() (modapi/deployment.lua does the same).

local function mechPawn(id)
	local ok, p = pcall(function() return Game:GetPawn(id) end)
	if ok then return p end
	return nil
end

local function mechName(id)
	local p = mechPawn(id)
	if p then return ITBBoard.pawnName(p) end
	return "mech " .. tostring(id)
end

-- Tiles taken by a mech that has already been placed.
local function occupied()
	local taken = {}
	for id = 0, 2 do
		local p = mechPawn(id)
		if p then
			local ok, sp = pcall(function() return p:GetSpace() end)
			if ok and sp and sp.x >= 0 and sp.y >= 0 then
				taken[sp.x .. "," .. sp.y] = mechName(id)
			end
		end
	end
	return taken
end

local function deploymentZone()
	local ok, zone = pcall(function()
		return modApi.deployment.getDeploymentZone()
	end)
	if not ok or type(zone) ~= "table" then return {} end
	return zone
end

-- Free landing tiles only.
local function freeTiles()
	local taken = occupied()
	local list = {}
	for _, p in ipairs(deploymentZone()) do
		if not taken[p.x .. "," .. p.y] then list[#list + 1] = p end
	end
	return list
end

local function selectedId()
	local ok, id = pcall(function() return modApi.deployment:getSelected() end)
	if ok then return id end
	return nil
end

local function remainingCount()
	local ok, r = pcall(function() return modApi.deployment:getRemaining() end)
	if ok and type(r) == "table" then return #r end
	return 0
end

function ITBDeploy.isActive()
	local ok, v = pcall(function()
		return modApi.deployment:isDeploymentPhase()
	end)
	return ok and v == true
end

--[[
	2.10.1: WHO DECIDES THAT DEPLOYMENT IS HAPPENING.

	The 2.10.0 log is five minutes of deployment with not one line from
	this module in it and not one click sent to the companion. The player
	pressed the arrows, heard tiles read out, pressed Enter, and nothing
	happened at all - no speech, no refusal, no log.

	The reason it left no trace is the shape of the code, not the drop
	zone. Two different authorities guarded one action:

	    init.lua   if ITBDeploy ~= nil and ITBDeploy.active       -- the MOD
	    placeHere  if not ITBDeploy.isActive() then return false  -- the GAME

	ITBDeploy.active is the mod's own bookkeeping. It is set in exactly
	one automatic place - a 600 ms scheduled hook inside a pcall inside
	the onDeploymentPhaseStart handler - and if any link in that chain
	does not fire, the flag stays false, Enter is not claimed, the game
	ignores it, and the mod says nothing because it never knew a
	deployment key had been pressed. If instead the flag was true and the
	game's phase had moved on, placeHere returned false without a word.
	Either way: silence, and no way to tell the two apart afterwards.

	That is the same error as the drop zone one level up. The mod kept a
	private model of what was allowed and let it overrule the game - and
	the 2.10.0 drop-zone fix was correct but unreachable, because this
	gate in front of it never opened.

	So the flag stops being an authority. The game is asked whether
	deployment is in progress, and the mod's flag only widens that
	answer, never narrows it. If the game says yes and the mod has not
	started yet, it starts itself on the first key rather than waiting
	for a hook that may already have been and gone.
--]]
function ITBDeploy.ready()
	if ITBDeploy.isActive() then return true end
	return ITBDeploy.active == true
end

--[[
	Make sure the mod is following a deployment the game is already in.
	Safe to call on every key: it only does work the first time.
--]]
function ITBDeploy.ensure()
	if ITBDeploy.active then return true end
	if not ITBDeploy.isActive() then return false end

	LOG("ITB Deploy: the game is in the deployment phase and the mod was "
		.. "not following it, so it is starting now")

	--[[
		start() parks the cursor on the first free zone tile, which is
		right when deployment opens and wrong here: the player has already
		moved the cursor to the tile they want, and taking it away would
		land the mech somewhere they did not choose. Catching up with the
		game must not move them.
	--]]
	local where = ITBBoard and ITBBoard.cursor
	local ok = pcall(ITBDeploy.start)
	if where ~= nil and ITBBoard then ITBBoard.cursor = where end
	--[[
		The spoken introduction belongs to onDeploymentPhaseStart. Getting
		here means that never arrived, so the player is told where they
		are rather than left to work it out from a tile name.
	--]]
	if ok and not ITBDeploy.introSpoken then
		ITBSpeech.say("Deployment. Arrows move the cursor, Enter lands the "
			.. "current mech, A, S and D choose which mech.", false)
	end
	return ok
end

--[[
	onDeploymentPhaseStart has said its piece, so catching up later must
	not say it again. Cleared when the phase ends.
--]]
function ITBDeploy.announced()
	ITBDeploy.introSpoken = true
end

--[[
	The player turned deployment navigation off with K. The game cannot be
	asked about that, so it is remembered until the phase itself ends.
--]]
function ITBDeploy.mute()
	ITBDeploy.muted = true
	ITBDeploy.cancel()
end

-- Everything placed: nothing selected and nothing remaining.
local function allPlaced()
	return selectedId() == nil and remainingCount() == 0
end

local function statusLine()
	if allPlaced() then
		return "All three mechs are placed. Press Space to confirm and start the battle, "
			.. "or A, S or D to pick a mech up and move it."
	end
	local id = selectedId()
	local left = remainingCount() + (id and 1 or 0)
	return string.format("Now placing %s. %d still to place. %d free tiles in the "
		.. "drop zone; a pilot who can deploy anywhere may land outside it.",
		id and mechName(id) or "a mech", left, #freeTiles())
end

function ITBDeploy.describe()
	ITBSpeech.say(statusLine())
end

function ITBDeploy.start()
	ITBDeploy.tiles  = freeTiles()
	ITBDeploy.ti     = 1
	ITBDeploy.active = true

	LOGF("ITB Deploy: started - the game says deployment phase: %s, "
		.. "%d free tile(s) in the drop zone",
		tostring(ITBDeploy.isActive()), #ITBDeploy.tiles)

	if #ITBDeploy.tiles == 0 then
		ITBSpeech.say(statusLine())
		return false
	end

	ITBBoard.cursor = ITBDeploy.tiles[1]
	return true
end

function ITBDeploy.next(step)
	-- 2.10.1: the game's word first, the mod's flag only as a widening.
	if not ITBDeploy.ready() then return false end
	ITBDeploy.ensure()

	-- Always move through the current free tiles.
	ITBDeploy.tiles = freeTiles()
	local n = #ITBDeploy.tiles
	if n == 0 then
		ITBSpeech.say(statusLine())
		return true
	end

	ITBDeploy.ti = (ITBDeploy.ti or 1) + step
	if ITBDeploy.ti > n then ITBDeploy.ti = 1 end
	if ITBDeploy.ti < 1 then ITBDeploy.ti = n end

	local p = ITBDeploy.tiles[ITBDeploy.ti]
	ITBBoard.cursor = p
	ITBSpeech.sayf("%d of %d. %s", ITBDeploy.ti, n, ITBBoard.tileBrief(p))
	return true
end

function ITBDeploy.confirm()
	if not ITBDeploy.active then return false end

	if allPlaced() then
		ITBSpeech.say("All mechs are already placed. Press Space to start the battle.")
		return true
	end

	ITBDeploy.tiles = freeTiles()
	--[[
		2.10.0: said, not obeyed. The zone is the loader's idea of where a
		landing is legal, and a pilot who can deploy anywhere has the rest
		of the board. The cursor is left where it is and Enter still tries.
	--]]
	--[[
		With no free zone tile there is nothing to jump TO, so this falls
		back to wherever the arrows have left the cursor - which is how a
		pilot who can deploy anywhere reaches the rest of the board.
	--]]
	if #ITBDeploy.tiles == 0 then
		ITBSpeech.say("No free tiles in the drop zone. Use the arrows and "
			.. "Enter to land anywhere on the board.", false)
		if ITBBoard.cursor ~= nil then return ITBDeploy.placeHere() end
		return true
	end
	if ITBDeploy.ti > #ITBDeploy.tiles then ITBDeploy.ti = 1 end

	local p = ITBDeploy.tiles[ITBDeploy.ti]
	local id = selectedId()
	ITBSpeech.sayf("Placing %s at %s", id and mechName(id) or "the mech", ITBBoard.label(p))
	ITBBoard.clickTile(p, false)

	-- Once the game has taken the click, say what happens next.
	modApi:scheduleHook(700, function()
		pcall(function()
			if not ITBDeploy.isActive() then return end
			ITBDeploy.tiles = freeTiles()
			if ITBDeploy.ti > #ITBDeploy.tiles then ITBDeploy.ti = 1 end
			LOGF("ITB Deploy: after placing, selected %s, remaining %d, free %d",
				tostring(selectedId()), remainingCount(), #ITBDeploy.tiles)
			ITBSpeech.say(statusLine(), false)
		end)
	end)
	return true
end

--[[
	Place the mech on the tile under the cursor, or say why not. The arrows
	roam the whole board during deployment too, so the drop zone can be
	compared with the rest of the map before committing.
--]]
function ITBDeploy.placeHere()
	--[[
		2.10.1: this used to be "if not isActive() then return false end" -
		no speech and no log line. A press that does nothing and says
		nothing is the worst thing this mod can do, because the player
		cannot tell a refusal from a mod that has stopped listening, and
		neither can I from the log afterwards.
	--]]
	if not ITBDeploy.isActive() then
		LOGF("ITB Deploy: Enter pressed, but the game says the deployment "
			.. "phase is over (mod flag: %s)", tostring(ITBDeploy.active))
		ITBDeploy.active = false
		ITBSpeech.say("The deployment phase is over.")
		return true
	end

	--[[
		The game is deploying but the mod was not following it - start now
		rather than losing the press.
	--]]
	if not ITBDeploy.active then ITBDeploy.ensure() end

	local p = ITBBoard.cursor
	if p == nil then
		LOG("ITB Deploy: Enter pressed with no cursor on the board")
		ITBSpeech.say("No tile selected. Use the arrows to put the cursor "
			.. "on a tile first.")
		return true
	end

	if allPlaced() then
		LOG("ITB Deploy: Enter pressed with all three mechs already placed")
		ITBSpeech.say("All mechs are placed. Press Space to start the battle.")
		return true
	end

	local taken = occupied()
	local who = taken[p.x .. "," .. p.y]
	if who then
		LOGF("ITB Deploy: Enter on %s, already held by %s",
			ITBBoard.label(p), who)
		ITBSpeech.sayf("%s is already there.", who)
		return true
	end

	--[[
		2.9.7: THE DROP ZONE IS NOT ALWAYS THE WHOLE RULE.

		"I have my Cannon Mech with the pilot with special ability where he
		should be able to be deployed wherever he wants, but I can't do
		that."

		He could not, because this refused him. The zone comes from the
		mod loader, and the loader's own source shows it knows nothing
		about a pilot:

		    function modApi.deployment.getDeploymentZone()
		        local deploymentZone = extract_table(Board:GetZone("deployment"))
		        if #deploymentZone == 0 then
		            for x = 1, 3 do for y = 1, 6 do ... end end
		        end

		- the game's zone, or a hard-coded box three columns wide. Gana is
		Pilot_Warrior, whose entry in pilots.lua reads

		    Skill = "Deploy_Anywhere", PowerCost = 1

		and whose ability the game describes as "Deploy anywhere on the
		map, damaging adjacent enemies". With that powered, the whole board
		is legal and this message was the mod forbidding what the game
		allows - which is the one thing it must never do.

		So the press goes through wherever the cursor is. A tile outside
		the usual zone is still worth MENTIONING, because for most pilots
		it will not work, and the result is read back from the game: if the
		number of mechs still to place has not gone down, the game refused
		it, and the mod says so instead of pretending.
	--]]
	local inZone = false
	for _, q in ipairs(deploymentZone()) do
		if q.x == p.x and q.y == p.y then inZone = true break end
	end

	local id = selectedId()
	local before = remainingCount() + (id and 1 or 0)

	if inZone then
		ITBSpeech.sayf("Placing %s at %s",
			id and mechName(id) or "the mech", ITBBoard.label(p))
	else
		ITBSpeech.sayf("Placing %s at %s, outside the usual drop zone",
			id and mechName(id) or "the mech", ITBBoard.label(p))
	end
	LOGF("ITB Deploy: placing at %s, in the drop zone: %s, %d still to place",
		ITBBoard.label(p), tostring(inZone), before)
	ITBBoard.clickTile(p, false)

	--[[
		2.10.2: WAIT FOR THE ANSWER INSTEAD OF GUESSING AT 900 ms.

		This took ONE reading 900 ms after the click and called anything
		short of a change a refusal. His 2.10.1 log shows what that costs:

		    22:48:02  placing at D2 ... 2 still to place
		    22:48:02  the game did not take D2 - still 2 to place
		    22:48:03  placing at D2 ... 2 still to place
		    22:48:03  the game did not take D2 - still 2 to place
		    22:48:14  placing at C2 ... 1 still to place

		The count was 2 before both D2 presses and 1 by the next press, so
		a mech DID land on D2 - just later than 900 ms, because the mech
		drops and animates before the game takes it out of the queue. He
		was told "The game would not land it on D2" about a landing that
		worked, which is exactly the kind of false report that makes a
		player press again and lose a turn.

		C2 is the honest half of the same log: the count stayed at 1
		through 22:48:45, so that one really was refused, and saying so was
		right. The verdict was never the problem - the deadline was.

		So the game is asked repeatedly until it answers, and only silence
		for the whole window counts as a refusal. Same shape as the shop's
		settle(), and for the same reason.
	--]]
	-- 250 ms twenty times, so the waited figure in the log is exact.
	local LOOK_EVERY, LOOK_FOR = 250, 5000
	local waited = 0

	local function look()
		if not ITBDeploy.isActive() then
			--[[
				The phase itself is over, which only happens once every
				mech is down. The press worked.
			--]]
			LOGF("ITB Deploy: %s landed - the deployment phase has ended",
				ITBBoard.label(p))
			return
		end

		local nowLeft = remainingCount() + (selectedId() and 1 or 0)
		ITBDeploy.tiles = freeTiles()

		if nowLeft < before then
			LOGF("ITB Deploy: %s taken after %d ms - %d still to place",
				ITBBoard.label(p), waited, nowLeft)
			ITBSpeech.say(statusLine(), false)
			return
		end

		waited = waited + LOOK_EVERY
		if waited < LOOK_FOR then
			modApi:scheduleHook(LOOK_EVERY, function() pcall(look) end)
			return
		end

		--[[
			Five seconds and the queue has not moved. Now it is a refusal.
		--]]
		LOGF("ITB Deploy: the game did not take %s - still %d to place "
			.. "after %d ms", ITBBoard.label(p), nowLeft, waited)
		ITBSpeech.sayf("The game would not land it on %s.%s",
			ITBBoard.label(p),
			inZone and "" or " Only a pilot who can deploy anywhere "
				.. "may land outside the drop zone.")
	end

	modApi:scheduleHook(LOOK_EVERY, function() pcall(look) end)
	return true
end

--[[
	Is the tile under the cursor a landing tile? Used while roaming.

	2.9.7 says what an out-of-zone tile is, rather than nothing. The
	arrows have always roamed the whole board here, and with a pilot who
	can deploy anywhere the rest of the board is a real choice - so a
	silence that used to mean "not a landing tile" now says which it is
	and leaves the decision where it belongs.
--]]
function ITBDeploy.cursorNote(p)
	if not ITBDeploy.isActive() then return nil end
	local taken = occupied()
	if taken[p.x .. "," .. p.y] then return "taken by " .. taken[p.x .. "," .. p.y] end
	for _, q in ipairs(deploymentZone()) do
		if q.x == p.x and q.y == p.y then return "landing tile" end
	end
	return "outside the drop zone"
end

function ITBDeploy.cancel()
	ITBDeploy.active = false
	ITBDeploy.tiles  = {}
end

--[[
	2.10.2: THE PHASE IS DERIVED, NOT LATCHED.

	His 2.10.1 log says the deployment began and the mod did not know:

	    ITB Key: 1073741904 | mission true | deploy game=true mod=false

	game=true, mod=false - for every arrow press from 22:47:25 to 22:48:02,
	until Enter made ensure() start it. ready() rescued the press, which is
	why deployment worked, but the mod still spent forty seconds following
	a phase it had not noticed, so the spoken introduction never arrived.

	The reason is a difference between this module and every other screen
	module in the mod. They all re-derive their flag from the live game on
	every frame:

	    hangar.lua      H.active = isActive()
	    mechscreen.lua  M.active = visible()
	    difficulty.lua  D.active = windowVisible()

	Deployment alone was LATCHED by a one-shot event - onDeploymentPhaseStart,
	through a 600 ms scheduled hook inside a pcall - so one missed dispatch
	left the flag wrong for the whole phase. A mirror of a game fact that is
	written once goes stale; one that is recomputed cannot.

	So deployment now works the same way as the rest. The event is welcome
	when it comes and no longer required.

	K ("deployment navigation off") still has to mean something, so it sets
	a mute that lasts until the phase itself ends - the one thing the player
	asked for that the game cannot be asked about.
--]]
function ITBDeploy.install()
	modApi.events.onFrameDrawStart:subscribe(function()
		pcall(function()
			local phase = ITBDeploy.isActive()

			if not phase then
				if ITBDeploy.active or ITBDeploy.muted then
					LOG("ITB Deploy: the game has left the deployment phase")
				end
				ITBDeploy.active      = false
				ITBDeploy.muted       = false
				ITBDeploy.introSpoken = false
				return
			end

			if not ITBDeploy.active and not ITBDeploy.muted then
				ITBDeploy.ensure()
			end
		end)
	end)
	LOG("ITB Deploy: installed - the deployment phase is read from the game "
		.. "every frame")
end

ITBDeploy.statusLine = statusLine
ITBDeploy.allPlaced  = allPlaced

return ITBDeploy
