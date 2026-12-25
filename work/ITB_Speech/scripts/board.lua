-- ITB Access - board layer (0.12.0)
--
-- Reads live game state only. Never reads the screen.
--
-- 0.8.0 fixes two crashes and the cause behind them. Board:IsShield and
-- Pawn:GetMaxHealth are NOT base-game functions: both are supplied by the
-- memedit extension, which ships disabled (enabled = false). I had taken
-- them from a loose scan of the source without checking where they were
-- defined, which is exactly the kind of guess this project is meant to
-- avoid.
--
-- The fix is structural rather than a name swap: every optional Board,
-- Pawn, Game and Mission call is now capability-checked once at first use
-- and skipped if absent, with the absence logged. The mod adapts to what
-- this install actually provides instead of assuming a method list.
--
-- Coordinates: zero-based Point(x,y), 0..7. VERIFIED in 1.48.0 against a
-- measured screenshot: the board's column letter is 7 - y and its row
-- number is 8 - x, so Point(0,0) is the tile the screen calls H8 - the
-- TOP corner of the diamond - and x grows toward row 1 while y grows
-- toward column A. See label() below for the evidence.

ITBBoard = {
	cursor    = nil,
	mechIndex = 0,
	vekIndex  = 0,
}

--[[
	2.16.0: the same readings as a list of lines, for the review buffers.

	linesFrom runs one of the readers below with its voice turned off and
	hands back what it was about to say. A reader that builds its sentence
	from parts leaves the parts in sink.lines; one that does not is given
	back as the sentences it said. With no sink, which is every key there
	has ever been here, nothing is different.
--]]
local sink = nil
local say  = function(t, i)
	if sink ~= nil then sink.said[#sink.said + 1] = tostring(t) return end
	ITBSpeech.say(t, i)
end
local sayf = function(...)
	if sink ~= nil then
		sink.said[#sink.said + 1] = string.format(...)
		return
	end
	ITBSpeech.sayf(...)
end

function ITBBoard.linesFrom(fn)
	local mine = { said = {} }
	local before = sink
	sink = mine
	local ok, err = pcall(fn)
	sink = before
	if not ok then
		LOGF("ITB Board: a reader failed while its lines were taken: %s",
			tostring(err))
	end
	return mine.lines or mine.said
end

local COLS = { "A", "B", "C", "D", "E", "F", "G", "H" }

local function inMission()
	return Board ~= nil
		and GetCurrentMission ~= nil
		and GetCurrentMission() ~= nil
end
ITBBoard.inMission = inMission

--[[
	A game point as the player reads it off the screen.

	1.48.0: THIS WAS WRONG, AND HAD BEEN SINCE THE FIRST BUILD. The old
	line was COLS[p.x + 1] .. (p.y + 1) - column from x, row from y - and
	the header above admitted the corner holding (0,0) had never been
	checked. It has now been checked, against a screenshot of a live
	mission measured tile by tile, and the board's letters and numbers run
	the other way:

	    column letter = 7 - p.y        row number = 8 - p.x

	Five independent confirmations from one frame of the Airstrike
	mission, each a 1-in-64 shot on its own:

	    the mod said          on screen it was
	    Firefly at E6         Firefly at C4     = (4,5)
	    Scorpion at G5        Scorpion at D2    = (6,4)
	    marked tile E5        marked tile D4    = (4,4)
	    marked tile G4        marked tile E2    = (6,3)
	    air support F7        air support B3    = (5,6)

	So every tile this mod has ever named has been named wrongly, which
	is why the air support appeared to be in the wrong place: the
	environment's own list was right all along and only the reading of it
	was wrong. Because every spoken tile goes through this one function,
	correcting it here corrects all of them at once.
--]]
local function label(p)
	if p == nil then return "unknown" end
	local col = COLS[8 - p.y]
	local row = 8 - p.x
	if col == nil or row < 1 or row > 8 then return "off board" end
	return col .. tostring(row)
end

--[[
	The reverse: the point for a column letter (0 = A) and row number.
	Used wherever the mod has to turn a tile the player names, or a
	direction they press, back into a point for the game.
--]]
local function pointAt(colIndex, rowNumber)
	return Point(8 - rowNumber, 7 - colIndex)
end
ITBBoard.pointAt = pointAt
ITBBoard.label = label

--[[
	Is this one of the game's tiles?

	A Point comes back from the engine as USERDATA, not as a table, so
	the type test has to allow both and then ask for x and y. 2.11.37
	moved this up here from line 3866; see the note there.
--]]
local function isPoint(q)
	if q == nil then return false end
	local t = type(q)
	if t ~= "table" and t ~= "userdata" then return false end
	local ok, x, y = pcall(function() return q.x, q.y end)
	return ok and type(x) == "number" and type(y) == "number"
end
ITBBoard.isPoint = isPoint

-- ------------------------------------------------------ capability layer

local capCache = {}

--[[
	Is obj:name a callable function on this install? Checked once per
	name, then cached. Missing names are logged so we build an accurate
	picture of the real API rather than guessing at it.
--]]
local function cap(obj, objName, name)
	local key = objName .. "." .. name
	if capCache[key] == nil then
		local ok, v = pcall(function() return obj[name] end)
		capCache[key] = (ok and type(v) == "function")
		if not capCache[key] then
			LOGF("ITB Board: %s is NOT available on this install", key)
		end
	end
	return capCache[key]
end
ITBBoard.cap = cap

-- Board:<name>(p) as a boolean, false if the method does not exist.
local function boardIs(name, p)
	if Board == nil then return false end
	if not cap(Board, "Board", name) then return false end
	local ok, v = pcall(function() return Board[name](Board, p) end)
	return ok and v == true
end

-- Board:<name>(p) returning a value, nil if unavailable.
local function boardGet(name, p)
	if Board == nil then return nil end
	if not cap(Board, "Board", name) then return nil end
	local ok, v = pcall(function() return Board[name](Board, p) end)
	if ok then return v end
	return nil
end

local function pawnIs(pawn, name)
	if pawn == nil then return false end
	if not cap(pawn, "Pawn", name) then return false end
	local ok, v = pcall(function() return pawn[name](pawn) end)
	return ok and v == true
end

local function pawnGet(pawn, name)
	if pawn == nil then return nil end
	if not cap(pawn, "Pawn", name) then return nil end
	local ok, v = pcall(function() return pawn[name](pawn) end)
	if ok then return v end
	return nil
end

--[[
	A unit's own definition - the game's description of its kind.

	Every unit is declared as a global named by its type: pawns.lua has
	PunchMech = { Health = 3, MoveSpeed = 3, Massive = true,
	SkillList = {"Prime_Punchmech"} }, and the Vek files the same. This
	is where Massive, Flying and the weapon list are readable WITHOUT
	the memedit extension, whose live calls the 1.32.0 log reports
	missing on this install:

	  ITB Board: Pawn.IsMassive is NOT available on this install

	So hovering a Vek said nothing about what it is or what it does.
--]]
-- A line of the game's own text, or nil when it has none for that id.
local function skillText(id)
	local t
	if ITBScreenText then t = ITBScreenText.raw(id) else
		local ok, v = pcall(function() return GetText(id) end)
		t = ok and v or nil
	end
	if type(t) == "string" and t ~= "" and t ~= id then
		return (t:gsub("[\r\n]+", " "):gsub("%s+", " "))
	end
	return nil
end

local function definition(pawn)
	if pawn == nil then return nil end
	local ok, def = pcall(function() return rawget(_G, tostring(pawn:GetType())) end)
	if ok and type(def) == "table" then return def end
	return nil
end
ITBBoard.definition = definition

--[[
	A yes/no trait: the live call when the install has it, otherwise the
	unit's definition. The live call is preferred because a trait can be
	granted during a battle; the definition is what the unit is born as.
--]]
local function trait(pawn, liveName, defField)
	if pawn ~= nil and cap(pawn, "Pawn", liveName) then
		local ok, v = pcall(function() return pawn[liveName](pawn) end)
		if ok and type(v) == "boolean" then return v end
	end
	local def = definition(pawn)
	if def ~= nil and def[defField] ~= nil then return def[defField] == true end
	return false
end
ITBBoard.trait = trait

--[[
	Which tiles a unit's own weapon can reach from where it stands.

	This is the game's own targeting maths, the same call the mod already
	uses to list a mech's targets, run for a Vek instead. It matters
	because the obvious question - "what is this Vek attacking?" - has no
	answer on this install: both Pawn:GetQueued() and
	Pawn:GetQueuedTarget() come back empty, which is why a marked tile
	was reported as "source unknown" while the Vek standing two tiles
	away from it was listed as "not attacking".

	A weapon's reach is not proof of intent, but when exactly one unit on
	the board can hit a marked tile, it is the one hitting it.
--]]
local function weaponReach(pawn)
	local def = definition(pawn)
	if def == nil or type(def.SkillList) ~= "table" then return {} end

	local reach = {}
	local okSp, origin = pcall(function() return pawn:GetSpace() end)
	if not okSp or origin == nil then return reach end

	for _, wid in ipairs(def.SkillList) do
		local skill = rawget(_G, wid)
		if type(skill) == "table" then
			-- The game's skills read the global Pawn, so it is pointed at
			-- this unit for the duration of the call and put back after.
			local oldPawn = rawget(_G, "Pawn")
			_G.Pawn = pawn
			pcall(function()
				for _, p in ipairs(extract_table(skill:GetTargetArea(origin))) do
					reach[p.x .. "," .. p.y] = true
				end
			end)
			_G.Pawn = oldPawn
		end
	end
	return reach
end
ITBBoard.weaponReach = weaponReach

--[[
	Which enemies could be hitting this tile. Returns a list of
	{ pawn, name, at } - empty when nothing on the board can reach it.
--]]
--[[
	What every enemy's attack would actually do, from the game's own
	damage maths.

	Reach alone was not enough. The 1.36.0 session had memedit loaded -
	every capability answering, nothing missing from the log - and T
	still said "source unknown" for the one marked tile, with "0 queued"
	beside it. So neither GetQueued() nor the reach test explained the
	mark.

	This asks a different question. For each enemy, for each of its
	weapons, for every tile that weapon can aim at, the game is asked
	what the shot would DO: Skill:GetSkillEffect(origin, target) returns
	the list of SpaceDamage the attack produces, each with a location and
	a damage figure. The aim whose damage lands on the tiles the game has
	marked is the attack that is actually queued - and it carries the
	damage number with it, which is what a sighted player reads off the
	board and the mod could never say.

	Everything here is the game's own arithmetic; nothing is estimated.
	Each attempt is logged so a failure says which step failed rather
	than ending in "source unknown".
--]]
local function damageAt(pawn, skill, origin, target)
	local hits = nil
	local oldPawn = rawget(_G, "Pawn")
	_G.Pawn = pawn
	pcall(function()
		local fx = skill:GetSkillEffect(origin, target)
		if fx == nil then return end
		hits = {}

		--[[
			BOTH lists, and q_effect is the important one.

			A SkillEffect carries two damage lists: effect, which happens
			at once, and q_effect, which is QUEUED for the following turn
			(modapi/skills.lua works with both). A Vek's telegraphed
			attack is by definition the queued kind - that is what the
			marks on the board are - so all of its damage sits in
			q_effect and none in effect.

			1.37.0 read only effect, and the 1.37.0 log showed the result
			exactly: "Firefly at D6, weapon FireflyAtk1, 4 aim points"
			followed by "explains none of the marked tiles". The weapon
			was found and the shot was simulated; the damage was simply
			being looked for in the wrong list.
		--]]
		local function collect(list)
			if list == nil then return 0 end
			local n = 0
			for i = 1, list:size() do
				local sd = list:index(i)
				if sd ~= nil and sd.loc ~= nil then
					local d = tonumber(sd.iDamage) or 0
					if d > 0 then
						local key = sd.loc.x .. "," .. sd.loc.y
						hits[key] = (hits[key] or 0) + d
						n = n + 1
					end
				end
			end
			return n
		end

		collect(fx.effect)
		collect(fx.q_effect)
	end)
	_G.Pawn = oldPawn
	return hits
end

--[[
	A tile key, "x,y", said as a tile.
--]]
local function keyLabel(key)
	local x, y = tostring(key):match("^(%-?%d+),(%-?%d+)$")
	if x == nil then return tostring(key) end
	return label(Point(tonumber(x), tonumber(y)))
end
ITBBoard.keyLabel = keyLabel

--[[
	2.11.29: THE SHOT THE GAME HAS QUEUED, RESOLVED FROM WHERE THE VEK
	STANDS NOW.

	    "only in the beetle case when it's pushed pressing i on it will
	     tell me that it was queued to hit the original tile and will not
	     tell me the new target"

	A queued attack is a TARGET and a weapon. It is not a direction and
	it is not a tile the game has promised to damage. The engine's own
	call is exactly that pair, and the game's scripts use it:

	    Board:GetPawn(Point(2,1)):FireWeapon(Point(2,2),1)
	        - weapons_prime.lua line 322, weapons_science.lua line 378,
	          and six more in the trailer missions

	The weapon works the rest out from where the pawn is standing at the
	moment it fires. BeetleAtk1 does the conversion on its first line:

	    function BeetleAtk1:GetSkillEffect(p1,p2)
	        local direction = GetDirection(p2 - p1)

	So pushing a Beetle does not change its target and DOES change its
	charge - and both readers were holding one half of that.

	And he is right that it is the Beetle. Its weapon carries

	    PathSize = 1,--just needs to target immediately adjacent locations

	which is fed to Board:GetSimpleReachable(p1, self.PathSize,
	self.CornersAllowed) - weapons_base.lua line 453 - so a Beetle's aim
	points are the FOUR SQUARES NEXT TO IT and the target it stored is
	one of them. Push it one tile in any direction and that target is no
	longer adjacent, so it is no longer an aim point at all. A weapon
	that aims down a whole line usually still has its target in reach
	after a nudge; this one never does.

	  I  read Pawn:GetQueuedTarget and said the stored target, which
	     after a push is a tile the Beetle has stopped aiming at:
	     "pressing i on it will tell me that it was queued to hit the
	     original tile and will not tell me the new target". The 1.53.0
	     report said the same thing before it.

	  T  worked the shot out from the aim points the weapon offers from
	     the vek's NEW square. The stored target is not among them any
	     more, so 2.10.81's match failed, and the mod's own best fit -
	     a guess - stood in its place. That is the A2 in his earlier
	     report.

	Neither of them had to decide anything. Hand the game its own two
	values, the target it has stored and the square the vek is on now,
	and ask the weapon what that does. It is the same arithmetic the
	engine runs when the turn resolves, so it holds for every weapon in
	the game and not only for the one that showed it up.

	want, when given, is the marked-tile set: with more than one weapon
	it decides which, because a mark is the game saying which attack is
	queued.

	aimed is the game's own answer to "has this thing been moved since
	it queued": the stored target is checked against the aim points the
	weapon offers from the square the pawn is on NOW, which is the same
	GetTargetArea call the solver uses. False means the pawn is not
	where it was when the attack was queued, and that is worth saying
	out loud, because it is the push doing its work.

	Returns { target, hits, skill, score, n, aimed } or nil when the
	game will not say.
--]]
local function queuedShot(pawn, want)
	if pawn == nil then return nil end

	local target = nil
	pcall(function()
		local t = pawn:GetQueuedTarget()
		if isPoint(t) and t.x >= 0 then target = t end
	end)
	if target == nil then
		pcall(function()
			local q = pawn:GetQueued()
			if type(q) == "table" and isPoint(q.piTarget)
				and q.piTarget.x >= 0 then
				target = q.piTarget
			end
		end)
	end
	if target == nil then return nil end

	local origin = nil
	pcall(function() origin = pawn:GetSpace() end)
	if origin == nil then return nil end

	local def = definition(pawn)
	if def == nil or type(def.SkillList) ~= "table" then return nil end

	local best = nil
	for _, wid in ipairs(def.SkillList) do
		local skill = rawget(_G, wid)
		if type(skill) == "table" then
			local hits = damageAt(pawn, skill, origin, target)
			if hits ~= nil then
				local n, score = 0, 0
				for key in pairs(hits) do
					n = n + 1
					if want ~= nil and want[key] then score = score + 1 end
				end
				if n > 0 and (best == nil or score > best.score
					or (score == best.score and n > best.n)) then
					local aimed = false
					local oldPawn = rawget(_G, "Pawn")
					_G.Pawn = pawn
					pcall(function()
						for _, t in ipairs(extract_table(
							skill:GetTargetArea(origin))) do
							if t.x == target.x and t.y == target.y then
								aimed = true
							end
						end
					end)
					_G.Pawn = oldPawn
					best = { target = target, hits = hits, skill = wid,
					         score = score, n = n, aimed = aimed }
				end
			end
		end
	end
	return best
end
ITBBoard.queuedShot = queuedShot

--[[
	The tiles a resolved shot lands on, said in tile order so the same
	shot always reads the same way.
--]]
local function shotWords(hits)
	local keys = {}
	for key in pairs(hits or {}) do keys[#keys + 1] = key end
	table.sort(keys)
	local out = {}
	for _, key in ipairs(keys) do
		out[#out + 1] = string.format("%s for %d damage",
			keyLabel(key), tonumber(hits[key]) or 0)
	end
	return out, keys
end
ITBBoard.shotWords = shotWords

--[[
	Work out which attack each marked tile belongs to.

	marked is a list of Points. Returns a map "x,y" -> { by, at, damage }
	for the tiles that could be explained, and logs the whole attempt.

	1.99.0: NOT EVERY ATTACKER IS A VEK.

	This walked Board:GetPawns(TEAM_ENEMY), so a marked tile could only
	ever be blamed on a vek. The laser hazard is not one. The game builds
	it as a neutral pawn (missions/acid/mission_laser.lua):

		Pawn_Laser_U = Pawn:new{
			Name = "Laser Thingy",
			Health = 1,
			Neutral = true,
			SkillList = { "Laser_U_Atk" },
			DefaultTeam = TEAM_NONE,
		}

	with Laser_U_Atk doing 5 damage down a whole line. On TEAM_NONE it was
	invisible to this scan, which is why the 12 October board reported "1
	targeted, 0 dangerous" and then "explains none of the marked tiles" -
	the mark was real and the thing making it was not being looked at.

	So the scan now covers every pawn that is not one of ours. Mines,
	pistons and any other neutral hazard the game builds the same way come
	with it.
--]]
local function hostilePawnIds()
	local ids = {}
	local seen = {}

	--[[
		Our own mechs come off the list by ID, from the game's own list of
		them.

		1.99.0 asked each pawn for its team and skipped TEAM_MECH, and the
		12 October log shows what that was worth:

			Combat Mech at E4 ... explains none of the marked tiles
			Cannon Mech at F3 ... explains none of the marked tiles
			Artillery Mech at C5 ... explains none of the marked tiles

		All three of mine, scanned as if they might be attacking me.
		Pawn:GetTeam is not readable on this install - the same log says
		Pawn.IsMassive is missing too - so the test was nil ~= TEAM_MECH,
		which is true for everything. Board:GetPawns(TEAM_MECH) is the
		game answering the question directly.
	--]]
	local mine = {}
	pcall(function()
		for _, id in ipairs(extract_table(Board:GetPawns(TEAM_MECH))) do
			mine[id] = true
		end
	end)

	-- Every pawn, then our own removed: asking for one team at a time
	-- would mean knowing every team the game uses, which is the mistake
	-- this replaces.
	local ok = pcall(function()
		for _, id in ipairs(extract_table(Board:GetPawns(TEAM_ANY or -1))) do
			local pawn = Board:GetPawn(id)
			if pawn and not mine[id] and not seen[id] then
				seen[id] = true
				ids[#ids + 1] = id
			end
		end
	end)

	-- TEAM_ANY is not readable on every install; the vek alone are better
	-- than nothing.
	if not ok or #ids == 0 then
		pcall(function()
			for _, id in ipairs(extract_table(Board:GetPawns(TEAM_ENEMY))) do
				if not seen[id] then seen[id] = true; ids[#ids + 1] = id end
			end
		end)
	end

	return ids
end

--[[
	WHO IS HITTING EACH MARKED TILE, AND WITH HOW MUCH.

	2.10.2: all of them, not the first one.

	    "when 2 veks are attacking the same tile why the mod can't
	     report that?"

	Because until now this returned ONE record per tile -
	{ by, at, damage } - and wrote it under a guard:

	    if want[key] and out[key] == nil then

	so the first hostile pawn in board order claimed the tile and every
	later one aiming at the same tile was thrown away. The 22:49:41 threat
	report in his log happens to have three marked tiles and three Vek,
	one each, so nothing was lost there:

	    Alpha Firefly at C2 explains 1 marked tile(s), aiming D2
	    Scorpion at D4 explains 1 marked tile(s), aiming E4
	    Firefly at F2 explains 1 marked tile(s), aiming E2

	But the shape guarantees the loss whenever two of them converge, and
	the dangerous part is not the missing name - it is the damage. The
	single `damage` field held one attacker's figure, so a tile about to
	take two separate hits was read out with the damage of one. A mech he
	believes will survive on 2 health dies. Understating damage is worse
	than saying nothing.

	So a tile now carries a LIST of hits and their total. Everything the
	game's own damage maths finds is reported, and nothing is dropped for
	being second.
--]]
--[[
	2.10.17: WHY A UNIT CANNOT ATTACK, IN THE GAME'S OWN WORDS, OR nil.

	    "is the really the snow laser is going to attack although it's
	     frozen? and if not why the mod is giving me wrong information?
	     I want threat to rely only on the board so no wrong info are
	     given"

	It is not, and the mod had no way of knowing. explainMarks asked
	every hostile pawn with a SkillList what it COULD hit and never once
	asked whether it was in any state to do it. His board was the
	Reactivation mission - the CEO's own briefing says "hundreds of Vek
	and machines alike were frozen solid" - and the mod's tile dumps that
	turn found frozen=true on the Jelly_Armor at G3 and the Leaper at C2.
	A frozen Snowlaser was then named as the source of B1.

	The game is unambiguous, in text_tooltips.lua:

	    frozen   = {"Frozen", "Invincible but unable to move or attack."}
	    poweroff = {"Not Powered", "Units without power are inactive and
	                cannot move or attack."}
	    smoke    = {"Smoke", "Units in Smoke cannot attack or repair."}
	    water    = {"Submerged", "Weapons do not work when submerged."}

	and equally unambiguous that webbing is NOT on this list:

	    grapple  = {"Webbed", "Units Webbed by the Vek cannot move, but
	                they can still attack."}

	so a webbed vek stays a suspect. Massive units are not disarmed by
	water (STATUS_TOOLTIPS.massive), and a flying one is not in it.
--]]
function ITBBoard.cannotAttack(pawn)
	if pawn == nil then return nil end

	local function words(key, fallback)
		local t = rawget(_G, "STATUS_TOOLTIPS")
		local e = (type(t) == "table") and t[key] or nil
		if type(e) == "table" and type(e[1]) == "string" then
			return e[1]
		end
		return fallback
	end

	if pawnIs(pawn, "IsFrozen") then return words("frozen", "Frozen") end
	if pawnGet(pawn, "IsPowered") == false then
		return words("poweroff", "Not Powered")
	end

	--[[
		SMOKE AND WATER ARE DELIBERATELY NOT HERE, AND THIS IS WHY.

		Both disarm a unit by the game's own words, and both were in this
		function when it was first written. rules_test.py threw it out,
		correctly. THE RULE in act.lua came out of the smoke session:
		2.10.9 kept its own smoke rulebook, decided a mech could not
		attack, and refused a shot the game was willing to take.

		A list of statuses the mod maintains for itself is exactly the
		modelling that rule exists to stop, and it does not become safe
		because it is used for describing rather than refusing. Frozen
		and Not Powered stay only because they are states the game draws
		on the unit itself and that no weapon or pilot ability overrides.
		Everything subtler is the queue's job, below.
	--]]
	return nil
end

--[[
	2.10.17: and which vek the GAME has actually queued an attack for.

	His 09:00:53 log, in order:

	    marked sweep - 2 targeted, 0 dangerous, 2 tiles in all
	    2 marked tile(s) on the board, so the 2 queued line(s) are
	      dropped - the marks are current, the queue is not
	    2 marked tile(s); working out what causes them
	    marked tiles are F5, B1
	    Snowlaser at C1 explains 1 marked tile(s), aiming B1
	    Beetle at B2 explains 1 marked tile(s), aiming B1
	    7,6 is hit by 2 attackers, 3 damage in total
	    Hornet at F4 explains 1 marked tile(s), aiming F5

	Two marks. Two queued attacks, read from the game. Three attackers
	announced. The arithmetic alone proves one of them was invented, and
	the mod had thrown away the answer one line earlier to go and invent
	it.

	memedit is loaded and fully calibrated on his install - his own log
	line 14 - so GetQueued goes through memedit's GetQueuedTarget and
	reads the real target out of the game's memory. When it answers for
	even one vek it is working, and then a vek it does NOT answer for is
	a vek that is not attacking this turn. That is the whole of it.

	Returns the set of pawn ids with a queued attack, or nil when the
	queue cannot be read at all on this build - in which case nothing is
	narrowed and the old guessing stands, which is still better than
	silence.
--]]
local function queuedIds()
	local set, any = {}, false
	pcall(function()
		for _, id in ipairs(hostilePawnIds()) do
			local pawn = Board:GetPawn(id)
			if pawn then
				local ok, q = pcall(function() return pawn:GetQueued() end)
				if ok and q ~= nil and q.piTarget ~= nil then
					set[id] = true
					any = true
				end
			end
		end
	end)
	if not any then return nil end
	return set
end
ITBBoard.queuedIds = queuedIds

local function explainMarks(marked)
	local out = {}
	if marked == nil or #marked == 0 then return out end

	local want = {}
	for _, p in ipairs(marked) do want[p.x .. "," .. p.y] = true end

	--[[
		2.10.3: which tiles are even in question. Without this the log
		records "3 targeted" and nothing else, so an unexplained tile
		cannot be named afterwards - which is exactly where his question
		"why there is threat which has no source?" ran out of evidence.
	--]]
	local names = {}
	for _, p in ipairs(marked) do names[#names + 1] = label(p) end
	LOGF("ITB Board: marked tiles are %s", table.concat(names, ", "))

	--[[
		Every tile each Vek could actually damage, across ALL of its aim
		points - not only the one the mod picked. A tile nothing claims is
		reported against this, so "source unknown" can name the units that
		could be doing it instead of shrugging.
	--]]
	local couldHit = {}

	--[[
		2.10.4: EVERY CANDIDATE AIM, AND THE CHOICE MADE ACROSS THE BOARD.

		    "is this message true and that what the game shown or that just
		     a guess ... can firefly target 2 diffrent targets in diffrent
		     raws and coloms?"

		He is right to doubt it, and the answer to his question settles it:
		NO, a Firefly cannot. weapons_base.lua and weapons_enemy.lua agree:

		    Range = RANGE_PROJECTILE
		    local target = GetProjectileEnd(p1,p2)
		    local damage = SpaceDamage(target, self.Damage)
		    ret:AddQueuedProjectile(damage, self.Projectile)

		and GetProjectileEnd walks ONE direction until it is blocked. One
		shot, one straight line, one damaged tile. So the message

		    2 tiles about to be hit: D2 where Cannon Mech stands, 4 damage
		    from 2 attackers: 3 from Alpha Firefly at C2, and 1 from
		    Firefly at F2, C5 where ProtoBomb

		cannot be right. It puts BOTH fireflies on D2 and leaves C5 with no
		attacker at all - while C2 is (6,5) and C5 is (3,5), the same line,
		so the Alpha Firefly can reach C5 perfectly well. Two fireflies,
		two marked tiles, one shot each: the Alpha Firefly is shooting C5
		and the plain Firefly is shooting D2. Which matters a great deal,
		because ProtoBomb has Health = 1 and the objective is "Defend the
		Bombs (2/2 undamaged)" - the mod was reporting 4 damage onto a mech
		that was taking 1, and saying nothing about 3 damage about to
		destroy a bomb.

		The cause was the old choice rule, one line of it:

		    if score > bestScore then best = t end

		- per Vek, greedily, in aim order, with ties going to whichever
		came first. The Alpha Firefly had two aims each covering one marked
		tile, and D2 happened to be first.

		It cannot be fixed by scoring a Vek better on its own, because the
		information that settles it is not local: C5 has no other possible
		attacker, so the Alpha Firefly must be the one shooting it. So the
		choice is made across the whole board - the combination of aims
		that leaves the fewest marked tiles unexplained wins. That is also
		the honest reading of what the game has drawn: the marks are real
		and every one of them has a cause.
	--]]
	local actors = {}
	--[[
		2.10.82: the eggs, which damage nothing and are still a threat.
		Kept beside the actors and handed back with them.
	--]]
	local hatching = {}

	--[[
		2.10.17: the two questions asked before "what could it hit".
		Both are the game's own answers; see cannotAttack and queuedIds.
	--]]
	local queued = queuedIds()
	if queued then
		local n = 0
		for _ in pairs(queued) do n = n + 1 end
		--[[
			2.11.80: "only those vek" - and then two of them are not.

			    "should the mod call the 2 robots veks?"

			He asked it twice, and his 17:02 log is where the word is:

			    17:02:48  the game has queued 3 attack(s); only those
			              vek are considered as sources
			    17:02:48  Mine-Bot at E1 has no attack queued, so it is
			              not a source of any mark
			    17:02:48  Mine-Bot at E3 has no attack queued, so it is
			              not a source of any mark

			The list being walked is hostilePawnIds - every pawn that
			is not one of his mechs - and that is deliberately wider
			than the vek, because a neutral can still be dangerous:
			the acid laser hazard is a neutral on TEAM_NONE and
			missing it once left a real mark reported as "source
			unknown". Wider list, wrong word.

			The word is the only thing wrong here, and only in the
			log: nothing spoken calls them vek, and the three readers
			that count them - the vek list, the attack-order watch and
			the badge reader - all ask Board:GetPawns(TEAM_ENEMY) and
			all said 3 or 4 on that board, never 5 or 6.
		--]]
		LOGF("ITB Board: the game has queued %d attack(s); only those "
			.. "units are considered as sources", n)
	else
		LOG("ITB Board: the queue cannot be read on this build, so every "
			.. "unit that is able to attack is considered")
	end

	pcall(function()
		for _, id in ipairs(hostilePawnIds()) do
			local pawn = Board:GetPawn(id)
			local def  = pawn and definition(pawn)
			if pawn and def and type(def.SkillList) == "table" then
				local name   = ITBBoard.pawnName(pawn)
				local origin = pawn:GetSpace()

				--[[
					The game first. When the queue can be read it is the
					whole answer, and cannotAttack is not consulted at
					all - a mod-kept status list must never overrule the
					game's own queue. Only when the queue cannot be read
					does the mod fall back to the two states it can be
					sure of.

					2.10.18: written as a flag rather than `goto`, which
					the game's Lua 5.1 does not have. See the note on the
					compile check in the harness: 2.10.17 shipped a goto,
					board.lua would not parse, and with it went deploy.lua
					and the whole board - "the board is not loaded so I
					can't play the game".
				--]]
				local skip = false
				if queued then
					if not queued[id] then
						LOGF("ITB Board: %s at %s has no attack queued, so it "
							.. "is not a source of any mark", name, label(origin))
						skip = true
					end
				else
					local why = ITBBoard.cannotAttack(pawn)
					if why then
						LOGF("ITB Board: %s at %s is %s, so it is not a source "
							.. "of any mark (the queue could not be read)",
							name, label(origin), why)
						skip = true
					end
				end

				if not skip then

				--[[
					Every aim that would land on at least one marked tile.
					The choice between them is made later, once every Vek
					has been asked.
				--]]
				local cands = {}

				for _, wid in ipairs(def.SkillList) do
					local skill = rawget(_G, wid)
					if type(skill) == "table" then
						local targets = {}
						local oldPawn = rawget(_G, "Pawn")
						_G.Pawn = pawn
						pcall(function()
							targets = extract_table(skill:GetTargetArea(origin))
						end)
						_G.Pawn = oldPawn

						for _, t in ipairs(targets or {}) do
							local hits = damageAt(pawn, skill, origin, t)
							if hits then
								local score = 0
								for key in pairs(hits) do
									if want[key] then score = score + 1 end
								end
								if score > 0 then
									cands[#cands + 1] =
										{ aim = t, hits = hits, score = score }
								end
							end
						end

						local sample = 0
						for _, t in ipairs(targets or {}) do
							local h = damageAt(pawn, skill, origin, t)
							if h then
								for key, d in pairs(h) do
									sample = sample + 1
									--[[
										2.10.3: remembered for the tiles
										nothing ends up claiming.
									--]]
									local list = couldHit[key]
									if list == nil then
										list = {}
										couldHit[key] = list
									end
									local already = false
									for _, c in ipairs(list) do
										if c.by == name and c.at == label(origin) then
											already = true break
										end
									end
									if not already then
										list[#list + 1] = { by = name,
											at = label(origin),
											damage = tonumber(d) or 0 }
									end
								end
							end
						end
						LOGF("ITB Board: %s at %s, weapon %s, %d aim points, "
							.. "%d damaged tiles across them",
							name, label(origin), tostring(wid), #(targets or {}), sample)
					end
				end

				--[[
					2.10.81: THE GAME KNOWS WHICH SHOT IT QUEUED. ASK IT.

					    "t tells me that hornat will attack g7 which is
					     the right target, i tells me it will hit g5
					     which is wrong why this diffrence ?"

					Because T asks the game and I works it out. His
					13:5x log, the same Hornet in the same second:

					    Hornet at G6, weapon HornetAtk1, 4 aim points
					    Hornet at G6 explains 1 marked tile(s),
					      aiming G5, damage lands on G5
					    G7 is marked and nothing claimed it; these
					      could reach it: Hornet at G6 for 1

					Four directions it COULD shoot, two of them landing
					on marked tiles, and the solver picked the wrong
					one - then reported the right one as unexplained in
					the very next line. T had it right all along
					because it reads Pawn:GetQueuedTarget, which is the
					shot the game has actually queued, not a shot it
					could make.

					So that call is asked here too, and when it answers
					the candidate list collapses to the one candidate
					that matches it. Nothing is weighed, because there
					is nothing to weigh: the game has already decided.

					The fit stays for the vek it cannot answer for -
					this install returns nothing for some of them,
					which is written up at the top of this file - and
					for them a weighed guess is still better than
					silence.
				--]]
				if #cands > 0 then
					local queued = nil
					pcall(function()
						local t = pawn:GetQueuedTarget()
						if isPoint(t) and t.x >= 0 then
							queued = t
						end
					end)

					if queued ~= nil then
						local only = nil
						for _, c in ipairs(cands) do
							if c.aim ~= nil and c.aim.x == queued.x
								and c.aim.y == queued.y then
								only = c break
							end
						end
						if only ~= nil then
							LOGF("ITB Board: %s at %s has queued its shot at "
								.. "%s, so that is the one, not the best of "
								.. "%d", name, label(origin), label(queued),
								#cands)
							cands = { only }
						else
							--[[
								2.11.29: AND WHEN IT IS NOT AMONG THEM, THE
								GAME STILL KNOWS. ASK IT AGAIN, PROPERLY.

								A pushed vek lands here every time. Its
								target has not moved and its square has, so
								the target is no longer one of the aim
								points the weapon offers from where it now
								stands - and "the fit stands" meant the
								mod's own guess was spoken while the game's
								answer sat one call away. See queuedShot.
							--]]
							local shot = queuedShot(pawn, want)
							if shot ~= nil then
								LOGF("ITB Board: %s at %s has queued its shot "
									.. "at %s, which is not among the %d aim "
									.. "point(s) it has from where it stands "
									.. "now - so %s is asked what that shot "
									.. "does from here, and it does %s",
									name, label(origin), label(queued), #cands,
									tostring(shot.skill),
									table.concat(shotWords(shot.hits), " and "))
								cands = { { aim = queued, hits = shot.hits,
								            score = shot.score } }
							else
								LOGF("ITB Board: %s at %s has queued its shot at "
									.. "%s, which is not among the %d aim point(s) "
									.. "worked out for it, and the game would not "
									.. "say what that shot does, so the fit stands",
									name, label(origin), label(queued), #cands)
							end
						end
					else
						--[[
							2.11.28: SAY WHEN THE ANSWER IS THE MOD'S, NOT
							THE GAME'S.

							    "after pushing it the mod gave me the new
							     beetle attack that he will attack my mech
							     on a2 so he changed the direction of his
							     attack and that was wrong"

							A pushed vek is exactly where this matters.
							The game recomputes a charge's direction from
							the target it has stored and the vek's NEW
							square - BeetleAtk1:GetSkillEffect begins

							    local direction = GetDirection(p2 - p1)

							- so a push really can change what a Beetle
							will hit, and the mod reporting a new target
							may be right. It may also be the solver
							choosing the wrong one of several directions
							the vek COULD charge in, which is the fault
							2.10.81 found and fixed by asking
							GetQueuedTarget.

							Those two cases looked identical in the log,
							because nothing was written when the game
							declined to answer. Now they do not: every
							aim point considered goes down beside the one
							chosen, so a disagreement can be settled by
							reading rather than by reasoning about what
							the game might have done.
						--]]
						local tried = {}
						for _, c in ipairs(cands) do
							tried[#tried + 1] = string.format("%s(score %d)",
								c.aim and label(c.aim) or "?",
								tonumber(c.score) or 0)
						end
						LOGF("ITB Board: %s at %s - the game would not say "
							.. "which shot it queued, so this is the mod's "
							.. "own best fit of %d: %s", name, label(origin),
							#cands, table.concat(tried, " "))
					end

					-- 2.10.53: the id travels with the actor, because the
					-- order a vek fires in is its id order and the
					-- threat list now has to sort by it.
					actors[#actors + 1] =
						{ name = name, at = label(origin), cands = cands,
						  id = id }
				else
					--[[
						2.10.82: AN EGG IS A THREAT THAT DAMAGES NOTHING.

						    "the web eggs were not webbing alternative
						     tiles so my mechs were able to move, is it
						     the normal behavior or there is a bug ?"

						Normal, and the game's own source says so
						outright - the webbing is commented out:

						    function WebeggHatch1:GetSkillEffect(p1,p2)
						      --[=[-- DO 1st turn..
						      for dir = DIR_START, DIR_END do
						        ret:AddGrapple(p1,p1+DIR_VECTORS[dir],
						                       "hold")
						      end--]=]
						      -- DO 2nd turn..
						      local damage = SpaceDamage(p1)
						      damage.sPawn = self.SpiderType
						      ret:AddQueuedDamage(damage)

						All it does now is hatch. His 15:18 log is the
						whole life of one: WebbEgg id 399 queued, the
						attack goes off, the egg is gone, and
						Spiderling id 415 is on the board.

						But that leaves the mod silent about it, because
						this branch is for a vek that damages nothing
						and an egg damages nothing. A vek appearing next
						turn is worth knowing about, and the skill names
						what it will be: SpiderType on the skill, sPawn
						on the queued damage.
					--]]
					local into = nil
					pcall(function()
						local sk = rawget(_G, tostring(wid))
						if type(sk) == "table" then
							into = sk.SpiderType or sk.sPawn
						end
					end)

					if type(into) == "string" and into ~= "" then
						local pretty = into
						pcall(function()
							local def = rawget(_G, into)
							local n = (type(def) == "table") and def.Name or nil
							if type(n) == "string" and n ~= "" then
								pretty = ITBScreenText.raw(n) or n
							end
						end)
						hatching[#hatching + 1] =
							{ at = label(origin), name = name, into = pretty }
						LOGF("ITB Board: %s at %s damages nothing - it "
							.. "hatches into %s", name, label(origin), pretty)
					else
						LOGF("ITB Board: %s at %s explains none of the marked tiles",
							name, label(origin))
					end
				end
				end   -- if not skip
			end
		end
	end)

	--[[
		THE CHOICE, MADE ONCE, ACROSS THE BOARD.

		Each Vek fires one shot, so each picks one of its candidate aims
		(or, if the game has drawn a mark the mod cannot account for, none
		at all). The combination that covers the most DISTINCT marked tiles
		wins; where two combinations cover the same tiles, more damage
		accounted for wins, because an unexplained hit is the dangerous
		kind of error.

		Vek with one candidate have nothing to decide and are taken as
		they are. Only the genuinely ambiguous ones are searched, with a
		hard cap on the work so a crowded board cannot stall a turn - past
		the cap it falls back to the old aim-order choice, which is no
		worse than what was there before.
	--]]
	local forced, open = {}, {}
	for _, a in ipairs(actors) do
		if #a.cands == 1 then forced[#forced + 1] = a
		else open[#open + 1] = a end
	end

	local function coverOf(chosen)
		local seen, tiles, dmg = {}, 0, 0
		for _, c in ipairs(chosen) do
			for key, d in pairs(c.pick.hits) do
				if want[key] then
					dmg = dmg + (tonumber(d) or 0)
					if not seen[key] then seen[key] = true; tiles = tiles + 1 end
				end
			end
		end
		return tiles, dmg, seen
	end

	local baseChosen = {}
	for _, a in ipairs(forced) do
		baseChosen[#baseChosen + 1] = { actor = a, pick = a.cands[1] }
	end

	local bestChoice, bestTiles, bestDmg = nil, -1, -1
	local budget = 20000

	local function search(i, chosen)
		if budget <= 0 then return end
		budget = budget - 1

		if i > #open then
			local tiles, dmg = coverOf(chosen)
			if tiles > bestTiles or (tiles == bestTiles and dmg > bestDmg) then
				bestTiles, bestDmg = tiles, dmg
				bestChoice = {}
				for n, c in ipairs(chosen) do bestChoice[n] = c end
			end
			return
		end

		local a = open[i]
		for _, cand in ipairs(a.cands) do
			chosen[#chosen + 1] = { actor = a, pick = cand }
			search(i + 1, chosen)
			chosen[#chosen] = nil
		end
	end

	if #open == 0 then
		bestChoice = baseChosen
		bestTiles, bestDmg = coverOf(baseChosen)
	else
		local copy = {}
		for n, c in ipairs(baseChosen) do copy[n] = c end
		search(1, copy)

		if bestChoice == nil then
			--[[
				Out of budget before a single complete combination. Take
				each Vek's first candidate - the 2.10.3 behaviour.
			--]]
			LOG("ITB Board: too many possible attack combinations to "
				.. "compare, falling back to aim order")
			bestChoice = baseChosen
			for _, a in ipairs(open) do
				bestChoice[#bestChoice + 1] = { actor = a, pick = a.cands[1] }
			end
			bestTiles, bestDmg = coverOf(bestChoice)
		elseif #open > 0 then
			LOGF("ITB Board: %d vek had more than one possible shot; the "
				.. "combination chosen covers %d of %d marked tile(s)",
				#open, bestTiles, #marked)
		end
	end

	for _, c in ipairs(bestChoice or {}) do
		local a, pick = c.actor, c.pick

		--[[
			2.10.3: WHERE THE SHOT LANDS, NOT WHERE IT IS AIMED.

			These are the same tile for a melee Vek and different for a
			projectile one, and his log is the case in point:

			    Firefly at F2 explains 1 marked tile(s), aiming E2
			    6,4 is hit by 2 attackers, 4 damage in total

			6,4 is D2, not E2. weapons_enemy.lua says why - FireflyAtk1 is
			Range = RANGE_PROJECTILE and does

			    local target = GetProjectileEnd(p1,p2)
			    damage = SpaceDamage(target, self.Damage)

			so the goo flies from F2 towards E2, finds E2 empty, carries on
			and lands on the mech standing at D2. The aim point is a
			DIRECTION; the damage is at the end of the flight. Logging the
			aim point alone made the Firefly look like it was shooting a
			different tile from the one it hits.
		--]]
		local lands = {}
		for key in pairs(pick.hits) do
			if want[key] then
				local lx, ly = key:match("^(%-?%d+),(%-?%d+)$")
				if lx then
					lands[#lands + 1] = label(Point(tonumber(lx), tonumber(ly)))
				end
			end
		end
		LOGF("ITB Board: %s at %s explains %d marked tile(s), "
			.. "aiming %s, damage lands on %s",
			a.name, a.at, pick.score, label(pick.aim),
			table.concat(lands, " and "))

		for key, d in pairs(pick.hits) do
			if want[key] then
				--[[
					Added to the tile, never substituted for what is
					already there. Two Vek on one tile is two entries and
					one total.
				--]]
				local e = out[key]
				if e == nil then
					e = { hits = {}, damage = 0 }
					out[key] = e
				end
				e.hits[#e.hits + 1] =
					{ by = a.name, at = a.at, damage = d, id = a.id }
				e.damage = e.damage + (tonumber(d) or 0)

				--[[
					by/at still name the first attacker, so anything
					reading this map the old way keeps working rather than
					breaking silently.
				--]]
				if e.by == nil then
					e.by, e.at = a.name, a.at
					e.id = a.id
				end

				if #e.hits > 1 then
					LOGF("ITB Board: %s is hit by %d attackers, "
						.. "%d damage in total",
						key, #e.hits, e.damage)
				end
			end
		end
	end

	--[[
		2.10.3: THE TILE NOBODY CLAIMED.

		    "why there is threat which has no source?"

		His 22:49 and 14:56 sweeps both say "3 targeted" and then account
		for only two tiles: the Alpha Firefly and the Firefly both land on
		D2, and the Scorpion lands on E4. Three Vek, three explanations,
		two distinct tiles - so one marked tile was explained by nothing,
		and the spoken line fell through to "source unknown".

		Why it happens: the game's own attack queue is unreadable on this
		install (Pawn:GetQueued and GetQueuedTarget both come back empty),
		so the mod cannot ask which way a Vek is shooting and has to work
		it out from the damage maths - picking, per Vek, the one aim
		covering the most marked tiles. Where several aims each cover one
		marked tile, that choice is a coin toss, and a wrong toss leaves a
		real threat with no name on it.

		It cannot be made certain while the queue stays shut. What it CAN
		do is stop being silent about it: name the tile, and name the units
		whose weapons actually reach it, from the same damage maths rather
		than from a range check. That is what couldHit holds.
	--]]
	for _, p in ipairs(marked) do
		local key = p.x .. "," .. p.y
		if out[key] == nil then
			local who = couldHit[key] or {}
			local bits = {}
			for _, c in ipairs(who) do
				bits[#bits + 1] = string.format("%s at %s for %d",
					c.by, c.at, c.damage)
			end
			if #bits > 0 then
				LOGF("ITB Board: %s is marked and nothing claimed it; "
					.. "these could reach it: %s", label(p),
					table.concat(bits, ", "))
				--[[
					Reported as possibility, never as fact. The game has
					already decided; the mod simply cannot read it.
				--]]
				out[key] = { hits = {}, damage = 0, maybe = who }
			else
				--[[
					2.10.45: AND THEN ASK THE BOARD WHY, INSTEAD OF
					STOPPING AT "NOT A VEK ATTACK".

					    "in this last mission the boss beetle tile is
					     going to be attacked but I have no source for
					     this attack"

					His 14:49 log, on the Beetle Leader's own tile:

					    marked tiles are F4, F2, D5
					    BeetleBoss boss at F2 explains 1 marked tile(s),
					      aiming F3, damage lands on F4
					    Hornet at C5 explains 1 marked tile(s), aiming
					      D5, damage lands on D5
					    F2 is marked and NO vek weapon reaches it at
					      all - not a vek attack
					    turn phases this board will run - Enemy Actions
					      -> Enemies Emerge

					Both queued attacks were accounted for, and F2 - the
					tile the Beetle Leader is standing on - was left
					over. "Not a vek attack" is true and useless: it
					tells him what the mark is NOT.

					The board knows more than that about its own tiles,
					and every question below is one the game answers
					directly. A vek emerging under a unit is the usual
					answer on a turn that runs an Enemies Emerge phase,
					and it matters: the thing standing there takes the
					damage instead, which is how a mech blocks a spawn.
				--]]
				local why = {}
				local function ask(fn, said)
					pcall(function()
						if cap(Board, "Board", fn) and Board[fn](Board, p) then
							why[#why + 1] = said
						end
					end)
				end
				ask("IsSpawning", "a vek is emerging here")
				ask("IsFire",     "this tile is on fire")
				ask("IsAcid",     "there is acid here")
				ask("IsSmoke",    "this tile is in smoke")

				if #why > 0 then
					LOGF("ITB Board: %s is marked and no vek weapon "
						.. "reaches it - the board says %s", label(p),
						table.concat(why, ", "))
					out[key] = { hits = {}, damage = 0, reason =
						table.concat(why, ", ") }
				else
					LOGF("ITB Board: %s is marked and NO vek weapon reaches "
						.. "it at all - not a vek attack, and the board "
						.. "reports nothing on the tile either", label(p))
				end
			end
		end
	end

	--[[
		2.10.82: the eggs ride along, on their own key so that nothing
		reading the tile map can mistake one for a marked tile.
	--]]
	out.hatching = (#hatching > 0) and hatching or nil
	return out
end
ITBBoard.explainMarks = explainMarks

-- Kept for callers that only want "could this unit reach here".
local function whoCanHit(p)
	local out = {}
	pcall(function()
		for _, id in ipairs(extract_table(Board:GetPawns(TEAM_ENEMY))) do
			local pawn = Board:GetPawn(id)
			if pawn then
				local reach = weaponReach(pawn)
				if reach[p.x .. "," .. p.y] then
					-- Through the table, because pawnName is declared
					-- further down this file and is only an upvalue there.
					out[#out + 1] = {
						pawn = pawn,
						name = ITBBoard.pawnName(pawn),
						at   = label(pawn:GetSpace()),
					}
				end
			end
		end
	end)
	return out
end
ITBBoard.whoCanHit = whoCanHit

--[[
	Maximum health without memedit. The pawn's savedata table carries
	max_health (confirmed in the SquadData dump); the pawn definition
	table carries Health as a fallback.
--]]
local function maxHealth(pawn)
	local ok, t = pcall(function() return pawn:GetPawnTable() end)
	if ok and type(t) == "table" and tonumber(t.max_health) then
		return tonumber(t.max_health)
	end

	local ok2, def = pcall(function() return rawget(_G, pawn:GetType()) end)
	if ok2 and type(def) == "table" and tonumber(def.Health) then
		return tonumber(def.Health)
	end

	return nil
end

--[[
	A Psion's aura.

	A Psion never attacks: it stands there giving every other Vek on the
	board a passive bonus, and killing it takes the bonus away. That is
	often the whole turn, and the mod said nothing about it - the 1.43.0
	session had a Soldier Psion at F6 and heard only its name and health.

	The lookup was keyed on "Jelly_Health1" while the board reports
	"Jelly_Health". The digit belongs to the enemy-list variants
	(ITB-Easy-Edit alter.lua 76-83 names Jelly_Armor1 "Shell Psion",
	Jelly_Health1 "Soldier Psion", and so on); Pawn:GetType() returns the
	base. So the type is stripped of trailing digits and several id
	shapes are tried, with every attempt logged - if a Psion ever comes
	back unexplained, the log names the ids that failed instead of
	leaving another silent gap.

	Whatever the lookup finds, the certain part is always said: this
	thing buffs every other Vek and dies to remove the buff. The game
	states that itself in Tutorial_Jelly_Text.
--]]
local PSIONS = {
	Jelly_Armor = true, Jelly_Health = true, Jelly_Regen = true,
	Jelly_Explode = true, Jelly_Lava = true, Jelly_Spider = true,
	Jelly_Fire = true, Jelly_Boost = true, Jelly_Necro = true,
}

local function auraOf(pawn)
	local okType, ptype = pcall(function() return tostring(pawn:GetType()) end)
	if not okType then return nil end

	local base = ptype:gsub("%d+$", "")
	if not PSIONS[base] then return nil end

	local bits = {}

	-- Its proper name, which the game draws when the Psion is hovered.
	-- What this particular Psion grants, in the game's own words.
	local tried = {}
	local what = nil
	for _, id in ipairs({ base .. "_Tooltip_Description",
	                      base .. "1_Tooltip_Description",
	                      base .. "_Description",
	                      base .. "1_Description" }) do
		tried[#tried + 1] = id
		if what == nil then what = skillText(id) end
	end

	if what then
		bits[#bits + 1] = (what:gsub("[%.%s]+$", ""))
	else
		LOGF("ITB Board: no aura text for %s; tried %s", ptype,
			table.concat(tried, ", "))
	end

	-- Always true, and the part that decides the turn.
	bits[#bits + 1] = "a Psion: every other vek gets a bonus while it lives, "
		.. "killing it removes the bonus"

	return table.concat(bits, ", ")
end

local function healthPhrase(pawn)
	local hp  = pawnGet(pawn, "GetHealth")
	local max = maxHealth(pawn)

	if hp == nil then return "health unknown" end
	if max then return string.format("%d of %d", hp, max) end
	return string.format("health %d", hp)
end

-- ------------------------------------------------------------- terrain

local TERRAIN_WORDS = nil
local function terrainWord(v)
	if TERRAIN_WORDS == nil then
		TERRAIN_WORDS = {}
		local list = {
			{ "TERRAIN_ROAD",     "ground"    },
			{ "TERRAIN_SAND",     "sand"      },
			{ "TERRAIN_WATER",    "water"     },
			{ "TERRAIN_MOUNTAIN", "mountain"  },
			{ "TERRAIN_FOREST",   "forest"    },
			{ "TERRAIN_BUILDING", "building"  },
			{ "TERRAIN_ICE",      "ice"       },
			{ "TERRAIN_HOLE",     "hole"      },
			{ "TERRAIN_ACID",     "acid pool" },
			{ "TERRAIN_LAVA",     "lava"      },
			{ "TERRAIN_RUBBLE",   "rubble"    },
			--[[
				2.12.2: the twelfth, which the sweep found.

				His 11:11 log, the first run with the sweep in it:

				    the game's terrain ids: TERRAIN_ACID=12 (acid pool)
				    TERRAIN_BUILDING=1 (building) TERRAIN_FIRE=11 (no
				    word for it) TERRAIN_FOREST=6 (forest) ...

				Eleven names for twelve ids, and TERRAIN_FIRE was the
				one without. That mattered from 2.12.0, where an id
				with no name is treated as "no change": a weapon
				setting a tile to fire ground would have been silent
				about it rather than wrong about it.

				"Fire tile" rather than "fire", from the game's own
				words for it - text_tooltips.lua:3 is fire = {"Fire
				Tile", "Lights units on Fire."} - because the preview
				already says "fire at E3" for iFire, and the ground
				becoming fire is not the same thing.
			--]]
			{ "TERRAIN_FIRE",     "fire tile" },
		}
		for _, e in ipairs(list) do
			local n = _G[e[1]]
			if type(n) == "number" then TERRAIN_WORDS[n] = e[2] end
		end

		--[[
			2.11.99: AND WHAT THE GAME ACTUALLY HAS, WRITTEN DOWN ONCE.

			    "what it means when saying: ... turns F4, F4, G4, G4 to
			     terrain 10"

			"terrain 10" is this function's last resort: id 10 is not in
			the table above. The eleven names are read out of _G, and the
			values live in the engine, not in any Lua file, so there is
			no way to tell from the source whether 10 is a name missing
			from this list or a name on it that the game does not define.

			One clue says it is the acid pool. The game itself writes
			that id as a bare number rather than a constant -
			missions/acid/mission_disposal.lua line 102:

			    acid.iTerrain = Board:IsTerrain(acid.loc,
			        TERRAIN_MOUNTAIN) and TERRAIN_ROAD or 10

			which is what a developer writes when there is no named
			constant to write. But a clue is not a fact, and naming a
			terrain wrongly is worse than not naming it, so nothing is
			assumed here.

			Instead every TERRAIN_ global the game defines is logged with
			its value, found by sweeping _G rather than by asking for
			names I already know - so a name missing from the list above
			shows up as well. One run of the game settles it.
		--]]
		local seen = {}
		for k, n in pairs(_G) do
			if type(k) == "string" and type(n) == "number"
				and k:find("^TERRAIN_") then
				seen[#seen + 1] = string.format("%s=%d (%s)", k, n,
					TERRAIN_WORDS[n] or "no word for it")
			end
		end
		table.sort(seen)
		LOGF("ITB Board: the game's terrain ids: %s",
			#seen > 0 and table.concat(seen, " ")
				or "none - no TERRAIN_ global is defined")
	end
	--[[ Said as a number, and said as unknown, so it is never mistaken
	     for a terrain the mod understands. --]]
	return TERRAIN_WORDS[v]
		or ("an unnamed terrain, id " .. tostring(v))
end

--[[
	2.12.0: THE NAME, OR NOTHING - FOR CALLERS THAT MUST NOT GUESS.

	    "this last message I sent was a weapon from a science mech which
	     will transport its place with the vek and the target said
	     nothing about that"

	He was aiming the Teleporter, and the mod told him it would turn four
	tiles to "terrain 10". The game's own source says the Teleporter
	changes no terrain whatsoever - weapons_science.lua:248:

	    function Science_Swap:GetSkillEffect(p1, p2)
	        local ret = SkillEffect()
	        local delay = Board:IsPawnSpace(p2) and 0 or FULL_DELAY
	        ret:AddTeleport(p1, p2, delay)
	        if delay ~= FULL_DELAY then
	            ret:AddTeleport(p2, p1, FULL_DELAY) end
	        return ret
	    end

	Not one iTerrain is written. Yet every SpaceDamage in that effect
	list came back with iTerrain = 10, which can only mean one thing:
	10 is what the field holds when a weapon leaves the terrain alone.
	It is the default, not a terrain.

	That also settles the acid clue from the other direction, and against
	me: mission_disposal.lua:102 reads

	    acid.iTerrain = Board:IsTerrain(acid.loc, TERRAIN_MOUNTAIN)
	        and TERRAIN_ROAD or 10

	which under this meaning is "flatten a mountain to road, otherwise
	leave the ground as it is" - exactly right for an acid barrel, and
	nothing to do with acid pools.

	So a caller that must not invent a terrain asks this instead, and
	gets nil for an id the game never named. Unknown is treated as no
	change, which is what the evidence says it is.
--]]
function ITBBoard.terrainName(v)
	if type(v) ~= "number" then return nil end
	-- Builds the table and logs the sweep on first use.
	terrainWord(v)
	return TERRAIN_WORDS[v]
end

--[[
	2.12.1: naming a pawn TYPE, and an item, for the aim preview.

	A SpaceDamage can put a unit on the board or leave an item there, and
	both are named by a string the game resolves elsewhere.

	sPawn is a pawn type - "Wall" (weapons_support.lua:638), "RockThrown"
	(weapons_ranged.lua:143) - and Pawn_Texts is where its words are:
	text_pawns.lua:74 is Wall = "Boulder". skillText goes through
	GetText, which falls through to that table, which is the same route
	the Mine-Bot naming fix took in 2.11.78.

	sItem is an item id - "Freeze_Mine" (weapons_snow.lua:178). items.lua
	gives each one a Tooltip key and TILE_TOOLTIPS holds the words
	against it: text_tooltips.lua:39 is freeze_mine = {"Freeze Mine",
	"Any unit that stops on this space will be Frozen."}. The first of
	the pair is the name; the second is the explanation, which is not
	wanted mid-sentence.

	Both return nil rather than inventing anything, and the caller falls
	back to the raw id so an unnamed one is audible instead of silent.
--]]
function ITBBoard.typeName(ptype)
	if type(ptype) ~= "string" or ptype == "" then return nil end
	return skillText(ptype)
end

function ITBBoard.itemName(id)
	if type(id) ~= "string" or id == "" then return nil end

	local item = rawget(_G, id)
	local tip = (type(item) == "table") and item.Tooltip or nil
	if type(tip) == "string" and tip ~= "" then
		local tips = rawget(_G, "TILE_TOOLTIPS")
		if type(tips) == "table" and type(tips[tip]) == "table"
			and type(tips[tip][1]) == "string" and tips[tip][1] ~= "" then
			return tips[tip][1]
		end
		local t = skillText(tip)
		if t ~= nil then return t end
		LOGF("ITB Board: item %s declares tooltip %s, which has no words "
			.. "in TILE_TOOLTIPS", id, tip)
	end
	return skillText(id)
end

--[[
	2.11.33: A TILE THAT HAS ALREADY BEEN HIT, NAMED ON THE ARROWS.

	    "can you when I move with arrow keys if a mountan or simulare
	     tiles if it's hit already says cracked mountain or whatever the
	     game uses instead of mountain? now clicking i will tell me but
	     I want while moveing with arrow keys directly"

	2.11.27 taught the mod to tell the two apart - Board:IsDamaged, the
	predicate the mod loader's own skills.lua uses while healing
	"damaged ice/mountains" - but only i was asking. Walking the board
	is when it matters: whether that mountain still blocks the shot
	after one hit decides the turn.

	The word is the game's, not the mod's. text_tooltips.lua:

	    mountain         = { "Mountain Tile", "Damage twice to destroy." }
	    damaged_mountain = { "Damaged Mountain", "One hit will destroy it." }
	    ice              = { "Ice Tile", "Must be hit twice." }
	    damaged_ice      = { "Damaged Ice Tile", "One hit will destroy it." }

	The ids are the two tileTips already picks for this state, so the
	two readers cannot drift apart: anything i calls damaged, the
	arrows call damaged, in the same words.

	Returns nil when the tile is whole, or the game has no word.
--]]
local function damagedWord(p)
	if boardIs("IsDamaged", p) ~= true then return nil end

	local t = boardGet("GetTerrain", p)
	local id = nil
	if t == rawget(_G, "TERRAIN_ICE") then id = "damaged_ice"
	elseif t == rawget(_G, "TERRAIN_MOUNTAIN") then id = "damaged_mountain" end
	if id == nil then return nil end

	local tips = rawget(_G, "TILE_TOOLTIPS")
	local e = (type(tips) == "table") and tips[id] or nil
	local title = (type(e) == "table") and e[1] or nil
	if type(title) == "string" and title ~= "" then return title end
	return (id == "damaged_ice") and "damaged ice" or "damaged mountain"
end
ITBBoard.damagedWord = damagedWord

--[[
	2.10.56: SAND IS NOT PLAIN GROUND.

	    "finally sand tiles are not read as sand while moving in the
	     board"

	It was in this list, so the arrows skipped it exactly as they skip
	a road. But the game does not treat it as nothing, and says so in
	its own tooltip:

	    sand = { "Sand Tile", "If damaged, turns into Smoke. Units in
	              Smoke cannot attack or repair." }

	A tile that turns into smoke when hit is a tile worth knowing about
	before standing on it, so only the road stays silent.
--]]
local function isPlainGround(v)
	return v == TERRAIN_ROAD
end

--[[
	A readable name for ground artwork: "ground_grass.png" is grass.
--]]
function ITBBoard.tileWord(path)
	local name = tostring(path):gsub("%.png$", ""):gsub("^.*/", "")
	name = name:gsub("^ground_", ""):gsub("_", " ")
	if name == "" then return "special ground" end
	return name
end


-- --------------------------------------------------------- pawn naming

local function pawnName(pawn)
	if pawn == nil then return "nothing" end

	if pawnIs(pawn, "IsMech") then
		local n = pawnGet(pawn, "GetMechName")
		if n ~= nil and n ~= "" then return tostring(n) end
	end

	local okType, ptype = pcall(function() return tostring(pawn:GetType()) end)
	if not okType then return "unknown unit" end

	local base = ptype:gsub("%d+$", "")

	--[[
		The unit's proper name, when it has one.

		The type is not always the name. A Soldier Psion reports its type
		as "Jelly_Health", which is what the 1.43.0 session heard, and
		the readable name lives in the definition's Name field - a text
		id the game resolves. Falling back to the bare type only when
		nothing resolves keeps every unit named the way the game names
		it. The enemy-list variants carry the names, so "Jelly_Health1"
		is tried as well as "Jelly_Health".
	--]]
	local def = rawget(_G, ptype) or rawget(_G, base .. "1") or rawget(_G, base)
	local pretty = nil
	if type(def) == "table" and def.Name ~= nil then
		pretty = skillText(tostring(def.Name))
	end
	if pretty == nil then
		local alt = rawget(_G, base .. "1")
		if type(alt) == "table" and alt.Name ~= nil then
			pretty = skillText(tostring(alt.Name))
		end
	end

	--[[
		2.11.78: THE GAME'S OWN NAME FOR THE UNIT, FOR EVERY UNIT.

		Only four pawn definitions in the whole game carry a Name
		field. Every other unit was therefore named by `base` - the
		type with its trailing digit stripped - and that only LOOKED
		right because for the common Vek the type happens to match the
		name: Scorpion1 is "Scorpion", Beetle2 is "Alpha Beetle".

		It is not right anywhere else, and his 16:20 log caught it:

		    16:20:28  the game selected pawn 34 - Snowmine selected,
		              D3, health 1
		    16:20:29  new text burst of 1 strings: Mine-Bot

		The mod said "Snowmine", the game said "Mine-Bot", one second
		apart, about the same pawn - and he asked what the difference
		was. There is none; the mod was reading the code name.

		The game keeps the real names in one table, Pawn_Texts in
		text_pawns.lua, keyed by the exact type, and GetText falls
		through to it (text.lua:1258). So ask the game for the type
		itself. That is one rule for every unit there is:

		    Snowmine1    "Mine-Bot"       (was "Snowmine")
		    Snowmine2    "Mine-Mech"      (was "Alpha Snowmine")
		    Snowtank1    "Cannon-Bot"     (was "Snowtank")
		    BeetleBoss   "Beetle Leader"  (was "BeetleBoss boss")
		    Wall         "Boulder"        (was "Wall")
		    Dam_Pawn     "Old Earth Dam"  (was "Dam_Pawn")
		    GlowingScorpion "Volatile Vek" (was "GlowingScorpion")

		The table's names already carry the tier - "Alpha Scorpion",
		"Mine-Mech" - so a name that came from the game is used exactly
		as the game wrote it and the Tier decoration below is skipped.
		Nothing is invented and nothing is translated: if the game has
		no name for the type, the old fallback stands untouched.

		skillText goes through ITBScreenText.raw, which mutes the
		recorder, so asking does not make the mod think the name was
		just drawn on screen.
	--]]
	local fromGame = nil
	if pretty == nil then
		fromGame = skillText(ptype)
		if fromGame ~= nil and fromGame:match("^%[.*%]$") then fromGame = nil end
		if fromGame ~= nil then return fromGame end
	end

	local shown = pretty or base

	if type(def) == "table" and def.Tier ~= nil then
		if rawget(_G, "TIER_ALPHA") and def.Tier == TIER_ALPHA then
			return "Alpha " .. shown
		end
		if rawget(_G, "TIER_BOSS") and def.Tier == TIER_BOSS then
			return shown .. " boss"
		end
	end

	return shown
end
ITBBoard.pawnName = pawnName

--[[
	2.10.51: brief says the same statuses in fewer words.

	    "now I want you while moving to a mech or a vek to say if he has
	     a status in addition to the health: combat mech 2/3 on fire as
	     an example"

	The statuses were already worked out here, and already said on I.
	What kept them off the arrows was length: two of them are written as
	a short explanation rather than a word, which is right when he has
	asked to be told everything and wrong on every step across a board.

	So the same list answers both, and the two long ones have a short
	form. Nothing is dropped - webbed is still webbed - only the clause
	after it waits for I.
--]]
local SHORT_STATUS = {
	["webbed, cannot move"] = "webbed",
	["in the water, cannot attack or repair until it moves out"] = "submerged",
}

local function statusWords(pawn, brief)
	local s = {}
	if pawnIs(pawn, "IsFire")     then s[#s + 1] = "on fire"  end
	if pawnIs(pawn, "IsAcid")     then s[#s + 1] = "acid"     end
	if pawnIs(pawn, "IsFrozen")   then s[#s + 1] = "frozen"   end
	if pawnIs(pawn, "IsShield")   then s[#s + 1] = "shielded" end
	if pawnIs(pawn, "IsBoosted")  then s[#s + 1] = "boosted"  end
	if pawnIs(pawn, "IsGuarding") then s[#s + 1] = "guarding" end
	-- The game calls this webbed, and says what it costs: a webbed unit
	-- cannot move but can still attack.
	if pawnIs(pawn, "IsGrappled") then s[#s + 1] = "webbed, cannot move" end

	--[[
		Submerged is the mirror of webbed: it can move but cannot fire.

		There is no IsSubmerged to ask, so it is worked out the way the
		game does - a unit that is not flying and is standing on water.
		Saying it here means a mech that has waded in announces WHY its
		weapons will not arm, instead of the refusal arriving later with
		no explanation.
	--]]
	if not pawnIs(pawn, "IsFlying") then
		local okp, sp = pcall(function() return pawn:GetSpace() end)
		if okp and boardGet("GetTerrain", sp) == TERRAIN_WATER then
			s[#s + 1] = "in the water, cannot attack or repair until it moves out"
		end
	end

	if brief then
		for i = 1, #s do s[i] = SHORT_STATUS[s[i]] or s[i] end
	end
	return s
end
ITBBoard.statusWords = statusWords

local function hazardWords(p)
	local h = {}
	if boardIs("IsFire", p)     then h[#h + 1] = "fire"         end
	if boardIs("IsSmoke", p)    then h[#h + 1] = "smoke"        end
	if boardIs("IsAcid", p)     then h[#h + 1] = "acid"         end
	if boardIs("IsFrozen", p)   then h[#h + 1] = "frozen"       end
	if boardIs("IsPod", p)      then h[#h + 1] = "time pod"     end
	--[[
		A shield on the tile.

		Board:IsShield comes from the memedit extension, which was off
		until the 1.41.0 session; with it off this call always answered
		false and shields were invisible to the mod. That is why the
		"Defensive Shields Active!" mission read as an empty promise -
		three buildings on that board were shielded and nothing said so.

		Worth announcing wherever a tile is read: a shielded building
		survives the next hit, which changes which buildings are worth
		defending and which can be left.
	--]]
	if boardIs("IsShield", p)   then h[#h + 1] = "shielded, the next hit is blocked" end
	if boardIs("IsSpawning", p) then h[#h + 1] = "vek emerging" end

	--[[
		1.99.0: THE TILE IS ABOUT TO BE HIT - the word that was missing.

		A mech was moved onto a laser tile and destroyed in the same
		second, with nothing said before or after (12 October):

			22:08:44  move asked for Artillery Mech, IsActive true
			22:08:44  FireWeapon(3,5) index 0 on pawn 2
			22:08:44  ITB MechWatch: Artillery Mech destroyed

		The mod had every hazard word except the one that mattered,
		because it was asking the wrong question. The game's own AI shows
		which question is which (global.lua, ScorePositioning):

			if Board:IsTargeted(point) then return pawn:GetDangerScore() end
			...
			if Board:IsDangerous(point) then return -10 end
				--generic danger marked custom in missions

		So IsTargeted is "a queued attack will land here" - every vek
		shot, and the laser hazard too - while IsDangerous is only for a
		mission's own custom marks. The mod asked IsDangerous in one
		place and never asked IsTargeted anywhere, which left every
		queued attack in the game unspoken on the tile it was aimed at.

		IsDangerousItem is the mine the game hides under a tile; the AI
		weighs it in the same list.
	--]]
	if boardIs("IsTargeted", p) == true then
		h[#h + 1] = "about to be attacked"
	end
	if boardIs("IsDangerous", p) == true then
		h[#h + 1] = "marked dangerous by the mission"
	end
	if boardIs("IsDangerousItem", p) == true then
		h[#h + 1] = "a mine is buried here"
	end
	-- Not just "cracked": it collapses into a chasm, and whatever is
	-- standing on it falls in. The sand island is full of them.
	if boardIs("IsCracked", p)  then h[#h + 1] = "cracked, collapses into a chasm" end
	return h
end

-- ---------------------------------------------------------- tile reading

--[[
	2.10.49: CONVEYOR BELTS AND TELEPORT PADS, SAID WITH WHAT THEY DO.

	    "in the industry island there are conveyor belts and teleports,
	     conveyor belt should move you to another tile, but the mod
	     doesn't specify the direction. and 2 teleports are paired by
	     their color so if there are 4 teleport each 2 are paired and
	     the mod doesn't specify which teleport pairs which"

	THE BELT'S DIRECTION IS WRITTEN ON THE TILE BY THE GAME ITSELF.
	Env_Belt:MarkBoard, in missions/acid/mission_belt.lua:

	    Board:SetCustomTile(v, "conveyor"..self.BeltsDir[i]..".png")
	    Board:MarkSpaceDesc(v, "belt")
	    Board:SetTerrainIcon(v, "arrow_"..self.BeltsDir[i])

	So the direction is in the custom tile's own file name, and
	GetCustomTile is already read on this board - his logs carry
	ground_rail.png, ground_grass.png, snow.png and supervolcano_R.png
	back from it, so the call works on this install.

	The number is a game direction, and this file does NOT translate it
	itself. weapons.lua worked that out in 1.48.0 and got it wrong the
	first time: DIR_UP is y minus one, and y is the COLUMN axis running
	backwards, so "up" actually moves a unit one column toward H. Its
	pushWord reads the game's own DIR_VECTORS instead of trusting the
	numbers, and is reused here rather than copied.

	THE PADS ARE PAIRED BY A LETTER, and the game's own tooltips say so:

	    tele_A = {"Teleporter Pad", "If another unit uses the RED
	              teleport pad, this unit will swap locations with it."}
	    tele_B = {"Teleporter Pad", "If another unit uses the BLUE
	              teleport pad, this unit will swap locations with it."}

	and mission_teleport.lua builds exactly two pairs:

	    for i = 1, 2 do
	        local start  = random_removal(teleports)
	        local finish = random_removal(teleports)
	        Board:AddTeleport(start, finish)
	    end

	Four pads, two pairs - which is the arrangement he describes. What
	is NOT yet known is which call on this install hands back a pad's
	letter. AddTeleport is the engine's, and no log of this project has
	ever been taken on that mission, so there is nothing to read back.

	So the pads are probed rather than assumed: every getter that could
	plausibly answer is tried once per mission and what each one returns
	is written to the log. A pad is named only when something actually
	answers. Until then the mod says a teleport pad is here and that it
	cannot yet tell which one it is paired with - which is the truth,
	and better than a colour invented to fill the sentence.
--]]
--[[
	2.10.71: GetCustomTile was missing from this list, and it is the
	one call on it that the conveyor reader already uses successfully.
	Probing every teleport call the install does NOT have while
	leaving out the one it does is a list of my guesses, not a probe.
--]]
local TILE_PROBES = {
	"GetCustomTile",
	"GetTerrainIcon", "GetMarkSpaceDesc", "GetSpaceDesc",
	"GetTeleportTarget", "GetTeleport", "IsTeleporter",
}
local probedTiles = false

local function probeTile(p)
	if probedTiles then return end
	probedTiles = true
	local bits = {}
	for _, fn in ipairs(TILE_PROBES) do
		local answer = "not on this install"
		if cap(Board, "Board", fn) then
			local ok, v = pcall(function() return Board[fn](Board, p) end)
			answer = ok and ("= " .. tostring(v)) or "errored"
		end
		bits[#bits + 1] = fn .. " " .. answer
	end
	LOGF("ITB Board: special-tile probe at %s - %s", label(p),
		table.concat(bits, " | "))
end

-- "conveyor1.png" -> 1, or nil for anything else.
local function beltDir(p)
	local custom = boardGet("GetCustomTile", p)
	if type(custom) ~= "string" then return nil end
	local d = custom:match("^conveyor(%d+)%.png$")
	if d == nil then return nil end
	return tonumber(d)
end

--[[
	A pad's letter, when anything on this install will say it. nil means
	the question could not be answered, which is said as such.
--]]
local function teleLetter(p)
	local found = nil
	for _, fn in ipairs({ "GetTerrainIcon", "GetMarkSpaceDesc", "GetSpaceDesc" }) do
		if found == nil and cap(Board, "Board", fn) then
			pcall(function()
				local v = Board[fn](Board, p)
				if type(v) == "string" then
					local L = v:match("^tele_([AB])$")
					if L then found = L end
				end
			end)
		end
	end
	return found
end

-- The game's own words for a letter, so the colour is never invented.
local function teleWords(letter)
	local ok, title, text = pcall(function()
		local t = GetTileTooltip("tele_" .. letter)
		if type(t) == "table" then return t[1], t[2] end
		return nil, nil
	end)
	if ok and type(text) == "string" then
		local colour = text:match("uses the (%u+) teleport pad")
		if colour then return colour:lower() end
	end
	return nil
end

--[[
	What is special about this tile, in the player's words. Empty for an
	ordinary tile.
--]]
local function specialTile(p)
	local out = {}

	local d = beltDir(p)
	if d ~= nil then
		local word = nil
		if ITBWeapons and ITBWeapons.pushWord then
			local ok, w = pcall(ITBWeapons.pushWord, d)
			if ok then word = w end
		end
		out[#out + 1] = "conveyor belt, pushes "
			.. (word or ("in the game's direction " .. d))
	end

	local letter = teleLetter(p)
	if letter ~= nil then
		local colour = teleWords(letter)
		out[#out + 1] = colour and (colour .. " teleport pad")
			or ("teleport pad " .. letter)
	end

	return out
end
ITBBoard.specialTile = specialTile

--[[
	C: every conveyor and every teleport pad on the board at once.

	The pads are grouped by their letter, which is what answers "which
	teleport pairs which": two pads sharing a letter are the pair.
--]]
--[[
	2.10.73: A PAD IS WHAT THE BOARD MARKS, NOT WHAT THE TOOLTIP LAGS.

	2.10.71 said "teleporter pad" whenever the game was drawing that
	tooltip and the cursor was on the tile. The result:

	    "all the tiles have teleprter pad on them"

	Because the tooltip does not keep up. The mod reads the tile the
	moment the cursor arrives; the game has not redrawn the tooltip
	yet, so what is still on screen describes the tile he has just
	LEFT. Standing on one pad therefore labelled every tile he walked
	to afterwards.

	The board does know, and his 12:2x log proves it exactly:

	    tile(s) the game marks dangerous: D6[targeted false, mine
	    false, cracked false] G5[...] B4[...] E2[...]

	Four marked tiles, four pads, nothing else marked and no other
	reason for any of them to be. So the mark is the test, and the
	tooltip is only ever used to confirm one - never to name one.

	IsDangerous is true for other things on other boards, which is
	why the three other reasons are ruled out one at a time rather
	than assumed away.
--]]
local function looksLikePad(p)
	if boardIs("IsDangerous", p) ~= true then return false end
	if boardIs("IsTargeted", p) == true then return false end
	if boardIs("IsDangerousItem", p) == true then return false end
	if boardIs("IsCracked", p) == true then return false end
	--[[ Fire and acid mark a tile dangerous too, and say so already. --]]
	if boardIs("IsFire", p) == true then return false end
	if boardIs("IsAcid", p) == true then return false end
	return true
end

--[[
	2.10.73: WHICH PAD IS WHICH, FROM THE COLOUR THE GAME DRAWS.

	    "the telports are 2 blue and 2 red"
	    "I tryed one teleporter e2 it moved me to g5"

	The game's own art, from the archive the scanner reads:

	    img/combat/tele_A.png
	    img/combat/tele_B.png

	Two images, four pads. A pad's letter is which of the two is
	drawn on it, and the pairing is the two pads that share a letter
	- so E2 and G5 must carry the same one, which is the check this
	has to pass.

	The scanner can only report where an image was drawn LAST, so
	watchAll collects every distinct position it sees over a few
	seconds instead. Two positions for a letter names both its pads
	outright. One position names a pad, and the pad left over once
	the other letter is placed is its partner. Nothing at all, and
	this says nothing at all.
--]]
--[[
	2.10.75: the pad art AND the small icon, for each letter.

	His 13:03 log read D6 as B off tele_B.png and found tele_A.png
	nowhere, on a board where his own walk-through says E2 and G5 are
	a pair - so the A pads exist and something hid them. Whichever of
	the two images the game actually draws for a pad, one of these
	names it, and both are now watched every frame.
--]]
local TELE_IMG = {
	A = { "img/combat/tele_A.png", "img/combat/icons/icon_tele_A.png" },
	B = { "img/combat/tele_B.png", "img/combat/icons/icon_tele_B.png" },
}

local function teleImages()
	local all = {}
	for _, list in pairs(TELE_IMG) do
		for _, path in ipairs(list) do all[#all + 1] = path end
	end
	return all
end

--[[
	2.10.77: THE PADS ARE SOLVED BY BOARD GEOMETRY, NOT BY AN ORIGIN.

	2.10.76 compared the drawn positions against tileToScreen and found
	the nearest pad 217 and 121 pixels away, so it refused both - right
	to refuse, wrong about why. The positions are not off the board at
	all; they are in a frame whose origin is not the one tileToScreen
	computes.

	The SHAPE of the board is the same in both frames, and that is
	enough. His 13:19 log:

	    tele_A drawn at (301,224)
	    tele_B drawn at (441,203)      difference (140,-21)

	A step of one tile moves 28 across and 21 down (deploy.lua), so a
	difference of (140,-21) is (dx-dy)=+5 and (dx+dy)=-1 between the
	two tiles. Of the twelve ordered ways to lay two of his four pads
	against that, exactly one fits:

	    tele_A is B4, tele_B is E2, origin (357,-7), scale 1

	and both positions then agree with that origin to the pixel. No
	origin is assumed: it is solved from the pads themselves, and a
	solution is only used when it is unique.

	This names one pad per letter. It cannot name both, because the
	engine keeps one position per image and always reports the same
	draw - his log has the identical pair eighteen seconds apart. So
	two pads are named from measurement and the other two are left
	unnamed rather than filled in by preference.
--]]
local TILE_W, TILE_H = 28, 21   -- deploy.lua's board step, in render pixels

--[[
	2.10.78: RED OR BLUE, FROM THE PIXELS, BECAUSE NOTHING ELSE KNOWS.

	    "the telports are 2 blue and 2 red but the mod doesn't mention
	     that"
	    "build it"

	Everything else has been tried and the logs rule each one out: no
	custom tile, no terrain icon, GetTeleportTarget, GetTeleport and
	IsTeleporter all absent, and the drawn sprite gives one position
	per image no matter how long it is watched. The colour is on the
	screen and nowhere else, and both readings of his screenshot saw
	it plainly - "Two blue diamond-shaped platforms", "Two red
	diamond-shaped target markers".

	The companion reports an average over a small box and the most
	saturated pixel in it. The decision is made here:

	  the most saturated pixel is the pad, because the box also holds
	  the ground around it, and ground is grey - low saturation. A
	  grey box means nothing was found and nothing is claimed.

	  red against blue is red minus blue, which needs no hue maths and
	  cannot be fooled by how bright the tile is.

	A pad with a unit standing on it is covered, so its colour is the
	unit's. That shows up as the counts not coming to two and two, and
	when they do not, this says nothing rather than pairing the wrong
	two.
--]]
--[[
	2.10.79: THE PADS ARE GROUPED BY COLOUR, NOT JUDGED AGAINST ONE.

	2.10.78 asked whether each pad was red or blue and required a
	saturation of 40 before it would say. His 13:36 log, the first run
	of the sampler:

	    D6  avg 154,154,141   peak 115,108,94   sat 21
	    G5  avg 143,141,154   peak  94, 96,115  sat 21
	    B4  avg 154,153,140   peak 115,108,94   sat 21
	    E2  avg 143,141,154   peak  94, 96,115  sat 21

	Every one "reads as no colour at all", and the answer is sitting
	in the four lines. D6 and B4 are the same colour to within one
	unit. G5 and E2 are identical to the unit. The two groups differ
	by 24. I was expecting the bright diamonds his screenshot reading
	described and the game draws a tint on the ground, so the absolute
	test threw away a measurement that was already decisive.

	    "I tryed one teleporter e2 it moved me to g5"

	and E2 and G5 are the pair the numbers put together.

	So nothing is compared against a constant. Red minus blue of each
	pad's average is the signature, the four are sorted, and the split
	is accepted only when the gap between the two groups dwarfs the
	spread inside them - here 24 against 1. Which group is "red" is
	then just which has more red in it, and that is said last, because
	the pairing is the part he needs and the colour name is a label.
--]]
local COLOUR_GAP_MIN   = 6   -- below this the four are one colour
local COLOUR_GAP_RATIO = 3   -- and the gap must beat the spread by this

--[[
	Every pad's measured colour, or nil when the screen cannot be read.
	Measures only; the grouping is done by pairByColour below so that
	both halves can be argued with separately.
--]]
local function padColours(pads, onDone)
	if ITBSpeech == nil or ITBSpeech.readColours == nil then
		return onDone(nil)
	end

	local points = {}
	for _, p in ipairs(pads) do
		local sp = nil
		pcall(function() sp = ITBBoard.tileToScreen(p) end)
		if sp == nil then
			LOGF("ITB Board: %s has no screen position, so the pads "
				.. "cannot be sampled", label(p))
			return onDone(nil)
		end
		--[[ readColours wants 1920 x 1080; tileToScreen gives render.
		     2.13.22: through ITBSpeech.measuredPoint, which is the exact
		     inverse of the conversion readColours will apply, so the
		     round trip lands back on the tile at any render size. The
		     fraction-of-the-screen arithmetic that used to be here only
		     agreed with it at his own 150 per cent scaling. --]]
		local mx, my = ITBSpeech.measuredPoint(sp.x, sp.y)
		points[#points + 1] = { mx, my }
	end

	ITBSpeech.readColours(points, function(got)
		if got == nil then return onDone(nil) end

		local out = {}
		for i, p in ipairs(pads) do
			local e = got[i]
			if e ~= nil and e.avg ~= nil then
				local r, g, b = e.avg[1], e.avg[2], e.avg[3]
				out[#out + 1] = { tile = label(p), key = r - b,
					r = r, g = g, b = b }
				LOGF("ITB Board: %s average colour %d,%d,%d, red minus "
					.. "blue %d", label(p), r, g, b, r - b)
			end
		end
		onDone((#out > 0) and out or nil)
	end)
end

--[[
	Two pairs, when the four readings fall into two clean groups of two.
	Returns a list of { colour, a, b }, or nil when they do not.
--]]
--[[
	2.10.80: WHAT WAS MEASURED, REMEMBERED, SO THE TILE CAN SAY IT.

	    "so when I move to tile e2 for example, can you instead of
	     saying teleport, say blue teleport pair with g5?"

	The pairing is a screen grab, which is far too slow to do while he
	is walking across the board - his 13:46 log has it taking a second
	or two each time. It is also the same answer every time: four runs
	in that log, all

	    E2 and G5 at -11 and -11, D6 and B4 at 13 and 14;
	    spread 1, gap 24

	So it is learned once and kept. The pad list it was learned from
	is kept with it: a different board has different pads, and if the
	four tiles are not the same four, what was learned does not apply
	and is thrown away rather than carried into the next mission.
--]]
local TELE = { pads = nil, pairs = nil, asked = 0 }

local function padKey(pads)
	local names = {}
	for _, p in ipairs(pads) do names[#names + 1] = label(p) end
	table.sort(names)
	return table.concat(names, ",")
end

--[[ What is known about this tile, or nil. --]]
local function teleKnown(p)
	if TELE.pairs == nil then return nil end
	return TELE.pairs[label(p)]
end

local function pairByColour(readings)
	if type(readings) ~= "table" or #readings ~= 4 then return nil end

	table.sort(readings, function(x, y) return x.key < y.key end)

	local lo = { readings[1], readings[2] }
	local hi = { readings[3], readings[4] }
	local spread = math.max(lo[2].key - lo[1].key, hi[2].key - hi[1].key)
	local gap    = hi[1].key - lo[2].key

	if gap < COLOUR_GAP_MIN or gap < spread * COLOUR_GAP_RATIO then
		LOGF("ITB Board: the four pads differ by %d at most within a group "
			.. "and %d between them, which is not a clean split, so the "
			.. "colours name no pair", spread, gap)
		return nil
	end

	LOGF("ITB Board: the pads group by colour - %s and %s at %d and %d, "
		.. "%s and %s at %d and %d; spread %d, gap %d",
		lo[1].tile, lo[2].tile, lo[1].key, lo[2].key,
		hi[1].tile, hi[2].tile, hi[1].key, hi[2].key, spread, gap)

	return {
		{ colour = "blue", a = lo[1].tile, b = lo[2].tile },
		{ colour = "red",  a = hi[1].tile, b = hi[2].tile },
	}
end

--[[
	Learn the pairing for this board, once, and keep it. onDone is
	optional and is called with the pairs or nil.
--]]
local function learnTelePairs(pads, onDone)
	onDone = onDone or function() end

	local key = padKey(pads)
	if TELE.pads == key and TELE.pairs ~= nil then return onDone(TELE.pairs) end
	if TELE.pads ~= key then TELE.pads, TELE.pairs = key, nil end

	--[[
		One request in flight at a time, and not again within a few
		seconds of the last: this costs a screen grab and the answer
		does not change while the board does not.
	--]]
	local now = os.clock()
	if (now - (TELE.asked or 0)) < 5 then return onDone(nil) end
	TELE.asked = now

	padColours(pads, function(readings)
		local found = pairByColour(readings)
		if found == nil then return onDone(nil) end

		local byTile = {}
		for _, pr in ipairs(found) do
			byTile[pr.a] = { colour = pr.colour, with = pr.b }
			byTile[pr.b] = { colour = pr.colour, with = pr.a }
		end
		TELE.pads, TELE.pairs = key, byTile
		LOGF("ITB Board: the teleport pairing is learned for this board - "
			.. "%s", key)
		onDone(found)
	end)
end

local function padLetters(pads)
	local out = {}
	if ITBUiScan == nil or ITBUiScan.positionsOf == nil then return out end

	--[[ One drawn position per letter, whichever image carried it. --]]
	local drawn = {}
	for letter, paths in pairs(TELE_IMG) do
		for _, path in ipairs(paths) do
			local list = ITBUiScan.positionsOf(path)
			if #list > 0 and drawn[letter] == nil then
				drawn[letter] = { at = list[1], path = path }
			end
		end
	end

	if drawn.A == nil or drawn.B == nil then
		LOGF("ITB Board: teleport art found for %s only, so the board "
			.. "geometry cannot be solved from it",
			(drawn.A and "A") or (drawn.B and "B") or "neither letter")
		return out
	end

	local dx = drawn.B.at.x - drawn.A.at.x
	local dy = drawn.B.at.y - drawn.A.at.y

	local hits = {}
	for _, scale in ipairs({ 1, 2 }) do
		for _, pa in ipairs(pads) do
			for _, pb in ipairs(pads) do
				if not (pa.x == pb.x and pa.y == pb.y) then
					local wx = scale * TILE_W * ((pb.x - pb.y) - (pa.x - pa.y))
					local wy = scale * TILE_H * ((pb.x + pb.y) - (pa.x + pa.y))
					if wx == dx and wy == dy then
						hits[#hits + 1] = { a = pa, b = pb, scale = scale }
					end
				end
			end
		end
	end

	if #hits ~= 1 then
		LOGF("ITB Board: the teleport art is %d tile-step(s) apart "
			.. "(%d,%d), which fits %d of the pad pairs - so it names "
			.. "none of them", #pads, dx, dy, #hits)
		return out
	end

	local fit = hits[1]
	out[label(fit.a)] = "A"
	out[label(fit.b)] = "B"
	LOGF("ITB Board: %s at (%d,%d) and %s at (%d,%d) are %d,%d apart, "
		.. "which at scale %d fits only %s is A and %s is B",
		drawn.A.path, drawn.A.at.x, drawn.A.at.y,
		drawn.B.path, drawn.B.at.x, drawn.B.at.y, dx, dy, fit.scale,
		label(fit.a), label(fit.b))
	return out
end

function ITBBoard.readSpecialTiles()
	if not inMission() then say("Not in a mission") return end

	--[[
		2.10.73: start watching the two pad images and scan hard for a
		moment, so the pairing has something to work from by the time
		the listing is spoken. The scanner normally looks at ten
		images a frame, which would take far too long to catch both
		draws of each.
	--]]
	pcall(function()
		if ITBUiScan and ITBUiScan.watchAll then
			ITBUiScan.watchAll(teleImages())
		end
		if ITBUiScan and ITBUiScan.hurry then ITBUiScan.hurry() end
	end)

	local size = Board:GetSize()
	local belts, pads, unknown = {}, {}, 0
	local first = nil

	for x = 0, (size.x - 1) do
		for y = 0, (size.y - 1) do
			local p = Point(x, y)
			if first == nil then first = p end

			local d = beltDir(p)
			if d ~= nil then
				local word = nil
				if ITBWeapons and ITBWeapons.pushWord then
					local ok, w = pcall(ITBWeapons.pushWord, d)
					if ok then word = w end
				end
				belts[#belts + 1] = label(p) .. " pushes "
					.. (word or ("direction " .. d))
			end

			local letter = teleLetter(p)
			if letter ~= nil then
				pads[letter] = pads[letter] or {}
				table.insert(pads[letter], label(p))
			elseif boardGet("GetCustomTile", p) ~= nil
				and tostring(boardGet("GetCustomTile", p)):find("tele") then
				unknown = unknown + 1
			end
		end
	end

	if first ~= nil then pcall(probeTile, first) end

	local parts = {}
	if #belts > 0 then
		LOGF("ITB Board: %d conveyor belt(s): %s", #belts,
			table.concat(belts, ", "))
		parts[#parts + 1] = string.format("%d conveyor belt%s. %s",
			#belts, (#belts == 1) and "" or "s", table.concat(belts, ". "))
	end

	local letters = {}
	for L in pairs(pads) do letters[#letters + 1] = L end
	table.sort(letters)
	for _, L in ipairs(letters) do
		local colour = teleWords(L) or ("pair " .. L)
		table.sort(pads[L])
		LOGF("ITB Board: teleport %s pads at %s", colour,
			table.concat(pads[L], " and "))
		parts[#parts + 1] = string.format("%s pads at %s, which swap with "
			.. "each other", colour, table.concat(pads[L], " and "))
	end

	if unknown > 0 then
		LOGF("ITB Board: %d teleport pad(s) found whose pair cannot be "
			.. "read on this install", unknown)
		parts[#parts + 1] = string.format("%d teleport pad%s whose pair "
			.. "the mod cannot read. The log says which calls were tried.",
			unknown, (unknown == 1) and "" or "s")
	end

	--[[
		2.10.73: the pads the BOARD marks, which is the only thing on
		his install that knows where they are, and their letters from
		the art drawn on them.
	--]]
	local marks = {}
	for x = 0, (size.x - 1) do
		for y = 0, (size.y - 1) do
			local p = Point(x, y)
			if looksLikePad(p) then marks[#marks + 1] = p end
		end
	end

	local function reportFromSprites()
			local letters = padLetters(marks)

			--[[
				2.10.75: four pads, two letters, two of each - so
				the letters that ARE read can settle the ones that
				are not.

				Two pads reading the same letter leaves the other
				two as the other pair, whatever the scanner saw.
				Three read leaves the fourth with one possible
				answer. Only one read, or two reading differently,
				leaves it genuinely open - and that is said, not
				guessed around.
			--]]
			if #marks == 4 then
				local count, blanks = {}, {}
				for _, p in ipairs(marks) do
					local L = letters[label(p)]
					if L then count[L] = (count[L] or 0) + 1
					else blanks[#blanks + 1] = label(p) end
				end
				for L, n in pairs(count) do
					local other = (L == "A") and "B" or "A"
					if n == 2 and #blanks == 2 then
						for _, k in ipairs(blanks) do letters[k] = other end
						LOGF("ITB Board: both %s pads were read, so %s "
							.. "and %s are the %s pair", L, blanks[1],
							blanks[2], other)
					elseif n == 1 and #blanks == 1
						and (count[other] or 0) == 2 then
						letters[blanks[1]] = L
						LOGF("ITB Board: three pads were read, so %s "
							.. "must be %s", blanks[1], L)
					end
				end
			end

			local byLetter, named = {}, {}
			for _, p in ipairs(marks) do
				local L = letters[label(p)]
				named[#named + 1] = label(p)
					.. (L and (" " .. L) or " letter unknown")
				if L then
					byLetter[L] = byLetter[L] or {}
					local t = byLetter[L]
					t[#t + 1] = label(p)
				end
			end
			LOGF("ITB Board: %d teleport pad(s): %s", #marks,
				table.concat(named, ", "))

			local said = {}
			for L, list in pairs(byLetter) do
				if #list == 2 then
					said[#said + 1] = string.format("%s and %s are a pair",
						list[1], list[2])
				end
			end

			--[[
				2.10.77: one pad of each letter is still worth
				saying. If B4 is an A pad and E2 is a B pad then
				they are NOT a pair, and each of them pairs with
				one of the two that could not be read - which is
				half the answer and all of it that is true.
			--]]
			if #said == 0 and #marks == 4 then
				local known = {}
				for L, list in pairs(byLetter) do
					if #list == 1 then known[L] = list[1] end
				end
				local rest = {}
				for _, p in ipairs(marks) do
					if letters[label(p)] == nil then
						rest[#rest + 1] = label(p)
					end
				end
				if known.A and known.B and #rest == 2 then
					sayf("4 teleport pads. %s pairs with %s or %s, and "
						.. "%s pairs with the other. %s and %s are not "
						.. "a pair.", known.A, rest[1], rest[2],
						known.B, known.A, known.B)
					return
				end
			end

			if #said > 0 then
				sayf("%d teleport pads. %s.", #marks,
					table.concat(said, ", "))
			else
				sayf("%d teleport pads at %s. The mod cannot tell which "
					.. "pair with which.", #marks,
					table.concat(named, ", "))
			end
	end

	if #marks > 0 then
		modApi:scheduleHook(900, function()
			pcall(function()
				--[[
					2.10.78: the colour first, because it names every
					pad instead of one per letter. The sprite solve
					stays as the fallback - it needs no screen grab,
					and it was right about B4 and E2.
				--]]
				learnTelePairs(marks, function(pairsFound)
					if pairsFound ~= nil then
						local said = {}
						for _, pr in ipairs(pairsFound) do
							said[#said + 1] = string.format(
								"the %s pair is %s and %s",
								pr.colour, pr.a, pr.b)
						end
						sayf("%d teleport pads. %s.", #marks,
							table.concat(said, ", "))
						return
					end
					LOG("ITB Board: the colours did not split cleanly, so "
						.. "the sprite solve is used instead")
					pcall(reportFromSprites)
				end)
			end)
		end)
	end



	if #parts == 0 and #marks == 0 then
		--[[
			2.10.71: AND WHAT EVERY TILE DOES SAY, WHEN NONE OF THEM
			SAYS WHAT WAS LOOKED FOR.

			    "there are teleports but the game only tells me marks
			     dangerous but nothing about teleports"

			His board has pads and this scan found none, because the
			scan looks for things this mission never creates. The
			game's own script is three lines long:

			    Board:AddTeleport(start, finish)

			- no custom image named tele_A, no terrain icon, and his
			log says all three teleport getters are absent:

			    Board.GetTeleportTarget is NOT available
			    Board.GetTeleport is NOT available
			    Board.IsTeleporter is NOT available

			So rather than guess at a fourth name, every tile that has
			anything to say is dumped once. That is what identified the
			conveyors (arrow_2) and the spawn marks, and it is cheaper
			than another round of me inventing identifiers.
		--]]
		local seen = {}
		for x = 0, 7 do
			for y = 0, 7 do
				local p = Point(x, y)
				local custom = boardGet("GetCustomTile", p)
				local icon   = boardGet("GetTerrainIcon", p)
				if (type(custom) == "string" and custom ~= "")
					or (type(icon) == "string" and icon ~= "") then
					seen[#seen + 1] = string.format("%s[%s|%s]", label(p),
						tostring(custom), tostring(icon))
				end
			end
		end
		LOGF("ITB Board: every tile with a custom image or terrain icon: %s",
			(#seen > 0) and table.concat(seen, " ") or "none at all")

		--[[
			2.10.72: and the tiles that ARE marked, which on his board
			is the only trace a pad leaves.

			"none at all" came back on a board with four pads, so the
			image and the icon are both empty on them. IsDangerous is
			not - it is why he hears "marks dangerous" while standing
			on one.

			That makes the marked tiles the candidate list: few enough
			to confirm one at a time against the game's own tooltip,
			instead of hovering all sixty-four. This line is what says
			whether that shortlist is four tiles or forty.
		--]]
		local marked = {}
		for x = 0, 7 do
			for y = 0, 7 do
				local p = Point(x, y)
				if boardIs("IsDangerous", p) == true then
					marked[#marked + 1] = string.format("%s[targeted %s, "
						.. "mine %s, cracked %s]", label(p),
						tostring(boardIs("IsTargeted", p)),
						tostring(boardIs("IsDangerousItem", p)),
						tostring(boardIs("IsCracked", p)))
				end
			end
		end
		LOGF("ITB Board: %d tile(s) the game marks dangerous: %s", #marked,
			(#marked > 0) and table.concat(marked, " ") or "none")

		LOG("ITB Board: no conveyor belt or teleport pad on this board")
		say("No conveyor belts or teleport pads on this board.")
		return
	end
	say(table.concat(parts, ". "))
end


--[[
	2.10.50: I SAYS WHAT A SIGHTED PLAYER SEES ON HOVER, IN THE GAME'S
	OWN WORDS.

	    "now on a mountian for example if I press i nothing is said but
	     a looking player if he heavers over the mountain will get the
	     description of what that means. so I want the i to be this
	     description that a normal player will see"

	That description is a table in the game, TILE_TOOLTIPS in
	text_tooltips.lua, reached through its own accessor:

	    mountain = { "Mountain Tile", "Blocks movement and projectiles.
	                  Damage twice to destroy." },
	    water    = { "Water Tile", "Units cannot attack in Water. Most
	                  non-flying enemies die in Water."},
	    sand     = { "Sand Tile", "If damaged, turns into Smoke. Units
	                  in Smoke cannot attack or repair." },

	So the mod stops writing its own descriptions of terrain and reads
	his game's instead - which also means they are already translated,
	already match whatever this version says, and change when the game
	changes.

	GetTileTooltip hands back either a pair of TEXT IDS or a pair of
	literal strings, depending on whether the build has them in its
	string table:

	    local title_text = "Tile_"..id.."_Title"
	    if IsText(title_text) then
	        return {title_text, "Tile_"..id.."_Text"}
	    end
	    if TILE_TOOLTIPS[id] ~= nil then return TILE_TOOLTIPS[id] end
	    return { id, "NOT FOUND" }

	so each half is put through GetText first and kept as-is when that
	gives nothing back, and a "NOT FOUND" pair is dropped rather than
	read out.

	WHICH TOOLTIP A TILE GETS depends on its state as well as its
	terrain, exactly as the game's own hover does: water carrying acid
	is the A.C.I.D. tile, a burning forest is Forest Fire, a building is
	Civilian or Evacuated according to whether the grid powers it.
	Everything on top of the terrain - smoke, a pod, a vek emerging -
	is added as its own tooltip rather than folded into the first.
--]]
local TIP_FOR_TERRAIN = {
	TERRAIN_ROAD     = { "ground" },
	TERRAIN_SAND     = { "sand" },
	TERRAIN_WATER    = { "water" },
	TERRAIN_MOUNTAIN = { "mountain" },
	TERRAIN_FOREST   = { "forest" },
	TERRAIN_ICE      = { "ice" },
	TERRAIN_HOLE     = { "chasm" },
	TERRAIN_ACID     = { "acid" },
	TERRAIN_LAVA     = { "lava" },
	TERRAIN_RUBBLE   = { "building_rubble" },
}

--[[
	The same table keyed by the NUMBER each constant holds on this
	install, built on first use. terrainWord learned the same lesson:
	the constants are the game's to define, not the mod's to assume.
--]]
local TIP_BY_TERRAIN = nil

local function tipsForTerrain(v)
	if TIP_BY_TERRAIN == nil then
		TIP_BY_TERRAIN = {}
		for name, ids in pairs(TIP_FOR_TERRAIN) do
			local n = rawget(_G, name)
			if type(n) == "number" then TIP_BY_TERRAIN[n] = ids end
		end
	end
	return TIP_BY_TERRAIN[v] or {}
end

--[[
	One tooltip, as the game would show it, or nil.

	Both halves may be text ids or may be the words themselves - see
	GetTileTooltip above - so both are tried through GetText and kept
	raw when that has nothing to say about them.
--]]
local function tileTip(id)
	local pair = nil
	pcall(function()
		if type(GetTileTooltip) == "function" then pair = GetTileTooltip(id) end
	end)
	if type(pair) ~= "table" then
		pair = (type(TILE_TOOLTIPS) == "table") and TILE_TOOLTIPS[id] or nil
	end
	if type(pair) ~= "table" then return nil end

	local function words(v)
		if type(v) ~= "string" or v == "" then return nil end
		local t = nil
		if ITBScreenText and ITBScreenText.raw then
			local ok, got = pcall(ITBScreenText.raw, v)
			if ok and type(got) == "string" and got ~= "" and got ~= v then
				t = got
			end
		end
		return t or v
	end

	local title, text = words(pair[1]), words(pair[2])
	if title == nil then return nil end
	if text == "NOT FOUND" then return nil end
	if text == nil then return title end
	--[[
		The table wraps its lines by hand - "turns into Smoke. \nUnits
		in Smoke..." - and replacing the newline alone leaves two
		spaces where the game had one. The whitespace around it goes
		with it.
	--]]
	return title .. ". " .. (text:gsub("%s*[\r\n]+%s*", " "))
end
ITBBoard.tileTip = tileTip

--[[
	Every tooltip this tile would raise, terrain first.
--]]
function ITBBoard.tileTips(p)
	local out, seen = {}, {}
	local function add(id)
		if id == nil or seen[id] then return end
		seen[id] = true
		local line = tileTip(id)
		if line then out[#out + 1] = line end
	end

	local t    = boardGet("GetTerrain", p)
	local acid = boardIs("IsAcid", p) == true
	local fire = boardIs("IsFire", p) == true

	--[[
		2.10.96: FROZEN AND CRACKED ARE STATES THE GAME NAMES TOO.

		Going through TILE_TOOLTIPS entry by entry, the game ships
		fifty-two tile descriptions and this function could reach
		twenty-three of them. Four of the missing ones are states of a
		tile the mod can already see, and the mod loader's own
		boardEvents.lua proves both predicates exist by calling them:

		    local frozen  = Board:IsFrozen(point)
		    local cracked = Board:IsCracked(point)

		    frozen_powered   "Frozen Building. Invincible while Frozen.
		                      Any damage will destroy the ice."
		    frozen_acid      a frozen A.C.I.D. tile
		    damaged_ice      ice that will break next time
		    damaged_mountain a mountain one hit from rubble

		Each of them changes what it is safe to stand on or shoot, which
		is exactly what he presses i to find out. The rest of the gap is
		listed in tiletips_test.py with the reason each one is out of
		reach, so nobody has to rediscover it.
	--]]
	local frozen  = boardIs("IsFrozen", p) == true
	local cracked = boardIs("IsCracked", p) == true

	--[[
		2.11.27: A HALF-BROKEN MOUNTAIN IS IsDamaged, NOT IsCracked.

		    "about mountain and ice tiles and similar tiles, which need
		     some hits to be destroyed, now the mod only tells me
		     mountain or ice - is it possible to know if it has been hit
		     before or not, and how much it still has?"

		It is, and the game has a call for it. 2.10.96 reached for
		IsCracked for both of these and that was the wrong predicate:
		cracked is the GROUND state, a tile that will collapse into a
		chasm, which this file reads correctly elsewhere. A mountain or
		an ice tile that has taken one hit is IsDamaged, and the mod
		loader's own skills.lua says so while using it:

		    local isDamaged = Board:IsDamaged(loc)
		    if isDamaged then
		        -- damaged ice/mountains are healed BEFORE we attack

		So the test was never true on a mountain and he only ever heard
		"Mountain Tile".

		How much it still has comes free with the right name, because
		the game's own tooltips carry it:

		    mountain          "Damage twice to destroy."
		    damaged_mountain  "One hit will destroy it."
		    ice               "Must be hit twice."
		    damaged_ice       "One hit will destroy it."
	--]]
	local damaged = boardIs("IsDamaged", p) == true

	if boardIs("IsBuilding", p) then
		local powered = boardIs("IsPowered", p)
		if frozen then add("frozen_powered") end
		add((powered == false) and "evacuated" or "powered")
		if boardIs("IsUniqueBuilding", p) then add("critical") end
	elseif t ~= nil then
		--[[
			The state-dependent names, each one the game's own id for
			that combination rather than a sentence of the mod's.
		--]]
		if t == TERRAIN_WATER and acid then
			add("acid_water")
		elseif t == TERRAIN_ICE and acid then
			add("acid_ice")
		elseif t == TERRAIN_FOREST and fire then
			add("forest_fire")
		elseif t == TERRAIN_ICE and damaged then
			add("damaged_ice")
		elseif t == TERRAIN_MOUNTAIN and damaged then
			add("damaged_mountain")
		elseif t == TERRAIN_ACID and frozen then
			add("frozen_acid")
		else
			for _, id in ipairs(tipsForTerrain(t)) do add(id) end
		end
	end

	if fire and not seen["forest_fire"] then add("fire") end
	if acid and not seen["acid_water"] and not seen["acid_ice"]
		and t ~= TERRAIN_ACID then add("acid") end
	if boardIs("IsSmoke", p)    then add("smoke") end
	if boardIs("IsSpawning", p) then add("spawning") end
	if boardIs("IsPod", p)      then add("pod") end

	--[[
		2.10.96: THE THING SITTING ON THE TILE, NOT JUST THE TILE.

		    "in the 2nd mission there are tiles with mines but when I
		     click i on it I got no special effect although standing on
		     it cause death so is it the normal behavior"

		It is not. His 22:10:05 reading of F2, both lines:

		    tile F2 - terrain=0 custom="" pawn=none ... item=true ...
		    tile F2 - the game's own tooltips: Ground Tile. No special
		              effect.

		item=true. The mod had already noticed something was on that
		tile and then described the ground underneath it. A mine kills
		whatever stops there, and he was told the space was empty.

		Everything needed was in the game, three short hops apart:

		    missions/mission_minebase.lua  Board:SetItem(point, self.MineType)
		                                   MineType = "Item_Mine"
		    items.lua                      Item_Mine = { ... Tooltip = "old_earth_mine" ... }
		    text_tooltips.lua              old_earth_mine = {"Old Earth Mine",
		                                     "Any unit that stops on this space
		                                      will trigger the mine and be killed."}

		So the item's name comes from the board, its tooltip id from the
		item itself, and the words from the game's own tooltip table -
		the same table every other line here already comes from. Nothing
		is written in this mod for mines in particular: freeze mines,
		repair stations and supply drops all declare a Tooltip the same
		way and arrive free.

		An item the mod has never heard of is logged by name rather than
		described, so the next unknown one shows up in a log instead of
		being silently dropped the way this one was.
	--]]
	if boardIs("IsItem", p) then
		local itemName = boardGet("GetItem", p)
		if type(itemName) == "string" and itemName ~= "" then
			local item = rawget(_G, itemName)
			local tip  = (type(item) == "table") and item.Tooltip or nil
			if type(tip) == "string" and tip ~= "" then
				add(tip)
			else
				LOGF("ITB Board: tile %s holds item %s, which declares no "
					.. "tooltip the mod can read", label(p), itemName)
			end
		end
	end

	-- The two this island is named for, from 2.10.49.
	local custom = boardGet("GetCustomTile", p)
	if type(custom) == "string" and custom:match("^conveyor%d+%.png$") then
		add("belt")
	end
	for _, w in ipairs(specialTile(p)) do
		if w:find("teleport pad") then add("tele") break end
	end

	return out
end


local function screenTileWords(p, already)
	local out = {}
	if p == nil then return out end
	if not looksLikePad(p) then return out end

	local have = ""
	for _, w in ipairs(already or {}) do have = have .. " " .. w:lower() end
	if have:find("teleporter", 1, true) then return out end

	--[[
		2.10.80: the colour and the partner, when they are known.

		    "say blue teleport pair with g5"

		If they are not known yet this says the plain thing and starts
		the measurement, so the next pad he steps on has an answer.
		Nothing waits on the screen grab: a tile reading that arrives
		two seconds late is no use to someone moving a cursor.
	--]]
	local known = teleKnown(p)
	if known ~= nil then
		out[#out + 1] = string.format("%s teleporter pad, pairs with %s",
			known.colour, known.with)
		return out
	end

	out[#out + 1] = "teleporter pad"

	local pads = {}
	for x = 0, 7 do
		for y = 0, 7 do
			local q = Point(x, y)
			if looksLikePad(q) then pads[#pads + 1] = q end
		end
	end
	if #pads == 4 then pcall(learnTelePairs, pads) end
	return out
end

function ITBBoard.tileBrief(p)
	local parts = { label(p) }

	-- 2.10.49: brief or not, where this tile would send a unit matters
	-- more than anything else about it.
	local special = specialTile(p)
	for _, w in ipairs(special) do parts[#parts + 1] = w end
	-- 2.10.71: and what the game itself is calling this tile.
	for _, w in ipairs(screenTileWords(p, special)) do parts[#parts + 1] = w end

	local pawn = boardGet("GetPawn", p)
	if pawn then
		parts[#parts + 1] = pawnName(pawn)
		parts[#parts + 1] = healthPhrase(pawn)
		-- 2.10.51: what is happening TO it, right after what it has
		-- left: "Combat Mech, 2 of 3, on fire".
		for _, w in ipairs(statusWords(pawn, true)) do parts[#parts + 1] = w end
		if pawnIs(pawn, "IsFlying") then parts[#parts + 1] = "flying" end

		--[[
			2.11.64: AND WHAT IT IS STANDING ON.

			    "if a vek or mech standing oon water or sand or
			     forest... the mod will only say the mech or the vek
			     so only way is to press i to know the type of tile"

			Quite right. The terrain was read in the branch BELOW -
			the one for an empty tile - so the moment anything was
			standing there the ground went unmentioned, and I was the
			only way to get it.

			That is the ground that decides the fight. Water drowns a
			non-flying unit pushed into it, fire spreads off a forest,
			sand becomes smoke when it is hit. Knowing a Vek is on
			water is the difference between pushing it and shooting
			it - and it was the one thing an arrow would not say.

			It goes after the unit, not before, so the headline is
			still what is standing there. Plain ground stays silent,
			as it already did, through isPlainGround.
		--]]
		local under = boardGet("GetTerrain", p)
		if under ~= nil and not isPlainGround(under) then
			local w = damagedWord(p) or terrainWord(under)
			if w then parts[#parts + 1] = "on " .. w end
		end
	elseif boardIs("IsBuilding", p) then
		--[[
			A building is worth more than its health.

			Only a POWERED building costs grid power when it is damaged, so
			an unpowered one can be destroyed freely - it can even be worth
			flattening to clear a path. And an objective building is the one
			the mission asks you to protect. Both are marked on screen and
			were missing from what the arrows read.
		--]]
		parts[#parts + 1] = "building"
		local hp = boardGet("GetHealth", p)
		if hp then parts[#parts + 1] = "health " .. tostring(hp) end

		if boardIs("IsUniqueBuilding", p) then
			parts[#parts + 1] = "objective building"
		end

		local powered = boardIs("IsPowered", p)
		if powered == true then
			parts[#parts + 1] = "powered, costs grid power if hit"
		elseif powered == false then
			parts[#parts + 1] = "not powered, safe to destroy"
		end
	else
		local t = boardGet("GetTerrain", p)
		if t ~= nil and not isPlainGround(t) then
			-- 2.11.33: "Damaged Mountain" in place of "mountain", in the
			-- game's own words. See damagedWord.
			parts[#parts + 1] = damagedWord(p) or terrainWord(t)
		end
	end

	--[[
		1.83.0: ground a mission has singled out, said on every tile.

		"Terraform the grassland back to desert" is counted by the game as
		the tiles still wearing ground_grass.png, so the artwork on the
		ground IS the objective and belongs in what the arrows read, not
		only in a key that lists them all.
	--]]
	local custom = boardGet("GetCustomTile", p)
	if type(custom) == "string" and custom ~= "" then
		parts[#parts + 1] = ITBBoard.tileWord(custom)
	end

	local h = hazardWords(p)
	if #h > 0 then parts[#parts + 1] = table.concat(h, ", ") end

	--[[
		2.10.50: the long water sentence is gone from the arrows.

		    "now when I move in tiles I want the word water to be said
		     only and not the long sentense about what water tile will
		     do ( pressing i should tell what water tile does)"

		terrainWord already says "water" a few lines above this, so the
		sentence was both a second mention and the slowest thing on
		every step across a lake. What water does now lives on I, in
		the game's own words - see ITBBoard.tileTips.
	--]]

	-- Marked by the environment: as important as any vek attack.
	if ITBBoard.environmentMarks then
		local marks = ITBBoard.environmentMarks()
		if marks[p.x .. "," .. p.y] then
			parts[#parts + 1] = "marked by the environment"
		end
	end

	return table.concat(parts, ". ")
end

function ITBBoard.tileFull(p)
	local parts = { label(p) }

	-- 2.10.49: a conveyor or a teleport pad, before anything else, because
	-- it changes where a unit standing here ends up.
	local special = specialTile(p)
	for _, w in ipairs(special) do parts[#parts + 1] = w end
	-- 2.10.71: and what the game itself is calling this tile.
	for _, w in ipairs(screenTileWords(p, special)) do parts[#parts + 1] = w end

	-- The terrain word for a building tile is just "building", which the
	-- building description says anyway.
	local t = boardGet("GetTerrain", p)
	if t ~= nil and not boardIs("IsBuilding", p) then
		-- 2.11.33: the same word the arrows now use, so i and the arrows
		-- cannot call the same tile two different things.
		parts[#parts + 1] = damagedWord(p) or terrainWord(t)
	end

	if boardIs("IsBuilding", p) then
		local hp = boardGet("GetHealth", p)
		parts[#parts + 1] = "building" .. (hp and (", health " .. tostring(hp)) or "")
		if boardIs("IsUniqueBuilding", p) then parts[#parts + 1] = "objective building" end

		local powered = boardIs("IsPowered", p)
		if powered == true then
			parts[#parts + 1] = "powered, costs grid power if hit"
		elseif powered == false then
			parts[#parts + 1] = "not powered, safe to destroy"
		end
	end

	local pawn = boardGet("GetPawn", p)
	if pawn then
		parts[#parts + 1] = pawnName(pawn)

		local team = pawnGet(pawn, "GetTeam")
		if team ~= nil then
			parts[#parts + 1] = (team == TEAM_MECH) and "your mech" or "vek"
		end

		parts[#parts + 1] = healthPhrase(pawn)

		--[[
			Move, as the unit's own figure.

			GetMoveSpeed() answered 0 for the Firefly in the 1.34.0
			session, which is not what that Vek can do - it is what the
			live call reports for an enemy outside its own turn. The
			definition's MoveSpeed is the unit's actual reach, so a zero
			or missing live value falls back to it.
		--]]
		local mv  = pawnGet(pawn, "GetMoveSpeed")
		local def = definition(pawn)
		if (mv == nil or mv == 0) and def and tonumber(def.MoveSpeed) then
			mv = tonumber(def.MoveSpeed)
		end
		if mv then parts[#parts + 1] = "move " .. tostring(mv) end

		--[[
			Said either way for a Vek, not only when true.

			Silence is not an answer: "nothing was said about massive"
			and "it is not massive" sound identical, and the difference
			decides a turn. A Vek that is NOT massive drowns if it is
			pushed into water, which is often the cheapest kill on the
			board; a massive one shrugs it off. The 1.36.0 session asked
			for exactly this - "I still don't know if this vek is massive
			or not".
		--]]
		local enemy   = (pawnGet(pawn, "GetTeam") == TEAM_ENEMY)
		local flying  = trait(pawn, "IsFlying", "Flying")
		local massive = trait(pawn, "IsMassive", "Massive")

		if flying then
			parts[#parts + 1] = "flying, water and chasms do not affect it"
		elseif massive then
			parts[#parts + 1] = "massive, survives water but cannot attack or repair while in it"
		elseif enemy then
			parts[#parts + 1] = "not massive, pushing it into water kills it"
		end

		local aura = auraOf(pawn)
		if aura then parts[#parts + 1] = aura end

		local s = statusWords(pawn)
		if #s > 0 then parts[#parts + 1] = table.concat(s, ", ") end

		local ok, w = pcall(function() return pawn:GetPoweredWeapons() end)
		if ok and type(w) == "table" then
			local names = {}
			for i = 1, 2 do
				if w[i] then
					-- 2.16.0: by name. This said "Prime_Punchmech_B".
					local id = tostring(w[i])
					local base = id:match("^(.-)_A?B?$") or id
					names[#names + 1] = skillText(id .. "_Name")
						or skillText(base .. "_Name") or id
				end
			end
			if #names > 0 then
				parts[#parts + 1] = "weapons " .. table.concat(names, ", ")
			end
		end

		--[[
			What this kind of unit does.

			GetPoweredWeapons answers for a mech but not for a Vek, so
			hovering one said only its name and health - never what it is
			about to do to you. Its definition's SkillList names the
			weapon, and the game's own text describes it.
		--]]
		local def = definition(pawn)
		if def ~= nil and type(def.SkillList) == "table" then
			for _, skill in ipairs(def.SkillList) do
				local nm = skillText(skill .. "_Name")
				local ds = skillText(skill .. "_Description")
				if nm or ds then
					-- The game's descriptions already end in a full stop,
					-- and the outer join adds another: "goo..".
					if ds then ds = ds:gsub("[%.%s]+$", "") end
					parts[#parts + 1] = "attack " .. (nm or tostring(skill))
						.. ((ds and ds ~= "") and (", " .. ds) or "")
				end
			end
		end

		--[[
			1.53.0: the marks come FIRST for a Vek, as they do for T.

			"When a vek is pushed, T gives me the adjusted target but I
			keeps the original one." Both readers had the answer; they
			just asked in a different order. GetQueued reports the attack
			as it was queued, and a push does not rewrite it - so I,
			which asked GetQueued first and only fell through to the
			marks when it came back empty, kept repeating a target the
			Vek had already stopped aiming at. T had been fixed to trust
			the marks on the board because they are redrawn every frame.

			So the order is turned round for a Vek: work it out from the
			marks, and fall back on the queue only when the marks explain
			nothing. For a mech, which has no marks of its own, the queue
			is still the answer.
		--]]
		local saidIntent = false

		if pawnGet(pawn, "GetTeam") == TEAM_ENEMY then
			--[[
				What this Vek is about to destroy.

				Worked out the same way the threat list does it: collect
				the tiles the game has marked, then ask the game what
				each possible shot would DO, and keep the ones this unit
				explains. A reach test is not enough - the Firefly's
				weapon offers four aim points, one per direction, and
				the tile it actually damages is further down the line
				than any of them.
			--]]
			local marks = {}
			pcall(function()
				local size = Board:GetSize()
				for y = 0, size.y - 1 do
					for x = 0, size.x - 1 do
						local t = Point(x, y)
						-- Both asked, not just the first that answers:
						-- IsTargeted returns false rather than nil here,
						-- so IsDangerous was never reached.
						if boardIs("IsTargeted", t) == true
							or boardIs("IsDangerous", t) == true then
							marks[#marks + 1] = t
						end
					end
				end
			end)

			if #marks > 0 then
				local who = ITBBoard.pawnName(pawn)
				local here = label(pawn:GetSpace())
				local hits = {}
				for key, e in pairs(explainMarks(marks)) do
					--[[
						2.10.82: the eggs ride back on their own key and
						are not a tile, so this loop steps over them.
					--]]
					if key ~= "hatching" then
						--[[
							2.10.2: this asks what THIS Vek does, so it takes
							this Vek's own entry out of the tile's list. e.damage
							is now the tile's TOTAL across every attacker, and
							reading that here would credit one Vek with another's
							damage.
						--]]
						local mine = nil
						for _, h in ipairs(e.hits or {}) do
							if h.by == who and h.at == here then mine = h break end
						end
						if mine then
							local x, y = key:match("^(%-?%d+),(%-?%d+)$")
							local t = Point(tonumber(x), tonumber(y))
							local what = label(t)
							if boardIs("IsBuilding", t) then what = what .. ", a building" end
							local vic = boardGet("GetPawn", t)
							if vic then what = what .. " where " .. ITBBoard.pawnName(vic) .. " stands" end
							hits[#hits + 1] = string.format("%s for %d damage", what, mine.damage)
							--[[
								And if someone else is hitting it too, that is
								the thing he most needs to know.
							--]]
							if #(e.hits or {}) > 1 then
								hits[#hits] = hits[#hits] .. string.format(
									", %d damage in total from %d attackers",
									e.damage, #e.hits)
							end
						end
					end
				end
				if #hits > 0 then
					parts[#parts + 1] = "about to hit " .. table.concat(hits, " and ")
					saidIntent = true
				end
			end
		end

		--[[
			The queue, as the fallback it now is. For a mech it is the
			only source; for a Vek it is used only when the marks on the
			board could not account for anything this unit is doing, and
			it is called out as the older reading so a stale answer
			cannot be mistaken for a current one.
		--]]
		if not saidIntent then
			local okq, q = pcall(function() return pawn:GetQueued() end)
			if okq and q ~= nil and q.piTarget ~= nil then
				--[[
					2.11.29: for a Vek, the stored target is not the answer
					on its own.

					    "only in the beetle case when it's pushed pressing
					     i on it will tell me that it was queued to hit the
					     original tile and will not tell me the new target"

					Right, and it was the last reader still saying it.
					GetQueued hands back the target the game has stored,
					which a push does not rewrite; what the push rewrites
					is where the shot goes from there. queuedShot asks the
					weapon that question - the game's own call, from the
					square the Vek is on now - so I says what T says, and
					both say what the game will do.
				--]]
				local vek = (pawnGet(pawn, "GetTeam") == TEAM_ENEMY)
				local shot = vek and ITBBoard.queuedShot(pawn) or nil
				if shot ~= nil then
					local words, keys = ITBBoard.shotWords(shot.hits)
					local said = {}
					for i, key in ipairs(keys) do
						local x, y = key:match("^(%-?%d+),(%-?%d+)$")
						local t = Point(tonumber(x), tonumber(y))
						local w = words[i]
						if boardIs("IsBuilding", t) then
							w = w .. ", a building"
						end
						local vic = boardGet("GetPawn", t)
						if vic then
							w = w .. " where " .. ITBBoard.pawnName(vic)
								.. " stands"
						end
						said[#said + 1] = w
					end
					parts[#parts + 1] = "about to hit "
						.. table.concat(said, " and ")
					--[[
						And when the stored target is no longer one of the
						aim points this weapon has from here, the Vek is
						not where it was when it queued: worth hearing,
						because that is the push doing its work.
					--]]
					if shot.aimed == false then
						parts[#parts + 1] = "queued at "
							.. label(q.piTarget) .. ", before it was moved"
					end
				else
					local word = vek and "queued earlier against "
						or "intends to attack "
					parts[#parts + 1] = word .. label(q.piTarget)
				end
			end
		end
	else
		local h = hazardWords(p)
		if #h > 0 then parts[#parts + 1] = table.concat(h, ", ") end
		if boardIs("IsBlocked", p)   then parts[#parts + 1] = "blocked"   end
		if boardIs("IsDangerous", p) then parts[#parts + 1] = "dangerous" end
	end

	if sink ~= nil then sink.lines = parts end
	return table.concat(parts, ". ")
end

-- --------------------------------------------------------------- cursor

--[[
	Make sure the cursor is on a real tile.

	A mech that has not been deployed sits off the board at (-1,-1), and in
	the 0.41.0 session the cursor was put there during deployment: every
	arrow press then hit the edge check and the cursor could never recover,
	so nothing but "edge of board" came out until L moved it.
--]]
local function onBoard(p)
	if p == nil or p.x == nil then return false end
	local ok, size = pcall(function() return Board:GetSize() end)
	if not ok or size == nil then return p.x >= 0 and p.y >= 0 end
	return p.x >= 0 and p.y >= 0 and p.x < size.x and p.y < size.y
end

local function ensureCursor()
	if onBoard(ITBBoard.cursor) then return ITBBoard.cursor end

	ITBBoard.cursor = Point(0, 0)

	-- During deployment, start on a tile the mech can actually land on.
	pcall(function()
		if ITBDeploy and ITBDeploy.isActive() then
			local zone = extract_table(modApi.deployment.getDeploymentZone())
			if zone and zone[1] then ITBBoard.cursor = zone[1] end
		end
	end)
	if onBoard(ITBBoard.cursor) and ITBDeploy and ITBDeploy.isActive() then
		return ITBBoard.cursor
	end

	-- Otherwise the first mech that is actually on the board.
	pcall(function()
		for _, id in ipairs(extract_table(Board:GetPawns(TEAM_MECH))) do
			local pawn = Board:GetPawn(id)
			local sp = pawn and pawn:GetSpace()
			if onBoard(sp) then ITBBoard.cursor = sp return end
		end
	end)
	return ITBBoard.cursor
end

--[[
	Move the cursor the way the PLAYER means it.

	dCol is a step along the letters (+1 is toward H), dRow a step along
	the numbers (+1 is toward 8). Because the column is 7 - y and the row
	is 8 - x, both turn into negative steps on the game's axes. Until
	1.48.0 the arrows moved x and y directly, so Right walked down the
	numbers and Up walked along the letters.
--]]
function ITBBoard.step(dCol, dRow)
	return ITBBoard.moveCursor(-dRow, -dCol)
end

function ITBBoard.moveCursor(dx, dy)
	if not inMission() then say("Not in a mission") return end

	local size = Board:GetSize()
	local c    = ensureCursor()
	local nx, ny = c.x + dx, c.y + dy

	if nx < 0 or ny < 0 or nx >= size.x or ny >= size.y then
		say("Edge of board", false)
		return
	end

	ITBBoard.cursor = Point(nx, ny)

	-- The arrows roam the whole board, so each tile also says whether the
	-- chosen mech could act on it.
	local words = ITBBoard.tileBrief(ITBBoard.cursor)
	if ITBDeploy and ITBDeploy.isActive() and ITBDeploy.cursorNote then
		local okd, noted = pcall(ITBDeploy.cursorNote, ITBBoard.cursor)
		if okd and noted then words = words .. ". " .. noted end
	elseif ITBWeapons and ITBWeapons.cursorNote then
		local ok, note = pcall(ITBWeapons.cursorNote, ITBBoard.cursor)
		if ok and note then words = words .. ". " .. note end
	end
	say(words)
end

function ITBBoard.readCursor(full)
	if not inMission() then say("Not in a mission") return end
	local c = ensureCursor()

	--[[
		2.0.1: on the FULL read only, write down everything the game will
		answer about this tile.

		"The red laser tiles are still not readable" could mean the mod
		cannot see what is there or cannot name it, and no log of this
		project could tell the two apart. The full read is already the
		deliberate "tell me everything" key, so it is the right place to
		record the raw answers next to the spoken ones.
	--]]
	if full then
		pcall(function()
			local who = boardGet("GetPawn", c)
			local okT, ptype = nil, nil
			if who then
				okT, ptype = pcall(function() return tostring(who:GetType()) end)
			end
			LOGF("ITB Board: tile %s - terrain=%s custom=%q pawn=%s "
				.. "building=%s unique=%s targeted=%s dangerous=%s "
				.. "item=%s spawning=%s fire=%s acid=%s pod=%s smoke=%s "
				.. "frozen=%s shield=%s damaged=%s cracked=%s",
				label(c), tostring(boardGet("GetTerrain", c)),
				tostring(boardGet("GetCustomTile", c) or ""),
				who and ((okT and ptype or "?") .. "/" .. pawnName(who)) or "none",
				tostring(boardIs("IsBuilding", c)),
				tostring(boardIs("IsUniqueBuilding", c)),
				tostring(boardIs("IsTargeted", c)),
				tostring(boardIs("IsDangerous", c)),
				tostring(boardIs("IsDangerousItem", c)),
				tostring(boardIs("IsSpawning", c)),
				tostring(boardIs("IsFire", c)),
				tostring(boardIs("IsAcid", c)),
				tostring(boardIs("IsPod", c)),
				--[[
					2.10.8: smoke was missing from this dump, which is why his
					smoke report could not be checked against it. Board:IsSmoke
					is already read for the spoken description; whether it
					answers on this install has never been recorded.
				--]]
				tostring(boardIs("IsSmoke", c)),
				tostring(boardIs("IsFrozen", c)),
				tostring(boardIs("IsShield", c)),
				-- 2.11.27: the two that tell a half-broken tile from a
				-- whole one, side by side, because 2.10.96 used the
				-- wrong one of them for a year.
				tostring(boardIs("IsDamaged", c)),
				tostring(boardIs("IsCracked", c)))
		end)
	end

	--[[
		2.10.50: and then what the game itself says about this tile,
		which is the thing a sighted player gets by hovering it.
	--]]
	local words = full and ITBBoard.tileFull(c) or ITBBoard.tileBrief(c)
	if full then
		local tips = {}
		pcall(function() tips = ITBBoard.tileTips(c) or {} end)
		if #tips > 0 then
			LOGF("ITB Board: tile %s - the game's own tooltips: %s",
				label(c), table.concat(tips, " | "))
			words = words .. ". " .. table.concat(tips, " ")
		else
			LOGF("ITB Board: tile %s - the game has no tooltip for it",
				label(c))
		end
	end
	say(words)
end

local function jumpTo(team, which)
	if not inMission() then say("Not in a mission") return end

	local ok, ids = pcall(function()
		return extract_table(Board:GetPawns(team))
	end)
	if not ok or ids == nil or #ids == 0 then
		say((team == TEAM_MECH) and "No mechs" or "No vek")
		return
	end

	local key = (which == "mech") and "mechIndex" or "vekIndex"
	local i   = (ITBBoard[key] or 0) + 1
	if i > #ids then i = 1 end
	ITBBoard[key] = i

	local pawn = Board:GetPawn(ids[i])
	if pawn == nil then return end

	ITBBoard.cursor = pawn:GetSpace()
	sayf("%d of %d. %s", i, #ids, ITBBoard.tileBrief(ITBBoard.cursor))
end

function ITBBoard.nextMech() jumpTo(TEAM_MECH,  "mech") end
function ITBBoard.nextVek()  jumpTo(TEAM_ENEMY, "vek")  end

-- -------------------------------------------------------------- reports

local function pawnIdList(team)
	local ok, ids = pcall(function()
		return extract_table(Board:GetPawns(team))
	end)
	if ok and ids then return ids end
	return {}
end

--[[
	2.11.18: WHAT A UNIT IS GOES BESIDE ITS NAME, NOT AT THE END.

	    "2 vek.. Jelly_Health at F2,  flying. Firefly at D3."
	    "(gelly health shoud be the flying one)"

	It was the flying one, and the mod said so - pawns.lua gives
	Jelly_Health1 "Flying = true" and Firefly1 nothing of the kind. What
	he could not tell is WHICH vek the word belonged to, and the sentence
	is why. "flying" was tacked on after the health, and on that board
	the health came back unknown, so the line read

	    Jelly_Health at F2, health unknown, flying

	with the one fact he wanted floating at the end of a list, after a
	phrase that says nothing, one stop away from the next vek's name.
	2.11.3 already fixed the worse version of this, where the word ran
	into the next name with no stop at all.

	A word that describes a unit now sits next to that unit's name, where
	it cannot drift:

	    Jelly_Health, flying, at F2, 2 of 2. Firefly at D3, 3 of 3.

	and a health the game will not answer for is left out rather than
	read as "health unknown". The count leads the sentence instead of
	being an item in it, so "2 vek.." is "2 vek." once.

	Each vek also goes into the log with everything the mod asked the
	game about it, so a disagreement is settled by reading the line
	rather than by rebuilding the sentence from memory.
--]]
local function unitPhrase(pawn, extra)
	local who = pawnName(pawn)

	local marks = {}
	if pawnIs(pawn, "IsFlying") then marks[#marks + 1] = "flying" end
	--[[
		2.11.78: A UNIT THAT TAKES NO ORDERS SAYS SO.

		    "should the mod call the 2 robots veks?"

		No, and it does not - Mission_BotDefense:StartMission ends with
		pawn:SetTeam(TEAM_PLAYER), so the two Mine-Bots are on HIS
		team, and the vek list is Board:GetPawns(TEAM_ENEMY) straight
		from the game. His 16:19:45 read proves it: 4 vek, the
		Scorpions, the Scarab and the Beetle, with both bots left out.

		But they are not his to command either. pawns.lua marks them
		Neutral = true, which is the game's own word for a unit that
		acts on its own and cannot be ordered - the Mine-Bots, the
		supply train, the dam, the satellite rocket, the laser hazard.
		A list that gives a name, a tile and a health says nothing
		about that, and on a defence mission it is the fact that
		decides the whole battle: those two must survive and he cannot
		move them.

		Asked through trait(), which prefers the live Pawn:IsNeutral
		when the install has it and falls back to the definition's
		field when it does not - because a mission can turn it off
		mid-battle (mission_tanks.lua:21 does exactly that:
		SetNeutral(false) hands the Archive Tanks over to the player).
	--]]
	if trait(pawn, "IsNeutral", "Neutral") then
		marks[#marks + 1] = "neutral"
	end
	for _, m in ipairs(extra or {}) do marks[#marks + 1] = m end
	if #marks > 0 then
		who = who .. ", " .. table.concat(marks, ", ") .. ","
	end

	local bit = who .. " at " .. label(pawn:GetSpace())

	-- A health the game will not answer for is left out. "health
	-- unknown" is a phrase with nothing in it, and on his board it sat
	-- between the position and the word he was listening for.
	if pawnGet(pawn, "GetHealth") ~= nil then
		bit = bit .. ", " .. healthPhrase(pawn)
	end
	return bit
end

function ITBBoard.cursorPoint() return ensureCursor() end

local function sayUnitList(team, countWord, noneWord)
	if not inMission() then say("Not in a mission") return end

	local ids = pawnIdList(team)
	if #ids == 0 then say(noneWord) return end

	local lines = {}
	for _, id in ipairs(ids) do
		local pawn = Board:GetPawn(id)
		if pawn then
			local extra = {}
			if team == TEAM_MECH then
				local mv = pawnGet(pawn, "GetMoveSpeed")
				if mv then extra[#extra + 1] = "move " .. tostring(mv) end
			end
			lines[#lines + 1] = unitPhrase(pawn, extra)

			--[[
				2.11.78: mech and neutral go in the line too.

				Whether Board:GetPawns(TEAM_MECH) hands back the
				neutral units sitting on his own team - the two
				Mine-Bots, the satellite rocket - depends on whether
				TEAM_MECH and TEAM_PLAYER are the same number, and
				that is a C++ constant no script here can read. So
				rather than guess it, every unit the list finds now
				records what the game says it is, and the next mech
				read on a bot-defence board answers it outright.
			--]]
			LOGF("ITB Board: %s pawn %s - name %s, tile %s, health %s, "
				.. "flying %s, mech %s, neutral %s", countWord, tostring(id),
				tostring(pawnName(pawn)), tostring(label(pawn:GetSpace())),
				tostring(pawnGet(pawn, "GetHealth")),
				tostring(pawnIs(pawn, "IsFlying")),
				tostring(pawnIs(pawn, "IsMech")),
				tostring(trait(pawn, "IsNeutral", "Neutral")))
		end
	end

	--[[
		2.11.3: ONE UNIT PER SENTENCE.

		    "pressing e will confuse the veks: flying scorpian, in hornet"

		The lines were joined with a space and each one ends on a word,
		not on a stop, so the last word of one ran straight into the
		name of the next:

		    Scorpion at B2, 3 health, flying Hornet at C4, 2 health

		which is heard as a flying Hornet that is not there.
	--]]
	local sentence = string.format("%d %s. %s", #ids, countWord,
		table.concat(lines, ". "))
	LOGF("ITB Board: said - %s", sentence)
	say(sentence)
end

function ITBBoard.readUnits()
	sayUnitList(TEAM_MECH, "mechs", "No mechs on the board")
end

function ITBBoard.readEnemies()
	sayUnitList(TEAM_ENEMY, "vek", "No vek on the board")
end

--[[
	Where Vek will emerge next turn.

	The game marks those tiles (Board:IsSpawning). A mission that asks you
	to block spawning cannot be played without knowing where they are:
	standing a mech on such a tile blocks it, and the Vek underneath takes
	damage instead of surfacing.
--]]
--[[
	2.10.56: Board:IsSpawning HAS NEVER ONCE ANSWERED TRUE.

	    "ctrl+s keep telling me no veks are spawning although a new vek
	     appeard later"

	He is right, and it is worse than one mission: across every log
	this project has ever collected, that call has been read 182 times
	and come back false 182 times. Not once true. Meanwhile the game
	was plainly drawing its own warning on the same boards - his
	20 October log has VEK SPAWNING in a text burst at 20:19:52,
	20:22:07, 20:26:19, 20:29:17 and 20:30:59.

	So Ctrl S has never worked, and neither has the Enemies Emerge
	phase that is built on the same call. It returns false rather than
	nil, so nothing ever looked broken: the mod asked a question that
	always answers no and reported the answer faithfully.

	Three things change here.

	The call is no longer the only one asked. The game marks those
	tiles with a description of their own - TILE_TOOLTIPS carries both
	"emerging" ("Enemy emerging next turn. Can be blocked.") and
	"spawning" ("Vek will emerge here next turn...") - so whichever
	getter this install offers for a tile's mark is tried too, exactly
	as the teleport pads are.

	Which call answered is written down, so the next log settles it
	instead of another silent false.

	And when nothing answers but the game is drawing VEK SPAWNING, the
	mod now says THAT, rather than telling him no vek are coming while
	the screen says they are.
--]]
local SPAWN_MARKS = { emerging = true, spawning = true }
local spawnProbed = false

local function spawnAtTile(p)
	if boardIs("IsSpawning", p) then return "IsSpawning" end
	for _, fn in ipairs({ "GetTerrainIcon", "GetMarkSpaceDesc", "GetSpaceDesc" }) do
		local hit = false
		pcall(function()
			if cap(Board, "Board", fn) then
				local v = Board[fn](Board, p)
				if type(v) == "string" and SPAWN_MARKS[v] then hit = true end
			end
		end)
		if hit then return fn end
	end
	return nil
end

function ITBBoard.spawnPoints()
	local out = {}
	local how = nil
	pcall(function()
		local size = Board:GetSize()
		for y = 0, size.y - 1 do
			for x = 0, size.x - 1 do
				local p = Point(x, y)
				local by = spawnAtTile(p)
				if by ~= nil then
					how = how or by
					local who = boardGet("GetPawn", p)
					out[#out + 1] = { p = p, blocked = who ~= nil,
						by = who and pawnName(who) or nil }
				end
			end
		end
	end)

	if not spawnProbed then
		spawnProbed = true
		local bits = {}
		for _, fn in ipairs({ "IsSpawning", "GetTerrainIcon",
			"GetMarkSpaceDesc", "GetSpaceDesc" }) do
			bits[#bits + 1] = fn .. " "
				.. (cap(Board, "Board", fn) and "exists" or "not on this install")
		end
		LOGF("ITB Board: spawn scan - %d tile(s) found%s; calls available: %s",
			#out, how and (" via " .. how) or "", table.concat(bits, ", "))

		--[[
			2.10.57: AND WHAT GetTerrainIcon ACTUALLY SAYS.

			His 20:43 log answered the last question and asked a new
			one: of the four calls, only IsSpawning and GetTerrainIcon
			exist here, and neither found a spawn tile while the game
			was drawing VEK SPAWNING. So GetTerrainIcon does not return
			"emerging" or "spawning" - but it does return SOMETHING,
			and nobody has ever looked at what.

			Every non-empty icon on the board, once, with its tile. One
			line settles which word the game uses for a spawn, instead
			of a third round of guessing at names.
		--]]
		pcall(function()
			if not cap(Board, "Board", "GetTerrainIcon") then return end
			local seen = {}
			local size = Board:GetSize()
			for y = 0, size.y - 1 do
				for x = 0, size.x - 1 do
					local p = Point(x, y)
					local v = Board:GetTerrainIcon(p)
					if type(v) == "string" and v ~= "" then
						seen[#seen + 1] = label(p) .. "=" .. v
					end
				end
			end
			LOGF("ITB Board: terrain icons on this board: %s",
				(#seen > 0) and table.concat(seen, " ") or "none at all")
		end)
	end
	return out
end

--[[
	2.11.26: "VEK SPAWNING" IS A LEGEND, NOT A WARNING.

	    "in the last turn why pressing ctrl+s is saying that veks are
	     spawning but the mod.... that is not true, it's the last turn
	     and no more veks will be spawned"

	    12:37:56  Ctrl S found no spawn tile, but the game is drawing
	              its own VEK SPAWNING warning
	    12:38:07  turn phases this board will run - Fire Damage ->
	              NPC Actions

	No emerge phase, and the mod said the game disagreed with it. It
	did not. The string being matched is Space_Info_Vek_Spawning, a
	label in the tile-info box's key, and his log has it drawn beside
	every tile he touched all mission:

	    12:29:16  VEK SPAWNING | GRID | Ice Tile | Turns into Water ...
	    12:30:31  VEK SPAWNING | GRID | Ground Tile | No special effect.
	    12:36:59  VEK SPAWNING | GRID | Forest Tile | If damaged, lights
	              on Fire.

	An ice tile, a ground tile and a forest tile. None of them was a
	spawn point. It is the key to the icons, printed whatever is under
	the cursor, and 2.10.56 took it for a warning because at the time
	IsSpawning had never answered true and anything looked better than
	nothing.

	IsSpawning answers now - the same log has "spawn scan - 2 tile(s)
	found via IsSpawning" and three Ctrl S readings that found tiles -
	so the fall-back has nothing left to do except be wrong.

	The game's real per-tile message is a different string, and his log
	has that one too, on a tile that genuinely was spawning:

	    12:34:56  Spawn Tile | Vek will emerge here next turn. Any unit
	              blocking this space will take one damage.

	That is what is matched now. It says something about a tile rather
	than about the key.
--]]
function ITBBoard.spawnWarningUp()
	if ITBScreenText == nil or ITBScreenText.saying == nil then return false end
	local ok, line = pcall(ITBScreenText.saying, "will emerge here next turn")
	return (ok and line ~= nil) and true or false
end

function ITBBoard.readSpawns()
	if not inMission() then say("Not in a mission") return end

	local list = ITBBoard.spawnPoints()
	if #list == 0 then
		--[[
			2.10.56: the screen gets the last word over a call that has
			never once said yes.
		--]]
		if ITBBoard.spawnWarningUp() then
			LOG("ITB Board: Ctrl S found no spawn tile, but the game is "
				.. "drawing its own VEK SPAWNING warning")
			say("The game says vek are spawning, but the mod cannot find "
				.. "which tiles. The log says which calls were tried.")
			return
		end
		LOG("ITB Board: Ctrl S found no spawn tile and the game is not "
			.. "warning about any")
		say("No vek emerging next turn")
		return
	end

	LOGF("ITB Board: Ctrl S found %d spawn tile(s)", #list)

	local parts = { string.format("%d emerging next turn", #list) }
	for _, e in ipairs(list) do
		if e.blocked then
			parts[#parts + 1] = string.format("%s, blocked by %s", label(e.p), e.by)
		else
			parts[#parts + 1] = label(e.p) .. ", open"
		end
	end
	say(table.concat(parts, ". "))
end

--[[
	The tiles the environment is about to strike.

	Air support, lightning, volcanoes and tidal waves mark tiles a turn
	ahead, and those marks are as dangerous as any Vek attack - but they
	are drawn on the board and were never spoken. The game keeps them in
	the mission's environment: Locations is what will be hit, Planned is
	what is being lined up (environments.lua).
--]]
--[[
	1.47.0: the two named fields were not enough.

	The Airstrike mission marked its tiles on screen and this function
	returned nothing, so "t" never mentioned them. Rather than try a third
	field name and hope, the list is now found by shape: any field of the
	environment holding an array of points IS a tile list, whatever it is
	called. Locations and Planned are still preferred because their
	meaning is known; anything else is taken only if those are empty, and
	the field that answered is written to the log so the next report names
	it instead of leaving it to guesswork.
--]]

-- Is this value a point? Points are userdata here, tables in the harness.
-- 2.11.37: isPoint now lives at the top of the file, beside label, so
-- that queuedShot and the solver can both see it. A local referenced
-- above its own declaration is a nil global, and silently so inside a
-- pcall - which is the whole of the bug this build fixes.

-- An array of points, and how many.
local function pointList(v)
	if type(v) ~= "table" then return nil end
	local n = 0
	for _, q in ipairs(v) do
		if not isPoint(q) then return nil end
		n = n + 1
	end
	if n == 0 then return nil end
	return n
end

--[[
	The environment's readable name.

	The text key is the class name with a suffix: the Airstrike mission's
	own string table carries Env_Airstrike_CombatName = "AIR SUPPORT"
	(seen in the 1.46.0 log). The old code looked up the bare class name,
	which is not a key, so the name was always dropped.
--]]
local function environmentName(env, mission)
	--[[
		1.52.0: the class listing settled where the readable name lives.

		Every environment inherits CombatName and GetCombatName, and that
		is the string the game puts in the top bar - "TIDES", "AIR
		SUPPORT". Asking for it beats working the text key out from the
		class name, and it works for an environment this mod has never
		heard of.
	--]]
	local spoken
	pcall(function()
		if type(env.GetCombatName) == "function" then spoken = env:GetCombatName() end
		if type(spoken) ~= "string" or spoken == "" then spoken = env.CombatName end
	end)

	--[[
		2.11.37: "ENVIRONMENT" IS THE BASE CLASS'S PLACEHOLDER, NOT A NAME.

		    "in this last mission why ctrl+e is still saying environment
		     and not what it is this environment?"

		Because that mission's environment was Env_Cataclysm, and
		environments.lua line 4 gives every environment ever made:

		    Environment = {
		        Image = "", Text = "", Name = "", StratText = "",
		        CombatIcon = "", CombatName = "ENVIRONMENT", InQueue = true,

		His 22:55 class dump shows the inheritance exactly - level 0,
		Env_Cataclysm itself, carries CombatIcon and no CombatName;
		level 1, the base, carries CombatName. So env.CombatName
		resolved, to the placeholder, and 1.52.0 stopped there happy.

		ONE environment in the whole game declares its own:

		    CombatName = "LIGHTNING",   (missions/sand/mission_lightning.lua:17)

		which is the one that has always worked, and is why this went
		unnoticed. Every other environment has its name in the text
		file instead, keyed off the mission's Environment id:

		    Env_Cataclysm_CombatName = "CATACLYSM"
		    Env_Airstrike_CombatName = "AIR SUPPORT"
		    Env_Tides_CombatName     = "TIDES"
		    Env_SnowStorm_CombatName = "ICE STORM"
		    Env_Volcano_CombatName   = "VOLCANO"
		    Env_Belt_CombatName      = "CONVEYORS"
		    Env_Seismic_CombatName   = "CATACLYSM"
		    Env_FinalCombatName      = "CAVERNS"   <- no underscore, the
		                                              game's own typo

		So the placeholder is refused here, by comparing it with the
		base class rather than by writing the word down, and the id
		route below answers instead.
	--]]
	local base
	pcall(function()
		local E = rawget(_G, "Environment")
		if type(E) == "table" and type(E.CombatName) == "string" then
			base = E.CombatName
		end
	end)
	if type(spoken) == "string" and base ~= nil and spoken == base then
		spoken = nil
	end

	if type(spoken) == "string" and spoken ~= "" then
		local t = ITBScreenText and ITBScreenText.raw(spoken)
		if type(t) == "string" and t ~= "" and t ~= spoken then return t end
		return spoken
	end

	--[[
		2.11.37: and the same trap one field along. The base class gives
		every environment Name = "", so env.Name is a string on all of
		them and "is it a string" let the empty one through - after
		which id was "" and every key below it was "_CombatName" and
		friends, matching nothing. An empty default is not an id.
	--]]
	local id
	pcall(function()
		if type(env.Name) == "string" and env.Name ~= "" then id = env.Name end
	end)
	--[[
		1.48.0: the live object carries no Name - the 1.47.0 dump showed
		four fields and none of them was one. The mission does: its
		Environment field is the class name as a string, which is the
		stem of the text key the game itself uses
		(Env_Airstrike_CombatName = "AIR SUPPORT" in that same log).
	--]]
	if id == nil and mission ~= nil then
		pcall(function()
			if type(mission.Environment) == "string" then id = mission.Environment end
		end)
	end
	if id == nil then return nil end

	--[[
		_CombatName first: it is what the game puts in the combat bar,
		which is the name he is listening for. id .. "CombatName" with
		no underscore is there for Env_Final, whose key the game spells
		that way. _StratText is the island map's wording for the same
		environment and answers for anything the first two miss.
	--]]
	for _, key in ipairs({ id .. "_CombatName", id .. "CombatName",
	                       id .. "_StratText", id .. "_Name", id }) do
		local t = ITBScreenText and ITBScreenText.raw(key)
		if type(t) == "string" and t ~= "" and t ~= key then return t end
	end
	-- Env_Airstrike -> "Airstrike": readable enough to say out loud.
	local bare = id:gsub("^Env[_%w]-_", ""):gsub("^Environment_", "")
	if bare ~= "" and bare ~= id then return bare end
	return nil
end

local dumpedFor, lastEnvField = nil, nil

--[[
	Everything the environment object holds, written once per mission.

	When a field is missing the log has to say which fields DO exist, or
	the next round is another guess.
--]]
local function dumpEnvironment(m, env)
	local key = tostring(m)
	if dumpedFor == key then return end
	dumpedFor = key

	LOGF("ITB Board: environment object is %s", type(env))
	if type(env) ~= "table" then return end

	local n = 0
	for k, v in pairs(env) do
		n = n + 1
		if n > 60 then LOG("ITB Board: environment fields truncated at 60") break end
		local tv = type(v)
		local extra = ""
		if tv == "table" then
			local pts = pointList(v)
			extra = string.format(" (#%d%s)", #v, pts and ", points" or "")
			if pts and pts <= 12 then
				local bits = {}
				for _, q in ipairs(v) do bits[#bits + 1] = q.x .. "," .. q.y end
				extra = extra .. " [" .. table.concat(bits, " ") .. "]"
			end
		elseif tv == "string" or tv == "number" or tv == "boolean" then
			extra = " = " .. tostring(v)
		end
		LOGF("ITB Board: environment.%s : %s%s", tostring(k), tv, extra)
	end
	LOGF("ITB Board: environment has %d field(s)", n)

	--[[
		1.48.0: the instance held four fields and no Name, which means
		everything else - the class name, and whatever method knows the
		SHAPE of the strike - lives on the class behind the metatable,
		where pairs() cannot see it.

		This matters because the Airstrike marks five tiles on screen (a
		centre and its four neighbours, measured off the frame) while
		Locations holds only the centre. Rather than hard-code that
		shape for one environment and guess at the rest, the class is
		listed here so the next log names the call that knows it.
	--]]
	pcall(function()
		if type(m.Environment) == "string" then
			LOGF("ITB Board: mission.Environment = %s", m.Environment)
		end
		local mt = getmetatable(env)
		if type(mt) ~= "table" then
			LOGF("ITB Board: environment metatable is %s", type(mt))
			return
		end
		local idx = rawget(mt, "__index")
		LOGF("ITB Board: environment metatable __index is %s", type(idx))
		local seen, depth = {}, 0
		while type(idx) == "table" and depth < 4 do
			local names = {}
			for k, v in pairs(idx) do
				if not seen[k] then
					seen[k] = true
					names[#names + 1] = tostring(k) .. ":" .. type(v)
				end
			end
			table.sort(names)
			LOGF("ITB Board: environment class level %d: %s",
				depth, table.concat(names, " "))
			local up = getmetatable(idx)
			idx = (type(up) == "table") and rawget(up, "__index") or nil
			depth = depth + 1
		end
	end)
end

function ITBBoard.environmentTiles()
	local out, name, from = {}, nil, nil
	-- 2.11.63: the crack's route, which is not a strike. See below.
	local route, routeField = nil, nil

	pcall(function()
		local m = GetCurrentMission()
		local env = m and m.LiveEnvironment

		-- No live copy: the mission still names its environment class.
		if env == nil and m ~= nil and type(m.Environment) == "string" then
			env = rawget(_G, m.Environment)
		end
		if env == nil then return end

		dumpEnvironment(m, env)
		name = environmentName(env, m)
		if type(env) ~= "table" then return end

		local list, field
		for _, k in ipairs({ "Locations", "Planned" }) do
			if pointList(env[k]) then list, field = env[k], k break end
		end

		--[[
			2.11.63: PATH IS THE ROUTE, NOT THE STRIKE.

			    "in the deploiment phase, I pressed ctrl+e and it told
			     me that 10 tiles are going to be hit, after deploing
			     and starting the turn nothing happened to those
			     tiles!!! is this a mistake or the game is going to
			     tell me which tiles will be hit in the upcoming turns?"

			A mistake, and his 19:11 log has every part of it:

			    environment.Path : table (#10, points)
			      [2,7 3,7 3,6 4,6 4,5 4,4 4,3 4,2 4,1 4,0]
			    environment.Locations : table (#0)
			    environment.Planned : table (#0)
			    mission.Environment = Env_Seismic
			    environment tiles read from Path (10 tile(s)),
			      named CATACLYSM
			    MarkBoard marked 0 tile(s):

			Locations and Planned were both EMPTY, so the two fields
			that mean "about to be hit" said nothing was - which is
			exactly what he then saw happen. The fallback below took
			the longest tile-shaped field instead and found Path.

			Path is not a strike. mission_crack.lua:

			    Env_Seismic = Env_Attack:new{ Path = nil, Index = 1,
			                                  Ordered = true, ... }
			    function Env_Seismic:Start()
			        Env_Attack.Start(self)
			        self.Path = self:GetCrossPath()

			- the whole route the crack will travel, worked out once
			when the mission starts. What breaks is Locations, and
			Env_Attack:Plan() grows it ONE TILE A TURN:

			    self.Locations[#self.Locations + 1] =
			        self.Planned[#self.Locations + 1]

			and Plan had not run yet at deployment, which is why both
			were empty and the board had no marks.

			So Path is barred from the hit list entirely and handed
			back separately as what it is. The answer to his question
			is yes, the game does say where the crack is going - and
			that is worth hearing, just not as "ten tiles are about
			to be hit".
		--]]
		local ROUTE_ONLY = { Path = true }
		if list == nil then
			for k, v in pairs(env) do
				if ROUTE_ONLY[k] and pointList(v) then
					route, routeField = v, k
					break
				end
			end
		end

		-- Nothing under the known names: take any field shaped like a
		-- list of tiles, preferring the longest. A route is not one.
		if list == nil then
			local best, bestN = nil, 0
			for k, v in pairs(env) do
				local n = pointList(v)
				if n and n > bestN and not ROUTE_ONLY[k] then
					best, bestN, field = v, n, k
				end
			end
			list = best
		end
		if list == nil then return end

		from = field
		for _, q in ipairs(list) do
			if isPoint(q) then out[#out + 1] = q end
		end
	end)

	local routeTiles = nil
	if route ~= nil then
		routeTiles = {}
		for _, q in ipairs(route) do
			if isPoint(q) then routeTiles[#routeTiles + 1] = q end
		end
	end

	if #out > 0 and from ~= lastEnvField then
		lastEnvField = from
		LOGF("ITB Board: environment tiles read from %s (%d tile(s)), named %s",
			tostring(from), #out, tostring(name))
	elseif #out == 0 and routeTiles ~= nil and lastEnvField ~= routeField then
		lastEnvField = routeField
		LOGF("ITB Board: nothing is marked to be hit; %s holds a %d tile "
			.. "route for %s, which is where the effect is travelling, "
			.. "not what it strikes this turn",
			tostring(routeField), #routeTiles, tostring(name))
	end

	return out, name, routeTiles
end

--[[
	Does this mission have an environment at all?

	Fire and acid are dangerous too, so a tile may carry the danger mark
	with no environment anywhere near it. Nothing is blamed on an
	environment that does not exist.
--]]
--[[
	2.11.25: EVERY MISSION HAS AN ENVIRONMENT. MOST OF THEM ARE Env_Null.

	    "it says environment at 1st but there is no environment here"

	    12:09:32  ITB Board: mission.Environment = Env_Null

	He is right and the log said so. missions/missions.lua gives the
	base mission

	    Environment = "Env_Null",
	    LiveEnvironment = Env_Null,

	so LiveEnvironment is never nil and the old test - "is there one at
	all" - was true on every board in the game. Ctrl A has been
	announcing an environment phase on boards that have no environment
	since the day it was written.

	The game's own discriminator is one field. environments.lua:

	    Environment = { ... InQueue = true, ... }
	    Env_Null = Environment:new{ InQueue = false, }

	InQueue is whether the environment takes a turn, which is exactly
	the question being asked.
--]]
function ITBBoard.hasEnvironment()
	local present, name = false, nil
	pcall(function()
		local m = GetCurrentMission()
		local env = m and m.LiveEnvironment
		if env == nil and m ~= nil and type(m.Environment) == "string" then
			env = rawget(_G, m.Environment)
		end
		if env == nil then return end
		if env.InQueue == false then return end
		present = true
		name = environmentName(env, m)
	end)
	return present, name
end

--[[
	WATCHING THE GAME DRAW ITS OWN MARKS.

	1.49.0. The Airstrike puts five tiles on screen - a centre and its
	four neighbours, measured off the frame - while LiveEnvironment holds
	only the centre, so reading the mission's list can never give more
	than one tile. The shape is not in the data the mod could reach.

	The game, though, marks every one of those tiles on the board each
	frame; that is why they are visible. So instead of guessing the shape
	of an air strike, and then of a tidal wave, and then of a lightning
	storm, the mod listens to the marking itself and takes the tiles the
	game actually paints. That works for an environment nobody has
	thought about yet, and for mods that add their own.

	This is done carefully, because it reaches into the engine's own
	method table:

	  * nothing is wrapped unless getmetatable(Board).__index turns out
	    to be a real table holding real functions - otherwise the mod
	    writes what it found to the log and carries on as before;
	  * each wrapper does nothing but note a point and call the original,
	    so the game's behaviour is unchanged;
	  * wrapping happens once, guarded by a stamp on the function.

	Vek attacks are marked by the same calls, so they have to be told
	apart: the game flags a Vek's target with IsTargeted, and it does not
	flag an environment tile that way. A captured tile that is not
	targeted is the environment's.
--]]

local MARK_CALLS = {
	"MarkSpaceImage", "MarkSpaceDamage", "MarkSpaceColor",
	"MarkSpaceSimpleColor", "MarkSpaceDesc", "MarkSpaceHealth",
}

--[[
	The record lives on a global, not a file local.

	The loader re-runs this file whenever mods reload, which would give
	the module a fresh empty table while the wrappers already installed
	kept writing to the old one - a capture that silently fed nothing.
	One shared table, found or created, keeps both ends talking.
--]]
if rawget(_G, "ITB_SPEECH_MARKS") == nil then
	ITB_SPEECH_MARKS = { seen = {}, stamp = -1, wrapped = false }
end
local MARKS = ITB_SPEECH_MARKS

local captureState = nil        -- nil untried, true installed, false refused

local function noteMark(call, p, extra)
	local now = os.clock()
	-- A fresh frame: anything older than a few frames is last frame's.
	if (now - MARKS.stamp) > 0.25 then MARKS.seen = {} end
	MARKS.stamp = now
	local key = p.x .. "," .. p.y
	if MARKS.seen[key] == nil then
		MARKS.seen[key] = { x = p.x, y = p.y, by = call, extra = extra }
	end
end

function ITBBoard.installMarkCapture()
	if captureState ~= nil then return captureState end
	if Board == nil then return nil end        -- not in a mission yet
	captureState = false

	-- Already wrapped by an earlier load of this file: the wrappers write
	-- into the shared table, so the capture is live and must not be
	-- installed a second time.
	if MARKS.wrapped then
		captureState = true
		LOG("ITB Board: mark watch already in place from an earlier load")
		return true
	end

	local mt = getmetatable(Board)
	if type(mt) ~= "table" then
		LOGF("ITB Board: Board's metatable is %s, cannot watch its marks", type(mt))
		return false
	end
	local idx = rawget(mt, "__index")
	if type(idx) ~= "table" then
		LOGF("ITB Board: Board's __index is %s, cannot watch its marks", type(idx))
		return false
	end

	-- One listing of what Board can actually do, so later questions are
	-- answered from the log instead of from guesswork.
	local names = {}
	for k, v in pairs(idx) do names[#names + 1] = tostring(k) .. ":" .. type(v) end
	table.sort(names)
	LOGF("ITB Board: Board offers %d entries: %s", #names, table.concat(names, " "))

	local wrapped = {}
	for _, call in ipairs(MARK_CALLS) do
		local orig = rawget(idx, call)
		if type(orig) == "function" then
			rawset(idx, call, function(self, a, b, ...)
				pcall(function()
					local p = a
					if type(p) == "table" or type(p) == "userdata" then
						if p.loc ~= nil then p = p.loc end     -- a SpaceDamage
						if type(p.x) == "number" then
							noteMark(call, p, type(b) == "string" and b or nil)
						end
					end
				end)
				return orig(self, a, b, ...)
			end)
			wrapped[#wrapped + 1] = call
		end
	end

	if #wrapped == 0 then
		LOG("ITB Board: none of the mark calls are on Board, marks cannot be watched")
		return false
	end

	MARKS.wrapped = true
	captureState = true
	LOGF("ITB Board: watching %s", table.concat(wrapped, ", "))
	return true
end

--[[
	ASKING THE ENVIRONMENT TO SHOW ITS OWN TILES. One route for all of them.

	1.52.0, and this replaces the guesswork for every environment at once.

	Two things came out of the Tides log. The first killed the previous
	plan: "Board's __index is function, cannot watch its marks" - the
	engine's board does not keep its methods in a table, so they cannot be
	wrapped. The second made it unnecessary. The environment's class was
	listed in full, and alongside ApplyEffect, Plan and IsEffect sits:

	    MarkBoard:function

	That is the routine the game runs every frame to paint the warning
	onto the board. Whatever an environment is - tides, an air strike,
	lightning, a volcano, something a mod invented tomorrow - MarkBoard
	is what draws its tiles, so MarkBoard is the one place that always
	knows them.

	The Tides instance carries no data at all - "environment has 0
	field(s)", no Locations, no Planned - which is exactly why reading
	fields could never work for it and why the mod said nothing.

	So the mod runs MarkBoard itself and watches where it marks. The
	engine's board cannot be patched, but MarkBoard does not hold a
	reference to it: it looks up the global Board every time. That global
	is ordinary Lua. For the length of one call it is swapped for a stand
	-in that answers every question by passing it to the real board, and
	notes the tiles when asked to mark one. Marks are recorded and NOT
	passed on, so the call paints nothing and changes nothing - the real
	draw loop marks the same tiles on the next frame regardless.

	The swap and the restore sit either side of a single pcall, so the
	real board goes back even if MarkBoard throws.
--]]

local function isMarkCall(name)
	return type(name) == "string" and name:sub(1, 4) == "Mark"
end

local function recordingBoard(real, sink)
	return setmetatable({}, {
		__index = function(_, k)
			local v = real[k]
			if type(v) ~= "function" then return v end
			if isMarkCall(k) then
				return function(_, a)
					pcall(function()
						local p = a
						if type(p) == "table" or type(p) == "userdata" then
							if p.loc ~= nil then p = p.loc end
							if type(p.x) == "number" and type(p.y) == "number" then
								sink[p.x .. "," .. p.y] = { x = p.x, y = p.y, by = k }
							end
						end
					end)
					-- Deliberately not forwarded: this call is a question,
					-- not a redraw.
				end
			end
			return function(_, ...) return v(real, ...) end
		end,
		__newindex = function(_, k, val) real[k] = val end,
	})
end

local markBoardState = nil        -- nil untried, true works, false refused

function ITBBoard.environmentByMarkBoard()
	local out = {}
	if markBoardState == false then return out end

	local env, fn
	pcall(function()
		local m = GetCurrentMission()
		env = m and m.LiveEnvironment
		if env ~= nil then fn = env.MarkBoard end
	end)
	if type(fn) ~= "function" then
		if markBoardState == nil then
			markBoardState = false
			LOGF("ITB Board: the environment has no MarkBoard (%s), so its tiles "
				.. "cannot be asked for", type(fn))
		end
		return out
	end

	local sink = {}
	local real = Board
	local okMark, err
	Board = recordingBoard(real, sink)
	okMark, err = pcall(function() env:MarkBoard() end)
	Board = real

	if not okMark then
		markBoardState = false
		LOGF("ITB Board: MarkBoard would not run (%s); falling back to the "
			.. "mission's own list", tostring(err))
		return out
	end

	local names = {}
	for _, e in pairs(sink) do out[#out + 1] = Point(e.x, e.y) end
	table.sort(out, function(a, b)
		if a.y ~= b.y then return a.y > b.y end
		return a.x > b.x
	end)
	for i = 1, #out do names[i] = label(out[i]) end

	if markBoardState == nil then markBoardState = true end
	LOGF("ITB Board: MarkBoard marked %d tile(s): %s", #out, table.concat(names, " "))
	return out
end

--[[
	The tiles the game marked this frame that no Vek is targeting.

	Returned with whatever the game used to mark them, which is how the
	log can later say "the air strike is drawn with tile_airstrike.png"
	rather than leaving it a mystery.
--]]
--[[
	The full extent of the environment, grown from the tile it names.

	The mission's list is the seed - one tile for an air strike, the
	right one. Whatever the game used to paint that tile is the
	environment's own marker, and every other tile painted with the SAME
	marker this frame belongs to the same effect. Nothing here needs to
	know what an air strike looks like, or that tides and lightning exist:
	the game supplies both the seed and the marker.

	A mech's movement range is painted with a different marker, so it
	cannot be mistaken for the strike even when it overlaps it - which is
	what went wrong when this was a simple count.
--]]
function ITBBoard.capturedEnvironmentTiles(seeds)
	local out = {}
	if captureState ~= true then return out end
	if (os.clock() - MARKS.stamp) > 1.0 then return out end
	if type(seeds) ~= "table" or #seeds == 0 then return out end

	local wanted, seedKeys = {}, {}
	for _, q in ipairs(seeds) do
		local key = q.x .. "," .. q.y
		seedKeys[key] = true
		local e = MARKS.seen[key]
		if e then wanted[tostring(e.by) .. "|" .. tostring(e.extra)] = true end
	end
	if next(wanted) == nil then
		LOG("ITB Board: the environment's own tile was not among the drawn marks, "
			.. "so its marker is unknown and the capture is not used")
		return out
	end

	--[[
		Aiming a weapon or planning a move paints the board too - the
		reachable tiles, the blast of the shot being considered - and
		none of that is the environment. While the player is in either
		mode the capture is ignored entirely.
	--]]
	if ITBWeapons and ITBWeapons.mode ~= nil then
		LOG("ITB Board: a weapon is being aimed, so the drawn marks are not read "
			.. "as the environment")
		return out
	end
	if ITBDeploy and ITBDeploy.isActive and ITBDeploy.isActive() then return out end

	local names, marker = {}, nil
	for key, e in pairs(MARKS.seen) do
		local sig = tostring(e.by) .. "|" .. tostring(e.extra)
		local p = Point(e.x, e.y)
		if wanted[sig] and (seedKeys[key] or boardIs("IsTargeted", p) ~= true) then
			out[#out + 1] = p
			names[#names + 1] = label(p)
			marker = marker or sig
		end
	end
	if #out == 0 then return out end

	-- pairs() comes out in no order; read them A to H, 1 to 8 instead.
	table.sort(out, function(a, b)
		if a.y ~= b.y then return a.y > b.y end
		return a.x > b.x
	end)
	for i = 1, #out do names[i] = label(out[i]) end

	LOGF("ITB Board: the environment is drawn with %s; %d tile(s) carry it: %s",
		tostring(marker), #out, table.concat(names, " "))
	return out
end

-- Worked out once a second: reading a row of tiles rebuilt this list for
-- every single tile.
local marksCache, marksAt = {}, -1e9   -- a clock, so far enough back to be stale

--[[
	The tiles the board itself has flagged as dangerous without flagging
	them as targeted.

	The second route to the same answer, and the one that does not depend
	on finding the right field inside the environment object. A Vek attack
	is always marked targeted; an air strike, a lightning bolt or a tidal
	wave is not. So in a mission that has an environment, a danger mark
	with no target mark is the environment's.
--]]
function ITBBoard.environmentMarkedTiles()
	local out = {}
	pcall(function()
		if not select(1, ITBBoard.hasEnvironment()) then return end
		local size = Board:GetSize()
		for y = 0, size.y - 1 do
			for x = 0, size.x - 1 do
				local p = Point(x, y)
				if boardIs("IsDangerous", p) == true
					and boardIs("IsTargeted", p) ~= true then
					out[#out + 1] = p
				end
			end
		end
	end)
	return out
end

-- Whichever route answers: the environment's own list first, the board's
-- marks second.
function ITBBoard.environmentAll()
	pcall(ITBBoard.installMarkCapture)

	local tiles, name, route = ITBBoard.environmentTiles()

	--[[
		Asking the environment first. It is the only route that works for
		an environment holding no data of its own, and it is right for
		the ones that do.
	--]]
	local asked = {}
	pcall(function() asked = ITBBoard.environmentByMarkBoard() end)
	if #asked > 0 then
		local _, n0 = ITBBoard.hasEnvironment()
		return asked, name or n0, "the environment's own MarkBoard"
	end

	--[[
		The marks the game painted beat the mission's list whenever they
		cover more ground, because the list holds the centre of an air
		strike and the screen holds the whole of it. The list still wins
		when the capture is not running, and it still supplies the name.
	--]]
	local painted = ITBBoard.capturedEnvironmentTiles(tiles)
	if #painted > #tiles then
		local _, n2 = ITBBoard.hasEnvironment()
		return painted, name or n2, "the marks the game drew"
	end

	if #tiles > 0 then return tiles, name, "the mission's own list" end

	local fromBoard = ITBBoard.environmentMarkedTiles()
	if #fromBoard > 0 then
		local _, n2 = ITBBoard.hasEnvironment()
		LOGF("ITB Board: environment list empty, but %d tile(s) are marked "
			.. "dangerous and not targeted - using those", #fromBoard)
		return fromBoard, name or n2, "the board's own marks"
	end
	--[[
		2.11.63: nothing is marked, and the route is the fourth value
		so readEnvironment can say where the effect is heading
		without ever calling it a strike.
	--]]
	return tiles, name, nil, route
end

function ITBBoard.environmentMarks()
	local now = os.clock()
	if (now - marksAt) < 1 then return marksCache end

	local marks = {}
	for _, q in ipairs(ITBBoard.environmentAll()) do
		marks[q.x .. "," .. q.y] = true
	end
	marksCache, marksAt = marks, now
	return marks
end

function ITBBoard.readEnvironment()
	if not inMission() then say("Not in a mission") return end

	local tiles, name, how, route = ITBBoard.environmentAll()
	if how then LOGF("ITB Board: Ctrl E read %d tile(s) from %s", #tiles, how) end

	-- Whichever route answered, read them A to H and 1 to 8.
	pcall(function()
		table.sort(tiles, function(a, b)
			if a.y ~= b.y then return a.y > b.y end
			return a.x > b.x
		end)
	end)
	if #tiles == 0 then
		local present, n = ITBBoard.hasEnvironment()
		if not present then say("This mission has no environment effect") return end

		--[[
			2.11.63: and where it is going, when the game says so.

			Nothing is marked - which is the honest answer and the
			one he watched come true - but Env_Seismic keeps the
			whole route in Path, and Env_Attack:Plan takes one tile
			of it per turn. Saying so turns a dead end into the
			thing he actually asked for.
		--]]
		local tail = ""
		if route ~= nil and #route > 0 then
			local where = {}
			for _, q in ipairs(route) do where[#where + 1] = label(q) end
			tail = string.format(". It travels %s, about one tile a turn",
				table.concat(where, ", "))
		end
		say((name or n or "The environment") .. ", nothing marked this turn"
			.. tail)
		return
	end

	local where = {}
	for _, q in ipairs(tiles) do
		local bit = label(q)
		local pawn = boardGet("GetPawn", q)
		if pawn then bit = bit .. ", " .. pawnName(pawn)
		elseif boardIs("IsBuilding", q) then bit = bit .. ", building" end
		where[#where + 1] = bit
	end

	sayf("%s will hit %d %s. %s", name or "The environment", #tiles,
		(#tiles == 1) and "tile" or "tiles", table.concat(where, ". "))
end

--[[
	Units that belong to neither side.

	A train, a supply pod, a rock, a civilian building's occupant: the
	mission's own pieces. "Defend the Train" is unplayable without knowing
	where the train is, and until now nothing listed it - the mech reader
	covers TEAM_MECH and the vek reader TEAM_ENEMY, and the train (pawn 69,
	Train_Pawn, in the 0.95.0 log) is on neither.
--]]
--[[
	Select whatever is standing on the cursor's tile.

	Some units are yours to command but are not mechs, and the mech keys
	do not reach them. The Terraformer is the clear case: the game gives
	it DefaultTeam = TEAM_PLAYER and a skill of its own,
	Terraformer_Attack, whose effect takes a target and works out a
	DIRECTION from it (missions/sand/mission_terraform.lua) - so it is
	selected and aimed exactly like a mech, and a mission asks you to do
	just that.

	The game has no Lua call to select a pawn, so its tile is clicked, the
	way the deployment tiles already are.
--]]
function ITBBoard.selectHere()
	if not inMission() then say("Not in a mission") return end

	local p = ITBBoard.cursor
	local pawn = p and boardGet("GetPawn", p)
	if pawn == nil then
		say("Nothing on this tile to select")
		return
	end

	sayf("Selecting %s", pawnName(pawn))
	ITBBoard.clickTile(p)

	modApi:scheduleHook(500, function()
		pcall(function()
			local now = Board:GetSelectedPawn()
			if now then
				sayf("%s selected. W lists its weapons, then aim with the arrows and press Y.",
					pawnName(now))
			else
				say("It did not select. Put the cursor on it and press Shift F9.")
			end
		end)
	end)
end

function ITBBoard.readObjects()
	if not inMission() then say("Not in a mission") return end

	local mine, theirs = {}, {}
	pcall(function()
		for _, id in ipairs(extract_table(Board:GetPawns(TEAM_MECH))) do mine[id] = true end
		for _, id in ipairs(extract_table(Board:GetPawns(TEAM_ENEMY))) do theirs[id] = true end
	end)

	local parts = {}

	pcall(function()
		for _, id in ipairs(extract_table(Board:GetPawns(TEAM_ANY or -1))) do
			if not mine[id] and not theirs[id] then
				local pawn = Board:GetPawn(id)
				if pawn then
					local bit = pawnName(pawn) .. " at " .. label(pawn:GetSpace())
					local hp = pawnGet(pawn, "GetHealth")
					if hp then bit = bit .. ", health " .. tostring(hp) end
					parts[#parts + 1] = bit
				end
			end
		end
	end)

	-- Time pods and shields sit on the board as tiles rather than units.
	pcall(function()
		local size = Board:GetSize()
		local shields = {}
		for y = 0, size.y - 1 do
			for x = 0, size.x - 1 do
				local p = Point(x, y)
				if boardIs("IsPod", p) then
					parts[#parts + 1] = "time pod at " .. label(p)
				end
				if boardIs("IsShield", p) then
					local what = label(p)
					if boardIs("IsBuilding", p) then
						what = what .. ", a building"
					else
						local who = boardGet("GetPawn", p)
						if who then what = what .. ", " .. pawnName(who) end
					end
					shields[#shields + 1] = what
				end
			end
		end
		if #shields > 0 then
			parts[#parts + 1] = string.format("%d shielded: %s",
				#shields, table.concat(shields, ", "))
		end
	end)

	--[[
		2.0.1: the same list, in the log, with the game's own words for
		each one.

		A board of tiles carrying a red beam was reported as "not
		readable", and nothing in any log said what was standing on them -
		so there was no way to tell whether the mod could not see them or
		could not name them. This prints every pawn that is neither mine
		nor a vek with its type, its team and the flags the game has set
		on its tile, which answers that in one key press.
	--]]
	pcall(function()
		local dump = {}
		for _, id in ipairs(extract_table(Board:GetPawns(TEAM_ANY or -1))) do
			if not mine[id] and not theirs[id] then
				local pawn = Board:GetPawn(id)
				if pawn then
					local sp = pawn:GetSpace()
					local okT, ptype = pcall(function() return tostring(pawn:GetType()) end)
					dump[#dump + 1] = string.format(
						"%s type=%s team=%s name=%q hp=%s targeted=%s dangerous=%s",
						label(sp), okT and ptype or "?",
						tostring(pawnGet(pawn, "GetTeam")),
						pawnName(pawn), tostring(pawnGet(pawn, "GetHealth")),
						tostring(boardIs("IsTargeted", sp)),
						tostring(boardIs("IsDangerous", sp)))
				end
			end
		end
		LOGF("ITB Board: other objects on the board: %s",
			(#dump > 0) and table.concat(dump, " | ") or "none")
	end)

	if #parts == 0 then
		say("Nothing else on the board")
	else
		sayf("%d other thing%s. %s", #parts, (#parts == 1) and "" or "s",
			table.concat(parts, ". "))
	end
end

function ITBBoard.readThreats()
	if not inMission() then say("Not in a mission") return end

	local ids   = pawnIdList(TEAM_ENEMY)
	local lines = {}       -- the attacks themselves
	local lineTargetKey = {} -- 2.10.17: the tile each line is about
	local lineOwner = {}   -- 2.16.0: the unit each line is about
	local tileBits = nil   -- 2.16.0: the marked tiles, one by one
	local extras = {}      -- everything else worth knowing
	local attacker = {}    -- tile -> the unit attacking it

	for _, id in ipairs(ids) do
		local pawn = Board:GetPawn(id)
		if pawn then
			local okq, q = pcall(function() return pawn:GetQueued() end)

			if okq and q ~= nil and q.piTarget ~= nil then
				--[[
					A pushed vek attacks from where it now stands.

					The queued attack keeps the origin and target it had
					when it was made, so after a push the recorded target is
					where the attack WOULD have landed. The game re-aims it
					from the new position, keeping the same direction and
					reach, so the real target moves by however far the vek
					was pushed. Reporting the old tile is worse than useless
					- it is exactly the tile that is now safe.
				--]]
				local here = pawn:GetSpace()
				local target = q.piTarget
				local pushed = false

				if q.piOrigin ~= nil and here ~= nil
					and (q.piOrigin.x ~= here.x or q.piOrigin.y ~= here.y) then
					target = Point(here.x + (q.piTarget.x - q.piOrigin.x),
					               here.y + (q.piTarget.y - q.piOrigin.y))
					pushed = true
					LOGF("ITB Board: %s was pushed from %s to %s, attack re-aimed %s -> %s",
						pawnName(pawn), label(q.piOrigin), label(here),
						label(q.piTarget), label(target))
				end

				local bit = string.format("%s at %s attacks %s%s",
					pawnName(pawn), label(here), label(target),
					pushed and " (re-aimed after being pushed)" or "")

				-- Who is attacking this tile, taken from the very data
				-- this line was built from. Attribution used a different
				-- call, GetQueuedTarget, which returned nothing here - so
				-- B3 and D3 were both described and then listed again as
				-- "source unknown" (1.13.0 session).
				attacker[target.x .. "," .. target.y] = pawnName(pawn)

				q = { piTarget = target, piOrigin = here,
					piQueuedSkill = q.piQueuedSkill, iQueuedSkill = q.iQueuedSkill }

				local victim = boardGet("GetPawn", q.piTarget)
				if victim then
					bit = bit .. ", hitting " .. pawnName(victim)
				elseif boardIs("IsBuilding", q.piTarget) then
					bit = bit .. ", hitting a building"
				end

				local dmg = nil
				pcall(function()
					local wid   = pawn:GetQueuedWeapon()
					local skill = wid and rawget(_G, wid)
					if type(skill) ~= "table" then return end

					local oldPawn = rawget(_G, "Pawn")
					_G.Pawn = pawn

					local okfx, fx = pcall(function()
						return skill:GetSkillEffect(
							q.piOrigin or pawn:GetSpace(), q.piTarget)
					end)

					if okfx and fx ~= nil then
						local total = 0
						for i = 1, fx.effect:size() do
							local sd = fx.effect:index(i)
							if sd.loc ~= nil
								and sd.loc.x == q.piTarget.x
								and sd.loc.y == q.piTarget.y
								and type(sd.iDamage) == "number"
								and sd.iDamage > 0 then
								total = total + sd.iDamage
							end
						end
						if total > 0 then dmg = total end
					end

					_G.Pawn = oldPawn
				end)

				if dmg then bit = bit .. string.format(", damage %d", dmg) end
				lines[#lines + 1] = bit
				lineTargetKey[#lines] = target.x .. "," .. target.y
				lineOwner[bit] = id
			end
		end
	end

	--[[
		Every tile the game itself has marked, taken FIRST.

		This is the ground truth a sighted player reads straight off the
		board, and it does not depend on being able to interrogate a Vek.
		It used to be gathered last, after the mod had already announced
		which Vek were idle - so the two disagreed out loud.
	--]]
	--[[
		1.47.0: both questions are asked, not just the first one that
		answers.

		The old line read IsTargeted and only fell back to IsDangerous
		when IsTargeted was missing. IsTargeted exists on this install and
		answers false for an air support tile, so IsDangerous - the one
		that knows about environment marks - was never reached. The
		Airstrike log proves it: 2 marked tiles found, both Vek, while the
		screen showed the air support crosshairs as well.
	--]]
	local marked, markedList = {}, {}
	local nTargeted, nDangerous = 0, 0
	pcall(function()
		local size = Board:GetSize()
		for y = 0, size.y - 1 do
			for x = 0, size.x - 1 do
				local p = Point(x, y)
				local targeted  = boardIs("IsTargeted", p) == true
				local dangerous = boardIs("IsDangerous", p) == true
				if targeted  then nTargeted  = nTargeted + 1 end
				if dangerous then nDangerous = nDangerous + 1 end
				if targeted or dangerous then
					marked[#marked + 1] = { p = p, targeted = targeted }
					markedList[#markedList + 1] = p
				end
			end
		end
	end)
	LOGF("ITB Board: marked sweep - %d targeted, %d dangerous, %d tiles in all",
		nTargeted, nDangerous, #markedList)

	--[[
		2.10.17: THE QUEUE IS THE GAME'S ANSWER. IT IS NOT THROWN AWAY.

		    "the order of the attacks is true? ... I want threat to rely
		     only on the board so no wrong info are given"

		What stood here read:

		    if #marked > 0 and #lines > 0 then
		        ... "the marks are current, the queue is not" ...
		        lines = {}
		        attacker = {}

		- and his 09:00:53 log is that line doing its work:

		    2 marked tile(s) on the board, so the 2 queued line(s) are
		      dropped - the marks are current, the queue is not

		Two queued attacks, read out of the game's own memory through
		memedit, with the attacker, the origin, the target and the damage
		in each - deleted, so the mod could go and guess from the marks
		instead and come back with three attackers for two tiles.

		The reason that discard was written is real but narrow: a queued
		attack keeps the origin and target it had when it was made, so a
		vek that has since been PUSHED has a stale target. That case is
		handled thirty lines above - the attack is re-aimed from where the
		vek now stands - and it was handled before this discard was added.

		So the marks still decide WHICH tiles are threatened, because that
		is what the player sees. The queue decides WHO, wherever the two
		agree. A queued line whose target is not marked is the stale case
		the discard was afraid of, and only that line is dropped.
	--]]
	if #marked > 0 and #lines > 0 then
		local isMarked = {}
		for _, m in ipairs(marked) do isMarked[m.p.x .. "," .. m.p.y] = true end

		local kept, dropped = {}, 0
		for i, bit in ipairs(lines) do
			local key = lineTargetKey[i]
			if key == nil or isMarked[key] then
				kept[#kept + 1] = bit
			else
				dropped = dropped + 1
				if key then attacker[key] = nil end
				LOGF("ITB Board: dropping a queued line the board does not "
					.. "mark - %s", bit)
			end
		end
		LOGF("ITB Board: %d marked tile(s), %d queued line(s): %d kept, "
			.. "%d dropped as stale",
			#marked, #lines, #kept, dropped)
		lines = kept
	end

	-- What each mark is, worked out from the game's own damage maths.
	local explained = {}
	if #markedList > 0 then
		LOGF("ITB Board: %d marked tile(s); working out what causes them", #markedList)
		explained = explainMarks(markedList)
	end

	--[[
		2.10.82: AND THE EGGS, WHICH DAMAGE NOTHING AND ARE STILL A THREAT.

		    "the web eggs were not webbing alternative tiles so my mechs
		     were able to move, is it the normal behavior or there is a
		     bug ?"

		Normal: the webbing is commented out in the game's own
		WebeggHatch1 and all the egg does is hatch. But an egg damages
		no tile, so it marked nothing, so T said nothing about it - and
		a vek arriving next turn is worth a sentence. The skill names
		what it will become and explainMarks hands it back.
	--]]
	if type(explained) == "table" and type(explained.hatching) == "table" then
		local eggs = {}
		for _, e in ipairs(explained.hatching) do
			eggs[#eggs + 1] = string.format("%s at %s becomes a %s",
				e.name, e.at, e.into)
		end
		if #eggs > 0 then
			extras[#extras + 1] = string.format("%d hatching next turn: %s",
				#eggs, table.concat(eggs, ", "))
		end
	end

	--[[
		Two more kinds of threat, both as damaging as a queued attack and
		neither of them a Vek: the environment's marked tiles, and the Vek
		about to emerge.
	--]]
	local envTiles, envName = ITBBoard.environmentAll()
	if #envTiles > 0 then
		--[[
			Only worth a line of its own if the tile list below does not
			already cover it. When the board has marked the strike tiles
			they are read out one by one, and a summary on top of that is
			the same news twice.
		--]]
		local inMarks = {}
		for _, m in ipairs(marked) do inMarks[m.p.x .. "," .. m.p.y] = true end
		local unseen = 0
		for _, q in ipairs(envTiles) do
			if not inMarks[q.x .. "," .. q.y] then unseen = unseen + 1 end
		end
		if unseen > 0 then
			extras[#extras + 1] = string.format("%s will hit %d %s, Ctrl E lists them",
				envName or "the environment", #envTiles, (#envTiles == 1) and "tile" or "tiles")
		end
	end

	--[[
		Vek that are not attacking this turn.

		A count that misses them does not match what a sighted player
		sees, and one of them matters a great deal: a Psion gives every
		other Vek an advantage just by being alive - armour, health,
		regeneration - and it never queues an attack of its own, so it
		appeared nowhere. Killing the Psion is often the whole turn.
	--]]
	local idle = {}
	pcall(function()
		for _, id in ipairs(extract_table(Board:GetPawns(TEAM_ENEMY))) do
			local pawn = Board:GetPawn(id)
			if pawn then
				local okq, q = pcall(function() return pawn:GetQueued() end)
				local attacking = okq and q ~= nil and q.piTarget ~= nil

				--[[
					"Not attacking" has to be earned.

					The queue is unreadable on this install, so EVERY Vek
					looked idle - the 1.34.0 session heard "1 not
					attacking: Firefly at D6" in the same breath as "D8, a
					building" being marked, by the same Firefly. A Vek
					whose weapon reaches a marked tile is attacking,
					whatever the queue says.
				--]]
				if not attacking then
					local who = ITBBoard.pawnName(pawn)
					--[[
						2.10.2: every attacker on the tile, not just the
						one whose name happened to land in e.by. A second
						Vek sharing a tile used to be listed as "not
						attacking" while its attack was on the board.
					--]]
					for _, e in pairs(explained) do
						for _, h in ipairs(e.hits or {}) do
							if h.by == who then attacking = true break end
						end
						if attacking then break end
					end
				end

				if not attacking then
					local reach = weaponReach(pawn)
					for _, m in ipairs(markedList or {}) do
						if reach[m.x .. "," .. m.y] then attacking = true break end
					end
				end

				if not attacking then
					local name = pawnName(pawn)
					local bit = name .. " at " .. label(pawn:GetSpace())

					local aura = auraOf(pawn)
					if aura then bit = bit .. ", " .. aura end

					idle[#idle + 1] = bit
				end
			end
		end
	end)

	if #idle > 0 then
		extras[#extras + 1] = string.format("%d not attacking: %s",
			#idle, table.concat(idle, ". "))
	end

	--[[
		2.10.17: THE ORDER THE TURN HAPPENS IN, AS FAR AS IT CAN BE KNOWN.

		    "the order of the attacks is true? usually alt should give me
		     the right order (normal game mecanic)?"

		Alt is a real game mechanic and the mod was ignoring it
		completely - ALT_LEFT and ALT_RIGHT sit in init.lua's QUIET_KEYS.
		text.lua names what he was missing:

		    TipText_Order = "Mouse over here or hold ALT to display the
		                     order enemies will attack."
		    Overlay_Description = "Hold down to view the current attack
		                     order for enemy units"

		The per-vek number in that overlay is drawn by the engine. It is
		not in the Lua tables and memedit's pawn API has no getter for it
		either (GetQueuedTarget, GetUndoLoc, GetWeaponLimitedUses and the
		rest - nothing about order). So the mod CANNOT give him "the
		Beetle goes first, then the Hornet", and will not pretend to.

		What the game does state, in text.lua, is the sequence of PHASES
		the enemy turn runs through:

		    Order_Fire, Order_Psion, Order_Tentacle, Order_Actions,
		    Order_NPC, Order_NPC_Bots, Order_Emerge, Order_Env, Order_Smoke

		in that order. Only the phases this board will actually run are
		named, worked out from the board itself, so it stays one short
		line rather than a recital.
	--]]
	do
		local phases = {}
		local function phase(id, fallback)
			local t = ITBScreenText and ITBScreenText.raw and ITBScreenText.raw(id)
			phases[#phases + 1] = (type(t) == "string" and t ~= "" and t) or fallback
		end

		local anyFire = false
		pcall(function()
			local size = Board:GetSize()
			for y = 0, size.y - 1 do
				for x = 0, size.x - 1 do
					if boardIs("IsFire", Point(x, y)) then anyFire = true return end
				end
			end
		end)

		--[[
			2.10.52: THE ENVIRONMENT GOES SECOND, NOT LAST.

			    "it's always like this: 1st hazard like fire, 2nd
			     environment like air support, 3rd vek (vek attack in
			     the same order that they appeared), finally npc like
			     train"

			This order used to come from the order the Order_* ids
			happen to sit in inside text.lua - Fire, Psion, Tentacle,
			Actions, NPC, NPC_Bots, Emerge, Env, Smoke - and the
			comment above claimed that was the turn order. It was an
			assumption about a text file's layout, and it was wrong.

			His own screenshot of the game's attack-order overlay,
			read out through JAWS, numbers the phases itself:

			    0 (with a fire icon) means Fire Damage
			    1 means Environment
			    2-3 means Enemy Actions
			    4 means Enemies Emerge (with an upward arrow)

			Environment at 1, before the vek - and that is the game's
			own legend, which beats a guess about a text file. His
			sentence above says the same thing independently.

			NPC goes last on his account alone; no log of this project
			has yet carried an NPC phase, so that one position is the
			only part of this not backed by something the game drew.
		--]]
		--[[
			2.11.7: AND THE NPC PHASE SITS BETWEEN THEM, NOT AT THE END.

			    "1st hazard, 2nd environment, 3d vek attack, 4th mpc
			     (train damage, space ship damage....), last vek
			     spawning"

			2.10.52 had his earlier sentence - "finally npc like train" -
			and read "finally" as last of all, so the NPC phase was left
			out rather than placed after the emerge. He has now put it
			fourth of five, with the spawning last, and that is a
			correction of my reading rather than of his.

			It still rests on his word. The attack-order overlay he
			photographed numbered 0 Fire, 1 Environment, 2-3 Enemy
			Actions, 4 Enemies Emerge, and had no NPC on that board to
			number - so the game has confirmed the other four positions
			and has never yet been seen to speak about this one.

			WHICH BOARDS HAVE ONE. An NPC is a pawn on NEITHER team -
			the train, the satellite rockets, a mission's own bots.
			readObjects already picks exactly that set out, and this
			asks the same question, so the phase is named only on a
			board that actually runs it.

			NOT the Terraformer, which 2.11.7 listed here by mistake:

			    "teleformer is controled by me and not automatic like
			     train"

			missions/sand/mission_terraform.lua gives that pawn
			DefaultTeam = TEAM_PLAYER and the game's tutorial calls it
			"under your control during this mission", so it is already
			excluded by the team test above - it comes back in
			GetPawns(TEAM_MECH) with his own mechs. The example was
			wrong; the code was right.
		--]]
		local anyNpc = false
		pcall(function()
			local mine, theirs = {}, {}
			for _, id in ipairs(extract_table(Board:GetPawns(TEAM_MECH))) do
				mine[id] = true
			end
			for _, id in ipairs(extract_table(Board:GetPawns(TEAM_ENEMY))) do
				theirs[id] = true
			end
			for _, id in ipairs(extract_table(Board:GetPawns(TEAM_ANY or -1))) do
				if not mine[id] and not theirs[id] then
					local pawn = Board:GetPawn(id)
					if pawn ~= nil and pawnIs(pawn, "IsMech") ~= true then
						anyNpc = true
						return
					end
				end
			end
		end)

		if anyFire then phase("Order_Fire", "Fire Damage") end
		if #envTiles > 0 then phase("Order_Env", "Environment") end
		if #lines > 0 or #markedList > 0 then
			phase("Order_Actions", "Enemy Actions")
		end
		if anyNpc then phase("Order_NPC", "NPC Actions") end
		if #ITBBoard.spawnPoints() > 0 then phase("Order_Emerge", "Enemies Emerge") end

		if #phases > 1 then
			extras[#extras + 1] = "Turn order: " .. table.concat(phases, ", then ")
			LOGF("ITB Board: turn phases this board will run - %s",
				table.concat(phases, " -> "))
		end
	end

	--[[
		Tiles the game has marked, and WHO marked them.

		A tile with no source is half an answer. Three things mark tiles,
		and each can be identified:

		  * a vek, through Pawn:GetQueuedTarget() - a separate call from
		    the queued struct, which came back empty in the 0.95.0 log
		    while an arrow was plainly pointing at the train
		  * the environment, through the mission's own list of locations
		  * a vek about to emerge, on a spawning tile

		Anything still unaccounted for is reported as such rather than
		guessed at.
	--]]

	if #marked > 0 then
		-- Who each vek is aiming at.
		--[[
			Every pawn, not only the vek.

			Looking only at the enemy team left some marks reading
			"source unknown": a mission's own units mark tiles too.

			2.11.7 named the Terraformer as the example and had it
			wrong both ways round.

			    "teleformer is controled by me and not automatic like
			     train"

			He is right, and the game says so in its own tutorial:
			text.lua has Tutorial_Terraform_Text = "This Terraformer
			unit is under your control during this mission", and
			missions/sand/mission_terraform.lua declares the pawn with
			DefaultTeam = TEAM_PLAYER. It is one of his units with a
			weapon of its own, which is exactly how weapons.lua has
			always treated it - this comment was the odd one out.

			The marks it leaves are still worth claiming: they are
			made by a pawn the vek sweep would not look at.
		--]]
		-- Start from what was just described, then fill any gaps from the
		-- other call the game offers.
		local byTile = {}
		for key, who in pairs(attacker) do byTile[key] = who end

		--[[
			2.10.53: the id as well as the name.

			A tile claimed through GetQueuedTarget never went through
			explainMarks, so it carried no id - and without an id the
			ordering below could not place it among the vek and dropped
			it to the end of the list, behind the emerging tiles. The
			same loop already has the id in its hand.
		--]]
		local byId = {}
		pcall(function()
			for _, id in ipairs(extract_table(Board:GetPawns(TEAM_ANY or -1))) do
				local pawn = Board:GetPawn(id)
				if pawn then
					local okt, t = pcall(function() return pawn:GetQueuedTarget() end)
					if okt and isPoint(t) and t.x >= 0 then
						local key = t.x .. "," .. t.y
						if byTile[key] == nil then byTile[key] = pawnName(pawn) end
						if byId[key] == nil then byId[key] = id end
					end
				end
			end
		end)

		local envAt = {}
		local envTileList, envTileName = ITBBoard.environmentAll()
		for _, q in ipairs(envTileList) do envAt[q.x .. "," .. q.y] = true end
		local envPresent, envNamed = ITBBoard.hasEnvironment()
		local envWord = envTileName or envNamed or "the environment"

		local spawnAt = {}
		for _, e in ipairs(ITBBoard.spawnPoints()) do spawnAt[e.p.x .. "," .. e.p.y] = true end

		--[[
			2.10.53: THE THREATS, IN THE ORDER THEY WILL LAND.

			    "can't you make t read the attack in the right orders?"

			T has always read the marked tiles in whatever order the
			board sweep found them, which is a corner-to-corner scan and
			has nothing to do with the fight. He has since given the
			real order:

			    "1st hazard like fire, 2nd environment like air support,
			     3rd vek (vek attack in the same order that they
			     appeared), finally npc like train"

			and the game's own overlay legend, in his screenshot, agrees:
			0 Fire Damage, 1 Environment, 2-3 Enemy Actions, 4 Enemies
			Emerge.

			So each tile is given the number it would wear on that
			overlay and the list is sorted by it. The vek block is
			ordered by ascending pawn id, which is "the order they
			appeared" - which is why the id now travels with the actor
			all the way from explainMarks.

			A tile nothing claimed keeps its place at the END rather
			than being given a number it has not earned.
		--]]
		--[[
			queuedIds, not the attack-order watcher's own snapshot: that
			lives 500 lines further down this file, so naming it here
			would read the GLOBAL of that name - nil - and take T down
			with it the first time a tile was ranked. queuedIds is
			declared above and is the same question asked of the same
			pawns.
		--]]
		local vekRank = {}
		do
			local ids = {}
			for id in pairs(queuedIds() or {}) do ids[#ids + 1] = id end
			table.sort(ids)
			for n, id in ipairs(ids) do vekRank[id] = n - 1 end
		end

		local PHASE_FIRE, PHASE_ENV = 0, 1
		local VEK_BASE = 2
		local AFTER_VEK = VEK_BASE + 100      -- emerge
		local LAST      = AFTER_VEK + 100     -- unclaimed, and npc

		local function rankOf(m, key, ex)
			if boardIs("IsFire", m.p) then return PHASE_FIRE end
			if envAt[key] then return PHASE_ENV end

			-- Whichever call named the attacker, the id decides where
			-- in the vek block this tile belongs.
			local id = (ex ~= nil and ex.id) or byId[key]
			if id ~= nil and vekRank[id] ~= nil then
				return VEK_BASE + vekRank[id]
			end
			if spawnAt[key] then return AFTER_VEK end
			if ex ~= nil and #(ex.hits or {}) > 0 then return VEK_BASE end
			return LAST
		end

		local bits, ordered = {}, {}
		for _, m in ipairs(marked) do
			local key = m.p.x .. "," .. m.p.y

			-- Already named above; saying it twice is noise.
			if attacker[key] == nil then

			local bit = label(m.p)

			local who = boardGet("GetPawn", m.p)
			if who then bit = bit .. " where " .. pawnName(who) .. " stands"
			elseif boardIs("IsBuilding", m.p) then bit = bit .. ", a building" end

			local ex = explained[key]
			if ex and ex.maybe ~= nil and #(ex.hits or {}) == 0 then
				--[[
					2.10.3: nothing claimed this tile, so the units whose
					weapons reach it are named as possibilities. Better
					than "source unknown", and still not a claim about what
					the game has queued - see explainMarks.
				--]]
				local who = {}
				for _, c in ipairs(ex.maybe) do
					who[#who + 1] = c.by .. " at " .. c.at
				end
				if #who == 1 then
					bit = bit .. ", from " .. who[1]
				else
					bit = bit .. ", from one of " .. table.concat(who, " or ")
				end
			elseif ex and ex.reason ~= nil then
				--[[
					2.10.45: no vek reaches this tile, but the board had
					something to say about it - a vek emerging, fire,
					acid, smoke. His Beetle Leader's own tile, F2, is
					this case. The board's answer beats "source unknown".
				--]]
				bit = bit .. ", " .. ex.reason
			elseif ex then
				--[[
					2.10.2: every attacker on this tile, and the total.
					One name and one damage figure was a quiet lie when two
					Vek converged - see explainMarks.
				--]]
				local hits = ex.hits or {}
				if #hits > 1 then
					local names = {}
					for _, h in ipairs(hits) do
						names[#names + 1] = string.format("%d from %s at %s",
							h.damage, h.by, h.at)
					end
					bit = bit .. string.format(", %d damage from %d attackers: %s",
						ex.damage, #hits, table.concat(names, ", and "))
				else
					bit = bit .. string.format(", %d damage, from %s at %s",
						ex.damage, ex.by, ex.at)
				end
			elseif byTile[key] then bit = bit .. ", from " .. byTile[key]
			elseif envAt[key] then bit = bit .. ", from " .. envWord
			elseif spawnAt[key] then bit = bit .. ", a vek emerging"
			elseif envPresent and not m.targeted then
				--[[
					Dangerous but not targeted: the game marks Vek attacks
					as targeted, so a tile carrying only the danger mark is
					not one. In an Airstrike or a lightning storm that is
					the environment, and saying so beats "source unknown"
					- which is what the Airstrike log said about tiles the
					player could see on screen.
				--]]
				bit = bit .. ", from " .. envWord
			else
				--[[
					Neither queue call answered. Ask the weapons instead:
					whichever Vek can actually reach this tile is the one
					hitting it. With one candidate that is as good as
					knowing; with several, all of them are named rather
					than picking one.
				--]]
				local can = whoCanHit(m.p)
				if #can == 1 then
					bit = bit .. string.format(", from %s at %s", can[1].name, can[1].at)
				elseif #can > 1 then
					local names = {}
					for _, c in ipairs(can) do
						names[#names + 1] = c.name .. " at " .. c.at
					end
					bit = bit .. ", from one of " .. table.concat(names, " or ")
				else
					bit = bit .. ", source unknown"
				end
			end

			ordered[#ordered + 1] =
				{ rank = rankOf(m, key, ex), n = #ordered, text = bit }
			end
		end

		--[[
			A stable sort: tiles that land in the same phase keep the
			order the sweep found them in, so the line does not reshuffle
			itself between two readings of an unchanged board.
		--]]
		table.sort(ordered, function(a, b)
			if a.rank ~= b.rank then return a.rank < b.rank end
			return a.n < b.n
		end)
		for _, e in ipairs(ordered) do bits[#bits + 1] = e.text end

		if #bits > 0 then
			-- Put these at the FRONT of the notes: a tile about to be hit
			-- is the most urgent thing on the board, and it used to be
			-- read out last, after the idle Vek and the spawn count.
			table.insert(extras, 1, string.format("%d tile%s about to be hit: %s",
				#bits, (#bits == 1) and "" or "s", table.concat(bits, ", ")))
			tileBits = bits
		end
	end

	local spawns = ITBBoard.spawnPoints()
	if #spawns > 0 then
		local open_ = 0
		for _, e in ipairs(spawns) do if not e.blocked then open_ = open_ + 1 end end
		extras[#extras + 1] = string.format("%d emerging next turn, %d unblocked, Ctrl S lists them",
			#spawns, open_)
	end

	--[[
		The count is of ATTACKS, not of lines.

		Everything else - a Psion standing about, tiles marked by
		something unnamed, vek about to emerge, the environment - was
		being counted too, so three attacks and two notes were announced
		as "5 threats" (1.15.0 session).
	--]]
	--[[
		PLACED BEFORE the marked tiles are described, not after.

		1.45.0 dropped the queued lines at the very end, by which point
		the marked-tile descriptions had already been built - and that
		loop skips any tile listed in `attacker`, on the grounds that it
		was named in the queued lines. With the lines then thrown away,
		those tiles were named nowhere. The 1.45.0 log shows all three
		marks explained, all three lines dropped, and the player told
		"No threats this turn" with three attacks incoming.

		So `attacker` is emptied together with the lines, before
		anything reads it.
	--]]
	--[[
		The marked tiles win over the queue.

		Two descriptions of the same attack were being read out: the
		queue's, built from the piOrigin and piTarget recorded when the
		attack was made, and the marks the game is drawing right now.
		After a push those disagree - the queue still names the tile the
		shot WOULD have hit from where the vek used to stand, which is
		precisely the tile that is now safe. The 1.44.0 session heard
		exactly that: "after pushing a vek, T keeps giving me the
		original target".

		The compensation this file used to apply guessed the new target
		by moving it as far as the vek moved. The marks need no guessing;
		they are where the damage will land. So when any tile is marked,
		the queue's version is dropped entirely rather than argued with.
	--]]
	--[[
		2.16.0: the same, one attack to a line, for the review buffer. The
		vek go in the order their attacks appeared, which is the order they
		attack in; T itself is left as it is.
	--]]
	if sink ~= nil and (#lines > 0 or #extras > 0) then
		local out = {}
		local ranked = {}
		for n, l in ipairs(lines) do
			ranked[n] = { id = lineOwner[l] or 0, text = l }
		end
		if ITBBoard.inOrderSeen ~= nil then ranked = ITBBoard.inOrderSeen(ranked) end
		for _, e in ipairs(ranked) do out[#out + 1] = e.text end
		if #lines == 0 and #marked == 0 then out[1] = "No attacks queued" end
		for n, l in ipairs(extras) do
			if n == 1 and tileBits ~= nil then
				for _, b in ipairs(tileBits) do
					out[#out + 1] = b
				end
			else
				out[#out + 1] = l
			end
		end
		sink.lines = out
		return
	end

	local all = {}
	for _, l in ipairs(lines) do all[#all + 1] = l end
	for _, l in ipairs(extras) do all[#all + 1] = l end

	if #all == 0 then
		--[[
			2.10.56: "no threats" with a vek standing next to him.

			    "in one of the turns a vek was immediately next to my
			     mech but I got a message that no veks are attacking"

			The mod was right that time - his 20:30:04 board had
			"marked sweep - 0 targeted, 0 dangerous" and "no vek has an
			attack queued" with the Hornet sitting at E3 - but it gave
			him no way to tell a quiet board from a blind one. A vek
			that has only just emerged has nothing queued yet, and that
			reads exactly like a mod that cannot see the queue.

			So the sentence now says what it is based on: how many vek
			are there, and whether the queue could be read at all.
		--]]
		local nVek = #(pawnIdList(TEAM_ENEMY) or {})
		local q = queuedIds()
		if q == nil and nVek > 0 then
			LOGF("ITB Board: nothing marked, %d vek on the board, and the "
				.. "queue cannot be read on this install", nVek)
			sayf("Nothing is marked. %d vek on the board, and the queue "
				.. "cannot be read, so the mod cannot promise they are "
				.. "idle.", nVek)
		elseif nVek > 0 then
			LOGF("ITB Board: nothing marked and no queued attack, with "
				.. "%d vek on the board", nVek)
			sayf("No threats this turn. %d vek on the board, none with an "
				.. "attack queued.", nVek)
		else
			say("No threats this turn")
		end
	elseif #lines == 0 then
		--[[
			"No attacks queued" was said even with tiles plainly marked,
			because the queue is what it counted. On an install where the
			queue cannot be read that is a flat contradiction of the next
			sentence, so the marked tiles speak for themselves instead.
		--]]
		if #marked > 0 then
			sayf("%s", table.concat(extras, ". "))
		else
			sayf("No attacks queued. %s", table.concat(extras, ". "))
		end
	else
		sayf("%d attack%s. %s", #lines, (#lines == 1) and "" or "s",
			table.concat(all, ". "))
	end
end

--[[
	Read a whole row or column, tile by tile.

	Useful for building a picture of the board quickly: one press describes
	eight tiles in order instead of eight arrow presses.
--]]
function ITBBoard.readLine(vertical)
	if not inMission() then say("Not in a mission") return end

	local size = Board:GetSize()
	local c = ITBBoard.cursor or Point(0, 0)
	local parts = {}

	--[[
		1.48.0: these were the wrong way round, like every other tile
		name. A column is a fixed LETTER, which is a fixed y; a row is a
		fixed NUMBER, which is a fixed x. Both are read in the order the
		player would scan them - A to H, 1 to 8 - rather than in the
		order the game's indices happen to run.
	--]]
	if vertical then
		parts[#parts + 1] = "Column " .. (COLS[8 - c.y] or "?")
		for row = 1, size.x do
			parts[#parts + 1] = ITBBoard.tileBrief(Point(8 - row, c.y))
		end
	else
		parts[#parts + 1] = "Row " .. (8 - c.x)
		for col = 0, size.y - 1 do
			parts[#parts + 1] = ITBBoard.tileBrief(Point(c.x, 7 - col))
		end
	end

	say(table.concat(parts, ". "))
end

--[[
	Jump the cursor to the next tile of a kind: a building, an objective
	building, or a hazard. Saves hunting across the board with the arrows.
--]]
function ITBBoard.jumpTo(kind)
	if not inMission() then say("Not in a mission") return end

	local size = Board:GetSize()
	local c = ITBBoard.cursor or Point(0, 0)
	local from = c.y * size.x + c.x
	local total = size.x * size.y

	local function matches(p)
		if kind == "building" then
			return boardIs("IsBuilding", p)
		elseif kind == "objective" then
			return boardIs("IsUniqueBuilding", p)
		elseif kind == "spawn" then
			return boardIs("IsSpawning", p)
		elseif kind == "hazard" then
			return boardIs("IsFire", p) or boardIs("IsAcid", p)
				or boardIs("IsSmoke", p) or boardIs("IsDangerous", p)
				or boardIs("IsCracked", p)
		end
		return false
	end

	for step = 1, total do
		local at = (from + step) % total
		local p = Point(at % size.x, math.floor(at / size.x))
		if matches(p) then
			ITBBoard.cursor = p
			say(ITBBoard.tileBrief(p))
			return
		end
	end

	say("No " .. kind .. " found")
end

--[[
	Where the time pod is.

	1.60.0, asked for directly: a pod drops into a mission and finding it
	meant walking the board tile by tile.

	The pod is not a unit, so the Vek and mech readers never mention it,
	and there is more than one way a given install may expose it. Rather
	than pick one, every route is tried and the one that answers is
	written to the log, so a build where the first is missing still finds
	it:

	  * Board:IsPod, the obvious question, which may not exist here -
	    the capability layer says so in the log if it does not;
	  * a pawn whose type or name mentions a pod, since some versions
	    put one on the board as a unit;
	  * the pod's own artwork, through the interface scanner, which does
	    not depend on the board API at all.

	The cursor is moved to the first one found, so the next arrow press
	carries on from the pod rather than from wherever the player was.
--]]
function ITBBoard.podTiles()
	local found, how = {}, nil

	-- The board's own question.
	pcall(function()
		local size = Board:GetSize()
		for y = 0, size.y - 1 do
			for x = 0, size.x - 1 do
				local p = Point(x, y)
				if boardIs("IsPod", p) == true then
					found[#found + 1] = p
					how = how or "Board:IsPod"
				end
			end
		end
	end)
	if #found > 0 then return found, how end

	-- A pod carried as a unit.
	pcall(function()
		for _, id in ipairs(extract_table(Board:GetPawns(TEAM_ANY or -1))) do
			local pawn = Board:GetPawn(id)
			if pawn then
				local t = tostring(pawn:GetType() or ""):lower()
				local n = tostring(pawnName(pawn) or ""):lower()
				if t:find("pod") or n:find("pod") then
					found[#found + 1] = pawn:GetSpace()
					how = how or "a pawn named like a pod"
				end
			end
		end
	end)

	return found, how
end

function ITBBoard.readPods()
	if not inMission() then say("Not in a mission") return end

	local tiles, how = ITBBoard.podTiles()
	LOGF("ITB Board: pod search found %d via %s", #tiles, tostring(how))

	if #tiles == 0 then
		--[[
			Nothing on the board. The pod may still be on its way - the
			game announces "POD INCOMING" a turn before it lands - so the
			artwork is checked before saying there is none, and the
			answer says which of the two it is.
		--]]
		local coming = false
		pcall(function()
			if ITBScreenText == nil then return end
			for _, id in ipairs({ "Pod_Incoming", "Pod_Warning", "Alert_Pod" }) do
				if ITBScreenText.visible(id) then coming = true end
			end
		end)
		local art = nil
		pcall(function()
			if ITBUiScan == nil then return end
			if ITBUiScan.hurry then ITBUiScan.hurry() end
			art = ITBUiScan.drawnMatching("pod", 3)
		end)
		if art and #art > 0 then
			LOGF("ITB Board: no pod tile, but pod artwork is drawn: %s",
				table.concat(art, " "):sub(1, 300))
		end

		if coming then
			say("No time pod on the board yet. One is on its way.")
		else
			say("No time pod on the board")
		end
		return
	end

	local bits = {}
	for _, p in ipairs(tiles) do
		local bit = label(p)
		local who = boardGet("GetPawn", p)
		local whoName = who and tostring(pawnName(who)) or ""
		-- On an install where the pod IS the unit, it is not standing on
		-- itself.
		if who and not whoName:lower():find("pod") then
			bit = bit .. ", " .. whoName .. " is standing on it"
		elseif who then
			bit = bit .. ", nothing else on it"
		else
			local t = boardGet("GetTerrain", p)
			if t ~= nil then bit = bit .. ", " .. terrainWord(t) end
			local h = hazardWords(p)
			if #h > 0 then bit = bit .. ", " .. table.concat(h, ", ") end
		end
		bits[#bits + 1] = bit
	end

	-- Put the cursor on it, so the arrows carry on from the pod.
	ITBBoard.cursor = tiles[1]

	sayf("%d time pod%s. %s. The cursor is on %s. Move a mech onto it to collect it.",
		#tiles, (#tiles == 1) and "" or "s", table.concat(bits, ". "),
		label(tiles[1]))
end

function ITBBoard.readBoardSummary()
	if not inMission() then say("Not in a mission") return end

	local size  = Board:GetSize()
	local mechs = pawnIdList(TEAM_MECH)
	local veks  = pawnIdList(TEAM_ENEMY)

	local buildings, fires, mountains, water = 0, 0, 0, 0
	local unpowered = 0
	local cracked = 0
	local shielded = 0
	for y = 0, size.y - 1 do
		for x = 0, size.x - 1 do
			local p = Point(x, y)
			if boardIs("IsBuilding", p) then
				buildings = buildings + 1
				if boardIs("IsPowered", p) == false then unpowered = unpowered + 1 end
				if boardIs("IsShield", p) then shielded = shielded + 1 end
			end
			if boardIs("IsCracked", p) then cracked = cracked + 1 end
			if boardIs("IsFire", p)     then fires = fires + 1 end
			local t = boardGet("GetTerrain", p)
			if t == TERRAIN_MOUNTAIN then mountains = mountains + 1 end
			if t == TERRAIN_WATER    then water = water + 1 end
		end
	end

	local parts = {
		string.format("Board %d by %d", size.x, size.y),
		string.format("%d mechs, %d vek", #mechs, #veks),
		string.format("%d buildings%s%s", buildings,
			(unpowered > 0) and (", " .. unpowered .. " not powered") or "",
			(shielded > 0) and (", " .. shielded .. " shielded") or ""),
	}
	if cracked > 0 then
		parts[#parts + 1] = cracked .. " cracked tiles, which collapse into chasms"
	end
	if mountains > 0 then parts[#parts + 1] = mountains .. " mountains" end
	if water > 0     then parts[#parts + 1] = water .. " water tiles"   end
	if fires > 0     then parts[#parts + 1] = fires .. " tiles on fire" end

	say(table.concat(parts, ". "))
end

--[[
	HOW THE SCREEN ROUTE WAS CLOSED, kept here because every step of it
	was a measurement from his logs and none of it should be redone.

	    "in the upper right screen there is attack order can you find a
	     way to let the mod read the order because it's important for
	     stratagy"

	ONE - what the order could be MADE of. The only digit artwork in all
	2713 images is img/numbers/Text_0_L.png through Text_9_L.png;
	img/combat/arrow_numbers holds four arrows and no digits. Every one
	of those digits is already tracked by uiscan.

	TWO - hovering the game's own ATTACK ORDER button, which answered
	with the button's tooltip rather than the overlay:

	    Attack Order | Shows the order that actions will happen during
	    the enemy turn. Hotkey: [Left Alt]

	THREE - his own Alt, the gesture the game names, with the mod
	reading the screen while he held it:

	    23:56:49  attack order probe - 3 vek on the board: FireflyBoss
	              boss at E4, Hornet at B3, Alpha Scorpion at F3
	    23:56:49  attack order probe - no img/numbers sprite was drawn,
	              so the order badges are not made of them

	The board read correctly and the overlay was up. The engine paints
	those badges itself, with no artwork behind them, so there is
	nothing on screen to read and Alt is left entirely to the game.

	What is left is the game, which is where he pointed in the first
	place: "why don't you keep the game mecanics control the game and
	you make the mod just report the screen?"
--]]

--[[
	2.10.40: THE WATCH WAS TIMING THE WRONG THING, AND PROVED NOTHING.

	2.10.39 shipped a watcher that waited for the turn to flip and then
	wrote down the order the queues cleared in. His 20 October log ran
	it for a whole timeline, and it reported a rule proven:

	    08:25:44  pawn id ascending would be Alpha Scarab (id 344) -
	              MATCHES (unbeaten after 3 turn(s): true)
	    08:25:44  attack order - pawn id ascending has held for 3 full
	              enemy turn(s), so Ctrl A can now read the order

	That proof is worth nothing, and the three lines above it say why:

	    08:15:13  the enemy turn began with 1 queued attack(s)
	    08:21:45  the enemy turn began with 1 queued attack(s)
	    08:25:30  the enemy turn began with 1 queued attack(s)

	One attack cannot be in the wrong order. Three turns of one attack
	each agree with every rule that could ever be written, including
	rules that are false, so the bar was cleared without a single
	ordering ever being tested. The mod said the order could be read
	when nothing at all had been measured. That is exactly the kind of
	claim this whole route exists to avoid, and it is mine.

	WHY EVERY TURN HAD ONE ATTACK, when the same log says otherwise:

	    08:26:09  the game has queued 3 attack(s)

	The boards had three. The watcher started looking too late. It
	waited for Game:GetTeamTurn to stop saying TEAM_PLAYER, and that
	flip arrives long after the enemy turn is visibly under way:

	    08:25:20  new text burst of 1 strings: ENEMY TURN
	    08:25:22  new text burst of 2 strings: WARNING! | ENEMY ACTIVITY
	    08:25:25  new text burst of 1 strings: Hornet
	    08:25:27  new text burst of 1 strings: Alpha Scarab
	    08:25:30  attack order watch - ... 1 queued attack(s)

	Ten seconds, and two Vek had already attacked by the time the watch
	opened its eyes. It timed the tail of each turn and called it the
	turn.

	SO THE FLIP IS GONE. There is no turn detection here at all now,
	because the queue itself is the better signal and it is the game's
	own: a Vek that is alive and loses its queued attack has just
	attacked. The watcher keeps the queued list up to date while nothing
	is happening, and the first living Vek to lose its queue starts the
	timing with that list. Nothing has to be predicted about when a turn
	begins.

	A Vek that VANISHES is not an attack - that is the player killing it,
	and it says nothing about order. Those are dropped from the list
	while waiting, and spoil a turn that is already being timed.

	THE BAR IS NOW ABOUT EVIDENCE RATHER THAN COUNTING. A turn with n
	attacks falls into a given order by luck one time in n factorial, so
	each judged turn multiplies the odds: two Vek contribute a factor of
	2, three a factor of 6, four 24. A rule must reach one in a hundred
	across at least two informative turns, and a turn with fewer than
	two attacks contributes nothing because it cannot.
--]]
local AO = {
	hooked  = false,
	frame   = 0,      -- frames seen, which is this watcher's clock
	pending = nil,    -- the queued list to time, kept fresh while idle
	run     = nil,    -- the turn being timed right now
	judged  = 0,      -- turns that carried ordering information
	odds    = 1,      -- one in this many of agreeing by chance
	okId    = true,   -- pawn id ascending has not been beaten yet
	okList  = true,   -- the board's list order has not been beaten yet
	okSeen  = true,   -- the order the queues appeared has not been beaten
	seenAt  = nil,    -- pawn id -> when its attack was first seen queued
	seenSeq = 0,      -- the counter behind seenAt
	told    = false,  -- the player has been told the order can be read
	beaten  = false,  -- a turn has contradicted ascending pawn id
}
ITBBoard.attackOrder = AO

local AO_ODDS = 100   -- one in this many before anything is spoken
local AO_MIN  = 2     -- informative turns needed as well
local AO_STALE = 120  -- a run open longer than this is abandoned

local function aoFactorial(n)
	local f = 1
	for i = 2, n do f = f * i end
	return f
end

local function aoQueued(pawn)
	local ok, q = pcall(function() return pawn:GetQueued() end)
	return (ok and q ~= nil and q.piTarget ~= nil) and true or false
end

--[[
	Every hostile pawn, in the board's own order, with the one thing
	that matters here beside it: whether it has an attack queued.

	hostilePawnIds, which is what queuedIds uses and what produced the
	"the game has queued 3 attack(s)" line that caught 2.10.39 out.
	2.10.37 used Board:GetPawns raw and read 0 Vek on a board holding
	three; 2.10.39 used pawnIdList(TEAM_ENEMY), which is better but is
	still one team rather than everything that is not ours.
--]]
--[[
	2.11.51: THE ROCKET IS NOT A VEK, AND IT NEVER WAS IN THE ORDER.

	    "now what was the error in the order of attack? it should be
	     fire, vek, than space ship"

	That is the right answer and his 14:19 log is the proof.

	    14:19:36  burst: XP | WARNING! | ENEMY ACTIVITY | FIRE DAMAGE
	    14:19:40  an attack went off ... Firefly at H5 (id 141, list 1),
	              SatelliteRocket at D4 (id 124, list 2)
	    14:19:42  2 of 2 queue(s) cleared, in this order:
	              Firefly (id 141), SatelliteRocket (id 124)
	    14:19:42  pawn id ascending was BEATEN. Expected
	              SatelliteRocket (id 124), Firefly (id 141)

	So the mod announced that an enemy turn had fired out of order and
	stopped answering Ctrl A. It had not. mission_satellites.lua:

	    SatelliteRocket =
	    {
	        Neutral = true,
	        SkillList = { "Rocket_Launch" },
	        DefaultTeam = TEAM_PLAYER,

	A neutral pawn on the PLAYER's team, whose only skill is a
	SelfTarget launch - it attacks nothing and it is not a vek. It
	went last because the rocket goes last, exactly as he said: fire,
	then the vek, then the rocket.

	The watcher was sorting it in with the vek because
	hostilePawnIds() is "every pawn except my mechs", which is the
	right question for THREATS - a neutral can still be dangerous -
	and the wrong one for whose turn order this is. So the audit asks
	the game directly for the vek instead.

	hostilePawnIds is left alone: the threat list still wants
	everything that is not mine.
--]]
local function vekPawnIds()
	local ids = {}
	pcall(function()
		for _, id in ipairs(extract_table(Board:GetPawns(TEAM_ENEMY))) do
			ids[#ids + 1] = id
		end
	end)
	--[[
		2.10.43's lesson: a short answer is a reason to wait, not to
		conclude. If TEAM_ENEMY cannot be read on this install the
		watcher falls back to the old list rather than going silent.
	--]]
	if #ids == 0 then return nil end
	return ids
end
ITBBoard.vekPawnIds = vekPawnIds

--[[
	The vek out of a snapshot, for the AUDIT only.

	Ctrl A still reports everything that is not a mech, because the
	NPC phase after the vek is part of the answer - 2.11.25 put the
	train there for the same reason. It is the rule-checking that must
	compare like with like: pawn id ascending is the order WITHIN the
	vek phase, and a neutral from a later phase in the middle of that
	list beats a rule that was never in play.
--]]
local function aoVekOnly(list)
    local ids = vekPawnIds()
    if ids ~= nil then
        local want = {}
        for _, id in ipairs(ids) do want[id] = true end
        local out = {}
        for _, e in ipairs(list) do
            if want[e.id] then out[#out + 1] = e end
        end
        return out, true
    end

    -- V32: a temporarily empty Board:GetPawns(TEAM_ENEMY) does not
    -- establish that neutral mission pawns are Vek. Try each pawn's
    -- own team instead. If any team cannot be read, retain the prior
    -- fallback rather than silently dropping potentially real attacks.
    local enemy = rawget(_G, "TEAM_ENEMY")
    if enemy ~= nil and type(list) == "table" and #list > 0 then
        local out = {}
        local complete = true
        for _, e in ipairs(list) do
            local team
            local ok = pcall(function()
                local pawn = Board:GetPawn(e.id)
                if pawn then team = pawn:GetTeam() end
            end)
            if not ok or team == nil then
                complete = false
                break
            end
            if team == enemy then out[#out + 1] = e end
        end
        if complete then return out, true end
    end
    return list, false
end

local function aoSnapshot()
	local list = {}
	pcall(function()
		for idx, id in ipairs(hostilePawnIds()) do
			local pawn = Board:GetPawn(id)
			if pawn then
				list[#list + 1] = {
					id     = id,
					idx    = idx,
					name   = pawnName(pawn),
					tile   = label(pawn:GetSpace()),
					queued = aoQueued(pawn),
				}
			end
		end
	end)
	return list
end

ITBBoard.aoSnapshot = aoSnapshot

--[[
	2.11.73: WHEN EACH ATTACK FIRST APPEARED.

	    "the last order of attack is wrong, it hould be the 2 devided
	     boss and than the hornet"

	His 10:42 log, a BlobBoss that had just split, as the watcher saw
	the queues arrive:

	    10:42:39  1 queued attack(s) now watched: BlobBossMed boss (261)
	    10:42:41  the watch list grew from 1 to 2            [262]
	    10:42:43  the watch list grew from 2 to 3            [260, Hornet]

	261, 262, 260 - the two halves and then the Hornet, which is exactly
	the order he says they went in. The reading said

	    vek Hornet (id 260), BlobBossMed boss (id 261), BlobBossMed boss
	    (id 262)

	because it ordered them by pawn id, and the halves are NEWER than
	the Hornet: a boss that divides makes two fresh pawns, so its halves
	come after everything already on the board however early they act.

	CONFIRMED the same afternoon. His 13:12 log, the same turn with the
	reading fixed, prints all three candidates side by side:

	    read from the order the attacks were queued - BlobBossMed boss
	      (261), BlobBossMed boss (262), Hornet (260)
	    pawn id ascending would have said Hornet (260), BlobBossMed
	      boss (261), BlobBossMed boss (262), the board's list order
	      BlobBossMed boss (261), BlobBossMed boss (262), Hornet (260)

	- so the board's own list order agrees with the order the attacks
	appeared, and with him. Pawn id ascending is the only one of the
	three that disagrees, which is the one 2.10.52 chose.

	The watcher saw the right order and threw it away - AO.pending is
	replaced by each new snapshot, which is in the board's order, not in
	the order the attacks appeared. This records it: one number per pawn,
	the first time its attack is seen queued, cleared when the timing
	does.
--]]
local function aoSeeQueued(list)
	AO.seenAt = AO.seenAt or {}
	for _, e in ipairs(list or {}) do
		if AO.seenAt[e.id] == nil then
			AO.seenSeq = (AO.seenSeq or 0) + 1
			AO.seenAt[e.id] = AO.seenSeq
		end
	end
end

--[[
	The same list in the order their attacks appeared. A pawn with no
	record keeps its place by pawn id behind the ones that have one, so a
	partial record never shuffles the rest.
--]]
local function aoBySeen(list, at)
	at = at or AO.seenAt
	local out = {}
	for i, e in ipairs(list or {}) do out[i] = e end
	table.sort(out, function(a, b)
		local sa = at and at[a.id]
		local sb = at and at[b.id]
		if sa ~= nil and sb ~= nil then
			if sa ~= sb then return sa < sb end
			return (a.id or 0) < (b.id or 0)
		end
		if sa ~= nil then return true end
		if sb ~= nil then return false end
		return (a.id or 0) < (b.id or 0)
	end)
	return out
end

local function aoQueuedOnly(list)
	local out = {}
	for _, e in ipairs(list or {}) do
		if e.queued then out[#out + 1] = e end
	end
	return out
end

local function aoSeq(list)
	local out = {}
	for _, e in ipairs(list) do
		out[#out + 1] = string.format("%s (id %s)", e.name, tostring(e.id))
	end
	return table.concat(out, ", ")
end

local function aoSame(a, b)
	if #a ~= #b then return false end
	for i = 1, #a do
		if a[i].id ~= b[i].id then return false end
	end
	return true
end

local function aoCopy(list, cmp)
	local out = {}
	for _, e in ipairs(list) do out[#out + 1] = e end
	table.sort(out, cmp)
	return out
end

local function aoByIdAsc(list)
	return aoCopy(list, function(a, b) return a.id < b.id end)
end

local function aoByList(list)
	return aoCopy(list, function(a, b) return a.idx < b.idx end)
end

--[[
	Which rule is safe to speak from, or nil while none is.

	Both rules agreeing is the ordinary case - a board list that comes
	back in id order satisfies them both - and then either answer is
	the same answer, so id wins by being the simpler claim.
--]]
local function aoRule()
	if AO.judged < AO_MIN or AO.odds < AO_ODDS then return nil end
	if AO.okId then return "pawn id ascending", aoByIdAsc end
	if AO.okList then return "the board's own list order", aoByList end
	return nil
end
ITBBoard.attackOrderRule = aoRule

--[[
	The turn being timed is over. Say nothing unless a rule has just
	been earned; write down everything either way.
--]]
local function aoClose(interrupted)
	local run = AO.run
	AO.run = nil
	if run == nil then return end

	local watch, fired = run.watch, run.fired

	LOGF("ITB Board: attack order watch - %d of %d queue(s) cleared, in "
		.. "this order: %s", #fired, #watch, aoSeq(fired))

	if #fired < #watch then
		run.spoiled = run.spoiled or (interrupted
			and "the next turn's attacks were telegraphed before this "
				.. "turn's had all gone off"
			or "not every queue cleared")
	end

	--[[
		THE TEST 2.10.39 DID NOT HAVE. One attack is in order by
		definition, so a turn like that is recorded and then set aside.
	--]]
	if #watch < 2 then
		run.spoiled = run.spoiled or string.format(
			"only %d queued attack, which can be in no wrong order", #watch)
	end

	local byId, byList = aoByIdAsc(watch), aoByList(watch)
	local bySeen = aoBySeen(watch, run.seenAt)

	if run.spoiled then
		LOGF("ITB Board: attack order watch - this turn proves nothing "
			.. "(%s); id ascending would have been %s, list order %s",
			run.spoiled, aoSeq(byId), aoSeq(byList))
		return
	end

	local hitId   = aoSame(byId, fired)
	local hitList = aoSame(byList, fired)
	--[[
		2.11.73: and the order the attacks appeared, which is what the
		reading uses now. Audited beside the other two so a turn that
		beats it says so, the same way one beat pawn id ascending.
	--]]
	local hitSeen = aoSame(bySeen, fired)

	--[[
		2.10.52: the watcher's job is now to AUDIT the rule he gave,
		rather than to discover one. A single turn that fires in some
		other order than ascending pawn id means the rule does not hold
		on this board, and Ctrl A stops answering until the log has
		been looked at. Good authority is still not evidence.
	--]]
	--[[
		2.11.73: it is the order BEING READ that has to hold, and that is
		the order the attacks appeared now. Pawn id ascending was already
		beaten - by him, on the boss-split turn his 10:42 log caught -
		so keeping the alarm on it would fire on a hypothesis nothing
		relies on any more. Both are still recorded below.
	--]]
	if not hitSeen and not AO.beaten then
		AO.beaten = true
		LOGF("ITB Board: attack order - the order the attacks were queued "
			.. "was BEATEN. Expected %s, the turn ran %s; id ascending "
			.. "would have said %s, the board's list order %s",
			aoSeq(bySeen), aoSeq(fired), aoSeq(byId), aoSeq(byList))
		say("An enemy turn did not fire in the expected order. The mod "
			.. "will not state an attack order until that is looked at.",
			false)
	end

	AO.judged = AO.judged + 1
	AO.odds   = AO.odds * aoFactorial(#watch)
	AO.okId   = AO.okId and hitId
	AO.okList = AO.okList and hitList
	AO.okSeen = AO.okSeen and hitSeen

	LOGF("ITB Board: attack order watch - pawn id ascending would be %s - "
		.. "%s (still unbeaten: %s)", aoSeq(byId),
		hitId and "MATCHES" or "DIFFERS", tostring(AO.okId))
	LOGF("ITB Board: attack order watch - the order the attacks appeared "
		.. "would be %s - %s (still unbeaten: %s)", aoSeq(bySeen),
		hitSeen and "MATCHES" or "DIFFERS", tostring(AO.okSeen))
	LOGF("ITB Board: attack order watch - the board's list order would be "
		.. "%s - %s (still unbeaten: %s)", aoSeq(byList),
		hitList and "MATCHES" or "DIFFERS", tostring(AO.okList))
	LOGF("ITB Board: attack order watch - %d informative turn(s) so far, "
		.. "one in %d of agreeing by luck (the bar is %d turns and one "
		.. "in %d)", AO.judged, AO.odds, AO_MIN, AO_ODDS)

	local rule = aoRule()
	if rule ~= nil and not AO.told then
		AO.told = true
		LOGF("ITB Board: attack order - %s has survived %d informative "
			.. "turn(s) at one in %d, so Ctrl A can now read the order",
			rule, AO.judged, AO.odds)
		say("The attack order has been measured and can now be read. "
			.. "Press Control A.", false)
	end
end

--[[
	One look at a turn that is being timed: who has fired since the
	last look, and in what order.
--]]
local function aoStep(present, nowQueued)
	local run = AO.run
	if run == nil then return end

	local batch = {}
	for _, e in ipairs(run.watch) do
		if not run.seen[e.id] then
			if present[e.id] == nil then
				-- Gone from the board without its queue clearing first.
				run.seen[e.id] = true
				e.dead = true
				run.fired[#run.fired + 1] = e
				run.spoiled = run.spoiled
					or "a vek left the board instead of attacking"
			elseif not nowQueued[e.id] then
				run.seen[e.id] = true
				batch[#batch + 1] = e
			end
		end
	end

	--[[
		Two queues clearing between one look and the next leaves their
		order unknown, and a guess at it is exactly what must not be
		recorded as a measurement. Twenty looks a second against
		attacks that take about a second each makes this rare, and
		when it happens the turn is set aside rather than believed.
	--]]
	if #batch > 1 then
		run.spoiled = run.spoiled or string.format(
			"%d attacks cleared between two looks, so their order is "
			.. "not known", #batch)
	end
	for _, e in ipairs(batch) do run.fired[#run.fired + 1] = e end

	-- A queued attack from outside the watch list means the next turn's
	-- telegraphs are already up, so this turn is finished.
	local fresh = false
	for id in pairs(nowQueued) do
		local known = false
		for _, e in ipairs(run.watch) do
			if e.id == id then known = true break end
		end
		if not known then fresh = true break end
	end

	if #run.fired >= #run.watch or fresh
		or (os.clock() - run.startedAt) > AO_STALE then
		aoClose(fresh)
	end
end

local function aoOpen(present, nowQueued, killedWaiting)
	local watch = AO.pending
	AO.pending = nil
	if watch == nil or #watch == 0 then return end

	--[[
		2.11.73: the appearance record belongs to the turn now being
		timed, so it goes into the run and the next turn's queues start
		a fresh numbering. Without the handover, a turn whose attacks
		were telegraphed while this one was still going off would be
		numbered behind it and come out in the wrong order.
	--]]
	local seenAt = AO.seenAt
	AO.seenAt, AO.seenSeq = {}, 0

	AO.run = {
		watch     = watch,
		seenAt    = seenAt,
		fired     = {},
		seen      = {},
		startedAt = os.clock(),
		spoiled   = killedWaiting
			and "a vek was killed before the turn was timed" or nil,
	}

	local parts = {}
	for _, e in ipairs(watch) do
		parts[#parts + 1] = string.format("%s at %s (id %s, list %d)",
			e.name, e.tile, tostring(e.id), e.idx)
	end
	LOGF("ITB Board: attack order watch - an attack went off, so this "
		.. "turn's %d queued attack(s) are being timed: %s",
		#watch, table.concat(parts, ", "))

	aoStep(present, nowQueued)
end

--[[
	Called on every frame of a mission, at twenty looks a second.

	Cheap: one GetQueued per hostile pawn. No key is pressed, nothing
	is hovered, and the overlay does not have to be up - the game plays
	itself and the mod keeps the time.
--]]
function ITBBoard.watchAttackOrder()
	if Board == nil then return end

	--[[
		2.10.43: COUNT FRAMES, NOT os.clock.

		os.clock is CPU time, not wall time, and how fast it runs depends
		entirely on how hard the process is working. A throttle written
		against it is a throttle of unknown length. Frames are what this
		hook is given, so frames are what it counts: every third one, at
		about twenty looks a second, and every single one while a turn is
		actually being timed, because that is when two attacks clearing
		between two looks would spoil the reading.
	--]]
	AO.frame = (AO.frame or 0) + 1
	if AO.run == nil and (AO.frame % 3) ~= 0 then return end

	if not inMission() then
		if AO.pending ~= nil or AO.run ~= nil then
			LOG("ITB Board: attack order watch - the mission ended, so "
				.. "whatever was being timed is dropped")
		end
		AO.pending, AO.run = nil, nil
		AO.seenAt, AO.seenSeq = nil, 0
		return
	end

	--[[
		2.11.51: the audit watches the VEK, not every pawn that is not
		mine. See aoVekOnly - his satellite rocket is Neutral with
		DefaultTeam = TEAM_PLAYER and goes in a later phase, and
		sorting it among the vek by pawn id declared a rule beaten
		that the vek had kept.
	--]]
	local live, byTeam = aoVekOnly(aoSnapshot())
	if AO.teamSaid ~= byTeam then
		AO.teamSaid = byTeam
		LOGF("ITB Board: attack order watch - the vek are %s", byTeam
			and "Board:GetPawns(TEAM_ENEMY), so neutrals like the "
				.. "satellite rocket are not judged as part of their order"
			or "not readable by team on this install, so every pawn that "
				.. "is not a mech is watched, as before")
	end
	local present = {}
	for _, e in ipairs(live) do present[e.id] = e end

	--[[
		2.10.43: AN EMPTY BOARD IS NOT A BOARD OF DEAD VEK.

		This is the bug that made the whole of 2.10.40 silent. His 20
		October log ran a full mission - "the game has queued 2 attack(s)"
		at 11:47:53, enemy turns throughout - and the watcher wrote not
		one line, not even a spoiled turn.

		The reason is below: a pending vek that is not in the snapshot was
		read as killed, and killed vek were pruned from the list without a
		word. So any single look where the snapshot came back short - mid
		animation, mid spawn, whenever the board was between states -
		quietly wiped the list and the turn was never timed.

		A snapshot with nothing in it now means the board cannot be read
		right now, which is a reason to wait rather than to conclude
		anything, and every prune says so in the log. Silence was the real
		fault here: a watcher that can fail without leaving a line is a
		watcher that cannot be debugged from a log.
	--]]
	if #live == 0 then return end

	local nowQueued = {}
	for _, e in ipairs(live) do
		if e.queued then nowQueued[e.id] = true end
	end

	if AO.run ~= nil then
		aoStep(present, nowQueued)
		return
	end

	local queued = aoQueuedOnly(live)

	--[[
		Nothing is being timed. Two things to do: keep the list fresh
		while the queue is only growing, and watch for the first one
		to go off.
	--]]
	if AO.pending == nil then
		if #queued > 0 then
			AO.pending = queued
			aoSeeQueued(queued)
			LOGF("ITB Board: attack order watch - %d queued attack(s) are "
				.. "now being watched for the next enemy turn: %s",
				#queued, aoSeq(queued))
		end
		return
	end

	local goneLiving, goneDead = false, false
	for _, e in ipairs(AO.pending) do
		if not nowQueued[e.id] then
			if present[e.id] ~= nil then goneLiving = true
			else goneDead = true end
		end
	end

	if goneLiving then
		aoOpen(present, nowQueued, goneDead)
		return
	end

	if goneDead then
		-- Killed by the player, which proves nothing about order. Said
		-- out loud in the log, because this is the branch that used to
		-- swallow whole turns without a word.
		local keep = {}
		for _, e in ipairs(AO.pending) do
			if present[e.id] ~= nil then keep[#keep + 1] = e end
		end
		LOGF("ITB Board: attack order watch - %d of %d watched vek are no "
			.. "longer on the board and had not attacked, so they are "
			.. "dropped from the list", #AO.pending - #keep, #AO.pending)
		AO.pending = (#keep > 0) and keep or nil
		return
	end

	-- Still all queued: take the newest reading, which picks up any
	-- Vek that telegraphed after the last look.
	if #queued > #AO.pending then
		LOGF("ITB Board: attack order watch - the watch list grew from %d "
			.. "to %d queued attack(s)", #AO.pending, #queued)
	end
	aoSeeQueued(queued)
	if #queued >= #AO.pending then AO.pending = queued end
end


--[[
	Not every badge came back. Say what was read and nothing more: a
	partial order is an order with a hole in it, and he would plan
	around it as though it were whole.
--]]
local function sayBadgeFailure(got, wide)
	local parts, any = {}, false
	for _, r in ipairs(got) do
		if r.n ~= nil then any = true end
		parts[#parts + 1] = string.format("%s %s", r.name,
			(r.n ~= nil) and tostring(r.n) or "unread")
	end
	LOGF("ITB Board: order badges - not every number was read (%s), so no "
		.. "order is spoken", table.concat(parts, ", "))

	--[[
		2.10.46: WHEN NOTHING AT ALL WAS READ, TAKE A BIGGER PICTURE.

		He sent the companion's saved failure image for the box aimed at
		the Beetle Leader's tile - screen (1228,550) 135x114, thresholded
		four ways. There is no digit anywhere in it: it is the Vek's own
		sprite and the terrain around it, 20% ink in every copy.

		So the number is not where this box is looking. Guessing a new
		offset would be the third guess in a row, and the companion
		already saves a picture of whatever it fails to read - so it is
		asked to fail on a much larger area instead, once, only when
		every small box came back empty. One image, wide enough to hold
		the Vek and everything around it, measures the offset properly.

		No extra screenshot is taken on a turn where the reads work.
	--]]
	if not any and wide ~= nil then
		LOGF("ITB Board: order badges - nothing at all was read, so one "
			.. "wide look is taken for measurement: box (%d,%d) %dx%d "
			.. "around %s. The companion saves what it cannot read.",
			wide.x, wide.y, wide.w, wide.h, wide.name)
		pcall(function()
			ITBSpeech.readRegion(wide.x, wide.y, wide.w, wide.h, true, true)
		end)
	end

	say("The numbers on the board could not all be read. Hold Alt a "
		.. "little longer and they will be tried again.")
end

--[[
	2.10.44: READ THE BADGES THE GAME DRAWS, WHILE HE HOLDS ALT.

	His own description of the overlay, through JAWS, is what makes this
	worth trying:

	    "0 (with a fire icon) means Fire Damage
	     1 means Environment
	     2-3 means Enemy Actions
	     4 means Enemies Emerge"

	    "One enemy is adjacent to a building ... marked with a red
	     number 2 ... The other enemy is located on the bottom right
	     side of the grid, marked with a red number 3"

	So the badges are not a separate numbering. They are positions in ONE
	sequence for the whole enemy turn, and the Vek take a consecutive
	block inside it. Two Vek, numbered 2 and 3, because Fire Damage took
	0 and Environment took 1. That is a real per-Vek ordering, drawn on
	the board, one number per Vek.

	THE SPRITE ROUTE IS CLOSED - no img/numbers artwork is drawn with the
	overlay, which his 23:56 log settled. But the companion has eyes, and
	they already read the shop's price badges off the screen. The mod
	knows where every Vek is, and tileToScreen turns that into a point.

	So Alt does the whole job: he holds the key, the GAME draws the
	order because that is what the game does, and the mod reads the
	numbers off the board while they are up. No key is faked, nothing is
	clicked, and the overlay is the game's to draw.

	ONE AT A TIME, chained through the callback. Firing four reads at
	once would leave four answers coming back against four waiting
	callers with no way to tell which belonged to which, and a number
	attached to the wrong Vek is worse than no number at all.

	THE BOX IS A FIRST AIM, not a measurement: centred on the Vek's tile
	and reaching above it, because that is where his description puts the
	number. Every box goes to the log with what came back, so the next
	log moves it rather than another guess.
--]]
local BADGE_W, BADGE_H, BADGE_DY = 90, 76, -46
local WIDE_W, WIDE_H = 300, 260   -- the measuring look, when nothing reads
local badgeAt = 0

function ITBBoard.readOrderBadges(why)
	if not inMission() then return end
	if ITBSpeech == nil or ITBSpeech.readRegionAsk == nil then return end

	-- Holding a key repeats it. One sweep every three seconds.
	local now = os.clock()
	if (now - badgeAt) < 3.0 then return end
	badgeAt = now

	local queued = aoQueuedOnly(aoSnapshot())
	if #queued == 0 then
		LOGF("ITB Board: order badges (%s) - no vek has an attack queued, "
			.. "so the overlay has no numbers to show", tostring(why))
		return
	end

	LOGF("ITB Board: order badges (%s) - reading %d vek while the overlay "
		.. "is up", tostring(why), #queued)

	local got, i, wide = {}, 0, nil
	local function finish()
		local numbered, seen = {}, {}
		local twice = false
		for _, r in ipairs(got) do
			if r.n == nil then return sayBadgeFailure(got, wide) end
			if seen[r.n] then twice = true end
			seen[r.n] = true
			numbered[#numbered + 1] = r
		end
		if twice then
			LOG("ITB Board: order badges - two vek read the same number, "
				.. "so the order is not trusted")
			say("The numbers on the board could not be told apart.")
			return
		end
		table.sort(numbered, function(a, b) return a.n < b.n end)
		local parts = {}
		for _, r in ipairs(numbered) do
			parts[#parts + 1] = string.format("%d, %s at %s", r.n, r.name, r.tile)
		end
		LOGF("ITB Board: order badges - read as %s", table.concat(parts, ", "))
		say("Attack order. " .. table.concat(parts, ". "))
	end

	local function nextOne()
		i = i + 1
		local e = queued[i]
		if e == nil then return finish() end

		local pawn = Board:GetPawn(e.id)
		local s = nil
		if pawn then
			pcall(function() s = ITBBoard.tileToScreen(pawn:GetSpace()) end)
		end
		if s == nil then
			LOGF("ITB Board: order badge for %s at %s - the tile has no "
				.. "screen point, so it is skipped", e.name, e.tile)
			got[#got + 1] = { name = e.name, tile = e.tile, n = nil }
			return nextOne()
		end

		local bx = math.floor(s.x - BADGE_W / 2 + 0.5)
		local by = math.floor(s.y + BADGE_DY + 0.5)

		-- The first vek also fixes where a wide look would go, if
		-- every small box comes back empty.
		if wide == nil then
			wide = {
				x = math.max(0, math.floor(s.x - WIDE_W / 2 + 0.5)),
				y = math.max(0, math.floor(s.y - WIDE_H / 2 + 0.5)),
				w = WIDE_W, h = WIDE_H, name = e.name,
			}
		end
		LOGF("ITB Board: order badge for %s at %s - box (%d,%d) %dx%d",
			e.name, e.tile, bx, by, BADGE_W, BADGE_H)

		ITBSpeech.readRegionAsk(bx, by, BADGE_W, BADGE_H, true, function(ans)
			local n = tonumber(ans)
			LOGF("ITB Board: order badge for %s read as %s", e.name,
				(ans == nil) and "no answer" or ("'" .. tostring(ans) .. "'"))
			got[#got + 1] = { name = e.name, tile = e.tile, n = n }
			nextOne()
		end)
	end

	nextOne()
end

--[[
	Ctrl A: the attack order, when it has been earned.

	Before the measurement has reached its bar this says so and offers
	nothing else. A list of Vek read out in some order would be heard as
	THE order and planned around, and a wrong order is worse for him
	than no order at all.
--]]
--[[
	2.10.52: THE ORDER IS KNOWN NOW, BECAUSE HE SAID IT.

	    "with the attack orders, it's always like this: 1st hazard like
	     fire, 2nd environment like air support, 3rd vek (vek attack in
	     the same order that they appeared), finally npc like train"

	"the same order that they appeared" is PAWN ID ASCENDING. The game
	hands out ids in creation order and his own logs show them climbing
	as the fight goes on - 224 and 225 on the first board, then 232,
	236, 245, 246, 249, 251, 253 as each new vek surfaced. So the thing
	the watcher has been trying to measure one turn at a time is a rule
	he already knew, and it is the candidate the watcher was ranking
	first.

	So Ctrl A now ANSWERS instead of refusing. The numbering follows the
	game's own legend, which his screenshot read out: the phases are
	numbered from 0 and the vek take a consecutive block inside them, so
	"3, Hornet at B3" is the number he will see over that Hornet.

	THE WATCHER IS NOT REMOVED. It keeps timing every enemy turn and
	holding what happens against this rule, and if a turn ever
	contradicts it he is told once and Ctrl A goes back to refusing.
	A rule taken on good authority still has to survive the evidence -
	that is the whole reason the watcher exists, and 2.10.39 is the
	reminder of what happens when something is believed without it.
--]]
--[[
	The phases ahead of the vek, so the numbers match the badges. Each is
	only counted when the board will actually run it, which is the same test
	the turn-order line already makes. (2.16.0: out of readAttackOrder, so
	that the Enemies buffer counts from the same place.)
--]]
local function earlierPhases()
	local before = {}
	pcall(function()
		local size = Board:GetSize()
		for y = 0, size.y - 1 do
			for x = 0, size.x - 1 do
				if boardIs("IsFire", Point(x, y)) then
					before[#before + 1] = "fire damage"
					return
				end
			end
		end
	end)
	pcall(function()
		-- The same test the turn-order line makes: tiles the environment
		-- has actually marked, not merely the mission having one.
		local tiles, envName = ITBBoard.environmentAll()
		if type(tiles) == "table" and #tiles > 0 then
			before[#before + 1] = envName or "the environment"
		end
	end)
	return before
end

function ITBBoard.inOrderSeen(list) return aoBySeen(list) end

function ITBBoard.readAttackOrder()
	if not inMission() then say("Not in a mission") return end

	if AO.beaten then
		LOG("ITB Board: attack order asked for, but an enemy turn has "
			.. "already contradicted pawn id order, so none is given")
		say("An enemy turn did not match the expected order, so the mod "
			.. "will not state one. The log has that turn.")
		return
	end

	local queued = aoQueuedOnly(aoSnapshot())
	if #queued == 0 then
		LOG("ITB Board: attack order asked for, nothing queued")
		say("No vek has an attack queued, so there is no order yet.")
		return
	end

	local before = earlierPhases()

	--[[
		2.11.25: THE TRAIN GOES AFTER THE VEK, NOT BEFORE THEM.

		    "why ctrl+a is giving me the train than the veks? this order
		     is wrong"

		    12:12:21  attack order read from pawn id ascending, after 1
		              earlier phase(s) - Train_Pawn (id 93), Hornet (id
		              94), Firefly (id 96)
		    12:12:38  turn phases this board will run - Enemy Actions ->
		              NPC Actions -> Enemies Emerge

		Two lines of the same log, disagreeing. The train is not a vek;
		it moves in NPC Actions, which the mod's own turn-order line
		puts AFTER Enemy Actions. Sorting every queued attacker by pawn
		id put it first because the game created it first.

		Pawn id order is still the rule WITHIN a phase - that is what
		the watcher measured and still checks. It just cannot reach
		across one. So the vek are listed first, in id order, and
		anything that is not a vek follows in its own phase, named as
		such.
	--]]
	local vekIds = {}
	pcall(function()
		for _, id in ipairs(extract_table(Board:GetPawns(TEAM_ENEMY))) do
			vekIds[id] = true
		end
	end)

	local vek, npcs = {}, {}
	for _, e in ipairs(queued) do
		if vekIds[e.id] then vek[#vek + 1] = e else npcs[#npcs + 1] = e end
	end

	--[[
		2.11.73: in the order the attacks APPEARED, not by pawn id.
		See aoSeeQueued for his boss-split turn, where the two halves
		act first and carry the highest ids on the board.

		The other two candidates go in the log beside it, so a reading
		he reports can be checked against all three without waiting for
		a turn to finish and the audit to run.
	--]]
	local seq = aoBySeen(vek)
	local after = aoBySeen(npcs)
	local parts = {}
	for _, w in ipairs(before) do
		parts[#parts + 1] = string.format("%d, %s", #parts, w)
	end
	local first = #parts
	for i, e in ipairs(seq) do
		-- Phases are numbered from 0, so the first vek takes the number
		-- after the last phase ahead of it.
		parts[#parts + 1] = string.format("%d, %s at %s",
			first + i - 1, e.name, e.tile)
	end

	for i, e in ipairs(after) do
		parts[#parts + 1] = string.format("%d, %s at %s, in NPC actions",
			first + #seq + i - 1, e.name, e.tile)
	end

	LOGF("ITB Board: attack order read from the order the attacks were "
		.. "queued, after %d earlier phase(s) - vek %s; then in NPC "
		.. "actions %s", #before, aoSeq(seq),
		(#after > 0) and aoSeq(after) or "none")
	LOGF("ITB Board: attack order - pawn id ascending would have said %s, "
		.. "the board's list order %s", aoSeq(aoByIdAsc(vek)),
		aoSeq(aoByList(vek)))
	say("Attack order. " .. table.concat(parts, ". "))
end

--[[
	2.11.33: what fills $1 and $2 in a bonus objective's words.

	One entry per placeholder the game has, taken from the calls
	BaseObjectives makes beside each id (missions/missions.lua). Matched
	on the id in order, so Kill_Five is found before Kill. See the note
	at the use.
--]]
local OBJ_NUMBERS = {
	{ "Kill_Five",  function(m) return m:GetKillBonus() end,
	                function(m) return m.KilledVek end },
	{ "Pacifist",   function(m) return m:GetPacifistCount() end,
	                function(m) return m.KilledVek end },
	{ "SelfDamage", function()  return Board:GetInfectedCount() end },
	{ "Debris",     function(m) return m:GetDebrisDestroyed() end },
	{ "Mechs",      function()  return Board:GetMechDamage() end },
	{ "Block",      function(m) return m.BlockedSpawns end },
	{ "Grid",       function(m) return m:GetDamage() end },
}
ITBBoard.OBJ_NUMBERS = OBJ_NUMBERS

function ITBBoard.readMission()
	if not inMission() then say("Not in a mission") return end

	local parts = {}

	if rawget(_G, "IsTestMechScenario") and IsTestMechScenario() then
		parts[#parts + 1] = "Virtual simulator, test mech"
	end

	pcall(function()
		if cap(Game, "Game", "GetTurnCount") then
			parts[#parts + 1] = "turn " .. tostring(Game:GetTurnCount())
		end
	end)
	pcall(function()
		if cap(Game, "Game", "GetPower") then
			-- GetPower() returns an object, not a number. The game itself
			-- reads it with :GetValue() (missions/missions.lua 260, 492).
			local okv, v = pcall(function() return Game:GetPower():GetValue() end)
			if okv and type(v) == "number" then
				parts[#parts + 1] = "power grid " .. tostring(v)
			end
		end
	end)

	local ec = nil
	pcall(function()
		if cap(Board, "Board", "GetEnemyCount") then
			ec = Board:GetEnemyCount()
		end
	end)
	if ec then parts[#parts + 1] = tostring(ec) .. " vek remaining" end

	local mission = GetCurrentMission()

	pcall(function()
		if type(mission.GetTurnLimit) == "function" then
			local tl = mission:GetTurnLimit()
			if type(tl) == "number" and tl > 0 then
				parts[#parts + 1] = "turn limit " .. tostring(tl)
			end
		end
	end)

	-- The environment (tides, air strikes, lightning) is drawn continuously,
	-- so it never counts as new text and was never spoken. It changes how a
	-- battle has to be played, so it is read here from what the game is
	-- currently showing.
	if ITBScreenText and ITBScreenText.prev then
		for id, entry in pairs(ITBScreenText.prev) do
			if type(id) == "string" and id:find("^Env_")
				and type(entry.text) == "string" and entry.text ~= "" then
				parts[#parts + 1] = "environment " .. entry.text
				break
			end
		end
	end

	-- Log raw objective data so its shape can be learned rather than assumed.
	--[[
		Objectives. Mission:GetObjectiveList() (missions/missions.lua 277)
		returns a plain Lua array of Objective objects, created as
		Objective(textKey, value, reward, potential). The game reads
		v.potential and v.rep from them.

		The last build logged "table with 2 entries" and then nothing: the
		entries are engine objects, and the generic dumper choked on them
		inside a pcall, silently. They are now read field by field, and the
		fields that actually exist are logged so the shape is known.
	--]]
	local okList, list = pcall(function() return mission:GetObjectiveList() end)
	if okList and type(list) == "table" then
		local spoken = {}

		for i, obj in ipairs(list) do
			local found = {}
			local fieldLog = {}

			for _, f in ipairs({ "text", "rep", "potential", "category", "value" }) do
				local okf, v = pcall(function() return obj[f] end)
				if okf and v ~= nil then
					found[f] = v
					fieldLog[#fieldLog + 1] = f .. "=" .. tostring(v)
				end
			end

			LOGF("ITB Board: objective %d [%s]: %s", i, type(obj),
				(#fieldLog > 0) and table.concat(fieldLog, " ") or "no readable fields")

			-- Turn the localisation key into the text the player sees.
			local words = nil
			if type(found.text) == "string" then
				local okt, t = pcall(function()
					if ITBScreenText then return ITBScreenText.raw(found.text) end
					return GetText(found.text)
				end)
				-- The bonus objectives are drawn on screen with their
				-- progress filled in ("Kill at least 5 Enemies (Current:
				-- 0)"), and screen text keeps each id's drawn words. Asking
				-- GetText for the id alone returned the id itself in the
				-- 0.41.0 session, which is how the raw key was being read
				-- out, so the drawn words come first.
				local drawn = nil
				if ITBScreenText and ITBScreenText.textFor then
					drawn = ITBScreenText.textFor(found.text)
				end

				if drawn then
					words = drawn
				elseif okt and type(t) == "string" and t ~= "" and t ~= found.text then
					words = t
				else
					words = found.text:gsub("_", " ")
				end
			end

			--[[
				"$1" is a placeholder, and what fills it depends on the
				objective. For the asset bonus it is the building's name
				(GetText(mission.AssetId .. "_Name"), missions.lua 786) and
				its tile is mission.AssetLoc (missions.lua 598).

				In the 0.42.0 session that name was pasted into EVERY
				placeholder, turning "Kill at least $1 Enemies" into "Kill
				at least Emergency Batteries Enemies at D4". The objective's
				own category says which is which: the asset bonus is
				category 1, as the log showed for this mission.
			--]]
			local isAsset = (found.category == 1)
				or (type(found.text) == "string" and found.text:find("Asset"))

			if words and words:find("%$[12]") and not isAsset then
				--[[
					2.11.33: THE NUMBER IS THE MISSION'S, NOT THE ID'S.

					    "pressing o will tell me I need to kill 5 veks
					     altough now in normal difficulty it's 7"

					The id is Bonus_Simple_Kill_Five and the number in
					it is part of a name, not a value. The game works
					it out per difficulty (missions.lua):

					    function Mission:GetKillBonus()
					        if GetDifficulty() == DIFF_EASY then
					            return 5
					        elseif GetDifficulty() == DIFF_UNFAIR then
					            return 7
					        else
					            return 7

					so reading "Five" out of the id was right on Easy
					and wrong everywhere else. His own log has the game
					drawing the true figure the whole time: 16:58:06,
					"Kill at least 7 Enemies".

					Every placeholder has a call behind it, and
					BaseObjectives names them all:

					    Game:AddObjective("Bonus_Grid",   tostring(self:GetDamage()), ...)
					    Game:AddObjective("Bonus_Mechs",  tostring(Board:GetMechDamage()), ...)
					    Game:AddObjective("Bonus_Debris", tostring(self:GetDebrisDestroyed()), ...)
					    Game:AddObjective("Bonus_Pacifist", tostring(self:GetPacifistCount()),
					                      tostring(self.KilledVek), ...)
					    Game:AddObjective("Bonus_SelfDamage", tostring(Board:GetInfectedCount()), ...)
					    Game:AddObjective(base, tostring(self.BlockedSpawns), ...)
					    Game:AddObjective("Bonus_Kill_Five", tostring(self:GetKillBonus()),
					                      tostring(self.KilledVek), ...)

					That table is this one. When a call will not answer
					the line is still clipped rather than filled with a
					guess - a slightly short objective beats a
					confident wrong one.
				--]]
				local filled1, filled2 = nil, nil
				for _, e in ipairs(OBJ_NUMBERS) do
					if found.text:find(e[1]) then
						pcall(function() filled1 = e[2](mission) end)
						if e[3] ~= nil then
							pcall(function() filled2 = e[3](mission) end)
						end
						break
					end
				end
				if filled1 ~= nil then
					words = words:gsub("%$1", tostring(filled1))
				end
				if filled2 ~= nil then
					words = words:gsub("%$2", tostring(filled2))
				end
				if words:find("%$[12]") then
					-- Better a slightly clipped objective than a wrong one.
					words = words:gsub("%s*%b()", ""):gsub("%$[12]%s*", "")
				end
			end

			if words and words:find("%$1") then
				local name = nil
				pcall(function()
					if type(mission.AssetId) == "string" and mission.AssetId ~= "" then
						local id = mission.AssetId .. "_Name"
						local t = ITBScreenText and ITBScreenText.raw(id) or GetText(id)
						if type(t) == "string" and t ~= "" then name = t end
					end
				end)
				words = words:gsub("%$1", name or "objective building")

				pcall(function()
					local loc = mission.AssetLoc
					if loc ~= nil and loc.x ~= nil and loc.x >= 0 then
						words = words .. " at " .. label(loc)
					end
				end)
			end

			if words then
				local bit = string.format("Objective %d, %s", i, words)
				if type(found.potential) == "number" and found.potential > 0 then
					--[[
						An objective says what it pays as well as how much:
						its category is the game's own REWARD_REP,
						REWARD_POWER or REWARD_TECH (missions/missions.lua
						sets REWARD_POWER for asset objectives). These are
						the star and lightning icons, which cannot be read
						on the island map but are readable here.
					--]]
					local kinds = {
						[rawget(_G, "REWARD_REP") or -99]   = "reputation",
						[rawget(_G, "REWARD_POWER") or -98] = "grid power",
						[rawget(_G, "REWARD_TECH") or -97]  = "a reactor core",
					}
					local kind = kinds[found.category]

					if kind then
						bit = bit .. string.format(", reward up to %d %s", found.potential, kind)
					else
						bit = bit .. string.format(", reward up to %d", found.potential)
					end
				end
				spoken[#spoken + 1] = bit
			end
		end

		if #spoken > 0 and sink ~= nil then
			for _, one in ipairs(spoken) do parts[#parts + 1] = one end
		elseif #spoken > 0 then
			parts[#parts + 1] = table.concat(spoken, ". ")
		elseif #list > 0 then
			parts[#parts + 1] = string.format(
				"%d objectives, text not readable yet", #list)
		end
	end

	--[[
		2.10.36: THE OBJECTIVE THE GAME IS DRAWING, WHEN THE LIST HAS
		NONE.

		    "why objective is not mentioned in this last mission ?"

		Because GetObjectiveList() is empty here. His 23:15 log has O
		pressed seven times, and all each one produced was:

		    ITB Board: mission:GetMaxEnemy() = 6
		    ITB Board: mission:GetKilledVek() = 0

		Not a single "ITB Board: objective 1" line - the loop above
		never ran one iteration, so the list came back with nothing in
		it.

		The game is drawing the objective all the same, and the screen
		text caught it twice:

		    23:03:22  burst: Survive the Fight | Primary Objective
		    23:22:39  burst: turns | Defend the Renfield Bomb until it
		              explodes

		which are the game's own strings:

		    Objective_Title_Final = "Primary Objective"     (text.lua)
		    Mission_Final_Obj     = "Survive the Fight"     (text_missions)
		    Mission_Final_Two_Obj = "Defend the Renfield Bomb until it
		                             explodes"

		So when the list is empty the drawn text answers instead. The
		match is on the id, not the words - anything ending _Obj, which
		is how every mission names its objective string - so this is not
		a special case for the Volcanic Hive but a second source for
		any mission whose list does not carry one.

		The list keeps priority: where it has entries they are the
		fuller answer, carrying the bonus objectives and their rewards.
	--]]
	if not okList or type(list) ~= "table" or #list == 0 then
		local drawn = {}
		pcall(function()
			if ITBScreenText == nil or ITBScreenText.prev == nil then return end
			for id, e in pairs(ITBScreenText.prev) do
				if type(id) == "string" and id:find("_Obj$")
					and type(e.text) == "string" and e.text ~= "" and e.text ~= id then
					drawn[#drawn + 1] = { id = id, text = e.text,
						order = e.order or 0 }
				end
			end
		end)
		table.sort(drawn, function(a, b) return a.order < b.order end)

		if #drawn > 0 then
			local said = {}
			for _, d in ipairs(drawn) do
				said[#said + 1] = (d.text:gsub("[\r\n]+", " "))
				LOGF("ITB Board: the objective list is empty, so the "
					.. "objective is read from what the game drew - %s = %s",
					d.id, d.text)
			end
			parts[#parts + 1] = "objective, " .. table.concat(said, ". ")
		else
			LOG("ITB Board: the objective list is empty and the game has "
				.. "drawn no _Obj text either, so no objective is claimed")
		end
	end

	--[[
		2.11.34: THE TIME POD OBJECTIVE, WHICH IS IN NEITHER LIST.

		    "in missions that a time pod falls an additional objective
		     appears to protect this time pos but pressing o will not
		     mention this objective"

		Right, and it could not have been. A pod objective is not a
		Mission objective at all: nothing in the game's Lua ever
		mentions the strings it is drawn from -

		    Pod_Objective           = "Protect the Time Pod"
		    Pod_Failed              = "Protect the Time Pod (Failed)"
		    Secret_Objective        = "Protect the Strange Pod"
		    Secret_Objective_Failed = "Protect the Strange Pod (Failed)"

		(text.lua 629-633) - so it is added engine side, and
		GetObjectiveList never carries it. The _Obj fallback above
		misses it too, because none of those four ids ends in _Obj.

		Two sources, in this order:

		  the game's own line, when the panel has drawn it. That is the
		  only thing that knows whether it says (Failed), so it wins and
		  nothing is worked out from it.

		  the board, through podTiles, which 1.60.0 already built for
		  the "where is the pod" key. A pod on the board IS the
		  objective, and where it sits is the part he has to act on.

		Silence stays silence: no pod drawn and no pod on the board
		means no claim, because a pod already collected leaves neither.
	--]]
	pcall(function()
		local POD_IDS = { "Pod_Objective", "Pod_Failed",
		                  "Secret_Objective", "Secret_Objective_Failed" }
		local drawnPod = nil
		if ITBScreenText ~= nil and ITBScreenText.prev ~= nil then
			for _, id in ipairs(POD_IDS) do
				local e = ITBScreenText.prev[id]
				if type(e) == "table" and type(e.text) == "string"
					and e.text ~= "" and e.text ~= id then
					drawnPod = (e.text:gsub("[\r\n]+", " "))
					break
				end
			end
		end

		local tiles = ITBBoard.podTiles and ITBBoard.podTiles() or {}
		local where = nil
		if type(tiles) == "table" and #tiles > 0 then
			local spots = {}
			for _, p in ipairs(tiles) do spots[#spots + 1] = label(p) end
			where = table.concat(spots, " and ")
		end

		if drawnPod ~= nil then
			parts[#parts + 1] = drawnPod
				.. (where and (", at " .. where) or "")
			LOGF("ITB Board: the pod objective is the game's own line - "
				.. "%s, pod on the board at %s", drawnPod,
				where or "nowhere the mod can find")
		elseif where ~= nil then
			--[[
				No drawn line to copy, so the game's own wording for it
				is asked for by id rather than written here.
			--]]
			local t = nil
			pcall(function()
				t = ITBScreenText and ITBScreenText.raw("Pod_Objective")
					or GetText("Pod_Objective")
			end)
			if type(t) ~= "string" or t == "" or t == "Pod_Objective" then
				t = "Protect the Time Pod"
			end
			parts[#parts + 1] = t .. ", at " .. where
			LOGF("ITB Board: the panel has not drawn a pod objective, but "
				.. "the board has a pod at %s, so it is read from that",
				where)
		end
	end)

	for _, name in ipairs({ "GetMaxEnemy", "GetKilledVek" }) do
		pcall(function()
			if type(mission[name]) == "function" then
				LOGF("ITB Board: mission:%s() = %s", name,
					tostring(mission[name](mission)))
			end
		end)
	end

	pcall(function()
		local k = mission:GetKilledVek()
		if type(k) == "number" and k > 0 then
			parts[#parts + 1] = tostring(k) .. " vek killed"
		end
	end)

	if #parts == 0 then
		say("No mission information available")
	else
		if sink ~= nil then sink.lines = parts end
		say(table.concat(parts, ". "))
	end
end

--[[
	WHAT THE REVIEW BUFFERS READ DURING A FIGHT (2.16.0).

	Each of these gives a list of lines. The threats, the mission, the
	environment and the tile come out of the very functions behind T, O,
	Ctrl E and I, through linesFrom, so a buffer and a key cannot say two
	different things about one board. The two below have no key that says
	quite the same: every vek with what it is about to do, and every unit
	of his with whether it can still act.
--]]
local function markedPoints()
	local marks = {}
	pcall(function()
		local size = Board:GetSize()
		for y = 0, size.y - 1 do
			for x = 0, size.x - 1 do
				local p = Point(x, y)
				if boardIs("IsTargeted", p) == true
					or boardIs("IsDangerous", p) == true then
					marks[#marks + 1] = p
				end
			end
		end
	end)
	return marks
end

local function victimWords(p)
	local who = boardGet("GetPawn", p)
	if who then return label(p) .. " where " .. pawnName(who) .. " stands" end
	if boardIs("IsBuilding", p) then return label(p) .. ", a building" end
	return label(p)
end

local function keyPoint(key)
	local x, y = tostring(key):match("^(%-?%d+),(%-?%d+)$")
	if x == nil then return nil end
	return Point(tonumber(x), tonumber(y))
end

function ITBBoard.enemyLines()
	local ids = pawnIdList(TEAM_ENEMY)
	if #ids == 0 then return { "No vek on the board" } end

	-- What the marks on the board are, by the unit that makes them.
	local does = {}
	local marks = markedPoints()
	if #marks > 0 then
		for key, e in pairs(explainMarks(marks)) do
			local p = keyPoint(key)
			for _, h in ipairs((p ~= nil and e.hits) or {}) do
				if h.id ~= nil then
					does[h.id] = does[h.id] or {}
					local words = string.format("%s for %s damage",
						victimWords(p), tostring(h.damage))
					if #e.hits > 1 then
						words = words .. string.format(", %s in total from %d "
							.. "attackers", tostring(e.damage), #e.hits)
					end
					table.insert(does[h.id], { key = key, words = words })
				end
			end
		end
	end

	local queued, idle = {}, {}
	for _, id in ipairs(ids) do
		local pawn = Board:GetPawn(id)
		if pawn then
			local e = { id = id, pawn = pawn }
			if aoQueued(pawn) or does[id] ~= nil then queued[#queued + 1] = e
			else idle[#idle + 1] = e end
		end
	end
	queued = aoBySeen(queued)

	--[[
		The number is the one Ctrl A gives and the game draws, counted from
		0 with fire and the environment ahead of the vek. Once a turn has
		contradicted the order no number is given, as Ctrl A gives none.
	--]]
	local first = #earlierPhases()
	local out = {}
	for i, e in ipairs(queued) do
		local bit = unitPhrase(e.pawn, statusWords(e.pawn, true))
		local hits = does[e.id]
		if hits ~= nil then
			table.sort(hits, function(a, b) return a.key < b.key end)
			local words = {}
			for _, h in ipairs(hits) do words[#words + 1] = h.words end
			bit = bit .. ". About to hit " .. table.concat(words, " and ")
		else
			local shot = nil
			pcall(function() shot = ITBBoard.queuedShot(e.pawn) end)
			local words = {}
			if shot ~= nil then
				pcall(function() words = ITBBoard.shotWords(shot.hits) or {} end)
			end
			bit = bit .. ((#words > 0)
				and (". About to hit " .. table.concat(words, " and "))
				or ". It has an attack queued")
		end
		if not AO.beaten then bit = (first + i - 1) .. ", " .. bit end
		out[#out + 1] = bit
	end
	for _, e in ipairs(idle) do
		out[#out + 1] = unitPhrase(e.pawn, statusWords(e.pawn, true))
			.. ". No attack queued"
	end
	return out
end

local function ownIds()
	local out, seen = {}, {}
	for _, team in ipairs({ TEAM_MECH, TEAM_PLAYER }) do
		for _, id in ipairs((type(team) == "number") and pawnIdList(team) or {}) do
			if not seen[id] then
				seen[id] = true
				out[#out + 1] = id
			end
		end
	end
	return out, seen
end

local function ownLine(pawn)
	local name = pawnName(pawn)
	if pawnIs(pawn, "IsDead") then return name .. ", destroyed" end
	local sp = pawnGet(pawn, "GetSpace")
	if sp == nil or not isPoint(sp) or sp.x < 0 then
		return name .. ", not on the board yet"
	end

	local marks = statusWords(pawn, true)
	local mv = pawnGet(pawn, "GetMoveSpeed")
	if mv then table.insert(marks, 1, "move " .. tostring(mv)) end
	local bit = unitPhrase(pawn, marks)
	if ITBWeapons == nil or trait(pawn, "IsNeutral", "Neutral") then return bit end
	if ITBWeapons.canAct(pawn) == false then return bit .. ". Turn over" end
	if ITBWeapons.hasMoved(pawn) then return bit .. ". Has moved, can still act" end
	return bit .. ". Has not moved"
end

function ITBBoard.ownLines()
	local out = {}
	for _, id in ipairs((ownIds())) do
		local pawn = Board:GetPawn(id)
		if pawn then out[#out + 1] = ownLine(pawn) end
	end
	if #out == 0 then out[1] = "No mechs on the board" end
	return out
end

-- The unit the game has selected; failing that, his unit under the cursor.
local function selectedOwn()
	local _, mine = ownIds()
	local id = nil
	pcall(function() id = Board:GetSelectedPawnId() end)
	if id ~= nil and mine[id] then return Board:GetPawn(id) end
	local under = ITBBoard.cursor and boardGet("GetPawn", ITBBoard.cursor) or nil
	if under ~= nil then
		local ok, uid = pcall(function() return under:GetId() end)
		if ok and mine[uid] then return under end
	end
	return nil
end

function ITBBoard.selectedLines()
	local pawn = selectedOwn()
	if pawn == nil then
		return { "No unit of yours is selected. A, S and D select your mechs" }
	end
	local out = { ownLine(pawn) }

	local weapons = {}
	pcall(function() weapons = pawn:GetPoweredWeapons() or {} end)
	for i = 1, 2 do
		local id = weapons[i]
		if type(id) == "string" and id ~= "" then
			-- "_A", "_B" and "_AB" are the fitted upgrades; the name and the
			-- words belong to the weapon without them, the damage to the
			-- weapon with them.
			local base = id:match("^(.-)_A?B?$") or id
			if base == "" or rawget(_G, base) == nil then base = id end
			local def = rawget(_G, id) or rawget(_G, base)
			local bits = { string.format("Weapon %d, %s", i,
				skillText(base .. "_Name") or base) }
			local dmg = type(def) == "table" and def.Damage or nil
			if type(dmg) == "number" and dmg > 0 then
				bits[#bits + 1] = "damage " .. dmg
			end
			local uses = ITBWeapons and ITBWeapons.usesPhrase(pawn, i) or nil
			if uses then bits[#bits + 1] = uses end
			out[#out + 1] = table.concat(bits, ", ")
			local blurb = ITBWeapons and ITBWeapons.weaponBlurb(pawn, i) or nil
			if blurb then out[#out + 1] = blurb end
		end
	end
	local why = nil
	pcall(function() why = ITBWeapons.attackRefusal(pawn) end)
	if type(why) == "string" then out[#out + 1] = why end
	return out
end

function ITBBoard.threatLines()
	return ITBBoard.linesFrom(ITBBoard.readThreats)
end

function ITBBoard.missionLines()
	local out = {}
	for _, fn in ipairs({ ITBBoard.readMission, ITBBoard.readEnvironment,
		ITBBoard.readSpawns }) do
		for _, line in ipairs(ITBBoard.linesFrom(fn)) do out[#out + 1] = line end
	end
	return out
end

function ITBBoard.tileLines(p)
	local parts = ITBBoard.linesFrom(function() ITBBoard.tileFull(p) end)
	local tips = {}
	pcall(function() tips = ITBBoard.tileTips(p) or {} end)
	local out = {}
	for i, w in ipairs(parts) do
		-- The square and what is on it are one line.
		if i == 2 then out[1] = out[1] .. ", " .. w
		else out[#out + 1] = w end
	end
	for _, t in ipairs(tips) do out[#out + 1] = t end
	return out
end

--[[
	Everything above can only change when one of these does. Asked on each
	press, so that a buffer is built again after a move, a push or a new
	turn and not otherwise: working out the threats fires every vek's
	weapon on paper.
--]]
function ITBBoard.stamp()
	local bits = {}
	local function add(v) bits[#bits + 1] = tostring(v) end
	pcall(function() add(Game:GetTurnCount()) add(Game:GetTeamTurn()) end)
	pcall(function() add(Game:GetPower():GetValue()) end)
	pcall(function() add(Board:GetSelectedPawnId()) end)
	pcall(function()
		for _, id in ipairs(extract_table(Board:GetPawns(TEAM_ANY or -1))) do
			local pawn = Board:GetPawn(id)
			if pawn then
				local p = pawn:GetSpace()
				add(id) add(p.x) add(p.y)
				add(pawnGet(pawn, "GetHealth")) add(aoQueued(pawn))
				add(pawnIs(pawn, "IsActive"))
				add(table.concat(statusWords(pawn, true), "/"))
				if ITBWeapons then add(ITBWeapons.hasMoved(pawn)) end
			end
		end
	end)
	pcall(function()
		local size = Board:GetSize()
		for y = 0, size.y - 1 do
			for x = 0, size.x - 1 do
				local p = Point(x, y)
				local n = 0
				for i, call in ipairs({ "IsTargeted", "IsDangerous", "IsFire",
					"IsSmoke", "IsAcid", "IsSpawning" }) do
					if boardIs(call, p) == true then n = n + 2 ^ (i - 1) end
				end
				add(n) add(boardGet("GetTerrain", p)) add(boardGet("GetHealth", p))
			end
		end
	end)
	return table.concat(bits, ",")
end

function ITBBoard.readWeapons()
	if not inMission() then say("Not in a mission") return end

	local c    = ensureCursor()
	local pawn = boardGet("GetPawn", c)
	if pawn == nil then sayf("Nothing at %s", label(c)) return end

	local ok, weapons = pcall(function() return pawn:GetPoweredWeapons() end)
	if not ok or type(weapons) ~= "table" then
		say("Cannot read weapons for this unit")
		return
	end

	local lines = { pawnName(pawn) .. "." }
	local found = false

	for i = 1, 2 do
		local wid = weapons[i]
		if wid then
			found = true
			local bit = string.format("Weapon %d, %s", i, tostring(wid))
			local skill = rawget(_G, wid)

			if type(skill) == "table" then
				pcall(function()
					if type(skill.GetName) == "function" then
						local n = skill:GetName()
						if n and n ~= "" then
							bit = string.format("Weapon %d, %s", i, tostring(n))
						end
					end
				end)

				local oldPawn = rawget(_G, "Pawn")
				_G.Pawn = pawn
				pcall(function()
					local targets = extract_table(
						skill:GetTargetArea(pawn:GetSpace()))
					bit = bit .. string.format(", %d targets", #targets)
				end)
				_G.Pawn = oldPawn
			end

			lines[#lines + 1] = bit
		end
	end

	if not found then
		say(pawnName(pawn) .. " has no powered weapons")
	else
		-- 2.11.3: and here, where "5 targets Titan Fist" was two
		-- weapons running together. See readEnemies.
		say(table.concat(lines, ". "))
	end
end

function ITBBoard.readMoves()
	if not inMission() then say("Not in a mission") return end

	local c    = ensureCursor()
	local pawn = boardGet("GetPawn", c)
	if pawn == nil then sayf("Nothing at %s", label(c)) return end

	local ok, tiles = pcall(function()
		return extract_table(Board:GetReachable(
			pawn:GetSpace(), pawn:GetMoveSpeed(), pawn:GetPathProf()))
	end)

	if not ok or tiles == nil then
		say("Cannot read movement for this unit")
		return
	end
	--[[
		2.10.0: this is a reading, not a ruling. The list comes from
		Board:GetReachable, so an empty one is the game's answer for an
		ordinary mech - it is reported as the game's answer rather than
		stated as a fact about where this unit may go.
	--]]
	if #tiles == 0 then
		say("The game lists no moves for this unit")
		return
	end

	local names = {}
	for i, p in ipairs(tiles) do
		if i <= 12 then names[#names + 1] = label(p) end
	end

	sayf("%s can reach %d tiles. %s%s",
		pawnName(pawn), #tiles, table.concat(names, ", "),
		(#tiles > 12) and ", and more" or "")
end

-- ----------------------------------------------------------- diagnostics

--[[
	Spoken answer to "why aren't the board keys doing anything". Also
	probes the optional methods and logs exactly which ones this install
	provides.
--]]
function ITBBoard.diagnose()
	local parts = {}

	parts[#parts + 1] = "Board object " .. (Board and "present" or "missing")

	local mission = nil
	pcall(function() mission = GetCurrentMission and GetCurrentMission() end)
	parts[#parts + 1] = "current mission " .. (mission and "yes" or "no")

	pcall(function()
		if rawget(_G, "IsTestMechScenario") then
			parts[#parts + 1] = "test simulator " ..
				(IsTestMechScenario() and "yes" or "no")
		end
	end)

	if Board ~= nil then
		local missing = {}
		for _, n in ipairs({ "GetSize", "GetPawn", "GetPawns", "GetTerrain",
		                     "IsBuilding", "GetHealth", "IsFire", "IsSmoke",
		                     "IsAcid", "IsFrozen", "IsShield", "IsPod",
		                     "IsSpawning", "IsCracked", "IsDamaged", "IsBlocked",
		                     "IsDangerous", "IsPowered", "IsUniqueBuilding",
		                     "GetReachable", "GetEnemyCount" }) do
			if not cap(Board, "Board", n) then missing[#missing + 1] = n end
		end

		if #missing > 0 then
			-- Say what is missing and what it costs, rather than a count
			-- and a pointer to a log the player cannot read mid-game.
			local consequences = {
				IsShield = "shielded units are not announced. Nothing else is affected",
				IsPowered = "powered buildings are not reported",
				IsUniqueBuilding = "objective buildings are not marked",
				GetReachable = "move ranges are unavailable",
				GetEnemyCount = "the vek count is unavailable",
			}
			local said = {}
			for _, n in ipairs(missing) do
				said[#said + 1] = n .. (consequences[n] and (", so " .. consequences[n]) or "")
			end
			-- Say plainly that this is a limit of the install, not a fault.
			parts[#parts + 1] = "One limit of this install: " .. table.concat(said, ". ")
				.. ". This needs the memedit extension, which is switched off"
			LOGF("ITB Board: missing Board functions: %s",
				table.concat(missing, ", "))
		else
			parts[#parts + 1] = "all board functions present"
		end
	end

	say(table.concat(parts, ". "))
end

-- Helpers shared with the weapons module.
ITBBoard.boardIs      = boardIs
ITBBoard.boardGet     = boardGet
ITBBoard.pawnIs       = pawnIs
ITBBoard.pawnGet      = pawnGet
ITBBoard.healthPhrase = healthPhrase
ITBBoard.terrainWord  = terrainWord
ITBBoard.maxHealth    = maxHealth

--[[
	Start watching as soon as there is a board to watch.

	Waiting until the first Ctrl E would mean that press reads an empty
	capture: the wrappers only see what is drawn after they go on. One
	frame inside a mission is enough, and it happens long before the
	player asks anything.
--]]
if not MARKS.hooked then
	MARKS.hooked = true
	pcall(function()
		modApi.events.onFrameDrawStart:subscribe(function()
			if Board ~= nil then
				pcall(ITBBoard.installMarkCapture)
				pcall(ITBBoard.watchAttackOrder)
			end
		end)
	end)
end

--[[
	Tiles a mission has singled out, read off the board itself.

	1.82.0, from a question about an objective on the R.S.T. island:
	"Terraform the grassland back to desert". The game's own mission
	script (missions/sand/mission_terraform.lua) decides whether it is
	done exactly like this:

	    local grass = Board:GetZone("grass")
	    for i = 1, grass:size() do
	        if Board:GetCustomTile(grass:index(i)) == "ground_grass.png" then
	            grassFound = true
	            Board:MarkSpaceDesc(grass:index(i), "grassland")

	and when no grass is found it sets TerraformComplete. So the tiles
	still carrying ground_grass.png ARE the remaining objective, and
	GetCustomTile answers for any tile without going near the save.

	Nothing here is special to that mission: every custom tile on the
	board is gathered and grouped by its artwork, so whatever a mission
	paints on the ground can be counted and located.
--]]
function ITBBoard.customTiles()
	local groups, order = {}, {}
	if Board == nil then return groups, order end

	for x = 0, 7 do
		for y = 0, 7 do
			local p = Point(x, y)
			local tile = boardGet("GetCustomTile", p)
			if type(tile) == "string" and tile ~= "" then
				if groups[tile] == nil then
					groups[tile] = {}
					order[#order + 1] = tile
				end
				table.insert(groups[tile], p)
			end
		end
	end
	return groups, order
end

function ITBBoard.readCustomTiles()
	if not inMission() then say("Not in a mission") return end

	local groups, order = ITBBoard.customTiles()
	if #order == 0 then
		LOG("ITB Board: no custom tiles on this board")
		say("No special ground on this board.")
		return
	end

	local parts = {}
	for _, path in ipairs(order) do
		local tiles = groups[path]
		local names = {}
		for _, p in ipairs(tiles) do names[#names + 1] = label(p) end
		table.sort(names)
		LOGF("ITB Board: %d tile(s) of %s at %s", #tiles, tostring(path),
			table.concat(names, " "))
		parts[#parts + 1] = string.format("%d %s tile%s: %s",
			#tiles, ITBBoard.tileWord(path), (#tiles == 1) and "" or "s",
			table.concat(names, ", "))
	end

	say(table.concat(parts, ". "))
end

return ITBBoard
