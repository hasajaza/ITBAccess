-- ITB Access - enemy turn report (0.24.0)
--
-- During the enemy turn a sighted player watches the Vek attack. None of
-- that was spoken: only "Enemy turn" and "Your turn". This module takes a
-- snapshot of the board when the enemy turn starts and, when the player's
-- turn begins, says what changed - all from the game's state:
--   * power grid: Game:GetPower():GetValue() (as missions/missions.lua)
--   * buildings: Board:IsBuilding and Board:GetHealth on every tile
--   * mechs: each mech pawn's health
--   * vek: the enemy pawns, killed and newly arrived
--   * the attacks now queued: GetQueued on each vek

ITBTurnReport = {
	snap = nil,
}

local R = ITBTurnReport

local function power()
	local ok, v = pcall(function() return Game:GetPower():GetValue() end)
	if ok and type(v) == "number" then return v end
	return nil
end

local function snapshot()
	local s = { buildings = 0, buildingHealth = 0, mechs = {}, vek = {} }
	s.power = power()

	pcall(function()
		local size = Board:GetSize()
		for y = 0, size.y - 1 do
			for x = 0, size.x - 1 do
				local p = Point(x, y)
				if ITBBoard.boardIs("IsBuilding", p) then
					s.buildings = s.buildings + 1
					local h = ITBBoard.boardGet("GetHealth", p)
					if type(h) == "number" then s.buildingHealth = s.buildingHealth + h end
				end
			end
		end
	end)

	pcall(function()
		for _, id in ipairs(extract_table(Board:GetPawns(TEAM_MECH))) do
			local pw = Board:GetPawn(id)
			if pw then
				s.mechs[id] = { name = ITBBoard.pawnName(pw), hp = ITBBoard.pawnGet(pw, "GetHealth") }
			end
		end
	end)

	pcall(function()
		for _, id in ipairs(extract_table(Board:GetPawns(TEAM_ENEMY))) do
			local pw = Board:GetPawn(id)
			if pw then s.vek[id] = ITBBoard.pawnName(pw) end
		end
	end)

	return s
end

local function queuedAttacks()
	local n = 0
	pcall(function()
		for _, id in ipairs(extract_table(Board:GetPawns(TEAM_ENEMY))) do
			local pw = Board:GetPawn(id)
			local ok, q = pcall(function() return pw:GetQueued() end)
			if ok and q ~= nil and q.piTarget ~= nil then n = n + 1 end
		end
	end)
	return n
end

--[[
	How many tiles the game itself has marked as about to be hit.

	This is the ground truth a sighted player reads off the board, and
	it does not depend on being able to interrogate each Vek.
--]]
local function markedTiles()
	local n = 0
	pcall(function()
		local size = Board:GetSize()
		for y = 0, size.y - 1 do
			for x = 0, size.x - 1 do
				local p = Point(x, y)
				local hit = false
				if ITBBoard then
					hit = ITBBoard.boardIs("IsTargeted", p)
					if not hit then hit = ITBBoard.boardIs("IsDangerous", p) end
				end
				if hit then n = n + 1 end
			end
		end
	end)
	return n
end

function ITBTurnReport.enemyTurnStarted()
	R.snap = snapshot()
	LOGF("ITB TurnReport: snapshot - power %s, buildings %d, mechs %d, vek %d",
		tostring(R.snap.power), R.snap.buildings,
		(function() local n = 0 for _ in pairs(R.snap.mechs) do n = n + 1 end return n end)(),
		(function() local n = 0 for _ in pairs(R.snap.vek) do n = n + 1 end return n end)())
end

function ITBTurnReport.playerTurnStarted()
	local now = snapshot()
	local parts = {}
	local before = R.snap

	if before then
		if before.power and now.power and now.power ~= before.power then
			parts[#parts + 1] = string.format("Power grid %d, was %d", now.power, before.power)
		end

		local lostBuildings = before.buildings - now.buildings
		if lostBuildings > 0 then
			parts[#parts + 1] = string.format("%d building%s destroyed", lostBuildings,
				lostBuildings == 1 and "" or "s")
		elseif now.buildingHealth < before.buildingHealth then
			parts[#parts + 1] = "buildings damaged"
		end

		for id, m in pairs(before.mechs) do
			local n = now.mechs[id]
			if n == nil then
				parts[#parts + 1] = m.name .. " destroyed"
			elseif type(m.hp) == "number" and type(n.hp) == "number" and n.hp < m.hp then
				parts[#parts + 1] = string.format("%s lost %d health, now %d", n.name, m.hp - n.hp, n.hp)
			end
		end

		local killed, arrived = 0, 0
		for id in pairs(before.vek) do if now.vek[id] == nil then killed = killed + 1 end end
		for id in pairs(now.vek) do if before.vek[id] == nil then arrived = arrived + 1 end end
		if killed > 0 then parts[#parts + 1] = killed .. " vek gone" end
		if arrived > 0 then parts[#parts + 1] = arrived .. " new vek" end

		if #parts == 0 then parts[#parts + 1] = "No losses" end
	end

	local vekCount = 0
	for _ in pairs(now.vek) do vekCount = vekCount + 1 end

	LOGF("ITB TurnReport: %s", table.concat(parts, "; "))
	if #parts > 0 then
		ITBSpeech.say(table.concat(parts, ". ") .. ".", false)
	end
	R.snap = nil

	--[[
		The attacks are counted LATER, on purpose.

		addNextTurnHook fires the instant the turn flips, and at that
		moment the Vek have not finished queueing. The 1.32.0 log caught
		this exactly: "PLAYER TURN" at 08:24:39, the report at 08:24:41
		saying "1 vek on the board, 0 attacks queued" - and the
		screenshot two minutes later showing that same Vek plainly
		aiming at two buildings. The count was not wrong about the
		board, it was taken before the board had made up its mind.

		So the count waits until it stops changing, and it is checked
		against the game's own marked tiles. If the two disagree the
		marks win, because they are what a sighted player can see.
	--]]
	R.countSeq = (R.countSeq or 0) + 1
	local seq   = R.countSeq
	local last  = -1
	local tries = 0

	local function settle()
		if seq ~= R.countSeq then return end     -- a newer turn took over
		local ok = pcall(function() return Game:GetTeamTurn() == TEAM_PLAYER end)
		if not ok then return end

		local n      = queuedAttacks()
		local marks  = markedTiles()
		tries = tries + 1

		-- Still moving, or nothing yet and there is time to look again.
		if (n ~= last or (n == 0 and marks == 0)) and tries < 6 then
			last = n
			modApi:scheduleHook(400, settle)
			return
		end

		LOGF("ITB TurnReport: after %d checks - %d queued, %d tiles marked",
			tries, n, marks)

		--[[
			Marked tiles are what a sighted player actually reads off the
			board, and they cover what the queue does not: an emerging
			Vek, the environment, an attacker this install cannot
			interrogate. So they are what gets said.
		--]]
		--[[
			2.11.68: QUEUED. This settles half a second after the turn
			flips, which is exactly when "Your turn" has just been
			queued and a pilot or the CEO may be speaking. sayf always
			interrupts - it never passes the flag at all - so it was
			cutting both of them off:

			    "after the turn and vek starts there attack there are
			     some issues metnioned that I can't repeat"

			Nothing here is behind a key press of his; T is what he
			presses when he wants the list, and that still interrupts.
		--]]
		if marks > 0 then
			ITBSpeech.say(string.format(
				"%d vek on the board. %d tile%s about to be hit. T lists them.",
				vekCount, marks, (marks == 1) and "" or "s"), false)
		elseif n > 0 then
			ITBSpeech.say(string.format(
				"%d vek on the board. %d attack%s coming. T lists them.",
				vekCount, n, (n == 1) and "" or "s"), false)
		else
			ITBSpeech.say(string.format(
				"%d vek on the board, no attacks this turn.", vekCount), false)
		end
	end

	modApi:scheduleHook(500, settle)
end

return ITBTurnReport
