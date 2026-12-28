-- ITB Access - squad and pilot stats (0.66.0)
--
-- The numbers on the mech screen - health pips, move, XP, reactor cores -
-- are drawn as pictures, so no screen reading can reach them. Without them
-- there is no way to judge an upgrade. They are read here from the game's
-- own saved squad instead.
--
-- Source: SquadData holds pawn0..2 (the loader reads it the same way,
-- modapi/savedata.lua). A pawn table carries its type, health, max_health,
-- primary and secondary weapons, its pilot and its reactor. A pilot's
-- definition carries Name and Skill (pilots.lua), and a skill's words are
-- GetText("Pilot_" .. Skill .. "_Title") and "_Text" (localization/
-- Tooltips.csv: Pilot_Extra_XP_Title = "Experienced").
--
-- The 0.59.0 log gave the real field names: SquadData carries cores, money
-- (reputation) and repairs, and each mech carries health, max_health,
-- primary, healthPower, movePower, primary_mod1 and primary_mod2. Weapon
-- upgrade costs come from the weapon definition (Prime_Punchmech has
-- Upgrades = 2 and UpgradeCost = { 2, 3 }, weapons_prime.lua) and their
-- names from GetText(weapon .. "_Upgrade1" / "_Upgrade2").
--
-- What is still unknown is how an INSTALLED upgrade is recorded, so those
-- tables are logged one level deeper to find out.

ITBStats = { logged = false }

local S = ITBStats

local function text(id)
	if type(id) ~= "string" or id == "" then return nil end
	local t
	if ITBScreenText then t = ITBScreenText.raw(id) else t = GetText(id) end
	if type(t) == "string" and t ~= "" and t ~= id then return t end
	return nil
end

local function num(v)
	return (type(v) == "number") and v or nil
end

-- Anything that looks like experience, whatever the field is called.
local function findNumber(tbl, patterns)
	if type(tbl) ~= "table" then return nil end
	for k, v in pairs(tbl) do
		if type(v) == "number" and type(k) == "string" then
			for _, pat in ipairs(patterns) do
				if k:lower():find(pat) then return v, k end
			end
		end
	end
	return nil
end

--[[
	What a mech's weapon upgrades are called, what they cost, and whether
	they can be afforded right now.
--]]
function weaponUpgrades(p, cores)
	local weapon = p.primary
	if type(weapon) ~= "string" or weapon == "" then return nil end

	local def = rawget(_G, weapon)
	if type(def) ~= "table" or type(def.UpgradeCost) ~= "table" then return nil end

	local out = {}
	for i = 1, (def.Upgrades or #def.UpgradeCost) do
		local name = text(weapon .. "_Upgrade" .. i) or ("upgrade " .. i)
		local cost = def.UpgradeCost[i]
		if cost then
			out[#out + 1] = string.format("%s costs %d core%s%s", name, cost,
				(cost == 1) and "" or "s",
				(cores ~= nil and cores < cost) and ", not affordable" or "")
		end
	end

	if #out == 0 then return nil end
	return table.concat(out, ", ")
end

local function logTable(label, tbl)
	if type(tbl) ~= "table" then
		LOGF("ITB Stats: %s = %s", label, tostring(tbl))
		return
	end
	local kv = {}
	for k, v in pairs(tbl) do
		kv[#kv + 1] = tostring(k) .. "=" .. (type(v) == "table" and "<table>" or tostring(v))
	end
	table.sort(kv)
	LOGF("ITB Stats: %s { %s }", label, table.concat(kv, " "))
end

local function pilotWords(pilot)
	if type(pilot) ~= "table" then return nil end

	local def = type(pilot.id) == "string" and rawget(_G, pilot.id) or nil
	local name = (type(def) == "table" and text(def.Name)) or pilot.name or pilot.id
	local parts = { tostring(name or "unknown pilot") }

	if type(def) == "table" and type(def.Skill) == "string" then
		local title = text("Pilot_" .. def.Skill .. "_Title")
		local desc  = text("Pilot_" .. def.Skill .. "_Text")
		if title then
			parts[#parts + 1] = desc and (title .. ", " .. desc:gsub("\\n", " "))
				or title
		end
	end

	local xp = findNumber(pilot, { "exp", "xp" })
	if xp then parts[#parts + 1] = xp .. " experience" end

	local lvl = findNumber(pilot, { "level", "rank" })
	if lvl then parts[#parts + 1] = "level " .. lvl end

	return table.concat(parts, ", ")
end

function mechWords(p, index)
	if type(p) ~= "table" then return nil end

	local parts = { text(p.type) or tostring(p.type or ("mech " .. index)) }

	local hp, maxhp = num(p.health), num(p.max_health)
	if hp and maxhp then parts[#parts + 1] = string.format("health %d of %d", hp, maxhp)
	elseif hp then parts[#parts + 1] = "health " .. hp end

	local def = type(p.type) == "string" and rawget(_G, p.type) or nil
	local move = num(p.move) or num(p.movement)
		or (type(def) == "table" and num(def.MoveSpeed)) or nil
	if move then parts[#parts + 1] = "move " .. move end

	for _, slot in ipairs({ "primary", "secondary" }) do
		local w = p[slot]
		if type(w) == "string" and w ~= "" then
			parts[#parts + 1] = text(w .. "_Name") or w
		end
	end

	local pw = pilotWords(p.pilot)
	if pw then parts[#parts + 1] = "pilot " .. pw end

	return table.concat(parts, ", ")
end

--[[
	Re-read the save file, so the figures are current.

	SquadData is loaded once and then goes stale: after a mission or a
	purchase the mod still reported the old reputation and cores until the
	player went out to the menu and back, which is simply the game reloading
	its save. The mod loader can do that directly
	(RestoreGameVariables, modapi/savedata.lua), and the game writes the
	file whenever anything important happens, so this brings the figures up
	to date without leaving the island map.

	Throttled, because it reads a file from disk.
--]]
-- Long ago, so the first read always refreshes.
local lastRefresh = -1000

function ITBStats.refresh(force)
	local now = os.clock()
	if not force and (now - lastRefresh) < 2 then return end
	lastRefresh = now

	local restore = rawget(_G, "RestoreGameVariables")
	if type(restore) ~= "function" then return end

	local ok, err = pcall(restore)
	if not ok then LOGF("ITB Stats: could not re-read the save: %s", tostring(err)) end
end

--[[
	Whether the save holds a squad at all.

	1.84.0, and the answer to "I have to go to the main menu and come back
	before the screens are right". The comment above refresh() assumed the
	game writes a complete save "whenever anything important happens". It
	does not. While a run is in progress the game writes a STRIPPED squad
	record, and the 15:29 log of 8 October shows exactly what is in it:

	    SquadData { ... cores=0 island_store_count=1 money=0 repairs=0
	                skip_pawns=true storage_size=5 ... }
	    pawn0 = nil
	    pawn1 = nil
	    pawn2 = nil

	skip_pawns is the game telling us it did not write the mechs, and with
	them it did not write the true money or cores either - both read 0
	while the player had plenty. Quitting to the main menu makes the game
	write the whole record, which is why that trip "fixed" every screen,
	and ten seconds later the same log shows pawn0 = Prime_Punchmech back
	in place.

	So re-reading the file more often cannot help: the figures are not in
	the file yet. The screen is the only live source, and the save must
	never be quoted as truth while this returns false.
--]]
function ITBStats.saveHasSquad()
	local sd = rawget(_G, "SquadData")
	if type(sd) ~= "table" then return false end
	if sd.skip_pawns == true then return false end
	for i = 0, 2 do
		if type(sd["pawn" .. i]) == "table" then return true end
	end
	return false
end

--[[
	Which mech the mech screen is showing.

	The panel draws the mech's name, so the squad entry whose type matches
	that name is the one on screen. Reading all three mechs when the player
	opened one of them buries the answer, as the 0.65.0 session showed.
--]]
function ITBStats.currentMech()
	ITBStats.refresh()
	local sd = rawget(_G, "SquadData")
	if type(sd) ~= "table" or ITBScreenText == nil or ITBScreenText.prev == nil then
		return nil
	end

	for i = 0, 2 do
		local p = sd["pawn" .. i]
		local name = type(p) == "table" and text(p.type)
		if name then
			for _, entry in pairs(ITBScreenText.prev) do
				if entry.text == name then return p, i end
			end
		end
	end
	return nil
end

--[[
	One mech: its health, move, weapon, pilot, and what its upgrades cost.
--]]
function ITBStats.speakMech(p)
	local sd = rawget(_G, "SquadData")
	local cores = (type(sd) == "table") and tonumber(sd.cores) or nil

	if type(p) ~= "table" then
		ITBSpeech.say("Cannot tell which mech this is. Press F6 for the whole squad.")
		return
	end

	local parts = {}
	if cores then
		parts[#parts + 1] = string.format("%d reactor core%s", cores, (cores == 1) and "" or "s")
	end
	parts[#parts + 1] = mechWords(p, 1)

	local ups = weaponUpgrades(p, cores)
	if ups then parts[#parts + 1] = "weapon upgrades: " .. ups end
	if cores and cores >= 1 then
		parts[#parts + 1] = "health and move upgrades cost 1 core each"
	end

	ITBSpeech.say(table.concat(parts, ". "))
end

--[[
	Everything about the squad: each mech's health, move, weapons and pilot,
	plus reputation and reactor cores if they can be found.
--]]
--[[
	1.72.0: reputation and cores come from the SCREEN.

	Both used to be read out of SquadData, which is the saved squad and
	only changes when the game writes its save. A player bought a reactor
	core for 3, a grid repair for 1 and a weapon for 2, and this key said
	"6 reputation" after every one of them - the figure it had given
	before he spent anything. The top bar carries the live numbers, and
	the companion can now read a lone digit, so they are taken from there
	and the saved figures are only the fallback.

	Reading the screen takes about a second, which is why the whole report
	waits for it rather than being said twice.
--]]
function ITBStats.speakSquad()
	if ITBSpeech.readReputation ~= nil then
		ITBSpeech.readReputation(function(rep)
			ITBSpeech.readCores(function(cores)
				pcall(ITBStats.speakSquadWith, rep, cores)
			end)
		end)
	else
		ITBStats.speakSquadWith(nil, nil)
	end
end

function ITBStats.speakSquadWith(liveRep, liveCores)
	ITBStats.refresh()
	local sd = rawget(_G, "SquadData")
	if type(sd) ~= "table" then
		ITBSpeech.say("No squad data available here.")
		return
	end

	if not S.logged then
		S.logged = true
		logTable("SquadData", sd)

		--[[
			1.88.0: the storage slots themselves.

			A player asked how he came by a pilot sitting in storage and
			how much experience it had. SquadData shows storage_3 and
			storage_4 as tables with storage_size = 5, and the dump only
			ever reached the top level, so what was ON the shelf was never
			recorded - only that something was. These are the slots, so
			they are written out, one level deep, which is where a stored
			pilot's id and experience will be.
		--]]
		for i = 0, (tonumber(sd.storage_size) or 5) do
			local slot = sd["storage_" .. i]
			if type(slot) == "table" then
				logTable("storage_" .. i, slot)
				for _, f in ipairs({ "pilot", "weapon" }) do
					if type(slot[f]) == "table" then
						logTable("storage_" .. i .. "." .. f, slot[f])
					end
				end
			end
		end
		for i = 0, 2 do
			local p = sd["pawn" .. i]
			logTable("pawn" .. i, p)
			if type(p) == "table" then
				logTable("pawn" .. i .. ".pilot", p.pilot)
				-- One level deeper: these hold whether an upgrade is fitted.
				for _, field in ipairs({ "healthPower", "movePower",
				                         "primary_mod1", "primary_mod2", "reactor" }) do
					logTable("pawn" .. i .. "." .. field, p[field])
				end
			end
		end
	end

	local lines = {}
	for i = 0, 2 do
		local w = mechWords(sd["pawn" .. i], i + 1)
		if w then lines[#lines + 1] = w end
	end

	--[[
		What can be spent right now.

		The screen first. The save only when the screen could not be read
		AND the save actually holds a squad - because mid-run it holds
		skip_pawns = true with money and cores both zero, and quoting that
		is how "0 reputation" got said to a player who had more. Saying
		nothing is better than saying a confident nought.
	--]]
	local trustSave = ITBStats.saveHasSquad()
	local cores = liveCores or (trustSave and tonumber(sd.cores) or nil)
	local rep   = liveRep   or (trustSave and tonumber(sd.money) or nil)
	local repairs = trustSave and tonumber(sd.repairs) or nil

	LOGF("ITB Stats: reputation %s (screen %s, save %s), cores %s (screen %s, save %s), save trusted: %s",
		tostring(rep), tostring(liveRep), tostring(sd.money),
		tostring(cores), tostring(liveCores), tostring(sd.cores),
		tostring(trustSave))

	-- Only when there is nothing at all to report. A figure read off the
	-- screen is live and must still be said, pawn-less save or not.
	if #lines == 0 and not trustSave and rep == nil and cores == nil then
		ITBSpeech.say("The game has not written the squad record yet, so the "
			.. "mechs cannot be listed from the save. Open a mech and use the "
			.. "mech screen, which reads what is drawn.")
		return
	end

	local purse = {}
	if cores then
		purse[#purse + 1] = string.format("%d reactor core%s", cores, (cores == 1) and "" or "s")
	end
	if rep then purse[#purse + 1] = rep .. " reputation" end
	if repairs and repairs > 0 then purse[#purse + 1] = repairs .. " repairs" end
	if #purse > 0 then table.insert(lines, 1, table.concat(purse, ", ")) end

	-- What those cores could buy.
	for i = 0, 2 do
		local p = sd["pawn" .. i]
		if type(p) == "table" then
			local ups = weaponUpgrades(p, cores)
			if ups then
				lines[#lines + 1] = (text(p.type) or "mech " .. i) .. " weapon upgrades: " .. ups
			end
		end
	end

	if cores and cores >= 1 then
		lines[#lines + 1] = "Mech health and move upgrades cost 1 core each"
	end

	if #lines == 0 then
		ITBSpeech.say("Squad data found but nothing readable in it.")
	else
		ITBSpeech.say(table.concat(lines, ". "))
	end
end

-- 2.17.0: one mech of the squad in words, for the Squad review buffer.
ITBStats.mechWords = function(p, index) return mechWords(p, index) end

return ITBStats
