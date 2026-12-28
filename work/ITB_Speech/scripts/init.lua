-- ITB Speech 2.17.0
--
-- Speech core plus the board interface bindings.
--
-- Speech transport: PUC Lua 5.1, no FFI, so utterances are appended to a
-- text file that a PowerShell companion tails and speaks via the JAWS COM
-- interface (FreedomSci.JawsApi), falling back to SAPI. One append is
-- about 0.55 ms.
--
-- 2.11.68 IS A REBASE, AND WHERE THE REGIONS WORK CAME FROM.
--
-- 2.11.66 and 2.11.67 built a regions-screen mechanism that he could not
-- play: a sweep that hovered all eight regions on arriving at the island
-- map, so their states would be known before he moved. It was silent in
-- itself and not silent at all in effect - it made the game draw eight
-- region panels, and screentext.lua speaks every new text burst, so he
-- reached the map and was read another region's objectives unasked. 151
-- green suites saw nothing, because every one of them stubs the reader.
--
-- While that was in his hands he solved the problem himself with ChatGPT,
-- through 35 iterations, and played a whole island and two regions of the
-- next without once reloading from the main menu. This build takes that
-- work as the base - islandmap.lua, and the V19/V21 reader changes, V32 in
-- board.lua, V28 in mechwatch.lua, the non-interrupting event speech in
-- weapons.lua - and keeps the 2.11.65 fixes it predates (the pilot-power
-- reading in mechscreen.lua, the Final Mission panel in worldmap.lua, and
-- screentext's lastBurstAt, which the first of those needs).
--
-- Its approach is better than the one it replaced and the reason is worth
-- keeping: it does not try to be right on arrival. It corrects a region
-- the moment he hovers it and says the corrected name in the same breath,
-- so nothing moves the pointer and nothing speaks that he did not ask
-- for, and the order never changes. Four things were carried over from
-- 2.11.67 on top of it: the panel reading order, the bonus objectives
-- said apart from what the mission asks, the border list no longer
-- appended to every panel, and PANEL_BANNERS declared once at the top.
--
-- harness/screenreader_test.py exists because of the blind spot: it loads
-- screentext.lua for real and drives it the way the game does.
--
-- 0.7.0 removes the bookmark system. Bookmarks made the player do the work
-- of reading the screen, which is the opposite of the brief: the game's
-- state is read from Lua and presented as structured speech instead.
-- The board interface needs no mouse and no screen reading at all.
--
-- Menu ACTIONS still have no Lua entry point - verified, not assumed:
-- startNewGame() and createIncidents(corporation, island) are both engine
-- callbacks, and sdl.mouse can only read the pointer. Those will be
-- handled by self-calibrating clicks later, with the coordinates baked in
-- so the player never hunts for them.

local speechMod = {
	id = "ITB_Speech",
	name = "ITB Access Speech",
	version = "2.17.0",
	modApiVersion = "2.9.5",
	gameVersion = "1.2.93",
	description = "Screen reader speech and keyboard board interface."
}

local CHANNEL   = "mods/ITB_Speech/speech.txt"
local LAUNCHER  = "mods\\ITB_Speech\\run_hidden.vbs"

ITBSpeech = {
	seq        = 0,
	lastText   = nil,
	lastTime   = 0,
	history    = {},
	enabled    = true,
	openWindow = nil,
}

local function now() return os.clock() end

-- ------------------------------------------------------------- channel

local function writeLine(flag, payload)
	local f, err = io.open(CHANNEL, "ab")
	if not f then
		LOGF("ITB Speech: cannot open channel (%s)", tostring(err))
		return false
	end

	ITBSpeech.seq = ITBSpeech.seq + 1
	payload = tostring(payload):gsub("[\t\r\n]", " ")
	f:write(string.format("%d\t%s\t%s\n", ITBSpeech.seq, flag, payload))
	f:close()
	return true
end

function ITBSpeech.say(text, interrupt)
	if not ITBSpeech.enabled then return end
	if text == nil or text == "" then return end

	text = tostring(text)

	if text == ITBSpeech.lastText and (now() - ITBSpeech.lastTime) < 0.4 then
		return
	end

	ITBSpeech.lastText = text
	ITBSpeech.lastTime = now()

	--[[
		2.11.45: A HUNDRED, NOT FORTY.

		    "durring a mission, sometimes the ceo or my pilots will say
		     some things also I cna't repeat the message, also after the
		     turn and vek starts there attack there are some issues
		     metnioned that I can't repeat"

		Walking back to a pilot's line is only possible if the line is
		still here. A single turn of moving a mech around the board
		speaks a tile name per arrow press, so forty entries is a few
		seconds of play and the CEO's sentence is long gone by the time
		he wants it again.
	--]]
	table.insert(ITBSpeech.history, text)
	if #ITBSpeech.history > 100 then table.remove(ITBSpeech.history, 1) end
	--[[
		2.11.47: and a count that never goes down.

		Trimming the front shifts every index, so a screen that wants
		to say "only what was said since I opened" cannot hold onto a
		position in the list. This counts lines spoken for the whole
		session and is never trimmed, so the distance between two
		marks stays true however much has been thrown away.
	--]]
	ITBSpeech.histTotal = (ITBSpeech.histTotal or 0) + 1
	-- A new line ends any walk through the old ones.
	ITBSpeech.histAt = nil

	-- 2.17.0: and the Item buffer keeps it, for whatever has the focus.
	if ITBScreenBuffers ~= nil then pcall(ITBScreenBuffers.heard, text) end

	writeLine(interrupt == false and "n" or "i", text)
end

function ITBSpeech.sayf(fmt, ...)
	ITBSpeech.say(string.format(fmt, ...))
end

--[[
	Copy the tail of the companion's own log into modloader.log.

	The companion records what it computes for every click - the game
	window's size and position, the scaling, and the final screen point -
	and that is the one part of the chain the Lua side cannot see. Putting
	it into modloader.log means the usual log carries the answer.
--]]
function ITBSpeech.dumpCompanionLog(lines)
	lines = lines or 40
	local f = io.open("mods/ITB_Speech/companion.log", "r")
	if not f then
		ITBSpeech.say("No companion log found")
		LOG("ITB Speech: companion.log could not be opened")
		return
	end

	local all = {}
	for line in f:lines() do all[#all + 1] = line end
	f:close()

	local from = math.max(1, #all - lines + 1)
	LOGF("ITB Speech: ---- companion.log, last %d of %d lines ----",
		#all - from + 1, #all)
	for i = from, #all do
		LOGF("ITB Speech: companion | %s", all[i])
	end
	LOG("ITB Speech: ---- end of companion.log ----")

	ITBSpeech.sayf("Copied %d lines of the companion log into the mod loader log",
		#all - from + 1)
end

--[[
	Ask the companion to save a picture of the game window into the mod
	folder. Some screens only draw a control while the pointer rests on
	something - the Start Mission button is one - so the picture has to be
	taken at that moment, from inside the game.
--]]
function ITBSpeech.screenshot() writeLine("s", "") end

--[[
	Click wherever the mouse pointer happens to be.

	This is the way out when the mod cannot find a button: put the screen
	reader's own cursor on it and press the key. It needs no measurement
	from me and works on any screen.
--]]
function ITBSpeech.clickAtPointer()
	writeLine("p", "")
	ITBSpeech.say("Clicked at the pointer")
end

function ITBSpeech.silence()  writeLine("x", "") end
function ITBSpeech.selfTest() writeLine("t", "") end

--[[
	Ask the companion to click a point given in the game's own render
	coordinates; it rescales to the real window before clicking.

	This exists only for actions the game exposes no Lua call for -
	deployment above all. Moves and attacks go through FireWeapon instead,
	because that runs the game's own logic rather than imitating a player.
--]]
--[[
	Move the pointer to a point in render coordinates without clicking.
	Hovering makes the game draw tooltips - which it fetches through
	GetText, so the screen text module can read them.
--]]
--[[
	Drag from one point to another, both in render coordinates.

	1.74.0. For the one thing in this game a click cannot do. A weapon is
	taken off the storage shelf and put into a mech's weapon slot by
	dragging it; clicking the shelf and then clicking the slot does
	nothing whatever. The log of the session that found this shows both
	clicks arriving exactly where they were aimed -
	"click: screen(1424,532)" then "click: screen(1166,556)" - and the
	screenshot taken straight afterwards shows the weapon still on the
	shelf and the slot still empty.
--]]
function ITBSpeech.drag(x1, y1, x2, y2)
	writeLine("g", string.format("%d,%d,%d,%d,%d,%d",
		math.floor(x1 + 0.5), math.floor(y1 + 0.5),
		math.floor(x2 + 0.5), math.floor(y2 + 0.5),
		ScreenSizeX(), ScreenSizeY()))
	LOGF("ITB Speech: drag requested from render (%d,%d) to (%d,%d)",
		math.floor(x1 + 0.5), math.floor(y1 + 0.5),
		math.floor(x2 + 0.5), math.floor(y2 + 0.5))
end

--[[
	2.11.54: every pointer move is counted.

	mapprobe asks whether the GAME moves its own selection on the
	island map, and his 15:35 log could not say: every arrow press
	drew a region panel, and every one of them had "the map reader
	had the keys" beside it - so the panel was the mod's own hover
	arriving, not the game's answer. A probe that cannot tell its own
	effect from the thing it is measuring measures nothing.
--]]
function ITBSpeech.hover(x, y)
	ITBSpeech.pointerMoves = (ITBSpeech.pointerMoves or 0) + 1
	writeLine("m", string.format("%d,%d,%d,%d",
		math.floor(x + 0.5), math.floor(y + 0.5),
		ScreenSizeX(), ScreenSizeY()))
end

--[[
	A click held down for a while (2.5.0).

	The ordinary click presses for 70 ms, which works on menus, on the
	mech screen and on board tiles - and does nothing at all on the combat
	HUD's own buttons. Ctrl L measured that on 13 October with the game
	itself reporting IsUndoPossible true. This is the same click with the
	press held, for finding out whether those controls want a longer one.
--]]
function ITBSpeech.clickHold(x, y, ms)
	writeLine("h", string.format("%d,%d,%d,%d,%d",
		math.floor(x + 0.5), math.floor(y + 0.5),
		math.floor((ms or 400) + 0.5),
		ScreenSizeX(), ScreenSizeY()))
	LOGF("ITB Speech: hold click requested at render (%d,%d) for %d ms",
		math.floor(x + 0.5), math.floor(y + 0.5), math.floor((ms or 400) + 0.5))
end

--[[
	Screen positions measured on a 1920 x 1080 screenshot, placed on the
	screen the game is actually drawing.

	2.13.22: FIXED PIXELS FROM THE CENTRE, NOT A FRACTION OF THE SCREEN.

	This divided by 1920 and 1080 and multiplied by the render size, which
	is to say it assumed the game's interface is laid out as fractions of
	the window. It is not, and that assumption is why the mod missed every
	button for the players on audiogames who have Windows display scaling
	at 125 per cent rather than his 150.

	Why it looked right for two months: the measurements were taken on his
	screen, where Windows scaling is 150 per cent, so the game renders
	1280 x 721 and Windows stretches that to 1920 x 1081. A fraction of
	1080 and two thirds of a measured pixel come to the same number when
	the render happens to be 720 tall. They stop agreeing the moment it
	is not. At 125 per cent the game renders 1536 x 865, and his own log
	of 5 Dec has the Start button missing by 56 pixels:

	    13:10:49  hangar entered
	    13:10:51  pressing Start with 3 mech(es): Combat Mech, ...
	    13:10:51  click requested at render (1205,81) of 1536x865
	    13:10:52  start click ... had NO visible effect

	What the game really does, from its own layout code. Every one of the
	55 places scripts/images.lua reads the screen size is of the form
	ScreenSize/2 plus or minus a constant, and there is not one
	proportional term in the whole 1364-line file:

	    local diff = (ScreenSizeY() - 720)/2
	    Buttons["hangar_start"] = Button(Rect2D(
	        ScreenSizeX()-280-(ScreenSizeX()-1024)/2,
	        ScreenSizeY()-100 - diff, 225, 65), ...)

	which is the screen centre plus (232, 260) however big the window is.
	The Mod Loader says the same of the hangar: its getOrigin is the
	screen centre plus a constant, with no scaling anywhere
	(modui/hangar.lua 48-66).

	So a measured point is converted by taking its offset from the centre
	of the 1920 x 1080 screenshot and applying it, in render pixels, to
	the centre of the real screen. The 2/3 is the one thing that is a
	property of the screenshots rather than of the game: they were taken
	at 150 per cent scaling, where one render pixel is one and a half
	measured pixels. It is a constant on purpose - it describes the
	measurements, not the machine the mod is running on.

	The exception the game does have is the handful of things anchored to
	a corner rather than the centre, such as Location["options_menu"] =
	Point(18,8). A corner-anchored point is measured x 2/3 from that
	corner, with no centre in it. None of the mod's stops are known to be
	one; if a log ever shows one missing by the width of half the screen
	while its neighbours are right, that is what it will be.
--]]
local MEASURED_PER_RENDER = 1.5     -- the screenshots are 150 per cent

function ITBSpeech.shotPoint(sx, sy)
	return ScreenSizeX() / 2 + (sx - 960) / MEASURED_PER_RENDER,
	       ScreenSizeY() / 2 + (sy - 540) / MEASURED_PER_RENDER
end

--[[
	A WIDTH, A HEIGHT OR A STEP - NOT A PLACE.

	2.13.22 and the same day's fix for it. shotPoint used to be
	proportional, so a measured 240 wide became 240 x render/1920 and a
	step of (0,40) became a step: passing a size or a delta through a
	POINT conversion happened to work. It does not work through a
	centred one, where (0,0) is the far top left of the screen and not
	the origin of anything.

	His 13:51 log of 5 Dec shows what that did to the island map, whose
	aimAt added shotPoint(0,0) to every target as a zero offset:

	    13:51:49  Mech 1 - clicking the portrait at render (356,374)
	    13:51:51  Mech 1 - the click did not open it
	    13:51:52  Mech 1 - after the key the mech screen is still not open

	Render (356,374) is 128 right and 72 down from where that portrait
	is, which is exactly shotPoint(0,0) at 1536 x 865.

	So sizes and steps are scaled and nothing else. A place goes through
	shotPoint, a measurement of distance goes through this.
--]]
function ITBSpeech.shotSize(sw, sh)
	return (sw or 0) / MEASURED_PER_RENDER, (sh or 0) / MEASURED_PER_RENDER
end

--[[ The way back, for code that has a render point from the game and
     needs to hand it to something that speaks in measurements - the
     board's colour reads. Exactly the inverse of shotPoint, so that a
     round trip changes nothing. --]]
function ITBSpeech.measuredPoint(rx, ry)
	return 960 + (rx - ScreenSizeX() / 2) * MEASURED_PER_RENDER,
	       540 + (ry - ScreenSizeY() / 2) * MEASURED_PER_RENDER
end

--[[
	PINNED, NOT CENTRED - THE EXCEPTION THE NOTE ABOVE PREDICTED.

	    "if a log ever shows one missing by the width of half the screen
	     while its neighbours are right, that is what it will be."

	Three of them turned up in one session, and the paragraph above
	named the symptom before any of them was found.

	    "reputations is not read, cores are not read, 15% on grid
	     diffence is not read, on mech screen: health is reading 3
	     movement in stead of 3 health"

	Every number here is from his 14:28-14:33 log at render 1536 x 865
	and from the game's own layout code.

	THE TOP RESOURCE BAR is pinned to the TOP of the screen, not
	centred on it. images.lua:967

	    Boxes["top_bar"] = Rect2D(0,0,750,50)

	and the mod itself has known the y for two builds without drawing
	the conclusion: BAR_BOTTOM is 60 render pixels, and the icon route
	in readBoxNumber accepts a star or a core only while it is still
	up in that band. His own successful cores reading, on the mech
	screen, is the proof:

	    OCR: game (501,8) 100x32  ink 9-63, icon ends 28 -> '0'

	y 8, at 1536 x 865. The island map asked the centred question for
	the same bar and got

	    OCR: game (363,81) 112x32  ink -1--1 ... '' holds no figure

	81 is 8 plus (865-721)/2. The strip was blank because the bar is
	not there; it never moved. The x of that same reading was right -
	363, and the star icon's own drawn rect at this size is 369 - so
	the bar follows the screen's centre sideways and its top edge not
	at all.

	THE MECH SCREEN is pinned to the LEFT. images.lua:1033

	    local mech_loc   = 55 + (ScreenSizeY()-55)/2 - (370)/2 - 25
	    local mech_loc_x = math.min(12 + (ScreenSizeX() - 1024),45)

	mech_loc is the centre plus a constant, so the y was always right.
	mech_loc_x is 45 for every screen 1057 wide or more: the panel does
	not move sideways at all. The centred question moved it anyway, by
	(1536-1280)/2 = 128, which is how the Health stop came to be
	standing on the Move button - Buttons["upgrade_health"] is 122 wide
	and the two are 169 apart, so 128 is enough to cross from one to
	the next and not enough to fall off the row.

	WHY NONE OF IT SHOWED AT 150 PER CENT. At 1280 x 721 the centred
	answer and the pinned answer are the same number:

	    960 / 1.5 = 640 = 1280 / 2        540 / 1.5 = 360 = 721 / 2

	The screenshots were taken at the one size where a pinned element
	and a centred one cannot be told apart. Same coincidence as the
	proportional conversion, in the other two corners of the screen.

	So a measured point is converted one axis at a time. Centred is
	still the default and still what nearly everything wants; pinned is
	the measurement divided by 1.5 and nothing else, because at 1280 x
	721 that IS its distance from the corner.
--]]
function ITBSpeech.pinnedPoint(sx, sy, pinX, pinY)
	local x, y
	if pinX then
		x = (sx or 0) / MEASURED_PER_RENDER
	else
		x = ScreenSizeX() / 2 + ((sx or 0) - 960) / MEASURED_PER_RENDER
	end
	if pinY then
		y = (sy or 0) / MEASURED_PER_RENDER
	else
		y = ScreenSizeY() / 2 + ((sy or 0) - 540) / MEASURED_PER_RENDER
	end
	return x, y
end

--[[ The strategy top bar: reputation, cores, power grid, grid defence,
     saved people. Sideways with the centre, downwards not at all. --]]
function ITBSpeech.barPoint(sx, sy)
	return ITBSpeech.pinnedPoint(sx, sy, false, true)
end

--[[
	How far the mech screen's left pin has moved from the screenshot's.

	images.lua:1033 again. 45 is what the formula gives at 1280 wide,
	which is the render the measurements were taken on, so a screen
	1057 or wider shifts by nothing and a narrower one shifts left by
	exactly as much as the game shifts it. The scale branch is the
	game's own: at board scale 3 and above it adds the combat box's own
	left edge.
--]]
function ITBSpeech.panelShift()
	local shift = 0
	pcall(function()
		local now = math.min(12 + (ScreenSizeX() - 1024), 45)
		local scale = rawget(_G, "GetDefaultScale")
		if type(scale) == "function" and scale() > 2 then
			local d = rawget(_G, "Default_UI_Box")
			if type(d) == "table" and type(d.x) == "number" then
				now = now + d.x
			end
		end
		shift = now - 45
	end)
	return shift
end

--[[
	THE BOTTOM-LEFT STACK: x with the centre, y with the bottom edge.

	2.13.28, and the Mod Loader's own source settles it. His 15:43 log:

	    15:42:58  click requested at render (301,681) of 1536x865
	    15:42:59  LoaderUi: window "Mod Content" ... 8 pressable widget(s)
	    15:43:00  MainMenu: Profile click ... left the main menu

	three times over. He pressed Profile and the Mod Content window
	opened. modui/modcontent.lua:70 is why:

	    local btn = MainMenuButton("short"):pospx(0, ScreenSizeY() - 186)

	and ui/widgets/mainmenubutton.lua gives "short" 345 by 40. So on a
	865-tall render that button covers x 0 to 345, y 679 to 719, and the
	click at (301,681) is two pixels inside it. The loader pins its own
	button to the BOTTOM of the window, one slot above the game's own
	Profile button - which only works at every resolution if the game's
	bottom-left stack is pinned to the bottom too.

	The top five rows are not. They are centred, and his own log proves
	it: the click at render (301,359) raised NewGame_Confirm_Title, "You
	currently have a game in progress", at 1536 x 865. So this one screen
	holds two anchors at once, and the measured distance from the bottom
	is what the four lower stops keep.

	The screenshots were taken at a 721-tall render, so that is the
	height their distance from the bottom was measured against.
--]]
local SHOT_H = 721

--[[
	x is pinned as well, and a test caught that before he had to.

	The loader puts its own button at x 0 and makes it 345 wide, so the
	stack is left-aligned; the game's Profile button is 412 wide and its
	Achievements and Statistics 300. A centred x is inside all three at
	1280 and at 1536, and at 1920 x 1081 it is 493 - past the right edge
	of a 412-wide button and nowhere near a 300-wide one. So both axes
	are pinned here, which is also what a corner-anchored cluster means.

	At 1280 x 721 this is the same number the centred conversion gave,
	to half a pixel, because 960/1.5 = 640 = 1280/2.
--]]
function ITBSpeech.bottomPoint(sx, sy)
	local upFromBottom = SHOT_H - (sy or 0) / MEASURED_PER_RENDER
	return (sx or 0) / MEASURED_PER_RENDER, ScreenSizeY() - upFromBottom
end

--[[ The mech screen. Left pin in x, centre in y. --]]
function ITBSpeech.panelPoint(sx, sy)
	local x, y = ITBSpeech.pinnedPoint(sx, sy, true, false)
	return x + ITBSpeech.panelShift(), y
end

--[[
	The combat screen, which hangs off UI_Box.

	images.lua:638. UI_Box is a box of a fixed base size for the board
	scale - 1350 x 800 at scale 2, 1800 x 900 at 3, 2300 x 1240 at 4 -
	centred in whatever the window has left over and clamped at zero:

	    local UI_x = math.max(0, ScreenSizeX() - base_x)/2
	    local UI_y = math.max(0, ScreenSizeY() - base_y)/2

	Buttons["done_testing"], Buttons["action_end"], Boxes["deploy_box"],
	Location["pawn_list"], Location["undo_turn"] and the rest of the
	combat furniture are written as UI_Box plus a constant. On 1280 x
	721 both terms clamp to zero, so UI_Box is at (0,0) and a measured
	point needed nothing but the 1.5 - which is why every one of these
	was right on the screenshots and nowhere else.

	The box is read from the game rather than recomputed, so a player
	on a bigger board scale is followed too.
--]]
function ITBSpeech.combatPoint(sx, sy)
	local x, y = ITBSpeech.pinnedPoint(sx, sy, true, true)
	local ox, oy = 0, 0
	pcall(function()
		local boxes = rawget(_G, "Boxes")
		local b = (type(boxes) == "table") and boxes["ui_box"] or nil
		if type(b.x) == "number" and type(b.y) == "number" then
			ox, oy = b.x, b.y
		end
	end)
	return x + ox, y + oy
end

--[[
	Wait for something to go away after a click, patiently.

	Every module used to check its click once, 800 or 900 ms later. The
	1.30.0 log showed why that is not long enough: the mod asked for a
	click at 08:00:31 and the companion only carried it out at
	08:00:33.568, because JAWS was still reading the screen aloud and the
	companion speaks before it reads its next command. The check ran at
	08:00:32, a second and a half BEFORE the click happened, and announced
	"that did not take" about a click that was still waiting its turn.

	gone() is asked every 400 ms for up to `patience` ms. Exactly one of
	onGone and onStuck is called.
--]]
function ITBSpeech.waitUntilGone(gone, patience, onGone, onStuck)
	local every  = 400
	local waited = 0

	local function tick()
		local ok, away = pcall(gone)
		if ok and away then
			if onGone then pcall(onGone, waited) end
			return
		end
		waited = waited + every
		if waited >= (patience or 5000) then
			if onStuck then pcall(onStuck) end
			return
		end
		modApi:scheduleHook(every, tick)
	end

	modApi:scheduleHook(every, tick)
end

--[[
	Ask the companion to read a part of the screen aloud.

	For numbers the game draws as pictures - shop prices, health pips, the
	civilian count - which never reach the mod as text. Coordinates are the
	game's own, as for a click.
--]]
--[[
	Read a box, and SAY what came back.

	1.68.0. readRegion has always been one-way: the request goes to the
	companion and the mod never learns the answer, so when nothing could
	be recognised the player heard silence and could not tell a failure
	from an empty box. The shop's prices were five presses of silence.

	The answer does exist. The companion writes it to its own log -
	"OCR: read '500'" - and the mod can read that file; dumpCompanionLog
	already does. So the last such line is noted first, the request is
	sent, and the file is watched for a newer one. Either the reading is
	spoken, or the mod says plainly that nothing could be read.
--]]
--[[
	1.86.0 also accepts a matched glyph as an answer.

	The 18:27 logs show the companion reading the anchored cores box,
	matching its digit exactly - "glyph 18x32 is '1' (differs in 0 cells,
	next nearest 33)" - and then never writing a "read" line, so the mod
	waited its full four seconds, gave up, and fell back to the measured
	box. The figure had been read correctly all along and was thrown away
	over a missing line in a log.

	Why that line went missing is not yet established, so rather than
	guess at the cause the evidence itself is accepted: a glyph line is a
	reading, and it carries the digit. A "read" line still wins when both
	are there, because it is the complete answer for a figure of several
	digits, while a glyph line names only one.
--]]
local function lastOcrLine()
	local f = io.open("mods/ITB_Speech/companion.log", "r")
	if not f then return nil end
	local last, lastGlyph, lastBlank = nil, nil, nil
	for line in f:lines() do
		if line:find("OCR: read") then last = line
		elseif line:find("OCR: glyph") then lastGlyph = line
		--[[
			2.13.47: and the one line that says the picture itself never
			arrived. Companion 1.32.0 writes it when the brightest pixel
			in the whole box is below 60 of 255, which no real box on
			this game's screen ever is.
		--]]
		elseif line:find("could not be captured") then lastBlank = line end
	end
	f:close()
	return last, lastGlyph, lastBlank
end

--[[
	2.13.47: A SCREEN THE COMPANION CANNOT SEE, SAID AS ITSELF.

	    "1- reputation and cores are not read now. 2- in the mech screen
	     the core installed and free are not read correctly while they
	     were read before."

	Both, in one session, from one cause, and neither was a fault in the
	mod. His 20:28 companion log asked for thirty-two readings of the top
	bar and got thirty-two empty ones, every single one "ink -1--1" - not
	one pixel brighter than 140 anywhere in the box, across three
	different boxes covering the whole top strip. The pip reading in the
	same session came back byte for byte identical sixteen times running,
	each line one run of near-black, which is exactly what an all-black
	picture looks like to a scanner whose "empty pip" colour is
	(13,15,23). The 17:56 session, same companion version, same window
	geometry, same machine, read '4', '0' and '1000' and moved its pips
	about between presses.

	So the capture came back black for that whole session and every
	screen reading died with it. The mod said "Nothing readable there"
	and "0 free, 0 in use", which are both readings - and that is the
	part that was wrong. A reading that did not happen is not a figure
	of nothing.

	Thirty seconds, because this is a property of the session and not of
	one box: once one capture has come back black the next one almost
	certainly will too, and the player deserves the reason attached to
	whichever stop he presses next rather than to the one unlucky box.
--]]
--[[
	2.15.0: THE PICTURE FROM INSIDE THE GAME, WHEN THE DESKTOP'S IS BLACK.

	    "usually full screen should work well and gives me all the info
	     so what happened ?"

	Every request that needs pixels goes out through sendCapture. It is
	the old writeLine, unless a capture has come back black: then the
	game's own frame is taken first (gamepicture.lua), and the companion
	is told, with "v", to read the next request from that.

	picture is nil while the desktop is being used, "own" once a black
	capture has moved us to the game's frame, and "failed" when that did
	not help either. A window that is not full screen puts it back to
	nil, in askFullscreen.
--]]
local function sendCapture(flag, payload, boxes)
	if ITBSpeech.picture ~= "own" or ITBPicture == nil then
		writeLine(flag, payload)
		return
	end
	ITBPicture.ask(boxes, function(note)
		if note ~= nil then
			writeLine("v", note)
		else
			ITBSpeech.picture = "failed"
		end
		writeLine(flag, payload)
	end)
end

-- After a black capture: true when the same thing is worth asking again.
function ITBSpeech.useOwnPicture()
	if ITBSpeech.picture == "own" then
		ITBSpeech.picture = "failed"
		LOG("ITB Speech: the game's own frame was black as well, so the "
			.. "desktop is used again")
		return false
	end
	if ITBSpeech.picture == "failed" or ITBPicture == nil
		or not ITBPicture.usable() then
		return false
	end
	ITBSpeech.picture = "own"
	LOG("ITB Speech: the desktop capture is black, so from now on the "
		.. "picture is taken from inside the game")
	return true
end

function ITBSpeech.captureIsBlank()
	local at = ITBSpeech.screenBlankAt
	if type(at) ~= "number" then return false end
	return (os.clock() - at) < 30
end

function ITBSpeech.blankTail()
	if ITBSpeech.captureIsBlank() then
		return " The companion could not capture the screen at all, so "
			.. "nothing can be read off it - the game may have gone to "
			.. "full screen."
	end
	return ""
end

--[[
	unit, 1.69.0: a word to put AFTER the figure. "costs" and "2" alone
	leave the player to assume what the two is counted in, and the shop
	spends reputation while the mech screen spends cores.
--]]
--[[
	Read a box and hand the answer BACK, rather than saying it.

	1.71.0. Saying the reading aloud is only one thing to do with it. The
	shop needs to know whether a price badge is still there after a click,
	because a badge that has gone means the item was bought and a badge
	still sitting there means nothing happened - and that is a question,
	not an announcement.

	onDone is called exactly once: with the figure, with an empty string
	when the box held nothing readable, or with nil when the companion
	never answered at all. The caller decides what any of that means.
--]]
function ITBSpeech.readRegionAsk(x, y, w, h, digitsOnly, onDone)
	local before, glyphBefore, blankBefore = lastOcrLine()
	ITBSpeech.readRegion(x, y, w, h, digitsOnly, true)

	local tries = 0
	local function look()
		tries = tries + 1
		local now, glyphNow, blankNow = lastOcrLine()
		--[[
			2.13.47: noted before the answer is handed on, so the caller
			that is about to be told "nothing" can say why.
		--]]
		if blankNow ~= nil and blankNow ~= blankBefore then
			-- 2.15.0: asked again from the game's own frame - but not
			-- before the empty answer to this one is in, or that would
			-- be taken for the answer to the next.
			if now ~= nil and now ~= before and ITBSpeech.useOwnPicture() then
				ITBSpeech.readRegionAsk(x, y, w, h, digitsOnly, onDone)
				return
			end
			ITBSpeech.screenBlankAt = os.clock()
			LOG("ITB Speech: the companion reports that the screen could "
				.. "not be captured, so no reading off the screen can "
				.. "answer until that changes")
		end
		if now ~= nil and now ~= before then
			pcall(onDone, now:match("OCR: read '(.-)'") or "")
			return
		end
		if glyphNow ~= nil and glyphNow ~= glyphBefore then
			local d = glyphNow:match("glyph %d+x%d+ is '(.-)'")
			if d ~= nil and d ~= "" then
				LOGF("ITB Speech: no read line, taking the matched glyph '%s'", d)
				pcall(onDone, d)
				return
			end
		end
		if tries < 10 then
			modApi:scheduleHook(400, function() pcall(look) end)
		else
			pcall(onDone, nil)
		end
	end
	modApi:scheduleHook(600, function() pcall(look) end)
end

function ITBSpeech.readRegionAndSay(x, y, w, h, digitsOnly, what, nothingWord, unit)
	ITBSpeech.readRegionAsk(x, y, w, h, digitsOnly, function(got)
		if got ~= nil and got ~= "" then
			LOGF("ITB Speech: %s read as '%s'", tostring(what), got)
			ITBSpeech.sayf("%s %s%s", tostring(what), got, unit and (" " .. unit) or "")
		else
			LOGF("ITB Speech: %s %s", tostring(what),
				got == nil and "got no answer from the companion" or "came back empty")
			ITBSpeech.say(nothingWord or "Nothing could be read there.", false)
		end
	end)
end

--[[
	quiet, 1.69.0: the companion speaks what it reads, which is how the
	reading was ever heard at all while readRegion was one-way. Now that
	readRegionAndSay says the figure itself, in a sentence, the companion
	saying the bare number first is one "2" too many. Callers who want the
	sentence ask for quiet; a caller who does not pass the flag at all
	still gets the old behaviour.
--]]
--[[
	How much reputation the player actually has.

	1.72.0, and the end of a long-running lie. Every figure the mod gave
	for reputation came from SquadData.money, which is the SAVED squad: it
	changes when the game writes its save, not when the player spends. A
	session bought a reactor core for 3, a power grid repair for 1 and a
	weapon for 2, and F6 said "6 reputation" after every one of them -
	the same 6 it had said at the start.

	The true figure is on screen, beside the star in the top bar, and
	since the companion reads the game's digits by their shape rather than
	by recognition a lone digit is no longer a problem. Measured on
	1920 x 1080: the star occupies x 362 to 386 and the figure beside it
	x 405 to 425, both between y 20 and 51, and nothing else is drawn
	brightly between x 352 and 520 - so the box is generous and has room
	for a figure of two or three digits.

	onDone is given the number, or nil when it could not be read.
--]]
local REPUTATION_BOX = { sx = 352, sy = 12, sw = 168, sh = 48 }
local CORES_BOX      = { sx = 560, sy = 12, sw = 150, sh = 48 }

--[[
	1.84.0: ask the game where the figure is, rather than remembering.

	Every top-bar reading in the 8 October log came back empty - six for
	reputation, five for cores, not one of them a number - so the boxes
	above are looking at the wrong part of the screen. Measuring them off
	a screenshot again would only be the same method a second time.

	The top bar draws an icon beside each figure, and a drawn surface
	knows where it was last drawn, so the icon's rectangle comes from the
	game itself. The figure sits immediately to its right in the same
	band, which is how the bar is laid out at any resolution.

	Only the last draw of each path is recorded, and the mech panel draws
	star artwork of its own further down the screen, so a rectangle is
	only accepted while it is still up in the bar.
--]]
local REP_ICONS  = { "star_strat%.png", "icon_stars%.png" }
local CORE_ICONS = { "core_strat%.png", "icon_cores%.png" }
local BAR_BOTTOM = 60   -- render pixels; the top bar is well above this

local function iconRect(patterns)
	if ITBUiScan == nil or ITBUiScan.drawn == nil then return nil end
	local ok, list = pcall(ITBUiScan.drawn, 3)
	if not ok or type(list) ~= "table" then return nil end

	for _, pat in ipairs(patterns) do
		for _, e in ipairs(list) do
			if tostring(e.path):find(pat)
				and type(e.x) == "number" and type(e.y) == "number"
				and type(e.w) == "number" and e.w > 0
				and e.y >= 0 and e.y < BAR_BOTTOM then
				return e
			end
		end
	end
	return nil
end

--[[
	The box is tried icon-first and then as measured, because a reading
	that comes back empty is exactly how this fault presented: silence,
	for eleven readings in a row, with no way to tell which box was wrong.
	Whichever one answers is named in the log.
--]]
local function readBoxNumber(box, what, onDone, patterns)
	if ITBSpeech.readRegionAsk == nil then pcall(onDone, nil) return end

	-- 2.13.25: the top bar is pinned to the top of the screen, so the
	-- measured box is converted with barPoint and not with the centred
	-- shotPoint. At his 150 per cent the two give the same y to within
	-- half a pixel; at 125 they are 72 apart and the strip came back
	-- blank.
	local fixedX, fixedY = ITBSpeech.barPoint(box.sx, box.sy)
	local fixedW, fixedH = ITBSpeech.shotSize(box.sw, box.sh)

	local function readFixed()
		ITBSpeech.readRegionAsk(fixedX, fixedY, fixedW, fixedH, true, function(got)
			local n = tonumber(got or "")
			LOGF("ITB Speech: %s on screen reads '%s' (measured box)",
				what, tostring(got))
			pcall(onDone, n)
		end)
	end

	local icon = patterns and iconRect(patterns) or nil
	if icon == nil then
		LOGF("ITB Speech: no icon found to anchor %s, using the measured box", what)
		readFixed()
		return
	end

	--[[
		2.9.0: THE BOX STARTS AT THE ICON, NOT PAST IT.

		"The prices are not read." The measured box read them and the
		anchored box, which is tried first, never read anything at all - it
		came back empty on every reputation reading in the 13 October log,
		three for three, and the measured box answered '6' each time right
		after it.

		The companion's own trace says why. It finds the digits by looking
		for the icon, the gap, and then the ink:

		    OCR: game (262,9) 78x30  ink 12-32, icon ends 32,
		         digits from -1, strip 117 of 117, 1 cop(ies)
		    OCR: glyph 21x32 matches no digit (nearest '5' at 21, next 22)

		    OCR: game (235,8) 112x32  ink 10-73, icon ends 34,
		         digits from 53, strip 25 of 168, 4 cop(ies)
		    OCR: '6666' -> 6

		The anchored box began at 262, and the star icon ends at 260 - so
		there was no icon inside it, the leftmost ink group WAS the figure,
		and the companion took the 6 for the icon and found nothing after
		it. With nothing to cut to, it compared a 117-pixel strip of mostly
		background against the digit shapes instead of a 25-pixel one
		enlarged four times.

		So the box now holds the icon, which is what the measured boxes
		have always done: REPUTATION_BOX starts 4 render pixels to the left
		of the star and CORES_BOX 6 to the left of the core.

		Only the POSITION is anchored. The size stays the measured one,
		because the two differ - 112 render pixels wide for the reputation
		and 100 for the cores - and a width invented here would be too
		tight for a four-figure reputation or wide enough to reach into
		whatever the bar draws next. Following the icon is the whole point
		of anchoring; the box that worked is the right shape to move.
	--]]
	local x = math.max(0, icon.x - 5)
	local y = math.max(0, icon.y - 6)
	local w = fixedW
	local h = fixedH
	LOGF("ITB Speech: %s anchored to %s at (%d,%d) %dx%d",
		what, tostring(icon.path), icon.x, icon.y, icon.w, icon.h or 0)

	ITBSpeech.readRegionAsk(x, y, w, h, true, function(got)
		local n = tonumber(got or "")
		LOGF("ITB Speech: %s on screen reads '%s' (anchored box)",
			what, tostring(got))
		if n ~= nil then pcall(onDone, n) return end
		readFixed()
	end)
end

--[[
	The game's power pips, counted along lines the caller measures.

	1.77.0. Reactor power exists only as a picture. The mech's saved
	record gave the same figures on two days when the screen showed two
	filled pips and then one, so it cannot be trusted for this, and the
	drawing can: a filled reactor pip is green or olive, a pip holding
	power is bright yellow, an empty one is nearly black.

	lines is a list of { sx, sy, ex, ey } in 1920 x 1080 measurements.
	onDone is called once with a list of { power, spent, hollow } in the
	same order, or nil when the companion did not answer. hollow counts
	pips that are drawn but hold nothing, which is how a weapon waiting
	for power is told from a slot with no weapon in it at all.
--]]
local function lastPipsLine()
	local f = io.open("mods/ITB_Speech/companion.log", "r")
	if not f then return nil end
	local last = nil
	for line in f:lines() do
		-- 2.15.0: answers only. The companion explains a black capture in
		-- two lines before it says "blank", and catching one of those
		-- between two looks was taken for an answer with no pips in it.
		if line:find("PIPS: blank") or line:find("PIPS: %d")
			or line:find("PIPS: %s*$") or line:find("PIPS: no ")
			or line:find("PIPS: bad") or line:find("PIPS: payload") then
			last = line
		end
	end
	f:close()
	return last
end

--[[
	2.13.52: IS THE GAME FULL SCREEN? ASKED OF THE WINDOW.

	    "I think you have a problem with full screen it's giving me on
	     when it's really off and off when its full screen"

	He is right that the figure cannot be trusted, and it is not the
	game's figure. The mod loader keeps Settings.fullscreen itself, and
	modui/root.lua says why in its own comment:

	    if keycode == Settings.hotkeys[HOTKEY.TOGGLE_FULLSCREEN] then
	        Settings.fullscreen = 1 - Settings.fullscreen
	        -- Game doesn't update settings.lua with new fullscreen
	        -- status... Only writes to the file once the options menu
	        -- is dismissed.

	So F11 flips the loader's own copy as the key goes past, before the
	game has done anything, and the game writes the true value only when
	the options menu closes. Flip a stale copy once and every reading
	after it is inverted, and stays inverted.

	The window cannot be stale. Full screen in this game is a borderless
	window the size of the display, so the companion compares the client
	area against the monitor it sits on. From his own 20:02 session:
	1920x1201 at 0,0 on a 1920x1200 screen is full screen, and 1600x900
	at 160,90 is not - and the capture is black in the first and works
	in the second, which is the other half of why this matters.

	onDone is called with true, false, or nil when the companion did not
	answer.
--]]
local function lastFullscreenLine()
	local f = io.open("mods/ITB_Speech/companion.log", "r")
	if not f then return nil end
	local last = nil
	for line in f:lines() do
		if line:find("FULLSCREEN: ") then last = line end
	end
	f:close()
	return last
end

function ITBSpeech.askFullscreen(onDone)
	local before = lastFullscreenLine()
	writeLine("f", "?")

	local tries = 0
	local function look()
		tries = tries + 1
		local now = lastFullscreenLine()
		if now ~= nil and now ~= before then
			local word = now:match("FULLSCREEN: (%a+)")
			LOGF("ITB Speech: the window says %s", now:match("FULLSCREEN: (.*)$")
				or "nothing")
			if word == "yes" then pcall(onDone, true)
			elseif word == "no" then pcall(onDone, false)
			else pcall(onDone, nil) end
			-- 2.15.0: in a window the desktop capture has always worked.
			if word == "no" then ITBSpeech.picture = nil end
			return
		end
		if tries < 8 then
			modApi:scheduleHook(100, function() pcall(look) end)
		else
			LOG("ITB Speech: the companion did not say whether the game is "
				.. "full screen")
			pcall(onDone, nil)
		end
	end
	modApi:scheduleHook(120, function() pcall(look) end)
end

function ITBSpeech.readPips(lines, onDone)
	local before = lastPipsLine()

	local bits = { tostring(ScreenSizeX()), tostring(ScreenSizeY()), tostring(#lines) }
	local boxes = {}
	for _, l in ipairs(lines) do
		local x1, y1 = ITBSpeech.shotPoint(l[1], l[2])
		local x2, y2 = ITBSpeech.shotPoint(l[3], l[4])
		bits[#bits + 1] = tostring(math.floor(x1 + 0.5))
		bits[#bits + 1] = tostring(math.floor(y1 + 0.5))
		bits[#bits + 1] = tostring(math.floor(x2 + 0.5))
		bits[#bits + 1] = tostring(math.floor(y2 + 0.5))
		boxes[#boxes + 1] = { math.min(x1, x2), math.min(y1, y2),
			math.abs(x2 - x1) + 1, math.abs(y2 - y1) + 1 }
	end
	sendCapture("l", table.concat(bits, ","), boxes)
	LOGF("ITB Speech: asked for %d line(s) of power pips", #lines)

	local tries = 0
	local function look()
		tries = tries + 1
		local now = lastPipsLine()
		if now ~= nil and now ~= before then
			local body = now:match("PIPS: (.*)$") or ""
			--[[
				2.13.47: companion 1.32.0 answers "blank" when no pixel
				anywhere along any of the lines is brighter than 60 of
				255. Before that the same screen answered "0,0,1" on
				every line - one run of near-black, which the scanner
				cannot tell from a pip holding nothing - and the mod
				reported "0 free, 0 in use" on a reactor that had just
				paid for a Health upgrade.
			--]]
			if body:find("blank") then
				if ITBSpeech.useOwnPicture() then
					ITBSpeech.readPips(lines, onDone)
					return
				end
				ITBSpeech.screenBlankAt = os.clock()
				LOG("ITB Speech: the companion could not capture the screen, "
					.. "so no power pip was read")
				pcall(onDone, nil)
				return
			end
			local out = {}
			for p, s, h in body:gmatch("(%d+),(%d+),(%d+)") do
				out[#out + 1] = { power  = tonumber(p) or 0,
				                  spent  = tonumber(s) or 0,
				                  hollow = tonumber(h) or 0 }
			end
			LOGF("ITB Speech: power pips came back as '%s'", body)

			--[[
				2.10.38: WHERE each pip is, in the game's own pixels.

				    "the power key on weapon 2 is not working and again
				     I used jaws ocr and here were the pixels
				     (1079, 545)"

				Three times a power press has changed nothing and he has
				found the control himself with the JAWS cursor. The
				counts could never settle that. The companion now adds
				each run's class and screen x after an @ - p for powered,
				s for spent, h for hollow - and the three-number pattern
				above skips the tail, so the counts read exactly as
				before.

				The x is left exactly as the companion sent it: SCREEN
				pixels, which is the same ruler his JAWS cursor reports
				and - while the game's client is 1920 wide, as his is -
				the same ruler the stop list is written in. Converting it
				would only put his evidence and the mod's on two
				different rulers, which is worse than none.
			--]]
			local li = 0
			for group in body:gmatch("[^|]+") do
				li = li + 1
				local at = group:match("@(.+)$")
				if at ~= nil and out[li] ~= nil then
					local spots, said = {}, {}
					for cls, sx in at:gmatch("(%a)(%d+)") do
						local x = tonumber(sx) or 0
						spots[#spots + 1] = { cls = cls, sx = x }
						said[#said + 1] = string.format("%s at x %d",
							(cls == "p" and "powered")
								or (cls == "s" and "spent") or "hollow", x)
					end
					out[li].spots = spots
					if #said > 0 then
						LOGF("ITB Speech: pip line %d holds %s (screen pixels, "
							.. "on that line's own y)", li, table.concat(said, ", "))
					end
				end
			end
			pcall(onDone, (#out > 0) and out or nil)
			return
		end
		if tries < 10 then
			modApi:scheduleHook(400, function() pcall(look) end)
		else
			LOG("ITB Speech: the companion did not answer about the power pips")
			pcall(onDone, nil)
		end
	end
	modApi:scheduleHook(500, function() pcall(look) end)
end

--[[
	2.10.78: the colour at a list of points, for things the game draws
	and never names.

	    "the telports are 2 blue and 2 red but the mod doesn't mention
	     that"

	Every other route to the teleport pairing is closed and the log
	says so: no custom tile, no terrain icon, GetTeleportTarget,
	GetTeleport and IsTeleporter all absent, and the drawn sprite
	reports one position per image however long it is watched. The
	colour is on the screen and nowhere else.

	points is a list of { sx, sy } in 1920 x 1080 measurements, the
	same as every other coordinate handed to the companion. onDone is
	called once with a list of { avg = {r,g,b}, peak = {r,g,b} } in the
	same order, or nil when the companion did not answer.

	The companion decides nothing: it reports an average over a small
	box and the most saturated pixel in it. Which colour that IS is
	settled here, in Lua, where the reasoning can be read in a log.
--]]
local function lastColoursLine()
	local f = io.open("mods/ITB_Speech/companion.log", "r")
	if not f then return nil end
	local last = nil
	for line in f:lines() do
		if line:find("COLOURS: ") then last = line end
	end
	f:close()
	return last
end

function ITBSpeech.readColours(points, onDone)
	local before = lastColoursLine()

	local bits = { tostring(ScreenSizeX()), tostring(ScreenSizeY()),
		tostring(#points) }
	local boxes = {}
	for _, pt in ipairs(points) do
		local x, y = ITBSpeech.shotPoint(pt[1], pt[2])
		bits[#bits + 1] = tostring(math.floor(x + 0.5))
		bits[#bits + 1] = tostring(math.floor(y + 0.5))
		-- The companion looks seven screen pixels each way.
		boxes[#boxes + 1] = { x - 8, y - 8, 17, 17 }
	end
	sendCapture("o", table.concat(bits, ","), boxes)
	LOGF("ITB Speech: asked for the colour at %d point(s)", #points)

	local tries = 0
	local function look()
		tries = tries + 1
		local now = lastColoursLine()
		if now ~= nil and now ~= before then
			local body = now:match("COLOURS: (.*)$") or ""
			LOGF("ITB Speech: colours came back as '%s'", body)

			-- 2.15.0: black at every point is the capture, not the board.
			if body:find("=") and not body:find("=0*[1-9A-F]")
				and not body:find("/0*[1-9A-F]")
				and ITBSpeech.useOwnPicture() then
				ITBSpeech.readColours(points, onDone)
				return
			end

			local out = {}
			for idx, a, pk in body:gmatch("(%d+)=(%x%x%x%x%x%x)/(%x%x%x%x%x%x)") do
				local function rgb(h)
					return { tonumber(h:sub(1, 2), 16),
					         tonumber(h:sub(3, 4), 16),
					         tonumber(h:sub(5, 6), 16) }
				end
				out[tonumber(idx)] = { avg = rgb(a), peak = rgb(pk) }
			end
			pcall(onDone, (next(out) ~= nil) and out or nil)
			return
		end
		--[[
			2.10.80: twenty tries, not ten.

			His 13:45 log missed the very first read by half a second:

			    13:45:50  asked for the colour at 4 point(s)
			    13:45:54  the companion did not answer about the colours
			    13:45:54.539  COLOURS: 1=9A9A8D/736C5E ...

			The answer arrived, and the mod had given up moments
			before. The first grab is the slow one - System.Drawing
			loads on it - and every later one in that log came back
			in a second or two. Ten tries is four and a half seconds,
			which is the wrong side of the only slow case there is.
		--]]
		if tries < 20 then
			modApi:scheduleHook(400, function() pcall(look) end)
		else
			LOG("ITB Speech: the companion did not answer about the colours")
			pcall(onDone, nil)
		end
	end
	modApi:scheduleHook(500, function() pcall(look) end)
end

function ITBSpeech.readReputation(onDone)
	readBoxNumber(REPUTATION_BOX, "reputation", onDone, REP_ICONS)
end

function ITBSpeech.readCores(onDone)
	readBoxNumber(CORES_BOX, "reactor cores", onDone, CORE_ICONS)
end

function ITBSpeech.readRegion(x, y, w, h, digitsOnly, quiet)
	--[[
		1.86.0: the log now reports the numbers that were actually sent.

		It used to pass the raw x to LOGF while sending math.floor(x + 0.5),
		and this game's Lua truncates %d on a fraction rather than raising,
		so a box sent as 235 was written down as 234. A whole session was
		spent concluding from that one digit that the game renders 1278
		pixels wide. It does not: the companion's own log says
		render(1280x721) on every line. The log and the payload must agree.
	--]]
	local ix, iy = math.floor(x + 0.5), math.floor(y + 0.5)
	local iw, ih = math.floor(w + 0.5), math.floor(h + 0.5)
	sendCapture("r", string.format("%d,%d,%d,%d,%d,%d,%s,%s",
		ix, iy, iw, ih,
		ScreenSizeX(), ScreenSizeY(),
		digitsOnly and "digits" or "text",
		quiet and "quiet" or "aloud"), { { ix, iy, iw, ih } })
	LOGF("ITB Speech: read region (%d,%d) %dx%d", ix, iy, iw, ih)
end

--[[
	Ask the companion to map every power pip in a region.

	A diagnostic, and the way the pip lines will finally be placed from
	measurement rather than from my eye. The answer is written to the
	companion's log as a PIPMAP line giving each run's position in the
	game's own coordinates.
--]]
function ITBSpeech.pipMap(x, y, w, h)
	local ix, iy = math.floor(x + 0.5), math.floor(y + 0.5)
	local iw, ih = math.floor(w + 0.5), math.floor(h + 0.5)
	sendCapture("q", string.format("%d,%d,%d,%d,%d,%d",
		ScreenSizeX(), ScreenSizeY(), ix, iy, iw, ih), { { ix, iy, iw, ih } })
	LOGF("ITB Speech: asked for a pip map of (%d,%d) %dx%d", ix, iy, iw, ih)
end

--[[
	Ask the companion to read a box that is drawn, not written.

	Its interior is measured and one of two words is spoken. The caller
	says which way round: for the tutorial tips box the square is white
	when empty, so a high bright share means off.
--]]
local function lastBoxLine()
	local f = io.open("mods/ITB_Speech/companion.log", "r")
	if not f then return nil end
	local last = nil
	for line in f:lines() do
		if line:find("  box: ") then last = line end
	end
	f:close()
	return last
end

function ITBSpeech.readBox(x, y, w, h, percent, highWord, lowWord)
	local before = lastBoxLine()
	sendCapture("k", string.format("%d,%d,%d,%d,%d,%d,%d,%s,%s",
		math.floor(x + 0.5), math.floor(y + 0.5),
		math.floor(w + 0.5), math.floor(h + 0.5),
		ScreenSizeX(), ScreenSizeY(),
		math.floor(percent + 0.5), highWord, lowWord), { { x, y, w, h } })

	-- 2.15.0: a black capture used to be answered with lowWord, which is a
	-- statement about a box nobody saw. The companion now says nothing.
	local tries = 0
	local function look()
		tries = tries + 1
		local now = lastBoxLine()
		if now ~= nil and now ~= before then
			if now:find("blank") then
				if ITBSpeech.useOwnPicture() then
					ITBSpeech.readBox(x, y, w, h, percent, highWord, lowWord)
				else
					ITBSpeech.screenBlankAt = os.clock()
					ITBSpeech.say("That box could not be read."
						.. ITBSpeech.blankTail(), false)
				end
			end
			return
		end
		if tries < 8 then modApi:scheduleHook(300, function() pcall(look) end) end
	end
	modApi:scheduleHook(300, function() pcall(look) end)
end

function ITBSpeech.click(x, y)
	ITBSpeech.pointerMoves = (ITBSpeech.pointerMoves or 0) + 1
	writeLine("c", string.format("%d,%d,%d,%d",
		math.floor(x + 0.5), math.floor(y + 0.5),
		ScreenSizeX(), ScreenSizeY()))
	LOGF("ITB Speech: click requested at render (%d,%d) of %dx%d",
		x, y, ScreenSizeX(), ScreenSizeY())
end

--[[
	2.13.4: the other mouse button.

	The Customize Squad screen says what it wants in its own words, and
	his 21:27 log carries them: "Left-click to add a Mech, Right-click to
	remove a Mech". Taking a mech back out needs a right-click, and the
	companion had no way to send one. See the 'b' command in speak.ps1.
--]]
function ITBSpeech.rightClick(x, y)
	ITBSpeech.pointerMoves = (ITBSpeech.pointerMoves or 0) + 1
	writeLine("b", string.format("%d,%d,%d,%d",
		math.floor(x + 0.5), math.floor(y + 0.5),
		ScreenSizeX(), ScreenSizeY()))
	LOGF("ITB Speech: right click requested at render (%d,%d) of %dx%d",
		x, y, ScreenSizeX(), ScreenSizeY())
end

--[[
	2.10.92: PRESS THE GAME'S OWN KEY.

	The companion has only ever moved the mouse. Everything the mod does
	to the game it does by clicking, and the one thing that cannot be
	clicked is arming a weapon: his in-mission probe lists exactly two
	placed buttons on the whole combat screen -

	    undo     label=Button_Undo     text="UNDO MOVE"  rect=(195,58) 75x60
	    undoTurn label=Button_UndoTurn text="RESET TURN" rect=(452,10) 140x40

	- and no weapon box among them. images.lua declares
	Buttons["pawn_box_skill"] with the rectangle (0,0,130,55), a template
	the game positions as it draws, so there is nothing to aim at.

	The keyboard is the other front door, and the game holds the key
	itself: the mod loader's modapi/hotkey.lua keeps settings.hotkeys,
	with WEAPON1 at index 19 and WEAPON2 at 20. So the mod can press the
	very key the player has bound, rather than inventing a route.

	Windows wants a virtual-key code and the game stores an SDL one. For
	the keys this is used on they are the same character: SDL gives a
	lowercase letter or a digit, and the virtual-key code is the
	uppercase letter or the same digit. Anything else is refused here
	rather than guessed at - a wrong key press in a game is not a
	harmless mistake.
--]]
function ITBSpeech.keyCodeFor(sdlKey)
	local n = tonumber(sdlKey)
	if n == nil then return nil end
	if n >= 97 and n <= 122 then return n - 32 end   -- a-z -> A-Z
	if n >= 48 and n <= 57  then return n end        -- 0-9
	return nil
end

function ITBSpeech.key(vk)
	local n = tonumber(vk)
	if n == nil or n < 1 or n > 254 then
		LOGF("ITB Speech: refusing to press key %s", tostring(vk))
		return false
	end
	writeLine("y", string.format("%d", math.floor(n)))
	LOGF("ITB Speech: key tap requested, virtual key %d", math.floor(n))
	return true
end

function ITBSpeech.repeatLast()
	local last = ITBSpeech.history[#ITBSpeech.history]
	ITBSpeech.histAt = nil
	if last then
		ITBSpeech.lastText = nil
		ITBSpeech.say(last)
	else
		ITBSpeech.say("Nothing to repeat")
	end
end

--[[
	2.11.45: EVERY LINE AGAIN, NOT JUST THE LAST ONE.

	    "when I pick and iland, the ceo will say a message, pressing up
	     and down arrows will say nothing and f8 and shift f8 also is
	     not reading it so, is there a way that I can reread the
	     message with up and down arrow before clicking enter to
	     continue?"

	F8 cannot reach any of these. It reads GetText ids the game fetched
	on the last frame, and none of this speech is a screen id: the CEO's
	words come from GetPilotDialog, which hands back a TEXT KEY the
	engine looks up itself (ceo.lua wraps it for exactly that reason),
	and a mech's "Vek are attacking" report is the mod's own sentence
	built from the board. Neither is on screen as text for F8 to find.

	What they do have in common is that the mod SPOKE them, and
	ITBSpeech.say has been keeping every line it speaks since 0.1.0. So
	nothing new needs capturing - the list simply needed a way to walk
	back through it. One mechanism, and it covers the CEO at the head
	office, a pilot mid-battle and the turn report alike.

	The cursor counts from the END: 1 is the most recent line. Speaking
	here goes straight to writeLine, so replaying does not itself become
	a history entry and the walk stays where he left it.
--]]
--[[
	2.11.47: A SCREEN'S OWN MESSAGES, NOT THE WHOLE SESSION.

	    "I don't know what happened, but picking an iland I got 100
	     messages I can downarrow through!!!!"

	Fair. 2.11.45 gave the head office arrows the whole history, and
	his 10:18 log is why that is a hundred: between the mod loading at
	10:16:43 and the office opening at 10:18:41 he deleted a profile,
	made a new one, crossed the hangar, set the difficulty and started
	a timeline, every step of it spoken. He asked to re-read the CEO,
	and got two minutes of his own session.

	So a caller can name where its screen began. sinceTotal is a value
	of histTotal taken when the screen opened, and the walk will not
	go back past it - the head office offers its own three or four
	lines and says so. Shift+F1 passes nothing and still walks
	everything, which is what it is for.
--]]
function ITBSpeech.historyMove(step, sinceTotal)
	local n = #ITBSpeech.history

	--[[
		How deep this walk may go. histTotal counts every line ever
		spoken, so the number said since the mark is the difference -
		clamped to what the list still holds, since the oldest may
		have been trimmed away under it.
	--]]
	if tonumber(sinceTotal) ~= nil then
		local since = (ITBSpeech.histTotal or 0) - tonumber(sinceTotal) + 1
		if since < 0 then since = 0 end
		if since < n then n = since end
	end

	if n == 0 then
		writeLine("i", (tonumber(sinceTotal) ~= nil)
			and "Nothing has been said on this screen"
			or "Nothing has been said yet")
		return
	end

	--[[
		2.11.48: and what is in the window, written down once.

		    "there are still 2 messages that I don't understand:
		     region is secured, and oldest message"

		The second is answered below. The first cannot be answered from
		a modloader.log at all: what the mod SPEAKS goes to the
		companion channel, and the log only carries what the mod
		decided, so a line he heard and did not expect leaves no trace
		here. The window he can walk is written out when he starts
		walking it, so the next log names every line in it and the
		stray one can be found rather than guessed at.
	--]]
	if ITBSpeech.histAt == nil then
		local bits, first = {}, #ITBSpeech.history - n + 1
		for i = #ITBSpeech.history, first, -1 do
			bits[#bits + 1] = tostring(ITBSpeech.history[i])
		end
		LOGF("ITB Speech: %d message(s) to walk%s: %s", n,
			(tonumber(sinceTotal) ~= nil) and " on this screen" or "",
			table.concat(bits, " | "):sub(1, 900))
	end

	local at = (ITBSpeech.histAt or 0) + step
	if at < 1 then
		at = 1
		if ITBSpeech.histAt == 1 then
			--[[
				2.11.48: plain words at the ends of the walk.

				"Oldest message" and "Newest message" named a position
				in a list he cannot see, which told him nothing about
				what had just happened - he had asked to go further and
				nothing moved. These say that instead.
			--]]
			writeLine("i", "That was the last message.")
		end
	end
	if at > n then
		at = n
		if ITBSpeech.histAt == n then
			writeLine("i", "That was the first message.")
			return
		end
	end
	ITBSpeech.histAt = at

	--[[
		Counted the way he will hear it: 1 of 4 is the newest. The
		position is counted back from the END OF THE LIST, not from
		the end of the window - n is how far this walk may go, which
		is a smaller number on a screen that named its own start.
	--]]
	writeLine("i", string.format("%d of %d. %s", at, n,
		ITBSpeech.history[#ITBSpeech.history - at + 1]))
end

-- ---------------------------------------------------------- descriptions

local WINDOW_NAMES = {
	Escape_Title              = "Menu",
	Button_Hangar_Start       = "New game",
	Hangar_Select             = "Squad selection",
	Customize_Instructions    = "Customise squad",
	Hangar_Achievements_Title = "Achievements",
	Hangar_Pilot              = "Pilot selection",
	Toggle_NewEquipment       = "Difficulty settings",
	Customize_Title           = "Mech colour",
	Options_Title             = "Options",
	Language_Title            = "Language",
	Hotkeys_Title             = "Hotkeys",
	Profile_Title             = "Profile selection",
	New_Profile_Title         = "New profile confirmation",
	Delete_Confirm_Title      = "Delete profile confirmation",
	Stats_Header              = "Statistics",
	NewGame_Confirm_Title     = "New game confirmation",
	Abandon_Confirm_Title     = "Abandon timeline confirmation",
	Unit_Status_Title         = "Unit status",
	Pod_Title                 = "Time pod",
	Reward_Title              = "Reward",
	Button_Editor_Exit        = "Map editor",
}

--[[
	Is a panel covering the mission?

	The results screen, a recovered pod, the pause menu and so on all appear
	while the mission is still running, so "in a mission" is not enough to
	decide who owns the arrow keys. In the 0.58.0 session the board kept
	them on the results screen and the text browser never got a turn.
--]]
--[[
	Ctrl is a second layer of keys, not a copy of the first.

	A key hook sees the key without its modifiers, so Ctrl+T used to do
	exactly what T does. Ctrl now has commands of its own, which roughly
	means "the bigger version" of the plain key: a whole row instead of one
	tile, a jump across the board instead of a step.
--]]
local function ctrlHeld()
	local ok, down = pcall(function() return sdlext.isCtrlDown() end)
	return ok and down == true
end

local function overlayShowing()
	-- A panel the mod does not have a module for still owns the keys.
	if ITBScreens and ITBScreens.panelVisible() then return true end

	local overlays = {
		"ITBMissionEnd", "ITBPod", "ITBGameOver", "ITBTips",
		"ITBPauseMenu", "ITBMechScreen", "ITBOptions",
	}
	for _, name in ipairs(overlays) do
		local m = rawget(_G, name)
		if type(m) == "table" and m.active then return true end
	end

	local dialog = rawget(_G, "ITBDialog")
	if type(dialog) == "table" and dialog.isOpen and dialog.isOpen() then return true end

	return false
end

local function inMission()
	return Board ~= nil
		and GetCurrentMission ~= nil
		and GetCurrentMission() ~= nil
end

--[[
	The island list, read from RegionData. Confirmed present on the island
	selection screen: island0..island3 each with corporation, id, secured.
	The per-sector mission data only appears once an island is entered, so
	that is reported separately when available.
--]]
local CORP_NAMES = {
	Corp_Grass   = "Archive",
	Corp_Desert  = "Detritus",
	Corp_Snow    = "Pinnacle",
	Corp_Factory = "R S T",
}

function ITBSpeech.readIslands()
	local rd = rawget(_G, "RegionData")
	if type(rd) ~= "table" then
		ITBSpeech.say("No island data available")
		return
	end

	local lines = {}
	for i = 0, 3 do
		local isl = rd["island" .. i]
		if type(isl) == "table" then
			local corp = tostring(isl.corporation or "unknown")
			lines[#lines + 1] = string.format("Island %d, %s, %s",
				i + 1,
				CORP_NAMES[corp] or corp,
				isl.secured and "secured" or "not secured")
		end
	end

	if #lines == 0 then
		ITBSpeech.say("No islands listed")
	else
		ITBSpeech.say(table.concat(lines, ". "))
	end
end

--[[
	Squad readout from SquadData, which holds mech type, weapons, health
	and pilot tables for each of the three mechs.
--]]
function ITBSpeech.readSquad()
	local sd = rawget(_G, "SquadData")
	if type(sd) ~= "table" then
		ITBSpeech.say("No squad data available")
		return
	end

	local lines = {}
	for i = 0, 2 do
		local p = sd["pawn" .. i]
		if type(p) == "table" then
			local bit = string.format("Mech %d, %s, health %s of %s",
				i + 1, tostring(p.type),
				tostring(p.health), tostring(p.max_health))
			if p.primary then
				bit = bit .. ", weapon " .. tostring(p.primary)
			end
			lines[#lines + 1] = bit
		end
	end

	if sd.money ~= nil then
		lines[#lines + 1] = "reputation " .. tostring(sd.money)
	end
	if sd.cores ~= nil then
		lines[#lines + 1] = "cores " .. tostring(sd.cores)
	end

	if #lines == 0 then
		ITBSpeech.say("No mechs in squad data")
	else
		ITBSpeech.say(table.concat(lines, ". "))
	end
end

local function screenName()
	if sdlext.isConsoleOpen() then return "Console" end
	if sdlext.isMainMenu()    then return "Main menu" end
	if sdlext.isHangar()      then return "Hangar" end
	if sdlext.isGame() then
		return inMission() and "Mission" or "Island map"
	end
	return "Unknown screen"
end

local function describeSituation()
	local parts = { screenName() }

	local ow = ITBSpeech.openWindow
	if ow and ow.id then
		parts[#parts + 1] = (WINDOW_NAMES[ow.id] or tostring(ow.id)) .. " open"
	end

	if inMission() then
		local size = Board:GetSize()
		parts[#parts + 1] = string.format("board %d by %d", size.x, size.y)

		pcall(function()
			parts[#parts + 1] = (Game:GetTeamTurn() == TEAM_PLAYER)
				and "your turn" or "enemy turn"
		end)

		parts[#parts + 1] = string.format("%d mechs, %d vek",
			#extract_table(Board:GetPawns(TEAM_MECH)),
			#extract_table(Board:GetPawns(TEAM_ENEMY)))

		if ITBBoard and ITBBoard.cursor then
			parts[#parts + 1] = "cursor " .. ITBBoard.label(ITBBoard.cursor)
		end
		if ITBWeapons and ITBWeapons.isActive() then
			parts[#parts + 1] = ITBWeapons.modeWord()
		end
	end

	return table.concat(parts, ". ")
end

-- ----------------------------------------------------- start the companion

--[[
	Start the companion without leaving a console window on screen.

	Earlier versions ran `start "" /B powershell ...` through io.popen.
	/B makes the child share the parent's console, and because the game is
	a GUI process with no console, Windows created one - which then stayed
	open for the entire session because PowerShell remained attached to it.

	wscript runs the launcher with window style 0, which is genuinely
	hidden, and cmd exits immediately instead of hosting the companion.
--]]
--[[
	Start the companion once per game session.

	The mod loader loads mods twice - at the main menu and again when a game
	starts - so this ran twice in the 0.28.0 session and two companions read
	the same file, speaking every line twice. The flag is a global, which
	survives the reload, and the companion itself also refuses to start a
	second copy.
--]]
local function startCompanion()
	if rawget(_G, "ITB_COMPANION_STARTED") then
		LOG("ITB Speech: companion already started for this session")
		return true
	end
	_G.ITB_COMPANION_STARTED = true

	local cmd = string.format('start "" wscript.exe //nologo "%s"', LAUNCHER)

	local ok, handle = pcall(io.popen, cmd)
	if ok and handle then
		pcall(function() handle:close() end)
		LOG("ITB Speech: companion launch requested via hidden launcher")
		return true
	end

	LOG("ITB Speech: could not launch companion - run start_speech.cmd manually")
	return false
end

-- ---------------------------------------------------------------- wiring

function speechMod:init(options)
	-- The game's archive is open during initialisation and closed before
	-- loading, so the interface image names have to be taken here.
	pcall(function()
		require(self.scriptPath .. "uiscan")
		ITBUiScan.capturePaths()
	end)

	--[[
		2.10.64 called reportKeyClashes here, where hotkeys.lua has not
		been required yet - see the note at the call that replaced this,
		next to "hotkeys module loaded" in load().
	--]]

	LOG("ITB Speech 2.17.0: initialization successful")
end

--[[
	EVERY HOOK WAS BEING INSTALLED TWICE.

	1.95.0, and this is the cause of a whole family of "it did it twice"
	and "the key did nothing" faults rather than one bug.

	The mod loader calls init() once and load() AGAIN for every load of a
	profile or game. The 8 October log is explicit:

	    20:53:30  --------LOADING MODS--------
	    20:53:32  ITB Speech: loading successful (1.94.0)
	    20:54:21  --------LOADING MODS--------
	    20:54:21  ITB Speech: loading successful (1.94.0)

	Each module is required and install()ed in here, and nearly all of
	them subscribe to a frame hook or a key hook when installed. Loaded
	twice, every one of those subscriptions exists twice, so one press of
	a key runs its handler twice over. That is visible in the same log:

	    20:57:51  ITB Weapons: Undo Move pressed. Combat Mech at (5,5) ...
	    20:57:51  ITB Weapons: Undo Move pressed. Combat Mech at (5,5) ...

	Only three of the thirty-three modules guarded against it - board,
	ceo and mechscreen, each after a bug of its own. The guard belongs
	here instead, where there is one of it rather than thirty-three.

	Nothing is lost by skipping the second pass: the first one has already
	required every module and installed every hook, and the mod works from
	it - the main menu is announced before the second load ever happens.
	Anything that must react to a new game does so through the hooks that
	are already live, not by being installed again.
--]]
function speechMod:load(options, version)
	local f = io.open(CHANNEL, "wb")
	if f then f:close() end
	ITBSpeech.seq = 0

	if ITBSpeech.modulesInstalled then
		LOG("ITB Speech: modules are already installed, so this second load "
			.. "is ignored - installing them again would double every hook")
		return
	end
	ITBSpeech.modulesInstalled = true

	--[[
		2.17.0: THE REVIEW BUFFERS SEE EVERY KEY BEFORE ANY SCREEN DOES.

		The screens take an arrow without asking whether Ctrl is down, so
		the test has to come before all of them. It takes a key only when
		it reads something with it; otherwise nothing changes.
	--]]
	sdlext.addPreKeyDownHook(function(keycode)
		if ITBScreenBuffers == nil then return false end
		local ok, taken = pcall(ITBScreenBuffers.key, keycode)
		return ok and taken == true
	end)

	--[[
		THE LOADER'S OWN DIALOG COMES FIRST.

		2.13.4, from the first launch of a fresh install:

		    "I got a message create a new profile, I pressed enter
		     nothing happened, I used ocr I found this message that I
		     need to click it before creating the profile"

		The mod loader shows two dialogs the first time it runs - "New
		Mode - Debug Mode" and "News" - each with OK and GOT IT, DON'T
		TELL ME AGAIN. They are modal and sit on top of everything,
		including the profile screen that opened behind them. loaderui
		saw both and logged their buttons; what it could not do was get
		a key, so Enter went to profiles.lua, which clicked Create New
		Profile four times against a modal covering it.

		sdlext runs pre-key-down hooks in registration order, and
		loaderui is required below, after thirty of the thirty-one
		modules that take keys. So this is registered here instead,
		before any module exists, and it is the only hook that needs to
		know: while the loader's dialog is up it owns the keyboard, and
		every other module is shut out without being changed.

		Thirty modules edited to stand down would be thirty chances to
		miss one, and the next dialog would find the one that was
		missed.

		It returns false whenever no such dialog is open, which is
		almost always, so nothing else behaves differently.
	--]]
	sdlext.addPreKeyDownHook(function(keycode)
		local taken = false
		pcall(function()
			if ITBLoaderUi == nil or ITBLoaderUi.isOpen == nil then return end
			if not ITBLoaderUi.isOpen() then return end
			taken = ITBLoaderUi.handleKey(keycode) == true
		end)
		return taken
	end)

	-- Board layer lives in its own file, per the modular structure in the
	-- brief. require() with a mod-relative path is how the loader's own
	-- extensions do it (easyEdit/scripts/init.lua).
	--[[
		2.10.0: the rule every action in this mod is held to - the game
		decides what is legal, the mod advises, presses and reports. Its
		header is the whole statement; rules_test.py enforces it.
	--]]
	--[[
		2.11.53: FIRST, SO IT SEES THE KEYS THE MOD ITSELF EATS.

		2.11.52 registered the probe after islandmap and his 15:25 log
		shows what that was worth: twenty-six presses recorded and not
		one of up, left or right among them. islandmap's hook runs
		first and returns true for the arrows, so the probe was never
		offered the keys that matter most. The two "down" presses it
		DID see were at 15:25:04 and :06, while a tutorial box had the
		map standing aside.

		It takes no key and returns false always, so there is nothing
		to lose by putting it in front of everything.
	--]]
	local okMp, errMp = pcall(function()
		require(self.scriptPath .. "mapprobe")
		ITBMapProbe.install()
	end)
	if okMp then
		LOG("ITB Speech: mapprobe module loaded")
	else
		LOGF("ITB Speech: mapprobe module FAILED to load: %s", tostring(errMp))
	end

	--[[
		2.13.26: FIRST, BECAUSE EVERY SCREEN ASKS IT WHERE TO POINT.

		aim.lua holds the chain - button registry, Box, Location, drawn
		picture, then the measurement through its own anchor - and the
		registry of screens that Shift+F11 reports on. The screen modules
		register themselves as they are required, so this has to be in
		place before any of them.
	--]]
	local okAim, errAim = pcall(function()
		require(self.scriptPath .. "aim")
		ITBAim.install()
	end)
	if okAim then
		LOG("ITB Speech: aim module loaded")
	else
		LOGF("ITB Speech: aim module FAILED to load: %s", tostring(errAim))
	end

	local okAct, errAct = pcall(function()
		require(self.scriptPath .. "act")
	end)
	if okAct then
		LOG("ITB Speech: act module loaded")
	else
		LOGF("ITB Speech: act module FAILED to load: %s", tostring(errAct))
	end

	local okBoard, errBoard = pcall(function()
		require(self.scriptPath .. "board")
	end)
	if okBoard then
		LOG("ITB Speech: board module loaded")
	else
		LOGF("ITB Speech: board module FAILED to load: %s", tostring(errBoard))
	end

	local okDep, errDep = pcall(function()
		require(self.scriptPath .. "deploy")
		ITBDeploy.install()
	end)
	if okDep then
		LOG("ITB Speech: deploy module loaded")
	else
		LOGF("ITB Speech: deploy module FAILED to load: %s", tostring(errDep))
	end

	local okWeap, errWeap = pcall(function()
		require(self.scriptPath .. "weapons")
	end)
	if okWeap then
		LOG("ITB Speech: weapons module loaded")
	else
		LOGF("ITB Speech: weapons module FAILED to load: %s", tostring(errWeap))
	end

	local okSt, errSt = pcall(function()
		require(self.scriptPath .. "screentext")
		ITBScreenText.install()
	end)
	if okSt then
		LOG("ITB Speech: screentext module loaded")
	else
		LOGF("ITB Speech: screentext module FAILED to load: %s", tostring(errSt))
	end

	local okDlg, errDlg = pcall(function()
		require(self.scriptPath .. "dialog")
		ITBDialog.install()
	end)
	if okDlg then
		LOG("ITB Speech: dialog module loaded")
	else
		LOGF("ITB Speech: dialog module FAILED to load: %s", tostring(errDlg))
	end

	local okGo, errGo = pcall(function()
		require(self.scriptPath .. "gameover")
		ITBGameOver.install()
	end)
	if okGo then
		LOG("ITB Speech: gameover module loaded")
	else
		LOGF("ITB Speech: gameover module FAILED to load: %s", tostring(errGo))
	end

	local okHg, errHg = pcall(function()
		require(self.scriptPath .. "hangar")
		ITBHangar.install()
	end)
	if okHg then
		LOG("ITB Speech: hangar module loaded")
	else
		LOGF("ITB Speech: hangar module FAILED to load: %s", tostring(errHg))
	end

	local okSq, errSq = pcall(function()
		require(self.scriptPath .. "squadselect")
		ITBSquadSelect.install()
	end)
	if okSq then
		LOG("ITB Speech: squadselect module loaded")
	else
		LOGF("ITB Speech: squadselect module FAILED to load: %s", tostring(errSq))
	end

	local okDf, errDf = pcall(function()
		require(self.scriptPath .. "difficulty")
		ITBDifficulty.install()
	end)
	if okDf then
		LOG("ITB Speech: difficulty module loaded")
	else
		LOGF("ITB Speech: difficulty module FAILED to load: %s", tostring(errDf))
	end

	local okPs, errPs = pcall(function()
		require(self.scriptPath .. "pilotselect")
		ITBPilotSelect.install()
	end)
	if okPs then
		LOG("ITB Speech: pilotselect module loaded")
	else
		LOGF("ITB Speech: pilotselect module FAILED to load: %s", tostring(errPs))
	end

	local okMs, errMs = pcall(function()
		require(self.scriptPath .. "mechscreen")
		ITBMechScreen.install()
	end)
	if okMs then
		LOG("ITB Speech: mechscreen module loaded")
	else
		LOGF("ITB Speech: mechscreen module FAILED to load: %s", tostring(errMs))
	end

	--[[
		Loaded BEFORE the world map, and that is the whole point.

		Key hooks answer in the order they are installed, and the world
		map owns the keys in this game state. The Island Unlocked panel
		sits on top of it and is modal, so Enter has to reach the panel
		rather than the map underneath - which it did not, three times
		over, in the session that found this.
	--]]
	local okIu, errIu = pcall(function()
		require(self.scriptPath .. "islandunlock")
		ITBIslandUnlock.install()
	end)
	if okIu then
		LOG("ITB Speech: islandunlock module loaded")
	else
		LOGF("ITB Speech: islandunlock module FAILED to load: %s", tostring(errIu))
	end

	local okWm, errWm = pcall(function()
		require(self.scriptPath .. "worldmap")
		ITBWorldMap.install()
	end)
	if okWm then
		LOG("ITB Speech: worldmap module loaded")
	else
		LOGF("ITB Speech: worldmap module FAILED to load: %s", tostring(errWm))
	end

	local okCeo, errCeo = pcall(function()
		require(self.scriptPath .. "ceo")
		ITBCeo.install()
	end)
	if okCeo then
		LOG("ITB Speech: ceo module loaded")
	else
		LOGF("ITB Speech: ceo module FAILED to load: %s", tostring(errCeo))
	end

	-- 2.14.0: before the screens that use it. A screen without it keeps
	-- working; Ctrl with an arrow then does what the arrow alone does.
	local okBu, errBu = pcall(function()
		require(self.scriptPath .. "buffers")
	end)
	if okBu then
		LOG("ITB Speech: buffers module loaded")
	else
		LOGF("ITB Speech: buffers module FAILED to load: %s", tostring(errBu))
	end

	-- 2.16.0: and the fight's own set of them.
	local okBb, errBb = pcall(function()
		require(self.scriptPath .. "boardbuffers")
	end)
	if okBb then
		LOG("ITB Speech: boardbuffers module loaded")
	else
		LOGF("ITB Speech: boardbuffers module FAILED to load: %s", tostring(errBb))
	end

	local okIm, errIm = pcall(function()
		require(self.scriptPath .. "islandmap")
		ITBIslandMap.install()
	end)
	if okIm then
		LOG("ITB Speech: islandmap module loaded")
	else
		LOGF("ITB Speech: islandmap module FAILED to load: %s", tostring(errIm))
	end


	local okPm, errPm = pcall(function()
		require(self.scriptPath .. "pausemenu")
		ITBPauseMenu.install()
	end)
	if okPm then
		LOG("ITB Speech: pausemenu module loaded")
	else
		LOGF("ITB Speech: pausemenu module FAILED to load: %s", tostring(errPm))
	end

	local okTr, errTr = pcall(function()
		require(self.scriptPath .. "turnreport")
	end)
	if okTr then
		LOG("ITB Speech: turnreport module loaded")
	else
		LOGF("ITB Speech: turnreport module FAILED to load: %s", tostring(errTr))
	end

	local okMe, errMe = pcall(function()
		require(self.scriptPath .. "missionend")
		ITBMissionEnd.install()
	end)
	if okMe then
		LOG("ITB Speech: missionend module loaded")
	else
		LOGF("ITB Speech: missionend module FAILED to load: %s", tostring(errMe))
	end

	local okSt2, errSt2 = pcall(function()
		require(self.scriptPath .. "stats")
	end)
	if okSt2 then
		LOG("ITB Speech: stats module loaded")
	else
		LOGF("ITB Speech: stats module FAILED to load: %s", tostring(errSt2))
	end

	local okTm, errTm = pcall(function()
		require(self.scriptPath .. "testmech")
		ITBTestMech.install()
	end)
	if okTm then
		LOG("ITB Speech: testmech module loaded")
	else
		LOGF("ITB Speech: testmech module FAILED to load: %s", tostring(errTm))
	end

	local okOp, errOp = pcall(function()
		require(self.scriptPath .. "options")
		ITBOptions.install()
	end)
	if okOp then
		LOG("ITB Speech: options module loaded")
	else
		LOGF("ITB Speech: options module FAILED to load: %s", tostring(errOp))
	end

	--[[
		2.13.28: the language window, which is drawn over the options one
		and had no reader at all - his 15:42 log has the window opening,
		all eighteen of its strings reaching the mod, and nothing said.
		Loaded after options so that options' own visible() can see
		ITBLanguage.active and stand aside.
	--]]
	local okLang, errLang = pcall(function()
		require(self.scriptPath .. "languagewindow")
		ITBLanguage.install()
	end)
	if okLang then
		LOG("ITB Speech: language window module loaded")
	else
		LOGF("ITB Speech: language window module FAILED to load: %s",
			tostring(errLang))
	end

	--[[ The Customize Squad screen, which the hangar's Edit Squad opens. --]]
	local okCu, errCu = pcall(function()
		require(self.scriptPath .. "customize")
		ITBCustomize.install()
	end)
	if okCu then
		LOG("ITB Speech: customize module loaded")
	else
		LOGF("ITB Speech: customize module FAILED to load: %s",
			tostring(errCu))
	end

	--[[ The Hotkeys screen, which Options reaches through Edit Hotkeys. --]]
	local okHs, errHs = pcall(function()
		require(self.scriptPath .. "hotkeyscreen")
		ITBHotkeyScreen.install()
	end)
	if okHs then
		LOG("ITB Speech: hotkeyscreen module loaded")
	else
		LOGF("ITB Speech: hotkeyscreen module FAILED to load: %s",
			tostring(errHs))
	end

	local okMm, errMm = pcall(function()
		require(self.scriptPath .. "mainmenu")
		ITBMainMenu.install()
	end)
	if okMm then
		LOG("ITB Speech: mainmenu module loaded")
	else
		LOGF("ITB Speech: mainmenu module FAILED to load: %s", tostring(errMm))
	end

	local okPr, errPr = pcall(function()
		require(self.scriptPath .. "profiles")
		ITBProfiles.install()
	end)
	if okPr then
		LOG("ITB Speech: profiles module loaded")
	else
		LOGF("ITB Speech: profiles module FAILED to load: %s", tostring(errPr))
	end

	local okTp, errTp = pcall(function()
		require(self.scriptPath .. "tips")
		ITBTips.install()
	end)
	if okTp then
		LOG("ITB Speech: tips module loaded")
	else
		LOGF("ITB Speech: tips module FAILED to load: %s", tostring(errTp))
	end

	local okPd, errPd = pcall(function()
		require(self.scriptPath .. "pod")
		ITBPod.install()
	end)
	if okPd then
		LOG("ITB Speech: pod module loaded")
	else
		LOGF("ITB Speech: pod module FAILED to load: %s", tostring(errPd))
	end

	--[[
		The promotion panel. It is modal, and until it is answered the
		island's own buttons underneath cannot be used at all.
	--]]
	local okPr, errPr = pcall(function()
		require(self.scriptPath .. "promotion")
		ITBPromotion.install()
	end)
	if okPr then
		LOG("ITB Speech: promotion module loaded")
	else
		LOGF("ITB Speech: promotion module FAILED to load: %s", tostring(errPr))
	end

	local okSt3, errSt3 = pcall(function()
		require(self.scriptPath .. "store")
		ITBStore.install()
	end)
	if okSt3 then
		LOG("ITB Speech: store module loaded")
	else
		LOGF("ITB Speech: store module FAILED to load: %s", tostring(errSt3))
	end

	--[[
		2.13.35: the memory probe. A diagnostic, on Shift+F4, that reads
		the Game object through memedit and reports whether the island's
		region table is in there. It installs no hooks and touches no
		screen, so it loads last among the readers and a failure here
		costs nothing else.
	--]]
	local okMp, errMp = pcall(function()
		require(self.scriptPath .. "memprobe")
		ITBMemProbe.install()
	end)
	if okMp then
		LOG("ITB Speech: memprobe module loaded")
	else
		LOGF("ITB Speech: memprobe module FAILED to load: %s", tostring(errMp))
	end

	-- 2.15.0: the game's own frame, for when the desktop capture is black.
	-- After memprobe, whose way of opening memedit it uses.
	local okGp, errGp = pcall(function()
		require(self.scriptPath .. "gamepicture")
	end)
	if okGp then
		LOG("ITB Speech: gamepicture module loaded")
	else
		LOGF("ITB Speech: gamepicture module FAILED to load: %s", tostring(errGp))
	end

	local okRw, errRw = pcall(function()
		require(self.scriptPath .. "reward")
		ITBReward.install()
	end)
	if okRw then
		LOG("ITB Speech: reward module loaded")
	else
		LOGF("ITB Speech: reward module FAILED to load: %s", tostring(errRw))
	end

	local okNp, errNp = pcall(function()
		require(self.scriptPath .. "newprofile")
		ITBNewProfile.install()
	end)
	if okNp then
		LOG("ITB Speech: newprofile module loaded")
	else
		LOGF("ITB Speech: newprofile module FAILED to load: %s", tostring(errNp))
	end

	local okTu, errTu = pcall(function()
		require(self.scriptPath .. "tutorialprompt")
		ITBTutorialPrompt.install()
	end)
	if okTu then
		LOG("ITB Speech: tutorialprompt module loaded")
	else
		LOGF("ITB Speech: tutorialprompt module FAILED to load: %s", tostring(errTu))
	end

	local okMc, errMc = pcall(function()
		require(self.scriptPath .. "modcontent")
		ITBModContent.install()
	end)
	if okMc then
		LOG("ITB Speech: modcontent module loaded")
	else
		LOGF("ITB Speech: modcontent module FAILED to load: %s", tostring(errMc))
	end

	local okLu, errLu = pcall(function()
		require(self.scriptPath .. "loaderui")
		ITBLoaderUi.install()
	end)
	if okLu then
		LOG("ITB Speech: loaderui module loaded")
	else
		LOGF("ITB Speech: loaderui module FAILED to load: %s", tostring(errLu))
	end

	local okAch, errAch = pcall(function()
		require(self.scriptPath .. "achievements")
		ITBAchievements.install()
	end)
	if okAch then
		LOG("ITB Speech: achievements module loaded")
	else
		LOGF("ITB Speech: achievements module FAILED to load: %s",
			tostring(errAch))
	end

	local okSc, errSc = pcall(function()
		require(self.scriptPath .. "screens")
	end)
	if okSc then
		LOG("ITB Speech: screens module loaded")
	else
		LOGF("ITB Speech: screens module FAILED to load: %s", tostring(errSc))
	end

	local okUb, errUb = pcall(function()
		require(self.scriptPath .. "uibuttons")
		ITBUiButtons.load()
	end)
	if okUb then
		LOG("ITB Speech: uibuttons module loaded")
	else
		LOGF("ITB Speech: uibuttons module FAILED to load: %s", tostring(errUb))
	end

	local okUp, errUp = pcall(function()
		require(self.scriptPath .. "uiprobe")
		ITBUiProbe.install()
	end)
	if okUp then
		LOG("ITB Speech: uiprobe module loaded")
	else
		LOGF("ITB Speech: uiprobe module FAILED to load: %s", tostring(errUp))
	end

	local okUi, errUi = pcall(function()
		require(self.scriptPath .. "uiscan")
		ITBUiScan.install()
	end)
	if okUi then
		LOG("ITB Speech: uiscan module loaded")
	else
		LOGF("ITB Speech: uiscan module FAILED to load: %s", tostring(errUi))
	end

	local okMw, errMw = pcall(function()
		require(self.scriptPath .. "mechwatch")
		ITBMechWatch.install()
	end)
	if okMw then
		LOG("ITB Speech: mechwatch module loaded")
	else
		LOGF("ITB Speech: mechwatch module FAILED to load: %s", tostring(errMw))
	end

	local okHk, errHk = pcall(function()
		require(self.scriptPath .. "hotkeys")
		ITBHotkeys.install()
	end)
	if okHk then
		LOG("ITB Speech: hotkeys module loaded")

		--[[
			2.13.4: AND THE CLASH REPORT, WHICH HAD NEVER RUN ONCE.

			2.10.64 added reportKeyClashes to say which plain mod letter
			lands on a key the game already uses, read from the player's
			own Settings.hotkeys rather than from my memory of them. It
			was called from init(), at line 1284 - about twenty-three
			seconds before this line, where hotkeys.lua is required.

			So ITBHotkeys was nil every time, the call sat inside a
			pcall, and nothing was logged or raised. Across every log
			there has never been one clash line. The check that was
			meant to catch "that key is already the game's" has been
			dead since the day it was written, which is exactly the
			check a public release needs most: other players have other
			bindings.

			Called here instead, where the module exists. Once per
			session, because the loader calls load() again for every
			profile and game load and this is a report, not a hook.

			HOTKEY and Settings come from the game rather than from the
			mod, so if they are not up yet the report says so and tries
			again on the next load rather than staying silent.
		--]]
		if not ITBSpeech.clashesReported then
			local okRep = pcall(function()
				if ITBHotkeys and ITBHotkeys.reportKeyClashes then
					ITBHotkeys.reportKeyClashes()
					ITBSpeech.clashesReported = true
				end
			end)
			if not okRep then
				LOG("ITB Speech: the key clash report could not be made "
					.. "this time; it will be tried again on the next load")
			end
		end
	else
		LOGF("ITB Speech: hotkeys module FAILED to load: %s", tostring(errHk))
	end

	startCompanion()

	modApi:scheduleHook(1500, function()
		ITBSpeech.say("Into the Breach accessibility ready. "
			.. "F7 tests speech. In a mission, arrow keys move the board cursor.")
	end)

	--[[
		Control stops the speech, as it does everywhere else.

		A screen reader does that itself, but SAPI does not - and SAPI is
		what speaks before JAWS has started, when there is nothing else
		listening. Watched rather than taken, so the game still gets the
		key and its own overlay still works.
	--]]
	sdlext.addPreKeyDownHook(function(keycode)
		if keycode == SDLKeycodes.CTRL_LEFT or keycode == SDLKeycodes.CTRL_RIGHT then
			pcall(ITBSpeech.silence)
		end
		return false
	end)

	--[[
		2.10.1: EVERY PRESS LEAVES A LINE.

		The 2.10.0 deployment log is the argument for this. Five minutes
		of play, a player pressing arrows and Enter, and the log contains
		nothing but the game's own drawing hooks - so afterwards there was
		no way to tell whether the mod had swallowed the key, refused it
		silently, or never been handed it at all. Three different bugs,
		one identical trace, and no way to choose between them without
		guessing. He has asked me more than once not to guess.

		So the mod now records what it was handed and what it believed at
		the time. The keys that fire constantly while reading the board -
		the arrows and the modifiers - are left out, or the log would be
		nothing else; everything that acts is in.
	--]]
	local QUIET_KEYS = {
		[SDLKeycodes.SHIFT_LEFT] = true, [SDLKeycodes.SHIFT_RIGHT] = true,
		[SDLKeycodes.CTRL_LEFT]  = true, [SDLKeycodes.CTRL_RIGHT]  = true,
		[SDLKeycodes.ALT_LEFT]   = true, [SDLKeycodes.ALT_RIGHT]   = true,
	}

	local function tracePress(keycode)
		if QUIET_KEYS[keycode] then return end

		local depMod, depGame, weap, dlg, cur = "-", "-", "-", "-", "-"
		pcall(function()
			if ITBDeploy then
				depMod  = tostring(ITBDeploy.active == true)
				depGame = tostring(ITBDeploy.isActive())
			end
			if ITBWeapons then weap = tostring(ITBWeapons.isActive()) end
			if ITBDialog  then dlg  = tostring(ITBDialog.isOpen())    end
			if ITBBoard and ITBBoard.cursor then
				cur = string.format("(%d,%d)",
					ITBBoard.cursor.x, ITBBoard.cursor.y)
			end
		end)

		LOGF("ITB Key: %s | mission %s | deploy game=%s mod=%s | "
			.. "weapons %s | dialog %s | cursor %s",
			tostring(keycode), tostring(inMission()),
			depGame, depMod, weap, dlg, cur)
	end

	sdlext.addPreKeyDownHook(function(keycode)
		if sdlext.isConsoleOpen() then return false end

		--[[
			2.11.78: WHEN HE LAST TOUCHED A KEY.

			An announcement that answers a key press should cut off
			whatever is still being said, because he is waiting for the
			answer. An announcement the GAME caused should queue behind
			what is already speaking, because nothing is waiting on it.

			Telling the two apart needs one number: the moment of the
			last press. Recorded here, before tracePress, so the quiet
			keys count too - a key the log ignores is still a key he
			pressed.
		--]]
		ITBSpeech.lastKeyAt = os.clock()

		pcall(tracePress, keycode)

		-- Global keys, available everywhere.
		--[[
			2.11.45: F1 repeats the last line, and the two beside it
			walk further back.

			Shift and Control rather than the arrows, because the
			arrows belong to the board during a mission - which is
			exactly when a pilot's line gets buried. ceo.lua gives the
			arrows this job on the head office screen, where nothing
			else wants them.
		--]]
		if keycode == SDLKeycodes.F1 and sdlext.isShiftDown() then
			ITBSpeech.historyMove(1)               return true
		elseif keycode == SDLKeycodes.F1 and ctrlHeld() then
			ITBSpeech.historyMove(-1)              return true
		elseif keycode == SDLKeycodes.F1 then
			ITBSpeech.repeatLast()                 return true
		elseif keycode == SDLKeycodes.F2 and sdlext.isShiftDown() then
			--[[
				2.11.54: hand the island map's arrows to the game, so
				the probe can see what the GAME does with them rather
				than what the mod does. A diagnostic; off by default.
			--]]
			if ITBMapProbe then ITBMapProbe.toggle()
			else ITBSpeech.say("The map probe did not load") end
			return true
		elseif keycode == SDLKeycodes.F2 then
			ITBSpeech.say(describeSituation())     return true
		elseif keycode == SDLKeycodes.F3 then
			ITBSpeech.silence()                    return true
		elseif keycode == SDLKeycodes.F10 and sdlext.isShiftDown() then
			-- What the game's own button registry says about this screen.
			if ITBUiProbe then ITBUiProbe.report()
			else ITBSpeech.say("UI probe not loaded") end
			return true

		elseif keycode == SDLKeycodes.F10 then
			-- What the game is drawing right now, and where.
			if ITBUiScan then ITBUiScan.report()
			else ITBSpeech.say("Interface scanner not loaded") end
			return true

		elseif keycode == SDLKeycodes.F9 then
			if sdlext.isShiftDown() then
				ITBSpeech.clickAtPointer()
			else
				ITBSpeech.screenshot()
			end
			return true
		elseif keycode == SDLKeycodes.F7 then
			if sdlext.isShiftDown() then
				ITBSpeech.dumpCompanionLog(40)
			else
				ITBSpeech.selfTest()
			end
			return true
		elseif keycode == SDLKeycodes.F8 then
			if ITBScreenText == nil then
				ITBSpeech.say("Screen reading not loaded")
			elseif sdlext.isShiftDown() then
				ITBScreenText.readScreen()       -- everything on screen
			else
				ITBScreenText.readLatest()       -- just the latest window
			end
			return true
		--[[
			2.10.63: THREE MORE BRANCHES THAT COULD NEVER RUN.

			Looking for the duplicate C binding he reported found this
			chain carrying a second copy of Shift+F10, F10 and F9, all
			below the first copy and all unreachable. Two were
			byte-identical and have gone. The third was not:

			    first copy   F9        screenshot
			                 Shift+F9  click at the pointer
			    second copy  F9        ITBScreenText.toggle()

			So the screen-text toggle has never once run from a key. It
			is on F11 now, which nothing else claims.
		--]]
		--[[
			2.13.48: F11 IS THE GAME'S, AND IT WAS NEVER OURS TO TAKE.

			"It is on F11 now, which nothing else claims" was wrong, and
			his new laptop's log is where it showed:

			    21:21:04  ITB Options: saved Fullscreen off
			    21:21:04  ITB Key: 1073741892
			    21:21:06  ITB Options: saved Fullscreen on
			    21:21:06  ITB Key: 1073741892
			    21:21:07  ITB Options: saved Fullscreen off

			1073741892 is F11, and the same log lists the game's own
			bindings with "1073741892=TOGGLE_FULLSCREEN" in them. So
			every press of the screen-text toggle also flipped the game
			in and out of full screen - and returning true from this
			handler does not stop it, as those three lines show.

			That is not a small thing to leave in place. A game in full
			screen is a game whose pixels a desktop screen capture comes
			back black for, which is the whole of the 1.32.0 note in
			speak.ps1: the top bar and the reactor pips stop reading and
			nothing says why. One stray F11 could do that for a whole
			session.

			The two actions move to the Shift of two keys whose Shift was
			free - F5 and F6 - and the clash check below now covers the
			function keys, so the log would have caught this itself.
		--]]
		elseif keycode == SDLKeycodes.F4 then
			--[[
				2.13.35: Shift+F4 is the memory probe.

				It asks one question - is the island's region table
				inside the Game object - and writes the answer to the
				log. It reads memory through memedit and writes nothing,
				which is why it sits on the Shift of the key that
				already means "diagnose". F1 to F11 are all taken and so
				are the Shift versions of F7 to F11; Steam owns F12.
			--]]
			if sdlext.isShiftDown() then
				--[[
					2.13.43: one key, two questions. On the mech screen
					Shift+F4 asks whether the game hands Lua a mech
					object; anywhere else it asks the island question.
					The keys are all taken, and the screen says plainly
					enough which question is meant.
				--]]
				if ITBMemProbe == nil then
					ITBSpeech.say("The memory probe did not load")
					return true
				end
				local onMech = false
				pcall(function()
					onMech = ITBMechScreen ~= nil
						and ITBMechScreen.isOpen ~= nil
						and ITBMechScreen.isOpen() == true
				end)
				if onMech then ITBMemProbe.mech()
				else ITBMemProbe.run() end
				return true
			end
			if ITBBoard then ITBBoard.diagnose()
			else ITBSpeech.say("Board module did not load") end
			return true
		elseif keycode == SDLKeycodes.F5 then
			--[[
				2.13.48: Shift+F5 is the screen-text toggle, off F11.
			--]]
			if sdlext.isShiftDown() then
				if ITBScreenText then ITBScreenText.toggle()
				else ITBSpeech.say("Screen text module did not load") end
				return true
			end
			ITBSpeech.readIslands()                return true
		elseif keycode == SDLKeycodes.F6 then
			--[[
				2.13.48: Shift+F6 is "what is the mod still guessing",
				off Shift+F11. It takes no action and changes nothing:
				it asks every registered screen which of its stops the
				game itself can place and which are still a
				measurement, and writes the answer to the log.
			--]]
			if sdlext.isShiftDown() then
				if ITBAim then ITBAim.reportAll()
				else ITBSpeech.say("The aim module did not load") end
				return true
			end
			-- Real numbers from the saved squad: health, move, weapons,
			-- pilots, cores and reputation.
			if ITBStats then ITBStats.speakSquad()
			else ITBSpeech.readSquad() end
			return true
		end

		-- While a Yes/No dialog is up, Enter and Escape belong to the game,
		-- which answers the dialog itself (Enter confirmed the end turn
		-- dialog in the 0.13.0 log). Nothing in this mod may take them -
		-- not targeting, not deployment.
		if ITBDialog ~= nil and ITBDialog.isOpen() then
			if keycode == SDLKeycodes.RETURN
				or keycode == SDLKeycodes.RETURN2
				or keycode == SDLKeycodes.ESCAPE then
				return false
			end
		end

		-- Board keys. Outside a mission they explain themselves rather
		-- than silently doing nothing, but only while in a run, so that
		-- typing on menus is never swallowed.
		local boardKeys = {
			[SDLKeycodes.i] = true, [SDLKeycodes.b] = true,
			[SDLKeycodes.u] = true, [SDLKeycodes.e] = true,
			[SDLKeycodes.t] = true, [SDLKeycodes.o] = true,
			[SDLKeycodes.w] = true, [SDLKeycodes.v] = true,
			[SDLKeycodes.c] = true, [SDLKeycodes.n] = true,
			[SDLKeycodes.k] = true, [SDLKeycodes.l] = true,
			[SDLKeycodes.g] = true,
			[SDLKeycodes.p] = true, [SDLKeycodes.y] = true,
			[SDLKeycodes.h] = true,
		}

		if not inMission() or ITBBoard == nil then
			if boardKeys[keycode] and sdlext.isGame() then
				ITBSpeech.say("Not in a mission. Press F4 for details.")
				return true
			end
			return false
		end

		--[[
			2.16.0: the review buffers of the fight. Ahead of deployment and
			of targeting because End and Home are theirs at any time; the
			page keys they leave alone while either of those is going on.
		--]]
		if ITBBoardBuffers ~= nil and ITBBoardBuffers.wants(keycode)
			and not overlayShowing() and ITBBoardBuffers.key(keycode) then
			return true
		end

		--[[
			Deployment owns the page keys and Enter while it is running.

			2.10.1: "while it is running" is the GAME's answer, not the
			mod's. This used to read ITBDeploy.active - a flag set only by
			a 600 ms scheduled hook inside the onDeploymentPhaseStart
			handler. When that chain did not complete, the flag stayed
			false, this branch was skipped, Enter fell through to a game
			that ignores it, and the player got silence with nothing in
			the log to show a key had even arrived. ready() asks the game
			whether deployment is in progress and treats the mod's flag as
			a widening of that answer, never as a veto.
		--]]
		if ITBDeploy ~= nil and ITBDeploy.ready() then
			-- The arrows roam the whole board; the page keys step through
			-- the landing tiles; Enter lands on the tile under the cursor.
			if keycode == SDLKeycodes.PAGEDOWN then
				ITBDeploy.next(1)                return true
			elseif keycode == SDLKeycodes.PAGEUP then
				ITBDeploy.next(-1)               return true
			elseif keycode == SDLKeycodes.RETURN
				or keycode == SDLKeycodes.RETURN2
				or keycode == SDLKeycodes.p then
				ITBDeploy.placeHere()            return true
			elseif keycode == SDLKeycodes.k then
				-- 2.10.2: a mute, or the per-frame watcher would turn it
				-- straight back on.
				ITBDeploy.mute()
				ITBSpeech.say("Deployment navigation off")
				return true

			elseif keycode == SDLKeycodes.c or keycode == SDLKeycodes.n then
				-- These jump the cursor to the next mech or vek, which
				-- means nothing before the mechs are on the board, and it
				-- competed with A, S and D for "choosing".
				ITBSpeech.say("A, S and D choose which mech to place. "
					.. "The arrows move the cursor and Enter lands it.")
				return true
			end
			-- Every other key, including the game's own A S D and F G H
			-- for choosing which mech to land, passes through untouched.
		end

		-- While targeting or choosing a move the arrows still roam the whole
		-- board, so the map can be examined before committing. The page keys
		-- step through the game's own legal tiles, and Enter acts on
		-- whatever the cursor is on - saying why, when it cannot.
		if ITBWeapons ~= nil and ITBWeapons.isActive() then
			if keycode == SDLKeycodes.PAGEDOWN then
				if ITBWeapons.mode == "move" then ITBWeapons.nextMove(1)
				else ITBWeapons.nextTarget(1) end
				return true

			elseif keycode == SDLKeycodes.PAGEUP then
				if ITBWeapons.mode == "move" then ITBWeapons.nextMove(-1)
				else ITBWeapons.nextTarget(-1) end
				return true

			elseif keycode == SDLKeycodes.RETURN
				or keycode == SDLKeycodes.RETURN2 then
				if ITBWeapons.mode == "move" then ITBWeapons.moveHere()
				else ITBWeapons.fireHere() end
				return true

			elseif keycode == SDLKeycodes.k then
				ITBWeapons.cancel()             return true

			elseif keycode == SDLKeycodes.i then
				if not ITBWeapons.describeTargetFully() then
					ITBBoard.readCursor(true)
				end
				return true

			elseif keycode == SDLKeycodes.w then
				ITBWeapons.cycleWeapon()        return true
			end
			-- Anything else falls through to the normal board keys.
		end

		--[[
			Undo Move is the game's own key and stays the game's own key.

			The mod has never seen it, which left two problems. Its own
			record of "this mech has moved" was never cleared, and -
			worse - it had no way of knowing whether the undo actually
			landed. The game only offers Undo Move when its own interface
			is in the right state, and the mod moves a mech by calling
			FireWeapon directly rather than by driving that interface, so
			the undo can quietly do nothing. A player who believes the
			move was undone then moves a second time and spends the
			mech's turn, which is exactly what this looked like.

			So the key is watched and passed straight on: false here, the
			game still gets it, and the mod says afterwards what really
			happened.
		--]]
		--[[
			1.96.0: ONE module answers Shift, not two.

			Both this watcher and ITBHotkeys were handling the undo key,
			so one press produced three statements, two of which
			contradicted each other:

			    Cannon Mech has nothing to undo     (hotkeys, from the game)
			    Move undone                         (hotkeys, unconditional)
			    Cannon Mech did not move back ...   (this watcher, 800ms later)

			ITBHotkeys is the one that asks the game - Pawn:IsUndoPossible -
			so it keeps the key, and this duplicate is gone. The key still
			passes through to the game either way.
		--]]
		if keycode == 1073742049 or keycode == 1073742053 then   -- left/right shift
			return false
		end

		--[[
			2.10.39: ALT IS THE GAME'S, AND THE MOD ASKS NOTHING OF IT.

			2.10.38 read the screen while he held Alt, because that is
			the gesture the game names for its attack-order overlay.
			His 23:56 log is the answer to that experiment:

			    23:56:49  attack order scan (Alt held)
			    23:56:49  attack order probe - 3 vek on the board:
			              FireflyBoss boss at E4, Hornet at B3, Alpha
			              Scorpion at F3
			    23:56:49  attack order probe - no img/numbers sprite
			              was drawn, so the order badges are not made
			              of them

			The board was read correctly and the overlay was up. The
			engine paints those badges itself, with no artwork behind
			them, so there is nothing on screen for the scanner to
			find and no reason to look again every time he holds Alt.

			The order now comes from the enemy turn itself, in
			board.lua, where no key is involved at all. Alt goes
			straight to the game, as it always did.
		--]]
		--[[
			2.10.45: and now the mod reads what Alt put on the board.

			The key is still the game's and is still passed straight
			through - nothing is faked and nothing is pressed. While he
			holds it the game draws the order, and the companion reads
			the numbers off the board the same way it reads the shop's
			price badges. See ITBBoard.readOrderBadges.
		--]]
		if keycode == 1073742050 or keycode == 1073742054 then   -- left/right alt
			pcall(function()
				if ITBBoard and ITBBoard.readOrderBadges then
					ITBBoard.readOrderBadges("Alt held")
				end
			end)
			return false
		end

		-- A panel over the mission owns the keys instead; the text browser
		-- reads it.
		if overlayShowing() then return false end

		--[[
			Shift plus the arrows reaches the screen's own buttons.

			In a mission the board owns the keys, so the buttons drawn
			around it were unreachable: the 0.95.0 probe found UNDO MOVE
			and RESET TURN with live rects, and End Turn is drawn too, yet
			none could be pressed. Shift with the arrows walks whatever the
			game is showing, and Shift with Enter presses it.
		--]]
		if (keycode == SDLKeycodes.ARROW_DOWN or keycode == SDLKeycodes.ARROW_RIGHT
			or keycode == SDLKeycodes.ARROW_UP or keycode == SDLKeycodes.ARROW_LEFT
			or keycode == SDLKeycodes.RETURN or keycode == SDLKeycodes.RETURN2)
			and sdlext.isShiftDown() then

			-- What it actually finds, since "Shift and the arrows do
			-- nothing useful" could be the modifier not being seen or no
			-- buttons being found, and those need different fixes.
			local list = ITBUiNav and ITBUiNav.buttons() or {}
			LOGF("ITB Speech: shift+key in mission, %d buttons on screen", #list)

			if #list == 0 then
				ITBSpeech.say("No buttons on screen to press.")
				return true
			end

			if keycode == SDLKeycodes.ARROW_DOWN or keycode == SDLKeycodes.ARROW_RIGHT then
				ITBUiNav.move(1)      return true
			elseif keycode == SDLKeycodes.ARROW_UP or keycode == SDLKeycodes.ARROW_LEFT then
				ITBUiNav.move(-1)     return true
			else
				ITBUiNav.activate()   return true
			end
		end

		--[[
			The Ctrl layer: bigger versions of the plain keys.

			  Ctrl + arrows   jump the cursor four tiles
			  Ctrl + R        read the whole row the cursor is on
			  Ctrl + C        read the whole column
			  Ctrl + B        jump to the next building
			  Ctrl + O        jump to the next objective building
			  Ctrl + H        jump to the next hazard, fire or acid
			  Ctrl + T        where the time pod is, and the cursor onto it
			  Ctrl + U        the squad: health, weapons, pilots, upgrades
		--]]
		if ctrlHeld() then
			if keycode == SDLKeycodes.ARROW_UP then
				ITBBoard.step(0, 4)       return true
			elseif keycode == SDLKeycodes.ARROW_DOWN then
				ITBBoard.step(0, -4)        return true
			elseif keycode == SDLKeycodes.ARROW_LEFT then
				ITBBoard.step(-4, 0)       return true
			elseif keycode == SDLKeycodes.ARROW_RIGHT then
				ITBBoard.step(4, 0)        return true

			elseif keycode == SDLKeycodes.r then
				ITBBoard.readLine(false)         return true
			elseif keycode == SDLKeycodes.c then
				ITBBoard.readLine(true)          return true

			elseif keycode == SDLKeycodes.b then
				ITBBoard.jumpTo("building")      return true
			elseif keycode == SDLKeycodes.o then
				ITBBoard.jumpTo("objective")     return true
			elseif keycode == SDLKeycodes.h then
				ITBBoard.jumpTo("hazard")        return true

			elseif keycode == SDLKeycodes.s then
				-- Where vek will emerge, and whether a mech blocks it.
				ITBBoard.readSpawns()            return true
			elseif keycode == SDLKeycodes.j then
				ITBBoard.jumpTo("spawn")         return true
			elseif keycode == SDLKeycodes.n then
				-- Trains, pods and anything else the mission put there.
				ITBBoard.readObjects()           return true
			elseif keycode == SDLKeycodes.p then
				-- Take command of whatever is on this tile: a Terraformer,
				-- or anything else of yours that is not a mech.
				ITBBoard.selectHere()            return true
			elseif keycode == SDLKeycodes.t then
				--[[
					1.60.0: Ctrl T for the Time pod.

					A pod drops into a mission and is not a unit, so
					neither the mech reader nor the Vek reader mentions
					it, and finding it meant walking the board a tile at
					a time. This says where it is and puts the cursor on
					it. T for time pod; plain T remains the threats.
				--]]
				ITBBoard.readPods()              return true
			elseif keycode == SDLKeycodes.e then
				-- Which tiles the environment will strike.
				ITBBoard.readEnvironment()       return true

			--[[
				2.10.64: ON THE CTRL LAYER, BECAUSE THE GAME OWNS THE
				PLAIN LETTERS.

				    "no also f,g,h are used by the game to select
				     deploid units, and m is used to mute so stop using
				     keys that the game uses"

				Right, and hotkeys.lua has said so since 0.92.0, in its
				own header:

				    "it catches A S D, Tab, Z X, F G H and mouse clicks
				     alike"

				I wrote that line and then picked F and M off a list of
				letters my own mod had not taken yet, which measures the
				wrong thing entirely - the question was never what the
				MOD uses.

				The Ctrl layer is the mod's own and the game binds
				nothing to it, so a key put here cannot collide by
				construction rather than by my checking. That is the
				only reason these two are here.

				Which plain keys still collide is no longer mine to
				guess either: reportKeyClashes below reads his own
				Settings.hotkeys at load and names every one.
			--]]
			elseif keycode == SDLKeycodes.f then
				-- conveyor belts and teleport pads, with the direction
				-- each belt pushes and which pads are paired.
				ITBBoard.readSpecialTiles()      return true
			elseif keycode == SDLKeycodes.m then
				-- the cursor onto the next mech. Unreachable from
				-- 2.10.49 to 2.10.62, when plain C shadowed it.
				ITBBoard.nextMech()              return true

			elseif keycode == SDLKeycodes.g then
				--[[
					1.82.0: ground a mission has singled out.

					"Terraform the grassland back to desert" is counted by
					the game as the tiles still carrying ground_grass.png,
					so the ground itself is the objective and it can be
					read straight off the board.
				--]]
				ITBBoard.readCustomTiles()       return true

			elseif keycode == SDLKeycodes.u then
				if ITBStats then ITBStats.speakSquad() end
				return true

			elseif keycode == SDLKeycodes.l then
				--[[
					2.3.0, Ctrl L: a measurement, not a feature.

					Clicks the game's own UNDO MOVE button with no key
					involved, to find out whether a synthetic click can
					press a combat HUD button at all. Every reset attempt
					rests on that and it has never been tested. See
					ITBHotkeys.buttonProbe.
				--]]
				if ITBHotkeys and ITBHotkeys.buttonProbe then
					ITBHotkeys.buttonProbe()
				end
				return true

			elseif keycode == SDLKeycodes.a then
				--[[
					2.10.38, Ctrl A: the attack order.

					"in the upper right screen there is attack order can
					 you find a way to let the mod read the order because
					 it's important for stratagy"

					A for Attack order. Plain A is one of the game's own
					keys (Select Mech 1 on a default install), so this
					takes the Ctrl form like the rest of the readers.

					What it does today is measure, not report: the game
					draws the order only while the button is hovered or
					ALT is held, so the mod hovers the game's own button
					and writes down which digit sprites appear and where.
					See ITBBoard.readAttackOrder.
				--]]
				ITBBoard.readAttackOrder()      return true
			end
			-- Anything else with Ctrl falls through to the plain key.
		end

		if keycode == SDLKeycodes.ARROW_UP then
			ITBBoard.step(0, 1)      return true
		elseif keycode == SDLKeycodes.ARROW_DOWN then
			ITBBoard.step(0, -1)       return true
		elseif keycode == SDLKeycodes.ARROW_LEFT then
			ITBBoard.step(-1, 0)      return true
		elseif keycode == SDLKeycodes.ARROW_RIGHT then
			ITBBoard.step(1, 0)       return true

		-- Letters chosen to avoid the game's own bindings, which are
		-- a s d f g h z x q r m 1 2, Tab, Space, Backspace and the
		-- modifier keys. M is taken by MUTE, so mission status is O.
		elseif keycode == SDLKeycodes.i then
			ITBBoard.readCursor(true)       return true
		elseif keycode == SDLKeycodes.b then
			ITBBoard.readBoardSummary()     return true
		elseif keycode == SDLKeycodes.u then
			if ITBMechWatch then ITBMechWatch.report() return true end
			-- falls through to the old reader if the watcher is missing
			ITBBoard.readUnits()            return true
		elseif keycode == SDLKeycodes.e then
			ITBBoard.readEnemies()          return true
		elseif keycode == SDLKeycodes.t then
			ITBBoard.readThreats()          return true
		elseif keycode == SDLKeycodes.o then
			ITBBoard.readMission()          return true
		elseif keycode == SDLKeycodes.w then
			-- Restored in 1.27.0. Demoting w to information-only in 0.11.0
			-- removed the exact path that had already won a fight. It arms
			-- the mech under the cursor (or the selected / last-used mech)
			-- and cycles primary, secondary, off. The game's own 1 and 2
			-- work too.
			if ITBWeapons then ITBWeapons.cycleWeapon()
			else ITBBoard.readWeapons() end
			return true
		elseif keycode == SDLKeycodes.p then
			-- Put the chosen mech on the tile under the cursor.
			if ITBWeapons then ITBWeapons.moveHere() end
			return true

		elseif keycode == SDLKeycodes.y then
			-- Fire the armed weapon at the tile under the cursor.
			if ITBWeapons then ITBWeapons.fireHere() end
			return true

		elseif keycode == SDLKeycodes.v then
			if ITBWeapons then ITBWeapons.startMove()
			else ITBBoard.readMoves() end
			return true
		elseif keycode == SDLKeycodes.k then
			if ITBWeapons then ITBWeapons.cancel() end
			return true
		elseif keycode == SDLKeycodes.l then
			if ITBDeploy and ITBDeploy.isActive() then
				ITBDeploy.start()
				ITBDeploy.describe()
			else
				ITBSpeech.say("Not in the deployment phase")
			end
			return true
		elseif keycode == SDLKeycodes.n then
			ITBBoard.nextVek()              return true
		end

		return false
	end)

	-- ------------------------------------------------- screen changes
	modApi.events.onMainMenuEntered:subscribe(function()
		LOG("ITB Speech: main menu entered")
	end)

	-- The hangar module introduces this screen and its options.
	modApi.events.onHangarEntered:subscribe(function()
		LOG("ITB Speech: hangar entered")
	end)

	modApi.events.onGameEntered:subscribe(function()
		LOG("ITB Speech: game entered")
	end)

	modApi.events.onWindowShown:subscribe(function(id, rect)
		ITBSpeech.openWindow = { id = id, rect = rect }
		--[[
			interrupts-deliberately: a window taking focus. Everything
			else the game starts on its own is queued behind whatever he
			is listening to (see the note on addMissionStartHook below),
			and this is the one exception. A window that has appeared
			takes the keys, so a player who does not know it is there
			types into it - the name has to arrive before the next key
			press, not after the sentence in progress. It is two or
			three words.
		--]]
		ITBSpeech.say(WINDOW_NAMES[id] or tostring(id))
		LOGF("ITB Speech: window [%s] shown", tostring(id))
	end)

	modApi.events.onWindowHidden:subscribe(function(id)
		if ITBSpeech.openWindow and ITBSpeech.openWindow.id == id then
			ITBSpeech.openWindow = nil
		end
		ITBSpeech.say((WINDOW_NAMES[id] or tostring(id)) .. " closed", false)
	end)

	-- --------------------------------------------------- mission flow
	modApi:addMissionStartHook(function(mission)
	--[[
		2.11.68: QUEUED, NOT INTERRUPTING.

		    "can you check that when I start a mission (starting from
		     the deploimennt phase), all messages are read without
		     interruptions my turn, veks turn, attacks, pilot
		     messages..."

		ITBSpeech.say's second argument is the only thing that decides
		it - writeLine(interrupt == false and "n" or "i", text) - so nil
		means interrupt, and sayf never passes one at all. Everything
		the GAME starts while he is listening therefore has to say false
		for itself: a hook that fires on its own has no key press behind
		it, so cutting him off is never answering him.
	--]]
		ITBSpeech.say("Mission started. Arrow keys move the board cursor. "
			.. "A S D select mechs, 1 and 2 arm weapons. T for threats, U for your units.",
			false)
		if ITBBoard then ITBBoard.cursor = nil end
		if ITBWeapons then ITBWeapons.cancel(nil) end
	end)

	modApi:addNextTurnHook(function(mission)
		local ok = pcall(function()
			if Game:GetTeamTurn() == TEAM_PLAYER then
				-- A new turn: every mech may move again.
				if ITBWeapons then ITBWeapons.clearMoved(nil) end
				ITBSpeech.say("Your turn", false)
				if ITBTurnReport then pcall(ITBTurnReport.playerTurnStarted) end
			else
				ITBSpeech.say("Enemy turn", false)
				if ITBTurnReport then pcall(ITBTurnReport.enemyTurnStarted) end
			end
		end)
		if not ok then ITBSpeech.say("Next turn", false) end
	end)

	modApi.events.onDeploymentPhaseStart:subscribe(function()
		ITBSpeech.say("Deployment. Place your three mechs in the drop zone, one at a time. "
			.. "Arrows move between the free landing tiles; Enter drops the current mech there. "
			.. "A, S and D choose which mech to place. When all three are down, press Space to start the battle. "
			.. "L repeats where you are.", false)
		if ITBDeploy then
			-- 2.10.2: so the per-frame watcher does not repeat the
			-- introduction it has just given.
			pcall(ITBDeploy.announced)
			modApi:scheduleHook(600, function()
				pcall(function()
					--[[
						The watcher may well have started deployment
						already. Starting again would drag the cursor back
						to the first zone tile from wherever he has moved
						it in the meantime.
					--]]
					if not ITBDeploy.active then ITBDeploy.start() end
					ITBSpeech.say(ITBDeploy.statusLine(), false)
				end)
			end)
		end
	end)

	modApi.events.onDeploymentPhaseEnd:subscribe(function()
		if ITBDeploy then ITBDeploy.cancel() end
		ITBSpeech.say("Deployment complete", false)
	end)

	modApi.events.onPawnDeployed:subscribe(function(pawnId)
		-- Behind his Enter, but deploy.lua speaks for that key itself;
		-- queued so the two do not cut each other off.
		ITBSpeech.say(string.format("Mech %s placed", tostring(pawnId)), false)
	end)

	modApi.events.onGameVictory:subscribe(function()
		ITBSpeech.say("Victory", false)
	end)

	-- Generic button navigation goes just above the text browser: screens
	-- with their own module keep their keys, screens the game describes get
	-- real buttons, and anything else is read as text.
	local okUn, errUn = pcall(function()
		require(self.scriptPath .. "uinav")
		ITBUiNav.install()
	end)
	if okUn then
		LOG("ITB Speech: uinav module loaded")
	else
		LOGF("ITB Speech: uinav module FAILED to load: %s", tostring(errUn))
	end

	-- Installed last on purpose: it only takes the arrows when nothing else
	-- wants them, so it can read screens the mod knows nothing about.
	local okSb, errSb = pcall(function()
		require(self.scriptPath .. "screenbrowse")
		ITBScreenBrowse.install()
	end)
	if okSb then
		LOG("ITB Speech: screenbrowse module loaded")
	else
		LOGF("ITB Speech: screenbrowse module FAILED to load: %s", tostring(errSb))
	end

	-- 2.17.0: after every screen, so a frame's changes are all in when it
	-- looks. Its key hook is the first one registered, at the top of load().
	local okSbu, errSbu = pcall(function()
		require(self.scriptPath .. "screenbuffers")
		ITBScreenBuffers.overlay = overlayShowing
		ITBScreenBuffers.install()
	end)
	if okSbu then
		LOG("ITB Speech: screenbuffers module loaded")
	else
		LOGF("ITB Speech: screenbuffers module FAILED to load: %s", tostring(errSbu))
	end

	LOG("ITB Speech: loading successful (2.17.0)")
end

return speechMod
