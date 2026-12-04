-- ITB Access - watching your mechs (0.79.0)
--
-- A mech was destroyed in the 0.50.0 session and the player only found out
-- later. Nothing announced it: the enemy turn report covers what changed
-- across a whole turn, but damage also happens mid-turn - from a mech's own
-- attack, from fire, from tides, from a building falling - and a dead mech
-- simply stopped being mentioned.
--
-- This watches the three mechs every frame and says what changed, straight
-- from the game's own pawn data:
--   "Combat Mech destroyed."
--   "Cannon Mech hit, 1 health left."
-- and when a mech comes back at the start of the next mission, that too.
--
-- Health is Pawn:GetHealth(). A destroyed mech is IsDead, or has no pawn at
-- all; both are treated the same.

ITBMechWatch = {
	last = {},        -- pawn id -> last known health, false when destroyed
	armed = false,    -- only report once a mission is properly running
	power = nil,      -- last known power grid
	buildings = nil,  -- last known building healths, by tile
}

local W = ITBMechWatch

local function mechs()
	local out = {}
	pcall(function()
		for _, id in ipairs(extract_table(Board:GetPawns(TEAM_MECH))) do
			local pawn = Board:GetPawn(id)
			if pawn then out[id] = pawn end
		end
	end)
	return out
end

local function healthOf(pawn)
	if ITBBoard.pawnIs(pawn, "IsDead") then return false end
	local hp = ITBBoard.pawnGet(pawn, "GetHealth")
	if type(hp) == "number" then
		if hp <= 0 then return false end
		return hp
	end
	return nil
end

--[[
	Watch the power grid and the buildings, all the time.

	The turn report only compares the enemy turn, so anything lost while
	the player is acting went unreported: in the 0.78.0 session the grid
	fell from 5 to 4 during a player turn and nothing was said, which is
	exactly the case where a protected building is lost without warning.

	Buildings are tracked by tile, so damage is named where it happened and
	an objective building is called out as such.
--]]
local function powerNow()
	local ok, v = pcall(function() return Game:GetPower():GetValue() end)
	if ok and type(v) == "number" then return v end
	return nil
end

local function buildingsNow()
	local out = {}
	pcall(function()
		local size = Board:GetSize()
		for y = 0, size.y - 1 do
			for x = 0, size.x - 1 do
				local p = Point(x, y)
				if ITBBoard.boardIs("IsBuilding", p) then
					out[x .. "," .. y] = {
						hp = ITBBoard.boardGet("GetHealth", p) or 0,
						objective = ITBBoard.boardIs("IsUniqueBuilding", p) == true,
						label = ITBBoard.label(p),
					}
				end
			end
		end
	end)
	return out
end

--[[
	Buildings and the grid are checked a few times a second rather than
	every frame. Walking all 64 tiles sixty times a second was the other
	half of the lag, and damage announced a tenth of a second later is
	no worse.
--]]
-- V28: automatic combat damage reports must not interrupt pilot dialogue.
local function queuedSayf(fmt, ...)
	ITBSpeech.say(string.format(fmt, ...), false)
end

local lastGrid = 0

local function watchGrid()
	local now = os.clock()
	if (now - lastGrid) < 0.25 then return end
	lastGrid = now

	local p = powerNow()
	if p ~= nil then
		if W.power ~= nil and p ~= W.power and W.armed then
			if p < W.power then
				queuedSayf("Power grid down to %d", p)
			else
				queuedSayf("Power grid up to %d", p)
			end
			LOGF("ITB MechWatch: power %d -> %d", W.power, p)
		end
		W.power = p
	end

	local now = buildingsNow()
	if W.buildings ~= nil and W.armed then
		for key, was in pairs(W.buildings) do
			local is = now[key]
			if is == nil then
				queuedSayf("%sBuilding at %s destroyed",
					was.objective and "Objective " or "", was.label)
				LOGF("ITB MechWatch: building at %s destroyed", was.label)
			elseif is.hp < was.hp then
				queuedSayf("%sBuilding at %s hit, %d health left",
					is.objective and "Objective " or "", is.label, is.hp)
				LOGF("ITB MechWatch: building at %s %d -> %d", is.label, was.hp, is.hp)
			end
		end
	end
	W.buildings = now
end

function ITBMechWatch.check()
	if ITBBoard == nil or not ITBBoard.inMission() then
		-- Between missions: forget, so the next one starts clean.
		if next(W.last) ~= nil then
			W.last, W.armed, W.power, W.buildings = {}, false, nil, nil
		end
		return
	end

	-- Deployment is not a place for damage reports.
	if ITBDeploy and ITBDeploy.isActive() then return end

	local now = mechs()
	local seen = {}

	for id, pawn in pairs(now) do
		local hp = healthOf(pawn)
		local was = W.last[id]
		seen[id] = true

		if hp ~= nil then
			if was == nil then
				W.last[id] = hp                      -- first sighting
			elseif hp ~= was and W.armed then
				local name = ITBBoard.pawnName(pawn)
				if hp == false then
					queuedSayf("%s destroyed", name)
					LOGF("ITB MechWatch: %s destroyed", name)
				elseif was == false then
					queuedSayf("%s is back, %d health", name, hp)
				elseif hp < was then
					queuedSayf("%s hit, %d health left", name, hp)
					LOGF("ITB MechWatch: %s %d -> %d", name, was, hp)
				else
					queuedSayf("%s repaired, %d health", name, hp)
				end
				W.last[id] = hp
			else
				W.last[id] = hp
			end
		end
	end

	-- A mech that vanished from the board has been destroyed.
	for id, was in pairs(W.last) do
		if not seen[id] and was ~= false and W.armed then
			ITBSpeech.say("A mech was destroyed", false)
			LOGF("ITB MechWatch: pawn %s disappeared", tostring(id))
			W.last[id] = false
		end
	end

	pcall(watchGrid)

	W.armed = true
end

--[[
	Spoken on demand: every mech, its health and whether it can still act.
--]]
function ITBMechWatch.report()
	if ITBBoard == nil or not ITBBoard.inMission() then
		if ITBStats then ITBStats.speakSquad() else ITBSpeech.say("Not in a mission") end
		return
	end

	local parts = {}
	for id, pawn in pairs(mechs()) do
		local name = ITBBoard.pawnName(pawn)
		local hp = healthOf(pawn)

		if hp == false then
			parts[#parts + 1] = name .. " destroyed"
		else
			local bit = string.format("%s %s health", name, tostring(hp or "unknown"))
			local sp = ITBBoard.pawnGet(pawn, "GetSpace")
			if sp and sp.x and sp.x >= 0 then bit = bit .. " at " .. ITBBoard.label(sp) end
			if ITBWeapons then
				if ITBWeapons.canAct(pawn) == false then bit = bit .. ", turn over"
				elseif ITBWeapons.hasMoved(pawn) then bit = bit .. ", has moved" end
			end
			if ITBBoard.pawnIs(pawn, "IsGrappled") then bit = bit .. ", webbed" end
			parts[#parts + 1] = bit
		end
	end

	if #parts == 0 then
		ITBSpeech.say("No mechs on the board")
	else
		ITBSpeech.say(table.concat(parts, ". "))
	end
end

--[[
	2.10.91: WHICH UNIT THE GAME JUST SELECTED.

	    "there are 2 tanks that I can select by pressing z, and x but I
	     can't know which one is slected by z nad which one by x"

	His 21:00 log has the presses and nothing else:

	    21:00:09  ITB Key: 122 | mission true | cursor (7,6)
	    21:00:11  ITB Key: 120 | mission true | cursor (7,6)
	    21:00:12  ITB Key: 99  | mission true | cursor (7,6)

	z, x and c are the game's own keys and they work - the mod must not
	touch them - but nothing says what they landed on, so the only way
	to find out is to press one and go looking.

	The game already knows: Board:GetSelectedPawnId(). This watches that
	one number and, whenever it changes, says what is now selected and
	where it stands. It covers every route into a selection - z, x, c,
	Tab, a click, the mod's own select - because it reads the result
	rather than the cause.

	Only in a mission, only for a real change, and the deselection that
	happens between the two halves of a reselect is given a quarter of a
	second to settle so "nothing selected" is not announced on the way
	from one tank to the other.
--]]
ITBMechWatch.selected = nil
ITBMechWatch.pendingNone = nil

function ITBMechWatch.watchSelection()
	if Board == nil then return end

	local inMission = false
	pcall(function()
		inMission = modApi:getGameState() == "Mission" and Board.GetSelectedPawnId ~= nil
	end)
	if not inMission then
		ITBMechWatch.selected = nil
		return
	end

	local id = nil
	pcall(function() id = Board:GetSelectedPawnId() end)
	if id == -1 then id = nil end

	if id == ITBMechWatch.selected then
		ITBMechWatch.pendingNone = nil
		return
	end

	-- Nothing selected: wait a moment, because a reselect passes
	-- through here on its way to the next unit.
	if id == nil then
		local now = os.clock()
		ITBMechWatch.pendingNone = ITBMechWatch.pendingNone or now
		if (now - ITBMechWatch.pendingNone) < 0.25 then return end
		ITBMechWatch.pendingNone = nil
		ITBMechWatch.selected = nil
		return
	end

	ITBMechWatch.pendingNone = nil
	ITBMechWatch.selected = id

	local pawn = nil
	pcall(function() pawn = Board:GetPawn(id) end)
	if pawn == nil then return end

	local words = nil
	pcall(function()
		local name = ITBBoard.pawnName(pawn)
		local where = ITBBoard.label(pawn:GetSpace())
		local hp = ITBBoard.pawnGet(pawn, "GetHealth")
		words = string.format("%s selected, %s", name, where)
		if hp ~= nil then words = words .. ", health " .. tostring(hp) end
		if ITBWeapons and ITBWeapons.canAct(pawn) == false then
			words = words .. ", turn over"
		end
	end)
	if words == nil then return end

	--[[
		2.11.78: THE GAME CHOOSING A UNIT MUST NOT CUT HIM OFF.

		say(text) with no flag interrupts, and an interrupting line
		does not merely talk over the current one - it throws away
		everything still queued behind it. This watcher fires on EVERY
		selection change, including the ones the game makes by itself,
		and at the start of a battle the game walks through the enemies
		one at a time. His 16:20 log, start to finish:

		    16:20:25  burst: WARNING! | ENEMY ACTIVITY
		    16:20:28  selected pawn 34 - Snowmine selected, D3
		    16:20:29  burst: Mine-Bot
		    16:20:30  selected pawn 35 - Snowmine selected, F3
		    16:20:33  burst: Alpha Scorpion
		    16:20:34  burst: THREATENED
		    16:20:35  selected pawn 37 - Scorpion selected, C2
		    16:20:36  Medic: The cryo-mine... it s-s-stopped the Vek!
		    16:20:37  selected pawn 38 - Alpha Scarab selected, D2
		    16:20:39  burst: THREATENED
		    16:20:39  selected pawn 39 - Beetle selected, F2

		Every burst and the pilot's line were queued, as they should
		be, and every one of them was flushed a second later by the
		next selection. He heard the beginnings:

		    "few messages were interrupted, I was not able to hear
		     them all"

		He pressed no key between 16:20:21 and 16:23:25, so none of
		those eleven lines was anything he was waiting for.

		The rule is the cause, not the unit: a selection within a
		moment of a key press is his - z, x, c, Tab, the mod's own
		select, all of which arrive through a key - and interrupts.
		A selection with no press behind it is the game's, and queues.
	--]]
	local pressedAt = ITBSpeech.lastKeyAt
	local byHand = pressedAt ~= nil and (os.clock() - pressedAt) < 0.6

	LOGF("ITB MechWatch: the game selected pawn %s - %s (%s)",
		tostring(id), words,
		byHand and "a key press, so it interrupts"
			or "the game's own choice, so it queues")
	ITBSpeech.say(words, byHand)
end

function ITBMechWatch.install()
	modApi.events.onFrameDrawStart:subscribe(function()
		pcall(ITBMechWatch.check)
		-- 2.10.40: a mech that attacked and is ready again. It lives in
		-- weapons.lua, which is where firing is recorded, and rides this
		-- frame hook rather than adding a second one.
		if ITBWeapons and ITBWeapons.watchRevival then
			pcall(ITBWeapons.watchRevival)
		end
		pcall(ITBMechWatch.watchSelection)
	end)
	LOG("ITB MechWatch: installed")
end

return ITBMechWatch
