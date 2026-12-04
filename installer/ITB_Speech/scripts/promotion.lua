-- ITB Access - the pilot promotion notice (1.66.0)
--
-- After an island is secured, a pilot who has earned enough experience is
-- promoted and the game puts a small panel in the middle of the screen:
--
--   PROMOTED
--   New Skill Unlocked:
--   +1 Mech Reactor
--   Piloted Mech reactor increased by 1.
--   [ Understood ]
--
-- It is modal. Until it is dismissed, SPEND REPUTATION and LEAVE ISLAND
-- underneath it cannot be reached - which is how a player came to be
-- stuck on a screen with three options and no way to use any of them.
--
-- WHY PRESSING IT FAILED. The mod did find the button and did aim at it:
-- "pressed pilot_news_done (Understood) at (730,401)", three times, and
-- the panel was still there a minute later. The button registry's
-- rectangle for this one is wrong. Measured against a screenshot of this
-- very panel, the button's centre is (1000,736) of 1920 x 1080, while the
-- registry's (730,401) converts to (1095,601) - 135 pixels high, inside
-- the body text. The two buttons behind the panel are exact to the pixel
-- in the same registry, so this is one bad entry rather than a general
-- fault, and the measured point is used for it instead.

ITBPromotion = {
	active    = false,
	wasActive = false,
}

local P = ITBPromotion

-- Measured on a 1920 x 1080 screenshot of the promotion panel.
local BUTTON = { sx = 1000, sy = 736 }

local function text(id)
	if ITBScreenText and ITBScreenText.raw then
		local t = ITBScreenText.raw(id)
		if type(t) == "string" and t ~= "" and t ~= id then return t end
	end
	return nil
end

local function visible()
	if ITBScreenText == nil then return false end
	return ITBScreenText.visible("Button_Pilot_News_Done")
		or ITBScreenText.visible("PilotNews_Promoted")
end

--[[
	Everything the panel says, in the order a reader would take it.

	The skill's own name is whatever id the game drew alongside
	PilotNews_Skill, so rather than keep a list of skills the panel's
	strings are taken as they come and the two headings dropped.
--]]
local function spoken()
	local bits = {}

	local promoted = text("PilotNews_Promoted") or "Promoted"
	bits[#bits + 1] = promoted

	pcall(function()
		local seen = {}
		local lines = {}
		for key, e in pairs(ITBScreenText.prev or {}) do
			-- The entry carries its own id; the table's key is usually
			-- the same but not guaranteed to be, so the field wins.
			local id = tostring(e.id or key)
			if type(e.text) == "string" and e.text ~= "" and e.text ~= id
				and (id:find("^PilotNews_") or id:find("^Pilot_"))
				and id ~= "PilotNews_Promoted" then
				if not seen[e.text] then
					seen[e.text] = true
					lines[#lines + 1] = { text = e.text, order = e.order or 0 }
				end
			end
		end
		table.sort(lines, function(a, b) return a.order < b.order end)
		for _, l in ipairs(lines) do bits[#bits + 1] = l.text end
	end)

	return table.concat(bits, ". ")
end

--[[
	2.11.2: THE SAME PANEL, TWO HEIGHTS, AND ONLY ONE OF THEM MEASURED.

	    "one of my pilots is dead but I can't click enter on the popup"

	His 07:48 log, the mod trying and the game answering:

	    07:48:41  Understood clicked at render (667,491)
	    07:48:42  the promotion panel did not close
	    07:48:45  Understood clicked at render (667,491)
	    07:48:45  the panel did not close

	and then his Shift F10, with that panel still on screen:

	    pilot_news_done label=Button_Pilot_News_Done text="Understood"
	                    rect=(667,386) 125x30

	The button is 386 to 416. The mod was clicking y 491 - seventy-five
	pixels below the bottom of it.

	(667,491) is the point 1.66.0 measured off a screenshot of the
	PROMOTED panel, after the registry's own rectangle had been pressed
	three times with no effect. Both of those observations were honest;
	they were of different panels. PilotNews is used for a promotion
	("New Skill Unlocked" and a description) and for a death ("Ayesha
	Nguyen died after taking severe damage"), and the panel grows to fit
	its text, so the button at the bottom is not in one fixed place. A
	measured point can only ever be right for the panel it was measured
	on.

	The registry's rectangle is set by the game as it draws, so it
	follows the panel. It is tried first now, and the measured point is
	kept as the fallback for the case 1.66.0 recorded. The log says
	which one was used, and whether the panel went away.
--]]
function ITBPromotion.dismiss()
	local point, how = nil, nil

	pcall(function()
		if ITBUiButtons == nil or ITBUiButtons.liveByKey == nil then return end
		local e = ITBUiButtons.liveByKey("pilot_news_done")
		if e == nil then return end
		point = { x = e.cx, y = e.cy }
		how = string.format("the game's own button, rect (%d,%d) %dx%d",
			e.x, e.y, e.w, e.h)
	end)

	--[[
		Only when the game will not say where its button is: the point
		measured on the promotion panel in 1.66.0.
	--]]
	if point == nil or P.useMeasured then
		local x, y = ITBSpeech.shotPoint(BUTTON.sx, BUTTON.sy)
		point = { x = math.floor(x + 0.5), y = math.floor(y + 0.5) }
		how = (P.useMeasured and "the measured point, after the game's own "
			.. "rect did not close it") or "the measured point, because the "
			.. "game gives no usable rect"
	end

	--[[
		2.11.61: WHOSE PROMOTION IS ON SCREEN RIGHT NOW.

		    "here is another log to check all the bugs"

		His 17:36 log, four presses of Understood over fifteen
		seconds for what the mod reported as four failures:

		    17:36:50  burst: REGION SECURED | POWER AVAILABLE |
		              Isaac Jones | PROMOTED | New Skill Unlocked: |
		              +1 Mech Reactor | Understood | CO...
		    17:36:53  Understood clicked, the game's own button
		    17:36:54  the panel did not close
		    17:36:56  Understood clicked, the measured point
		    17:36:56  the panel did not close
		    17:36:56  burst: Ralph Karlsson | +3 Grid DEF
		    17:37:02  Understood clicked, the game's own button
		    17:37:02  the panel did not close
		    17:37:08  Understood clicked, the measured point
		    17:37:08  the promotion panel has gone

		TWO PILOTS WERE PROMOTED. Isaac Jones, then Ralph Karlsson -
		the second panel's own burst is right there at 17:36:56. Every
		press worked. The module only asked "is a promotion panel
		visible?", which was true of the NEXT one, so it called its own
		success a failure, told him to press again, and started
		alternating aim points as though the button had moved.

		Nothing was ever wrong with the aim. What was missing is which
		promotion is on screen, so the panel's own lines are taken as
		its identity before the press.
	--]]
	P.before = spoken()

	ITBSpeech.say("Dismissing the promotion")
	ITBSpeech.click(point.x, point.y)
	LOGF("ITB Promotion: Understood clicked at render (%d,%d) of %dx%d, from %s",
		point.x, point.y, ScreenSizeX(), ScreenSizeY(), tostring(how))

	--[[
		Checked rather than assumed. The whole reason this module exists
		is a button that was pressed three times without effect and never
		said so.
	--]]
	if ITBSpeech.waitUntilGone then
		ITBSpeech.waitUntilGone(function() return not visible() end, 12,
			function()
				ITBSpeech.say("Promotion dismissed. Spend reputation, or leave the island.",
					false)
			end,
			function()
				--[[
					2.11.61: a DIFFERENT panel is not a failed press.

					See the note above dismiss(): two pilots promoted
					in a row, every press working, and every one of
					them reported as a failure because a promotion
					panel was still visible. If the lines have
					changed, the press did its job and this is the
					next pilot - so it is read out, which is also the
					first time he hears about that pilot at all.
				--]]
				local now = spoken()
				if P.before ~= nil and now ~= P.before then
					LOGF("ITB Promotion: the press worked and another "
						.. "promotion followed it - was %q, now %q",
						tostring(P.before):sub(1, 60), tostring(now):sub(1, 60))
					P.before = now
					ITBSpeech.sayf("%s. Enter dismisses it.", now)
					return
				end

				--[[
					Next press tries the other point rather than the
					same one again - two identical failures taught
					nothing in his log.
				--]]
				P.useMeasured = not P.useMeasured
				ITBSpeech.say("The panel is still there. Press Enter to try again.", false)
				LOGF("ITB Promotion: the panel did not close - the next press "
					.. "will use %s", P.useMeasured and "the measured point"
					or "the game's own rect")
			end)
	else
		modApi:scheduleHook(1200, function()
			pcall(function()
				if visible() then
					ITBSpeech.say("The panel is still there. Press Enter to try again.", false)
				else
					ITBSpeech.say("Promotion dismissed.", false)
				end
			end)
		end)
	end
end

--[[
	2.10.20: "PILOT FOUND!", WHICH NO MODULE OWNED.

	    "in addition to the core also I received a pilot that the mod was
	     not aware of, can you fix that?"

	His 10:24 log. The pod gave a core, he pressed CONTINUE twice, and
	then:

	    10:24:59  new text burst of 2 strings: Unlocked in Hangar |
	                Pilot Found!

	That is the whole of it. Two headings, read out by the general
	screen reader because nothing claimed them, and no name anywhere -
	the game draws the pilot as a portrait. text.lua:

	    Achievement_Header_Pilot = "Pilot Found!",
	    Achievement_Text_Pilot   = "Unlocked in Hangar",

	The name does exist, in the save. The pilot goes onto the squad's
	shelf, and his mech screen found her there eight seconds later:

	    10:25:07  storage holds Bethany Jones, a pilot

	SquadData.storage_N carries { id = "Pilot_Genius", pilot = true },
	and Pilot_Genius_Name is "Bethany Jones" - pilots.lua and
	text_pawns.lua. So the shelf is read, and the pilot who is on it
	now but was not a moment ago is the one the game is announcing.

	The shelf is remembered on every frame the panel is NOT up, so the
	comparison is against the instant before. If nothing is new - a
	save loaded straight into the panel, say - every pilot on the shelf
	is named and the mod says it cannot tell which, rather than picking
	one.
--]]
local function shelfPilots()
	local out = {}
	local sd = rawget(_G, "SquadData")
	if type(sd) ~= "table" then return out end
	for i = 0, 9 do
		local rec = sd["storage_" .. i]
		if type(rec) == "table" and rec.pilot == true
			and type(rec.id) == "string" and rec.id ~= "" then
			out[rec.id] = text(rec.id .. "_Name") or rec.name or rec.id
		end
	end
	return out
end

local function pilotFound()
	if ITBScreenText == nil then return false end
	return ITBScreenText.visible("Achievement_Header_Pilot") == true
end

function ITBPromotion.sayPilotFound()
	local now = shelfPilots()
	local before = P.shelf or {}

	local fresh, all = {}, {}
	for id, nm in pairs(now) do
		all[#all + 1] = nm
		if before[id] == nil then fresh[#fresh + 1] = nm end
	end
	table.sort(fresh)
	table.sort(all)

	-- The game's heading already ends in "!", so it is not given a full
	-- stop of its own on top of it.
	local header = text("Achievement_Header_Pilot") or "Pilot found"
	local plain  = header:gsub("[%.!]%s*$", "")
	local where  = text("Achievement_Text_Pilot") or "Unlocked in Hangar"

	if #fresh > 0 then
		LOGF("ITB Promotion: %s - new on the shelf: %s", header,
			table.concat(fresh, ", "))
		ITBSpeech.sayf("%s %s. %s.", header, table.concat(fresh, " and "), where)
		return
	end

	if #all > 0 then
		LOGF("ITB Promotion: %s - nothing new on the shelf; it holds %s",
			header, table.concat(all, ", "))
		ITBSpeech.sayf("%s, but the mod cannot tell which; the shelf holds "
			.. "%s. %s.", plain, table.concat(all, ", "), where)
		return
	end

	--[[
		2.11.64: THE PANEL IS SHOWING HIS FACE.

		    "time pod had a pilot which the mod didn't mention"

		His 19:38 log, a pod opened and the pilot announced with no
		name at all:

		    19:38:09  burst: Reactor Core | Pod Contents: | CONTINUE
		    19:38:11  burst: Unlocked in Hangar | Pilot Found!
		    19:38:11  Pilot Found! - no pilot on the shelf to name

		so he heard "Pilot Found. Unlocked in Hangar. The name is not
		on screen; it is in the mech screen's storage." - which is
		true of the TEXT and wrong about the screen.

		shelfPilots reads SquadData.storage_N, and SquadData does not
		move until the game saves, so at the moment this panel is up
		the shelf is empty however many pilots are on it. But the
		panel draws the man's portrait, and images.lua says exactly
		where:

		    local pilot_news = Point(ScreenSizeX()/2 - 400/2,
		                             ScreenSizeY()/2 - 250/2)
		    Boxes["pilot_news"] = Rect2D(pilot_news, Point(430,200))
		    Location["pilot_news_port"] = pilot_news + Point(25,35)

		and a portrait is img/portraits/pilots/<id>.png, whose id is
		the pilot. The same trick the pod module already uses on its
		own slots.
	--]]
	local fromArt, artPath = nil, nil
	pcall(function()
		if ITBUiScan == nil or ITBUiScan.drawn == nil then return end
		local want = Location and Location["pilot_news_port"]
		if want == nil then return end

		local best, bestD = nil, nil
		for _, e in ipairs(ITBUiScan.drawn(2) or {}) do
			local id = tostring(e.path):match("portraits/pilots/([%w_]+)%.png$")
			--[[
				back_1.png and the like are the frame behind a
				portrait, not a pilot.
			--]]
			if id ~= nil and id:find("^Pilot_") then
				local dx, dy = (e.x or 0) - want.x, (e.y or 0) - want.y
				local d = dx * dx + dy * dy
				if bestD == nil or d < bestD then
					best, bestD, artPath = id, d, e.path
				end
			end
		end
		--[[
			Within the panel, not one of the squad's portraits drawn
			in a row underneath it - his log had three of those at
			y 508, which is well outside.
		--]]
		if best ~= nil and bestD ~= nil and bestD <= (90 * 90) then
			fromArt = text(best .. "_Name") or best
		end
	end)

	if fromArt ~= nil then
		LOGF("ITB Promotion: %s - named from the portrait the panel drew, "
			.. "%s near Location[pilot_news_port]", header, tostring(artPath))
		ITBSpeech.sayf("%s %s. %s.", header, fromArt, where)
		return
	end

	LOGF("ITB Promotion: %s - no pilot on the shelf to name, and no "
		.. "portrait near Location[pilot_news_port] either", header)
	ITBSpeech.sayf("%s. %s. The name is not on screen; it is in the mech "
		.. "screen's storage.", plain, where)
end

function ITBPromotion.install()
	modApi.events.onFrameDrawStart:subscribe(function()
		pcall(function()
			--[[
				The shelf as it was a moment ago, so a pilot that
				appears on it can be told from the ones already there.
				Not updated while the panel is up, or the new pilot
				would be in the snapshot by the time it is read.
			--]]
			local found = pilotFound()
			if not found then
				P.shelf = shelfPilots()
				P.saidFound = nil
			elseif not P.saidFound then
				P.saidFound = true
				modApi:scheduleHook(500, function()
					pcall(ITBPromotion.sayPilotFound)
				end)
			end

			P.active = visible()
			if P.active and not P.wasActive then
				LOG("ITB Promotion: the promotion panel is up")
				modApi:scheduleHook(500, function()
					if P.active then
						ITBSpeech.sayf("%s. Enter dismisses it.", spoken())
					end
				end)
			elseif P.wasActive and not P.active then
				LOG("ITB Promotion: the promotion panel has gone")
			end
			P.wasActive = P.active
		end)
	end)

	--[[
		The panel is modal, so it takes the keys while it is up: anything
		the arrows reach underneath cannot be clicked anyway, and letting
		the island map answer would only hand the player buttons that do
		nothing.
	--]]
	sdlext.addPreKeyDownHook(function(keycode)
		if not P.active then return false end

		if keycode == SDLKeycodes.RETURN or keycode == SDLKeycodes.RETURN2
			or keycode == SDLKeycodes.SPACE or keycode == SDLKeycodes.ESCAPE then
			pcall(ITBPromotion.dismiss)
			return true
		end

		if keycode == SDLKeycodes.ARROW_UP or keycode == SDLKeycodes.ARROW_DOWN
			or keycode == SDLKeycodes.ARROW_LEFT or keycode == SDLKeycodes.ARROW_RIGHT then
			ITBSpeech.sayf("%s. Enter dismisses it.", spoken())
			return true
		end
		return false
	end)

	LOG("ITB Promotion: installed")
end

return ITBPromotion
