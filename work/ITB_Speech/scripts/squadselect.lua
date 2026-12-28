-- ITB Access - squad selection window (0.17.0)
--
-- Opened by "Change Squad" in the hangar. Eight squad slots per page in two
-- columns of four, page arrows, and View All Achievements.
--
-- The slots show silhouettes and prices, not names. But hovering a slot
-- makes the game draw that squad's tooltip - name and description - and
-- tooltips are fetched through GetText. The 0.15.0 log proves it: moving
-- the JAWS cursor over locked slots produced "Earn more Coins! Cataclysm.
-- Armed with R.S.T Earth Shattering technology...". So focusing a slot
-- moves the pointer there WITHOUT clicking, and the game's own tooltip is
-- read out. That identifies every slot, including pages not yet seen,
-- without the mod having to know the squad order.
--
-- Positions were measured on a 1920 x 1080 screenshot of page 2:
--   slot columns centred at x 602 and 1315, rows at y 228, 378, 528, 678
--   previous page arrow (1223, 906), next page arrow (1655, 906)
--   View All Achievements (835, 905)
-- Page 1 is assumed to use the same grid; hovering will show whether it
-- does.
--
-- 1.28.0: nothing is focused when the screen opens, so the first arrow
-- press reads the first item instead of skipping it, and Enter before any
-- arrow reads the first item rather than pressing it unheard. Home and End
-- jump to the first and last item, as on the other screens.

ITBSquadSelect = {
	active    = false,
	wasActive = false,
	focus     = 0,
}

local S = ITBSquadSelect

local COLS = { 602, 1315 }
local ROWS = { 228, 378, 528, 678 }

local function slotItems()
	local list = {}
	-- Reading order: left to right, then down.
	for r = 1, 4 do
		for c = 1, 2 do
			list[#list + 1] = {
				kind = "slot",
				name = string.format("Slot %d, row %d %s",
					#list + 1, r, (c == 1) and "left" or "right"),
				sx = COLS[c], sy = ROWS[r],
			}
		end
	end
	return list
end

local function items()
	local list = slotItems()
	list[#list + 1] = { kind = "button", name = "Previous page", sx = 1223, sy = 906, action = "page" }
	list[#list + 1] = { kind = "button", name = "Next page",     sx = 1655, sy = 906, action = "page" }
	list[#list + 1] = { kind = "button", name = "View All Achievements", sx = 835, sy = 905, action = "window" }
	-- Outside the window, below the bottom panel: the confirm handling in
	-- the mod loader treats a click outside a box as dismissing it.
	-- NOT YET VERIFIED for this window.
	list[#list + 1] = { kind = "button", name = "Close, back to the hangar", sx = 960, sy = 1045, action = "close" }
	return list
end

local function page()
	local ok, p = pcall(function() return sdlext.getSquadSelectionPage() end)
	if ok and p then return p end
	return nil
end

-- ---------------------------------------------------------------- coins
--
-- The coin total and the prices are drawn as pictures, so they are never
-- in the screen text. The live Profile table (read by the mod loader
-- itself, modapi/misc.lua and palette.lua) holds the profile's data. The
-- exact name of the coin field is NOT YET KNOWN, so every field whose name
-- contains "coin" is used, and all plain fields are logged once so the
-- right one can be confirmed. Prices are not in Lua at all.

--[[
	2.10.41: THE TOP LEVEL OF THE PROFILE HAS NO COIN FIELD.

	    "in this screen can you tell how many coins I have and how much
	     each unlock will cost ?"

	His 20 October log answers the first half of the question about the
	first place to look, and the answer is no:

	    09:14:46  Profile fields: achievements=<table> hide_tutorials=false
	              last_pilot=1 last_squad=0 opening=true pilots=<table>
	              squads=<table> timer=38966732 trackers=<table>
	              tutorials=<table> unlocked_island=4 version=1
	              visible_name=Beta

	Every plain field the profile has, and not one of them is a coin
	count. So the search moves one level down - achievements, squads and
	trackers are the three tables that could plausibly hold it - and all
	three are now dumped once so the next log settles it rather than
	another guess.

	THE SCREEN DOES NOT CARRY IT AS TEXT EITHER. The game's parameterised
	strings arrive with their value in the key, which the same log shows
	plainly:

	    Upgrade_Page|10=Page 10 of 10
	    Hangar_Island_Victory_4|Easy=4 Island Victory: Easy
	    Profile_Button_Text|Beta=Profile: Beta

	"Total Coins Earned" arrives as Hangar_Total_Ach with NO parameter, so
	the figure beside it is painted separately and never passes through
	GetText. What is drawn there instead is artwork:

	    img/ui/hangar/coin_on.png, coin_off.png,
	    coin_small_on.png, coin_small_off.png

	AND THE SCANNER CANNOT COUNT THOSE. It asks one surface per image path
	whether it was drawn and where, so an image drawn eight times leaves
	only its last position behind. Counting coins by counting pictures is
	not something this scanner can do, and pretending otherwise would be
	the guessing that has been banned here from the start.

	What is left is the companion's eyes, which already read the shop's
	price badges. C sweeps a box across every coin the scanner located and
	reads the digits beside it. Until that has been measured once, the
	mod says it does not know.
--]]
local loggedProfile = false

local function dumpTable(name, t, cap)
	if type(t) ~= "table" then return end
	local kv, n = {}, 0
	for k, v in pairs(t) do
		n = n + 1
		if n <= (cap or 40) then
			local ty = type(v)
			kv[#kv + 1] = tostring(k) .. "="
				.. ((ty == "number" or ty == "string" or ty == "boolean")
					and tostring(v) or ("<" .. ty .. ">"))
		end
	end
	table.sort(kv)
	LOGF("ITB SquadSelect: Profile.%s has %d field(s): %s", name, n,
		table.concat(kv, " "))
end

--[[
	Any numeric field anywhere in the profile whose name mentions coins,
	one level down as well as at the top. Returns the value and where it
	was found, or nil.
--]]
--[[
	2.11.89: EVERY SQUAD THE GAME KNOWS, INTO THE LOG, ONCE.

	His Profile proves the lock state is readable - 1=true and 2..16
	false, from his 21:58 log - but not which slot on the screen is
	which squad. The constants that decide that are C++ globals, so
	they cannot be read out of the game's script files; they CAN be
	read at run time, and squad.lua names each one:

	    if choice == SQUAD_ARCHIVE_A then name = "Squad_Archive_A"

	and text_pawns.lua turns that id into "Rift Walkers".

	Nothing is built on this yet - the slots are named from what the
	game draws when they are hovered, which needs no mapping at all.
	This is written down so the next log carries the order, and the
	prices can then be attached to names rather than to cells.
--]]
--[[
	2.11.91: THE PRICES, AND WHERE THEY COME FROM.

	    https://intothebreach.fandom.com/wiki/Squads

	This is the one thing on this screen the game will not tell us. The
	cost is drawn as a row of coin pictures rather than a figure, so
	there is nothing for the digit reader to read - his 22:21 log is
	"ink -1--1", an empty patch of screen - and counting the pictures
	is not available either: uiscan keeps ONE surface object per image
	path, so five coins drawn in a frame leave the position of the last
	one and nothing else.

	So these are from the wiki, and that makes them the only figures in
	this mod that the game cannot confirm. They are marked as such
	everywhere they are used.

	THEY ARE NOT UNCHECKED, THOUGH. 2.10.42 recorded what he read off
	his own screenshot months ago:

	    "His page 1, read off that shot: Rift Walkers owned, and five
	     locked squads at 2, 2, 3, 3 and 3 coins against a balance of 8."

	Page one runs Rift Walkers, Rusting Hulks, Zenith Guard,
	Blitzkrieg, Steel Judoka, Flame Behemoths - which the roster in his
	22:20 log settled - and the wiki gives those five as 2, 2, 3, 3, 3.
	An independent reading of his own screen, taken before the wiki was
	ever consulted, agreeing figure for figure.

	Secret Squad is 25 and also wants the eight named squads unlocked
	first, which is why it is not simply the next one along.
--]]
-- IN THE ORDER THE SCREEN SHOWS THEM, which is not the order
-- squad.lua declares them: see the note on SQUAD_SECRET below.
local SQUAD_KEYS = {
	{ "SQUAD_ARCHIVE_A",   "Squad_Archive_A",    0 },
	{ "SQUAD_RUST_A",      "Squad_Rust_A",       2 },
	{ "SQUAD_PINNACLE_A",  "Squad_Pinnacle_A",   2 },
	{ "SQUAD_DETRITUS_A",  "Squad_Detritus_A",   3 },
	{ "SQUAD_ARCHIVE_B",   "Squad_Archive_B",    3 },
	{ "SQUAD_RUST_B",      "Squad_Rust_B",       3 },
	{ "SQUAD_PINNACLE_B",  "Squad_Pinnacle_B",   3 },
	{ "SQUAD_DETRITUS_B",  "Squad_Detritus_B",   4 },
	{ "ADVANCED_SQUAD_1",  "Squad_Bomber",       4 },
	{ "ADVANCED_SQUAD_2",  "Squad_Spiders",      4 },
	{ "ADVANCED_SQUAD_3",  "Squad_Mist",         4 },
	{ "ADVANCED_SQUAD_4",  "Squad_Heat",         4 },
	{ "ADVANCED_SQUAD_5",  "Squad_Cataclysm",    4 },
	--[[
		2.11.92: LAST, NOT NINTH.

		    "the last few squads in the 2nd page don't have their prices"

		2.11.91 put the Secret Squad where squad.lua declares it, which
		is between Hazardous Mechs and Bombermechs, and his 23:09 log
		shows the screen does not agree:

		    page 2 slot 1  Frozen Titans
		    page 2 slot 2  Hazardous Mechs
		    page 2 slot 3  Bombermechs
		    ...
		    page 2 slot 7  Cataclysm
		    page 2 slot 8  Earn more Coins! Humanity's last hope ...

		That last one is the Secret Squad, at the end of the page. So
		every slot from Bombermechs on was being measured against the
		wrong squad, and the check that compares the drawn name with
		the mapped one did its job: it refused to claim a lock state
		or a price for any of them. The log says so in his own run -

		    Slot 8 ... the game drew Earn more Coins! ... but the
		    order says Cataclysm, so no lock state is claimed

		- which is why those squads went quiet rather than wrong.

		It is moved to the end, where the game puts it. The constant
		is still SQUAD_SECRET=10; it is the SCREEN order this list
		describes, not the declaration order, and the comment above
		SQUAD_KEYS says so now.
	--]]
	{ "SQUAD_SECRET",      "Squad_Secret",      25 },
}


local loggedRoster = false

--[[
	2.11.90: THE SCREEN ORDER, NOW THAT HIS LOG HAS IT.

	His 22:20 log carried the roster and the panels in one run, and the
	two agree exactly:

	    the game's squads - SQUAD_ARCHIVE_A=0 Rift Walkers UNLOCKED |
	      SQUAD_RUST_A=1 Rusting Hulks locked |
	      SQUAD_PINNACLE_A=2 Zenith Guard locked | ...

	    Slot 3, row 2 left  - the game drew Rift Walkers
	    Slot 4, row 2 right - the game drew ... Rusting Hulks
	    Slot 5, row 3 left  - the game drew Zenith Guard

	So page one keeps its first two cells for Random and Custom and the
	squads run from the third, in the order the constants are declared.
	Page two carries on from there.

	The name is still read from what the game draws - that needs no
	mapping and cannot go stale. This is only for the LOCK STATE, which
	is not in the panel, and the two are checked against each other so
	a disagreement shows up in the log instead of being spoken.
--]]
local function rosterEntry(slotIndex, pageNumber)
	local pg = tonumber(pageNumber) or 1
	local n = (pg - 1) * 8 + slotIndex - 2
	if n < 1 or n > #SQUAD_KEYS then return nil end

	local pair = SQUAD_KEYS[n]
	local value = rawget(_G, pair[1])
	local name = nil
	if ITBScreenText and ITBScreenText.raw then
		local ok, t = pcall(ITBScreenText.raw, pair[2])
		if ok and type(t) == "string" and t ~= "" and t ~= pair[2] then
			name = t
		end
	end

	local unlocked = nil
	local prof = rawget(_G, "Profile")
	local owned = (type(prof) == "table" and type(prof.squads) == "table")
		and prof.squads or nil
	if owned ~= nil and type(value) == "number" then
		local v = owned[tostring(value + 1)]
		if v == nil then v = owned[value + 1] end
		if v ~= nil then unlocked = (v == true) end
	end

	return { key = pair[1], name = name, unlocked = unlocked,
		price = pair[3] }
end

local function logRoster()
	if loggedRoster then return end
	loggedRoster = true

	local prof = rawget(_G, "Profile")
	local owned = (type(prof) == "table" and type(prof.squads) == "table")
		and prof.squads or nil

	local rows = {}
	for _, pair in ipairs(SQUAD_KEYS) do
		local value = rawget(_G, pair[1])
		local name = nil
		if ITBScreenText and ITBScreenText.raw then
			local ok, t = pcall(ITBScreenText.raw, pair[2])
			if ok and type(t) == "string" and t ~= "" and t ~= pair[2] then
				name = t
			end
		end
		--[[
			The profile is keyed by the slot number, which is the
			constant plus one where the constant reads as a number.
			Both are printed rather than one being assumed.
		--]]
		local unlocked = nil
		if owned ~= nil and type(value) == "number" then
			local v = owned[tostring(value + 1)]
			if v == nil then v = owned[value + 1] end
			if v ~= nil then unlocked = (v == true) end
		end
		rows[#rows + 1] = string.format("%s=%s %s%s %s", pair[1],
			tostring(value), name or ("[" .. pair[2] .. "]"),
			unlocked == nil and "" or (unlocked and " UNLOCKED" or " locked"),
			(pair[3] and pair[3] > 0)
				and (tostring(pair[3]) .. " coins (from the wiki)")
				or "free")
	end
	LOGF("ITB SquadSelect: the game's squads - %s", table.concat(rows, " | "))
end

local function coinField()
	local prof = rawget(_G, "Profile")
	if type(prof) ~= "table" then return nil end

	for k, v in pairs(prof) do
		if type(k) == "string" and k:lower():find("coin") and type(v) == "number" then
			return v, "Profile." .. k
		end
	end

	for _, name in ipairs({ "achievements", "squads", "trackers" }) do
		local sub = prof[name]
		if type(sub) == "table" then
			for k, v in pairs(sub) do
				if type(k) == "string" and k:lower():find("coin")
					and type(v) == "number" then
					return v, "Profile." .. name .. "." .. k
				end
			end
		end
	end
	return nil
end

--[[
	2.11.89: the profile, and the game's squad list, written down once.

	Both used to happen only inside coinText, which the C key never
	reaches - readCoins asks coinField directly. So a press of C
	recorded nothing and the one log that mattered depended on which
	path the screen happened to take. Called from both now.
--]]
local function logProfileOnce()
	local prof = rawget(_G, "Profile")
	if type(prof) ~= "table" then return end
	if loggedProfile then return end
	loggedProfile = true

	local kv = {}
	for k, v in pairs(prof) do
		local t = type(v)
		if t == "number" or t == "string" or t == "boolean" then
			kv[#kv + 1] = tostring(k) .. "=" .. tostring(v)
		else
			kv[#kv + 1] = tostring(k) .. "=<" .. t .. ">"
		end
	end
	table.sort(kv)
	LOGF("ITB SquadSelect: Profile fields: %s", table.concat(kv, " "))

	-- The three tables the count could be hiding in.
	dumpTable("achievements", prof.achievements)
	dumpTable("squads",       prof.squads)
	dumpTable("trackers",     prof.trackers)
	pcall(logRoster)
end

local function coinText()
	local prof = rawget(_G, "Profile")
	if type(prof) ~= "table" then return nil end

	logProfileOnce()

	local n, where = coinField()
	if n ~= nil then
		LOGF("ITB SquadSelect: coin count read from %s = %d", where, n)
		return string.format("%d coins", n)
	end
	return nil
end

--[[
	2.10.42: THE BOXES, MEASURED OFF HIS SCREENSHOT.

	2.10.41 swept a box across whatever coin artwork the scanner had
	located, because the layout had never been seen. His 11:19 screenshot
	settles it, and the sweep is replaced by the two places the figures
	actually are.

	THE BALANCE is top right of the window, a figure with the coin to its
	RIGHT: on a 1920 x 1080 shot the digit sits around x 1500-1600,
	y 85-155, and the coin beside it at about x 1640.

	A PRICE sits at the right-hand end of each squad's row, with its coin
	to the LEFT of it this time. The rows are the ones this module has
	always used - columns centred at x 602 and 1315, rows at y 228, 378,
	528, 678 - and each row's box ends at about x 940 on the left and
	x 1655 on the right, with the figure in the last hundred pixels.

	His page 1, read off that shot: Rift Walkers owned, and five locked
	squads at 2, 2, 3, 3 and 3 coins against a balance of 8.

	WHY NOT BOTH FROM ONE SWEEP: the scanner holds one surface per image
	path, so the five small coins down the page leave one position behind
	between them. The rows are known, so the rows are used.

	Every box is still logged with what came back, so a wrong one shows
	as a wrong box rather than as a wrong number.
--]]

-- 1920 x 1080 boxes: { x, y, w, h }. shotBox scales them to this render.
--[[
	2.11.94: THE DIGITS ARE READ ONE AT A TIME.

	    "for sure I have more than one coin"

	He is right, and his own two traces say so between them. The same
	patch of screen, read through two different boxes:

	    23:57 (box screen 1470..1600)
	      ink 30-126, icon ends 66, digits from 78
	      glyph 49x67 is '0'

	    23:58 (box screen 1484..1544)
	      ink 16-52, icon ends 52, digits from -1
	      glyph 37x67 is '1'

	Put those in screen pixels and there are TWO runs of ink: one at
	1500 to 1536 which reads '1', and one at 1548 to 1596 which reads
	'0'. That is not a figure and an icon. That is "10", and I called
	the second run the coin because it was wider - when a '0' being
	wider than a '1' is exactly what a font does.

	So 2.11.90 narrowed the box onto the first digit and threw the
	second away, and 2.11.89 before it let the reader eat the first and
	keep the second. Each build read one real digit and dropped the
	other.

	WHY A SINGLE BOX CANNOT WORK HERE. The companion strips a leading
	icon before reading digits, and on this screen it takes the first
	run of ink for that icon every time - "icon ends 66" with the ink
	starting at 30, "icon ends 52" with the ink starting at 16. There
	is no flag on this side to turn that off.

	But a box holding exactly ONE glyph comes back right anyway: the
	stripper eats it, finds no digits after it, and the Lua side falls
	back to the glyph that was matched - which is how 23:58 got its
	clean '1', one cell's difference against a nearest rival of 36.

	So each digit is given its own box and the answers are joined. A
	blank second box means a single-digit balance, which is the honest
	reading of a blank: nothing there.
--]]
local COIN_DIGITS = {
	{ 1484, 80, 60, 80 },    -- screen 1484..1544, the run at 1500..1536
	{ 1540, 80, 68, 80 },    -- screen 1540..1608, the run at 1548..1596
}
--[[
	2.11.90: THE PRICE IS NOT A NUMBER, SO NO BOX WILL EVER READ IT.

	Both price boxes came back with nothing at all in them:

	    22:21:07  OCR: game (563,334) 67x37 -> screen (844,501) 100x55
	    22:21:07  OCR: ink -1--1, icon ends -1, digits from -1,
	              strip 100 of 100, 1 cop(ies)
	    22:21:07  OCR: nothing read from (844,501) 100x55

	"ink -1--1" is no ink anywhere in the box - not a misread, an
	empty patch of screen. And his own description of the screen says
	why: a squad's price is drawn as a ROW OF COINS, not as a figure.
	The game's artwork list agrees - coin_off.png and coin_on.png are
	drawn on this screen, which is how a cost of two is shown.

	So the digits reader cannot read it, and counting the coins is not
	available either: the scanner keeps one position per image path, so
	five coins down a page leave one rect between them.

	The boxes are kept because they cost nothing and a future layout
	may put a figure there, but the LOCK STATE is now read from the
	game's own tables instead, which is the part that was wanted and
	the part that can be had exactly.
--]]
local PRICE_X   = { 845, 1558 }    -- left and right column, by column index
local PRICE_W   = 100
local PRICE_H   = 56

local function shotBox(sx, sy, sw, sh)
	local x, y = ITBSpeech.shotPoint(sx, sy)
	local w = sw / 1920 * ScreenSizeX()
	local h = sh / 1080 * ScreenSizeY()
	return math.floor(x + 0.5), math.floor(y + 0.5),
		math.floor(w + 0.5), math.floor(h + 0.5)
end

--[[
	The price box for a slot, from the slot's own centre.

	Column is decided by which of the two the slot sits in, so a slot
	list that ever changes shape still aims at the right end of its own
	row rather than at a remembered number.
--]]
local function priceBox(it)
	local col = (it.sx > (COLS[1] + COLS[2]) / 2) and 2 or 1
	return shotBox(PRICE_X[col], it.sy - PRICE_H / 2, PRICE_W, PRICE_H)
end

--[[
	C: the coin balance, and the price of the squad you are on.

	A field in the profile would be better than a photograph, so that is
	still tried first and the three tables are still dumped once for the
	next log to settle. Failing that the companion reads the two boxes,
	which is the same route the shop's price badges go through.
--]]
function ITBSquadSelect.readCoins()
	pcall(logProfileOnce)
	local it = items()[S.focus]
	local slot = (it ~= nil and it.kind == "slot") and it or nil

	local n, where = coinField()
	if n ~= nil then
		LOGF("ITB SquadSelect: coins asked for - %s = %d", where, n)
		ITBSpeech.sayf("%d coins.", n)
	else
		--[[
			One box per digit, in order, each read only once the one
			before it has answered - the reader watches the
			companion's last log line, so two in flight at once would
			race. See the note above COIN_DIGITS.
		--]]
		local digits = {}
		local function readDigit(i)
			local b = COIN_DIGITS[i]
			if b == nil then
				local word = table.concat(digits)
				LOGF("ITB SquadSelect: the coin balance reads '%s' from %d "
					.. "digit box(es)", word, #COIN_DIGITS)
				if word == "" then
					ITBSpeech.say("The coin total could not be read.", false)
				else
					ITBSpeech.sayf("Coins %s", word)
				end
				return
			end

			local bx, by, bw, bh = shotBox(b[1], b[2], b[3], b[4])
			LOGF("ITB SquadSelect: reading coin digit %d - box (%d,%d) %dx%d",
				i, bx, by, bw, bh)
			ITBSpeech.readRegionAsk(bx, by, bw, bh, true, function(got)
				if type(got) == "string" and got:match("^%d$") then
					digits[#digits + 1] = got
					LOGF("ITB SquadSelect: coin digit %d is '%s'", i, got)
				else
					LOGF("ITB SquadSelect: coin digit %d is blank (%s)",
						i, tostring(got))
				end
				readDigit(i + 1)
			end)
		end
		readDigit(1)
	end

	if slot == nil then
		LOG("ITB SquadSelect: coins asked for while not on a squad slot, "
			.. "so no price was read")
		return
	end

	local px, py, pw, ph = priceBox(slot)
	LOGF("ITB SquadSelect: reading the price of %s - box (%d,%d) %dx%d",
		slot.name, px, py, pw, ph)
	ITBSpeech.readRegionAndSay(px, py, pw, ph, true, "Costs",
		"No price is shown on this row, so this squad is already unlocked.",
		"coins")

	--[[
		2.10.43: and the companion's own working, into this log.

		His 11:28 read came back "Coins came back empty" and "Costs came
		back empty", and the reason is in the companion's trace - which
		ink it found, where it thought the icon ended, which glyph it
		could not match - not in this one. By the time he sent the log
		those lines had scrolled past, so the read now fetches its own
		trace rather than leaving it to be caught by hand.
	--]]
	if ITBSpeech.dumpCompanionLog then
		modApi:scheduleHook(4000, function()
			pcall(ITBSpeech.dumpCompanionLog, 25)
		end)
	end
end

--[[
	A diagnostic kept from 2.10.41: everything the hangar drew, with
	positions. Shift C, because it is for a log rather than for play.
--]]
function ITBSquadSelect.dumpCoinArt()
	if ITBUiScan == nil or ITBUiScan.drawn == nil then
		ITBSpeech.say("The screen scanner is not running.")
		return
	end
	ITBSpeech.say("Listing the coin artwork to the log.", false)
	pcall(function() ITBUiScan.hurry() end)

	modApi:scheduleHook(900, function()
		pcall(function()
			local shown = {}
			for _, e in ipairs(ITBUiScan.drawn(4)) do
				if e.path:find("^img/ui/hangar/") then
					shown[#shown + 1] = string.format("%s at (%d,%d) %dx%d",
						e.path, e.x, e.y, e.w, e.h)
				end
			end
			LOGF("ITB SquadSelect: hangar artwork drawn: %s",
				(#shown > 0) and table.concat(shown, " | ") or "none")
			ITBSpeech.sayf("%d hangar pictures written to the log.", #shown)
		end)
	end)
end

-- ------------------------------------------------------------- focus

--[[
	2.11.89: WHICH SQUAD, NOT WHICH CELL.

	    "can you work on this screen to read my coins and the price of
	     each squad?"

	A price is no use without the squad it belongs to, and arrowing
	this screen said only where the cursor was:

	    Slot 3, row 2 left, page 1

	The game knows the name. Hovering a slot makes it draw the squad's
	own panel, and every line of that goes through GetText, which is
	where screentext reads it. The hover was already being made - it
	just was not being listened to.

	So the ids on screen are written down BEFORE the pointer moves and
	compared with what is there afterwards, which is the island map's
	panel reader in miniature and is proven on that screen. What is new
	belongs to this slot.

	Nothing is mapped, guessed or remembered: a slot is named by what
	the game draws for it. That holds when the pages change, when a
	squad is unlocked, and on any build where the order is not what it
	is here.

	2.10.43's forceUntil stays: it makes the automatic reader say the
	panel even if those ids were spoken a moment ago on the slot
	before, which on a grid of eight is most of them.
--]]
local function slotTooltip(it, before, mine)
	if S.focus ~= mine then return end
	if ITBScreenText == nil or type(ITBScreenText.prev) ~= "table" then return end

	--[[
		2.11.90: THE LOCK LINE IS NEVER "ALREADY SAID".

		"Click to Purchase!" is the game's own mark on a locked squad,
		and his 22:21 log shows it being lost exactly where it matters
		most - between two locked squads:

		    22:20:24  Slot 4 - the game drew Click to Purchase!.
		              Rusting Hulks. R.S.T. weather manipulators ...
		    22:21:01  Slot 5 - the game drew Zenith Guard. Detritus'
		              Beam technology ...

		Zenith Guard is locked too. Its line was dropped because the
		same words were already on screen from the slot before, which
		is the newest-text rule doing its job on the one line that is
		the same on purpose. So that id is taken whenever it is on
		screen rather than only when it changes.
	--]]
	local LOCK_IDS = { Hangar_Select_Locked = true,
		Hangar_Select_Purchase = true }

	--[[
		2.11.96: THE OTHER MARK THE GAME USES.

		2.11.90 took "Click to Purchase!" whenever it was on screen,
		because between two locked squads the words do not change and
		the newest-text rule dropped them. His 09:21 log shows the game
		has a second mark with exactly the same problem:

		    09:21:41  burst: Earn more Coins! | Steel Judoka | These
		              Mechs specialize in ...
		    09:21:57  burst: Rusting Hulks | R.S.T. weather ...

		Rusting Hulks is locked and unaffordable too, so "Earn more
		Coins!" was still on screen - unchanged, and therefore dropped.
		The slot read as though the game had marked nothing.

		Both marks are now taken by their words, so neither can be lost
		between two slots. "Click to Purchase!" means locked and
		affordable; "Earn more Coins!" means locked and not.
	--]]
	local LOCK_WORDS = { "click to purchase", "earn more coins" }

	local fresh = {}
	for id, e in pairs(ITBScreenText.prev) do
		if type(e) == "table" and type(e.text) == "string"
			and e.text ~= "" and e.text ~= id then
			local isLock = LOCK_IDS[id]
			if not isLock then
				local low = e.text:lower()
				for _, word in ipairs(LOCK_WORDS) do
					if low:find(word, 1, true) then isLock = true break end
				end
			end
			if isLock or before[id] ~= e.text then
				fresh[#fresh + 1] = { text = e.text,
					order = tonumber(e.order) or 0,
					lock = isLock and true or nil }
			end
		end
	end
	if #fresh == 0 then
		LOGF("ITB SquadSelect: %s - the game drew nothing new on this slot",
			it.name)
		return
	end

	table.sort(fresh, function(a, b) return a.order < b.order end)
	local parts = {}
	local drewLock = false
	local mark = nil
	for _, e in ipairs(fresh) do
		parts[#parts + 1] = e.text
		if e.lock then
			drewLock = true
			mark = mark or e.text
		end
	end

	--[[
		2.11.90: and whether it is locked, from the game's own data.

		The panel names the squad; it does not say whether it is
		owned. Profile.squads does, and his 22:20 log proves both the
		table and the order - see rosterEntry. The drawn name is
		checked against the mapped one, so if a page ever runs in a
		different order the log says so rather than the mod asserting
		a lock state for the wrong squad.

		2.11.96: EXCEPT THE SCREEN KNOWS AND THE PROFILE DOES NOT.

		    "after purchacing a squad, I still get the message locked"

		His 09:19 log, in order. He bought Blitzkrieg:

		    09:20:21  click at render (877,352)        <- slot 6
		    09:20:22  burst: Emerging Technologies | Unlock a new Mech
		              Squad | Achievement!

		That popup is the game awarding the achievement for unlocking a
		new squad, so the purchase went through. Two minutes later the
		game let him take it, which a locked squad cannot be:

		    09:22:17  click at render (877,352)
		    09:22:17  burst: Lightning Mech | Hook Mech | Brute |
		              Boulder Mech                    <- Blitzkrieg's own
		    09:22:18  Slot 6 ... -> window CLOSED

		In between, four times, the mod said "Locked, 3 coins" -
		09:20:29, 09:20:48, 09:21:37, 09:22:11 - because Profile.squads
		still read 6=false. Lua's Profile is filled when the save is
		read and the game does not write a purchase back into it; the
		one dump in that log was taken at 09:19:40, before the
		purchase, and nothing updated it. stats.lua names the same
		trap for reputation and cores.

		So Profile stops deciding this. The game marks a squad it will
		not let you take, with the two marks LOCK_WORDS lists, and that
		mark is drawn on the frame being read - it cannot be stale.
		No mark, no lock. The profile is logged beside it, so a
		disagreement shows up in the next log instead of being spoken
		as fact.

		The price still comes from the table, and still only for a
		squad he does not own, so the name check stays: it guards the
		figure, which is the one thing here the game did not supply.
	--]]
	local entry = rosterEntry(mine, page())
	if entry ~= nil then
		local drawn = table.concat(parts, " ")
		local agrees = entry.name == nil
			or drawn:find(entry.name, 1, true) ~= nil
		if agrees then
			if not drewLock then
				parts[#parts + 1] = "Unlocked"
			else
				local poor = mark ~= nil
					and mark:lower():find("earn more coins", 1, true) ~= nil
				local priced = type(entry.price) == "number"
					and entry.price > 0
				if priced and poor then
					parts[#parts + 1] = string.format(
						"Locked, %d coins, not enough coins yet",
						entry.price)
				elseif priced then
					parts[#parts + 1] = string.format("Locked, %d coins",
						entry.price)
				elseif poor then
					parts[#parts + 1] = "Locked, not enough coins yet"
				else
					parts[#parts + 1] = "Locked"
				end
			end
			LOGF("ITB SquadSelect: %s - the game's mark %s, "
				.. "Profile.squads says %s", it.name,
				drewLock and ("is " .. tostring(mark)) or "is none",
				tostring(entry.unlocked))
		else
			LOGF("ITB SquadSelect: %s - the game drew %s but the order says "
				.. "%s, so no lock state is claimed", it.name, drawn,
				tostring(entry.name))
		end
	end

	--[[ 2.11.95: the claim that used to be made here was 500 ms too
	     late to stop the automatic reader. focusItem quiets it at the
	     hover instead - see ITBScreenText.hush. --]]
	local words = table.concat(parts, ". ")
	LOGF("ITB SquadSelect: %s - the game drew %s%s", it.name, words,
		drewLock and (" (the game's mark: " .. tostring(mark) .. ")") or "")
	ITBSpeech.say(words, false)
	return words
end

--[[ So the suite can replay a panel from his log through the real
     decision rather than a copy of it. --]]
ITBSquadSelect.slotTooltipForTest = function(it, before, mine)
	return slotTooltip(it, before, mine)
end

local function focusItem()
	local list = items()
	if S.focus > #list then S.focus = 1 end
	local it = list[S.focus]

	local words = it.name
	if it.kind == "slot" then
		local p = page()
		if p then words = words .. ", page " .. p end
	end
	ITBSpeech.say(words)

	-- Hover so the game draws the squad's tooltip, which is then read.
	if it.kind == "slot" then
		local before = {}
		if ITBScreenText and type(ITBScreenText.prev) == "table" then
			for id, e in pairs(ITBScreenText.prev) do
				if type(e) == "table" then before[id] = e.text end
			end
		end

		--[[
			2.11.93: ONE READER, NOT TWO.

			    "each squad is read 2 times"

			His 23:56 log, the same words twice a second apart:

			    23:56:40  Slot 7 ... the game drew Click to Purchase!.
			              Steel Judoka. These Mechs specialize in ...
			    23:56:40  new text burst of 2 strings: Steel Judoka |
			              These Mechs specialize in ...

			2.10.43 set forceUntil here so the AUTOMATIC reader would
			say the panel - which was right when nothing else did.
			2.11.89 then gave this module its own reading of the same
			panel and left the force in place, so both spoke.

			2.11.95: AND THE CLAIM THAT REPLACED IT WAS TOO LATE.

			    "the squads are still read 2 times"

			2.11.93 dropped the force and had slotTooltip claim the
			ids instead. But slotTooltip runs 500 ms after this hover
			and a burst flushes 0.25 s after the game draws, so the
			reader had already spoken. The claim was correct and
			useless.

			The reader is quieted HERE, before the pointer moves, so
			the panel this press is about to raise belongs to
			slotTooltip alone. The text is still captured - hush only
			stops the speaking - so the read 500 ms from now is
			unaffected. The window outlasts that read; arrowing again
			simply moves it along.
		--]]
		if ITBScreenText and ITBScreenText.hush then
			ITBScreenText.hush(1.2)
		end

		local x, y = ITBSpeech.shotPoint(it.sx, it.sy)
		ITBSpeech.hover(x, y)

		--[[
			key-driven: the arrows on the squad screen. Nothing here
			fires on a timer of its own - the hover above is this
			press, and this only reads what it produced.
		--]]
		local mine = S.focus
		modApi:scheduleHook(500, function()
			pcall(slotTooltip, it, before, mine)
		end)
	end
end

function ITBSquadSelect.move(step)
	local n = #items()
	S.focus = S.focus + step
	if S.focus > n then S.focus = 1 end
	if S.focus < 1 then S.focus = n end
	focusItem()
end

-- ------------------------------------------------------------ activate

--[[
	2.11.92: AND STAND DOWN WHEN THE ACHIEVEMENTS WINDOW OPENS.

	    "going toe view all achievement is not readable"

	It opened perfectly. His 23:09 log has the achievements module
	reading the whole screen the moment it appeared:

	    window [Hangar_Achievements_Title] shown
	    ITB Achievements: 15 squad box(es): 0:Archive_A=Rift Walkers
	      (unlocked,3 ach) 1:Rust_A=Rusting Hulks(locked,3 ach) ...
	    ITB Achievements: 55 achievement id(s) the game has words for

	And then every arrow he pressed went to THIS module instead:

	    ITB SquadSelect: Slot 1, row 1 left - the game drew nothing
	      new on this slot
	    ... eight more of them

	Two modules wanting the arrows, and the wrong one holding them. The
	squad window's own text is still on screen behind the achievements
	one, so Hangar_Select stays visible and this module never noticed
	it had been covered.

	The island map has had this exact guard since it met the mech
	screen - "stopped listening, the mech screen has the keys" - and
	this is the same rule: the window on top owns the arrows.
--]]
local function achievementsUp()
	if ITBAchievements == nil or ITBAchievements.isOpen == nil then
		return false
	end
	local ok, up = pcall(ITBAchievements.isOpen)
	return ok and up == true
end

local function windowVisible()
	if achievementsUp() then
		if S.active then
			LOG("ITB SquadSelect: stopped listening, the achievements "
				.. "window has the keys")
		end
		return false
	end
	return ITBScreenText ~= nil and ITBScreenText.visible("Hangar_Select")
end

local function verify(it, point, pageBefore)
	local result
	if it.action == "page" then
		result = (page() ~= pageBefore) and "WORKED" or "had NO effect"
		if page() ~= pageBefore then
			ITBSpeech.sayf("Page %s", tostring(page()))
		end
	elseif it.action == "close" or it.kind == "slot" then
		-- Picking an available squad, or closing, should leave the window.
		result = windowVisible() and "window still open" or "window CLOSED"
		if it.kind == "slot" and windowVisible() then
			ITBSpeech.say("Still on squad selection. That squad may be locked.", false)
		end
	else
		result = "clicked"
	end

	LOGF("ITB SquadSelect: %s click at render (%d,%d) of %dx%d, page %s -> %s",
		it.name, point.x, point.y, ScreenSizeX(), ScreenSizeY(),
		tostring(pageBefore), result)
end

function ITBSquadSelect.activate()
	local it = items()[S.focus]
	-- Nothing reached yet: move onto the first item and read it, rather
	-- than acting on something the player has not heard.
	if it == nil then return ITBSquadSelect.move(1) end

	local x, y = ITBSpeech.shotPoint(it.sx, it.sy)
	local point = { x = math.floor(x + 0.5), y = math.floor(y + 0.5) }
	local before = page()

	if it.kind == "slot" then
		ITBSpeech.say("Selecting")
	end
	ITBSpeech.click(point.x, point.y)

	modApi:scheduleHook(900, function() pcall(verify, it, point, before) end)
end

-- ------------------------------------------------------------- install

function ITBSquadSelect.install()
	modApi.events.onFrameDrawStart:subscribe(function()
		pcall(function()
			S.active = windowVisible()
			if S.active and not S.wasActive then
				--[[
					2.11.96: and the save is re-read, once per opening.

					Lua's Profile is loaded with the save and does not
					move when the game takes coins for a squad, so the
					dump below was a snapshot of whatever was true when
					the game started. His 09:19 log dumped it once, at
					the first opening, and nothing ever said otherwise -
					which is how a squad he had bought went on being
					called locked.

					stats.lua has done this since 1.84.0 for the same
					reason, in its own words: "after a mission or a
					purchase the mod still reported the old reputation
					and cores until the player went out to the menu and
					back". A purchase is on that list.

					Once per opening, not per arrow press: it reads a
					file from disk, and the screen itself is what decides
					the lock state now - see slotTooltip. This keeps the
					cross-check in the log honest.
				--]]
				if ITBStats and ITBStats.refresh then
					pcall(ITBStats.refresh, true)
				end
				loggedProfile = false
				loggedRoster = false
				pcall(logProfileOnce)

				-- Before the first item, so the first arrow press lands on it
				-- rather than skipping past it.

				S.focus = 0
				modApi:scheduleHook(400, function()
					if S.active then
						local coins = coinText()
						ITBSpeech.say("Squad selection. "
							.. (coins and ("You have " .. coins .. ". ") or "")
							.. "Arrows move through the squads, "
							.. "the page buttons and Close. Each squad's details are read "
							.. "as you reach it. Enter selects.", false)
					end
				end)
			end
			S.wasActive = S.active
		end)
	end)

	sdlext.addPreKeyDownHook(function(keycode)
		if not S.active then return false end

		if keycode == SDLKeycodes.ARROW_UP or keycode == SDLKeycodes.ARROW_LEFT then
			pcall(ITBSquadSelect.move, -1)   return true
		elseif keycode == SDLKeycodes.ARROW_DOWN or keycode == SDLKeycodes.ARROW_RIGHT then
			pcall(ITBSquadSelect.move, 1)    return true
		elseif keycode == SDLKeycodes.HOME then
			S.focus = 0
			pcall(ITBSquadSelect.move, 1)        return true
		elseif keycode == SDLKeycodes.END then
			S.focus = 0
			pcall(ITBSquadSelect.move, -1)       return true
		elseif keycode == SDLKeycodes.RETURN or keycode == SDLKeycodes.RETURN2 then
			pcall(ITBSquadSelect.activate)   return true
		elseif keycode == SDLKeycodes.c then
			-- 2.10.41: the coins, by whatever route can actually answer.
			pcall(ITBSquadSelect.readCoins)  return true
		elseif keycode == SDLKeycodes.l then
			-- 2.10.42: the artwork listing, for a log rather than for play.
			pcall(ITBSquadSelect.dumpCoinArt) return true
		end
		return false
	end)

	LOG("ITB SquadSelect: installed")
end

-- 2.17.0: what screenbuffers.lua reviews on this screen.
ITBSquadSelect.review = {
	items = items,
	-- Names only. Whether a squad is locked is what the game draws on it;
	-- the loader's Profile has been wrong about it (see slotTooltip).
	words = function(it, i)
		if it.kind ~= "slot" then return it.name end
		local e = rosterEntry(i, page())
		return e ~= nil and e.name ~= nil and (it.name .. ", " .. e.name)
			or it.name
	end,
	-- modApi's own lookup, which only reads. getStartingSquad does not.
	mechs = function(it, i)
		if it == nil or it.kind ~= "slot" or modApi.squadIndices == nil then
			return {}
		end
		local e = rosterEntry(i, page())
		local choice = e ~= nil and rawget(_G, e.key) or nil
		if type(choice) ~= "number" then return {} end
		return modApi:getSquadForChoice(choice).mechs
	end,
}

return ITBSquadSelect
