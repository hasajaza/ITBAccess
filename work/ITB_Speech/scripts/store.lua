-- ITB Access - the corporation's shop (0.89.0)
--
-- Opened by SPEND REPUTATION once an island is secured. Two halves:
-- ACQUIRE, where reputation buys weapons and supplies, and DONATE, where
-- weapons and pilots are given back for reputation. Undo All and CONTINUE
-- at the bottom.
--
-- Only ACQUIRE and DONATE are in the game's button registry, and even
-- their rects belong to a different store layout - the 0.87.0 probe
-- reported them at (1040,218) and (1040,303), nowhere near where they are
-- drawn here. So this screen is measured, like the squad and pilot grids:
--
--   acquire weapons  x 566, 708, 850, 992      y 290
--   acquire supplies x 1226, 1368              y 290
--   donate weapons   x 603 .. 1315, every 142  y 620
--   donate pilots    same columns              y 840
--   page arrows      x 492 and 1428            at each row
--   Undo All (545, 990), Continue (1300, 990)
--
-- What each slot holds comes from the game: hovering one makes it describe
-- the weapon, pilot or supply.
--
-- The price does not come from the game. It is drawn as a small badge at
-- the top of the slot - a white star and a white number - and P reads that
-- badge off the screen.

ITBStore = {
	active    = false,
	wasActive = false,
	focus     = 0,
}

local S = ITBStore

--[[
	Where a slot's price badge sits above it.

	1.69.0, measured on a screenshot of this screen. The badge is a small
	dark panel at the top of each slot holding a white star and a white
	number, and it is a fixed distance above the slot's own centre - a
	different distance for each of the three rows, because the rows are
	different heights:

	  ACQUIRE   slot y 290   ink rows 246..271   centre 31 above
	  DONATE weapons  y 620  ink rows 561..586   centre 46 above
	  DONATE pilots   y 840  ink rows 764..788   centre 64 above

	Horizontally every badge is centred two pixels left of its slot. The
	star runs about 25 pixels wide, then a gap of six or seven, then the
	digit, about ten - so a box 54 wide and 32 tall around that centre
	holds the star and the number and nothing else. Checked against all
	eighteen slots in the screenshot: the six that held something each
	gave exactly two groups of ink, and the twelve empty ones gave none.
--]]
local BADGE_UP = { [290] = 31, [620] = 46, [840] = 64 }
local BADGE_W, BADGE_H = 54, 32

local function slot(name, sx, sy, priced)
	local it = { name = name, sx = sx, sy = sy }
	if priced then
		it.px = sx - 2
		it.py = sy - (BADGE_UP[sy] or 31)
	end
	return it
end

local function items()
	local list = {}

	for i, x in ipairs({ 566, 708, 850, 992 }) do
		list[#list + 1] = slot(string.format("Buy weapon %d", i), x, 290, true)
	end
	for i, x in ipairs({ 1226, 1368 }) do
		list[#list + 1] = slot(string.format("Buy supply %d", i), x, 290, true)
	end

	list[#list + 1] = slot("Donate weapons, previous page", 492, 620)
	for i, x in ipairs({ 603, 745, 887, 1030, 1172, 1315 }) do
		list[#list + 1] = slot(string.format("Donate weapon %d", i), x, 620, true)
	end
	list[#list + 1] = slot("Donate weapons, next page", 1428, 620)

	list[#list + 1] = slot("Donate pilots, previous page", 492, 840)
	for i, x in ipairs({ 603, 745, 887, 1030, 1172, 1315 }) do
		list[#list + 1] = slot(string.format("Donate pilot %d", i), x, 840, true)
	end
	list[#list + 1] = slot("Donate pilots, next page", 1428, 840)

	list[#list + 1] = slot("Undo all", 545, 990)
	list[#list + 1] = slot("Continue, leave the shop", 1300, 990)

	return list
end

--[[
	WHAT IS IN A SLOT, FROM THE PICTURE THE GAME DRAWS IN IT.

	    "after undo what I did in the shop the 3 weapons I baught didn't
	     go back in the shop instead empty places"

	His 15 October log, with the shop opened at 12:45:43:

	    12:45:48  click requested at render (363,661)        <- Undo All
	    12:45:51  Store: Undo all - reputation 0 to 6, it paid out

	So the undo happened and the game paid back six reputation for three
	purchases. He then swept the ACQUIRE row, and the companion log has
	the mouse resting on each slot in turn:

	    12:45:52  hover game(377,194)     Buy weapon 1
	    12:45:53  hover game(472,194)     Buy weapon 2
	    12:45:53  hover game(567,194)     Buy weapon 3
	    12:45:54  hover game(661,194)     Buy weapon 4
	    12:45:54  hover game(817,194)     Buy supply 1
	    12:45:57  hover game(912,194)     Buy supply 2

	and in all of that exactly one weapon description arrived - Shield
	Projector - against Reactor Core and Overpower Grid for the two
	supplies. On his second visit he rested on the first two weapon
	slots for two and a half seconds each, at 12:50:14 and 12:50:17,
	and the game said nothing either time.

	WHAT THE MOD SAID THERE WAS A GUESS. focusItem hovers a slot, waits
	700 ms and looks for text that was not in the cache before; if none
	arrived it said "empty". Silence has at least four causes - the slot
	really is empty, the tooltip had not appeared within 700 ms, the
	text was already in the cache from the slot before, or
	spokenRecently() dropped it as a repeat inside three seconds - and
	only the first of them means empty.

	A slot that holds something draws it. Every weapon names its own
	picture (weapons_science.lua: Icon = "weapons/science_repulse.png")
	and every pilot portrait is named after the pilot, so the drawn
	image answers "is anything there" from the game's own drawing
	instead of from how long it stayed quiet - and names it as well,
	when the name is certain.

	WHAT THIS DOES NOT DO: it does not decide whether the undo was
	meant to restock those slots. The game owns that. It makes the next
	log say which weapon pictures the shop is drawing and where, so the
	question has an answer instead of a silence.

	The scanner keeps ONE position per image, so a weapon that is drawn
	twice on this screen - in ACQUIRE and again in DONATE - is placed
	once. The log says which slot each picture landed in so that is
	visible rather than assumed.
--]]
local NEAR = 45   -- game pixels; the slots are 95 apart across, 147 down

--[[
	Picture -> weapon id, built from the game's own weapon list.

	getWeaponList() returns base ids (drops.lua). The _A and _B variants
	reuse the base picture, so first-wins keeps the base id, which is the
	one with a name worth saying.
--]]
local function weaponIcons()
	if S.iconMap ~= nil then return S.iconMap end

	local map = {}
	pcall(function()
		local list = rawget(_G, "getWeaponList")
		if type(list) ~= "function" then return end
		for _, base in ipairs(list() or {}) do
			local bid = tostring(base)
			for _, id in ipairs({ bid, bid .. "_A", bid .. "_B" }) do
				local def = rawget(_G, id)
				if type(def) == "table" and type(def.Icon) == "string"
					and def.Icon ~= "" then
					if map[def.Icon] == nil then map[def.Icon] = bid end
				end
			end
		end
	end)

	S.iconMap = map
	return map
end

-- A plain text id, for the game's own words that are not a _Name.
local function nameOrText(id)
	local n = nil
	pcall(function()
		if ITBScreenText and ITBScreenText.raw then
			local t = ITBScreenText.raw(tostring(id))
			if type(t) == "string" and t ~= "" and t ~= id then n = t end
		end
	end)
	return n
end

--[[
	2.11.6: and the id handed back is not a name.

	GetText answers an id it does not know by returning the id, which
	this accepted - so a weapon the text has no entry for would have
	been read out as "Passive Force Amp Name". pod.lua's copy has always
	guarded against it; this one had not. The convention itself is the
	game's and is checked against its own files in namekeys_test.py:
	text_weapons.lua has Passive_ForceAmp_Name = "Force Amp", and
	text_pawns.lua has Pilot_Soldier_Name = "Camila Vera".

	Pilots the game names at random - Pilot_Archive, Pilot_Rust - have
	no _Name entry at all, which is why his profile stores them with
	name_id = "". For those this correctly answers nothing, and the
	caller says "a pilot".
--]]
local function nameOf(id)
	local n = nil
	pcall(function()
		if ITBScreenText and ITBScreenText.raw then
			local key = tostring(id) .. "_Name"
			local t = ITBScreenText.raw(key)
			if type(t) == "string" and t ~= "" and t ~= key then n = t end
		end
	end)
	return n
end
-- 2.11.36: reachable from savedSlotWords, which sits below these two.
ITBStore.nameOf = nameOf
ITBStore.nameOrText = nameOrText

--[[
	Classify one drawn image: what kind of thing it is, and its name if
	the game gives one. Anything else on the screen - the frames, the
	stars, the arrows, the water - is not slot contents and is ignored.
--]]
ITBStore.weaponIcons = weaponIcons

local function contentOf(path, icons)
	local p = tostring(path)

	local pilot = p:match("^img/portraits/pilots/(.+)%.png$")
	if pilot then
		pilot = pilot:gsub("_glare$", ""):gsub("_blink$", "")
		--[[
			2.11.77: A CARD BACK IS NOT A PILOT.

			His 14:48 log, the donation row:

			    14:46:50  Donate pilot 3 = Isaac Jones
			              (img/portraits/pilots/Pilot_Medic.png)
			    14:48:28  Donate pilot 3 - the game is drawing
			              img/portraits/pilots/back_1.png here (pilot,
			              1 pixels from the slot's centre)

			The same slot, and the second reading has no name in it at
			all - "(pilot, 1 pixels...)" - because back_1 names no
			pilot. It lives in the portraits folder, so everything here
			took it for one, and being dead centre on the slot it beat
			the real portrait, which is also dead centre.

			It is the back of the card, drawn behind the picture, and
			it belongs with the frames and the stars this function
			already ignores: not slot contents. Skipped, so the match
			looks past it to the portrait underneath.
		--]]
		if pilot:match("^back_%d*$") then return nil end
		return "pilot", pilot, nameOf(pilot)
	end

	--[[
		2.10.54: THE REACTOR CORE LIVES IN THE WEAPONS FOLDER.

		His 17:40 log, the shop:

		    Buy supply 1 = ? (img/weapons/reactor_core.png)
		    Buy supply 1 - costs 2 reputation, because a weapon costs 2

		    "in the shop the core price is 2 reputation which is wrong,
		     it should be 3"

		He is right, and the path says why. The core's picture is
		img/weapons/reactor_core.png - it is filed with the weapons -
		so the weapons-folder test caught it first and priced it as
		one. The core test below it was looking for
		ui/strategy/icon_cores, which is the counter in the top bar,
		not the thing in the slot.

		So the core is recognised BEFORE the folder it happens to sit
		in, and it is named too: the "?" above is the same miss, since
		no weapon in getWeaponList owns that picture. The game calls it
		Store_Core.
	--]]
	if p:find("weapons/reactor_core") then
		return "supply", "reactor_core",
			nameOrText("Store_Core") or "Reactor Core"
	end

	if p:find("^img/weapons/") then
		local tail = p:gsub("^img/", "")
		local wid = icons[tail]
		return "weapon", wid, wid and nameOf(wid) or nil
	end

	--[[
		The two supply slots draw an icon apiece and no weapon or pilot
		owns it, so there is no table to take a name from. The kind is
		still worth knowing - it is the difference between an empty
		slot and one the mod cannot name - and the path goes in the log
		so the next one can be named from evidence rather than guessed.
	--]]
	if p:find("ui/strategy/icon_cores") or p:find("ui/power_strat")
		or p:find("ui/pod_strat") then
		return "supply", nil, nil
	end

	return nil
end
ITBStore.contentOf = contentOf

--[[
	Every slot that has something drawn in it, as index -> entry.
--]]
--[[
	2.11.5: THE SHOP IS WRITTEN DOWN IN THE SAVE, STOCK AND PRICES.

	Everything below works from the artwork the scanner caught and where
	it thinks that artwork was drawn. The pod spent a week proving how
	weak that footing is: the scanner keeps ONE position per image path,
	and his pod log had the mod clicking the door at render (961,441),
	the game obeying, and the scanner reporting that same door at
	(776,357).

	His saveData.lua has the shop itself, in SquadData:

	    ["CorpStore"] = {
	        CreateEffect({weapon = "Passive_ForceAmp",   money = -2,}),
	        CreateEffect({weapon = "DeploySkill_PullTank", money = -2,}),
	        CreateEffect({stock = 0,}),
	        CreateEffect({stock = 0,}),
	        CreateEffect({money = -3, stock = -1, cores = 1,}),
	        CreateEffect({money = -1, power = 1,  stock = -1,}),
	    }

	Six entries for six slots, each with what it is and what it costs -
	money is negative because it is what the purchase takes from him. The
	last two are the supplies: a reactor core for 3, a power grid repair
	for 1. Beside it sits CorpReward, the three choices offered for
	securing the island.

	THIS READS AND LOGS ONLY. Six entries and six slots is not proof that
	the first entry is the leftmost weapon, and guessing an order is how
	the island map came to read the wrong region for two builds. The log
	now carries the game's list and the mod's own reading of the same
	screen, side by side; one shop visit settles the order, and the build
	after this one can take its names and prices from the game instead of
	from a picture.
--]]
local EFFECT_FIELDS = { "weapon", "pilot", "money", "cores", "power",
                        "stock", "skill1", "skill2", "reward", "repair" }

--[[
	One CreateEffect object as plain text, by asking it for every field
	the game is known to put in one.
--]]
local function effectShape(e)
	local bits, found = { "type=" .. type(e) }, {}
	for _, field in ipairs(EFFECT_FIELDS) do
		local v = nil
		pcall(function() v = e[field] end)
		if v ~= nil and v ~= false then
			bits[#bits + 1] = field .. "=" .. tostring(v)
			found[field] = v
		end
	end
	return table.concat(bits, " "), found
end
ITBStore.effectShape = effectShape

--[[
	What SquadData says is on sale, and what the island is offering.
	Returns the two lists; writes both to the log.
--]]
function ITBStore.savedOffers(quiet)
	local store, reward = {}, {}
	pcall(function()
		local sd = rawget(_G, "SquadData")
		if type(sd) ~= "table" then
			LOG("ITB Store: no SquadData on this install")
			return
		end

		for _, pair in ipairs({ { "CorpStore", store }, { "CorpReward", reward } }) do
			local key, out = pair[1], pair[2]
			local list = sd[key]
			if type(list) ~= "table" then
				if not quiet then
					LOGF("ITB Store: SquadData.%s is %s", key, type(list))
				end
			else
				local lines, n = {}, 0
				for i = 1, 16 do
					local e = list[i]
					if e == nil then break end
					n = n + 1
					local text, found = effectShape(e)
					out[i] = found
					lines[#lines + 1] = string.format("%d { %s }", i, text)
				end
				if not quiet then
					LOGF("ITB Store: SquadData.%s holds %d entr(ies): %s",
						key, n,
						(n > 0) and table.concat(lines, " | ") or "none")
				end
			end
		end
	end)
	return store, reward
end

--[[
	2.11.36: WHAT THE ACQUIRE ROW IS SELLING, FROM THE SHOP'S OWN LIST.

	    "in the shop weapon 4 is empty so no need for this message that
	     the game found nothing ... and reactor core are always the same
	     so try to fix the message as well"

	Both are the same miss: the mod was reading the row off the pictures
	and the price badge when SquadData.CorpStore has been sitting there
	all along, one entry per slot, in order. His 21:39 log and the save
	he sent with it agree to the field:

	    1 { weapon=Ranged_BackShot     money=-2 stock=1  }
	    2 { weapon=DeploySkill_PullTank money=-2 stock=1 }
	    3 { weapon= pilot= money=0 cores=0 power=0 stock=0 }
	    4 { weapon= pilot= money=0 cores=0 power=0 stock=0 }
	    5 { weapon= pilot= money=-3 cores=1 stock=-1 }
	    6 { weapon= pilot= money=-1 power=1 stock=-1 }

	against what the mod said about the same six:

	    Buy weapon 3 = nothing found
	    Buy weapon 4 = nil (img/ui/pod_strat.png)
	    Buy supply 1 = Reactor Core (img/weapons/reactor_core.png)
	    Buy supply 2 = nothing found

	Slots 3 and 4 grant nothing, so they are EMPTY, and saying "the
	game drew nothing in this slot" made the mod sound unsure of
	something the shop states plainly - worse, slot 4 caught
	ui/pod_strat.png from 29 pixels away and went off to photograph a
	price badge that is not there. Slot 6 was missed altogether: it
	sells a grid point and nothing draws a weapon picture for it.

	The cost is in the entry too, as a negative money, so the fixed
	table from 2.10.47 is no longer the source either - it agreed with
	every price he has ever heard, and this cannot disagree with the
	shop at all.

	Acquire is slots 1 to 6 of items(): Buy weapon 1 to 4, then Buy
	supply 1 and 2. Returns nil for anything else, and for a shop whose
	list cannot be read, so the picture route stays for those.
--]]
function ITBStore.savedSlot(n)
	n = tonumber(n)
	if n == nil or n < 1 or n > 6 then return nil end

	local store = ITBStore.savedOffers(true)
	local e = store and store[n] or nil
	if type(e) ~= "table" then return nil end

	local function str(v)
		return (type(v) == "string" and v ~= "") and v or nil
	end
	local function num(v) return tonumber(v) or 0 end

	local out = {
		weapon = str(e.weapon),
		pilot  = str(e.pilot),
		cores  = num(e.cores),
		power  = num(e.power),
		repair = num(e.repair),
	}
	local cost = -num(e.money)
	out.cost = (cost > 0) and cost or nil
	out.empty = (out.weapon == nil and out.pilot == nil
		and out.cores <= 0 and out.power <= 0 and out.repair <= 0)
	return out
end

--[[
	The same entry said aloud: what it is, without the price.
--]]
function ITBStore.savedSlotWords(n)
	local e = ITBStore.savedSlot(n)
	if e == nil or e.empty then return nil end

	if e.weapon ~= nil then
		local nm = nil
		pcall(function() nm = ITBStore.nameOf(e.weapon) end)
		return nm or e.weapon, "weapon", e.weapon
	end
	if e.pilot ~= nil then
		local nm = nil
		pcall(function() nm = ITBStore.nameOf(e.pilot) end)
		return nm or e.pilot, "pilot", e.pilot
	end
	if e.cores > 0 then
		local nm = nil
		pcall(function() nm = ITBStore.nameOrText("Store_Core") end)
		local word = nm or "Reactor Core"
		if e.cores > 1 then word = string.format("%d %s", e.cores, word) end
		return word, "supply", "reactor_core"
	end
	if e.power > 0 then
		return string.format("%d grid power", e.power), "supply", "grid"
	end
	if e.repair > 0 then
		return string.format("%d repair", e.repair), "supply", "repair"
	end
	return nil
end

function ITBStore.stock(maxAge)
	local out = {}
	if ITBUiScan == nil or ITBUiScan.drawn == nil then return out end

	local list  = items()
	local icons = weaponIcons()

	local centre = {}
	for i, it in ipairs(list) do
		if it.px ~= nil then
			local x, y = ITBSpeech.shotPoint(it.sx, it.sy)
			centre[i] = { x = x, y = y }
		end
	end

	for _, e in ipairs(ITBUiScan.drawn(maxAge or 3) or {}) do
		local kind, id, name = contentOf(e.path, icons)
		if kind then
			local cx = (e.x or 0) + (e.w or 0) / 2
			local cy = (e.y or 0) + (e.h or 0) / 2

			local best, bestd = nil, nil
			for i, c in pairs(centre) do
				local dx, dy = cx - c.x, cy - c.y
				local d = math.sqrt(dx * dx + dy * dy)
				if bestd == nil or d < bestd then best, bestd = i, d end
			end

			if best ~= nil and bestd <= NEAR then
				local cur = out[best]
				if cur == nil or bestd < cur.dist then
					out[best] = { kind = kind, id = id, name = name,
						path = tostring(e.path), dist = bestd }
				end
			end
		end
	end

	return out
end

--[[
	Is the shop open?

	1.67.0: held for three seconds after the last sighting. These titles
	are drawn once when the screen appears and then not asked for again,
	the same way the mech screen's labels behave, so a frame where none
	of them is requested must not be read as the shop having closed.
--]]
local lastSeen = -1e9

local function visible()
	local seen = ITBScreenText ~= nil
		and (ITBScreenText.visible("Store_BuyTitle")
			or ITBScreenText.visible("Store_SellTitle")
			or ITBScreenText.visible("Store_Purchase")
			or ITBScreenText.visible("Store_Supplies")
			or ITBScreenText.visible("Gamepad_Undo_Store"))

	if seen then lastSeen = os.clock() return true end
	return (os.clock() - lastSeen) < 3.0
end

--[[
	Hover a slot and read what the game then says about it: an empty slot
	stays quiet, which is how an empty one is recognised.
--]]
local function focusItem()
	local list = items()
	local it = list[S.focus]
	if it == nil then return end

	--[[
		2.9.4: a donation stop says that the game will ask first, since the
		mod's own second-press guard has gone and the box is now the only
		thing between a stray Enter and giving a pilot away.
	--]]
	--[[
		2.11.76: THE THING IN THE SLOT COMES FIRST, AND THE KEY LAST.

		    "can you start by the weapon and pilots and at the end press
		     enter..."

		What he heard on a donation slot:

		    8 of 24. Donate weapon 1. Enter offers it, and the game asks
		    you to confirm.
		    Punch an adjacent tile, damaging and pushing it. Titan Fist.
		    No matching Mech class. ...

		- the slot's position, then a warning about a key, and the
		weapon's NAME four clauses into the second utterance. He is
		walking the row to find something to give away, so the name is
		the one thing he needs first and the key is the one thing he
		needs last.

		The mod already knows the name before it says anything: the same
		reading that logs "Donate weapon 1 = Titan Fist" fills
		ITBStore.stock. So it leads with it, and the confirm warning
		goes after the description - still said, because the box is the
		only thing between a stray Enter and giving a pilot away
		(2.9.4), just no longer said before he knows what the slot
		holds.
	--]]
	local held = nil
	pcall(function()
		local h = (ITBStore.stock(2) or {})[S.focus]
		if type(h) == "table" and type(h.name) == "string" and h.name ~= ""
			then held = h.name end
	end)

	if held ~= nil then
		ITBSpeech.sayf("%d of %d. %s, %s", S.focus, #list, held, it.name)
	else
		ITBSpeech.sayf("%d of %d. %s", S.focus, #list, it.name)
	end

	local before = {}
	for id, e in pairs(ITBScreenText.prev or {}) do before[id] = e.text or true end

	-- The scanner's ordinary ten-a-frame sweep is far too slow to answer
	-- a question about the slot the mouse has just reached.
	pcall(function() if ITBUiScan and ITBUiScan.hurry then ITBUiScan.hurry() end end)

	local x, y = ITBSpeech.shotPoint(it.sx, it.sy)
	ITBSpeech.hover(x, y)

	S.seq = (S.seq or 0) + 1
	local mySeq = S.seq

	modApi:scheduleHook(700, function()
		pcall(function()
			if not S.active or S.seq ~= mySeq then return end

			--[[
				2.11.77: WHETHER A TOOLTIP CAME, AND SEPARATELY WHETHER
				THIS MODULE IS THE ONE THAT GETS TO SAY IT.

				His 14:48 log, Donate pilot 1, four times over:

				    14:48:03  burst of 8 strings: Gain +2 bonus XP per
				              kill. | Ralph Karlsson | Special | Skills
				              | +1 Mech Reactor | +3 Grid DEF |
				              Experience | Max Level
				    14:48:04  Donate pilot 1 - no description drawn

				The description was drawn, read out, and then declared
				absent in the same second. `added` is what is left after
				the spokenRecently filter, which exists so nothing is
				said twice - and when the automatic reader got there
				first it removes everything, leaving an empty list that
				was being read as "the game drew nothing".

				2.10.16 fixed exactly this in the island map and gave it
				a name: panelChanged asks whether the panel APPEARED,
				not whether this module is the one that gets to speak
				it. The shop never got the same test.
			--]]
			local panelChanged = false
			for id, e in pairs(ITBScreenText.prev or {}) do
				if before[id] ~= e.text and type(e.text) == "string"
					and e.text ~= "" and e.text ~= id then
					panelChanged = true
					break
				end
			end

			local added = {}
			for id, e in pairs(ITBScreenText.prev or {}) do
				if before[id] ~= e.text and type(e.text) == "string"
					and e.text ~= "" and e.text ~= id
					and not ITBScreenText.spokenRecently(id, 3) then
					added[#added + 1] = { id = id, text = e.text,
						order = e.order or 0 }
				end
			end
			table.sort(added, function(a, b) return a.order < b.order end)

			--[[
				2.11.76: and the ids are claimed, so the automatic
				reader does not say one of them again a moment later:

				    ... Prime. Prime Class Weapon. Damage: Dash.
				    +2 Damage
				    Prime Class Weapon

				Same leak the island map had in 2.11.69 - a panel the
				mod has read is a panel it has handled. Reader-only, so
				this module's own next reading still sees the ids.
			--]]
			pcall(function()
				if ITBScreenText.ownPanel == nil then return end
				local ids = {}
				for _, e in ipairs(added) do
					if type(e.id) == "string" then
						ids[#ids + 1] = e.id
						local base = e.id:match("^([^|]+)")
						if base and base ~= e.id then ids[#ids + 1] = base end
					end
				end
				if #ids > 0 then ITBScreenText.ownPanel(ids, 3) end
			end)

			local parts = {}
			for _, e in ipairs(added) do parts[#parts + 1] = e.text:gsub("[\r\n]+", " ") end

			local holds = nil
			pcall(function() holds = (ITBStore.stock(2) or {})[S.focus] end)

			--[[
				2.11.36: the shop's own entry for this slot, which beats
				anything the pictures can say about the Acquire row. See
				savedSlot.
			--]]
			local saved = nil
			pcall(function() saved = ITBStore.savedSlot(S.focus) end)
			if saved ~= nil then
				LOGF("ITB Store: %s - CorpStore says %s", it.name,
					saved.empty and "it is empty"
						or string.format("weapon %s pilot %s cores %d "
							.. "power %d repair %d cost %s",
							tostring(saved.weapon), tostring(saved.pilot),
							saved.cores, saved.power, saved.repair,
							tostring(saved.cost)))
			end

			if holds ~= nil then
				LOGF("ITB Store: %s - the game is drawing %s here (%s%s, %d "
					.. "pixels from the slot's centre)", it.name, holds.path,
					holds.kind, holds.name and (" " .. holds.name) or "",
					math.floor(holds.dist + 0.5))
			end

			--[[
				2.11.36: an empty Acquire slot is empty, full stop.

				"in the shop weapon 4 is empty so no need for this
				message that the game found nothing". The shop says so
				in one field, and his slot 4 then caught
				ui/pod_strat.png from 29 pixels away and sent the mod
				off to photograph a price badge that was not there.
				Nothing drawn and nothing tooltipped is not news when
				the entry grants nothing.
			--]]
			--[[
				With one guard: a NAMED picture in the slot outranks
				it, because SquadData is one of the three tables the
				loader restores from the save and so can be a step
				behind. His slot 4 is not that case - the picture it
				caught was ui/pod_strat.png, 29 pixels out and with no
				name at all, against 2 to 12 pixels for everything
				really in a slot.
			--]]
			if saved ~= nil and saved.empty
				and (holds == nil or holds.name == nil) then
				ITBSpeech.say("Empty.", false)
				return
			end

			if #parts > 0 then
				ITBSpeech.say(table.concat(parts, ". "), false)

			elseif panelChanged then
				--[[
					2.11.77: the tooltip came and the automatic reader
					said it. Nothing to add and nothing to apologise
					for - saying "the game drew no description" here is
					the mod contradicting what he has just heard.
				--]]
				LOGF("ITB Store: %s - the tooltip was on screen and the "
					.. "reader had already said it, so nothing is added",
					it.name)

			elseif not (it.name:find("^Buy") or it.name:find("^Donate %a+ %d")) then
				-- An arrow or a button: nothing to be empty.

			--[[
				2.11.36: and when the game draws no tooltip, the shop's
				own entry names what is on sale before the pictures are
				asked - which is how the grid point in slot 6 went
				unheard: no weapon picture is drawn for it at all.
			--]]
			elseif (function()
					local words, kind, id = ITBStore.savedSlotWords(S.focus)
					if words == nil then return false end
					LOGF("ITB Store: %s - named from CorpStore as %s (%s %s)",
						it.name, words, tostring(kind), tostring(id))
					if kind == "weapon" and id ~= nil
						and ITBWeapons ~= nil and ITBWeapons.describeWeapon then
						local line = ITBWeapons.describeWeapon(id)
						if line ~= nil then ITBSpeech.say(line) return true end
					end
					local cost = (saved ~= nil) and saved.cost or nil
					if cost ~= nil then
						ITBSpeech.sayf("%s, %d reputation", words, cost)
					else
						ITBSpeech.say(words)
					end
					return true
				end)() then
				-- said above

			--[[
				2.10.24: silence is no longer read as an empty slot.

				The name is said when the picture names it, and when it
				does not the mod says what it does know - that something
				is there - rather than the opposite.
			--]]
			elseif holds ~= nil and holds.name ~= nil then
				--[[
					2.10.55: THE GAME NOT DRAWING IT IS NOT THE END OF
					THE QUESTION.

					    "in the shop in the 1st weapon I got this
					     message: Armor. The game drew no description
					     for it"

					That message was written in 2.10.24, when the name
					off the picture was all the mod had. Since 2.10.48
					it has the whole table behind that name - damage,
					range, uses per battle, cores to power, what each
					upgrade costs - so an undrawn tooltip is no longer
					a reason to tell him nothing.

					The game's own tooltip is still preferred when it
					is on screen: it is written for the player and it
					carries things the table cannot know, like "No
					matching Mech class. 1 Power penalty applies."
					This is what happens when that is absent.

					The id goes to the log beside the name as well. No
					weapon in this install is called plainly "Armor" -
					Passive_Defenses is "Networked Armor" - so the name
					he heard is itself worth tracing, and the next log
					will name the id the picture was matched to.
				--]]
				LOGF("ITB Store: %s - no description drawn; the picture %s "
					.. "was matched to %s (%s)", it.name,
					tostring(holds.path), tostring(holds.id),
					tostring(holds.name))

				local told = false
				if holds.kind == "weapon" and holds.id ~= nil
					and ITBWeapons ~= nil and ITBWeapons.describeWeapon then
					local line = ITBWeapons.describeWeapon(holds.id)
					if line ~= nil then
						ITBSpeech.say(line)
						told = true
					end
				end
				if not told then
					ITBSpeech.sayf("%s. The game drew no description, and "
						.. "there is no entry for it either.", holds.name)
				end
			elseif holds ~= nil then
				ITBSpeech.say("Something is in this slot, but the game drew no "
					.. "description and the picture does not name it. "
					.. "P reads the price.", false)
			else
				ITBSpeech.say("Empty. The game drew nothing in this slot.", false)
			end
		end)
	end)

	--[[
		2.11.76: the confirm warning, AFTER the description instead of
		in front of it.

		    "can you start by the weapon and pilots and at the end press
		     enter..."

		Registered after the reading above and on a longer delay, so
		both the order they were asked for and the order they come due
		say the same thing - a harness that drains hooks in the order
		they arrived gets the same sequence he does. Queued, so it waits
		its turn rather than cutting the description off, and dropped if
		he has already moved on.

		Still said, because 2.9.4 put it there for a reason: the game's
		box is the only thing between a stray Enter and giving a pilot
		away.
	--]]
	if it.name:find("^Donate %a+ %d") then
		modApi:scheduleHook(1500, function()
			pcall(function()
				if not S.active or S.seq ~= mySeq then return end
				ITBSpeech.say("Enter offers it, and the game asks you to "
					.. "confirm.", false)
			end)
		end)
	end
end

--[[
	2.10.47: THE SHOP'S PRICES ARE FIXED, SO THE MOD STOPS PHOTOGRAPHING
	THEM.

	    "in the shop: all the weapons cost 2 reputation, core cost 3
	     reputation, and grid cost one reputation, in donation everything
	     will give me 1 reputation except some pilots will have the hero
	     ability will give 4. so those prices are fixed and no need to
	     use ocr for that."

	He is right, and this is not taken on his word alone. Every price
	this mod has ever read off the screen, across 168 logs:

	    Buy weapon 1    -> '2'   five times
	    Buy weapon 2    -> '2'   three times
	    Buy supply 1    -> '3'   five times
	    Buy supply 2    -> '1'   once
	    Donate weapon 1 -> '1'   twice
	    Donate weapon 2 -> '1'   once

	Seventeen readings, not one of them disagreeing with him.

	AND THE TEXT ROUTE IS CLOSED, which is worth writing down so it is
	not tried again. The game HAS a string for it:

	    Store_Cost = "Cost:  $1",          (text.lua 607)

	A parameterised string, the kind that arrives through GetText with
	the value already filled in - which is how the hangar's "Page 10 of
	10" is read. The shop never draws it: Store_Equipped appears 71
	times across those logs, Store_Purchase, Store_Sell and
	Store_BuyTitle all appear, and Store_Cost appears NOT ONCE. The
	string exists and the screen does not use it.

	So the price comes from WHAT THE SLOT DRAWS, which the scanner
	already identifies, rather than from the slot's number. A shop that
	puts the core in the other supply slot still prices it at 3.

	THE ONE EXCEPTION HE NAMED is a pilot with Popular Hero, worth 4
	instead of 1. That skill has no Lua definition in this install - the
	only trace of it anywhere in the game's scripts is

	    Blacklist = {"Invulnerable", "Popular"},     (pilots.lua 144)

	on the three Vek pilots, which proves the id is "Popular" and that
	it is one of the randomly dealt skills. The engine resolves its
	words, and GetSkillInfo (text_tooltips.lua 137) builds the ids it
	asks for:

	    local title_text = "Pilot_"..skill.."_Title"
	    return PilotSkill(title_text, "Pilot_"..skill.."_Text")

	Those go through GetText like everything else - the logs already
	carry Pilot_Extra_XP_Text from a pilot who had Experienced - so
	focusing a donate pilot slot raises that pilot's tooltip and the mod
	reads Pilot_Popular_Title straight off it. The game names the skill;
	the mod only has to notice.

	Four is said only when that id is actually on screen. If the tooltip
	has not drawn yet the answer is the ordinary 1, which errs towards
	under-promising on a donation that cannot be taken back.
--]]
local PRICE_BUY_WEAPON   = 2
local PRICE_BUY_CORE     = 3
local PRICE_BUY_GRID     = 1
local PRICE_DONATE       = 1
local PRICE_DONATE_HERO  = 4

local POPULAR_IDS = { "Pilot_Popular_Title", "Pilot_Popular_Text" }

local function popularOnScreen()
	if ITBScreenText == nil or ITBScreenText.visible == nil then return false end
	for _, id in ipairs(POPULAR_IDS) do
		local ok, seen = pcall(ITBScreenText.visible, id)
		if ok and seen then return true, id end
	end
	return false
end

--[[
	What a slot costs or is worth, from the picture in it.

	Returns the figure and the reason, or nil when the slot draws
	nothing this knows - an empty slot, or something a mod has added -
	in which case the caller falls back to reading the badge.
--]]
function ITBStore.priceOf(index)
	local list = items()
	local it = list[index]
	if it == nil or it.px == nil then return nil end

	local buying = it.name:find("^Buy") ~= nil

	local entry = nil
	pcall(function() entry = ITBStore.stock(4)[index] end)
	if entry == nil or entry.path == nil then return nil end

	local p = tostring(entry.path)

	--[[
		2.10.54: the core first, because its picture is in the weapons
		folder and the weapons test would otherwise price it as a
		weapon - which is exactly what his 17:40 log caught:

		    Buy supply 1 - costs 2 reputation, because a weapon costs 2
	--]]
	if p:find("weapons/reactor_core") or p:find("ui/strategy/icon_cores") then
		return PRICE_BUY_CORE, "a reactor core costs " .. PRICE_BUY_CORE
	end

	if p:find("^img/weapons/") then
		if buying then
			return PRICE_BUY_WEAPON, "a weapon costs " .. PRICE_BUY_WEAPON
		end
		return PRICE_DONATE, "a donated weapon is worth " .. PRICE_DONATE
	end

	if p:find("ui/power_strat") then
		return PRICE_BUY_GRID, "a grid point costs " .. PRICE_BUY_GRID
	end

	if p:find("portraits/pilots/") and not buying then
		local hero, id = popularOnScreen()
		if hero then
			return PRICE_DONATE_HERO, string.format(
				"the game is drawing %s, so this pilot is a Popular Hero "
				.. "and is worth %d", tostring(id), PRICE_DONATE_HERO)
		end
		return PRICE_DONATE, "a donated pilot is worth " .. PRICE_DONATE
			.. ", and no Popular Hero skill is on screen"
	end

	return nil
end

--[[
	What a slot costs.

	1.69.0, and an apology for 1.67.0 and 1.68.0. Those builds told the
	player that the cost was "shown as stars, which the mod cannot count
	yet", on the strength of a sighted description of the screen. A
	screenshot of the shop shows that is wrong. The cost is not a row of
	stars to be counted at all: it is ONE star followed by a NUMBER -
	the Electric Whip is marked with a star and a 2, a supply with a star
	and a 3, each donated item with a star and a 1. A number is readable.

	The reason five presses said nothing was the aim. The box ran from 70
	pixels left of the slot to 70 right and 60 to 10 above it - 140 by 50,
	which takes in the slot's frame on both sides. The companion's reader
	works by finding the leftmost group of ink, calling it the icon, and
	keeping what comes after the next gap; given a frame edge it took the
	frame for the icon and the star for the number, and quite properly
	returned nothing.

	Aimed at the badge itself, the capture is exactly what that reader
	wants: one group of ink about 25 wide (the star), a gap, then a group
	about 10 wide (the digit). Verified on all eighteen slots of the
	screenshot - six priced, twelve empty, no false ink in any of them.

	1.70.0. The aim was right and the log proved it: every capture found
	the star, skipped it and cut to the digit. What it also proved is that
	recognition read 2 as "2" and 3 as "3" and the digit 1 as "panel", five
	times running, or as nothing at all. Since 1.70.0 the companion does
	not ask recognition first - it compares the glyph with the game's own
	digits, which is exact, and only falls back to recognition for a digit
	it has no pattern for.
--]]
--[[
	2.10.48: W - what the thing in this slot actually does.

	The slot's picture already gives its id, which is how the shop names
	it; the id gives the whole table. Damage, range, uses per battle,
	cores to power and what each upgrade costs all come from memory, so
	this is instant and cannot be mis-read.
--]]
function ITBStore.readWeapon()
	local it = items()[S.focus]
	if it == nil then
		ITBSpeech.say("Move to a slot first with the arrows.")
		return
	end

	local entry = nil
	pcall(function() entry = ITBStore.stock(4)[S.focus] end)

	if entry == nil then
		LOGF("ITB Store: %s - nothing is drawn in this slot to describe",
			it.name)
		ITBSpeech.say("Nothing is drawn in this slot.")
		return
	end

	if entry.kind == "pilot" then
		ITBSpeech.sayf("%s is a pilot, not a weapon.",
			tostring(entry.name or entry.id or "That"))
		return
	end

	-- 2.10.54: a core or a grid point has no weapon table behind it.
	if entry.kind == "supply" then
		ITBSpeech.sayf("%s. Supplies, not a weapon.",
			tostring(entry.name or "This slot"))
		return
	end

	if entry.id == nil then
		LOGF("ITB Store: %s - %s is drawn here but no weapon owns that "
			.. "picture, so there is no table to read", it.name,
			tostring(entry.path))
		ITBSpeech.say("The game has no entry for the picture in this slot.")
		return
	end

	if ITBWeapons == nil or ITBWeapons.sayWeapon == nil then
		ITBSpeech.say("The weapons module is not loaded.")
		return
	end
	ITBWeapons.sayWeapon(entry.id, entry.name)
end

function ITBStore.readPrice()
	local it = items()[S.focus]
	if it == nil then
		ITBSpeech.say("Move to a slot first with the arrows.")
		return
	end

	if it.px == nil then
		ITBSpeech.say("That has no price.")
		return
	end

	--[[
		Buying spends reputation and donating earns it, so the same badge
		means opposite things on the two halves of the screen and is worth
		saying differently.
	--]]
	local what = it.name:find("^Buy") and "costs" or "is worth"

	--[[
		2.10.47: the fixed price first, and no screenshot at all when it
		answers. Instant, and it cannot be defeated by a badge the
		companion happens to threshold badly.
	--]]
	--[[
		2.11.36: the shop's own figure first. CorpStore carries the cost
		as a negative money on each Acquire entry, so there is nothing
		to infer from a picture and nothing to photograph. An empty
		slot has no price, and says that instead of reading a badge
		that is not drawn. See savedSlot.
	--]]
	local saved, drawn = nil, nil
	pcall(function() saved = ITBStore.savedSlot(S.focus) end)
	pcall(function() drawn = (ITBStore.stock(2) or {})[S.focus] end)
	if saved ~= nil and saved.empty
		and (drawn == nil or drawn.name == nil) then
		LOGF("ITB Store: %s - CorpStore says the slot is empty, so there is "
			.. "no price to read", it.name)
		ITBSpeech.sayf("%s is empty", it.name)
		return
	end
	if saved ~= nil and saved.cost ~= nil then
		LOGF("ITB Store: %s - %s %d reputation, from CorpStore (no badge "
			.. "read)", it.name, what, saved.cost)
		ITBSpeech.sayf("%s %s %d reputation", it.name, what, saved.cost)
		return
	end

	local fixed, why = nil, nil
	pcall(function() fixed, why = ITBStore.priceOf(S.focus) end)
	if fixed ~= nil then
		LOGF("ITB Store: %s - %s %d reputation, because %s (no badge read)",
			it.name, what, fixed, tostring(why))
		ITBSpeech.sayf("%s %s %d reputation", it.name, what, fixed)
		return
	end
	LOGF("ITB Store: %s - nothing known is drawn in this slot, so the "
		.. "badge is read instead", it.name)

	local x, y = ITBSpeech.shotPoint(it.px - BADGE_W / 2, it.py - BADGE_H / 2)
	local w, h = ITBSpeech.shotSize(BADGE_W, BADGE_H)

	-- Floored before logging: "%d" on a fraction raises in this Lua, and
	-- inside a pcall that loses the whole line silently.
	LOGF("ITB Store: %s - reading the price badge at (%d,%d) %dx%d",
		it.name, math.floor(x + 0.5), math.floor(y + 0.5),
		math.floor(w + 0.5), math.floor(h + 0.5))

	ITBSpeech.sayf("%s", it.name)

	if ITBSpeech.readRegionAndSay then
		--[[
			digitsOnly: it is what tells the companion to throw away the
			leading icon - the star - and keep only what follows. Without
			it the star is handed to recognition along with the number and
			the answer comes back as rubbish or as nothing.
		--]]
		--[[
			2.10.23: "probably empty" was a guess, and on the donate
			rows it is the wrong one.

			His Donate pilot 1 held a pilot and the read still failed -
			ink from edge to edge, no star and no digit - so the slot
			being empty is one explanation of several, and the mod was
			stating it as the answer. On the buy side an empty slot
			really is the usual reason; on the donate side the value may
			simply not be drawn, which is what the next log will say.
		--]]
		local whenBlank = "No price there, so the slot is probably empty."
		if it.name:find("^Donate") then
			whenBlank = "No number is drawn there. Either the slot is "
				.. "empty or the game does not show a value for this one."
		end

		ITBSpeech.readRegionAndSay(x, y, w, h, true, what,
			whenBlank, "reputation")
	else
		ITBSpeech.readRegion(x, y, w, h, true)
	end
end

function ITBStore.move(step)
	local list = items()
	S.focus = S.focus + step
	if S.focus > #list then S.focus = 1 end
	if S.focus < 1 then S.focus = #list end
	focusItem()
end

function ITBStore.activate()
	local list = items()
	local it = list[S.focus]
	if it == nil then
		ITBSpeech.say("Move to something first with the arrows.")
		return
	end

	--[[
		2.9.4: THE GAME ALREADY ASKS. THIS GUARD IS GONE.

		Donating used to take two presses here, a guard borrowed from the
		FTL mod. The game asks for itself, every time, and text.lua has
		both halves of it:

		    SellPilot_Confirm_Title  = "Sell Pilot"
		    SellPilot_Confirm        = "Are you sure you want to permanently
		                                assign this Pilot to the Island?
		                                (Grants Reputation)"
		    SellWeapon_Confirm_Title = "Sell Weapon"

		and the 13 October log shows it arriving the instant the stop was
		pressed, read out in full with its YES and NO. Three presses for
		one donation, two of them the mod's idea, is friction with nothing
		behind it: the game's own box is the guard.
	--]]

	local x, y = ITBSpeech.shotPoint(it.sx, it.sy)
	ITBSpeech.sayf("Selecting %s", it.name)
	ITBSpeech.click(math.floor(x + 0.5), math.floor(y + 0.5))

	--[[
		Did it take?

		1.71.0 answered this with the price badge: an item that has been
		bought leaves the slot, and an empty slot has no badge. That is
		true of weapons and wrong about supplies, and the log caught it
		within minutes. A reactor core and a power grid repair are not
		taken off the shelf when you buy one - you can buy another - so
		their badges stayed where they were, and the mod announced
		"nothing happened" to a player who had just spent four of his six
		reputation. Only the weapon, which really does leave, was reported
		correctly.

		1.72.0 asks the question that applies to every slot: did the
		reputation go down? That is the whole of what buying means, it is
		the same test for a weapon, a supply and a donation, and the figure
		is read from the top bar where it is always current.
	--]]
	if ITBSpeech.readReputation == nil then
		modApi:scheduleHook(800, function()
			pcall(function()
				if S.active then focusItem() end
			end)
		end)
		return
	end

	local bought = it.name:find("^Buy") ~= nil
	--[[
		2.11.60: THE FIGURE AS IT IS NOW, NOT AS IT WAS TWO PRESSES AGO.

		    "analyse well this log for any bugs"

		His 17:01 log, two cores bought a second apart:

		    17:01:25  Buy supply 1 - CorpStore says ... cost 3
		    17:01:27  Buy supply 1 - CorpStore says ... cost 3
		    17:01:28  reputation on screen reads '5'
		    17:01:28  Buy supply 1 - reputation 8 to 5, it went through
		    17:01:29  reputation on screen reads '2'
		    17:01:29  Buy supply 1 - reputation 8 to 2, it went through

		The second says 8 to 2. It was 5 to 2 - the first purchase's
		verdict had not come back when the second press captured
		S.rep, so both took the same starting figure.

		What he HEARD was right either way ("Bought. 2 reputation
		left." reads the current number), so this never misled him.
		It misled the log, which is the thing the next session reads
		to find out what happened - the pip reader taught that lesson
		once already.

		A press now takes the newest figure the mod has: the one the
		last verdict read, if a verdict has landed since S.rep was
		taken.
	--]]
	local before = S.repLatest or S.rep

	--[[
		2.9.4: NOTHING HAS HAPPENED YET WHILE THE GAME IS STILL ASKING.

		"I donated a pilot, I got a message nothing happened, but the pilot
		is not any more in my inventory." Both true, and the log has the
		whole of it inside two seconds:

		    20:50:53  click requested at render (402,561)
		    20:50:53  Dialog: dialog with buttons Yes,No appeared
		    20:50:53  burst: Sell Pilot | Are you sure you want to
		              permanently assign this Pilot to the Island?
		              (Grants Reputation) | YES | NO
		    20:50:54  reputation on screen reads '0'
		    20:50:54  Store: Donate pilot 1 - reputation still 0,
		              nothing happened

		The reputation was read one second after the press, with the
		confirmation box open and unanswered. Of course it had not moved -
		the donation had not happened yet. Then he answered YES, the pilot
		went, and the only thing he had been told was that nothing had.

		So the judging waits for the box to go. Only once no dialog is on
		screen is the figure worth reading, and a box answered NO leaves
		the reputation where it was, which is then the truth rather than a
		premature guess.
	--]]
	local function judge()
		if not S.active then return end
		ITBSpeech.readReputation(function(now)
				if now ~= nil then S.rep = now end
				-- 2.11.60: and the next press starts from here.
				if now ~= nil then S.repLatest = now end

				if now == nil or before == nil then
					LOGF("ITB Store: %s - reputation before %s, after %s, cannot tell",
						it.name, tostring(before), tostring(now))
					ITBSpeech.say("I could not read your reputation, so I cannot tell "
						.. "you whether that went through.", false)
				elseif now < before then
					LOGF("ITB Store: %s - reputation %d to %d, it went through",
						it.name, before, now)
					ITBSpeech.sayf("%s. %d reputation left.",
						bought and "Bought" or "Donated", now)
				elseif now > before then
					LOGF("ITB Store: %s - reputation %d to %d, it paid out",
						it.name, before, now)
					ITBSpeech.sayf("Donated. %d reputation now.", now)
				else
					LOGF("ITB Store: %s - reputation still %d, nothing happened",
						it.name, now)
					ITBSpeech.sayf("Nothing happened. You still have %d reputation%s",
						now, bought and ", which may not be enough." or ".")
				end
			end)
	end

	--[[
		The game's confirmation box, waited out.

		2.9.5 raises the wait and stops it ending in a lie. Half a minute
		was not enough on 13 October, because the player spent it fighting
		the YES button:

		    21:00:43  opened a confirmation box; waiting for the answer
		    21:00:48  yes click -> missed
		    21:00:53  yes click -> missed
		    21:01:15  reputation still 0, nothing happened
		    21:01:30  dialog with buttons Yes,No closed, last key Enter
		    21:01:40  reputation on screen reads '1'

		So the mod ran out of patience fifteen seconds before the answer,
		said the one thing that was certain to be wrong, and the donation
		then went through for the reputation it had just denied.

		Three minutes now, and if the box is still there at the end of it
		the mod says THAT, rather than passing a verdict on a question
		nobody has answered.
	--]]
	local waits, told = 0, false
	local function settle()
		if not S.active then return end

		local open = false
		pcall(function()
			open = (ITBDialog ~= nil and ITBDialog.isOpen ~= nil
				and ITBDialog.isOpen() == true)
		end)

		if open then
			if not told then
				told = true
				LOGF("ITB Store: %s opened a confirmation box; waiting for the "
					.. "answer before reading the reputation", it.name)
			end
			waits = waits + 1
			if waits < 360 then
				modApi:scheduleHook(500, function() pcall(settle) end)
			else
				LOGF("ITB Store: %s - the confirmation box is still open after "
					.. "three minutes; saying nothing about the result", it.name)
				ITBSpeech.say("The confirmation box is still open, so nothing "
					.. "has happened yet.", false)
			end
			return
		end

		if told then
			-- The box has gone. Give the game a moment to apply the answer.
			modApi:scheduleHook(700, function() pcall(judge) end)
			return
		end
		judge()
	end

	modApi:scheduleHook(900, function() pcall(settle) end)
end

function ITBStore.install()
	modApi.events.onFrameDrawStart:subscribe(function()
		pcall(function()
			S.active = visible()
			if S.active and not S.wasActive then
				S.focus = 0
				LOG("ITB Store: the shop is open, the arrows are mine")

				--[[
					One listing of what this screen draws and what the
					game holds about it, so the price can stop being a
					picture nobody can count. Written once per opening.

					2.10.28: the hurry moved out here, ahead of the
					wait. It used to sit inside the hook, on the line
					above the reading, where it could not help: it only
					quickens LATER frames. The world map's listing was
					written the same way and came back with five
					backdrop layers and none of the islands it was
					written to find. This screen's listing was luckier -
					647 images at ten a frame is about a second, and the
					wait was 900 ms - which is not a reason to leave it
					as a race.
				--]]
				if ITBUiScan ~= nil and ITBUiScan.hurry then
					pcall(ITBUiScan.hurry)
				end

				-- 2.11.5: what the GAME says is on sale, before any
				-- picture is looked at. See savedOffers.
				pcall(ITBStore.savedOffers)

				modApi:scheduleHook(1500, function()
					pcall(function()
						if not S.active then return end

						--[[
							2.11.5: and the mod's own reading of the
							same six slots, written immediately after
							the game's list so the two can be compared
							line for line without a second log.
						--]]
						pcall(function()
							local mine = {}
							for i, it in ipairs(items()) do
								local got = ITBStore.stock(4)[i]
								if it.px ~= nil then
									mine[#mine + 1] = string.format("%s = %s",
										it.name,
										got and (tostring(got.name or got.id)
											.. " (" .. tostring(got.path) .. ")")
										or "nothing found")
								end
							end
							LOGF("ITB Store: the mod's own reading of the "
								.. "slots: %s", table.concat(mine, " | "))
						end)
						if ITBUiScan and ITBUiScan.drawn then
							local names = {}
							for _, e in ipairs(ITBUiScan.drawn(4) or {}) do
								local path = tostring(e.path)
								if not path:find("island") then names[#names + 1] = path end
							end
							table.sort(names)
							LOGF("ITB Store: %d image(s) on this screen: %s",
								#names, table.concat(names, " "):sub(1, 900))

							--[[
								2.10.23: WHERE THE STARS ARE, BECAUSE THE
								BADGE READ IS GUESSING AT IT.

								    "in tin donation pressing p will not
								     give me the price I will get for any
								     weapon or pilots before donating
								     them."

								His 11:50:43 attempt, on Donate pilot 1:

								    reading the price badge at (383,507) 36x21
								    OCR: ink 0-53, icon ends -1, digits from -1
								    OCR: glyph 54x29 matches no digit
								    OCR: nothing read

								The box is where this module thinks the
								badge is - BADGE_UP says 64 pixels above
								a pilot slot, measured off one screenshot
								in 1.69.0 - and what is in it is ink from
								edge to edge with no star-then-gap-then-
								digit shape at all. Either the offset is
								wrong for this row or the game draws no
								value on the DONATE side. The scripts
								cannot settle it: Store_Cost is the only
								price string and its number comes from
								the engine, and Store, StoreData and
								ShopData are all nil here.

								The screen can settle it. star.png and
								star_white.png are both drawn on it, and
								where they are says which rows carry a
								badge. The scanner keeps one position per
								image, so this is one star per name, not
								all of them - but one is enough to tell a
								row apart, and it is evidence instead of
								another measurement.
							--]]
							for _, star in ipairs({ "ui/star_white", "ui/star%.png",
							                        "ui/star_strat" }) do
								local ok, x, y, w, h = pcall(
									ITBUiScan.rectOf, star, 3)
								if ok and type(x) == "number" then
									LOGF("ITB Store: %s drawn at (%d,%d) %dx%d "
										.. "(acquire row badges sit near y 259, "
										.. "donate weapons near y 574, donate "
										.. "pilots near y 776, in screenshot "
										.. "pixels)", star, x, y, w or 0, h or 0)
								else
									LOGF("ITB Store: %s was not seen drawn", star)
								end
							end

							--[[
								2.10.24: the whole shelf, slot by slot,
								from the pictures the game is drawing.

								    "after undo what I did in the shop
								     the 3 weapons I baught didn't go
								     back in the shop instead empty
								     places"

								Written once per opening, so a shop
								before an undo and a shop after one can
								be compared line for line.
							--]]
							local list  = items()
							local held  = ITBStore.stock(2) or {}
							local lines, n = {}, 0
							for i, it in ipairs(list) do
								local h = held[i]
								if h ~= nil then
									n = n + 1
									lines[#lines + 1] = string.format(
										"%s = %s (%s)", it.name,
										h.name or "?", h.path)
								elseif it.px ~= nil then
									lines[#lines + 1] = it.name .. " = nothing drawn"
								end
							end
							LOGF("ITB Store: %d of %d holding slot(s) have a "
								.. "picture in them: %s", n, #lines,
								table.concat(lines, " | "):sub(1, 1200))

							local icons = 0
							for _ in pairs(weaponIcons()) do icons = icons + 1 end
							LOGF("ITB Store: %d weapon picture(s) known by name "
								.. "from getWeaponList()", icons)
						end
						for _, name in ipairs({ "Store", "StoreData", "ShopData" }) do
							local t = rawget(_G, name)
							if type(t) == "table" then
								local kv = {}
								for k, v in pairs(t) do
									kv[#kv + 1] = tostring(k) .. "=" ..
										(type(v) == "table" and "<table>" or tostring(v))
								end
								table.sort(kv)
								LOGF("ITB Store: global %s { %s }", name,
									table.concat(kv, " "):sub(1, 600))
							else
								LOGF("ITB Store: global %s is %s", name, type(t))
							end
						end
					end)
				end)

					--[[
						What there is to spend, read once on opening so
						that every later purchase has something to compare
						against - and so the first thing a player hears is
						how much he has.
					--]]
					S.rep, S.repLatest = nil, nil
					if ITBSpeech.readReputation then
						modApi:scheduleHook(1400, function()
							pcall(function()
								if not S.active then return end
								ITBSpeech.readReputation(function(n)
									S.rep, S.repLatest = n, n
									if n ~= nil and S.active then
										ITBSpeech.sayf("You have %d reputation to spend.", n)
									end
								end)
							end)
						end)
					end

				modApi:scheduleHook(600, function()
					if S.active then
						ITBSpeech.say("Shop. Arrows move through the weapons and supplies to buy, "
							.. "then the weapons and pilots you can donate, then Undo all and Continue. "
							.. "Each one is described as you reach it. P reads what it costs. "
							.. "Enter selects.", false)
					end
				end)
			elseif S.wasActive and not S.active then
				LOG("ITB Store: the shop has closed")
			end
			S.wasActive = S.active
		end)
	end)

	sdlext.addPreKeyDownHook(function(keycode)
		if not S.active then return false end

		if keycode == SDLKeycodes.ARROW_UP or keycode == SDLKeycodes.ARROW_LEFT then
			pcall(ITBStore.move, -1)   return true
		elseif keycode == SDLKeycodes.ARROW_DOWN or keycode == SDLKeycodes.ARROW_RIGHT then
			pcall(ITBStore.move, 1)    return true
		elseif keycode == SDLKeycodes.HOME then
			-- Straight to the first item, as the FTL mod does.
			S.focus = 0
			pcall(ITBStore.move, 1)      return true
		elseif keycode == SDLKeycodes.END then
			S.focus = 0
			pcall(ITBStore.move, -1)     return true
		elseif keycode == SDLKeycodes.RETURN or keycode == SDLKeycodes.RETURN2 then
			pcall(ITBStore.activate)   return true
		elseif keycode == SDLKeycodes.w then
			-- 2.10.48: what the thing in this slot actually does.
			pcall(ITBStore.readWeapon)   return true
		elseif keycode == SDLKeycodes.p then
			-- P for price: read it off the screen.
			pcall(ITBStore.readPrice)  return true
		end
		return false
	end)

	LOG("ITB Store: installed")
end

--[[
	2.10.83: the stops this screen aims at, for the probe to log
	beside the game's own Location and Boxes entries.

	    "tell me where the mod is guessing untill now"

	A stop is marked measured when its options name a source the game
	supplies - a button rectangle, a drawn image, a measured pip, a
	Location point. Everything else is a number off a screenshot and
	is flagged, so a single log shows which is which and how far each
	one sits from the nearest thing the game declares.
--]]
function ITBStore.stopPoints()
	local out = {}
	for _, it in ipairs(items() or {}) do
		if type(it) == "table" and it.sx ~= nil and it.sy ~= nil then
			out[#out + 1] = {
				name = tostring(it.name),
				sx = it.sx, sy = it.sy,
				measured = (it.btnKey ~= nil) or (it.imgKey ~= nil)
					or (it.pipLine ~= nil) or (it.locKey ~= nil),
			}
		end
	end
	return out
end

-- 2.13.26: so Shift+F11 can ask this screen what it is still
-- guessing. Additive; nothing about the screen changes.
if ITBAim ~= nil and ITBAim.register then
	ITBAim.register("the store", function() return items() end, "centre",
		{
		  active = function() return ITBStore.active end })
end

-- 2.17.0: what screenbuffers.lua reviews on this screen.
ITBStore.review = {
	items = items,
	listLabel = "On offer",
	-- Only the slots that hold something, and what each costs or is worth.
	words = function(it, i)
		if it.px == nil then return nil end
		local drawn = (ITBStore.stock(4) or {})[i]
		local name, cost = drawn ~= nil and drawn.name or nil, nil
		local e = ITBStore.savedSlot(i)
		if e ~= nil then
			-- The saved list does not move while the shop is open. Once
			-- Enter has been pressed only a picture can vouch for a slot.
			if name == nil then
				name = ITBStore.savedSlotWords(i)
				if name ~= nil and ITBScreenBuffers.entered() then
					name = name .. " when the shop opened"
				end
			end
			cost = e.cost
		end
		if name == nil then return nil end
		cost = cost or ITBStore.priceOf(i)
		local buying = it.name:find("^Buy") ~= nil
		return it.name .. ", " .. name .. (cost ~= nil and string.format(
			", %s %d reputation", buying and "costs" or "is worth", cost) or "")
	end,
}

return ITBStore
