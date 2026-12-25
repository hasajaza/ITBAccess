-- ITB Access - the mech screen (1.09.0)
--
-- Everything about one mech: its pilot, its reactor, the health and move
-- upgrades, its weapons and their upgrades, and the storage beside it.
--
-- Two sources, because neither is enough alone:
--
--   * the game's own data for anything exact - health, move, weapon
--     names, what an upgrade costs, the pilot's skill and what it does
--   * hovering, for anything only the screen knows - what sits in a
--     storage slot, what a reactor slot holds
--
-- Positions measured on a 1920 x 1080 screenshot of the Artillery Mech:
--   pilot panel     (450, 460)
--   reactor slots    x 697, rows 345 to 590 every 30
--   install         (697, 690)   undo (697, 773)
--   health          (947, 325)   its upgrade (911, 371)
--   move           (1197, 325)   its upgrade (1165, 371)
--   weapon 1        (908, 508)   weapon 2 (1166, 555)
--   storage        (1424, 405), (1424, 532), (1424, 658)
--   test mech      (1180, 874)
--
-- TEST MECH and UNDO are also in the game's button registry
-- (upgrade_test, upgrade_undo), so those are pressed where the game says
-- they are rather than where they were measured.

ITBMechScreen = {
	active    = false,
	wasActive = false,
	focus     = 0,
	logged    = false,
	carrying  = nil,   -- the storage slot a weapon was last taken from
	carryAt   = 0,
	xpWords   = nil,   -- the game's own "2 / 50 xp", caught as it goes past
}

local M = ITBMechScreen

local function text(id)
	if ITBScreenText and ITBScreenText.raw then return ITBScreenText.raw(id) end
	local ok, v = pcall(function() return GetText(id) end)
	return ok and v or nil
end

local function squad()
	local sd = rawget(_G, "SquadData")
	return (type(sd) == "table") and sd or nil
end

--[[
	The mech this screen is showing, matched by the name on the panel.
--]]
--[[
	The mech is identified from the name drawn on the panel, so it is
	resolved once when the screen opens and kept: a tooltip can cover or
	replace what is drawn, and losing the mech mid-read would silently
	drop everything the game knows about it.
--]]
--[[
	WHICH MECH THE PANEL IS SHOWING, FROM THE NAME IT DRAWS (2.9.1).

	The game draws the mech's name - "Combat Mech", "Cannon Mech",
	"Artillery Mech" - so the squad entry whose type resolves to the name
	on screen is the one being shown.

	Where more than one is on screen the LAST one drawn wins. The island
	map behind this panel names all three mechs down its left side, and the
	13 October log catches the consequence: on the frame the screen opened,
	the register still held "Combat Mech" from the map, which is why the
	first match was once taken for the mech on the panel. Later drawing is
	drawing on top, and the register keeps the order the game fetched in.

	Nothing is cached here. Whether the panel has changed mech is the whole
	question this is asked to settle.
--]]
local function mechOnScreen()
	local sd = squad()
	if sd == nil or ITBScreenText == nil then return nil end

	local best, bestOrder = nil, -1
	for i = 0, 2 do
		local p = sd["pawn" .. i]
		local nm = (type(p) == "table") and text(p.type) or nil
		if type(nm) == "string" and nm ~= "" then
			for _, e in pairs(ITBScreenText.prev or {}) do
				if e.text == nm then
					local o = tonumber(e.order) or 0
					if o > bestOrder then best, bestOrder = p, o end
				end
			end
		end
	end
	return best
end

local function currentPawn()
	if M.pawn ~= nil then return M.pawn end

	local ok, p = pcall(mechOnScreen)
	if ok and type(p) == "table" then
		M.pawn = p
		return p
	end

	if ITBStats and ITBStats.currentMech then
		local ok2, p2 = pcall(ITBStats.currentMech)
		if ok2 and type(p2) == "table" then
			M.pawn = p2
			return p2
		end
	end
	return nil
end

--[[
	WHICH PILOT IS IN THIS MECH, AS THE GAME'S OWN ENTRY (2.9.0).

	2.8.0 hung the whole pilot reading on M.pilotName - the name the screen
	drew - and the 13 October log shows that name never arrived, so the stop
	fell silent about the ability a second time. Three sources are tried in
	the order of how current they are:

	    M.pilotPut   what this mod's own drag put in the slot, this visit
	    M.pilotName  the name the screen drew
	    pawn.pilot   the saved record, stale only after a swap

	A name is matched back to an id through the game's own pilot lists,
	because the id is what carries Skill and PowerCost. CreatePilot writes
	each one into the globals - _G[data.Id] = Pilot:new(data) - so the entry
	is simply there to be read.

	Returns the entry, its id, and the name to say.
--]]
local function pilotDef(pawn)
	local wanted = nil
	if type(M.pilotPut) == "string" then wanted = M.pilotPut
	elseif type(M.pilotName) == "string" and M.pilotName ~= "" then
		wanted = M.pilotName
	end

	if wanted ~= nil then
		for _, src in ipairs({ "PilotList", "Pilot_Recruits" }) do
			local t = rawget(_G, src)
			if type(t) == "table" then
				for _, pid in ipairs(t) do
					local id = tostring(pid)
					if text(id .. "_Name") == wanted then
						return rawget(_G, id), id, wanted
					end
				end
			end
		end
	end

	--[[
		The record is only consulted when this mod has not moved a pilot
		this visit. After a swap it names whoever WAS here, and SquadData
		does not move while this screen is open.
	--]]
	if M.pilotPut == nil and type(pawn) == "table"
		and type(pawn.pilot) == "table" then
		local p = pawn.pilot
		local id = tostring(p.id)
		local nm = wanted
		if nm == nil and type(p.name) == "string" and p.name ~= "" then nm = p.name end
		return rawget(_G, id), id, nm
	end

	return nil, nil, wanted
end

-- ------------------------------------------------------------ the items

local function slot(name, sx, sy, extra)
	local it = { name = name, sx = sx, sy = sy }
	if extra then for k, v in pairs(extra) do it[k] = v end end
	return it
end

--[[
	HOW MANY ROWS THE PILOT PANEL IS DRAWING (2.9.1).

	images.lua lays the rows out twice over and the suffix says how many
	there are:

	    Location["upgrade_pilotskill1_2"] = pilot_loc+Point(0,skill_y+70)
	    Location["upgrade_pilotskill2_2"] = pilot_loc+Point(0,skill_y+115)

	    Location["upgrade_pilotskill3_3"] = pilot_loc+Point(0,skill_y+45)
	    Location["upgrade_pilotskill1_3"] = pilot_loc+Point(0,skill_y+90)
	    Location["upgrade_pilotskill2_3"] = pilot_loc+Point(0,skill_y+135)

	upgrade_pilotskill3 is the special one - the ability a pilot is born
	with - and only pilots that have one get a third row. pilots.lua gives
	Skill to those and leaves it "" for the rest, so the pilot's own entry
	settles which layout is on screen.

	The 13 October pip confirms it: Gana has Skill = "Deploy_Anywhere", and
	her power pip was drawn at (286,431) 31x17, centre (301,440). The three
	row layout puts upgrade_pilotskill3_3 at (240,408) with a 122x32 body,
	so its bottom edge is at 440 and its middle at x 301. The two row
	layout has no row within 25 pixels of that.
--]]
local function pilotRows(pawn)
	local def = pilotDef(pawn)
	if type(def) == "table" and type(def.Skill) == "string"
		and def.Skill ~= "" then
		return 3
	end
	return 2
end

local function items()
	local list = {}
	-- 2.9.1: which of the two pilot layouts the game is drawing, so the
	-- three pilot stops can be aimed from the game's own Location table.
	local rows = pilotRows(currentPawn())

	list[#list + 1] = slot("Pilot",           450,  460, { kind = "pilot",
		  locKey = "upgrade_skillbutton2", locBox = "upgrade_skill_big" })
	--[[
		2.9.0: THE PILOT'S POWER NODE, WHICH COULD NOT BE REACHED AT ALL.

		"In my 2nd mech I changed my pilot who has an ability which allows
		him to deploy anywhere on the board but it needs a power but I
		can't reach it."

		Quite right - there was no stop for it. Gana is Pilot_Warrior in
		the game's own pilots.lua:

		    Id = "Pilot_Warrior", Skill = "Deploy_Anywhere", PowerCost = 1,

		and the game explains it in text.lua the moment she goes in:

		    Tutorial_PoweredPilot_Text = "This Pilot is a Sentient machine
		    and requires Reactor Power to activate its special ability."

		Where that pip is drawn is not a guess: this module already logs
		every piece of power artwork on the screen, and the two openings in
		the 13 October log differ by exactly one pip.

		    16:58:39  Ralph Karlsson, no powered skill:
		              power_off.png (450,403) | power_off_bg.png (593,256)
		    17:01:15  Gana installed:
		              power_off.png (286,431) | power_off_bg.png (286,431)

		(286,431) 31x17 appears only when a powered pilot is in the mech.

		2.9.3: BUT THE PIP IS NOT WHAT YOU CLICK. THE ROW IS.

		I aimed at the pip's centre, (301,440), and the player could not
		power the ability from it - four presses, and the log's own words for
		each one were "no refusal from the game", meaning the game did not
		even see a press to refuse. He then found it with his screen reader's
		cursor and told me where:

		    JAWS cursor 380, 634

		which is render (253,423): the same log records "game(301,440) ->
		screen(452,660)", so screen is render times 1.5. That point is
		nowhere near the pip, which covers x 286 to 317 and y 431 to 448. It
		is inside the SPECIAL SKILL ROW - Location["upgrade_pilotskill3_3"]
		is (240,408) with a 122 x 32 body, so the row is x 240 to 362, y 408
		to 440.

		Which explains the failures exactly. 408 + 32 = 440, and a hit test
		takes the top edge and not the bottom, so (301,440) was one pixel
		below the row, outside everything. The pip is drawn straddling that
		line as an indicator; the button underneath it is the row.

		So the aim is the row's middle, (301,424), and the measurement is the
		same point on a 1920 x 1080 screen.
	--]]
	--[[
		2.9.1: AND THE REGISTRY HAS NO RECT FOR THESE THREE.

		2.9.0 aimed them from Buttons["upgrade_pilotskill1..3"], on the
		strength of the 0.81.0 probe finding 114 buttons with live rects.
		These are not among them - the 13 October log says so twenty times
		over, "the game has no usable upgrade_pilotskill3 rect, using the
		measured point" - because images.lua builds them at Point(0,0) and
		nothing in Lua ever moves them.

		Location does hold their positions, though, computed from
		ScreenSizeX and ScreenSizeY as the screen is laid out. That is a
		plain Lua table this mod can read, so it is asked instead, and the
		measurement is the last resort.
	--]]
	--[[
		2.11.50: NO STOP WHEN THERE IS NOTHING TO POWER.

		    "pilot has no special ability and 2nd line can't know if
		     the ability is powered why this 2nd line for pilots who
		     have no special abilities or their ability doesn't need
		     core?"

		There is no reason. The pilot stop above already says "no
		special ability" when the pilot has none, and then this one
		followed it to wonder aloud whether that absent ability was
		powered - a question with no answer about a thing that does
		not exist. pilots.lua is plain about both cases: a pilot with
		no Skill, and a pilot whose PowerCost is 0, have nothing this
		node can do.

		So the stop is not offered at all in either case. One fewer
		place for the arrows to land, and the one time it DOES appear
		it is about something real.
	--]]
	local pdef = pilotDef(currentPawn())
	local pskill = (type(pdef) == "table" and type(pdef.Skill) == "string"
		and pdef.Skill ~= "") and pdef.Skill or nil
	local pcost = (type(pdef) == "table") and tonumber(pdef.PowerCost) or nil
	--[[
		Only skipped when the pilot is KNOWN to have nothing to power.
		An unknown pilot keeps the stop, because the hover may still
		say what the record cannot.
	--]]
	local nothingToPower = false
	--[[
		An empty mech has nothing to power either, and the Pilot stop
		above already says "No pilot. The mech flies itself." - said
		once is enough. (Without this the name from the last burst
		still resolves the pilot who LEFT, which reached the same
		answer by accident rather than on purpose.)
	--]]
	if M.pilotPut == false then nothingToPower = true end
	if type(pdef) == "table" then
		if pskill == nil then nothingToPower = true
		elseif pcost ~= nil and pcost == 0 then nothingToPower = true end
	end

	if nothingToPower then
		if not M.saidNoPilotPower then
			M.saidNoPilotPower = true
			LOGF("ITB MechScreen: no Pilot power stop - skill %s, PowerCost %s",
				tostring(pskill), tostring(pcost))
		end
	else
		list[#list + 1] = slot("Pilot power",     452,  635,
			{ pilotPower = true, btnKey = "upgrade_pilotskill3",
			  locKey = "upgrade_pilotskill3_3", locdx = 61, locdy = 16 })
	end

	--[[
		1.68.0: the pilot's two skill slots.

		"In the mech screen, under pilots, I can't see their abilities
		after they are promoted." The module read only the pilot's innate
		skill, from its definition in the game's own tables - and a skill
		won by promotion is not there. It is in the save, as skill1 and
		skill2 on the pilot's entry, by number: the log shows
		"skill1=3 skill2=1" for Maria Kim.

		Rather than work out what those numbers mean, the two slots are
		pointed at. The game describes whatever is in them, and it is
		already saying the right thing - "Unknown Skill. Gain experience
		to unlock this skill." came through on an empty one, so a filled
		one will name the skill the same way.

		Measured on a 1920 x 1080 screenshot of this screen: the two
		frames sit under the portrait, their tops and bottoms at y 650
		and 764, so their centres are (451,674) and (451,741).
	--]]
	--[[
		2.9.0: THE GAME SAYS WHERE THESE ROWS ARE. ASK IT.

		Those two measurements were taken off one pilot's screen, and the
		rows do not always sit there. images.lua lays them out twice over:

		    Location["upgrade_pilotskill1_2"] = pilot_loc+Point(0,skill_y+70)
		    Location["upgrade_pilotskill2_2"] = pilot_loc+Point(0,skill_y+115)

		    Location["upgrade_pilotskill3_3"] = pilot_loc+Point(0,skill_y+45)
		    Location["upgrade_pilotskill1_3"] = pilot_loc+Point(0,skill_y+90)
		    Location["upgrade_pilotskill2_3"] = pilot_loc+Point(0,skill_y+135)

		- one layout for a pilot with two rows and another for a pilot
		with three, 45 game pixels apart. A fixed point is right for one
		of them and falls in the gap between rows for the other, which
		draws no tooltip at all. That is the "no tooltip for Pilot skill 1
		after 10 tries" in the 13 October log.

		The game builds real buttons for these rows -
		Buttons["upgrade_pilotskill1"] and its two neighbours - and the
		0.81.0 probe showed those rects are live and exact. So the stop is
		aimed from the registry, and the measurement is only the fallback.
	--]]
	list[#list + 1] = slot("Pilot skill 1",   451,  674,
		{ btnKey = "upgrade_pilotskill1", skillSlot = 1,
		  locKey = "upgrade_pilotskill1_" .. rows, locdx = 61, locdy = 16 })
	list[#list + 1] = slot("Pilot skill 2",   451,  741,
		{ btnKey = "upgrade_pilotskill2", skillSlot = 2,
		  locKey = "upgrade_pilotskill2_" .. rows, locdx = 61, locdy = 16 })

	list[#list + 1] = slot("Reactor",         697,  470, { kind = "reactor" })
	list[#list + 1] = slot("Install",         697,  690, { kind = "install",
		  boxKey = "upgrade_reactor_box" })
	-- 1.65.0: by key, not by label. Two buttons say UNDO.
	list[#list + 1] = slot("Undo",            697,  773, { key = "upgrade_undo",
		  boxKey = "upgrade_undo_box" })

	list[#list + 1] = slot("Health",          947,  325, { kind = "health",
		  btnKey = "upgrade_health" })
	--[[
		1.65.0: these two are READ at the stat above them.

		"The move upgrade text is the same even if the upgrade is already
		installed." The button's own tooltip does not say; the stat's
		does - "Base Move: 3 | Move Upgrade: +1" when it is fitted and
		"Base Move: 3" when it is not. So the cursor is pointed at the
		stat to find out, while Enter still clicks the button itself.
	--]]
	list[#list + 1] = slot("Health upgrade",  911,  371, { kind = "healthUp",
	                                                      tipx = 947,  tipy = 325,
	                                                      locKey = "upgrade_health_loc",
	                                                      locBox = "upgrade_upgrade_0" })
	list[#list + 1] = slot("Move",           1197,  325, { kind = "move",
		  btnKey = "upgrade_move" })
	list[#list + 1] = slot("Move upgrade",   1165,  371, { kind = "moveUp",
	                                                      tipx = 1197, tipy = 325,
	                                                      locKey = "upgrade_movement_loc",
	                                                      locBox = "upgrade_upgrade_0" })

	--[[
		The two weapon slots and their upgrade rows, measured on a
		1920 x 1080 screenshot of a mech carrying the Titan Fist.

		The left weapon's frame runs x 818 to 1002 and y 485 to 654, so its
		middle is (910,570); the right weapon's frame is the same shape at
		x 1074 to 1258, middle (1166,570). Underneath the left weapon sit
		its two upgrade rows - "Dash" at y 675 to 725 and "+2 Damage" at
		y 752 to 805 - each a button with a row of power pips along its
		lower edge, one pip per point of reactor power it costs.

		1.74.0 corrects two things here. The weapon slots were aimed 15
		pixels above their middles, which was inside the frame but close
		to its title bar; and "Weapon 1 upgrades" was a single stop aimed
		at (908,795), which is the middle pip of the SECOND row - so the
		first upgrade could not be reached at all and the second was hit
		on a pip rather than on its face.
	--]]
	--[[
		1.75.0 adds the weapon's own power pip.

		A weapon bought in the shop arrives unpowered, and the game writes
		"Not Powered" across its picture and will not fire it. The pip
		that gives it power is a small oval straddling the bottom edge of
		the weapon's frame. Measured on a screenshot of the Electric Whip
		sitting in the second slot: the oval runs x 1146 to 1189 and
		y 643 to 663, so its middle is (1166,653), and the first weapon's
		pip is the same distance below its own frame at (908,653).

		Titan Fist has no pip at all in that screenshot - a mech's
		starting weapon costs nothing - so this stop will be silent on
		some weapons, which is the truth about them.
	--]]
	list[#list + 1] = slot("Weapon 1",             910,  570, { kind = "weapon1", wslot = 1,
		  locKey = "upgrade_skillbutton0", locBox = "upgrade_skill_big" })
	list[#list + 1] = slot("Weapon 1 power",       908,  508, { powerFor = "Weapon 1", pipLine = 8 })
	list[#list + 1] = slot("Weapon 1, upgrade 1",  910,  697, { wparent = 1, upIndex = 1,
		  locKey = "upgrade_skillbutton0", locKey2 = "upgrade_upgrade_0", locBox = "upgrade_upgrade_0" })
	list[#list + 1] = slot("Weapon 1, upgrade 2",  910,  773, { wparent = 1, upIndex = 2,
		  locKey = "upgrade_skillbutton0", locKey2 = "upgrade_upgrade_1", locBox = "upgrade_upgrade_0" })
	list[#list + 1] = slot("Weapon 2",            1166,  570, { kind = "weapon2", wslot = 2,
		  locKey = "upgrade_skillbutton1", locBox = "upgrade_skill_big" })
	--[[
		2.10.62: THE SUSPICION BELOW WAS RIGHT, AND I LEFT IT SHIPPED.

		This block has said "UNDER SUSPICION" since 2.10.26, with two
		of his own successful clicks written into it, and the aim was
		left alone for four builds because the companion kept finding
		pips at y 653 and I took that for corroboration. It was not:
		line 7 scans y 653 because the SAME 1.75.0 screenshot reading
		put it there. One measurement cannot confirm itself.

		    "I want you to chekc your failure"

		Tonight's (1121,508) is the third hand-made click, and the aim
		has moved to y 508. The old text stands below as written.

		2.10.26: THIS AIM IS UNDER SUSPICION AND HAS NOT BEEN CHANGED.

		    "the power key on weapon 2 is not working and again I used
		     jaws ocr and here were the pixels (1079, 545)"

		Twice now he has powered this weapon himself with the JAWS
		cursor, at (1184,508) and at (1079,545), and neither is near
		(1166,653). His 13:43 log also has

		    13:43:35  holding Weapon 2 at (1166,570)   -> tooltip at once
		    13:43:41  no tooltip for Weapon 2 power after 10 tries

		so the weapon stop 83 pixels above draws a tooltip and this one
		draws none in ten tries.

		Against that: uiscan reports powertemp_on.png drawn at game
		(744,427) 31x17, which in screen pixels is (1116,640) to
		(1162,665) - this row exactly. And his two clicks are 105 apart
		in x and 37 in y, so they are not two readings of one point.

		Two pieces of evidence pointing opposite ways is not a
		measurement. The 1.86.0 note further down this file is about a
		whole session lost to guessing at this very panel, so the aim
		stays until the next log says where the pips are: the companion
		now reports each one's position, and a press that changes
		nothing now says so out loud.
	--]]
	list[#list + 1] = slot("Weapon 2 power",      1166,  508, { powerFor = "Weapon 2", pipLine = 9 })
	list[#list + 1] = slot("Weapon 2, upgrade 1", 1166,  697, { wparent = 2, upIndex = 1,
		  locKey = "upgrade_skillbutton1", locKey2 = "upgrade_upgrade_0", locBox = "upgrade_upgrade_0" })
	list[#list + 1] = slot("Weapon 2, upgrade 2", 1166,  773, { wparent = 2, upIndex = 2,
		  locKey = "upgrade_skillbutton1", locKey2 = "upgrade_upgrade_1", locBox = "upgrade_upgrade_0" })

	--[[
		Storage is the shelf: weapons the squad owns but has not fitted.
		A weapon bought in the shop lands here, not in a mech.

		1.73.0, from a session that asked "I have a second weapon now, how
		do I use it? Pressing Enter on it did nothing." It did nothing
		because the weapon was not in the slot - it was on the shelf. The
		log shows the Electric Whip he had just bought describing itself
		under Storage 2 at 22:20:54, while the second weapon slot was
		empty. Fitting one takes two presses: the shelf, then the slot.
	--]]
	list[#list + 1] = slot("Storage 1",      1424,  405, { store = 1,
		  locKey = "upgrade_armory0", locdx = 32, locdy = 22 })
	list[#list + 1] = slot("Storage 2",      1424,  532, { store = 2,
		  locKey = "upgrade_armory1", locdx = 32, locdy = 22 })
	list[#list + 1] = slot("Storage 3",      1424,  658, { store = 3,
		  locKey = "upgrade_armory2", locdx = 32, locdy = 22 })

	--[[
		2.10.23: TWO ARROWS, NOT ONE.

		    "there are places for 3 inventories, and inventory more moves
		     to the next page, but I can't go back to the 1st page, it
		     shoud be next page and previous page!!!"

		Right. The shelf shows three at a time and the game draws an
		arrow at each end of it, but this list only ever had the lower
		one - "Storage, more" - so a shelf of four could be paged forward
		and never back.

		Both arrows are now stops, and both are aimed at the picture the
		game is actually drawing rather than at a measured point.
		images.lua puts them at armory + (42,30) and armory + (42,307),
		and uiscan reports exactly that in his log:

		    arrow_up_off.png (927,213) 42x22
		    arrow_down_off.png (927,490) 42x22

		so imgKey takes the live rectangle and aims at its middle. The
		measured points stay as the fallback for a build where the
		scanner has not caught them yet; the lower one is the number
		that was already here and worked.

		The _off form of each image is the greyed arrow - no page that
		way - which is why the stop says whether it can be used.
	--]]
	list[#list + 1] = slot("Storage, previous page", 1422, 336,
		{ imgKey = "upgrade/arrow_up", pager = "up" })
	list[#list + 1] = slot("Storage, next page",     1424, 752,
		{ imgKey = "upgrade/arrow_down", pager = "down" })

	list[#list + 1] = slot("Test mech",      1180,  874, { label = "Button_Upgrade_Test",
		  boxKey = "upgrade_test_button" })

	return list
end

--[[
	Where to point the mouse for a stop, in the game's own coordinates.

	2.9.0. Every stop used to be a pair of numbers measured off a 1920 x
	1080 screenshot and converted. That is still the fallback, and for most
	of this screen it is exact - but a stop carrying btnKey has something
	better behind it, the game's own button rect, which moves when the
	layout does.

	atBottom asks for the bottom edge rather than the middle, because that
	is where this screen draws a power pip: a 122 x 113 skill box with its
	pip straddling the line at box.y + box.h.

	2.9.1 adds the Location route and quiets the log. Three sources, in the
	order of how much they know:

	    the button registry   live and exact where the game moves the
	                          button, which it does for most of them
	    Location              the layout table images.lua fills from
	                          ScreenSizeX and ScreenSizeY, which covers the
	                          buttons left sitting at (0,0)
	    the measurement       a screenshot of one screen at one resolution

	Each stop's answer is written to the log once per visit rather than on
	every arrow key: 2.9.0 logged "no usable rect" twenty times in one
	session, which buries everything else.
--]]
local function aimLog(key, fmt, ...)
	M.aimLogged = M.aimLogged or {}
	if M.aimLogged[key] then return end
	M.aimLogged[key] = true
	LOGF(fmt, ...)
end

--[[
	2.9.6: WHERE TO HOVER IS NOT ALWAYS WHERE TO CLICK.

	"In the mech screen updating health and movement is not working,
	clicking Enter made nothing."

	Quite right, and 2.9.0 did it. Two stops on this screen are READ at
	one place and PRESSED at another:

	    slot("Health upgrade",  911, 371, { kind = "healthUp",
	                                        tipx = 947, tipy = 325 })

	- the button is at (911,371) and the stat whose tooltip says whether
	the upgrade is fitted is at (947,325). That split has been here since
	1.65.0 and it is deliberate.

	Then 2.9.0 replaced the click's own `ITBSpeech.shotPoint(it.sx, it.sy)`
	with this function, which honours tipx and tipy - so Enter started
	pressing the stat label instead of the button. The 13 October log:

	    21:18:07  click requested at render (631,217)

	which is the screenshot point (946,325), the Health STAT, not the
	Health upgrade button at (911,371). And then, correctly:

	    21:18:09  after Health upgrade - Health is 2, upgrade not installed

	forClick says which answer is wanted. Only the hover follows the tip.
--]]
local function aimOf(it, forClick)
	if it.btnKey ~= nil and ITBUiButtons ~= nil and ITBUiButtons.liveByKey then
		local ok, e = pcall(ITBUiButtons.liveByKey, it.btnKey)
		if ok and type(e) == "table" and type(e.cx) == "number" then
			local y = it.atBottom and (e.y + e.h) or e.cy
			aimLog(it.name, "ITB MechScreen: %s aimed from the game's own %s "
				.. "rect (%d,%d) %dx%d -> (%d,%d)",
				tostring(it.name), it.btnKey, e.x, e.y, e.w, e.h, e.cx, y)
			return e.cx, y
		end
	end

	--[[
		2.10.23: a picture the game is drawing right now.

		For the storage arrows there is no button rect and no Location
		entry - they are artwork - but the scanner knows where each one
		was last drawn, in render coordinates, which is what a click
		wants. See the storage stops.
	--]]
	if it.imgKey ~= nil and ITBUiScan ~= nil and ITBUiScan.rectOf then
		local ok, x, y, w, h = pcall(ITBUiScan.rectOf, it.imgKey, 6)
		if ok and type(x) == "number" and type(y) == "number" then
			local cx = math.floor(x + (w or 0) / 2 + 0.5)
			local cy = math.floor(y + (h or 0) / 2 + 0.5)
			aimLog(it.name, "ITB MechScreen: %s aimed at the drawn %s "
				.. "(%d,%d) %dx%d -> (%d,%d)",
				tostring(it.name), it.imgKey, x, y, w or 0, h or 0, cx, cy)
			return cx, cy
		end
	end

	--[[
		2.10.26: a pip the companion has just found, not the middle of
		the row it might be anywhere along.

		    "the power key on weapon 2 is not working and again I used
		     jaws ocr and here were the pixels (1079, 545)"

		The power stops were aimed at one measured point per row. A row
		holds several pips with gaps between them, so the middle of the
		row is only the middle of a pip by luck - and his 13:43 log has
		the game drawing no tooltip there at all, ten tries running,
		while the weapon stop 83 pixels above answers at once.

		The companion scans these rows to COUNT the pips, so it already
		walks over every one of them. Since 1.29.0 it also reports where
		each run it found sits, and the x of a pip is a measurement of
		the thing itself rather than a guess at where it ought to be.

		The first hollow pip is the one a press would fill, so that is
		what this aims at; failing that the last pip on the row, and
		failing that the measured point, unchanged.

		The guard: a pip can only have been found ON the line that was
		scanned, so its x is inside that line's own span. Anything
		further than 120 screen pixels from the measured point is not a
		pip of this row and is refused rather than clicked blindly.
	--]]
	if it.pipLine ~= nil and type(M.pips) == "table" then
		local row = M.pips[it.pipLine]
		local spots = (type(row) == "table") and row.spots or nil
		if type(spots) == "table" and #spots > 0 then
			local pick = nil
			for _, s in ipairs(spots) do
				if s.cls == "h" then pick = s break end
			end
			if pick == nil then pick = spots[#spots] end

			if math.abs((pick.sx or 0) - it.sx) <= 120 then
				local x = ITBSpeech.panelPoint(pick.sx, 0)
				local _, y = ITBSpeech.panelPoint(it.sx, it.sy)
				aimLog(it.name, "ITB MechScreen: %s aimed at the %s pip the "
					.. "companion found at screen x %d on line %d -> (%d,%d), "
					.. "instead of the measured x %d",
					tostring(it.name),
					(pick.cls == "h" and "first hollow") or "last",
					pick.sx, it.pipLine, math.floor(x + 0.5),
					math.floor(y + 0.5), it.sx)
				return math.floor(x + 0.5), math.floor(y + 0.5)
			end

			aimLog(it.name, "ITB MechScreen: %s - line %d reported a pip at "
				.. "screen x %d, which is %d from this stop's own x %d, so it "
				.. "is not taken for a pip of this row; the measured point "
				.. "stands", tostring(it.name), it.pipLine, pick.sx or -1,
				math.abs((pick.sx or 0) - it.sx), it.sx)
		end
	end

	--[[
		2.10.84: THE GAME'S OWN LAYOUT, WITH THE GAME'S OWN BOX SIZES.

		    "tell me where the mod is guessing untill now"
		    "so how to start ?"

		His four Shift+F10 logs answered it. images.lua computes this
		screen at run time and declares nearly all of it, and matching
		the mod's hard-coded points against the live values by NAME -
		not by nearest, which is how 2.10.62 went wrong - gives:

		    Install              0.2 px    Storage 2       0.4 px
		    Storage 1            0.5 px    Undo            0.6 px
		    Storage 3            0.8 px    Weapon 2        1.1 px
		    Weapon 1             1.2 px    Move upgrade    1.4 px
		    Weapon 2, upgrade 1  1.4 px    Health upgrade  1.5 px
		    Weapon 1, upgrade 1  1.5 px    Weapon 2, up 2  2.1 px
		    Weapon 1, upgrade 2  2.2 px

		So the screenshots were right. That is worth saying plainly -
		nothing was broken. But being right and being CHECKABLE are
		different things, and the weapon-power saga was four builds of
		a wrong number agreeing with itself. These now come from the
		game, which means they follow his screen rather than my memory
		of one screenshot of it.

		boxKey  - a Box that carries its own position; aim at its middle
		locBox  - a Box used only for its SIZE, to find the middle of
		          the thing drawn at locKey
		locKey2 - a second Location added to the first, for the upgrade
		          rows, which the game places relative to their weapon

		Pilot (7.7 px) and Test mech (9.0 px) are moved to the game's
		entry too: both of my points sit inside the right control, so
		neither was wrong, and the game's middle is the better aim.

		Reactor is NOT moved. It is 127 px from upgrade_reactor_box,
		which is where Install already sits to within a pixel, so the
		name that looks right is taken. What my point is aimed at is
		not established, and a stop that works is not worth replacing
		with a guess about which entry it ought to be.
	--]]
	--[[
		The layout table. Location[key] is a Point, and the offsets come
		from the body the game gives that element in images.lua - 122 x 32
		for a pilot skill row, so (61,16) is its middle and (61,32) the
		line its power pip straddles.
	--]]
	--[[
		2.10.84: a Box that knows where it is - aim at its middle.
	--]]
	if it.boxKey ~= nil then
		local boxes = rawget(_G, "Boxes")
		local b = (type(boxes) == "table") and boxes[it.boxKey] or nil
		local ok, bx, by, bw, bh = pcall(function()
			local w = (type(b.w) == "function") and b:w() or b.w
			local h = (type(b.h) == "function") and b:h() or b.h
			return b.x, b.y, w, h
		end)
		if ok and type(bx) == "number" and type(bw) == "number"
			and bx > 0 and bw > 0 then
			local x = math.floor(bx + bw / 2 + 0.5)
			local y = math.floor(by + bh / 2 + 0.5)
			aimLog(it.name, "ITB MechScreen: %s aimed at the middle of the "
				.. "game's own Boxes[%s] (%d,%d) %dx%d -> (%d,%d)",
				tostring(it.name), it.boxKey, bx, by, bw, bh, x, y)
			return x, y
		end
	end

	--[[
		2.10.84: a Location, optionally plus a second one the game
		places relative to it, offset to the middle of a named Box.
		No number here is mine: the position and the size are both the
		game's, so this follows his screen rather than a screenshot.
	--]]
	if it.locKey ~= nil and (it.locBox ~= nil or it.locKey2 ~= nil) then
		local loc = rawget(_G, "Location")
		local boxes = rawget(_G, "Boxes")
		local base = (type(loc) == "table") and loc[it.locKey] or nil
		local ok, px, py = pcall(function() return base.x, base.y end)
		if ok and type(px) == "number" and px > 0 then
			local dx, dy = 0, 0
			if it.locKey2 ~= nil then
				pcall(function()
					local r = loc[it.locKey2]
					dx, dy = r.x, r.y
				end)
			end
			local hw, hh = 0, 0
			if it.locBox ~= nil then
				pcall(function()
					local b = boxes[it.locBox]
					local w = (type(b.w) == "function") and b:w() or b.w
					local h = (type(b.h) == "function") and b:h() or b.h
					hw, hh = w / 2, h / 2
				end)
			end
			local x = math.floor(px + dx + hw + (it.locdx or 0) + 0.5)
			local y = math.floor(py + dy + hh + (it.locdy or 0) + 0.5)
			aimLog(it.name, "ITB MechScreen: %s aimed from the game's own "
				.. "Location[%s]%s%s -> (%d,%d)", tostring(it.name), it.locKey,
				it.locKey2 and (" + Location[" .. it.locKey2 .. "]") or "",
				it.locBox and (" + half of Boxes[" .. it.locBox .. "]") or "",
				x, y)
			return x, y
		end
	end

	if it.locKey ~= nil then
		local loc = rawget(_G, "Location")
		local p = (type(loc) == "table") and loc[it.locKey] or nil
		local ok, px, py = pcall(function() return p.x, p.y end)
		if ok and type(px) == "number" and type(py) == "number"
			and px > 0 and py > 0
			and px < ScreenSizeX() and py < ScreenSizeY() then
			local x = math.floor(px + (it.locdx or 0) + 0.5)
			local y = math.floor(py + (it.locdy or 0) + 0.5)
			aimLog(it.name, "ITB MechScreen: %s aimed from the game's own "
				.. "Location[%s] (%d,%d) -> (%d,%d)",
				tostring(it.name), it.locKey, px, py, x, y)
			return x, y
		end
	end

	-- Only a stop that asked the game for a position is worth a line about
	-- not getting one. Most of this screen is measured and always was.
	if it.btnKey ~= nil or it.locKey ~= nil then
		aimLog(it.name, "ITB MechScreen: %s - neither the registry nor "
			.. "Location has it (%s, %s), using the measured point",
			tostring(it.name), tostring(it.btnKey), tostring(it.locKey))
	end
	--[[
		2.13.25: panelPoint, not shotPoint. This screen is pinned to the
		LEFT of the window (images.lua:1033, mech_loc_x is 45 for every
		screen 1057 wide or more) and centred only downwards, so the
		centred conversion carried every measured stop here 128 pixels
		to the right at 1536 x 865. See the note on ITBSpeech.panelPoint.
	--]]
	--[[ 2.13.26: through ITBAim, so every screen converts the same way
	     and the Shift+F11 probe reports the number this returns. --]]
	local function convert(sx, sy)
		if ITBAim ~= nil and ITBAim.convert then
			return ITBAim.convert(sx, sy, it.family or "panel")
		end
		return ITBSpeech.panelPoint(sx, sy)
	end
	if forClick then return convert(it.sx, it.sy) end
	return convert(it.tipx or it.sx, it.tipy or it.sy)
end

-- ------------------------------------------------------- what is known

--[[
	1.65.0: the saved core count is gone from this screen entirely.

	It came from SquadData - the saved squad - and on this screen it was
	wrong every time it mattered: it refused an upgrade as unaffordable
	that then installed, and after an installation was undone and a core
	came back it still said none were left. There is no live copy within
	reach here, and the top bar carries the real figure, so nothing in
	this module quotes one any more.
--]]

--[[
	WHETHER AN UPGRADE IS FITTED, FROM THE SCREEN RATHER THAN THE SAVE.

	1.64.0, and this replaces the record-based check 1.63.0 added.

	That check read healthPower and movePower off the mech - and those
	come from SquadData, which is the SAVED squad. It does not change
	while the player is on this screen, so it could never show an
	install or an undo. The log is unanimous: "Move upgrade changed
	nothing", "Undo changed nothing", "Install changed nothing", eight
	times over, while two screenshots taken either side of one press show
	Move going from 4 to 3. The record even read movePower { 1=3 },
	which is not a fitted flag at all.

	What IS live is the game's own tooltip, and it answers exactly this
	question. Every one of these across the logs:

	    Mech Movement | Base Move: 3                     not fitted
	    Mech Movement | Base Move: 3 | Move Upgrade: +1   fitted, move 4
	    Mech Health   | Base Health: 3                    not fitted

	So the stat is pointed at and its tooltip read. The upgrade line is
	there or it is not, and the two numbers add up to what the screen
	shows.
--]]

local STAT_POINTS = {
	--[[
		2.10.70: and what the PILOT adds, which the tooltip leaves out.

		    "the prime has health = 5 3 base adn 2 from the pilot
		     ability but the mod reads 3 health no update installed"

		The game's Health tooltip is only ever "Mech Health | Base
		Health: 3". A pilot's bonus is not in it, so adding base and
		upgrade gave 3 for a mech with 5.

		It is not hidden, though - the game draws the pilot's bonus as
		its own label on this very screen, and text.lua states the
		figure in the string itself:

		    Pilot_HealthShort  = "+2 Mech HP"
		    Pilot_MoveShort    = "+1 Mech Move"
		    Pilot_GridShort    = "+3 Grid DEF"
		    Pilot_ReactorShort = "+1 Mech Reactor"

		His 10:33 screen-open burst has "+3 Grid DEF" sitting in it,
		so these reach the mod already. Reading the number out of the
		drawn label means no table of which pilot grants what, and no
		guess about which skill slot it came from: if the game is
		drawing it, the pilot has it.
	--]]
	health = { sx = 947,  sy = 325, btn = "upgrade_health", word = "Health", base = "Base Health", up = "Health Upgrade", pilot = "Pilot_HealthShort" },
	move   = { sx = 1197, sy = 325, btn = "upgrade_move",   word = "Move",   base = "Base Move",   up = "Move Upgrade",   pilot = "Pilot_MoveShort" },
}

--[[
	Point at a stat, then read what the game says about it.

	The reading is handed to onDone rather than returned: the tooltip
	only appears once the mouse has arrived, which is not this frame.
--]]
local function readStat(which, onDone)
	local spot = STAT_POINTS[which]
	if spot == nil then return onDone(nil) end

	local before = {}
	for id, e in pairs(ITBScreenText.prev or {}) do before[id] = e.text or true end

	if ITBScreenText then ITBScreenText.forceUntil = os.clock() + 4.0 end

	--[[
		2.13.25: THE GAME'S OWN BUTTON FIRST, AND A PINNED POINT AFTER.

		    "on mech screen: health is reading 3 movement in stead of
		     3 health"

		Exactly what it says. images.lua:1072 and 1079:

		    Buttons["upgrade_health"] = Button(Rect2D(health_loc, Point(122,32)),"",12)
		    Buttons["upgrade_move"]   = Button(Rect2D(move_loc,   Point(122,32)),"",12)

		with health_loc and move_loc 169 pixels apart on the same row.
		The measured Health point converted to render x 759 at 1536 x
		865, and the Move button covers 716 to 838: the cursor was
		standing on Move, so the game drew the Move tooltip and the mod
		read it out faithfully. 128 of those pixels are the centred
		conversion's error on a left-pinned screen; the rest is the gap
		between the two buttons being smaller than the error.

		Both buttons carry real rectangles, so the stat is now pointed
		at the one the game drew, by name. The measured point stays as
		the fallback and is converted with panelPoint.
	--]]
	local x, y
	if spot.btn ~= nil and ITBUiButtons ~= nil and ITBUiButtons.liveByKey then
		local ok, e = pcall(ITBUiButtons.liveByKey, spot.btn)
		if ok and type(e) == "table" and type(e.cx) == "number" then
			x, y = e.cx, e.cy
			LOGF("ITB MechScreen: %s read at the game's own Buttons[%s] "
				.. "(%d,%d) %dx%d -> (%d,%d)", which, spot.btn,
				e.x, e.y, e.w, e.h, x, y)
		end
	end
	if x == nil then
		x, y = ITBSpeech.panelPoint(spot.sx, spot.sy)
		LOGF("ITB MechScreen: %s read at the measured point -> (%d,%d) "
			.. "of %dx%d", which, math.floor(x + 0.5), math.floor(y + 0.5),
			ScreenSizeX(), ScreenSizeY())
	end
	ITBSpeech.hover(x, y)

	modApi:scheduleHook(1100, function()
		pcall(function()
			local lines = {}
			for id, e in pairs(ITBScreenText.prev or {}) do
				if type(e.text) == "string" and e.text ~= "" and e.text ~= id then
					lines[#lines + 1] = e.text
				end
			end

			local base, up = nil, nil
			for _, t in ipairs(lines) do
				local b = t:match(spot.base .. ":%s*(%-?%d+)")
				if b then base = tonumber(b) end
				local u = t:match(spot.up .. ":%s*%+?(%-?%d+)")
				if u then up = tonumber(u) end
			end

			LOGF("ITB MechScreen: %s tooltip - base %s, upgrade %s",
				which, tostring(base), tostring(up))
			onDone({ base = base, up = up, word = spot.word })
		end)
	end)
end

--[[
	The reading in words: "Move is 4, base 3 plus the 1 upgrade".

	1.90.0 says whether the upgrade is on in the same words the weapon
	upgrades use. "Why on health update don't I get the message update is
	already toggled?" - because this said "base 3 plus the 2 upgrade" and
	left the player to work out that the upgrade must therefore be fitted,
	while the weapon stops had been saying "already installed" outright
	since 1.87.0. The game's own tooltip is still the source: the upgrade
	line is drawn only when it is fitted.
--]]
local function statWords(r)
	if r == nil or r.base == nil then return nil end
	if r.up == nil or r.up == 0 then
		return string.format("%s is %d, upgrade not installed", r.word, r.base)
	end
	return string.format("%s is %d, base %d plus the %d upgrade, already installed",
		r.word, r.base + r.up, r.base, r.up)
end

--[[
	What the game knows about this item, in words. Nil when the screen is
	the only source, in which case hovering does the work.
--]]
--[[
	The pilot in words: who, what he can do, what it costs, how far along.

	The ability comes from the game's own tables rather than from a tooltip,
	because the game draws no tooltip for this stop at all - "no tooltip for
	Pilot after 10 tries" appears four times in the 13 October log. The
	wording is still the game's: text_tooltips.lua resolves a skill through

	    Pilot_<skill>_Title   "Preemptive Strike"
	    Pilot_<skill>_Text    "Deploy anywhere on the map, damaging
	                           adjacent enemies."

	and pilots.lua carries the price beside it: Pilot_Warrior has
	Skill = "Deploy_Anywhere" with PowerCost = 1.
--]]
function ITBMechScreen.pilotLine(pawn)
	local def, id, name = pilotDef(pawn)

	--[[
		The game's lines end in a full stop of their own, and joining them
		with another gives "per kill.. 35 / 50" - a stumble out loud. The
		same trim the tooltip reader uses is applied here.
	--]]
	local function trim(s)
		return (tostring(s):gsub("[\r\n]+", " "):gsub("%s*%.%s*$", ""))
	end

	local bits = {}
	if name ~= nil and name ~= "" then bits[#bits + 1] = name end

	local skill, cost = nil, nil
	if type(def) == "table" then
		skill = (type(def.Skill) == "string" and def.Skill ~= "") and def.Skill or nil
		cost  = tonumber(def.PowerCost) or nil
	end

	if skill ~= nil then
		local title = text("Pilot_" .. skill .. "_Title")
		local what  = text("Pilot_" .. skill .. "_Text")
		if title then bits[#bits + 1] = trim(title) end
		if what then bits[#bits + 1] = trim(what) end
		if cost ~= nil and cost > 0 then
			bits[#bits + 1] = string.format(
				"it needs %d point%s of reactor power, on the Pilot power stop",
				cost, (cost == 1) and "" or "s")
		end
	elseif type(def) == "table" then
		bits[#bits + 1] = "no special ability"
	end

	--[[
		The experience the screen drew, which is the game's own wording and
		knows what the next rank costs; the record's bare count otherwise.
	--]]
	--[[
		2.11.59: and only when it is about THIS pilot. A figure
		captured before the last swap is the departing pilot's, and
		saying nothing is better than saying his.
	--]]
	local xpFresh = (M.pilotXpSeq or 0) == (M.pilotMoveSeq or 0)
	if not xpFresh and (M.pilotXp or M.xpWords) then
		LOGF("ITB MechScreen: the experience on screen (%s) was read "
			.. "before the last pilot move, so it is not said",
			tostring(M.pilotXp or M.xpWords))
	end
	if xpFresh and type(M.pilotXp) == "string" and M.pilotXp ~= "" then
		bits[#bits + 1] = M.pilotXp:gsub(" xp$", " experience")
	elseif xpFresh and type(M.xpWords) == "string" and M.xpWords ~= "" then
		--[[
			Gated the same way: xpWords comes from the saved squad,
			and SquadData does not move while this screen is open, so
			after a swap it names the pilot who left just as the
			screen burst does.
		--]]
		bits[#bits + 1] = M.xpWords:gsub(" xp$", " experience")
	elseif M.pilotPut == nil and type(pawn) == "table"
		and type(pawn.pilot) == "table" and pawn.pilot.exp then
		bits[#bits + 1] = tostring(pawn.pilot.exp) .. " experience"
	end

	LOGF("ITB MechScreen: the pilot - put %s, screen %s, id %s, skill %s, "
		.. "power %s, xp %s",
		tostring(M.pilotPut), tostring(M.pilotName), tostring(id),
		tostring(skill), tostring(cost), tostring(M.pilotXp or M.xpWords))

	if #bits == 0 then return nil end
	return table.concat(bits, ". ")
end

--[[
	WHERE THIS MECH'S REACTOR POWER HAS GONE (2.9.2).

	The saved record keeps one array per thing power can be spent on, with
	one entry per point, and a non-zero entry is a point that is in it.
	From the 13 October mech:

	    movePower { 1=1 }                 one point on the Move upgrade
	    healthPower { 1=0 }               nothing on Health
	    primary_mod1 { 1=0 2=0 }          nothing on the first upgrade
	    primary_power { }                 the weapon costs nothing to run

	Which is the answer to "why will it not let me power the pilot": the
	single point is on the Move upgrade, and the game will not spend it
	twice.

	These come from SquadData, so they are right when the screen opens and
	stale after anything is moved. The wording says so.
--]]
function ITBMechScreen.powerSpentWhere(pawn)
	if type(pawn) ~= "table" then return nil end

	local function filled(field)
		local t = pawn[field]
		if type(t) ~= "table" then return 0 end
		local n = 0
		for _, v in pairs(t) do
			if (tonumber(v) or 0) > 0 then n = n + 1 end
		end
		return n
	end

	local places = {
		{ field = "movePower",       word = "the Move upgrade" },
		{ field = "healthPower",     word = "the Health upgrade" },
		{ field = "primary_mod1",    word = "weapon 1's first upgrade" },
		{ field = "primary_mod2",    word = "weapon 1's second upgrade" },
		{ field = "secondary_mod1",  word = "weapon 2's first upgrade" },
		{ field = "secondary_mod2",  word = "weapon 2's second upgrade" },
		{ field = "primary_power",   word = "weapon 1 itself" },
		{ field = "secondary_power", word = "weapon 2 itself" },
	}

	local said, total = {}, 0
	for _, p in ipairs(places) do
		local n = filled(p.field)
		if n > 0 then
			total = total + n
			said[#said + 1] = string.format("%d on %s", n, p.word)
		end
	end

	if total == 0 then
		local free, _, all = ITBMechScreen.reactorFromRecord(pawn)
		if all == nil then return nil end
		if free and free > 0 then
			return string.format("%d point%s free as the screen opened",
				free, (free == 1) and "" or "s")
		end
		return nil
	end

	return string.format("As the screen opened the mech's power was %s",
		table.concat(said, ", "))
end

--[[
	2.10.67: WHETHER THE PILOT'S ABILITY HOLDS A POINT, BY SUBTRACTION.

	    "The screen does not say whether the ability is powered."

	It does not, and 2.10.63 was right that neither Pilot_Powered nor
	Pilot_PowerReq is ever drawn where the text hook can see it. But
	the record can answer it without either of them.

	The reactor says how many points are SPENT. powerSpentWhere above
	knows every place a point can sit except one: the pilot's ability
	takes a point from the same pool and has no array of its own.
	So whatever is spent and cannot be accounted for is on the pilot.

	His own screen, from the log beside that sentence:

	    iUsedPower 2
	    movePower { 1=1 }           1 accounted
	    secondary_power { 1=1 }     1 accounted
	                                -> 0 left, so the ability is NOT
	                                   powered, which is why Enter
	                                   had something to do.

	Like every figure from this record it is true as the screen opens
	and frozen after, so it is said that way and the pips are what
	answer a press.

	nil when the reactor cannot be read at all - that is not a no.
--]]
function ITBMechScreen.pilotPowerFromRecord(pawn)
	if type(pawn) ~= "table" then return nil end

	local _, used = ITBMechScreen.reactorFromRecord(pawn)
	if type(used) ~= "number" then return nil end

	local accounted = 0
	for _, field in ipairs({ "movePower", "healthPower",
		"primary_mod1", "primary_mod2", "secondary_mod1",
		"secondary_mod2", "primary_power", "secondary_power" }) do
		local t = pawn[field]
		if type(t) == "table" then
			for _, v in pairs(t) do
				if (tonumber(v) or 0) > 0 then accounted = accounted + 1 end
			end
		end
	end

	--[[
		2.11.65: AND NOT ONCE ANYTHING HAS BEEN SPENT THIS VISIT.

		    "I installed 2 cores and I powered the ability of my broot
		     mech but the mod kept telling me not powered"

		This arithmetic is sound and its inputs are frozen. His 20:16
		log:

		    20:16:08  the reactor says 4 point(s) spent and 4 can be
		              placed, so the pilot's ability holds 0
		    20:16:10  (the node pressed)
		    20:16:10  reactor { ... iUsedPower=4 ... }
		              healthPower {1=1} movePower {1=1}
		              primary_mod1 {1=1 2=1}
		    20:16:11  the reactor says 4 point(s) spent and 4 can be
		              placed, so the pilot's ability holds 0

		Four accounted against four spent, identical before and after
		- because iUsedPower and every one of those arrays come out of
		SquadData, which does not move while this screen is open. That
		has been written up here since 1.64.0. The sum was true when
		the screen opened and wrong the instant he spent two more
		cores on the ability.

		So the moment the mod has pressed this node, or a core has
		gone in since the screen opened, the record is known to be
		behind and says nothing rather than saying zero. The pips
		cannot cover for it either: there is no pilot line in the
		sweep (line 2 is weapon 1's upgrade row), which is exactly why
		the screen's own words are asked for first.
	--]]
	local spentHere = false
	if M.pilotPressAt ~= nil then spentHere = true end
	if type(M.coresAtOpen) == "number" and type(M.coresNow) == "number"
		and M.coresNow < M.coresAtOpen then
		spentHere = true
	end
	if spentHere then
		LOGF("ITB MechScreen: the record says %d spent and %d placed, but "
			.. "power has gone in since this screen opened and the record "
			.. "does not move - so it cannot say whether the ability is "
			.. "powered", used, accounted)
		return nil
	end

	LOGF("ITB MechScreen: the reactor says %d point(s) spent and %d can be "
		.. "placed, so the pilot's ability holds %d",
		used, accounted, math.max(0, used - accounted))
	return (used - accounted) > 0
end

local function knownFor(it, pawn)
	--[[
		2.10.23: a page arrow says whether there is a page that way.

		The game draws arrow_up.png when there is somewhere to go and
		arrow_up_off.png when there is not, so the picture answers the
		question without pressing anything. This is checked before the
		pawn test below, because paging the shelf has nothing to do with
		which mech is on screen.
	--]]
	if it.pager ~= nil then
		local word = (it.pager == "up") and "previous" or "next"
		if ITBUiScan == nil or ITBUiScan.drawnMatching == nil then
			return it.name
		end
		local ok, paths = pcall(ITBUiScan.drawnMatching, it.imgKey, 6)
		if not ok or type(paths) ~= "table" or #paths == 0 then
			return it.name
		end
		local live = false
		for _, p in ipairs(paths) do
			if not tostring(p):find("_off%.png$") then live = true end
		end
		if live then
			return string.format("Storage, %s page", word)
		end
		return string.format("Storage, no %s page", word)
	end

	--[[
		2.11.30: THE PILOT STOP DOES NOT NEED THE SAVE TO NAME THE PILOT.

		    "after finishing the mission going to the mech custom screen
		     the 1st line is pilot without any name or experience"

		His 13:55:20 log, the screen opening:

		    SquadData carries no pawn tables (skip_pawns=true), so pilot
		      level and experience cannot be read on this screen

		which 2.10.45 wrote and then let stop the reading dead: with no
		pawn table currentPawn() is nil, and this function turns round at
		the gate below before any stop gets a chance to answer. So the
		first line was the bare word "Pilot".

		One second later the same log has the answer sitting there:

		    13:55:21  the screen names the pilot Ralph Karlsson, ability
		              Experienced. Gain +2 bonus XP per kill.

		captureScreen reads the name off the screen and prices the
		ability from the game's own pilot entry, and pilotDef has taken
		M.pilotName ahead of the save since 2.9.0. None of that needs
		SquadData. So the pilot stop is answered before the gate, and
		what skip_pawns really costs - the level and the experience
		figure - is all that goes missing, with 2.10.45's line still
		explaining why.
	--]]
	if it.kind == "pilot" and pawn == nil then
		if M.pilotPut == false then return "No pilot. The mech flies itself." end
		return ITBMechScreen.pilotLine(nil)
	end

	if pawn == nil then return nil end

	--[[
		Health and move are left to the game's own tooltip.

		They came from different places and meant different things: health
		from the save, where max_health already includes fitted upgrades,
		so it read 5; move from the mech's base definition, which does not,
		so it read 3 while the screen showed 3 plus 1. Reporting one total
		and one base is worse than reporting neither - the game's tooltip
		explains both the same way, so it is what speaks here.
	--]]
	if it.kind == "health" or it.kind == "move" then
		return nil

	--[[
		1.63.0: "not affordable" is gone from both of these.

		It was worked out from the saved core count, and that count was
		wrong - the screen said the move upgrade was not affordable, the
		upgrade installed, and the mech came out of the test with four
		movement. A wrong refusal at the moment of deciding is worse than
		no refusal at all, so what is said now is the cost, whether the
		slot is already filled, and - after the press - what actually
		changed.
	--]]
	--[[
		1.64.0: no claim about whether it is fitted.

		The only record this could be read from is the saved squad, and
		that record is stale by design - it told the player the upgrade
		was already in when it was not, every single time. The cost is
		said, Enter toggles it, and the mod reads the stat back
		afterwards and says what the mech ended up with. An answer after
		the fact that is right beats one before it that is wrong.
	--]]
	elseif it.kind == "healthUp" then
		return "Plus 2 health, costs 1 core, Enter toggles it"

	elseif it.kind == "moveUp" then
		return "Plus 1 move, costs 1 core, Enter toggles it"

	elseif it.kind == "weapon1" or it.kind == "weapon2" then
		--[[
			1.78.0 says NOTHING about this slot from the saved record.

			1.77.0 took the weapon's name and its power from
			ptable.secondary and ptable.secondary_power, and both are
			written at save time, not when the player moves something. A
			session dragged the Electric Whip out of the second slot and
			onto the shelf, and the record went on reporting
			"secondary = Prime_Lightning, secondary_power = 0" for the
			rest of the visit - so the mod had the same weapon in two
			places at once, which is exactly what the player reported.

			What IS current is the screen. Hovering the slot makes the
			game describe whatever is actually in it, in its own words,
			and that is what focusItem does a moment later; an empty slot
			says nothing and is reported as empty. The power state comes
			from the pip drawn under the slot, counted off the picture.
		--]]
		return it.name

	elseif it.upIndex ~= nil then
		--[[
			1.79.0: this upgrade, not every upgrade.

			Both upgrade stops under a weapon read out the whole list -
			"Dash costs 2 cores. +2 Damage costs 3 cores" - so the two
			stops said the same thing and neither told you which one you
			were standing on. Each now names its own.

			The weapon id still comes from the saved record, which is the
			one place it may lag; the hover a moment later is the live
			word, and the cost is a property of the weapon rather than of
			this visit, so a stale name costs a wrong title and nothing
			more.
		--]]
		--[[
			Written out rather than as "a and b or c". With an empty
			second slot pawn.secondary is nil, the and gives nil, and the
			or quietly hands back the FIRST weapon - so both of weapon
			two's upgrade stops recited weapon one's. A test of the stop
			list caught it the moment the stops were separated.
		--]]
		local weapon = nil
		if it.wparent == 2 then weapon = pawn.secondary else weapon = pawn.primary end
		if weapon == nil then return it.name .. ", no weapon in that slot" end
		weapon = tostring(weapon)
		local def = rawget(_G, weapon)
		if type(def) == "table" and type(def.UpgradeCost) == "table" then
			local upName = text(weapon .. "_Upgrade" .. it.upIndex)

			--[[
				2.10.68: AN EMPTY STRING IS NOT A NAME.

				    "18 of 25. , not installed
				     19 of 25. , not installed"

				Both of weapon 2's upgrade stops, with nothing in front
				of the comma. Weapon 2 is Passive_Burrows, a passive,
				and a passive has no upgrades - so the game has no
				Passive_Burrows_Upgrade1 to give and hands back an
				empty string.

				In Lua the empty string is TRUE, so `if upName then`
				let it straight through and every branch below built a
				sentence around nothing. The guard that was meant to
				catch a missing name never fired once.

				It is the same shape as the nil-versus-false trap in
				upgradeFitted above: a value that means "there is none"
				being tested for existence rather than for content.
			--]]
			if type(upName) ~= "string" or upName:match("^%s*$")
				or upName == weapon .. "_Upgrade" .. it.upIndex then
				upName = nil
			end
			local cost = def.UpgradeCost[it.upIndex]
			local fitted = ITBMechScreen.upgradeFitted(pawn, it.wparent, it.upIndex)

			--[[
				2.10.22: three answers, not two. nil from upgradeFitted
				means the mod cannot tell - see the note there - and it
				used to fall into the "not installed" branch, which is
				how an upgrade he had just bought was reported as
				missing. Unknown is now said as unknown.
			--]]
			if upName and cost then
				if fitted == true then
					return string.format("%s, already installed", upName)
				end
				if fitted == false then
					return string.format("%s, not installed, costs %d core%s",
						upName, cost, (cost == 1) and "" or "s")
				end
				return string.format("%s, costs %d core%s; the mod cannot tell "
					.. "yet whether it is installed", upName,
					cost, (cost == 1) and "" or "s")
			end
			if upName then
				if fitted == true then return upName .. ", already installed" end
				if fitted == false then return upName .. ", not installed" end
				return upName
			end
		end

		--[[
			2.10.68: and with no name to give, say which stop this is
			and that there is nothing in it, rather than a comma.
		--]]
		LOGF("ITB MechScreen: %s - %s has no upgrade %d, so the stop says "
			.. "so instead of naming nothing",
			tostring(it.name), tostring(weapon), it.upIndex)
		return string.format("%s. No upgrade here.", it.name)

	elseif it.kind == "reactor" then
		-- 1.77.0: the figures follow a moment later, read off the column
		-- itself by focusItem, because the saved record is not current.
		return "Reactor"

	--[[
		2.9.0: the pilot's power node, priced from the game's own entry.

		"It needs a power but I can't reach it." The price is certain
		before anything is pressed - pilots.lua carries PowerCost beside
		the skill - so it is said outright, and whether the point is
		actually in is read back off the reactor after the press.
	--]]
	elseif it.pilotPower then
		if M.pilotPut == false then
			return "Pilot power. No pilot in the mech."
		end
		local def = pilotDef(pawn)
		local cost = (type(def) == "table") and tonumber(def.PowerCost) or nil
		local skill = (type(def) == "table" and type(def.Skill) == "string"
			and def.Skill ~= "") and def.Skill or nil
		if cost == nil or skill == nil then
			-- Nothing known about this pilot: the hover may still say.
			return nil
		end
		if cost == 0 then
			return "Pilot power. This pilot's ability needs no reactor power."
		end

		--[[
			2.9.2 says WHERE the mech's power already is, which is the one
			thing the player needed and the one thing this screen never told
			him.

			"In the 2nd mech I am not able to power the pilot ability." The
			mech had a single point and it was spent, so the game was right
			to refuse - and his record says exactly where it went:

			    movePower { 1=1 }        the point is on the Move upgrade
			    healthPower { 1=0 }
			    primary_mod1 { 1=0 2=0 }
			    primary_mod2 { 1=0 2=0 3=0 }
			    reactor { iNormalPower=0 iUsedPower=1 ... }

			The old line said "needs 1 point of reactor power" and stopped
			there, which leaves a blind player pressing Enter at a node the
			game will not accept, with nothing to tell him why.

			These fields are from the saved squad, so they are right when
			the screen opens and go stale as soon as anything is moved -
			which is why this is phrased as where the power WAS and the
			figure after a press comes from the game's own words instead.
		--]]
		--[[
			2.10.67: THE ANSWER FIRST, AND ONLY THE ANSWER.

			What this used to read out, every single time he landed on
			the stop:

			    "Pilot power. Preemptive Strike needs 1 point of
			     reactor power. As the screen opened the mech's power
			     was 1 on the Move upgrade, 1 on weapon 2 itself.
			     Enter puts a point in, or takes it back out.
			     Deploy anywhere on the map, damaging adjacent
			     enemies. The screen does not say whether the ability
			     is powered."

			    "the kind of sentense I hate to hear"

			Every clause of that was added for a real reason and
			together they bury the one thing he came for. Worse, the
			sentence spends four clauses not answering the question
			and then admits, last, that it cannot.

			So: the ability, then powered or not, and stop. The
			inventory of where the power sits is useful exactly when
			there is none spare to give - a point he cannot place -
			so it is kept for that case and dropped otherwise. The
			line about what Enter does is a tutorial, not news, and
			it goes.
		--]]
		local title = text("Pilot_" .. skill .. "_Title") or "The ability"
		local on    = ITBMechScreen.pilotPowerFromRecord(pawn)

		if on == true then
			return string.format("Pilot power. %s, powered.", title)
		end

		local bits = { string.format("Pilot power. %s, not powered", title) }
		if on == nil then
			bits = { string.format("Pilot power. %s. The record does not "
				.. "say whether it is powered", title) }
		end

		--[[
			Only when there is nothing spare to give it, because then
			where the points went is the reason a press will fail.
		--]]
		local free = ITBMechScreen.reactorFromRecord(pawn)
		if free == 0 then
			local where = ITBMechScreen.powerSpentWhere(pawn)
			if where then bits[#bits + 1] = where end
		end
		return table.concat(bits, ". ") .. "."

	elseif it.kind == "pilot" then
		--[[
			1.93.0: what this mod put here beats what the save remembers.

			SquadData does not move while this screen is open, so after a
			swap the record still names the old pilot - and the game draws
			no tooltip for this stop to correct it. M.pilotPut is set by
			the drag that did the moving, so it is the only live answer
			until the screen is reopened.
		--]]
		if M.pilotPut == false then
			return "No pilot. The mech flies itself."
		end

		--[[
			2.9.0: ONE ROUTE, AND IT NEVER NEEDED THE SCREEN'S NAME.

			1.94.0 preferred the name the screen drew and 2.8.0 hung the
			ability off it too, so when that name did not arrive - which is
			what the 13 October log shows, with no "names the pilot" line
			anywhere in it - the stop said nothing about the ability for the
			second release running. The three sources are now tried in
			order inside pilotLine, and an id from any of them is enough to
			price the ability and name it.

			The old swap message went with it. "Just moved in, reopen the
			screen for the full details" was an apology for not looking:
			M.pilotPut is a name, and a name finds the pilot's own entry.
		--]]
		local line = ITBMechScreen.pilotLine(pawn)
		if line ~= nil then return line end
		if type(pawn.pilot) ~= "table" then
			return "No pilot. The mech flies itself."
		end
		return nil
	end

	return nil
end

-- ------------------------------------------------------------- reading

--[[
	Is the mech screen open?

	1.61.0: it was open and the mod did not notice.

	The old test asked ITBScreenText whether one of three string ids had
	been drawn, and that register only holds what the game ASKED FOR on
	the last frame. On this screen the game asks for its labels once, when
	the screen appears, and then not again: the log shows a single burst
	carrying UNDO, INSTALL, STATS, REACTOR, PILOT, Health:, Move:, +1
	Move and the rest, and after that only tooltip text as the mouse
	moved. So the test was true for a frame or two and false ever after,
	and the whole screen - the reactor, the move upgrade, everything -
	stayed silent.

	1.62.0 WITHDRAWS the fix 1.61.0 made for that. It asked the button
	registry whether upgrade_test had a usable rectangle - and the
	registry holds EVERY button in the game at all times, carrying
	whatever position it last had. The rectangle is always sane, so the
	answer was always yes, and the mech screen claimed the main menu
	before the game had even finished loading: "MechScreen: open, the
	arrows are mine" at 18:21:30, with no matching close. A rectangle
	existing is not a button being drawn, which is exactly why
	ITBUiButtons.visible() pairs buttons with their on-screen text in the
	first place, and I ignored the reason that code was written that way.

	So the text is the test again, with its known weakness, plus a short
	grace period that costs nothing. To do better the mod needs to know
	which ARTWORK this screen draws, since artwork is checked by the
	scanner rather than requested by the game - so the moment the text
	route fires, every image on screen is written to the log. The next
	one names them, and then this can be settled properly.
--]]
-- Far enough back that "seen recently" is false before it is ever set:
-- os.clock starts near zero, so -1 would read as a second ago.
local lastSeen = -1e9

local function visible()
	local now = os.clock()
	local seen = false

	if ITBScreenText ~= nil then
		seen = ITBScreenText.visible("Upgrade_Reactor")
			or ITBScreenText.visible("Button_Upgrade_Test")
			or ITBScreenText.visible("Button_Upgrade_Undo")
			or ITBScreenText.visible("TipTitle_UpgradeReactor")
	end

	if seen then
		--[[
			Once per opening, write down every image the scanner can see.
			One of them belongs to this screen and to no other, and that
			is the signal this test actually needs.
		--]]
		if (now - lastSeen) > 10 then
			pcall(function()
				if ITBUiScan == nil or ITBUiScan.drawn == nil then return end
				if ITBUiScan.hurry then ITBUiScan.hurry() end
				modApi:scheduleHook(700, function()
					pcall(function()
						--[[
							1.64.0: the island map is left out.

							The first attempt sorted every path and cut
							the line at 900 characters, and since the
							island artwork sorts first that is all that
							survived - 63 images logged, not one of them
							belonging to this screen. The map behind the
							window is never the evidence wanted here.
						--]]
						local list = ITBUiScan.drawn(2)
						local names = {}
						for _, e in ipairs(list or {}) do
							local p = tostring(e.path)
							if not p:find("island") then names[#names + 1] = p end
						end
						table.sort(names)
						LOGF("ITB MechScreen: %d image(s) on this screen, map artwork aside: %s",
							#names, table.concat(names, " "):sub(1, 900))

						--[[
							1.84.0: where the power artwork actually is.

							POWER_LINES were measured off screenshots by
							hand, and the 8 October log shows every one of
							the six reading "0,0,1" - a single run of
							near-black, which is empty background. Rather
							than measure again and hope, the game is asked:
							each surface knows where it was last drawn, so
							these rectangles are the pip positions in the
							game's own coordinates, and the lines can be
							set from them instead of from my eye.

							Only the last draw of each path is recorded, so
							this gives position, not a count - which is all
							that is wanted here.
						--]]
						local rects = {}
						for _, e in ipairs(list or {}) do
							local p = tostring(e.path)
							--[[
								2.10.9: the arrows join this line. They are
								UNDO and INSTALL, and his 18:55 log drew
								both of them in their _off state all
								session without recording WHERE - so which
								arrow is which could not be settled from
								it. Now it can.
							--]]
							if p:find("power") or p:find("core") or p:find("star")
								or p:find("upgrade/arrow") then
								rects[#rects + 1] = string.format("%s (%d,%d) %dx%d",
									p:gsub("^.*/", ""), e.x or -1, e.y or -1,
									e.w or 0, e.h or 0)
							end
						end
						table.sort(rects)
						LOGF("ITB MechScreen: power, core, star and arrow artwork at: %s",
							table.concat(rects, " | "):sub(1, 900))

						--[[
							1.90.0: THE SWEEP IS GONE FROM HERE.

							1.86.0 ran it on every opening of this screen,
							and it cost two minutes of the companion's
							life. The 19:12 log is unambiguous:

							    19:12:06.729  PIPMAP: game (400,200) ...
							    19:14:08.214  PIPMAP: 23 run(s): ...

							122 seconds, and not one hover in between,
							because the companion handles one command at a
							time. Every hover the mod sent while it ran
							queued up behind it and was carried out after -
							so the storage slots, the pilot and the weapons
							all reported "empty", not because they were,
							but because nothing had been pointed at yet
							when the mod went looking for the tooltip. The
							reading that followed was taken from a screen
							that had moved on, which is why the top bar
							came back as one solid block of ink.

							The sweep did its job: it ran twice and gave
							the same 23 runs both times, and those numbers
							are written into POWER_LINES above. It is not
							needed again, so nothing calls it on a timer.
							ITBSpeech.pipMap stays available for when a
							layout question actually needs measuring.
						--]]
					end)
				end)
			end)
		end
		lastSeen = now
		return true
	end
	return (now - lastSeen) < 3.0
end

--[[
	1.78.0 splits the weapon row in two, one line per weapon, so each
	slot's own pip can be reported rather than only the total.

	Along such a line a weapon that is powered shows a run of bright
	yellow, one waiting for power shows a run of near-black about forty
	pixels wide, and a slot with no pip - an empty slot, or a starting
	weapon that costs nothing - shows the pale blue of the frame all the
	way across. Measured on two screenshots, one with the second slot
	empty and one with the Electric Whip in it unpowered.
--]]
--[[
	1.86.0: set from a sweep of the screen, not from my eye.

	The companion was asked to walk the whole panel and report every run
	of a definite pip colour. In the game's own coordinates it found:

	  power at 597,261 w23 | 597,264 w24 | 597,267 w23 | 601,269 w16
	  power at 557,379..397, runs up to 60 wide
	  spent at 577,475 w23 | 613,475 w23 | 577,480 w24 | 613,480 w24

	Three things fall out of that.

	First, the reactor row is at y 265, NOT in a column at x 465. The old
	first line ran vertically down x 465 where the sweep finds nothing at
	all, and because readPower took its total from that line the figures
	came out as "0 power, 2 in use, -2 free" - negative free power, said
	out loud.

	Second, the two bright-yellow pairs at y 475-483, x 577-601 and
	613-638, are the first weapon's upgrade pips: the player's screen had
	Dash fitted with both its pips lit, and the record agrees -
	primary_mod1 { 1=1 2=1 }. The second weapon's rows sit one column
	further right, at the same offset as its other stops.

	Third, and a trap: the wide green runs at y 379-397 are the mech's
	HEALTH BAR, which is the same green as a filled pip. No line may
	cross y 379-397 or it will count the health bar as reactor power.
--]]
local POWER_LINES = {
	{  800, 397, 1280, 397 },   -- 1: the reactor row            (game y 265)
	{  850, 718,  990, 718 },   -- 2: weapon 1, upgrade row 1    (game y 479)
	{ 1105, 718, 1245, 718 },   -- 3: weapon 2, upgrade row 1
	{  850, 793,  990, 793 },   -- 4: weapon 1, upgrade row 2    (game y 529)
	{ 1105, 793, 1245, 793 },   -- 5: weapon 2, upgrade row 2
	{  850, 653,  980, 653 },   -- 6: weapon 1's power pip, the STATE  (y 436)
	{ 1100, 653, 1240, 653 },   -- 7: weapon 2's power pip, the STATE
	{  850, 508,  980, 508 },   -- 8: weapon 1's CONTROL         (game y 339)
	{ 1100, 508, 1240, 508 },   -- 9: weapon 2's CONTROL
}
local REACTOR_LINE    = 1

--[[
	2.13.46: THERE IS NO LINE FOR THE HEALTH OR THE MOVE UPGRADE.

	"in the mech screen the core installed and free are not read
	 correctly while they were read before."

	His 19:15 log proves the gap rather than suggesting it. The health
	upgrade went in, and the game said so itself:

	    after Health upgrade - Health is 5, base 3 plus the 2 upgrade,
	      already installed

	and nine lines later:

	    Health upgrade left every pip exactly as it was
	      (0/0/1|0/0/1|0/0/1|0/0/1|0/0/1|0/0/1|0/0/1|0/0/1|0/0/1)

	A core was spent and not one measured pip moved, because none of the
	nine lines crosses the health row or the move row. Lines 2 to 5 are
	the two WEAPONS' upgrade rows; 6 and 7 are the weapons' own power;
	8 and 9 are the buttons. The mech's own two stat upgrades were never
	measured.

	So the mod cannot see a core spent there, and the reactor row's
	count of what is in use is short by whatever went into Health and
	Move. That is the fault he is describing.

	Where those rows are is a measurement, not a guess - POWER_LINES
	itself was placed by sweeping the screen rather than by eye, and
	1.86.0's note says so. The health and move upgrade buttons sit at
	game (608,249) and (777,249) on his 1280 x 721, which is (912,373)
	and (1165,373) in the 1920 x 1080 measurements these lines use. A
	pip row for either is within a few rows of that, so three
	candidates are asked for across each, and the answer comes back in
	the ordinary log beside the nine real lines.

	They are appended AFTER the nine, so every index above - the reactor
	line, UPGRADE_LINE, WEAPON_AIM_LINE - keeps its meaning.

	They cannot cross y 379 to 397: that band is the mech's health bar,
	the same green as a filled pip, which is the trap recorded above.
--]]
local DIAG_FIRST = 10
local DIAG_LINES = {
	{  860, 353,  965, 353 },   -- 10: above the health upgrade
	{  860, 373,  965, 373 },   -- 11: across it
	{  860, 413,  965, 413 },   -- 12: below it, clear of the health bar
	{ 1120, 353, 1225, 353 },   -- 13: above the move upgrade
	{ 1120, 373, 1225, 373 },   -- 14: across it
	{ 1120, 413, 1225, 413 },   -- 15: below it
}
local DIAG_WHAT = {
	[10] = "above the health upgrade",
	[11] = "across the health upgrade",
	[12] = "below the health upgrade",
	[13] = "above the move upgrade",
	[14] = "across the move upgrade",
	[15] = "below the move upgrade",
}

--[[
	The nine that are placed, plus the six being measured. One request,
	because the companion handles one command at a time and a second
	one would queue behind every hover the mod sends.
--]]
local function allLines()
	local t = {}
	for i, l in ipairs(POWER_LINES) do t[i] = l end
	for i, l in ipairs(DIAG_LINES) do t[DIAG_FIRST + i - 1] = l end
	return t
end

--[[
	2.10.66: TWO ROWS, TWO JOBS. BOTH MEASUREMENTS WERE RIGHT.

	2.10.62 concluded that y 653 "was never the weapon pip row" and
	moved everything to y 508. Half of that was correct and the other
	half broke the reading, and his 10:35 pair of logs shows both:

	    10:35:05  line 9 (y 508) holds h1111:h1202:h1229
	              line 7 (y 653) holds s1166

	    10:35:06  click (1112,508)
	    10:35:10  line 7 now holds h1166          <- it went OUT
	    10:35:55  click (1112,508) again
	    10:35:57  line 7 holds s1166 again        <- and back IN

	    "I pressed once and I heard the sound that the installation is
	     removed and I pressed it and I heard the sound when the
	     installation is on"

	So the press at y 508 toggles the pip drawn at y 653. y 508 is the
	CONTROL and y 653 is the STATE, and each of the two measurements
	that looked like they contradicted each other was a correct reading
	of a different thing:

	    1.75.0's screenshot    found the state pip, at y 653
	    his three JAWS clicks  found the control,   at y 508

	Reading the state off the control row is what produced

	    "Weapon 2 power - no tooltip, and the pip scan of line 9 found
	     0 pip(s)"

	about a weapon whose own record in the same log says "the screen
	opened with 1 of 1", and the screen said Not Powered=false. Three
	sources, two of them already right, and the mod reported from the
	one that was measuring the button.
--]]
local WEAPON_AIM_LINE = { 8, 9 }   -- where the press goes
local WEAPON_PIP_LINE = { 6, 7 }   -- where the state is drawn

--[[
	THE REACTOR, FROM THE RECORD. THE PIPS WERE NEVER THE RIGHT SOURCE.

	1.87.0, and this is the player's own account of the mechanics, which
	finally makes the saved fields readable:

	    "I have 3 cores installed and used 1 for the health update and 2
	     for the weapon update, and I have a core that is not installed...
	     you can install a core and don't use it to update anything, or
	     you can keep it not installed so in this case you can install it
	     in another mech."

	So there are two separate things, and the mod had been conflating
	them. A core sits either in the run's pocket, where it can go into
	ANY mech, or in this mech's reactor, where it is a point of reactor
	power that may or may not be spent on an upgrade. The top bar counts
	the pocket; the reactor counts this mech.

	Against that, the record from his 18:42 log reads exactly:

	    reactor { iNormalPower=0 iUsedPower=2
	              iBonusPower=0  iUsedBonus=1
	              iUndoPower=0   iUsedUndo=0 }

	    iUsedPower  2 points from cores, spent
	    iNormalPower 0 points from cores, still free
	    iUsedBonus  1 point from the PILOT, spent
	    iBonusPower  0 points from the pilot, still free

	2 + 1 = 3 points in use, which is his 1 on health plus 2 on the
	weapon upgrade, to the point. His third "core" is not a core at all:
	it is Maria Kim's +1 Mech Reactor, which the screen lists under
	PILOT. Two cores are in this reactor, and the pilot adds the third
	point for free.

	This replaces the pip row as the source of the figures. The pips
	disagreed with it - the sweep found one green run on the reactor row
	while the record says nothing is free - so that green belongs to
	something else drawn there, and no amount of re-aiming would have
	fixed a reading of the wrong thing.

	The 1.64.0 warning still applies: these fields come from SquadData
	and do NOT move while the screen is open. His log proves it twice
	over - the record after Install and after Undo is byte for byte the
	same, while the top bar correctly went 1, then 0, then 1. So the
	figures are right when the screen opens, which is when the question
	is asked, and the pocket count comes from the top bar, which is live.

	Returns free, used, total, and how much of each the pilot supplies.
--]]
function ITBMechScreen.reactorFromRecord(pawn)
	if type(pawn) ~= "table" then return nil end
	local r = pawn.reactor
	if type(r) ~= "table" then return nil end

	local function num(v) return tonumber(v) or 0 end
	local coreFree  = num(r.iNormalPower)
	local coreUsed  = num(r.iUsedPower)
	local bonusFree = num(r.iBonusPower)
	local bonusUsed = num(r.iUsedBonus)

	local free = coreFree + bonusFree
	local used = coreUsed + bonusUsed
	if free + used == 0 then return nil end

	return free, used, free + used, bonusFree + bonusUsed
end

--[[
	IS THE PILOT'S ABILITY RUNNING? THE GAME WRITES IT ON THE SCREEN.

	2.9.3. "Notice that OCR told me it is not powered but the mod doesn't
	have this info."

	The mod did have it and was throwing it away. The game draws the word
	beside the ability, and this module's own text register caught it twice
	in that session without ever passing it on:

	    19:38:54  burst: Deploy anywhere on the map, damaging adjacent
	              enemies. | (Unpowered)
	    19:38:57  the same again

	It arrived as a burst rather than through the stop's tooltip wait,
	which had already given up - "no tooltip for Pilot power after 10
	tries" - so nothing spoke it. Read directly from the register it needs
	no waiting at all.

	Unpowered is checked first, because it contains the other word.
	Returns a phrase, or nil when the screen has not said either way.
--]]
--[[
	2.11.65: A CACHED BURST IS NOT WHAT IS ON SCREEN NOW.

	    "I installed 2 cores and I powered the ability of my broot
	     mech but the mod kept telling me not powered"

	His 20:16 log, in four seconds:

	    20:16:08  burst: Mech can act twice if it does not move.
	              | (Unpowered)
	    20:16:09  the screen says the pilot's ability is not powered
	    20:16:10  (the power node pressed)
	    20:16:10  reactor { ... iUsedPower=4 ... }
	    20:16:11  Pilot power changed the pips, ... 0/0/1 ... ->
	              ... 2/0/3 ...
	    20:16:12  the screen says the pilot's ability is not powered

	The second verdict is the FIRST burst read again. ITBScreenText
	keeps lastBurst as a cache for F8 and it is not cleared when its
	text stops being drawn, so "(Unpowered)" from before the press
	answered a question asked after it.

	prev is the live frame and is kept. lastBurst is only consulted
	when it arrived no earlier than whatever moment the caller is
	asking about - after a press, that is the press.

	THE RECORD CANNOT SETTLE THIS EITHER, which is why the text is
	being asked at all. iUsedPower is a save field frozen while this
	screen is open: the mod's own tally of it was

	    healthPower {1=1}  movePower {1=1}  primary_mod1 {1=1 2=1}

	four points against iUsedPower = 4, "so the pilot's ability holds
	0" - true when the screen opened and wrong the moment he spent
	two more cores on it. And there is no pip line for the pilot's
	ability in the sweep (line 2 is weapon 1's upgrade row), so the
	pips cannot answer it either.

	So when nothing fresh says either way, the answer is that it
	cannot be read - not "not powered", which is a claim.
--]]
function ITBMechScreen.pilotPowerState(since)
	if ITBScreenText == nil then return nil end

	local seen = {}
	for _, e in pairs(ITBScreenText.prev or {}) do
		if type(e.text) == "string" then seen[#seen + 1] = e.text end
	end

	local burstAt = tonumber(rawget(ITBScreenText, "lastBurstAt"))
	local fresh = (since == nil)
		or (burstAt ~= nil and burstAt >= since)
	if fresh then
		for _, e in ipairs(ITBScreenText.lastBurst or {}) do
			if type(e.text) == "string" then seen[#seen + 1] = e.text end
		end
	elseif burstAt ~= nil then
		LOGF("ITB MechScreen: the last burst is %.1fs older than the press, "
			.. "so it is not used to say whether the ability is powered",
			since - burstAt)
	end

	for _, t in ipairs(seen) do
		if t:lower():find("unpowered") then return "not powered" end
	end
	for _, t in ipairs(seen) do
		if t:lower():find("^%(?powered%)?$") then return "powered" end
	end
	return nil
end

local UPGRADE_LINE    = { [1] = { 2, 4 }, [2] = { 3, 5 } }   -- weapon -> its two rows

--[[
	Whether a weapon upgrade is already fitted.

	"Is there a way to tell me that this upgrade is already on instead of
	saying click enter to activate it although it's already active?"

	Yes, and from two independent places. The record keeps one array per
	upgrade with one entry per pip, and a zero entry is a pip with no
	power in it:

	    primary_mod1 { 1=1 2=1 }     Dash, both pips lit - fitted
	    primary_mod2 { 1=0 2=0 3=0 } +2 Damage, nothing in it - not fitted

	which matches that session's screen exactly: Dash showing two yellow
	dots, +2 Damage greyed out.

	The warning written here in 1.64.0 still stands - these arrays come
	from SquadData and do NOT move while the screen is open, so they
	cannot show an install made a moment ago. They are right when the
	screen opens, which is when this question is actually asked. Where a
	pip line covers the upgrade's own row the drawing is preferred, since
	that IS live, and the sweep of 8 October proved those rows are aimed
	correctly: the two yellow runs at y 475-483 are Dash's two pips.

	Returns true, false, or nil when neither source can say.
--]]
--[[
	2.10.22: NOTHING READ BEFORE THE PRESS MAY ANSWER FOR AFTER IT.

	    "in my 1st prime and 3rd range mechs I have updated their weapons
	     but mod is keep telling update is not installed. in addition,
	     after updating or removing anything on this screen the mod is
	     not updating its information and keep saying the original status
	     of the screen."

	The second sentence is the cause of the first, and his log shows both
	sources of truth frozen.

	THE SAVED RECORD does not move while the screen is open. Three dumps,
	two of them after he pressed something:

	    11:08:23  mech record as the screen opened
	                primary_mod1 { 1=1 2=2 }  primary_mod2 { 1=0 2=0 3=0 }
	    11:09:00  mech record after Move upgrade
	                primary_mod1 { 1=1 2=2 }  primary_mod2 { 1=0 2=0 3=0 }
	    11:09:11  mech record after Health upgrade
	                primary_mod1 { 1=1 2=2 }  primary_mod2 { 1=0 2=0 3=0 }

	and again on the Artillery Mech, before and after the install at
	11:10:36 - identical both times. This is the SquadData staleness
	already known from pilot names and the money figure: the table is
	rewritten when the game saves, not when the player presses a button.
	report() clears M.pawn and re-reads, but re-reading an unchanged
	table gets the same answer.

	THE PIPS do move - they are read off the screen, which is live - but
	they were only ever read when the screen OPENED. His companion log
	has exactly two readings, at 11:05:59 and 11:07:53, and he installed
	weapon upgrades at 11:10:36 and 11:11:12. Nothing re-read them.

	So upgradeFitted consulted a picture of the screen from before the
	install, found a hollow pip, and said "not installed" about an
	upgrade he had just paid for.

	Both are fixed at the source - report() now re-reads the pips after
	every press - and this function will no longer answer from a reading
	older than the press that may have changed it. When it cannot know,
	it says nil, and the caller says so out loud rather than guessing.
--]]
function ITBMechScreen.upgradeFitted(pawn, wparent, upIndex)
	--[[
		A press invalidates everything read before it. The pips are
		re-read a moment later; until they arrive, and if they never do,
		the honest answer is "I cannot tell".
	--]]
	local stale = (M.pressedAt ~= nil)
		and ((M.pipsAt or 0) < M.pressedAt)

	-- The drawing first: it is live where it can be read.
	local rows = M.pips
	local lines = UPGRADE_LINE[wparent]
	if not stale and type(rows) == "table" and lines ~= nil then
		local r = rows[lines[upIndex]]
		if type(r) == "table" then
			if (r.spent or 0) > 0 then return true end
			if (r.hollow or 0) > 0 then return false end
		end
	end

	--[[
		The saved record is the fallback, and only while nothing has been
		pressed. After a press it is known to be behind the screen, and a
		confident wrong answer is worse than none.
	--]]
	if M.pressedAt ~= nil then return nil end

	if type(pawn) ~= "table" then return nil end
	local field = ((wparent == 2) and "secondary" or "primary")
		.. "_mod" .. tostring(upIndex)
	local arr = pawn[field]
	if type(arr) ~= "table" then return nil end

	local seen, lit = 0, 0
	for _, v in pairs(arr) do
		seen = seen + 1
		if tonumber(v) ~= nil and tonumber(v) ~= 0 then lit = lit + 1 end
	end
	if seen == 0 then return nil end
	return lit > 0
end

--[[
	Declared here, defined further down.

	1.73.0: activate() asks for the mech's record to be written after a
	press, and logFields is defined below it. Without this line that name
	is a global inside activate - nil - and the pcall around it swallowed
	the failure whole. A test of what reaches the log caught it; a session
	would only have shown a log with nothing in it.
--]]
local logFields

--[[
	Did that press change anything, and if not, does the game say why?

	2.10.26. Called once, with the fresh pips already in hand, so it is
	a comparison of two readings the mod has rather than a new guess.

	The free-power figure comes from the saved record, which is the only
	source that has ever agreed with what the player can see (see
	sayPower). It is reported, never obeyed: 0 free is a reason the game
	may have refused, not a reason for the mod to refuse anything.
--]]
--[[
	2.10.58: DID THAT ACTUALLY POWER THE WEAPON?

	    "I am trying to see if I power my passive weapon with my prime
	     mech, but I didn't know if enter has powered it or not"

	The mod could not tell him, and worse, what it was watching would
	have told him the wrong thing. His 22:16 log:

	    22:16:38  secondary = Passive_Burrows
	    22:16:38  secondary_power { 1=0 }
	    22:16:39  Weapon 2 power changed the pips,
	              ...|0/0/1 -> ...|0/0/3

	The pips changed, which is the test reportNoChange uses, so the
	press looked like it had worked. It had not: secondary_power[1] is
	still 0, and 0 is exactly what "not powered" means - the mod loader's
	own pawn code treats a weapon as powered when ptable.<slot>_power[1]
	is non-zero, which is already written down beside the record dump in
	this file.

	So the pictures are no longer asked. The record is the game's own
	answer and it is unambiguous: how many of this weapon's power points
	are filled, before the press and after it.
--]]
local function powerSlotFor(what)
	local n = tostring(what):match("^Weapon (%d) power")
	if n == "1" then return "primary_power",   "primary"   end
	if n == "2" then return "secondary_power", "secondary" end
	return nil
end

-- "how many of this weapon's power points are filled, out of how many"
local function powerState(field)
	local pawn = currentPawn()
	if type(pawn) ~= "table" then return nil end
	local t = pawn[field]
	if type(t) ~= "table" then return nil end

	local filled, total = 0, 0
	for _, v in pairs(t) do
		total = total + 1
		if tonumber(v) ~= nil and tonumber(v) ~= 0 then filled = filled + 1 end
	end
	return { filled = filled, total = total }
end

--[[
	2.10.60: THE RECORD IS FROZEN ON THIS SCREEN. ASK THE SCREEN.

	2.10.58 read the mech record to decide whether a press had powered a
	weapon. His 22:35 log proves the record cannot answer that, because
	it does not change while the screen is open. The dump as the screen
	opened and the dump after an install the game CHARGED HIM A CORE FOR
	are identical in every field:

	    22:34:57  movePower { 1=1 }  secondary_power { 1=0 }
	              reactor { iBonusPower=0 iNormalPower=0 iUsedPower=2 }
	    22:35:13  movePower { 1=1 }  secondary_power { 1=0 }
	              reactor { iBonusPower=0 iNormalPower=0 iUsedPower=2 }

	    22:35:14  reactor cores on screen reads '2' (was '3')
	    22:35:15  Undo Core Installation

	So the record is the state the screen OPENED with - the committed
	save - and every edit he makes lives somewhere the mod cannot read
	until he leaves. 2.10.59 turned that frozen zero into a confident
	"the reactor has no free power", which was false:

	    "I have 2 core already used one for the pilot ability and the
	     2nd for the movement, however I installed one new core from
	     the 3 I baught in the shop and I was not able to power it"

	He is right. movePower { 1=1 } is in the dump taken BEFORE he
	pressed anything, so the Move upgrade was already his, and the core
	he installed that evening went somewhere the record never showed.

	What the screen says is not frozen. The game draws its own verdict
	and its own reason, and those are what this reports now:

	    text_tooltips.lua  poweroff = {"Not Powered", ...}
	    text.lua           Skill_WrongClass =
	                         " No matching Mech class. \n
	                           1 Power penalty applies."

	and the second one was sitting in his log, beside the passive, the
	whole time - printed by the mod and used by nothing.

	The record's figure is still said, because at the moment the screen
	opens it is true, but it is said AS that: what the screen opened
	with, never as the result of a press.

	2.10.59, kept: whatever is said here is said LAST. The sentence is
	returned rather than spoken, because the stop is re-read straight
	afterwards and ITBSpeech.say interrupts by default -

	    "I clicked enter and I still got nothing"

	- and an answer that is spoken over is the same as no answer.
--]]
local function weaponPowerLine(what, before)
	--[[
		Nothing to say is nil, not false: the caller tests for nil, and
		false would have it try to speak the word false.
	--]]
	local field, slot = powerSlotFor(what)
	if field == nil then return nil end

	local opened = powerState(field)
	local pawn = currentPawn()
	local wname = (type(pawn) == "table" and type(pawn[slot]) == "string")
		and pawn[slot] or slot
	local pretty = wname
	pcall(function()
		if ITBScreenText and ITBScreenText.raw then
			local t = ITBScreenText.raw(tostring(wname) .. "_Name")
			if type(t) == "string" and t ~= "" then pretty = t end
		end
	end)

	--[[
		The screen's own words, this frame. ITBScreenText.saying matches
		on the wording, so a reason the mod has never heard of still
		gets repeated back - the same trick that reads out why the game
		refused an attack.
	--]]
	local unpowered, penalty = nil, nil
	pcall(function() unpowered = ITBScreenText.saying("not powered") end)

	--[[
		2.10.66: AND THE SAME CLASS CHECK THE TOOLTIP READER APPLIES.

		His 10:35 log has this function saying

		    penalty= No matching Mech class.

		about Passive_Burrows, while the tooltip reader forty lines
		away was dropping that exact line for that exact weapon -

		    dropped the class penalty line - weapon Passive_Burrows,
		    mech class nil

		- so one half of the screen refused to repeat it and the other
		half repeated it anyway. That is where

		    "the mod keep giving me useless info and warning"

		comes from. 1.85.0's reason for dropping it holds here too: the
		line is drawn in the frame and is not necessarily about this
		weapon.
	--]]
	pcall(function()
		local drawn = ITBScreenText.saying("power penalty")
			or ITBScreenText.saying("no matching mech class")
		if drawn == nil then return end
		--[[ The class the screen is drawing, same source as above. --]]
		local mechClass = nil
		pcall(function()
			local e = (ITBScreenText.prev or {})["Upgrade_Class"]
			local t = type(e) == "table" and e.text or nil
			if type(t) == "string" then
				mechClass = t:match("Mech Class:%s*(.-)%s*$")
				if mechClass == "" then mechClass = nil end
			end
		end)

		local real = false
		if ITBWeapons and ITBWeapons.classPenalty then
			local okc, p = pcall(ITBWeapons.classPenalty, wname, mechClass)
			real = okc and p or false
		end
		if real then
			penalty = drawn
		else
			LOGF("ITB MechScreen: %s - the class penalty line is drawn but "
				.. "not confirmed for %s, so it is not repeated",
				tostring(what), tostring(wname))
		end
	end)

	--[[
		2.10.60: EVERY ORACLE, AT THE MOMENT OF THE PRESS.

		Three things could answer "did that work" and only one of them
		is any good. The record is frozen, which is now known. Whether
		the drawn text is scoped to THIS weapon is not known - the text
		hook sees GetText, not where the words land - so until a log
		settles it the mod logs all three side by side and claims
		nothing it cannot show.
	--]]
	LOGF("ITB MechScreen: %s - %s %s; the screen opened with %s; "
		.. "the screen now says Not Powered=%s, penalty=%s",
		tostring(what), slot, tostring(wname),
		opened and string.format("%d of %d", opened.filled, opened.total)
			or "no readable record",
		tostring(unpowered ~= nil), tostring(penalty or false))

	if opened ~= nil and opened.total == 0 then
		return string.format("%s needs no power.", pretty)
	end

	--[[
		The game's verdict first, because it is the only one that is
		current. The count that follows is labelled as the opening
		state so it can never be mistaken for the result of the press.
	--]]
	local said
	if unpowered ~= nil then
		said = string.format("%s, the screen still says not powered",
			pretty)
	else
		said = string.format("%s, the screen no longer says not powered",
			pretty)
	end

	if opened ~= nil then
		said = said .. string.format(". It opened at %d of %d",
			opened.filled, opened.total)
	end

	--[[
		And the reason, in the game's words. His 22:35 log drew this
		beside the passive and nothing used it.
	--]]
	if penalty ~= nil then
		--[[ The game's line already ends in a stop; two reads badly. --]]
		local why = ITBScreenText.tidy(penalty):gsub("%.%s*$", "")
		said = said .. ". " .. why
	end

	return said .. "."
end

local function reportNoChange(what, pipsBefore)
	if pipsBefore == nil or type(M.pips) ~= "table" then return end

	local snap = {}
	for i, e in ipairs(M.pips) do
		snap[i] = string.format("%d/%d/%d", e.power or 0, e.spent or 0,
			e.hollow or 0)
	end
	local pipsAfter = table.concat(snap, "|")

	if pipsAfter ~= pipsBefore then
		LOGF("ITB MechScreen: %s changed the pips, %s -> %s",
			tostring(what), pipsBefore, pipsAfter)
		return
	end

	--[[
		2.10.60: the reactor figure is LOGGED and no longer SPOKEN.

		This used to say "the reactor has no free power, so there is
		none to give this weapon". It read that from pawn.reactor, and
		his 22:35 log proves that table does not move while the screen
		is open - identical before and after an install the game
		charged him a core for. The sentence was confident and wrong.

		    "I have 2 core already used ... however I installed one new
		     core from the 3 I baught in the shop and I was not able to
		     power it"

		THE RULE: the game refusing something is not the mod's to
		explain away with a number it cannot trust.
	--]]
	local free = ITBMechScreen.reactorFromRecord(currentPawn())
	LOGF("ITB MechScreen: %s left every pip exactly as it was (%s); "
		.. "the record - which is frozen while this screen is open - "
		.. "says %s free reactor power",
		tostring(what), pipsAfter, tostring(free))

	--[[
		Only a power press is worth saying this about. An Undo or an
		Install that changes nothing has its own reasons and its own
		wording elsewhere.
	--]]
	if not tostring(what):find("power") then return end

	--[[
		What the SCREEN says, which is current, and nothing beyond it.
	--]]
	local reason = nil
	pcall(function()
		reason = ITBScreenText.saying("power penalty")
			or ITBScreenText.saying("no matching mech class")
			or ITBScreenText.saying("not powered")
	end)

	if reason ~= nil then
		ITBSpeech.sayf("Nothing changed on screen. The game says, %s",
			ITBScreenText.tidy(reason))
	else
		ITBSpeech.say("Nothing changed on screen, and the game gave no "
			.. "reason.", false)
	end
end

local function focusItem(isRetry)
	local list = items()
	local it = list[M.focus]
	if it == nil then return end

	local pawn = currentPawn()
	local known = knownFor(it, pawn)

	if not isRetry then
		ITBSpeech.sayf("%d of %d. %s", M.focus, #list, known or it.name)
	end

	--[[
		Every reading started from here carries this number, and a reading
		that comes back after the arrows have moved on is dropped rather
		than spoken against the wrong item. It is taken before the first
		of them, not after: 1.78.0 first put it below, so the weapon pip
		reading compared against a number that had not been raised yet and
		every one of them was thrown away.
	--]]
	M.seq = (M.seq or 0) + 1
	local mySeq = M.seq

	--[[
		2.9.2: THE STOP READS ITS OWN TOOLTIP. THE BURST READER STANDS BACK.

		"One of the message less vek spawns, which I don't know from where
		it's getting." It was the game's own difficulty tooltip -
		TipText_HangarEasy, "Reduced enemy spawn rates. Score is reduced by
		50%", with Menu_NoNewContent beside it - and every one of the five
		times it arrived, it came within a second of a hover on the Test
		mech stop:

		    18:28:10.790  hover game(787,583)      the Test mech stop
		    18:28:11      burst: Reduced enemy spawn rates. ...
		    18:28:23.986  hover game(787,583)
		    18:28:24      burst: Reduced enemy spawn rates. ...

		So it is that button's own tooltip. What made it mysterious is WHO
		said it. This stop asks for the tooltip and waits, but the arrows
		had already moved on, so the wait was abandoned - and then the burst
		reader, which announces any new text on screen, read it out bare,
		with no stop name in front of it and the cursor somewhere else.

		The same mix-up was making the pilot skill slots contradict
		themselves. The burst reader got there first with "Unknown Skill.
		Gain experience to unlock this skill.", and the stop then said "the
		game drew nothing for that slot" about the very words just spoken:

		    18:24:35  burst: Unknown Skill | Gain experience to unlock this skill.
		    18:24:35  Pilot skill 1 - nothing drawn for it
		              (0 new, 29 already on screen, 2 already spoken)

		On this screen the stops are the tooltip reader, so the burst reader
		is asked to stay quiet for a moment after each arrow key. It still
		logs what it saw, and anything that matters is read by the stop it
		belongs to, with its name attached.
	--]]
	if ITBScreenText then
		ITBScreenText.quietUntil = os.clock() + 1.6
	end

	--[[
		1.77.0: the reactor's figures are counted off the column, because
		nothing in the save keeps up with them.
	--]]
	if it.kind == "reactor" and not isRetry then
		pcall(ITBMechScreen.sayPower)
	end

	--[[
		2.11.30: the pilot stop waits for the screen rather than saying
		the bare word.

		The name arrives in a burst about a second after the screen
		opens - 13:55:20 open, 13:55:21 "the screen names the pilot Ralph
		Karlsson" - and the first stop is read inside that second. Asking
		again a few times costs nothing and turns "Pilot" into the pilot.
		mySeq drops the answer if the arrows have moved on.
	--]]
	if it.kind == "pilot" and not isRetry and known == nil then
		local tries = 0
		local function askAgain()
			if not M.active then return end
			if M.seq ~= mySeq then return end
			if not M.captureDone and ITBMechScreen.captureScreen then
				pcall(ITBMechScreen.captureScreen)
			end
			local line = ITBMechScreen.pilotLine(currentPawn())
			if line ~= nil then
				ITBSpeech.say(line, false)
				return
			end
			tries = tries + 1
			if tries < 6 then
				modApi:scheduleHook(400, function() pcall(askAgain) end)
			end
		end
		modApi:scheduleHook(400, function() pcall(askAgain) end)
	end

	--[[
		1.85.0: a weapon slot's power, decided from the game's data.

		The pip used to decide this on its own, and the 8 October log shows
		why it must not: every pip line read "0,0,1" - a single run of
		near-black, which is empty background, not a pip - and a hollow run
		is what this code called "not powered". So every weapon was
		announced as unpowered, Titan Fist included, which is how the
		player came to hear "Weapon 1 / not powered" at the same moment as
		"Weapon 1 power / nothing to power here". Both lines came from one
		wrong reading of the same fact.

		The game settles the free case without any pixels. Titan Fist is
		declared in weapons_prime.lua with no PowerCost at all, and
		global.lua gives the Skill base class PowerCost = 0, inherited
		through Skill:new's setmetatable - so it costs nothing to run and
		is always ready. Only a weapon that really does cost power is worth
		asking the screen about, and then only a run of bright yellow - a
		definite, drawn pip - is taken as an answer.

		The weapon in the slot is only known for certain AFTER the hover,
		because the record cannot be used for it: secondary and
		secondary_power are save fields that do not change while this
		screen is open, which is what once reported one weapon in two
		places at the same time. So this is said in the hover handler
		below, where the weapon has been identified from the description
		the game itself drew.
	--]]

	-- Hover for whatever only the screen knows.
	local before = {}
	for id, e in pairs(ITBScreenText.prev or {}) do before[id] = e.text or true end

	--[[
		2.11.73: and WHEN, because "has this text changed" cannot see a
		tooltip whose words were already on the screen behind it.

		"no tooltip for Pilot after 10 tries" is the most repeated
		warning in his logs - six times in the 10:31 session alone - and
		it is not a missing pilot: four of those six had one, with a
		skill and a power reading. It is four seconds of waiting, 400 ms
		at a time, for a change that a text comparison cannot detect
		when the tooltip repeats something the screen is already
		showing.

		screentext.lua stamps each line with when it FIRST appeared and
		keeps that only while it stays on screen, so a tooltip that came
		up in answer to this hover is new by its stamp even when its
		words are not. The same pair settled the island map's identical
		banners and its panel reader. Either test is enough.
	--]]
	local hoverAt = os.clock()

	local x, y = aimOf(it)
	ITBSpeech.hover(x, y)

	--[[
		2.9.3: whether the pilot's ability is actually running.

		Read off the register rather than out of the tooltip wait, because
		that wait had already given up every time the word arrived. It is
		asked for a few times while the pointer travels, and the first
		definite answer is spoken and the rest dropped.
	--]]
	if it.pilotPower then
		local tries, saidState = 0, false
		local function sayState()
			if not M.active or M.seq ~= mySeq or saidState then return end
			tries = tries + 1
			--[[
				2.11.65: only what the screen has said SINCE the press.
				His 20:16 log read a four-second-old "(Unpowered)"
				burst as the answer to a question asked after he had
				powered it.
			--]]
			local state = ITBMechScreen.pilotPowerState(M.pilotPressAt)
			if state then
				saidState = true
				LOGF("ITB MechScreen: the screen says the pilot's ability is %s",
					state)
				ITBSpeech.say(state, false)
				return
			end
			if tries < 8 then
				modApi:scheduleHook(400, function() pcall(sayState) end)
				return
			end

			--[[
				2.10.63: EIGHT TRIES AND NOTHING IS AN ANSWER TOO.

				    "I want the pilot abilty to say installed or not
				     installed if the ability needs a power"

				This reader is right and has never once spoken. The
				game has two words for this -

				    Pilot_Powered  = "Powered"
				    Pilot_PowerReq = "Requires $1 power"

				- and in his whole 09:00 to 09:58 session neither was
				drawn. Every one of the 25 hits for "Powered" in that
				log is inside "Not Powered" (the passive) or "Powered
				Building" (the grid tooltip). So the node simply does
				not write its state where the text hook can see it.

				Saying nothing left him unable to tell "not powered"
				from "the mod lost its place", which is the same fault
				that was taken out of the weapon pips above. It now
				says which, and dumps what the node DID draw so the
				next log can name the string this should be reading.
			--]]
			if not saidState then
				--[[
					2.10.67: and only when the RECORD could not answer
					either. The stop itself now says powered or not
					from the reactor's own arithmetic, so repeating
					"the screen does not say" after it is the tail of
					the sentence he objected to:

					    "The screen does not say whether the ability
					     is powered."

					It stays for the case where nothing can tell him,
					which is still worth saying out loud.
				--]]
				local fromRecord = nil
				pcall(function()
					fromRecord =
						ITBMechScreen.pilotPowerFromRecord(currentPawn())
				end)
				if fromRecord ~= nil then
					LOGF("ITB MechScreen: the pilot's power state was not "
						.. "drawn, but the record answered it, so nothing "
						.. "more is said")
					return
				end

				local drawn = {}
				pcall(function()
					for _, e in pairs(ITBScreenText.prev or {}) do
						if type(e.text) == "string" and e.text ~= "" then
							drawn[#drawn + 1] = e.text
						end
					end
				end)
				LOGF("ITB MechScreen: the pilot's power state is not drawn; "
					.. "after %d tries the screen held: %s", tries,
					table.concat(drawn, " | "))
				ITBSpeech.say("The screen does not say whether the ability "
					.. "is powered.", false)
			end
		end
		modApi:scheduleHook(700, function() pcall(sayState) end)
	end

	--[[
		1.92.0: WAIT FOR THE TOOLTIP INSTEAD OF GUESSING WHEN IT ARRIVES.

		A fixed 700 ms was the real cause of "all inventories are empty",
		and the 19:48 pair of logs catches it red-handed. The mod gave up
		on Storage 2 at 19:48:50, and the game drew the tooltip at
		19:48:51 - a second after the mod had already said "empty".

		The companion had not even moved the pointer yet. Its own log puts
		that hover at 19:48:51.616, nearly two seconds after the mod asked
		for it, because the companion speaks before reading its next
		command and JAWS was still talking. The same lag is written up
		against ITBSpeech.gone in 1.30.0; this reading never learned from
		it.

		So the tooltip is now waited for, the way a region reading is:
		asked for every 400 ms for up to four seconds, acted on the moment
		it appears, and only given up on at the end. A player who moves on
		is covered by the seq check, which abandons a stale wait.
	--]]
	local tries = 0
	local function waitForTip()
		if not M.active or M.seq ~= mySeq then return end

		local fresh = false
		for id, e in pairs(ITBScreenText.prev or {}) do
			if type(e.text) == "string" and e.text ~= "" and e.text ~= id
				and (before[id] ~= e.text
					or (tonumber(e.firstSeen) or 0) >= hoverAt) then
				fresh = true
				break
			end
		end

		tries = tries + 1
		if not fresh and tries < 10 then
			modApi:scheduleHook(400, function() pcall(waitForTip) end)
			return
		end
		if tries >= 10 and not fresh then
			LOGF("ITB MechScreen: no tooltip for %s after %d tries",
				tostring(it.name), tries)
		end

		pcall(function()
			if not M.active or M.seq ~= mySeq then return end

			--[[
				1.91.0 counts what was thrown away, because "empty" on a
				shelf that held two things gave no clue which of the three
				filters had dropped the text: already on screen before the
				hover, already spoken, or never drawn at all.
			--]]
			local added = {}
			local wasThere, wasSpoken = 0, 0
			for id, e in pairs(ITBScreenText.prev or {}) do
				if type(e.text) == "string" and e.text ~= "" and e.text ~= id then
					if before[id] == e.text then
						wasThere = wasThere + 1
					elseif ITBScreenText.spokenRecently(id, 3) then
						wasSpoken = wasSpoken + 1
					else
						added[#added + 1] = { text = e.text, order = e.order or 0, id = e.id }
					end
				end
			end
			table.sort(added, function(a, b) return a.order < b.order end)
			M.lastDrop = string.format("%d new, %d already on screen, %d already spoken",
				#added, wasThere, wasSpoken)

			--[[
				1.79.0. Two things the player heard and should not have.

				The game's lines end in a full stop of their own, and
				joining them with another gave "pushing it.. No matching"
				- a stumble out loud. And every one of them was then read
				a second time by the screen-text module, which announces
				new text on a later frame and had not been told this had
				already gone out.
			--]]
			--[[
				"Damage:" with nothing after it.

				1.79.0. The game writes the label through Skill_Damage and
				then draws the figure as a picture, so what reaches this
				mod is "Damage: " and a silence. The number is in the
				game's own table for the weapon - Prime_Punchmech carries
				Damage = 2 - and the weapon can be identified from the
				description that arrives in the same breath, which is the
				one line in the tooltip that belongs to exactly one
				weapon.
			--]]
			--[[
				2.10.16: AND THE OTHER TWO NUMBERS DRAWN AS PICTURES.

				    "my 2nd weapon is read like this: ... Damage: 4.
				     Uses per battle: . needs no power. so it shoud say
				     Uses per battle 1 but that is not read"

				Right, and it is the same hole as Damage was. His log:

				    Smash the ground, dealing huge damage and pushing
				    adjacent tiles. | ... | Damage: | Uses per battle:

				The game writes three of these labels and draws all three
				figures as pictures. text.lua:

				    Skill_Damage     = "Damage: ",
				    Skill_SelfDamage = "Self-Damage: ",
				    Skill_Limited    = "Uses per battle: ",

				1.79.0 filled in the first and left the other two. His
				weapon is Mercury Fist, weapons_prime.lua Prime_Smash,
				which carries Damage = 4 and Limited = 1 - so the 4 he
				heard and the 1 he did not come out of the same table,
				one field apart.

				WHAT THIS STILL CANNOT SEE: an upgrade. getWeaponList()
				returns base ids only (drops.lua), and the description
				that identifies the weapon is shared by every variant, so
				the figure here is the unupgraded one. Prime_Smash_A is
				Limited = 2 and Prime_Smash_B is Damage = 5; if he buys
				+1 Use this will still say 1. Logged with the weapon id
				so that is visible when it happens, rather than being a
				silent wrong number.
			--]]
			local dmg, uses, selfdmg, thisWid = nil, nil, nil, nil
			pcall(function()
				local byText = {}
				for _, e in ipairs(added) do byText[e.text] = true end
				local list = rawget(_G, "getWeaponList")
				if type(list) ~= "function" then return end
				for _, wid in ipairs(list() or {}) do
					local d = ITBScreenText.raw(tostring(wid) .. "_Description")
					if type(d) == "string" and d ~= "" and byText[d] then
						thisWid = tostring(wid)
						local def = rawget(_G, thisWid)
						if type(def) == "table" then
							if type(def.Damage) == "number" then dmg = def.Damage end
							if type(def.Limited) == "number" then uses = def.Limited end
							if type(def.SelfDamage) == "number" then
								selfdmg = def.SelfDamage
							end
						end
						return
					end
				end
			end)
			if thisWid and it.wslot ~= nil then
				M.slotWid = M.slotWid or {}
				M.slotWid[it.wslot] = { id = thisWid, at = os.clock() }
			end
			if thisWid then
				LOGF("ITB MechScreen: %s - Damage %s, Limited %s, SelfDamage %s "
					.. "(the base weapon's figures; an upgrade is not seen here)",
					thisWid, tostring(dmg), tostring(uses), tostring(selfdmg))
			end

			--[[
				1.85.0: which class this mech is, in its own words.

				The game's text.lua defines Upgrade_Class = "Mech Class:
				$1", so the class is drawn on this very screen and needs
				no save record - which matters, because mid-run the save
				holds no mech at all.
			--]]
			local mechClass = nil
			pcall(function()
				local e = (ITBScreenText.prev or {})["Upgrade_Class"]
				local t = type(e) == "table" and e.text or nil
				if type(t) == "string" then
					mechClass = t:match("Mech Class:%s*(.-)%s*$")
					if mechClass == "" then mechClass = nil end
				end
			end)

			local parts, said = {}, {}
			for _, e in ipairs(added) do
				local line = (e.text:gsub("[\r\n]+", " "):gsub("%s*%.%s*$", ""))
				if dmg and line:match("^Damage:%s*$") then
					line = "Damage: " .. tostring(dmg)
				--[[
					"Uses per battle" with no number is worse than no
					line at all: it tells him the weapon is limited and
					withholds the one thing he needs. A weapon with
					Limited = 0 is not limited, and the game does not
					draw the label for it, but the guard is cheap.
				--]]
				elseif uses and uses > 0 and line:match("^Uses per battle:%s*$") then
					line = "Uses per battle: " .. tostring(uses)
				elseif selfdmg and selfdmg > 0 and line:match("^Self%-Damage:%s*$") then
					line = "Self-Damage: " .. tostring(selfdmg)
				end

				--[[
					1.85.0: the class penalty is checked, not repeated.

					A player heard "Prime Class Weapon" and "No matching
					Mech class. 1 Power penalty applies." in one breath,
					which cannot both be true, and the game's own data
					says it was not: pawns.lua gives PunchMech
					Class = "Prime" and weapons_prime.lua gives both
					Prime_Punchmech and Prime_Lightning Class = "Prime".
					The line was drawn in the frame and pinned on a weapon
					it did not belong to. It is now only passed on when
					the two classes are known and actually differ.
				--]]
				--[[
					2.10.63: AND THE ALARM GOES WITH THE EXPLANATION.

					    "why on weapon 2 power in prime I keep hearing
					     warning?"

					Because the game draws the wrong-class box as two
					separate strings and 1.85.0 only dropped one of them:

					    Alert_Warning    = "WARNING!"        the header
					    Skill_WrongClass = "No matching Mech class.
					                        1 Power penalty applies."

					    09:00:56  Mechs no longer take damage when
					              blocking emerging Vek. | No matching
					              Mech class. 1 Power penalty applies.
					              | Passive Effect | WARNING!
					    09:00:56  dropped the class penalty line -
					              weapon Passive_Burrows, mech class nil

					So he was told there was a warning and never told
					what it was, which is the worst of both.

					The header goes, always, on this screen. Not "goes
					when the body goes" - the two strings arrive in
					either order within a burst, and lone "WARNING!"
					bursts arrive on their own seconds later (09:00:59,
					09:01:06, 09:01:12), so a flag set by the body
					cannot be relied on to be set in time. It loses
					nothing either way: "No matching Mech class. 1 Power
					penalty applies." needs no word shouted before it.
				--]]
				local drop = false
				if tostring(e.id) == "Alert_Warning" or line == "WARNING!" then
					drop = true
				end
				if tostring(e.id) == "Skill_WrongClass"
					or line:find("No matching Mech class") then
					local penalty = false
					if ITBWeapons and ITBWeapons.classPenalty then
						local okc, p = pcall(ITBWeapons.classPenalty, thisWid, mechClass)
						penalty = okc and p or false
					end
					if not penalty then
						drop = true
						LOGF("ITB MechScreen: dropped the class penalty line - "
							.. "weapon %s, mech class %s",
							tostring(thisWid), tostring(mechClass))
					end
				end

				if not drop then parts[#parts + 1] = line end
				said[#said + 1] = e.id
			end

			--[[
				2.10.69: THE TOTAL FIRST, THEN THE PARTS.

				    "in the health and movement can you say the total
				     before spleting them, for example now it read:
				     8 of 25. Health
				     Mech Health. Base Health: 2. Health Upgrade: +2,
				     can you say health 4, base 2 update +2?"

				The stop was reading the game's tooltip out word for
				word and leaving him to add 2 and 2. The arithmetic is
				the whole point of the stop.

				statWords above has done exactly this since 1.90.0 -
				"Move is 4, base 3 plus the 1 upgrade" - but only after
				an Install press. The stop itself never used it, so the
				mod has been able to say the useful sentence all along
				and said the raw one instead.

				Parsed from the lines the game drew on this very
				reading, by the same labels readStat uses, so it is the
				screen's own figures and not the frozen record.
			--]]
			local spot = STAT_POINTS[it.kind]
			if spot ~= nil and #parts > 0 then
				local base, up = nil, nil
				for _, line in ipairs(parts) do
					local b = line:match(spot.base .. ":%s*(%-?%d+)")
					if b then base = tonumber(b) end
					local u = line:match(spot.up .. ":%s*%+?(%-?%d+)")
					if u then up = tonumber(u) end
				end

				--[[
					2.10.70: the pilot's own bonus, from the label the
					game draws for it. The number is in the string.
				--]]
				local fromPilot = nil
				if spot.pilot ~= nil then
					pcall(function()
						local t = ITBScreenText.textFor(spot.pilot)
						if type(t) == "string" then
							fromPilot = tonumber(t:match("([%-%+]?%d+)"))
							if fromPilot == 0 then fromPilot = nil end
						end
					end)
				end

				if base ~= nil then
					local total = base + (up or 0) + (fromPilot or 0)
					LOGF("ITB MechScreen: %s reads base %s, upgrade %s, "
						.. "pilot %s, so the stop says %d", tostring(it.name),
						tostring(base), tostring(up), tostring(fromPilot),
						total)

					--[[
						"Health 3, base 3" says the same thing twice.
						The base is worth naming only when something
						has been added to it.
					--]]
					local said
					if total == base then
						said = string.format("%s %d", spot.word, total)
					else
						said = string.format("%s %d, base %d",
							spot.word, total, base)
					end
					if up ~= nil and up ~= 0 then
						said = said .. string.format(
							", plus the %d upgrade, installed", up)
					else
						said = said .. ", no upgrade installed"
					end
					if fromPilot ~= nil then
						said = said .. string.format(
							", plus %d from the pilot", fromPilot)
					end
					parts = { said }
				else
					LOGF("ITB MechScreen: %s drew no '%s' figure, so the "
						.. "game's own lines are read as they came",
						tostring(it.name), spot.base)
				end
			end

			--[[
				What this slot's weapon costs to run, and whether it has
				it. Said here because thisWid is only trustworthy once the
				game has described the slot itself.
			--]]
			if it.wslot ~= nil and thisWid ~= nil
				and ITBWeapons and ITBWeapons.powerCostOf then
				local cost = ITBWeapons.powerCostOf(thisWid)
				if cost == 0 then
					parts[#parts + 1] = "needs no power, always ready"
				elseif type(cost) == "number" and cost > 0 then
					--[[
						The cost is certain, so it is said now. Whether the
						power is actually in is a question for the drawing,
						and the drawing has been unreliable - so it is asked
						separately and only a definite run of bright yellow
						is allowed to add anything. Silence from the pip
						leaves the player with the cost, which is true,
						rather than a guess about the state, which was not.
					--]]
					parts[#parts + 1] = string.format("costs %d power", cost)
					--[[
						2.10.63: AND SAY WHEN IT IS NOT IN, NOT ONLY
						WHEN IT IS.

						    "I want the pilot abilty to say installed
						     or not installed if the ability needs a
						     power and same for passive like in weapon
						     where I got a message if the update is
						     installed or not"

						Silence used to mean "the pip did not read",
						and it also meant "no power in it" - the same
						nothing for two different answers. Two things
						have changed since that was written, and both
						make the second answer sayable:

						  - the STATE row is the one read now (2.10.66,
						    y 653), not the control row the press goes
						    to, so a row that reads empty is a row that
						    was actually measuring the answer
						  - the game writes "Not Powered" across an
						    unpowered weapon, which the screen-open
						    burst catches every time:

						      PASSIVE | Not Powered | Gana | STATS

						So: any filled pip says powered. No filled pip
						AND the game's own words say not powered. A row
						that did not read at all still says nothing,
						which is still the truth about it.
					--]]
					if ITBMechScreen.readPower then
						local mine = WEAPON_PIP_LINE[it.wslot]
						ITBMechScreen.readPower(function(_, _, _, rows)
							if not M.active or M.seq ~= mySeq then return end
							local r = (mine ~= nil and type(rows) == "table")
								and rows[mine] or nil
							if r == nil then
								LOGF("ITB MechScreen: %s - pip line %s did "
									.. "not read, so nothing is claimed "
									.. "about whether it is powered",
									tostring(it.name), tostring(mine))
								return
							end
							if r.spent > 0 or r.power > 0 then
								ITBSpeech.say("powered", false)
								return
							end
							local unpowered = nil
							pcall(function()
								unpowered = ITBScreenText.saying("not powered")
							end)
							LOGF("ITB MechScreen: %s - line %s holds %d "
								.. "filled of %d, and the screen says Not "
								.. "Powered=%s",
								tostring(it.name), tostring(mine),
								r.spent + r.power,
								r.spent + r.power + r.hollow,
								tostring(unpowered ~= nil))
							if unpowered ~= nil then
								ITBSpeech.say("not powered", false)
							end
						end)
					end
				end
				if ITBWeapons.classPenalty then
					local okp, pen = pcall(ITBWeapons.classPenalty, thisWid, mechClass)
					if okp and pen then
						parts[#parts + 1] = "wrong class for this mech, so 1 extra power"
					end
				end
			end

			--[[
				1.93.0: say when a shelf slot holds a PILOT.

				"In inventory 1 the name of the pilot is not read, and if
				you didn't tell me I would not know that is a pilot."

				Both true, and the game is the reason for the first. The
				tooltip it draws for a stored pilot is

				    Skills | +1 Mech Reactor | Experience | 12 / 50 xp

				- a skill and an experience count, and no name anywhere.
				That was Maria Kim after the swap put her on the shelf,
				and nothing in those four words says "pilot".

				An Experience line belongs to a pilot and to nothing else
				on this screen, so it is called out. The name cannot be
				had from the tooltip, and the mod says so rather than
				leaving a silence where a name should be.
			--]]
			if it.store ~= nil and #parts > 0 then
				local looksLikePilot = false
				for _, line in ipairs(parts) do
					if line:find("Experience") or line:find("%d+ / %d+ xp") then
						looksLikePilot = true
					end
				end
				if looksLikePilot then
					--[[
						2.10.20: THE NAME WAS ALREADY IN HAND.

						    "also I received a pilot that the mod was not
						     aware of, can you fix that?"

						His 10:25 log, the same screen, seconds apart:

						    10:25:07  storage holds Bethany Jones, a pilot
						    10:25:07  burst: ... STORAGE | Page 1 of 1 |
						                Bethany Jones | ...
						    10:25:29  Storage 1 holds a pilot; the game's
						                tooltip gives a skill and
						                experience but no name

						The tooltip has no name - that part was right -
						but the mod read "Bethany Jones" off the opening
						burst twenty seconds earlier and filed it in
						M.storageList, which the no-tooltip branch forty
						lines below already uses for exactly this. Only
						this branch did not look, so it announced "A
						pilot, name not shown here" about a pilot it
						could name.
					--]]
					local list = M.storageList
					local held = (type(list) == "table") and list[it.store] or nil
					if type(held) == "string" and held ~= "" then
						table.insert(parts, 1, held)
						LOGF("ITB MechScreen: Storage %d holds a pilot; the "
							.. "tooltip has no name, so the shelf list's "
							.. "'%s' is used", it.store, held)
					else
						table.insert(parts, 1, "A pilot, name not shown here")
						LOGF("ITB MechScreen: Storage %d holds a pilot; the game's "
							.. "tooltip gives a skill and experience but no name, "
							.. "and the shelf list has nothing at that position",
							it.store)
					end
				end
			end

			if #parts > 0 then
				if ITBScreenText.markSpoken then pcall(ITBScreenText.markSpoken, said) end
				M.heard = M.heard or {}
				M.heard[it.name] = { text = table.concat(parts, ". "),
					at = os.clock() }
				ITBSpeech.say(table.concat(parts, ". "), false)
			elseif known == nil and (it.name:find("^Storage") or it.powerFor ~= nil) then
				--[[
					1.75.0: a power pip that is not drawn says so. A
					mech's starting weapon costs nothing, so its pip is
					simply absent, and silence there was indistinguishable
					from the mod having lost its place.

					1.91.0: but "empty" was being said about a shelf that
					was not empty. The 19:34 log has the mod announcing
					"storage holds Archimedes, a pilot, Electric Whip" as
					the screen opened, and then calling Storage 1 and
					Storage 2 empty a few seconds later. The hover reached
					the companion on time - the log shows it - so the
					game simply did not draw anything new to read, and
					a silent tooltip was being reported as an empty slot.

					The shelf is already known from the opening burst, in
					the order the game drew it, so a slot with no tooltip
					is named from that list instead. Only a slot past the
					end of the list is empty, and that is now the only
					time the word is used. What the stop actually saw goes
					to the log either way.
				--]]
				if it.store ~= nil then
					local list = M.storageList
					local held = (type(list) == "table") and list[it.store] or nil
					LOGF("ITB MechScreen: Storage %d - no tooltip (%s); the shelf "
						.. "list holds %s at that position",
						it.store, tostring(M.lastDrop),
						held and ("'" .. held .. "'") or "nothing")
					if held ~= nil then
						ITBSpeech.sayf("%s. Press Enter to pick it up.", held)
					else
						ITBSpeech.say("empty", false)
					end
				--[[
					2.10.26: "nothing to power here" was silence read as
					an answer, and on this stop silence means something
					else.

					    13:43:41  no tooltip for Weapon 2 power after
					              10 tries

					and at that same moment the companion was counting
					TWO pips on that very row - "PIPS: ...|2,0,0", line 6
					being Weapon 2's. So there was something to power and
					the stop said there was not. The game simply draws no
					tooltip for a pip.

					The scan is the better witness, so it answers. Only a
					row the companion found no pips on gets the old line.
				--]]
				elseif it.pipLine ~= nil then
					--[[
						2.10.66: the STATE row, not the row the press
						goes to. "the pip scan of line 9 found 0
						pip(s)" was the mod counting the button.
					--]]
					local which = (it.pipLine == WEAPON_AIM_LINE[2]) and 2 or 1
					local line  = WEAPON_PIP_LINE[which] or it.pipLine
					local row = (type(M.pips) == "table") and M.pips[line] or nil
					local n = 0
					local spots = (type(row) == "table") and row.spots or nil
					if type(spots) == "table" then n = #spots end

					if type(row) == "table" and n == 0 then
						n = (row.power or 0) + (row.spent or 0) + (row.hollow or 0)
					end

					LOGF("ITB MechScreen: %s - no tooltip, and the pip scan of "
						.. "line %d found %d pip(s)", tostring(it.name),
						it.pipLine, n)

					if n > 0 then
						local hollow = 0
						if type(spots) == "table" then
							for _, s in ipairs(spots) do
								if s.cls == "h" then hollow = hollow + 1 end
							end
						end
						ITBSpeech.sayf("%d power pip%s here, %d of them empty. "
							.. "The game draws no description for a pip, so "
							.. "that is from counting them.",
							n, (n == 1) and "" or "s", hollow)
					else
						ITBSpeech.say("No power pip is drawn here. This weapon "
							.. "costs nothing to run.", false)
					end
				else
					ITBSpeech.say("empty", false)
				end

			--[[
				2.9.0: a pilot skill slot that produced nothing says so.

				These two stops were silent on a timeout, and silence here is
				indistinguishable from the mod having lost its place - which
				is what the player reported: "I got ability 1 but nothing
				about it." The slot is named either way, and no claim is made
				about what is in it, because nothing here knows.
			--]]
			elseif it.skillSlot ~= nil then
				LOGF("ITB MechScreen: %s - nothing drawn for it (%s)",
					tostring(it.name), tostring(M.lastDrop))
				ITBSpeech.say("the game drew nothing for that slot", false)
			end
		end)
	end

	modApi:scheduleHook(400, function() pcall(waitForTip) end)
end

function ITBMechScreen.move(step)
	local list = items()
	M.focus = M.focus + step
	if M.focus > #list then M.focus = 1 end
	if M.focus < 1 then M.focus = #list end
	M.visits = (M.visits or 0) + 1     -- 2.15.0: a new visit, for the buffers
	focusItem()
end

function ITBMechScreen.activate()
	local list = items()
	local it = list[M.focus]
	if it == nil then
		ITBSpeech.say("Move to something first with the arrows.")
		return
	end

	--[[
		The core count before an Install or an Undo, from the top bar,
		which is the only live figure on this screen. report() compares
		against it, so a press that moved nothing is reported as moving
		nothing - which is what his 18:55 Undo presses needed and never
		got. The 2.10.9 attempt to go further and REFUSE the press is
		gone; see storagePager for why it was wrong.
	--]]
	if it.kind == "install" or it.key == "upgrade_undo"
		or it.label == "Button_Upgrade_Undo" then
		--[[
			The pocket before the press, from the top bar, which is the
			only live figure on this screen. report() compares against it.
		--]]
		M.coresBefore = nil
		if ITBSpeech.readCores then
			pcall(ITBSpeech.readCores, function(n) M.coresBefore = n end)
		end

		--[[
			2.10.11: THE GATE 2.10.9 PUT HERE IS GONE. IT WAS READING THE
			WRONG BUTTONS AND IT BLOCKED HIS INSTALL.

			    "I have a core that I got as reward from my previous
			     mission when I tryed to install it I faild!!"

			That failure is mine, from today. 2.10.9 refused to press UNDO
			or INSTALL whenever no lit arrow was drawn, on my reading that
			those arrows WERE Undo and Install. They are not. images.lua:

			    Buttons["upgrade_storage_up"]   = Button("ui/upgrade/arrow_up",   ...)
			    Buttons["upgrade_storage_down"] = Button("ui/upgrade/arrow_down", ...)

			They are the STORAGE page arrows, and his screen said "Page 1
			of 1" - one page, so both pagers greyed, always. The real UNDO
			is a labelled box with no arrow artwork at all:

			    Boxes["upgrade_undo_box"] = Rect2D(upgrade_button + Point(0,65), Point(85,35))

			His 19:47 log gave the positions that settle it:

			    arrow_up_off.png   (927,213)   storage_up   computes to (927,213)
			    arrow_down_off.png (927,490)   storage_down computes to (927,490)

			to the pixel. So the press goes through again, and the deadline
			he found - "you can't undo an install after playing a turn with
			it" - is said when the press changes nothing, which is the
			honest place for it rather than in front of a button that was
			never disabled.
		--]]
	end

	--[[
		1.63.0: every press on this screen is answered.

		"I pressed Enter, heard a sound as if it worked, and only found
		out after the test that I could move four. Then I tried to undo
		and got no message at all." Nothing here ever checked. The mech's
		own record is taken before the press and again once the click has
		landed, and the difference is read out - the upgrade fitted, the
		upgrade removed, or nothing changed. That answers Install, Undo,
		both stat upgrades and the weapon upgrades with one piece of
		machinery, because they all write to the same record.
	--]]
	--[[
		1.64.0: what the press DID, read back off the screen.

		Which stat to look at follows from what was pressed. Install and
		Undo can touch either, so both are read; the two readings come
		one after the other because each needs the mouse.
	--]]
	local what  = it.name
	local which = nil
	if it.kind == "moveUp"   then which = { "move" }
	elseif it.kind == "healthUp" then which = { "health" }
	elseif it.kind == "install" or (it.label == "Button_Upgrade_Undo") then
		which = { "move", "health" }
	end

	local function report()
		--[[
			1.73.0: the mech's record after every press, whatever was
			pressed, and the cores left when the press could have spent
			one. The saved record is re-read rather than reused - it is
			cached per screen, and a cached copy cannot show a change.
		--]]
		pcall(function()
			M.pawn = nil
			if ITBStats and ITBStats.refresh then pcall(ITBStats.refresh, true) end
			logFields("after " .. tostring(what))
		end)

		--[[
			2.10.22: and the PIPS, which are the only thing on this
			screen that moves when a button is pressed.

			    "after updating or removing anything on this screen the
			     mod is not updating its information and keep saying the
			     original status of the screen."

			The saved record above does not change until the game saves -
			his three dumps across two presses are identical, see
			upgradeFitted - so re-reading it was never going to help. The
			pips are read off the screen and do change, and they were
			being read exactly once, when the screen opened: his
			companion log has two PIPS readings, at 11:05:59 and
			11:07:53, against installs at 11:10:36 and 11:11:12.

			M.pressedAt is stamped first so that anything asked in the
			gap knows the old reading is out of date, rather than
			answering from it.
		--]]
		--[[
			2.10.26: a press that changes nothing says so.

			    "the power key on weapon 2 is not working and again I
			     used jaws ocr and here were the pixels (1079, 545)"

			His 13:43 log, in order:

			    13:43:19  reactor from the record - 4 points, 4 in use,
			              0 free, 1 from the pilot
			    13:43:33  pips line 7 (weapon 2): 2 powered, 0 hollow
			    13:43:40  click requested at render (777,436)
			    13:43:41  no tooltip for Weapon 2 power after 10 tries
			    13:43:42  pips line 7: 2 powered, 0 hollow

			Nothing moved, and the mod said nothing about it - he was
			left to work out for himself whether the click had missed or
			the game had refused. Both readings are already in hand when
			the fresh pips land, so the comparison is free.

			It is only ever reported, never acted on: whether a weapon
			may be powered is the game's to decide.
		--]]
		local pipsBefore = nil
		pcall(function()
			if type(M.pips) == "table" then
				local snap = {}
				for i, e in ipairs(M.pips) do
					snap[i] = string.format("%d/%d/%d",
						e.power or 0, e.spent or 0, e.hollow or 0)
				end
				pipsBefore = table.concat(snap, "|")
			end
		end)

		--[[
			2.10.58: and the record, which is the answer the pips only
			hint at. Taken before the press so the two can be compared.
		--]]
		local powerBefore = nil
		pcall(function()
			local field = powerSlotFor(what)
			if field then powerBefore = powerState(field) end
		end)

		M.pressedAt = os.clock()
		pcall(function()
			ITBMechScreen.readPower(function()
				LOGF("ITB MechScreen: the power pips were read again after %s",
					tostring(what))
				--[[
					The record speaks first and, for a weapon, instead
					of the pips: his 22:16 press changed the pips and
					powered nothing.
				--]]
				local powerLine = nil
				pcall(function()
					local line = weaponPowerLine(what, powerBefore)
					if type(line) == "string" then powerLine = line end
				end)
				if powerLine == nil then
					pcall(reportNoChange, what, pipsBefore)
				end
				--[[
					The stop is re-read HERE rather than below, so it is
					read once and with the fresh pips in hand. Reading it
					before they land would say the same wrong thing
					faster.
				--]]
				if which == nil and M.active then pcall(focusItem, true) end

				--[[
					2.10.59: last, so the re-read above cannot talk over
					it. This is the answer he asked for.
				--]]
				if powerLine ~= nil then
					modApi:scheduleHook(250, function()
						pcall(ITBSpeech.say, powerLine)
					end)
				end
			end)
		end)

		if it.kind == "install" or it.key == "upgrade_undo"
			or it.label == "Button_Upgrade_Undo" then
			--[[
				2.10.9: with the count taken BEFORE the press, so a press
				that moved nothing is reported as moving nothing. M.coresBefore
				is set by activate just before the click.
			--]]
			pcall(ITBMechScreen.sayCores, nil, M.coresBefore)
			M.coresBefore = nil
		end

		-- 2.10.22: the re-read moved into the pip callback above, so the
		-- stop is said once, after the fresh reading.
		if which == nil then return end

		local said = {}
		local function step(i)
			if i > #which then
				if #said > 0 then
					LOGF("ITB MechScreen: after %s - %s", what, table.concat(said, "; "))
					ITBSpeech.say(table.concat(said, ". ") .. ".")
				else
					--[[
						2.11.56: AND PRESSING AGAIN WILL UNDO IT.

						    "why in the start the game refused to make me
						     update movement, than after updating health
						     and than undoing it I was able to update
						     movement"

						The game refused nothing. His 16:00 log, one
						mech and one core:

						    16:00:43  Install, cores 1 -> 0
						    16:00:53  click (777,249) Move upgrade
						    16:00:55  no tooltip for Move upgrade after
						              10 tries -> the stat could not be read
						    16:01:00  click (777,249) Move upgrade AGAIN
						    16:01:02  the stat could not be read
						    16:01:12  click (608,249) Health upgrade
						    16:01:14  burst: Mech Health | Base Health: 3
						              | Health Upgrade: +2
						    16:01:14  click (608,249) Health AGAIN
						    16:01:22  click (777,249) Move upgrade
						    16:01:24  burst: Mech Movement | Base Move: 3
						              | Move Upgrade: +1

						These nodes TOGGLE. The first Move press put the
						upgrade in and the second took it straight back
						out - which is also why the one core was free
						again for Health, and free again for Move after
						he toggled Health off. The proof is that
						sequence: a single point cannot power Health at
						16:01:12 and Move at 16:01:22 unless the press
						in between released it.

						So he pressed twice because this sentence told
						him nothing had been read, and said nothing
						about what a second press would do. It says it
						now. The mod cannot see the result here - the
						record is frozen while the screen is open and
						the tooltip did not come - but it knows exactly
						what the risk of guessing is.
					--]]
					--[[
						2.13.32: WHEN THE SCREEN ITSELF SAYS THERE WAS
						NOTHING TO SPEND, SAY THAT INSTEAD.

						His 18:45 log, three lines in one second:

						    18:45:27  reactor row shows 0 free, 2 in use
						    18:45:27  Move upgrade left every pip exactly
						              as it was
						    18:45:28  the stat could not be read

						With no free power the press cannot have done
						anything, so there is nothing to undo and no
						ambiguity to warn about - and the sentence below
						sent him to check a stat that had not moved.

						The 2.10.60 note is why this reads the SCREEN and
						not the record: pawn.reactor is frozen while this
						screen is open and was confidently wrong once
						already. M.pips is the pip row the companion
						photographed, and the re-read above refreshed it
						moments ago. Two independent readings of the same
						screen agreeing - no free power, and no pip moved
						- is a fact worth stating plainly.
					--]]
					local free, still = nil, false
					pcall(function()
						if type(M.pips) ~= "table" then return end
						if M.pipsAt == nil or os.clock() - M.pipsAt > 5 then
							return
						end
						if M.pips[REACTOR_LINE] ~= nil then
							free = M.pips[REACTOR_LINE].power
						end
						if pipsBefore ~= nil then
							local snap = {}
							for i, e in ipairs(M.pips) do
								snap[i] = string.format("%d/%d/%d",
									e.power or 0, e.spent or 0, e.hollow or 0)
							end
							still = (table.concat(snap, "|") == pipsBefore)
						end
					end)

					--[[
						Only for the two stat nodes. Install and Undo
						reach this branch too, and for those a reactor
						row reading 0 means something else entirely -
						an Install that found no core to install - so
						they keep the warning below.
					--]]
					local stat = (it.kind == "moveUp" or it.kind == "healthUp")

					if stat and free == 0 and still then
						LOGF("ITB MechScreen: after %s the stat could not be "
							.. "read, but the reactor row on screen shows no "
							.. "free power and no pip moved, so nothing was "
							.. "spent", what)
						ITBSpeech.say("No free reactor power, so nothing was "
							.. "spent. Install a core first.", false)
						return
					end

					LOGF("ITB MechScreen: after %s the stat could not be read "
						.. "- warned that a second press would undo it "
						.. "(reactor row free power: %s, pips unchanged: %s)",
						what, tostring(free), tostring(still))
					ITBSpeech.say("Could not read the result, so it may have "
						.. "worked. These nodes toggle: pressing again would "
						.. "take it back out. Move onto Health or Move to hear "
						.. "where it stands first.", false)
				end
				return
			end
			readStat(which[i], function(r)
				local w = statWords(r)
				if w then said[#said + 1] = w end
				step(i + 1)
			end)
		end
		step(1)
	end

	-- Where the game says the button is, when it says - and WHICH button.
	if (it.key or it.label) and ITBUiButtons then
		local entry = nil
		if it.key and ITBUiButtons.byKey then entry = ITBUiButtons.byKey(it.key) end
		if entry == nil and it.label then entry = ITBUiButtons.byLabel(it.label) end
		if entry then
			ITBSpeech.sayf("Pressing %s", entry.text)
			ITBUiButtons.press(entry)
			modApi:scheduleHook(1100, function() pcall(report) end)
			return
		end
	end

	--[[
		Moving a weapon is a DRAG, and 1.73.0's two clicks were wasted.

		That build marked a storage slot, then clicked the weapon slot,
		and said the weapon had been moved. It had not. The log shows both
		clicks landing exactly where they were aimed - storage 2 at
		screen(1424,532), then the second weapon slot at screen(1166,556)
		- and the screenshot taken immediately afterwards shows the
		Electric Whip still on the shelf and the slot still empty. This
		interface does not take a weapon from a click; it takes it from a
		button held down, carried across, and released.

		So the two presses stay, because two presses are how this can be
		done from the keyboard, but the first one no longer clicks
		anything. It remembers where the weapon is. The second one drags
		from there to here in one movement, which is what the game is
		waiting for.
	--]]
	--[[
		1.92.0 adds the pilot slot, and with it the answer to "I tried to
		change my pilot but I failed".

		It could not be done. This test accepted a storage slot or a
		weapon slot and nothing else, so a pilot picked up off the shelf
		had nowhere to go: the 19:48 log shows Archimedes held at
		(1424,405), then two plain clicks on the Pilot stop, then a drag
		that could only move him from one shelf slot to another. The
		pilot slot is a drop target like any other, and a pilot already
		in the mech can be taken out the same way.
	--]]
	if it.store ~= nil or it.wslot ~= nil or it.kind == "pilot" then
		local held = M.carrying
		if held ~= nil and (os.clock() - (M.carryAt or 0)) > 60 then held = nil end

		if held == nil then
			--[[
				1.94.0 carries WHAT is being moved, not the label of the
				stop it was sitting on.

				1.93.0 stored it.name, which is the stop's label, so the
				log and the speech both read "the pilot slot now holds
				Storage 1" - the shelf position instead of Archimedes. A
				test of mine asserted that very string and called it a
				pass, which is worse than the bug.

				The real name comes from the shelf list for a storage
				slot, or from what the screen says is in the pilot slot.
			--]]
			local what = it.name
			if it.store ~= nil and type(M.storageList) == "table"
				and M.storageList[it.store] ~= nil then
				what = M.storageList[it.store]
			elseif it.kind == "pilot" then
				what = M.pilotPut or M.pilotName or it.name
			end

			-- kind is carried too, so a pilot taken OUT of the mech is
			-- recognised as such when it is dropped elsewhere.
			M.carrying = { name = it.name, what = what,
			               sx = it.sx, sy = it.sy, kind = it.kind }
			M.carryAt  = os.clock()
			ITBSpeech.sayf("%s held. Move to where it should go and press Enter. "
				.. "Enter here again lets go.", what)
			LOGF("ITB MechScreen: holding %s at (%d,%d)", it.name, it.sx, it.sy)
			return

		elseif held.name == it.name then
			M.carrying = nil
			ITBSpeech.sayf("Let go of %s. Nothing moved.", it.name)
			LOGF("ITB MechScreen: let go of %s", it.name)
			return
		end

		M.carrying = nil
		local fx, fy = ITBSpeech.panelPoint(held.sx, held.sy)
		local tx, ty = ITBSpeech.panelPoint(it.sx, it.sy)
		ITBSpeech.sayf("Moving %s to %s", held.what or held.name, it.name)
		if ITBSpeech.drag then
			ITBSpeech.drag(fx, fy, tx, ty)
		else
			ITBSpeech.click(math.floor(tx + 0.5), math.floor(ty + 0.5))
		end
		LOGF("ITB MechScreen: dragging %s to %s", held.name, it.name)
		M.movedAt = os.clock()

		--[[
			1.93.0: remember a pilot swap, because the record will not.

			"I changed the pilot successfully but I kept getting the old
			name." The drag worked - the 20:05 burst shows the mech
			reading "Archimedes | Fire-and-Forget" afterwards - but the
			Pilot stop goes on naming whoever SquadData still has, which
			on this screen never changes. Worse, the game draws no tooltip
			for that stop at all: the log says "no tooltip for Pilot after
			10 tries", twice.

			So the one thing that does know is this mod, which performed
			the move. What went into the slot, and what came out of it, is
			recorded here and preferred over the record until the screen
			is reopened.
		--]]
		if it.kind == "pilot" then
			M.pilotPut = (held.what or held.name):gsub(",%s*a pilot$", "")
			--[[
				2.11.59: THE EXPERIENCE BELONGED TO THE ONE WHO LEFT.

				    "I changed one of my pilots"

				His 16:59 log, hovering Isaac Jones on the shelf and
				then putting him in:

				    16:59:07  burst: Gain 1 extra 'Reset Turn' every
				              mission. | Special | Skills | None |
				              Experience | 19
				    16:59:13  the pilot slot now holds Isaac Jones
				    16:59:15  the pilot - put Isaac Jones, id
				              Pilot_Medic, skill TimeTravel, power 0,
				              xp 17 / 25 xp

				Isaac Jones has 19. The 17 / 25 is the pilot he
				replaced - and a moment later the shelf confirms it:

				    16:59:34  burst: Skills | None | Experience |
				              17 / 25 xp     (hovering the shelf slot
				                              the old pilot went into)

				M.pilotXp is harvested from whatever "N / M xp" the
				screen last drew above STORAGE, and neither that burst
				nor SquadData moves at the instant of a swap. So the
				figure is marked as belonging to the state before this
				move, and is not spoken again until the screen has
				drawn a new one.
			--]]
			M.pilotMoveSeq = (M.pilotMoveSeq or 0) + 1
			LOGF("ITB MechScreen: the pilot slot now holds %s - any "
				.. "experience read before now belonged to whoever left",
				M.pilotPut)
		elseif held.kind == "pilot" then
			M.pilotPut = false
			M.pilotMoveSeq = (M.pilotMoveSeq or 0) + 1
			LOG("ITB MechScreen: the pilot slot was emptied")
		end

		--[[
			1.92.0: the shelf list is now out of date.

			It is built once from the burst the screen sends on opening,
			so after anything has been moved it describes where things
			WERE. The player dragged Storage 1 to Storage 3 at 19:48:09
			and the list still had the pilot in slot 1. It is dropped
			here, and the stops go back to asking the game - which they
			can now do, because they wait long enough for the answer.
		--]]
		M.storageList = nil
		--[[
			2.9.0: and the screen reading must not come back and refill it.
			That reading is retried on every burst until it lands, and a
			burst arriving after a drag describes where things were.
		--]]
		M.captureDone = true

		--[[
			Read BOTH ends back. The game's own description of what is
			now in each place is the only answer worth giving, and it is
			the thing the previous build never asked for.
		--]]
		local whereTo = it.name
		modApi:scheduleHook(1800, function()
			pcall(function()
				if not M.active then return end
				for i, entry in ipairs(items()) do
					if entry.name == whereTo then M.focus = i break end
				end
				focusItem()
			end)
		end)
		modApi:scheduleHook(1100, function() pcall(report) end)
		return
	end

	local x, y = aimOf(it, true)
	ITBSpeech.sayf("Selecting %s", it.name)

	--[[
		2.10.61: A PIP ROW IS A DIFFERENT SHAPE UNDER THE POINTER.

		    "can it be that the click is not on the right spot ?"

		Nearly. The spot is right for the row as it looks when nothing
		is on it, and wrong for the row as it looks when the pointer
		arrives - and the pointer always arrives before the click.

		His 23:02 companion log, weapon 2's row, line 7:

		    23:02:40.546  pointer at (777,381), off the row
		                  7: 0,0,1@h1166                  one pip
		    23:02:40.564  pointer to (777,436), ON the row
		    23:02:43.234  click (777,436) -> screen (1166,654)
		    23:02:44.673  7: 0,0,3@h1122:h1166:h1214      three pips
		    23:02:45.124  pointer back to (777,381)
		    23:02:45.891  7: 0,0,1@h1166                  one pip again

		The row carries three pips whenever the pointer is on it and
		one when it is not, and x1166 - the whole row when collapsed -
		is the MIDDLE of the three when expanded. The press has been
		landing on the middle pip of a row whose first pip is at x1122.

		That the click itself is delivered and the position is live is
		not in doubt: the game redraws that very row in response to the
		pointer sitting at (777,436), and the two Install presses in the
		same minute - same synthetic click, same screen - moved the core
		counter 3 to 2 to 1.

		So the measurement is retaken with the pointer already on the
		row, and the press goes to the first hollow pip of the row as it
		actually is at that moment. aimOf already prefers the first
		hollow pip the companion found; it was being handed a scan taken
		before the row opened.
	--]]
	if it.pipLine ~= nil then
		ITBSpeech.hover(math.floor(x + 0.5), math.floor(y + 0.5))
		local wasX = x
		pcall(function()
			ITBMechScreen.readPower(function()
				local nx, ny = aimOf(it, true)
				LOGF("ITB MechScreen: %s - the row was measured again with "
					.. "the pointer on it; the press goes to (%d,%d), and "
					.. "the collapsed row would have sent it to (%d,%d)",
					tostring(it.name), math.floor(nx + 0.5),
					math.floor(ny + 0.5), math.floor(wasX + 0.5),
					math.floor(y + 0.5))

				--[[
					2.10.62: and what sits on the row 1.75.0 aimed at,
					so the next log says what that was rather than me
					assuming it was nothing.
				--]]
				pcall(function()
					local function rowText(n)
						local r = (type(M.pips) == "table") and M.pips[n] or nil
						if type(r) ~= "table" then return "not read" end
						local bits = {}
						for _, sp in ipairs(r.spots or {}) do
							bits[#bits + 1] = tostring(sp.cls) .. tostring(sp.sx)
						end
						return (#bits > 0) and table.concat(bits, ":") or "empty"
					end
					local mine = (it.pipLine == WEAPON_AIM_LINE[2]) and 2 or 1
					LOGF("ITB MechScreen: %s - the control row %d (y 508) "
						.. "holds %s; the state row %d (y 653) holds %s",
						tostring(it.name), it.pipLine, rowText(it.pipLine),
						WEAPON_PIP_LINE[mine], rowText(WEAPON_PIP_LINE[mine]))
				end)
				ITBSpeech.click(math.floor(nx + 0.5), math.floor(ny + 0.5))
			end)
		end)
	else
		ITBSpeech.click(math.floor(x + 0.5), math.floor(y + 0.5))
	end

	--[[
		A power pip is judged by the weapon above it, not by itself.

		"Not Powered" is written across an unpowered weapon's picture, and
		it reaches this mod as text - the 1.74.0 log caught it arriving on
		its own the moment the Electric Whip landed in the slot. So after
		the pip is pressed the cursor goes back to the weapon, which makes
		the game describe it again, and whether those words come back is
		the answer.

		Only the presence of the label is claimed. Its absence can mean
		the weapon is powered or merely that the game did not redraw that
		corner, and the mod does not know which, so it says so.
	--]]
	if it.powerFor ~= nil then
		modApi:scheduleHook(1400, function()
			pcall(function()
				if not M.active then return end

				for i, entry in ipairs(items()) do
					if entry.name == it.powerFor then M.focus = i break end
				end

				--[[
					1.77.0: the reactor answers this, not a guess.

					1.76.0 looked for the words "Not Powered" and, finding
					them, said there "may be" no free power. There was no
					may about it: the screen showed one point of power and
					the move upgrade holding it. Counting the pips says
					which it is.
				--]]
				ITBMechScreen.readPower(function(total, used, free)
					if not M.active then return end
					if total == nil then
						ITBSpeech.say("I could not read the reactor, so I cannot tell "
							.. "you whether that took.", false)
					elseif free > 0 then
						ITBSpeech.sayf("%d point%s of power still free.",
							free, (free == 1) and "" or "s")
					else
						ITBSpeech.sayf("No free reactor power: all %d point%s %s in use. "
							.. "Take an upgrade off to free one, or install another core.",
							total, (total == 1) and "" or "s",
							(total == 1) and "is" or "are")
					end
					focusItem()
				end)
			end)
		end)
	end

	--[[
		2.9.0: the pilot's power node answers the same way the weapon pips
		do - from the reactor, not from a guess.

		There is nothing above this pip to re-describe, so the cursor stays
		where it is and the reactor is read back. A point that has gone into
		the pilot's ability is a point no longer free, and that is the figure
		which says whether the press took.
	--]]
	--[[
		2.9.2: THE GAME ANSWERS THIS, NOT THE SAVED RECORD.

		2.9.1 read the reactor back from the record after the press, and the
		13 October log shows why that can never work. Mech two's reactor,
		dumped before the press, after Undo, after Install and after the
		press, is identical every single time:

		    reactor { iBonusPower=0 iNormalPower=0 iUndoPower=0
		              iUsedBonus=0 iUsedPower=1 iUsedUndo=1 }

		while the top bar - which is live - went 1, then 2 after the Undo,
		then 1 after the Install. SquadData does not move while this screen
		is open; that has been written up here since 1.64.0 and I quoted it
		anyway. "0 free of 1" was a reading of a frozen number.

		The game does say, though, in words, and the 17:37 session caught
		both halves:

		    hovering the node   "Deploy anywhere on the map, damaging
		                         adjacent enemies. | (Unpowered)"
		    pressing it with
		    nothing spare       "Requires 1 power! | Deploy anywhere ..."

		So the refusal is read off the game's own flash message, and when
		there is no refusal the cursor goes back to the node and the game
		describes it again - "(Unpowered)" if it did not take. The spare
		core count comes from the top bar, which is the one live figure.
	--]]
	if it.pilotPower then
		--[[
			2.11.65: the moment of the press, so nothing cached from
			before it can answer for after it. See pilotPowerState.
		--]]
		M.pilotPressAt = os.clock()

		local function drawnText()
			local out = {}
			for _, e in pairs(ITBScreenText.prev or {}) do
				if type(e.text) == "string" then out[#out + 1] = e end
			end
			for _, e in ipairs(ITBScreenText.lastBurst or {}) do
				if type(e.text) == "string" then out[#out + 1] = e end
			end
			return out
		end

		local function look(pattern)
			for _, e in ipairs(drawnText()) do
				if e.text:lower():find(pattern) then return e.text, tostring(e.id) end
			end
			return nil
		end

		local tries = 0
		local function check()
			if not M.active then return end
			tries = tries + 1

			local refusal, rid = look("requires%s+%d+%s+power")
			if refusal then
				LOGF("ITB MechScreen: the game refused the pilot's power - "
					.. "'%s' (id %s)", refusal, tostring(rid))
				local where = ITBMechScreen.powerSpentWhere(currentPawn())
				ITBSpeech.sayf("The game refused it. %s. %s Take that power off "
					.. "the upgrade it is on, or install a core first.",
					(refusal:gsub("%s*!%s*$", "")),
					where and (where .. ".") or "")
				pcall(ITBMechScreen.sayCoresShort)
				return
			end

			if tries < 4 then
				modApi:scheduleHook(500, function() pcall(check) end)
				return
			end

			--[[
				No refusal. Rather than claim the point went in, the node is
				pointed at again so the game can say: it writes
				"(Unpowered)" across an ability it is not running.
			--]]
			LOG("ITB MechScreen: no refusal from the game after the pilot's "
				.. "power node; asking the screen again")
			focusItem(true)
		end

		modApi:scheduleHook(900, function() pcall(check) end)
	end

	modApi:scheduleHook(1100, function() pcall(report) end)
end

--[[
	How many reactor cores are left to spend.

	1.73.0. "Can you tell me how many cores are installed and how many are
	still available?" The second half is answerable outright: the figure is
	beside the reactor icon in the top bar, and since the companion reads
	the game's digits by shape a lone digit is no trouble. The saved squad
	is not consulted at all here - on this screen it has been wrong every
	time it mattered.

	The first half - how many are already in THIS mech - is not answered
	yet. The mech's saved record carries a reactor table, and it is written
	to the log before and after every press on this screen so that what its
	fields mean can be read off a session rather than guessed at.
--]]
--[[
	How much reactor power this mech has, and how much of it is spent.

	1.77.0, and the end of a question that has been answered wrongly three
	times. "I pressed Enter and nothing happened" on a weapon's power pip,
	and the reason was never a fault: there was no power left to give it.

	The lines below were measured on two screenshots of this screen. The
	first runs down the reactor column, where every filled pip is a point
	of power the mech has. The other four cross the rows where power is
	spent - the health and move upgrades, the weapons themselves, and the
	two upgrade rows under each weapon - where a pip holding power is
	drawn bright yellow.

	Checked against both screenshots: two filled reactor pips and one
	spent on the move upgrade on the first, one and one on the second.
	The player confirmed it independently - "yesterday I had one available
	but I installed it".
--]]

--[[
	onDone gets total, used and free, or nil when the screen could not be
	read. Nothing is cached: the whole point is that this changes.
--]]
function ITBMechScreen.readPower(onDone)
	if ITBSpeech.readPips == nil then pcall(onDone, nil) return end
	ITBSpeech.readPips(allLines(), function(rows)
		if rows == nil or #rows < 1 then pcall(onDone, nil) return end

		--[[
			1.86.0: free power is what is GREEN on the reactor row, and
			power in use is what is YELLOW everywhere else. The old code
			took the total from the wrong line and then subtracted, which
			is how "-2 free" reached the log. Free is read directly and
			can never go below nothing.
		--]]
		--[[
			Green on the reactor row is power free to spend. Bright yellow
			is power already committed, and it is counted wherever it is
			drawn - on the reactor row itself as well as at the upgrade it
			went to. Two real screenshots show why the reactor row must be
			included: in both, that row holds one yellow pip and no green,
			with nothing yellow anywhere else, and leaving the row out of
			the sum reported it as nothing in use at all.
		--]]
		local free = (rows[REACTOR_LINE] and rows[REACTOR_LINE].power) or 0
		--[[
			2.13.46: only the nine PLACED lines count towards the sum.

			The six appended rows are candidates being measured, not
			measurements: until one of them is shown to be the health or
			move upgrade's own row, a pip read on it could be anything -
			the health bar is the same green as a filled pip, which is
			the trap recorded beside POWER_LINES. They go in the log and
			nowhere else.
		--]]
		local used = 0
		for i = 1, math.min(#rows, #POWER_LINES) do
			used = used + (rows[i].spent or 0)
		end
		if free < 0 then free = 0 end

		local parts, diag = {}, {}
		for i, r in ipairs(rows) do
			local one = string.format("%d:%d/%d/%d", i, r.power, r.spent,
				r.hollow)
			if i <= #POWER_LINES then
				parts[#parts + 1] = one
			else
				diag[#diag + 1] = string.format("%s %s",
					tostring(DIAG_WHAT[i] or i), one)
			end
		end
		LOGF("ITB MechScreen: reactor row shows %d free, %d in use "
			.. "(power/spent/hollow per line: %s)",
			free, used, table.concat(parts, " "))
		if #diag > 0 then
			LOGF("ITB MechScreen: the rows being measured for the mech's own "
				.. "two upgrades, power/spent/hollow: %s",
				table.concat(diag, " | "))
		end

		M.pips = rows
		M.pipsAt = os.clock()
		pcall(onDone, free + used, used, free, rows)
	end)
end

function ITBMechScreen.sayPower(prefix)
	--[[
		The record first, because it is the only source that has ever
		agreed with what the player can see. The pips are the fallback for
		when it cannot be had - mid-run the save holds no mech at all.
	--]]
	local free, used, total, fromPilot =
		ITBMechScreen.reactorFromRecord(currentPawn())
	if total ~= nil then
		--[[
			1.93.0: THE RECORD IS CORRECTED BY THE LIVE CORE COUNT.

			"I installed the core, but I still get the message 0 free
			core." Quite right, and the 20:03 logs show why. The top bar,
			which is read off the screen, went from '1' to '0' the moment
			the core went in - so the install plainly worked. But the
			reactor figures come from the record, and the record does not
			move while this screen is open: it said "3 points, 3 in use, 0
			free" before the install and the identical thing eight times
			after it.

			A core leaving the pocket IS a point arriving in this mech's
			reactor, unspent. So the drop in the top-bar count since the
			screen opened is added to the record's figures. Undo puts the
			core back and the count rises again, which takes the point
			away just as correctly.

			This only holds while one mech screen is open, which is
			exactly how long the stale record has to be carried.
		--]]
		local function finishWith(spare)
			local gained = 0
			if type(M.coresAtOpen) == "number" and type(spare) == "number" then
				gained = M.coresAtOpen - spare
				if gained < 0 then gained = 0 end
			end

			local f, t = free + gained, total + gained
			if gained > 0 then
				LOGF("ITB MechScreen: %d core%s installed since the screen opened "
					.. "(top bar %s -> %s), so %d free rather than %d",
					gained, (gained == 1) and "" or "s",
					tostring(M.coresAtOpen), tostring(spare), f, free)
			end
			LOGF("ITB MechScreen: reactor from the record - %d point%s, %d in use, "
				.. "%d free, %d from the pilot",
				t, (t == 1) and "" or "s", used, f, fromPilot or 0)

			local bits = { string.format("%d point%s of reactor power, %d in use, %d free",
				t, (t == 1) and "" or "s", used, f) }
			if (fromPilot or 0) > 0 then
				bits[#bits + 1] = string.format("%d of them from the pilot", fromPilot)
			end

			local tail = ""
			if spare == 0 then
				tail = " No spare cores to install."
			elseif type(spare) == "number" then
				tail = string.format(" %d core%s not installed, for this mech or another.",
					spare, (spare == 1) and "" or "s")
			end

			if not M.active then return end
			ITBSpeech.sayf("%s%s.%s", prefix and (prefix .. ". ") or "",
				table.concat(bits, ", "), tail)
		end

		--[[
			1.90.0: ONE utterance, not two. A screen reader abandons what
			it is saying when the next line arrives, and the player heard
			only the tail: "JAWS is interrupted on the first part so I
			only hear one core to install on any mech". So the sentence
			waits for the core count and goes out whole.
		--]]
		if ITBSpeech.readCores == nil then finishWith(nil) return end

		local sent = false
		local function finish(spare)
			if sent then return end
			sent = true
			finishWith(spare)
		end

		ITBSpeech.readCores(function(n)
			if type(n) == "number" and M.coresAtOpen == nil then
				M.coresAtOpen = n
			end
			-- 2.11.65: the latest count too, so pilotPowerFromRecord
			-- can tell that a core has gone in since the screen opened.
			if type(n) == "number" then M.coresNow = n end
			finish(n)
		end)

		-- If the top bar cannot be read, the reactor figures still go out.
		modApi:scheduleHook(2500, function() pcall(finish, nil) end)
		return
	end

	ITBMechScreen.readPower(function(total, used, free)
		if total == nil then
			if M.active then
				--[[
					2.13.47: and WHY, when the companion has just said
					that it could not capture the screen. "The reactor
					could not be read" on its own sent us looking at the
					pip lines for a fortnight while the real answer was
					that no picture of the screen ever arrived.
				--]]
				local why = ""
				if ITBSpeech.blankTail ~= nil then why = ITBSpeech.blankTail() end
				ITBSpeech.sayf("The reactor could not be read.%s", why)
			end
			return
		end
		if not M.active then return end

		--[[
			1.86.0: what is free is said first, because that is the figure
			a player needs before deciding on an upgrade, and it is the
			one read directly rather than worked out by subtraction.
		--]]
		ITBSpeech.sayf("%s%d point%s of reactor power free, %d in use.",
			prefix and (prefix .. ". ") or "",
			free, (free == 1) and "" or "s", used)
	end)
end

--[[
	Cores still in the run's pocket, and what they are for.

	1.87.0. These are not reactor power yet. A core here can be installed
	into THIS mech, or kept back and installed into another one - which is
	the choice the player described, and which the mod never mentioned.
--]]
function ITBMechScreen.sayCoresShort()
	if ITBSpeech.readCores == nil then return end
	ITBSpeech.readCores(function(n)
		if n == nil then n = savedCores() end
		if n == nil or not M.active then return end
		if n == 0 then
			ITBSpeech.say("No spare cores to install.", false)
			return
		end
		ITBSpeech.sayf("%d core%s not installed, for this mech or another.",
			n, (n == 1) and "" or "s")
	end)
end

--[[
	2.10.11: THESE ARROWS ARE THE STORAGE PAGER, NOT UNDO AND INSTALL.

	2.10.9 read img/ui/upgrade/arrow_up_off.png and arrow_down_off.png as
	a greyed-out UNDO and INSTALL, and refused to press either while they
	were dark. That was wrong and it cost him an install. images.lua:

	    Buttons["upgrade_storage_up"]   = Button("ui/upgrade/arrow_up",   ...)
	    Buttons["upgrade_storage_down"] = Button("ui/upgrade/arrow_down", ...)

	and his 19:47 log, once 2.10.10 finally recorded WHERE they are:

	    arrow_up_off.png   (927,213)      storage_up   computes to (927,213)
	    arrow_down_off.png (927,490)      storage_down computes to (927,490)

	to the pixel. They were dark because his storage read "Page 1 of 1".

	UNDO carries no arrow artwork at all - it is a labelled box, and so is
	INSTALL:

	    Boxes["upgrade_reactor_box"] = Rect2D(upgrade_button,            Point(85,55))
	    Boxes["upgrade_undo_box"]    = Rect2D(upgrade_button + Point(0,65), Point(85,35))

	which work out to centres (464.5,460.5) and (464.5,515.5) - exactly
	where this module has always aimed them. The aim was never the
	problem.

	Kept, renamed, and no longer used to block anything: the pager state is
	worth knowing when reading the shelf, and the positions in the log are
	what caught the mistake.
--]]
function ITBMechScreen.storagePager()
	if ITBUiScan == nil or ITBUiScan.drawn == nil then return nil end

	local lit, off = {}, {}
	local ok = pcall(function()
		for _, e in ipairs(ITBUiScan.drawn() or {}) do
			local p = tostring(e.path or "")
			if p:find("upgrade/arrow") then
				local where = string.format("%s (%d,%d)",
					p:gsub("^.*/", ""), e.x or -1, e.y or -1)
				if p:find("_off%.png$") then off[#off + 1] = where
				else lit[#lit + 1] = where end
			end
		end
	end)
	if not ok then return nil end
	if #lit == 0 and #off == 0 then return nil end

	LOGF("ITB MechScreen: storage page arrows - lit: %s | greyed: %s",
		(#lit > 0) and table.concat(lit, ", ") or "none",
		(#off > 0) and table.concat(off, ", ") or "none")
	return #lit > 0, lit, off
end

--[[
	2.13.45: THE SAVED COUNT, FOR WHEN THE BAR WILL NOT READ.

	His 18:56 log, right after he pressed Install:

	    reactor cores on screen reads '' (anchored box)
	    reactor cores on screen reads '' (measured box)
	    the core count could not be read from the top bar

	Both boxes came back empty, so nothing at all was said about a core
	he had just spent. SquadData carried the answer the whole time - the
	island map's own dump that minute says cores=1.

	The saved count is NOT a replacement for the bar. 2.10.9's reasoning
	below still stands: SquadData does not move while this screen is
	open, so it cannot say whether a press did anything. But a number
	that is right as of the moment the screen opened beats silence, and
	it is said as what it is.
--]]
local function savedCores()
	local sd = squad()
	if sd == nil then return nil end
	local n = tonumber(rawget(sd, "cores"))
	if n == nil or n < 0 or n > 99 then return nil end
	return n
end

function ITBMechScreen.sayCores(prefix, before)
	if ITBSpeech.readCores == nil then return end
	ITBSpeech.readCores(function(n)
		if n == nil then
			LOG("ITB MechScreen: the core count could not be read from the top bar")
			local saved = savedCores()
			if saved == nil or not M.active then return end
			LOGF("ITB MechScreen: the saved squad says %d core(s), so that "
				.. "is said instead of nothing", saved)
			local why = ""
			if ITBSpeech.blankTail ~= nil then why = ITBSpeech.blankTail() end
			if saved == 0 then
				ITBSpeech.sayf("The core count could not be read from the "
					.. "top bar. The saved squad had none spare when this "
					.. "screen opened.%s", why)
			else
				ITBSpeech.sayf("The core count could not be read from the "
					.. "top bar. The saved squad had %d spare when this "
					.. "screen opened.%s", saved, why)
			end
			return
		end
		LOGF("ITB MechScreen: %d core%s left to spend%s", n, (n == 1) and "" or "s",
			(before ~= nil) and string.format(" (was %d)", before) or "")
		if not M.active then return end

		--[[
			2.10.9: the top bar is the live figure - the saved record does
			not move while this screen is open - so it is the one thing
			that can say whether the press did anything. Saying the count
			without saying whether it CHANGED is what let three dead
			presses pass for success.
		--]]
		if before ~= nil and n == before then
			--[[
				2.10.11: the deadline is said HERE, after a press that
				moved nothing, rather than in front of a button 2.10.9
				wrongly believed was disabled. From the player, who went
				and found what the game files never say:

				    "you can't undo an install after playing a turn with
				     it so this core must keep in this mech"

				TipText_UndoCore says only "Undo recent Core
				installations." and the rest is engine side, so this is
				his finding, not something read out of the scripts.
			--]]
			ITBSpeech.sayf("Nothing changed. Still %d reactor core%s to "
				.. "spend. A core can only be taken back before you have "
				.. "played a turn with it.",
				n, (n == 1) and "" or "s")
			return
		end

		--[[
			2.10.10: a core just went IN, and the window to change your
			mind is short. From the player, after he lost one to it:

			    "you can't undo an install after playing a turn with it so
			     this core must keep in this mech"

			Said only when the count went DOWN - a core leaving the pocket
			is an install - because that is the one moment the warning can
			still be acted on. Undo returning a core raises the count, and
			gets no such note.
		--]]
		if before ~= nil and n < before then
			ITBSpeech.sayf("%s%d reactor core%s left to spend. Undo can take "
				.. "this one back, but only until you play a turn with it.",
				prefix and (prefix .. ". ") or "", n, (n == 1) and "" or "s")
			return
		end

		ITBSpeech.sayf("%s%d reactor core%s left to spend.",
			prefix and (prefix .. ". ") or "", n, (n == 1) and "" or "s")
	end)
end

--[[
	Log the mech's saved fields, to learn how an INSTALLED upgrade is
	recorded - which is still unknown, so this screen can one day say how
	many cores are in this mech rather than only how many are left.

	1.73.0: written again after every press, with a note saying what was
	pressed. One dump per screen could only ever show a resting state; the
	meaning of these fields is in what CHANGES when a core goes in.
--]]
--[[
	1.84.0: the once-only flag used to be set BEFORE the mech was looked
	up, so a first attempt that found nothing spent the one chance and the
	record was never logged at all. That is why the 15:29 open of 8 October
	has no record dump while the 15:30 open, with the identical text burst,
	has a full one: the first frame asked before ITBScreenText.prev held
	the mech's name, and the flag was already burnt.

	The flag is now set only once the record has actually been written.
--]]
function logFields(why)
	if why == nil and M.logged then return end

	local pawn = currentPawn()
	if type(pawn) ~= "table" then return end

	if why == nil then M.logged = true end

	LOGF("ITB MechScreen: mech record %s", why or "as the screen opened")

	--[[
		1.75.0 adds the weapon slots and their power.

		In the mod loader's own pawn code a weapon counts as powered when
		ptable.<slot>_power[1] is not zero, and GetPoweredWeapons returns
		nil for it otherwise - which is why a freshly fitted weapon cannot
		be fired and the mod could not even name it. Those are the fields,
		so these are the ones worth having in the log.
	--]]
	for _, field in ipairs({ "primary", "secondary", "primary_power",
	                         "secondary_power", "healthPower", "movePower",
	                         "primary_mod1", "primary_mod2", "reactor" }) do
		local v = pawn[field]
		if type(v) == "table" then
			local kv = {}
			for k2, v2 in pairs(v) do
				kv[#kv + 1] = tostring(k2) .. "=" ..
					(type(v2) == "table" and "<table>" or tostring(v2))
			end
			table.sort(kv)
			LOGF("ITB MechScreen: %s { %s }", field, table.concat(kv, " "))
		elseif v ~= nil then
			LOGF("ITB MechScreen: %s = %s", field, tostring(v))
		end
	end
end

--[[
	WHAT THE SCREEN SAYS IS IN THE MECH AND ON THE SHELF.

	2.9.0 moves this out of the opening frame, because the opening frame is
	too early and the 13 October log proves it. Three lines, in the order
	they were written:

	    16:58:39  MechScreen: open, the arrows are mine
	    16:58:39  MechScreen: storage holds Gana, a pilot
	    16:58:39  ScreenText: new text burst of 22 strings: UNDO | INSTALL
	              | Titan Fist | Dash | +2 Damage | Ralph Karlsson | STATS
	              | ... | PILOT | +1 Mech Reactor | Experienced |
	              35 / 50 xp | ... | STORAGE | Page 1 of 1 | Gana | ...

	The reading ran BEFORE the burst arrived. ITBScreenText.lastBurst still
	held the island map's two strings, and prev held only enough of this
	screen for visible() to fire - not the word STORAGE. Without STORAGE
	there is no boundary between the mech's side and the shelf, so Gana fell
	through to the shelf branch and Ralph Karlsson, who is flying the mech,
	was skipped as "already flying". The pilot was never named, and 2.8.0's
	new ability line had nothing to hang on.

	A burst is only flushed a quarter-second after it starts, and flushBurst
	keeps only entries still in prev - so when it arrives, everything in it
	is on screen together. That is the moment to read, and it is a moment
	later than this used to look. So the reading is repeated while the
	screen is open until it has the pilot, and the caller stops asking once
	it does.
--]]
local function captureScreen()
	if M.captureDone then return end
	local list = rawget(_G, "getWeaponList")
	if type(list) ~= "function" then return end

	--[[
		1.91.0 keeps the ORDER the game drew these in, so
		shelf position 1 really is Storage 1. Sorting them
		alphabetically put Archimedes first whatever the
		screen showed.
	--]]
	--[[
		2.8.0: the last BURST counts too, not only the
		last frame.

		ITBScreenText.prev holds the ids the game fetched
		on the most recent frame, and the game caches this
		screen's text - so a name drawn when the screen
		opened is often absent a second later. The
		13 October burst named the pilot plainly:

		    ... +2 Damage | Ralph Karlsson | STATS | ...
		    | PILOT | +1 Mech Reactor | Experienced |
		    35 / 50 xp | ... | STORAGE | Page 1 of 1 |
		    Gana

		and the mod still did not name him, while Gana on
		the shelf - fetched on the same frame as STORAGE -
		came out right. Reading both sources fixes that,
		with the frame's own order winning when a line is
		in both.
	--]]
	local onScreen = {}
	for _, e in ipairs(ITBScreenText.lastBurst or {}) do
		if type(e.text) == "string" and e.text ~= "" then
			onScreen[e.text] = tonumber(e.order) or 0
		end
	end
	for _, e in pairs(ITBScreenText.prev or {}) do
		if type(e.text) == "string" and e.text ~= "" then
			onScreen[e.text] = tonumber(e.order) or 0
		end
	end
	if next(onScreen) == nil then return end

	--[[
		1.94.0: THE SCREEN SAYS WHO THE PILOT IS. USE IT.

		The 20:41 burst, after a swap, reads in this order:

		    UNDO | INSTALL | Titan Fist | Dash | +2 Damage |
		    Archimedes | STATS | ... | PILOT |
		    Fire-and-Forget | 23 / 25 xp | ... | STORAGE |
		    Page 1 of 1 | Electric Whip | ...

		The pilot's name is drawn there in plain words -
		and the game's layout settles which side of the
		screen a name belongs to: everything on the shelf
		comes AFTER the word STORAGE, and the mech's own
		pilot comes before it. So that marker is the
		boundary, and a name is assigned by where it was
		drawn rather than by guesswork.

		This is what should have been read from the start.
		The record names whoever the save still has, which
		on this screen never changes.
	--]]
	local storageAt = onScreen["STORAGE"]

	-- The pilot's experience is drawn on the mech's side
	-- too, as "23 / 25 xp", so it needs no record either.
	M.pilotXp = nil
	for t, ord in pairs(onScreen) do
		if t:match("^%d+ / %d+ xp$")
			and (storageAt == nil or ord < storageAt) then
			M.pilotXp = t
		end
	end
	--[[
		2.11.59: which pilot this figure is about. See the swap in
		drop() - a burst drawn before a pilot moved describes the one
		who left.
	--]]
	M.pilotXpSeq = M.pilotMoveSeq or 0

	--[[
		2.15.0: the skills a pilot has won by promotion, as drawn.

		    PILOT | +1 Mech Reactor | +1 Mech Move | Experienced |
		    50 / 50 xp

		They sit between the word PILOT and the experience, with the
		pilot's own ability after them. The save has them as numbers only,
		so the words come from here. More than two is not a pilot's skills
		but two frames' orders mixed up, and is not kept.
	--]]
	M.pilotWon = nil
	local pilotAt = onScreen["PILOT"]
	local xpAt = M.pilotXp and onScreen[M.pilotXp] or nil
	if pilotAt ~= nil and xpAt ~= nil and pilotAt < xpAt then
		local def = pilotDef(currentPawn())
		local skill = type(def) == "table" and def.Skill or nil
		local title = skill and text("Pilot_" .. tostring(skill) .. "_Title")
		local won, names = {}, {}
		for t, ord in pairs(onScreen) do
			-- 2.15.1: "??" is how the game draws a skill not won yet.
			if ord > pilotAt and ord < xpAt and t ~= title
				and not t:lower():find("powered")
				and not t:find("^[%?%s]*$") then
				won[#won + 1] = { t = t, ord = ord }
			end
		end
		table.sort(won, function(a, b) return a.ord < b.ord end)
		for _, e in ipairs(won) do names[#names + 1] = e.t end
		if #names <= 2 then M.pilotWon = names end
	end

	local pawn = currentPawn()
	local equipped = {}
	if type(pawn) == "table" then
		for _, f in ipairs({ "primary", "secondary" }) do
			local w = pawn[f]
			if type(w) == "string" then equipped[w] = true end
		end
	end

	local shelf = {}
	for _, wid in ipairs(list() or {}) do
		local id = tostring(wid)
		local nm = text(id .. "_Name")
		if type(nm) == "string" and nm ~= "" and onScreen[nm]
			and not equipped[id]
			and (storageAt == nil or onScreen[nm] > storageAt) then
			shelf[#shelf + 1] = { what = nm, order = onScreen[nm] }
		end
	end

	--[[
		1.90.0 adds pilots. A pilot sits on the same shelf
		as a weapon - the player's own was Archimedes, and
		he asked how he came by him - but only weapons were
		being looked for, so the one thing he could not
		account for was the one thing left out. The game's
		pilots.lua builds PilotList, and each pilot's name
		comes from <id>_Name exactly as a weapon's does.

		A pilot flying one of the three mechs is not on the
		shelf, so those are skipped.
	--]]
	pcall(function()
		--[[
			1.93.0: PilotList is not all the pilots.

			pilots.lua builds it in CreatePilot, and only
			for pilots whose Rarity is not zero:

			    if data.Rarity ~= 0 then
			        PilotList[#PilotList+1] = data.Id

			Pilot_Rust - Maria Kim - is Rarity 0, so she
			is not in it, and nor are the other starting
			recruits. When the swap put her on the shelf,
			this scan could never have named her. The
			recruit list is added so it can.
		--]]
		local plist = {}
		for _, src in ipairs({ "PilotList", "Pilot_Recruits" }) do
			local t = rawget(_G, src)
			if type(t) == "table" then
				for _, pid in ipairs(t) do plist[#plist + 1] = pid end
			end
		end
		if #plist == 0 then return end

		local flying = {}
		if type(pawn) == "table" and type(pawn.pilot) == "table" then
			flying[tostring(pawn.pilot.id)] = true
		end
		local sd = squad()
		for i = 0, 2 do
			local p = sd and sd["pawn" .. i]
			if type(p) == "table" and type(p.pilot) == "table" then
				flying[tostring(p.pilot.id)] = true
			end
		end

		--[[
			2.9.0: STORAGE IS NO LONGER THE ONLY BOUNDARY.

			The word STORAGE is drawn after the mech's own side, so a name
			before it belongs to the mech - that part was right. What was
			wrong was requiring it: when prev did not happen to carry
			STORAGE, storageAt was nil, every comparison failed, and the
			mech's pilot could not be recognised at all. The 13 October log
			is that case, and it is why Gana was reported on the shelf while
			she was in the slot and Ralph Karlsson went unnamed.

			So a second test is allowed to settle it: a name that matches
			the pilot this mod itself put in the slot, or the one the save
			still records as flying THIS mech, is on the mech's side
			wherever it was drawn.
		--]]
		local mine = nil
		if type(pawn) == "table" and type(pawn.pilot) == "table" then
			mine = tostring(pawn.pilot.id)
		end

		for _, pid in ipairs(plist) do
			local id = tostring(pid)
			local nm = text(id .. "_Name")
			if type(nm) == "string" and nm ~= "" and onScreen[nm] then
				local onMech = (storageAt ~= nil and onScreen[nm] < storageAt)
				if not onMech and storageAt == nil then
					onMech = (M.pilotPut == nm) or (mine ~= nil and id == mine)
				end
				if onMech then
					-- Drawn on the mech's side: this is its pilot.
					M.pilotName = nm

					--[[
						2.8.0: and his ability, from the
						game's own pilot entry rather than
						from the screen. Knowing WHICH
						pilot this is settles it: the
						definition carries Skill, and the
						game holds the words under
						Pilot_<skill>_Title and _Text.
					--]]
					M.pilotSkill = nil
					local def = rawget(_G, id)
					local sk = type(def) == "table" and def.Skill or nil
					if sk then
						local ti = text("Pilot_" .. sk .. "_Title")
						local tx = text("Pilot_" .. sk .. "_Text")
						local parts = {}
						if ti then parts[#parts + 1] = ti end
						if tx then
							parts[#parts + 1] = tx:gsub("[\r\n]+", " ")
						end
						if #parts > 0 then
							M.pilotSkill = table.concat(parts, ". ")
						end
					end

					LOGF("ITB MechScreen: the screen names the pilot "
						.. "%s, ability %s (storage marker %s)", nm,
						M.pilotSkill or "not found", tostring(storageAt))
				elseif not flying[id] then
					shelf[#shelf + 1] = { what = nm .. ", a pilot",
					                      order = onScreen[nm] }
				end
			end
		end
	end)

	M.storageSeen = true
	table.sort(shelf, function(a, b) return a.order < b.order end)

	M.storageList = {}
	local words = {}
	for _, e in ipairs(shelf) do
		M.storageList[#M.storageList + 1] = e.what
		words[#words + 1] = e.what
	end
	M.storageWords = (#words > 0) and table.concat(words, ", ") or nil
	LOGF("ITB MechScreen: storage holds %s",
		M.storageWords or "nothing")

	--[[
		This is finished once the pilot has been named, or once the screen
		has been open long enough that no later burst is coming. Until then
		the caller asks again on the next burst. A mech flying itself never
		names a pilot, which is what the deadline is for.
	--]]
	if M.pilotName ~= nil or (os.clock() - (M.openedAt or 0)) > 5 then
		M.captureDone = true
		LOGF("ITB MechScreen: the screen reading is settled - pilot %s, "
			.. "shelf %s", tostring(M.pilotName), M.storageWords or "nothing")
	end
end

-- 2.11.30: reachable from focusItem, which is declared above this and
-- so cannot see the local.
ITBMechScreen.captureScreen = captureScreen

-- The two the harness drives the stops through. M IS ITBMechScreen, so
-- these carry "ForTest" rather than shadowing anything it keeps.
ITBMechScreen.itemsForTest = items
-- 2.13.26: so Shift+F11 can ask this screen what it is still
-- guessing. Additive; nothing about the screen changes.
if ITBAim ~= nil and ITBAim.register then
	ITBAim.register("the mech screen", function() return items() end, "panel",
		{
		  active = function() return ITBMechScreen.active end,
		  aim = function(it) return aimOf(it, true) end })
end
ITBMechScreen.knownForTest = knownFor

--[[
	EVERYTHING THIS MODULE REMEMBERS ABOUT ONE MECH, FORGOTTEN (2.9.1).

	"Pressing s, or d, or tab to move to the next mech keeps reading the
	original one."

	It did, and the game was never at fault. The 13 October log has the
	game switching the panel correctly every time - its own bursts name
	each new mech as it arrives:

	    17:38:10  Artemis Artillery | Buildings Immune | +2 Damage |
	              20 / 25 xp | Artillery Mech ...        the third mech
	    17:38:14  Titan Fist | Dash | +2 Damage | Ralph Karlsson |
	              +1 Mech Reactor | Experienced ...       the first
	    17:38:16  Taurus Cannon | +1 Damage | Gana |
	              Preemptive Strike | Cannon Mech ...     the second

	while the mod went on reporting the same pilot through all of it:

	    17:38:11  the pilot - ... screen Gana, id Pilot_Warrior ...
	    17:38:18  the pilot - ... screen Gana, id Pilot_Warrior ...
	    17:38:21  the pilot - ... screen Gana, id Pilot_Warrior ...

	Only closing and reopening the screen fixed it, because that is the
	one place this state was ever cleared. A switch is not an opening:
	M.active stays true the whole time, so the opening branch never ran
	and M.pilotName, M.captureDone and the shelf list all stayed behind.

	Note also that the first of those three switches came from no click at
	all - the companion log has none between 17:37:50 and 17:38:25 - so the
	game handles that key itself and the mod cannot learn about a switch by
	watching keys. It has to notice the screen changing, which is what
	mechChanged below does.
--]]
function ITBMechScreen.forgetMech(why)
	M.pawn = nil
	M.xpWords = nil
	M.storageSeen = nil
	M.storageWords = nil
	M.storageList = nil
	-- 1.93.0: the core count to measure installs against, and what this
	-- mod itself put in the pilot slot.
	M.coresAtOpen = nil
	M.coresNow = nil
	M.pilotPressAt = nil
	M.pilotPut = nil
	M.pilotName = nil
	M.pilotSkill = nil
	M.pilotXp = nil
	M.pilotWon = nil
	-- 2.15.0: what the stops have said and which weapon was seen where, for
	-- the review buffers.
	M.heard = nil
	M.slotWid = nil
	M.movedAt = nil
	-- 2.9.0: the screen reading is retried until it lands.
	M.captureDone = nil
	M.openedAt = os.clock()
	M.burstSeen = ITBScreenText and ITBScreenText.lastBurst or nil
	-- Nothing can still be in hand from a previous mech.
	M.carrying = nil
	-- 2.9.1: and each stop says again where it is aiming from.
	M.aimLogged = {}
	--[[
		2.10.22: a fresh screen, or a different mech, has had nothing
		pressed on it. The saved record is then the best there is, and
		upgradeFitted is free to use it again. Both the stamp and the
		old pip reading go, so nothing from the last mech answers for
		this one.
	--]]
	M.pressedAt = nil
	M.pips = nil
	M.pipsAt = nil
	if why then
		LOGF("ITB MechScreen: forgetting this mech - %s", tostring(why))
	end
end

--[[
	Has the mech on screen changed since the last time this looked?

	ITBStats.currentMech matches the mech name the panel draws against the
	text the game fetched on the last frame, so it answers from the screen
	rather than from anything remembered. The type is what is compared -
	PunchMech, TankMech, ArtiMech - because that is what identifies the
	mech and it does not move while one is on screen.

	Returns the new pawn, or nil when nothing has changed or the mech
	cannot be named this frame. Silence is not a change: the panel's name
	is not fetched on every frame, and treating a frame without it as a
	switch would throw the reading away several times a second.
--]]
local function mechChanged()
	local ok, p = pcall(mechOnScreen)
	if not ok or type(p) ~= "table" then return nil end

	local kind = tostring(p.type or "")
	if kind == "" then return nil end
	if M.mechType == kind then
		M.mechCandidate = nil
		return nil
	end

	--[[
		A new name has to be drawn twice before it counts. The map behind
		this panel names all three mechs, so one frame that happens to
		catch the wrong one must not throw away a perfectly good reading;
		two frames in a row of the same new mech is the panel, not a
		stray label.
	--]]
	if M.mechCandidate ~= kind then
		M.mechCandidate = kind
		return nil
	end
	M.mechCandidate = nil

	local was = M.mechType
	M.mechType = kind
	if was == nil then return nil end   -- the first sighting is not a switch
	LOGF("ITB MechScreen: the screen has changed mech, %s -> %s",
		tostring(was), kind)
	return p
end

--[[
	Closing by clicking beside the panel, which is how this screen was
	closed before 2.11.17 and is now only the fall-back. slide_close has
	no rectangle on this install - the controls line reads "slide_close
	btn none" - so the game's own close button cannot be pressed, and the
	point is derived from the panel the game drew: Boxes["upgrade_box"]
	is Rect2D(x, y, 660, 370), (195,178) on his screen, which the offsets
	below turn into (80,668).
--]]
function ITBMechScreen.closeByClick()
	local x, y = ITBSpeech.panelPoint(120, 1000)
	pcall(function()
		local boxes = rawget(_G, "Boxes")
		local b = (type(boxes) == "table") and boxes["upgrade_box"] or nil
		local ok, bx, by, bh = pcall(function()
			return b.x, b.y, b.h
		end)
		if ok and type(bx) == "number" and type(by) == "number"
			and type(bh) == "number" and bx > 0 and bh > 0 then
			local cx = math.max(10, bx - 115)
			local cy = math.min(ScreenSizeY() - 20, by + bh + 120)
			LOGF("ITB MechScreen: closing by clicking outside the panel "
				.. "(%d,%d) high %d -> (%d,%d)", bx, by, bh, cx, cy)
			x, y = cx, cy
		else
			LOGF("ITB MechScreen: the game has no upgrade_box, closing at "
				.. "the measured point (%d,%d)", x, y)
		end
	end)

	ITBSpeech.say("Closing")
	ITBSpeech.click(math.floor(x + 0.5), math.floor(y + 0.5))

	--[[
		visible() holds for three seconds after this screen's text stops
		arriving, so a panel that has just gone still reads as open. The
		check waits past that grace period before claiming the click did
		not work.
	--]]
	modApi:scheduleHook(5000, function()
		pcall(function()
			if not ITBMechScreen.active then return end
			LOG("ITB MechScreen: still open five seconds after Escape")
			ITBSpeech.say("The screen did not close. Escape again.", false)
		end)
	end)
end

--[[
	2.13.43: whether this screen is up, for anything that needs to know
	from outside. Read-only: it reports M.active and changes nothing.
	The memory probe uses it to decide which question Shift+F4 asks.
--]]
function ITBMechScreen.isOpen()
	return M.active == true
end

function ITBMechScreen.install()
	modApi.events.onFrameDrawStart:subscribe(function()
		pcall(function()
			M.active = visible()

			--[[
				"2 / 50 xp" goes past once, in the burst of labels this
				screen sends when it opens, and ITBScreenText.prev holds
				only the last frame. Caught here while it is there.
			--]]
			if M.active then
				pcall(function()
					for _, e in pairs(ITBScreenText.prev or {}) do
						if type(e.text) == "string" and e.text:match("^%d+ / %d+ xp$") then
							M.xpWords = e.text
						end
					end
				end)

			end

			--[[
				2.9.0: READ THE SCREEN AGAIN WHEN THE SCREEN HAS SPOKEN.

				The opening frame is too early - see captureScreen - and the
				burst that carries the pilot's name arrives a moment after
				it. ITBScreenText.lastBurst is replaced wholesale each time
				one is flushed, so a change of table IS a new burst, and
				that is the moment to look again. captureScreen stops this
				as soon as it has an answer.
			--]]
			if M.active and M.wasActive and not M.captureDone
				and ITBScreenText ~= nil
				and M.burstSeen ~= ITBScreenText.lastBurst then
				M.burstSeen = ITBScreenText.lastBurst
				pcall(captureScreen)
			end

			--[[
				2.9.1: THE MECH ON SCREEN HAS CHANGED.

				However it was done - A, S or D, the Tab the game handles
				itself, or the mouse - everything this module remembers
				about the mech is now about the wrong one. It is thrown
				away, the screen is read again, and the new mech is
				announced, which is what pressing the key was for.
			--]]
			if M.active and M.wasActive then
				pcall(function()
					local p = mechChanged()
					if p == nil then return end
					ITBMechScreen.forgetMech("the screen changed mech")
					M.pawn = p
					M.focus = 0
					--[[
						2.11.82: THE SCREEN IS NOT READ ON THIS FRAME.

						    "if I am in a mech screen and I press a,s,d
						     to switch to the next mech the pilot name
						     will still the old one and will not be
						     fixed"

						"will not be fixed" is the part that names the
						fault. captureScreen ran here, on the very frame
						the mech name changed, against
						ITBScreenText.prev - which still held the panel
						the game had not finished redrawing. It found
						the OLD pilot's name, still on screen, and its
						closing test is

						    if M.pilotName ~= nil ... then
						        M.captureDone = true

						so the stale name was not merely read, it was
						SETTLED. From then on both ways back were shut:
						the burst watcher above runs only `not
						M.captureDone`, and the 500 ms net below is
						written the same way. The new pilot's name
						arrived a frame later and nothing was listening.

						Why his 08:30 log got it right anyway:
						mechChanged needs the new mech type on two
						consecutive frames before it reports, and that
						delay is usually enough for the pilot name to
						have been redrawn too. Usually. The mech name
						and the pilot name are different text ids drawn
						at different moments, so it is a race, and a
						race lost silently stays lost.

						The immediate call is simply removed. It was
						always premature for the same reason the opening
						frame is, which captureScreen's own header says:
						the burst that carries the pilot's name arrives
						a moment AFTER the frame that changed. Two ways
						in remain, both of them late enough to be true -
						the burst watcher, armed by forgetMech setting
						burstSeen to the current burst, and the 500 ms
						net for a switch that produces no new burst.
					--]]
					modApi:scheduleHook(500, function()
						pcall(function()
							if not M.active then return end
							if not M.captureDone then pcall(captureScreen) end
							if ITBStats and ITBStats.speakMech then
								pcall(ITBStats.speakMech, currentPawn())
							end
							local line = ITBMechScreen.pilotLine(currentPawn())
							if line then ITBSpeech.say(line, false) end
						end)
					end)
				end)
			end

			if M.active and not M.wasActive then
				M.mechType = nil
				ITBMechScreen.forgetMech("the screen opened")
				M.focus = 0
				M.logged = false
				-- Written whether or not the mech behind it can be
				-- identified, so a silent screen can be told from a
				-- screen that never opened.
				LOG("ITB MechScreen: open, the arrows are mine")

				--[[
					2.10.45: WHY THE PILOT DETAIL GOES MISSING UNTIL HE
					RELOADS, in the game's own word for it.

					    "after finishing a mission going to the mech
					     custom page pilots names are not mentioned
					     niether their ability and exp ... I need to go
					     to main menu and load the game again to update
					     those info"

					His 20 October log, every time SquadData was read:

					    SquadData holds { RewardClaimed=false
					      bIsFavor=false cores=0 island_store_count=0
					      money=2 repairs=0 skip_pawns=true
					      storage_size=3 store_undo_size=0 }

					There is no pawn0, pawn1 or pawn2 in it at all, and
					the reason is sitting in the same line with a name:
					skip_pawns=true. The game wrote the squad out
					without its pawns, so the pilots' levels and
					experience are not there to read. Main menu ->
					Continue makes the game write them properly, which
					is exactly the workaround he found on his own.

					The mod cannot make the game save. What it can stop
					doing is going quiet: a missing figure now has a
					reason attached to it, and he is told the reload
					fixes it rather than left to discover that twice.
				--]]
				pcall(function()
					local sd = rawget(_G, "SquadData")
					if type(sd) ~= "table" then return end
					if sd.pawn0 ~= nil then return end
					LOGF("ITB MechScreen: SquadData carries no pawn tables "
						.. "(skip_pawns=%s), so pilot level and experience "
						.. "cannot be read on this screen",
						tostring(sd.skip_pawns))
					if ITBScreenText and ITBScreenText.enabled then
						ITBScreenText.pendingHint =
							"The game has not written the pilots out yet, "
							.. "so their level and experience cannot be "
							.. "read. Main menu, then Continue, restores "
							.. "them."
					end
				end)

				--[[
					2.9.1: what the game says about its own controls on this
					screen, once per opening.

					2.9.0 aimed three stops at Buttons["upgrade_pilotskill*"]
					and every one of them came back unusable, which cost a
					release. One line settles it for the rest: the registry
					rect and the Location entry for each thing this module
					presses, side by side.
				--]]
				pcall(function()
					local loc = rawget(_G, "Location")
					local out = {}
					for _, key in ipairs({ "upgrade_tab1", "upgrade_tab2",
					                       "upgrade_tab3", "slide_close",
					                       "upgrade_pilotskill1",
					                       "upgrade_pilotskill2",
					                       "upgrade_pilotskill3" }) do
						local e = ITBUiButtons and ITBUiButtons.liveByKey
							and ITBUiButtons.liveByKey(key)
						out[#out + 1] = string.format("%s btn %s", key,
							(type(e) == "table")
								and string.format("(%d,%d) %dx%d", e.x, e.y, e.w, e.h)
								or "none")
					end
					for _, key in ipairs({ "upgrade_tab1", "upgrade_pilotskill1_2",
					                       "upgrade_pilotskill2_2",
					                       "upgrade_pilotskill3_3",
					                       "upgrade_pilotskill1_3",
					                       "upgrade_pilotskill2_3" }) do
						local p = (type(loc) == "table") and loc[key] or nil
						local okp, px, py = pcall(function() return p.x, p.y end)
						out[#out + 1] = string.format("%s loc %s", key,
							(okp and type(px) == "number")
								and string.format("(%d,%d)", px, py) or "none")
					end
					LOGF("ITB MechScreen: this screen's controls - %s",
						table.concat(out, " | "))
				end)
				--[[
					1.86.0: "where is weapon 2 that I bought?"

					In the shelf, and the screen says so in the same
					breath it opens with. The 18:42 burst was

					    ... | STORAGE | Page 1 of 1 | Archimedes |
					    Electric Whip | ...

					so the weapon was never lost - it had been put back
					and was sitting in storage with a pilot. A player who
					cannot see the shelf had no way to know that.

					Any weapon name drawn on this screen that is not in a
					slot is on the shelf. The names come from the game's
					own weapon list rather than from a guess at which
					stop is which, so a pilot's name or a label can never
					be mistaken for a weapon.
				--]]
				pcall(captureScreen)
				pcall(logFields)

				modApi:scheduleHook(600, function()
					if not M.active then return end
					--[[
						The mech's own figures first when they can be
						had, but the instructions go out either way. If
						the mech cannot be identified, a player who hears
						nothing has no way of knowing the screen is
						navigable at all.
					--]]
					pcall(function()
						if ITBStats then
							local p = ITBStats.currentMech()
							if p then ITBStats.speakMech(p) end
						end
					end)
					ITBSpeech.say("Mech screen. Arrows move through the pilot, reactor, "
						.. "the health and move upgrades, the weapons and storage. Storage "
						.. "holds weapons you own but have not fitted. To move one, press "
						.. "Enter on it, then Enter on the weapon slot it should go to. "
						.. "Enter elsewhere toggles an upgrade and the mod reads the stat "
						.. "back. A S and D switch mech, Escape closes.")

					-- What is actually on the shelf, named rather than left
					-- to be hunted for stop by stop.
					if M.storageWords then
						ITBSpeech.sayf("Storage holds %s.", M.storageWords)
					end

					--[[
						2.9.0: a pilot whose ability costs power is said
						here, because that is the thing the player went
						hunting for and could not find. The stop exists now;
						this says it is there and worth visiting.
					--]]
					pcall(function()
						local def = pilotDef(currentPawn())
						local cost = (type(def) == "table")
							and tonumber(def.PowerCost) or 0
						if cost and cost > 0 then
							ITBSpeech.sayf("This pilot's ability costs %d point%s "
								.. "of reactor power. The Pilot power stop, just "
								.. "after the pilot, puts it in.",
								cost, (cost == 1) and "" or "s")
						end
					end)

					--[[
						1.87.0: the two kinds of core, in the player's own
						terms. A core in the pocket can go into any mech;
						once installed it becomes a point of this mech's
						reactor power, which may then be spent on an
						upgrade or simply left in hand. Nothing on this
						screen said so, and the distinction is the whole
						reason a core is worth keeping back.
					--]]
					ITBSpeech.say("A core in hand can go into any mech. Installed, "
						.. "it becomes a point of this mech's reactor power, which "
						.. "you can spend on an upgrade or leave spare. Undo takes "
						.. "it back out.", false)

					--[[
						1.65.0 took the core count off this screen because
						it could only come from the saved squad, and that
						figure was reliably wrong: a player undid an
						installation, had his core back, and the mod went
						on saying none were left.

						1.73.0 puts it back, from the top bar, which is
						the figure the game itself is showing. The log of
						the session that asked for this proves it keeps
						up: "reactor cores on screen reads '1'", then a
						core was installed, and the next reading was '0' -
						while the save still said 0 and 0.
					--]]
					--[[
						1.91.0: sayPower alone. It now ends with the spare
						core count itself, in the same breath, so calling
						sayCores first said the same number twice over -
						"1 reactor core left to spend" and then "1 core not
						installed" - and the first was cut off by the
						second arriving, which is the fault the player
						reported about the core message in the first place.
					--]]
					pcall(ITBMechScreen.sayPower)
				end)
			end

			if not M.active then
				if M.wasActive then LOG("ITB MechScreen: closed") end
				M.pawn = nil
			end
			M.wasActive = M.active
		end)
	end)

	sdlext.addPreKeyDownHook(function(keycode)
		if not M.active then return false end

		-- 2.15.0: the review buffers. They only read; the plain arrows and
		-- every other key below are as they were.
		if ITBMechScreen.bufferKey(keycode) then return true end

		if keycode == SDLKeycodes.ARROW_UP or keycode == SDLKeycodes.ARROW_LEFT then
			pcall(ITBMechScreen.move, -1)   return true
		elseif keycode == SDLKeycodes.ARROW_DOWN or keycode == SDLKeycodes.ARROW_RIGHT then
			pcall(ITBMechScreen.move, 1)    return true
		elseif keycode == SDLKeycodes.HOME then
			-- Straight to the first item, as the FTL mod does.
			M.focus = 0
			pcall(ITBMechScreen.move, 1)      return true
		elseif keycode == SDLKeycodes.END then
			M.focus = 0
			pcall(ITBMechScreen.move, -1)     return true
		elseif keycode == SDLKeycodes.RETURN or keycode == SDLKeycodes.RETURN2 then
			pcall(ITBMechScreen.activate)   return true

		elseif keycode == SDLKeycodes.ESCAPE then
			--[[
				2.9.2 PUTS THE CLICK BACK. 2.9.1 BROKE THIS.

				I read the 13 October log as saying the game closes this
				screen on Escape by itself:

				    17:38:25  click requested at render (100,489)
				    17:38:29  MechScreen: closed

				and took the panel going without an Escape click as proof.
				It was not proof - (100,489) is the third mech's tab, and
				clicking the tab of the mech already shown is as likely to
				have shut the panel. On that reading I removed the click
				that had been doing the work, and the next session said so
				six times over:

				    18:28:12  still open after Escape and the game has no
				              slide_close rect
				    18:28:20  still open after Escape ...
				    18:28:26  still open after Escape ...

				The same log also settles the fallback I had hoped for:
				slide_close has no rectangle. The controls line reads
				"slide_close btn none", so the game's own close button
				cannot be pressed from here at all.

				So clicking outside the panel is the way this screen closes,
				and it goes back. What changes is that the point is now
				derived from the panel the game drew rather than measured:
				Boxes["upgrade_box"] is Rect2D(upgrade_box.x, upgrade_box.y,
				660, 370), which on this player's screen is (195,178) - and
				the offsets below put the click at (80,668), the exact point
				the working version used.

				The pause menu he heard came from pressing Escape a second
				time during the three seconds the first click took to
				arrive. A second press inside that window is now answered
				rather than sent, so the map never sees one.
			--]]
			local now = os.clock()
			if (now - (M.escapeAt or -99)) < 3.0 then
				ITBSpeech.say("Still closing.", false)
				return true
			end
			M.escapeAt = now

			--[[
				2.11.20: ESCAPE IS NOT THIS SCREEN'S KEY AFTER ALL.

				    "after opening it I can't close it with escape"

				2.11.17 handed Escape to the game, on the reading that
				the game owns this screen and owns the key. His 08:38
				log says what the game actually does with it:

				    08:38:17  ITB Key: 27
				    08:38:17  ITB Speech: window [Escape_Title] shown
				    08:38:18  Escape did not close it, so the click
				              outside the panel is tried after all
				    08:38:18  closing by clicking outside the panel
				              (195,178) high 370 -> (80,668)
				    08:38:23  still open five seconds after Escape

				Escape_Title is the PAUSE MENU. Escape does not close
				this screen; it opens the menu over it. And the click a
				second later then lands on the menu rather than on the
				map, so the fall-back could not work either.

				What made me hand the key over was his 06:23 log, where
				the click outside the panel ran twice and the screen
				stayed up. That log has the answer in it too: the
				MISSION REWARDS window was still being drawn -
				img/ui/strategy/mission_tut.png, forty seconds in - and
				it is modal. The click was not failing; it was being
				swallowed by a window nothing in the mod knew about
				until 2.11.19.

				So the key is swallowed again and the click goes at
				once, which is the version that worked before that
				window confused the evidence.
			--]]
			ITBMechScreen.closeByClick()
			return true

		elseif keycode == SDLKeycodes.w then
			--[[
				2.10.48: what the focused weapon actually does.

				This screen reads names rather than ids, so the lookup
				runs the other way through getWeaponList - see
				ITBWeapons.weaponByName. Everything after that comes out
				of the game's own table.
			--]]
			pcall(function()
				local it = items()[M.focus]
				local name = it and (knownFor(it, currentPawn()) or it.name)
				if name == nil then
					ITBSpeech.say("Move onto a weapon first with the arrows.")
					return
				end
				local id = ITBWeapons and ITBWeapons.weaponByName
					and ITBWeapons.weaponByName(name) or nil
				if id == nil then
					LOGF("ITB MechScreen: W on '%s' - no weapon in "
						.. "getWeaponList() carries that name", tostring(name))
					ITBSpeech.sayf("%s is not one of the game's weapons, so "
						.. "there is nothing to read about it.", tostring(name))
					return
				end
				ITBWeapons.sayWeapon(id, name)
			end)
			return true

		elseif keycode == SDLKeycodes.a or keycode == SDLKeycodes.s
			or keycode == SDLKeycodes.d then
			--[[
				2.9.1: the game's own tabs.

				This screen has its own mech selector - three 130 x 130
				squares down its left edge, which images.lua builds as
				Buttons["upgrade_tab1"] to ["upgrade_tab3"] from
				Location["upgrade_tab1"] and friends. Those carry real
				rectangles, unlike the pilot skill rows, so the tab is
				pressed where the game put it.

				The island map's mech rows, which this used to click, are
				close enough to have worked - but they are the map's
				positions, not this screen's, and nothing kept them in
				step with it.

				Nothing is reset here. A switch is noticed by the frame
				hook, from the screen itself, because the game handles some
				of these keys on its own and a reset tied to a keypress
				misses those entirely.
			--]]
			local which = (keycode == SDLKeycodes.a) and 1
				or (keycode == SDLKeycodes.s) and 2 or 3
			ITBSpeech.sayf("Mech %d", which)

			local e = ITBUiButtons and ITBUiButtons.liveByKey
				and ITBUiButtons.liveByKey("upgrade_tab" .. which)
			if type(e) == "table" then
				LOGF("ITB MechScreen: mech %d from the game's own tab at (%d,%d)",
					which, e.cx, e.cy)
				ITBSpeech.click(e.cx, e.cy)
			else
				local rows = { 343, 538, 733 }
				local x, y = ITBSpeech.panelPoint(150, rows[which])
				LOGF("ITB MechScreen: no upgrade_tab%d rect, clicking the "
					.. "measured row at (%d,%d)", which,
					math.floor(x + 0.5), math.floor(y + 0.5))
				ITBSpeech.click(math.floor(x + 0.5), math.floor(y + 0.5))
			end
			return true
		end
		return false
	end)

	LOG("ITB MechScreen: installed")
end

--[[
	THE REVIEW BUFFERS OF THIS SCREEN (2.15.0).

	Mech, Pilot, Reactor, Weapon 1, Weapon 2, Storage. Page Down and Up
	read a buffer line by line, Ctrl with Right and Left changes buffer,
	and the buffer you start in is the one the focused stop belongs to.

	No hover, no click, no picture: everything here is something the game
	has already put in a table or drawn as words. That needs one care. The
	saved record is right as the screen opens and does NOT move while it is
	open (1.64.0, 2.10.60), so after a press or a move

	    - what a stop has said since then is used if there is any,
	    - then the power pips, if they were read since then,
	    - and otherwise the line says that it is not known. It never gives
	      the old answer as the present one.
--]]
local function changedAt()
	return math.max(M.pressedAt or -1, M.movedAt or -1)
end

local function heardSince(name)
	local h = M.heard and M.heard[name] or nil
	if h ~= nil and h.at >= changedAt() then return h.text end
	return nil
end

local function statLine(pawn, which)
	local spec = STAT_POINTS[which]
	local h = heardSince(spec.word)
	if h ~= nil and h:find("^" .. spec.word) then return h end
	if changedAt() >= 0 then
		return spec.word .. ". Something has changed since this screen "
			.. "opened. Stand on " .. spec.word .. " to hear it"
	end

	local def = rawget(_G, tostring(pawn.type))
	local base = type(def) == "table"
		and tonumber(def[which == "health" and "Health" or "MoveSpeed"]) or nil
	local got = powerState(which == "health" and "healthPower" or "movePower")
	-- The record has a total for health and none for move, so move is given
	-- as its parts and no sum is made up for it.
	local all = (which == "health") and tonumber(pawn.max_health) or nil
	local bits = { spec.word .. (all ~= nil and (" " .. all) or "") }
	if base ~= nil and base ~= all then bits[#bits + 1] = "base " .. base end
	if got ~= nil and got.total > 0 then
		bits[#bits + 1] = (got.filled > 0) and "upgrade installed"
			or "no upgrade installed"
	end
	if #bits == 1 and all == nil then return nil end
	return table.concat(bits, ", ")
end

-- The weapon in a slot: its id, false for an empty slot, nil when unknown.
local function weaponIn(pawn, slotNo)
	local w = M.slotWid and M.slotWid[slotNo] or nil
	if w ~= nil and w.at >= (M.movedAt or -1) then return w.id end
	if M.movedAt ~= nil then return nil end
	local id = pawn[slotNo == 2 and "secondary" or "primary"]
	if type(id) == "string" and id ~= "" then return id end
	return false
end

local function weaponTitle(pawn, slotNo)
	local id = weaponIn(pawn, slotNo)
	if id == nil then
		return string.format("not known, something was moved. Stand on "
			.. "Weapon %d to hear it", slotNo)
	end
	if id == false then return "empty" end
	return text(id .. "_Name") or id
end

local function reactorLines(pawn)
	local out = {}
	if changedAt() < 0 then
		local free, used, all, fromPilot = ITBMechScreen.reactorFromRecord(pawn)
		if all ~= nil then
			out[#out + 1] = string.format("%d point%s of power, %d in use, "
				.. "%d free", all, (all == 1) and "" or "s", used, free)
			if (fromPilot or 0) > 0 then
				out[#out + 1] = string.format("%d of them from the pilot",
					fromPilot)
			end
			local where = (used > 0) and ITBMechScreen.powerSpentWhere(pawn) or nil
			if where ~= nil then out[#out + 1] = where end
		elseif type(pawn.reactor) == "table" then
			out[#out + 1] = "No power in this reactor yet"
		end
	elseif M.pips ~= nil and (M.pipsAt or 0) >= changedAt() then
		-- Only what is free. The rows cover the weapons and not health and
		-- move, so a sum of what is in use could come out too small.
		out[#out + 1] = string.format("%d free, as the screen shows it",
			(M.pips[REACTOR_LINE] and M.pips[REACTOR_LINE].power) or 0)
	else
		out[#out + 1] = "The power has changed since this screen opened. "
			.. "Stand on Reactor to hear it"
	end

	local sd = squad()
	if type(M.coresNow) == "number" then
		out[#out + 1] = string.format("%d core%s not installed, as last read "
			.. "from the top bar", M.coresNow, (M.coresNow == 1) and "" or "s")
	elseif changedAt() < 0 and sd ~= nil and tonumber(sd.cores) ~= nil
		and ITBStats ~= nil and ITBStats.saveHasSquad ~= nil
		and ITBStats.saveHasSquad() == true then
		local n = tonumber(sd.cores)
		out[#out + 1] = string.format("%d core%s not installed, from the "
			.. "saved squad", n, (n == 1) and "" or "s")
	end
	return out
end

local function mechLines(pawn)
	local out = {}
	local def = rawget(_G, tostring(pawn.type))
	local class = type(def) == "table" and def.Class or nil
	local name = text(pawn.type) or tostring(pawn.type)
	out[#out + 1] = (type(class) == "string" and class ~= "")
		and (name .. ", " .. class) or name
	out[#out + 1] = statLine(pawn, "health")
	out[#out + 1] = statLine(pawn, "move")
	local flier = nil
	if M.pilotPut ~= false then
		local _, _, n = pilotDef(pawn)
		flier = n
	end
	out[#out + 1] = "Pilot, " .. (flier or "none")
	local r = reactorLines(pawn)[1]
	if r ~= nil then out[#out + 1] = "Reactor, " .. r end
	out[#out + 1] = "Weapon 1, " .. weaponTitle(pawn, 1)
	out[#out + 1] = "Weapon 2, " .. weaponTitle(pawn, 2)
	return out
end

local function pilotLines(pawn)
	local def, _, name = nil, nil, nil
	if M.pilotPut ~= false then def, _, name = pilotDef(pawn) end
	if def == nil and name == nil then
		return { "No pilot. The mech flies itself" }
	end
	local out = { name or "The game has no name for this pilot" }

	local skill = type(def) == "table" and type(def.Skill) == "string"
		and def.Skill ~= "" and def.Skill or nil
	if skill ~= nil then
		out[#out + 1] = "Ability, " .. (text("Pilot_" .. skill .. "_Title") or skill)
		local what = text("Pilot_" .. skill .. "_Text")
		if what then
			out[#out + 1] = (what:gsub("[\r\n]+", " "):gsub("%s*%.%s*$", ""))
		end
		local cost = tonumber(def.PowerCost) or 0
		if cost > 0 then
			local state = nil
			if changedAt() < 0 then
				state = ITBMechScreen.pilotPowerFromRecord(pawn)
			end
			local word = "stand on Pilot power to hear whether it is powered"
			if state == true then word = "powered"
			elseif state == false then word = "not powered" end
			out[#out + 1] = string.format("Needs %d point%s of power, %s", cost,
				(cost == 1) and "" or "s", word)
		end
	elseif type(def) == "table" then
		out[#out + 1] = "No special ability"
	end

	-- Read before a swap, these belong to the pilot who left (2.11.59).
	if (M.pilotXpSeq or 0) == (M.pilotMoveSeq or 0) then
		if type(M.pilotWon) == "table" then
			out[#out + 1] = (#M.pilotWon == 0) and "Nothing won by promotion yet"
				or ("Won by promotion, " .. table.concat(M.pilotWon, " and "))
		end
		if type(M.pilotXp) == "string" then
			out[#out + 1] = (M.pilotXp:gsub(" xp$", " experience"))
		elseif M.pilotPut == nil and type(pawn.pilot) == "table"
			and pawn.pilot.exp ~= nil then
			out[#out + 1] = tostring(pawn.pilot.exp) .. " experience"
		end
	end
	return out
end

local function weaponBuffer(slotNo)
	return function(pawn)
		local id = weaponIn(pawn, slotNo)
		local out, ups = nil, nil
		if type(id) == "string" and ITBWeapons ~= nil
			and ITBWeapons.weaponLines ~= nil then
			out, ups = ITBWeapons.weaponLines(id)
		end
		if out == nil then return { weaponTitle(pawn, slotNo) } end

		local cost = ITBWeapons.powerCostOf and ITBWeapons.powerCostOf(id) or nil
		if cost == 0 then
			out[#out + 1] = "Needs no power"
		elseif cost ~= nil then
			local word = "stand on Weapon " .. slotNo
				.. " to hear whether it is powered"
			local row = (M.pips ~= nil and (M.pipsAt or 0) >= changedAt())
				and M.pips[WEAPON_PIP_LINE[slotNo]] or nil
			local rec = (changedAt() < 0)
				and powerState(slotNo == 2 and "secondary_power" or "primary_power")
				or nil
			if type(row) == "table" and (row.spent or 0) + (row.power or 0) > 0 then
				word = "powered"
			elseif rec ~= nil and rec.total > 0 then
				word = (rec.filled > 0) and "powered" or "not powered"
			end
			out[#out + 1] = string.format("Needs %d point%s of power, %s", cost,
				(cost == 1) and "" or "s", word)
		end

		for n, line in ipairs(ups or {}) do
			-- The record's upgrades belong to the weapon it names, so after
			-- a move they say nothing about this one.
			local fitted = nil
			if M.movedAt == nil then
				fitted = ITBMechScreen.upgradeFitted(pawn, slotNo, n)
			end
			local word = "not known whether it is installed"
			if fitted == true then word = "installed"
			elseif fitted == false then word = "not installed" end
			out[#out + 1] = string.format("Upgrade %d, %s. %s", n, word, line)
		end
		if #(ups or {}) == 0 then out[#out + 1] = "No upgrades" end
		return out
	end
end

local function storageLines()
	local out = {}
	if type(M.storageList) == "table" then
		for i, what in ipairs(M.storageList) do
			out[#out + 1] = string.format("%d, %s", i, what)
		end
		if #out == 0 then out[1] = "Nothing in storage" end
		return out
	end
	for i = 1, 3 do
		local h = heardSince("Storage " .. i)
		if h ~= nil then out[#out + 1] = string.format("%d, %s", i, h) end
	end
	if #out == 0 then
		out[1] = "Not known. Stand on a storage slot to hear it"
	end
	return out
end

local BUFFER_OF = { pilot = "pilot", reactor = "reactor", install = "reactor",
	health = "mech", healthUp = "mech", move = "mech", moveUp = "mech",
	weapon1 = "weapon1", weapon2 = "weapon2" }

local function bufferFor(it)
	if it == nil then return "mech" end
	if it.pilotPower or it.skillSlot ~= nil then return "pilot" end
	if it.wparent ~= nil then return "weapon" .. it.wparent end
	if it.powerFor ~= nil then
		return (it.powerFor == "Weapon 2") and "weapon2" or "weapon1"
	end
	if it.store ~= nil or it.pager ~= nil then return "storage" end
	if it.key == "upgrade_undo" then return "reactor" end
	return BUFFER_OF[it.kind] or "mech"
end

local mechBuffers = nil

function ITBMechScreen.bufferKey(keycode)
	if ITBBuffers == nil then return false end
	if mechBuffers == nil then
		mechBuffers = ITBBuffers.new("mech screen")
		for _, b in ipairs({ { "mech", "Mech", mechLines },
			{ "pilot", "Pilot", pilotLines },
			{ "reactor", "Reactor", reactorLines },
			{ "weapon1", "Weapon 1", weaponBuffer(1) },
			{ "weapon2", "Weapon 2", weaponBuffer(2) },
			{ "storage", "Storage", storageLines } }) do
			mechBuffers:add({ key = b[1], label = b[2], bound = true,
				live = true, empty = b[2] .. ". The game has not said which "
					.. "mech this is yet.",
				build = function(pawn)
					if pawn == nil and b[1] ~= "storage" then return {} end
					return b[3](pawn)
				end })
		end
	end
	return ITBBuffers.key(mechBuffers, keycode, function()
		local visit = string.format("%d %s %s", M.visits or 0,
			tostring(M.mechType), tostring(M.openedAt))
		return visit, bufferFor(items()[M.focus]), currentPawn(), true
	end)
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
function ITBMechScreen.stopPoints()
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

return ITBMechScreen
