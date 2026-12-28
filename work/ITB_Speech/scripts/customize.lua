--[[
	ITB Speech - the Customize Squad screen.

	2.13.5: WHAT IS IN EVERY SLOT, FROM THE GAME'S OWN SQUAD LIST.

	    "custom is still not working"

	Up to 2.13.4 this module knew nothing about the contents of the
	screen. It hovered a slot, waited half a second, and read back
	whatever text appeared. That is why every slot sounded the same and
	why a slot the game drew nothing for was called "nothing here".

	The screen's contents are not a mystery any more. The game builds
	this grid from its own squad list, and that list is a Lua function
	the mod can call: getStartingSquad(choice). The Mod Loader replaces
	it (altered/squad.lua) so that it returns whatever squad the player
	has arranged into that position, modded squads included, which is
	exactly what the screen shows. Each mech's class is its own
	Class field in pawns.lua.

	So a tab holds one entry per squad that owns a mech of that class,
	in squad order. That is not a theory: it predicts two of his logs
	exactly.

	The Prime tab, from his 20:13 log:

	    Mech 1 ... Rift Walkers ... Combat Mech     squad 1, PunchMech
	    Mech 2 ... Zenith Guard ... Laser Mech      squad 3, LaserMech
	    Mech 3 ... Blitzkrieg ... Lightning Mech    squad 4, ElectricMech
	    Mech 4 ... Steel Judoka                     squad 5, JudoMech

	Squad 2 is Rusting Hulks, and it is missing from that list because
	it has no Prime mech at all: JetMech is a Brute. The game skipped
	it and so does this.

	The Ranged tab, from his 17:23 log:

	    Mech 2 ... Rusting Hulks ... Rocket Mech    squad 2, RocketMech
	    Mech 3 ... Blitzkrieg ... Boulder Mech      squad 4, RockartMech
	    Mech 5 ... Flame Behemoths ... Meteor Mech  squad 6, IgniteMech

	Ranged, in squad order, is Artillery, Rocket, Boulder, Siege,
	Meteor - which puts Rocket at 2, Boulder at 3 and Meteor at 5. Every
	one lands.

	So each slot is named before it is touched, out of the game's own
	data, and the hover is only there to add what the game says about it.

	2.13.6: THE TOOLTIP WAS NEVER THE ANSWER.

	The "Unlock the Squad X to use this Mech" line is drawn for every
	slot, available or not. His 18:37 log and the screenshot taken from
	the same screen prove it: Combat Mech produced that line while
	sitting in his squad with a green frame and an x1 badge on it. The
	game formats the refusal for each slot and only shows it when it
	applies; the mod, reading text through GetText, sees it either way.

	So two things were wrong at once. Every available mech was called
	locked, and every press on one was reported as refused - while the
	game was quietly doing as it was told. He pressed Combat Mech at
	18:37:43 and Flame Mech at 18:38:04 and both went in.

	What IS true comes from two places, and neither is the tooltip.

	WHETHER A MECH CAN BE USED: Profile.squads, the game's own unlock
	record, the array the Mod Loader reads at achievements_squads.lua:665.
	Against his screenshot it is right nine times out of nine on the
	Prime tab: Rift Walkers, Zenith Guard, Blitzkrieg and Flame Behemoths
	true and drawn in colour; Steel Judoka, Frozen Titans, Hazardous
	Mechs, Heat Sinkers and Cataclysm false and drawn as black
	silhouettes.

	WHETHER A MECH IS IN THE SQUAD: the green frame the game draws round
	it, read off the screen through the companion's colour command. The
	frame's left edge sits 82 pixels left of the slot's centre, and in
	his screenshot the two chosen slots read 100,225,100 there while all
	seven others read 47,60,79. Green against not-green, with no room
	for argument.

	GEOMETRY. Unchanged, and now confirmed from the game's own Lua. The
	positions were measured from his screenshot in 1920 by 1080:

	    columns  centres 438, 640, 843, 1045, 1248, 1450
	    rows     259 and 453
	    tabs     400, 741, 1105, 1492 at y 660

	The panel edges fell at x 232 and 1690. The game's own box for this
	window is Boxes.hangar_select_big_custom, 975 wide, centred - and
	with ScreenSizeX() at his 1280 that is x 229 to 1691. Both edges to
	within three pixels, so the screenshot and the game agree.
--]]

ITBCustomize = {}
local C = ITBCustomize

C.active = false
C.focus  = 0
C.class  = "Prime"

--[[ What the frames said, per tab. Never nil: a read can land before
     the screen has been opened in this session. --]]
C.chosenByTab = {}
C.stateByTab  = {}

local COLS = { -522, -320, -117, 85, 288, 490 }   -- from centre, 1920 wide
local ROWS = { -281, -87 }                        -- from centre, 1080 tall
local TABS = {
	{ "Prime",   -560 },
	{ "Brute",   -219 },
	{ "Ranged",   145 },
	{ "Science",  532 },
}
local TAB_Y   = 120

--[[
	2.13.8: CONFIRM WAS NEVER AT (520,303). THAT IS A MECH IN HIS SQUAD.

	Three sessions ended the same way: three mechs chosen, Confirm
	pressed, "You must select 3 Mechs to Continue". The squad was being
	built correctly every time and the Confirm press was taking a mech
	back out of it.

	Under the window the game keeps the squad as three picture slots, at
	x 1337, 1480 and 1623 with their centres at y 835. (520,303) is
	(1480,843) on his screen - the middle one. A click there removes that
	mech, which is why:

	  14 Nov, picked Combat, Lightning, Flame, pressed Confirm, and the
	  screenshot forty seconds later shows Combat and Flame. Lightning
	  was second in the squad.

	  15 Nov 22:08, picked Combat, Pulse, Boulder, pressed Confirm, and
	  the Ranged tab still had Boulder green afterwards. Pulse was
	  second.

	  15 Nov 22:28, picked Combat, Jet, Swap, pressed Confirm, and the
	  Science tab still had Swap green afterwards. Jet was second.

	Every time: the middle mech of the three, gone, and the game drawing
	its "3 Mechs" line again because the squad had just dropped to two.

	The real button is the 300 by 60 box at x 1203 to 1500 under the
	class tabs - 200 by 40 in the game's own units, which is exactly
	Boxes.hangar_confirm_button. Its centre is (1351,715), and that is
	(391,175) from the middle of the screen.
--]]
--[[
	2.13.13: AND IT IS NOT THERE EITHER. HE MEASURED IT.

	(391,175) is (1351,715) on his screen, and 2.13.11 proved what that
	does, in its own log line:

	    19:34:33  Confirm closed the screen with 3 mech(es) chosen;
	              the hangar now holds 0:

	It shut the window and threw the squad away. He then found the real
	button with the JAWS cursor and it worked first time at (1086,846).

	That lands in what I had taken for the "You must select 3 Mechs to
	Continue" message box, x 957 to 1253 and y 793 to 893 in his
	screenshot, centre (1105,843). It is not a message box. It is the
	Confirm button, and that sentence is what the game writes on it
	while the squad is short - which is why CONFIRM and the 3 Mechs line
	both turn up in the same burst of screen text.

	His point, not a middle I worked out from mine: (1086,846) is
	(126,306) from the centre of a 1920 by 1080 screen.

	Proof it is right, from the same log: he confirmed by hand at 19:35
	and the hangar came back holding Pulse Mech, Defense Mech and Swap
	Mech, and Start worked.
--]]
local CONFIRM = { 126, 306 }

--[[
	The three picture slots that hold the squad itself, the only place
	that knows the whole of it: a mech chosen on the Prime tab is still
	there while the Science tab is showing. A slot with a mech in it has
	something drawn on it, and an empty one is flat: in his screenshot
	the two filled slots spread 109 and 376 between their average and
	their strongest pixel, and the empty one spread exactly 0.
--]]
local SQUAD = { { 377, 295 }, { 520, 295 }, { 663, 295 } }
local SQUAD_SPREAD = 40

--[[ From a slot's centre to the left edge of its frame. His screenshot
     puts slot one's frame at x 355 to 520 with its centre at 437. --]]
local FRAME_DX = -82

--[[
	How green a frame has to be to count as chosen.

	2.13.6 asked whether green beat the average of red and blue, which
	the game's hover highlight also does, and his 22:08 log is full of it:

	    22:08:48  1=5D6038/FFFF64   the slot he had just pressed
	    22:09:21  3=2B5435/64E164   a slot with the cursor elsewhere

	FFFF64 is 255,255,100 - yellow, the colour the game paints a frame
	the pointer is resting on. 64E164 is 100,225,100, the green of a mech
	that is in the squad. Against the average of red and blue the yellow
	scores 77 and sailed past a threshold of 40, so every press came back
	"In your squad" whether the game had taken it or not.

	Green has to beat red AND blue, which yellow never does: 125 for the
	green frame, 0 for the yellow one.
--]]
local GREEN_ENOUGH = 60

--[[
	Somewhere inside the window with nothing on it, for the pointer to
	wait while the screen is read.

	The highlight is not the only thing the pointer does to the picture.
	After the press at 22:08:46 the two slots to the right of it read
	0D0F17 and 495C79 instead of the 2F3C4F every other slot had: the
	game draws the mech's tooltip beside the cursor and it lands on top
	of them. The same three-slot smear sits in the 22:09:18 read.

	So the pointer is moved out of the grid before the colours are asked
	for, and put back afterwards. This is the panel's empty top left,
	above the first row of frames and left of the first column.
--]]
local PARK = { -690, -360 }

--[[ The squad choices the game puts on its two selection pages, in that
     order: achievements_squads.lua lists them as 0 to 7, then 11 to 15,
     with 10 for the secret squad. --]]
local CHOICES = { 0, 1, 2, 3, 4, 5, 6, 7, 10, 11, 12, 13, 14, 15 }

local function windowVisible()
	return ITBScreenText ~= nil
		and ITBScreenText.visible("Customize_Instructions")
end

--[[
	Through the one conversion every other screen uses.

	2.13.22: this had its own copy of the arithmetic - a fraction of the
	render height below 1032 pixels, the raw offsets above it - and both
	halves were wrong for anyone whose Windows scaling is not his 150 per
	cent. The game lays its interface out at fixed pixel offsets from the
	screen centre (scripts/images.lua, 55 uses of the screen size and not
	one proportional term), so there is one rule, it lives in shotPoint,
	and this screen no longer keeps a second opinion.
--]]
local function pointFor(dx, dy)
	local x, y = ITBSpeech.shotPoint(960 + dx, 540 + dy)
	return math.floor(x + 0.5), math.floor(y + 0.5)
end

local function textOf(id)
	if type(id) ~= "string" or id == "" then return nil end
	if ITBBoard ~= nil and ITBBoard.typeName ~= nil then
		local ok, v = pcall(ITBBoard.typeName, id)
		if ok and type(v) == "string" and v ~= "" then return v end
	end
	local ok, v = pcall(function() return GetText(id) end)
	if ok and type(v) == "string" and v ~= "" and v ~= id then return v end
	return nil
end

local function mechClass(id)
	local t = rawget(_G, tostring(id))
	if type(t) ~= "table" then return nil end
	if type(t.Class) == "string" then return t.Class end
	return nil
end

--[[
	One squad, as the game itself would hand it to the hangar.

	Two shapes come back. Vanilla squad.lua fills a flat list with gaps,
	ret[1] the name and the mechs at 3, 6 and 9. The Mod Loader's
	replacement returns them packed, { name, mech, mech, mech }. Both are
	read, because which one answers depends on whether the Mod Loader's
	squad arrangement loaded.
--]]
local function squadFor(choice)
	local fn = rawget(_G, "getStartingSquad")
	if type(fn) ~= "function" then return nil, "no getStartingSquad" end

	local ok, flat = pcall(fn, choice)
	if not ok then return nil, tostring(flat) end
	if type(flat) ~= "table" then return nil, "returned " .. type(flat) end

	local raw
	if type(flat[2]) == "string" then
		raw = { flat[2], flat[3], flat[4] }
	else
		raw = { flat[3], flat[6], flat[9] }
	end

	local out = { choice = choice, nameId = flat[1], mechs = {} }
	for _, m in ipairs(raw) do
		if type(m) == "string" and m ~= "" then
			out.mechs[#out.mechs + 1] = m
		end
	end
	if #out.mechs == 0 then return nil, "no mechs" end
	return out
end

local function squadWord(e)
	if e == nil or type(e.nameId) ~= "string" then return nil end
	local key = e.nameId:gsub("^Squad_", "")
	return textOf("TipTitle_" .. key) or textOf(e.nameId) or e.nameId
end

--[[
	What the game's own record says about a squad. Profile.squads is the
	array the Mod Loader reads to decide whether to draw a squad's
	medals, and modApi:squadChoice2Index turns a choice into its index.
	nil means the record could not be read, which is not the same as
	locked.
--]]
local function unlockedFlag(choice)
	local prof = rawget(_G, "Profile")
	if type(prof) ~= "table" or type(prof.squads) ~= "table" then
		return nil
	end

	local idx
	if type(modApi) == "table"
		and type(modApi.squadChoice2Index) == "function" then
		local ok, v = pcall(modApi.squadChoice2Index, modApi, choice)
		if ok and type(v) == "number" and v > 0 then idx = v end
	end
	if idx == nil then
		if choice >= 10 then idx = choice - 1 else idx = choice + 1 end
	end

	local v = prof.squads[idx]
	if v == nil then return nil end
	return (v and true or false), idx
end

--[[ One tab's slots: every squad that owns a mech of this class, in the
     order the game lists the squads. --]]
local function classList(class)
	if C.lists == nil then C.lists = {} end
	if C.lists[class] ~= nil then return C.lists[class] end

	local out = {}
	for _, choice in ipairs(CHOICES) do
		local e = squadFor(choice)
		if e ~= nil then
			for _, m in ipairs(e.mechs) do
				if mechClass(m) == class then
					local open = unlockedFlag(choice)
					out[#out + 1] = {
						mech      = m,
						mechWord  = textOf(m) or m,
						squadWord = squadWord(e) or "an unnamed squad",
						choice    = choice,
						unlocked  = open,
					}
				end
			end
		end
	end

	C.lists[class] = out
	return out
end
ITBCustomize.classListForTest = classList

--[[
	WHICH MECHS ARE IN THE SQUAD, READ OFF THE SCREEN.

	The game draws a green frame round a chosen mech and nothing tells
	the Lua side about it - not Profile.last_custom, which stayed empty
	through all six of his presses, and not the tooltip, which says the
	same thing whatever the slot holds.

	So the frame itself is read, through the colour command the teleport
	pads already use. One call covers the whole tab.
--]]
local function greenness(rgb)
	if type(rgb) ~= "table" or #rgb < 3 then return -999 end
	return rgb[2] - math.max(rgb[1], rgb[3])
end
ITBCustomize.greennessForTest = greenness

local function framePoints(n)
	local pts = {}
	for i = 1, n do
		local r = math.floor((i - 1) / #COLS) + 1
		local c = i - (r - 1) * #COLS
		if ROWS[r] ~= nil and COLS[c] ~= nil then
			pts[#pts + 1] = { 960 + COLS[c] + FRAME_DX, 540 + ROWS[r] }
		end
	end
	return pts
end
ITBCustomize.framePointsForTest = framePoints

--[[ How far a slot's strongest pixel is from its average. Flat means
     nothing is drawn there. --]]
local function spread(c)
	if type(c) ~= "table" or type(c.avg) ~= "table"
		or type(c.peak) ~= "table" then return 0 end
	local d = 0
	for i = 1, 3 do
		d = d + math.abs((c.avg[i] or 0) - (c.peak[i] or 0))
	end
	return d
end
ITBCustomize.spreadForTest = spread

--[[ Where the pointer should be while the screen is being read, and
     where it goes back to afterwards. --]]
local function parkPointer()
	local x, y = pointFor(PARK[1], PARK[2])
	pcall(ITBSpeech.hover, x, y)
end

local function unparkPointer()
	local list = ITBCustomize.items()
	local it = list[C.focus]
	if it == nil then return end
	local x, y = pointFor(it.dx, it.dy)
	pcall(ITBSpeech.hover, x, y)
end

--[[ onDone(chosen, count) with chosen[slot] = true or false, or
     onDone(nil) when the screen could not be read. The pointer is moved
     out of the way first, because where it rests changes what the grid
     looks like in three places at once. --]]
function ITBCustomize.readChosen(onDone)
	local list = classList(C.class)
	local n = math.min(#list, #COLS * #ROWS)
	local pts = framePoints(n)

	if #pts == 0 or ITBSpeech == nil or ITBSpeech.readColours == nil then
		LOG("ITB Customize: the frame colours cannot be read on this build")
		pcall(onDone, nil)
		return
	end

	--[[ The squad's own three slots go on the end of the same question,
	     so one look at the screen answers both what this tab holds and
	     what the whole squad holds. --]]
	local frames = #pts
	for _, p in ipairs(SQUAD) do
		pts[#pts + 1] = { 960 + p[1], 540 + p[2] }
	end

	parkPointer()
	modApi:scheduleHook(350, function()
		pcall(ITBCustomize.readFrames, pts, frames, onDone)
	end)
end

--[[
	Is the pointer still sitting on one of the frames?

	It has to be out of the grid before the colours are taken, and the
	park is a separate instruction to the companion, which can run them
	back to back when it is busy. His 08:38:52 read came 48 milliseconds
	after the park and still had the pointer's yellow on slot one -
	255,255,100 - which the mod then read as the mech having left the
	squad. A read with that yellow in it is not a reading of anything.
--]]
local function pointerInTheWay(cols, frames)
	for i = 1, frames do
		local c = cols[i]
		if type(c) == "table" and type(c.peak) == "table" then
			local r, g, b = c.peak[1] or 0, c.peak[2] or 0, c.peak[3] or 0
			if r > 150 and g > 150 and r - b > 80 then return i end
		end
	end
	return nil
end
ITBCustomize.pointerInTheWayForTest = pointerInTheWay

function ITBCustomize.readFrames(pts, frames, onDone)
	local class = C.class
	ITBSpeech.readColours(pts, function(cols)
		pcall(unparkPointer)

		--[[
			2.13.9: A SCREEN THAT HAS GONE IS NOT A SCREEN THAT CHANGED.

			Confirm closes the window, and the colour read already in
			flight comes back holding the hangar behind it. 2.13.8 read
			that as the squad emptying and told him the game had dropped
			a mech:

			    08:40:18  press Confirm this squad
			    08:40:18  ITB Customize: closed
			    08:40:19  the squad went from 3 to 0
			    08:40:19  the Science tab LOST Swap Mech

			His squad was fine. The window was simply not there any more.
		--]]
		if not C.active then
			LOGF("ITB Customize: the screen closed before the colours "
				.. "came back, so they are of the hangar and are dropped")
			pcall(onDone, nil)
			return
		end

		if type(cols) == "table" then
			local at = pointerInTheWay(cols, frames)
			if at ~= nil then
				LOGF("ITB Customize: the pointer was still on slot %d "
					.. "when the colours were taken, so they say nothing "
					.. "about the squad", at)
				if not C.rereading then
					C.rereading = true
					modApi:scheduleHook(500, function()
						C.rereading = false
						pcall(ITBCustomize.readChosen, onDone)
					end)
					return
				end
				C.rereading = false
				pcall(onDone, nil)
				return
			end
		end
		if cols == nil then
			LOGF("ITB Customize: no answer about the frames on the %s tab",
				class)
			pcall(onDone, nil)
			return
		end

		local chosen, count, bits = {}, 0, {}
		for i = 1, frames do
			local c = cols[i]
			if type(c) == "table" then
				local g = math.max(greenness(c.peak), greenness(c.avg))
				local inSquad = g > GREEN_ENOUGH
				chosen[i] = inSquad
				if inSquad then count = count + 1 end
				bits[#bits + 1] = string.format("%d%s(%d)", i,
					inSquad and "=in" or "=out", math.floor(g))
			end
		end

		--[[ And the squad itself, which does not care which tab is
		     showing. --]]
		local held, hbits = 0, {}
		local known = true
		for i = 1, #SQUAD do
			local c = cols[frames + i]
			if type(c) ~= "table" then
				known = false
			else
				local d = spread(c)
				if d > SQUAD_SPREAD then held = held + 1 end
				hbits[#hbits + 1] = string.format("%d%s(%d)", i,
					d > SQUAD_SPREAD and "=full" or "=empty", d)
			end
		end
		if known then
			local before = C.squadCount
			C.squadCount = held
			LOGF("ITB Customize: the squad holds %d of 3: %s", held,
				table.concat(hbits, " "))
			if before ~= nil and held < before then
				LOGF("ITB Customize: the squad went from %d to %d",
					before, held)
			end
		end

		--[[
			A mech that was in the squad and is not any more, with
			nothing pressed on it.

			His 22:08 log puts one mech on each of three tabs and then
			gets "You must select 3 Mechs to Continue" from the Confirm
			button, with only the last of the three still framed in
			green. Either two presses never landed or the game empties
			the squad when the tab changes, and the mod could not tell
			which because it only ever read the tab it was on, with the
			pointer sitting on the slot. Now it remembers each tab and
			says so when something it had seen goes missing.
		--]]
		local had = C.stateByTab[class]
		if had ~= nil then
			local lost = {}
			local mechs = classList(class)
			for i, was in pairs(had) do
				if was == true and chosen[i] ~= true
					and C.pressedAt ~= i then
					local e = mechs[i]
					lost[#lost + 1] = (e and e.mechWord) or ("slot " .. i)
				end
			end
			if #lost > 0 then
				LOGF("ITB Customize: the %s tab LOST %s with nothing "
					.. "pressed on it", class, table.concat(lost, ", "))
				ITBSpeech.say(string.format(
					"The game dropped %s from the squad.",
					table.concat(lost, " and ")), false)
			end
		end
		C.stateByTab[class] = chosen

		if class == C.class then
			C.chosen = chosen
			C.chosenOnTab = count
			C.chosenByTab[class] = count
		end
		LOGF("ITB Customize: frames on the %s tab - %d chosen: %s",
			class, count, table.concat(bits, " "))
		pcall(onDone, chosen, count)
	end)
end

--[[ The whole squad, when every tab has been looked at. A tab that has
     never been read is not counted as a zero. --]]
function ITBCustomize.totalChosen()
	local total = 0
	for _, t in ipairs(TABS) do
		local n = C.chosenByTab[t[1]]
		if n == nil then return nil end
		total = total + n
	end
	return total
end

function ITBCustomize.items()
	local list = {}
	for _, t in ipairs(TABS) do
		list[#list + 1] = { kind = "tab", label = t[1] .. " class",
			class = t[1], dx = t[2], dy = TAB_Y }
	end

	local mechs = classList(C.class)
	for r, dy in ipairs(ROWS) do
		for c, dx in ipairs(COLS) do
			local n = (r - 1) * #COLS + c
			local e = mechs[n]
			local label
			if e ~= nil then
				label = e.mechWord .. ", " .. e.squadWord
			else
				label = string.format("Mech %d, empty", n)
			end
			list[#list + 1] = { kind = "slot", row = r, col = c, index = n,
				entry = e, label = label, dx = dx, dy = dy }
		end
	end

	list[#list + 1] = { kind = "confirm", label = "Confirm this squad",
		dx = CONFIRM[1], dy = CONFIRM[2] }
	return list
end

--[[ Everything the game is drawing that this module did not put there. --]]
local function snapshot()
	local out = {}
	if ITBScreenText ~= nil and type(ITBScreenText.prev) == "table" then
		for id, e in pairs(ITBScreenText.prev) do
			if type(e) == "table" then out[id] = e.text end
		end
	end
	return out
end

--[[
	Which tab is really open.

	The mod cannot see which tab the game has selected, so it assumes
	Prime until told otherwise. The tooltip tells it: if the mech the
	game named at slot N is the mech another class has at slot N, that
	class is the tab that is open. One hover corrects it for good.
--]]
local function tabFromReading(index, said)
	if type(said) ~= "string" or said == "" then return nil end
	local low = said:lower()
	for _, t in ipairs(TABS) do
		local list = classList(t[1])
		local e = list[index]
		if e ~= nil and low:find(e.mechWord:lower(), 1, true) then
			return t[1]
		end
	end
	return nil
end

local function readAfterHover(it, before, mine)
	if C.focus ~= mine or not C.active then return end

	local fresh = {}
	if ITBScreenText ~= nil and type(ITBScreenText.prev) == "table" then
		for id, e in pairs(ITBScreenText.prev) do
			if type(e) == "table" and type(e.text) == "string"
				and e.text ~= "" and e.text ~= id
				and before[id] ~= e.text then
				fresh[#fresh + 1] = { text = e.text,
					order = tonumber(e.order) or 0 }
			end
		end
	end
	table.sort(fresh, function(a, b) return a.order < b.order end)

	local parts = {}
	for _, e in ipairs(fresh) do parts[#parts + 1] = e.text end
	local joined = table.concat(parts, ". ")
	local low = joined:lower()

	--[[ The tab, corrected from what the game just named. --]]
	if it.kind == "slot" and it.index ~= nil then
		local tab = tabFromReading(it.index, joined)
		if tab ~= nil and tab ~= C.class then
			LOGF("ITB Customize: the open tab is %s, not %s - the game "
				.. "named %s at slot %d", tab, C.class, joined, it.index)
			C.class = tab
		end
	end

	--[[
		2.13.6: THE UNLOCK LINE IS NOT EVIDENCE OF ANYTHING.

		    18:37:39  Combat Mech ... Locked Mech. Unlock the Squad
		              "Rift Walkers" to use this Mech. Combat Mech

		Combat Mech was in his squad at that moment, green-framed, with
		an x1 on it. The game formats that line for every slot and shows
		it only where it applies, and reading text through GetText sees
		it either way. So it is dropped, and whether a mech can be used
		comes from Profile.squads, which matched his screenshot on all
		nine Prime slots.
	--]]
	local e = it.entry
	local keep = {}
	for _, p in ipairs(parts) do
		local pl = p:lower()
		local known = false
		if pl:find("unlock the squad", 1, true)
			or pl:find("locked mech", 1, true) then
			known = true
		elseif e ~= nil and (pl == e.mechWord:lower()
			or pl == e.squadWord:lower()) then
			known = true
		end
		if not known then keep[#keep + 1] = p end
	end

	local words = {}
	for _, p in ipairs(keep) do words[#words + 1] = p end

	LOGF("ITB Customize: %s at (%d,%d) - the game drew [%s], said [%s]",
		it.label, it.px or -1, it.py or -1, joined,
		table.concat(words, ". "))

	if #words > 0 then
		ITBSpeech.say(table.concat(words, ". "), false)
	end
end

--[[ So the suite can drive the real reading. Declared after the local
     it calls, not before it. --]]
ITBCustomize.readAfterHoverForTest = function(it, before, mine)
	return readAfterHover(it, before, mine)
end

local function focusItem()
	local list = ITBCustomize.items()
	if C.focus < 1 then C.focus = 1 end
	if C.focus > #list then C.focus = #list end
	local it = list[C.focus]

	--[[ The name, then the two things he asked for: can I take this one,
	     and is it already in my squad. Both are known before the cursor
	     gets there, so neither waits on the game to draw a tooltip. --]]
	local tail = ""
	local e = it.entry
	if e ~= nil then
		if e.unlocked == false then
			tail = ". Locked"
		elseif C.chosen ~= nil and C.chosen[it.index] == true then
			tail = ". In your squad"
		end
	elseif it.kind == "confirm" and C.squadCount ~= nil then
		--[[ How the squad stands, said at the button that needs it. --]]
		tail = ". " .. ITBCustomize.tabSummary()
	end

	ITBSpeech.sayf("%d of %d. %s%s", C.focus, #list, it.label, tail)

	local before = snapshot()
	if ITBScreenText and ITBScreenText.hush then
		ITBScreenText.hush(1.2)
	end

	local x, y = pointFor(it.dx, it.dy)
	it.px, it.py = x, y
	pcall(ITBSpeech.hover, x, y)

	local mine = C.focus
	modApi:scheduleHook(500, function()
		pcall(readAfterHover, it, before, mine)
	end)
end

function ITBCustomize.move(step)
	local list = ITBCustomize.items()
	C.focus = C.focus + step
	if C.focus < 1 then C.focus = #list end
	if C.focus > #list then C.focus = 1 end
	focusItem()
end

--[[
	Enter adds, and the remove key takes back out. Which button does what
	is the game's own instruction, drawn across the top of the screen:
	"Left-click to add a Mech, Right-click to remove a Mech".
--]]
function ITBCustomize.press(rightButton)
	local list = ITBCustomize.items()
	local it = list[C.focus]
	if it == nil then return end

	local x, y = pointFor(it.dx, it.dy)
	LOGF("ITB Customize: %s %s at render (%d,%d)",
		rightButton and "right click" or "press", it.label, x, y)

	if rightButton then
		if ITBSpeech.rightClick == nil then
			ITBSpeech.say("This build cannot right click.", false)
			return
		end
		pcall(ITBSpeech.rightClick, x, y)
	else
		pcall(ITBSpeech.click, x, y)
	end

	--[[ A tab press changes which mechs the slots hold, so the list is
	     rebuilt, the stop names change with it, and the frames are read
	     again because they belong to different mechs now. --]]
	if it.kind == "tab" and it.class ~= nil then
		C.class = it.class
		C.chosen = nil
		local n = #classList(it.class)
		LOGF("ITB Customize: tab %s pressed, %d mech(es) in it",
			it.class, n)
		ITBSpeech.say(string.format("%s tab. %d mechs.", it.class, n),
			false)
		modApi:scheduleHook(600, function()
			pcall(ITBCustomize.readChosen, function(chosen, count)
				if chosen == nil or C.class ~= it.class then return end
				ITBSpeech.say(ITBCustomize.tabSummary(), false)
			end)
		end)
		return
	end

	--[[
		2.13.6: WHAT THE PRESS DID, READ OFF THE SCREEN.

		2.13.4 and 2.13.5 answered a press out of the tooltip, and the
		tooltip says "Unlock the Squad" over every slot. So both told him
		"Locked. Not added" about presses the game had carried out: his
		18:37:43 press put Combat Mech in the squad and his 18:38:04 press
		put Flame Mech in, and the screenshot taken forty seconds later
		shows both of them framed in green.

		The frame is the answer. It is read before the click and again
		after it, and the two are compared, so "added" means the game
		added it and "no change" means the game did nothing.
	--]]
	local was = C.chosen
	local before = snapshot()
	local mine = C.focus

	--[[ The slot the press was aimed at, so that a change there is not
	     mistaken for the game dropping a mech on its own. --]]
	C.pressedAt = it.index

	--[[
		Confirm, when the game takes it, closes the window. That is the
		whole answer to the press and it needs saying, because the next
		thing he does is press Start.
	--]]
	if it.kind == "confirm" then
		local held = C.squadCount
		modApi:scheduleHook(900, function()
			pcall(function()
				if C.active then return end

				--[[
					2.13.11: AND WHETHER THE HANGAR TOOK IT.

					His 09:21 log confirmed a full squad - Combat, Laser
					and Lightning, all three slots read full - and the
					hangar it dropped him into had no mechs in it, so
					Start did nothing twice and he had no way of knowing
					why. The Mod Loader's own list of the hangar's mechs
					answers that in one line.
				--]]
				local got, names
				if ITBHangar ~= nil and ITBHangar.heldMechs ~= nil then
					got, names = ITBHangar.heldMechs()
				end

				LOGF("ITB Customize: Confirm closed the screen with %s "
					.. "mech(es) chosen; the hangar now holds %s: %s",
					tostring(held), tostring(got),
					names and table.concat(names, ", ") or "-")

				if got ~= nil and got < 3 then
					ITBSpeech.say(string.format(
						"Back in the hangar, but it is holding %s, not "
						.. "three. The game did not take this squad, so "
						.. "Start will do nothing until it does.",
						got == 0 and "no mechs"
							or (got .. " mech" .. (got == 1 and "" or "s"))),
						false)
				else
					ITBSpeech.say("Squad confirmed. Back in the hangar.",
						false)
				end
			end)
		end)
	end

	modApi:scheduleHook(600, function()
		pcall(ITBCustomize.readChosen, function(chosen, count)
			pcall(function()
				if not C.active then return end

				local said = {}
				local idx = it.index

				if chosen == nil then
					--[[ The screen could not be read, so nothing is
					     claimed about what the press did. --]]
					said[#said + 1] = "I could not read the screen"
				elseif idx ~= nil and it.entry ~= nil then
					local now = chosen[idx] == true

					--[[
						2.13.6 wrote this as

						    (was ~= nil) and (was[idx] == true) or nil

						which is the Lua trap: when the mech was NOT in
						the squad before, the middle term is false and
						the whole thing falls through to nil. So every
						press on an empty slot - every add there is -
						took the "I do not know what it was" branch and
						said "In your squad" instead of "added".
					--]]
					local then_ = nil
					if was ~= nil and was[idx] ~= nil then
						then_ = (was[idx] == true)
					end

					if then_ == nil then
						said[#said + 1] = now and "In your squad"
							or "Not in your squad"
					elseif now and not then_ then
						said[#said + 1] = it.entry.mechWord .. " added"
					elseif then_ and not now then
						said[#said + 1] = it.entry.mechWord .. " removed"
					elseif it.entry.unlocked == false then
						said[#said + 1] = "Locked. No change"
					else
						said[#said + 1] = "No change"
					end
					said[#said + 1] = ITBCustomize.tabSummary()
				end

				for id, e in pairs(ITBScreenText.prev or {}) do
					if type(e) == "table" and type(e.text) == "string"
						and before[id] ~= e.text and e.text ~= "" then
						said[#said + 1] = e.text
					end
				end

				if #said == 0 then said[#said + 1] = "No change" end

				C.pressedAt = nil
				pcall(ITBCustomize.logCustom, "after a press")
				LOGF("ITB Customize: after the press on %s - %s",
					it.label, table.concat(said, " / "))
				if C.focus == mine or it.kind == "confirm" then
					ITBSpeech.say(table.concat(said, ". "), false)
				end
			end)
		end)
	end)
end

--[[
	How the squad stands.

	2.13.6 said "1 in your squad on this tab" and nothing else, three
	times over, while he was putting one mech on each of three tabs. It
	was true every time and it still left him pressing Confirm on a squad
	the game would not take.

	So the tabs that have been read are added up and said, and the ones
	that have not are named rather than counted as empty.
--]]
function ITBCustomize.tabSummary()
	--[[ 2.13.8: the squad's own three slots answer this outright, so the
	     adding up of tabs below is only the fallback for a screen that
	     could not be read. --]]
	if C.squadCount ~= nil then
		if C.squadCount >= 3 then
			return "Three chosen, Confirm is ready"
		end
		return string.format("%d of three chosen, %d still to pick",
			C.squadCount, 3 - C.squadCount)
	end

	if C.chosenOnTab == nil then return "" end

	local total, unseen = 0, {}
	for _, t in ipairs(TABS) do
		local n = C.chosenByTab[t[1]]
		if n == nil then
			unseen[#unseen + 1] = t[1]
		else
			total = total + n
		end
	end

	if #unseen == 0 then
		if total >= 3 then return "Three chosen, Confirm is next" end
		return string.format("%d of three chosen, %d still to pick",
			total, 3 - total)
	end

	return string.format("%d of three so far, and I have not seen the "
		.. "%s tab", total, table.concat(unseen, " or the "))
end

--[[
	How many mechs the game has in the custom squad, or nil when it
	cannot be told. Profile.last_custom is where the game keeps it, and
	an empty one is not an answer: his 20:13 log has it empty on opening
	and empty after all six presses, so it is written somewhere this
	module cannot see until the squad is confirmed.
--]]
function ITBCustomize.chosenCount()
	local prof = rawget(_G, "Profile")
	if type(prof) ~= "table" then return nil end
	local lc = prof.last_custom
	if type(lc) ~= "table" then return nil end

	local n = 0
	for _, v in pairs(lc) do
		if v ~= nil and v ~= false and v ~= "" then n = n + 1 end
	end
	if n == 0 or n > 3 then return nil end
	return n
end

function ITBCustomize.logCustom(when)
	local prof = rawget(_G, "Profile")
	local lc = type(prof) == "table" and prof.last_custom or nil
	if type(lc) ~= "table" then
		LOGF("ITB Customize: Profile.last_custom is %s %s",
			type(lc), when)
		return
	end
	local bits = {}
	for k, v in pairs(lc) do
		bits[#bits + 1] = tostring(k) .. "=" .. tostring(v)
	end
	table.sort(bits)
	LOGF("ITB Customize: Profile.last_custom %s has %d field(s): %s",
		when, #bits, table.concat(bits, " "))
end

--[[
	Everything this module knows about the screen, written to the log on
	the way in: the game's squad list as it answers today, the class of
	every mech in it, and the game's own unlock flag beside each squad.

	This is what decides whether the refusals are real. If the list comes
	back broken, the Mod Loader's squad arrangement did not load, and
	that is a file it could not read. If the list is right and the flags
	say unlocked while the screen says locked, the screen is wrong.
--]]
function ITBCustomize.logScreen()
	local idx = (type(modApi) == "table") and modApi.squadIndices or nil
	if type(idx) == "table" then
		local n = 0
		for _ in pairs(idx) do n = n + 1 end
		local bits = {}
		for k, v in pairs(idx) do
			bits[#bits + 1] = tostring(k) .. "->" .. tostring(v)
		end
		table.sort(bits)
		LOGF("ITB Customize: modApi.squadIndices has %d entry(ies): %s",
			n, table.concat(bits, " "))
	else
		LOGF("ITB Customize: modApi.squadIndices is %s", type(idx))
	end

	for _, choice in ipairs(CHOICES) do
		local e, err = squadFor(choice)
		if e == nil then
			LOGF("ITB Customize: squad choice %d - getStartingSquad "
				.. "FAILED: %s", choice, tostring(err))
		else
			local open, at = unlockedFlag(choice)
			local bits = {}
			for _, m in ipairs(e.mechs) do
				bits[#bits + 1] = string.format("%s(%s)=%s", m,
					tostring(mechClass(m)), tostring(textOf(m)))
			end
			LOGF("ITB Customize: squad choice %d %s (%s) unlocked=%s "
				.. "at squads[%s] - %s", choice, tostring(e.nameId),
				tostring(squadWord(e)), tostring(open), tostring(at),
				table.concat(bits, " "))
		end
	end

	for _, t in ipairs(TABS) do
		local list = classList(t[1])
		local bits = {}
		for i, e in ipairs(list) do
			bits[#bits + 1] = string.format("%d=%s", i, e.mechWord)
		end
		LOGF("ITB Customize: %s tab holds %d mech(es): %s", t[1],
			#list, table.concat(bits, " "))
	end
end

function ITBCustomize.install()
	modApi.events.onFrameDrawStart:subscribe(function()
		pcall(function()
			local open = windowVisible()
			if open ~= C.active then
				C.active = open
				C.focus = 0
				if open then
					C.lists = nil
					C.class = "Prime"
					C.chosen = nil
					C.chosenOnTab = nil
					C.chosenByTab = {}
					C.stateByTab = {}
					C.pressedAt = nil
					C.squadCount = nil
					if ITBScreenText and ITBScreenText.hush then
						ITBScreenText.hush(2.5)
					end
					pcall(ITBCustomize.logScreen)
					pcall(ITBCustomize.logCustom, "on opening")

					local mechs = classList(C.class)
					local free = 0
					for _, e in ipairs(mechs) do
						if e.unlocked ~= false then free = free + 1 end
					end
					LOGF("ITB Customize: opened, %d stop(s), Prime tab "
						.. "holds %d, %d of them yours", #ITBCustomize.items(),
						#mechs, free)
					ITBSpeech.say(string.format(
						"Customize Squad. Four class tabs, twelve mech "
						.. "slots and Confirm. Showing the Prime tab, "
						.. "%d mechs, %d of them yours. Arrows move. Enter "
						.. "adds the mech under the cursor, Delete takes it "
						.. "back out. You need three. Escape goes back.",
						#mechs, free), false)

					--[[ And which of them are already in the squad, read
					     off the screen rather than guessed at. --]]
					modApi:scheduleHook(700, function()
						pcall(ITBCustomize.readChosen, function(chosen)
							if chosen == nil or not C.active then return end
							local s = ITBCustomize.tabSummary()
							if s ~= "" then ITBSpeech.say(s, false) end
						end)
					end)
				else
					LOG("ITB Customize: closed")
				end
			end
		end)
	end)

	sdlext.addPreKeyDownHook(function(keycode)
		if not C.active then return false end

		if keycode == SDLKeycodes.ARROW_UP or keycode == SDLKeycodes.ARROW_LEFT then
			pcall(ITBCustomize.move, -1)   return true
		elseif keycode == SDLKeycodes.ARROW_DOWN or keycode == SDLKeycodes.ARROW_RIGHT then
			pcall(ITBCustomize.move, 1)    return true
		elseif keycode == SDLKeycodes.HOME then
			C.focus = 0
			pcall(ITBCustomize.move, 1)    return true
		elseif keycode == SDLKeycodes.END then
			C.focus = 0
			pcall(ITBCustomize.move, -1)   return true
		elseif keycode == SDLKeycodes.RETURN or keycode == SDLKeycodes.RETURN2 then
			pcall(ITBCustomize.press, false)  return true
		elseif keycode == SDLKeycodes.DELETE then
			--[[ Delete only. Backspace would be the obvious second key
			     and it is the game's: his Settings.hotkeys has
			     8=RESET_TURN. --]]
			pcall(ITBCustomize.press, true)   return true
		end
		-- Escape leaves the screen; that is the game's.
		return false
	end)

	LOG("ITB Customize: installed")
end

-- 2.17.0: what screenbuffers.lua reviews on this screen.
ITBCustomize.review = {
	items = function() return ITBCustomize.items() end,
	words = function(it)
		if it.kind == "slot" and it.entry == nil then return nil end
		return it.label
	end,
	mechs = function(it)
		return it ~= nil and it.entry ~= nil and { it.entry.mech } or {}
	end,
}
