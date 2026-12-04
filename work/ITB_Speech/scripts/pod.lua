-- ITB Access - recovered time pod (0.49.0)
--
-- After a mission where a Time Pod was collected, the pod is shown with a
-- door to open (Pod_Title "POD RECOVERED", Alert_Open "OPEN DOOR",
-- text.lua 602 and 952). Opening it reveals the weapon, reactor core or
-- pilot inside.
--
-- The door was measured on a 1920 x 1080 screenshot: its outline spans
-- x 1392-1490, y 571-752, so its centre is (1441, 661).
--
-- What appears after the door opens is not known yet, so once the door is
-- gone the mod reads the screen and says how to click anything it cannot
-- place itself.

ITBPod = {
	active    = false,
	wasActive = false,
}

local P = ITBPod

local function podVisible()
	return ITBScreenText ~= nil and ITBScreenText.visible("Pod_Title")
end

local function doorVisible()
	return ITBScreenText ~= nil and ITBScreenText.visible("Alert_Open")
end

local function verify(point)
	local still = doorVisible()
	LOGF("ITB Pod: door click at render (%d,%d) of %dx%d -> door %s",
		point.x, point.y, ScreenSizeX(), ScreenSizeY(),
		still and "still showing" or "opened")
	if still then
		ITBSpeech.say("The door did not open. Put the cursor on it and press Shift F9.", false)
	end
end

function ITBPod.openDoor()
	if not doorVisible() then
		ITBSpeech.say("The pod is open. If something needs clicking, put the cursor on it "
			.. "and press Shift F9. F8 reads the screen.")
		return
	end

	-- Taken BEFORE the click, so the item the door reveals is the one
	-- thing that is new afterwards. See sayContents.
	pcall(ITBPod.snapshot)

	--[[
		The image scanner samples ten images a frame normally, which is
		far too slow to be sure of catching a portrait that appears for
		a second. hurry() puts it on ninety until the read is done.
	--]]
	pcall(function() if ITBUiScan then ITBUiScan.hurry() end end)

	local x, y = ITBSpeech.shotPoint(1441, 661)
	local point = { x = math.floor(x + 0.5), y = math.floor(y + 0.5) }
	ITBSpeech.say("Opening the pod")
	ITBSpeech.click(point.x, point.y)
	modApi:scheduleHook(900, function() pcall(verify, point) end)
	pcall(ITBPod.watchForContents)
end

--[[
	What was in the pod, said out loud.

	1.88.0, and the answer to "how did I get another pilot, I don't
	remember getting a message that I received it".

	The game's game.lua holds the pod reward table:

	    local PodCards = {
	        { cores = 1 }, 3,
	        { weapon = "random", cores = 1 }, 4,
	        { pilot = "random", cores = 1 }, 3,
	    }

	so one pod in three carries a PILOT, and the mod never said so. It
	opened the door and then said "the pod is open, if something needs
	clicking...", leaving the contents to the general screen reader. The
	7 October log caught the text going past unremarked:

	    new text burst of 3 strings: Reactor Core | Pod Contents: | CONTINUE

	The game draws Pod_Contents as the label "Pod Contents:" and the item
	beside it, so anything on this screen that is not the label, the title
	or the button IS the contents. That is read here, right after the
	door opens, rather than being left to chance.
--]]
--[[
	2.10.19: WAIT FOR THE GAME'S OWN LABEL, AND READ WHAT CAME WITH IT.

	    "now I finished a mission and I got a time pod: can you tell me
	     what I got in this time pod?"

	He got a Reactor Core, and the mod told him this instead:

	    10:13:10  window [Pod_Title] shown
	    10:13:10  new text burst of 2 strings: OPEN DOOR | POD RECOVERED
	    10:13:14  ITB Pod: contents read as DEFENSE, Equipped, GRID, GRID,
	                Inspect Board, Opens up the memory of Board for
	                inspection, POWER
	    10:13:14  ITB Pod: door click ... -> door opened
	    10:13:15  new text burst of 3 strings: Reactor Core |
	                Pod Contents: | CONTINUE

	Two faults, one line apart.

	TIMING. sayContents ran a second BEFORE the game drew the contents.
	The trigger was "the door is no longer visible", and the door stops
	being drawn before the item is drawn. The real answer arrived at
	10:13:15 and was never spoken.

	SOURCE. It then read ITBScreenText.prev - the whole cache of
	everything drawn anywhere, not this screen - and subtracted four
	known strings. What was left was the HUD (POWER, GRID, DEFENSE), the
	profile banner (Equipped) and memedit's debug button ("Inspect
	Board. Opens up the memory of Board for inspection"). Not one word
	of it came from the pod.

	Both are fixed the same way, and it is the way the island map
	already reads its panels: snapshot the screen BEFORE the door is
	clicked, wait for the game to draw its own Pod_Contents label
	(text.lua 603, "Pod Contents:"), and then say what is new. A
	positive test against the game's own label, instead of a blacklist
	that can never be complete.
--]]
local POD_FURNITURE = {
	["Pod Contents:"] = true, ["POD RECOVERED"] = true,
	["CONTINUE"] = true, ["OPEN DOOR"] = true,
}

--[[
	Everything on screen right now, so what the door reveals can be told
	apart from what was already there.
--]]
function ITBPod.snapshot()
	local before = {}
	for id, e in pairs((ITBScreenText and ITBScreenText.prev) or {}) do
		before[id] = (type(e) == "table" and e.text) or true
	end
	P.before = before
end

local function contentsLabelUp()
	return ITBScreenText ~= nil and ITBScreenText.visible("Pod_Contents")
end

--[[
	2.10.21: THE HALF OF THE POD THAT IS A PICTURE.

	    "again in this time pod I received 2 items but the mod only read
	     the core"

	His sighted reading of the same screen names both:

	    A detailed close-up illustration of a helmet or headgear ...
	    Below that, an item labelled "Reactor Core"

	and the mod's log names one:

	    10:55:35  ITB Pod: contents read as Reactor Core
	    10:55:36  burst: Reactor Core | Pod Contents: | CONTINUE

	game.lua's PodCards has the card he drew:

	    { pilot = "random", cores = 1 }, 3,

	so a third of all pods carry a pilot alongside the core - and the
	pilot is drawn as a portrait with no text beside it. Reading the
	text was never going to find it.

	Every pilot's portrait is named after them. animations.lua:

	    Image = "portraits/pilots/Pilot_Original_glare.png",

	so the file names the id, the id names the pilot:
	Pilot_Genius -> Pilot_Genius_Name -> "Bethany Jones". The scanner is
	told to track that folder (uiscan WANTED) and asked what it has seen
	drawn.

	Whatever portraits were on screen go to the log either way, so if
	the pod draws them from somewhere else the next log says where.
--]]
--[[
	2.10.44: WHAT THE POD HELD, AND WHAT MERELY HAPPENED TO BE ON SCREEN.

	His 20 October pod, in the mod's own words and then in his:

	    12:33:26  ITB Pod: pilot portraits on screen:
	              img/portraits/pilots/Pilot_Warrior.png
	              img/portraits/pilots/back_1.png
	    12:33:26  ITB Pod: contents read as Gana, PASSIVE, Reactor Core

	    "two items shown: one labeled PASSIVE, which depicts an image of
	     a tank, and another labeled Reactor Core"

	TWO THINGS WRONG WITH THAT LINE.

	Gana was not in the pod. Gana is his pilot, and her portrait is
	drawn in the mission's own interface every frame of every mission.
	The old rule took ANY pilot portrait drawn anywhere in the last six
	seconds as pod contents, so the pod was credited with whoever
	happened to be flying. A portrait now has to be drawn inside the
	pod's own panel to count, and the panel is found from the artwork
	the pod itself draws - the item pictures - rather than from a
	remembered rectangle.

	"PASSIVE" is not the name of a weapon, it is the class of one. The
	game draws the class as text and the weapon as a picture, which is
	exactly the shape the shop had: store.lua already turns a weapon's
	icon into the weapon's name through getWeaponList and each
	definition's Icon field. That map is reused here rather than copied.

	The positions were not in his log, so the panel rule is written
	from the screenshot and NOT YET CONFIRMED from a second pod. Every
	piece of artwork now goes to the log with where it was drawn, so
	the next one either confirms it or moves it.
--]]
local NEAR_ITEM = 260     -- render px from a pod item's artwork

--[[
	2.10.98: THE GAME DRAWS THE PANEL AND SAYS WHERE, AND IT HOLDS TWO.

	    "the mod told me I received core, but in truth I got those 2 ...
	     one shows a weapon resembling large yellow bullets or missiles,
	     and the other is labeled Reactor Core"
	    "for me it's enough if the mod says receives a core and a weapon"

	His 22:50 log, every line the pod wrote:

	    22:50:34  window [Pod_Title] shown
	    22:50:38  door click at render (961,441) -> door opened
	    22:50:39  artwork on screen: img/portraits/pilots/Pilot_Original.png
	              at (639,508) | img/portraits/pilots/back_1.png at (829,508)
	    22:50:39  contents read as Reactor Core

	The weapon is missing from the artwork line entirely, and the two
	portraits that ARE there are the hangar's, correctly thrown out. So
	the mod did not misread the weapon - it never saw it.

	WHY IT NEVER SAW IT. The scanner examines ten images a frame out of
	653 and ninety a frame for four seconds after a hurry. The pod
	hurried when the PANEL appeared, at 22:50:34. The contents are not
	drawn until the DOOR opens, at 22:50:38, and the read is a second
	later - by which time the four seconds were spent and the sweep was
	back to ten a frame, which takes over a minute to come round. The
	portraits survived only because they are drawn every frame of every
	mission and were already in the cache.

	So the scanner is hurried again when the contents label appears, and
	the read waits a beat for the sweep.

	AND THE PANEL IS THE GAME'S, NOT A GUESS. The 22:52 probe lists all
	three pieces with live positions:

	    Boxes["pod_box"]          (634,359) 180x275
	    Location["pod_reward"]    (659,406)
	    Location["pod_reward2"]   (659,527)

	Two reward slots, 121 pixels apart, inside a box the game places
	itself. That replaces the 260-pixel rule of thumb this file has
	carried since 2.10.21 with its own note admitting it was written
	from a screenshot and "NOT YET CONFIRMED". It also answers his
	modest ask directly: the number of things in the pod is the number
	of slots with something drawn in them, whether or not the mod can
	put a name to the picture.
--]]
local function podPanel()
	local boxes = rawget(_G, "Boxes")
	local box = type(boxes) == "table" and boxes["pod_box"] or nil
	local x, y, w, h = nil, nil, nil, nil
	pcall(function()
		if box == nil then return end
		x, y = box.x, box.y
		w = (type(box.w) == "function") and box:w() or box.w
		h = (type(box.h) == "function") and box:h() or box.h
	end)
	if type(x) ~= "number" or type(w) ~= "number" then return nil end
	return { x = x, y = y, w = w, h = h }
end

local function rewardSlots()
	local loc = rawget(_G, "Location")
	if type(loc) ~= "table" then return {} end
	local out = {}
	for _, key in ipairs({ "pod_reward", "pod_reward2" }) do
		local p = loc[key]
		pcall(function()
			if p ~= nil and type(p.x) == "number" then
				out[#out + 1] = { key = key, x = p.x, y = p.y }
			end
		end)
	end
	return out
end

-- Is this piece of artwork inside the panel the game drew?
local function inPanel(e, panel)
	if panel == nil then return nil end
	local cx = (e.x or 0) + (e.w or 0) / 2
	local cy = (e.y or 0) + (e.h or 0) / 2
	return cx >= panel.x and cx <= panel.x + panel.w
		and cy >= panel.y and cy <= panel.y + panel.h
end

local function podArtwork()
	local out = { items = {}, portraits = {} }
	if ITBUiScan == nil or ITBUiScan.drawn == nil then return out end

	local shown = {}
	pcall(function()
		for _, e in ipairs(ITBUiScan.drawn(6)) do
			local p = tostring(e.path)
			local keep = false
			-- 2.11.1: both weapon folders, img/weapons/ and
			-- img/advanced/weapons/. See the note in uiscan.lua.
			if p:find("weapons/", 1, true) then
				out.items[#out.items + 1] = e
				keep = true
			elseif p:find("portraits/pilots/") then
				out.portraits[#out.portraits + 1] = e
				keep = true
			end
			if keep then
				shown[#shown + 1] = string.format("%s at (%d,%d) %dx%d",
					p, e.x, e.y, e.w, e.h)
			end
		end
	end)
	if #shown > 0 then
		LOGF("ITB Pod: artwork on screen: %s", table.concat(shown, " | "))
	end

	--[[
		2.10.99: EVERYTHING INSIDE THE PANEL, WHATEVER FOLDER IT IS FROM.

		Two pods in a row have now logged

		    pod_reward at (659,406) holds nothing the scanner caught

		while he was looking at a picture in that slot. The collector
		above only keeps img/weapons/ and the pilot portraits, so if the
		pod draws its rewards from any other folder they were never
		candidates in the first place - and no amount of sweeping finds
		an image nobody is looking for.

		This says what IS drawn in the panel, by path, with nothing
		filtered. One pod log then names the assets exactly, and the
		collector can be widened to the right folder instead of a
		guessed one. It costs a line per pod and tells the truth whether
		or not the answer is convenient.
	--]]
	--[[
		2.11.0: THE PANEL THE POD ITSELF DRAWS.

		His 23:14 pod listed seventeen images inside Boxes["pod_box"],
		and most of them are nothing to do with the pod:

		    img/strategy/waterbg.png (0,-180) 1280x1080
		    img/strategy/islands/island_0_1.png (729,360) 112x98
		    img/portraits/pilots/Pilot_Original.png (639,508) 61x61
		    img/ui/combat/pod_base.png (634,306) 261x143
		    img/ui/power.png (728,389) 16x24
		    img/ui/pod.png (768,432) 19x18

		The sea and the island are the screen behind the panel, and the
		portrait is his pilot, 59 pixels BELOW where the pod's own base
		image ends. pod_base is at (634,306) and 143 tall, so the panel
		runs to y 449 - and Boxes["pod_box"] claims 275 tall, down to
		634, which is why it swallowed half the screen.

		The pod draws its own frame, so that frame is the panel. The box
		stays as the fallback for a frame the scanner has not caught.

		Nothing is decided from this yet. It only makes the list in the
		log the pod's own contents instead of the whole screen, so the
		next pod with two things in it names the second one.
	--]]
	local function drawnPanel()
		if ITBUiScan == nil or ITBUiScan.drawn == nil then return nil, "no scanner" end
		for _, e in ipairs(ITBUiScan.drawn(6)) do
			if tostring(e.path):find("ui/combat/pod_base", 1, true)
				and (e.w or 0) > 0 and (e.h or 0) > 0 then
				return { x = e.x, y = e.y, w = e.w, h = e.h }, "the pod's own base image"
			end
		end
		return nil, "the pod's base image was not caught"
	end

	--[[
		2.11.1: AND THE PANEL IS THE BOX AFTER ALL, NOT THE LID.

		2.11.0 used the pod's own base image, (634,306) 261x143, which
		stops at y 449. The game's two reward rows are at y 406 and
		y 527, so that frame covered the first row and cut the second
		one off - it is the lid, not the whole panel. Boxes["pod_box"]
		is (634,359) 180x275, down to y 634, and holds both.

		So the dump goes back to the box, and each image is given its
		distance to the nearer reward row, which is what actually
		separates a thing in the pod from the island drawn behind it.
	--]]
	pcall(function()
		local panel = podPanel()
		local how = "the game's pod_box"
		if panel == nil then
			panel, how = drawnPanel()
		end
		if panel == nil or ITBUiScan == nil or ITBUiScan.drawn == nil then
			LOG("ITB Pod: no panel box from the game, so the panel's own "
				.. "artwork cannot be listed")
			return
		end
		local inside = {}
		for _, e in ipairs(ITBUiScan.drawn(6)) do
			if inPanel(e, panel) then
				local near, d = "", 1e9
				for _, slot in ipairs(rewardSlots()) do
					local dd = math.sqrt(((e.x + (e.w or 0) / 2) - slot.x) ^ 2
						+ ((e.y + (e.h or 0) / 2) - slot.y) ^ 2)
					if dd < d then d, near = dd, slot.key end
				end
				inside[#inside + 1] = string.format("%s (%d,%d) %dx%d [%s %d px]",
					tostring(e.path), e.x or 0, e.y or 0, e.w or 0, e.h or 0,
					near, math.floor(d + 0.5))
			end
		end
		table.sort(inside)
		LOGF("ITB Pod: %d image(s) inside the panel (%d,%d) %dx%d, from "
			.. "%s: %s", #inside, panel.x, panel.y, panel.w, panel.h,
			tostring(how),
			(#inside > 0) and table.concat(inside, " | ") or "none")
	end)

	return out
end

--[[
	The weapons the pod is showing, named from their pictures.
--]]
local function podWeapons(art)
	local out = {}
	if ITBStore == nil or ITBStore.weaponIcons == nil
		or ITBStore.contentOf == nil then
		return out
	end
	local icons = ITBStore.weaponIcons()
	for _, e in ipairs(art.items) do
		local kind, id, name = ITBStore.contentOf(e.path, icons)
		if kind == "weapon" then
			LOGF("ITB Pod: weapon picture %s is %s (%s)", e.path,
				tostring(id), tostring(name))
			if name then out[#out + 1] = name end
		end
	end
	return out
end

local function portraitPilots(art)
	local out = {}

	--[[
		A portrait only counts when it sits with the pod's own items. On
		his pod the item pictures were in the panel and Gana was in the
		interface, far from them.
	--]]
	--[[
		2.10.99: THE BOX IS NOT ENOUGH TO JUDGE A PORTRAIT BY, AND HIS
		NEXT POD PROVED IT WITHIN THE HOUR.

		2.10.98 let the game's own pod_box decide which artwork was
		inside the pod. His 23:07 pod, with that rule running:

		    pod_reward  at (659,406) holds nothing the scanner caught
		    pod_reward2 at (659,527) holds img/portraits/pilots/Pilot_Original.png
		    contents read as Ralph Karlsson, Reactor Core

		Ralph Karlsson is his own pilot, flying in that mission. The box
		is (634,359) 180x275 and the portrait's last recorded position
		was (639,508), which falls inside it - so the rule handed the pod
		a pilot he already had.

		The reason the position is wrong is in uiscan: it keeps ONE
		position per image path, the last place that image was drawn.
		His pilot's face is drawn every frame of every mission in the
		mech panels, so its stored position says nothing about whether a
		copy of it is in the pod as well.

		A box cannot fix that, and neither can a bigger box. So the
		portrait rule goes back to what it was - a portrait counts only
		when the pod has drawn items of its own to sit beside - which
		refuses rather than invents. The box stays where it is honest:
		naming which slot a piece of artwork sits in, for the log.
	--]]
	local function withItems(e)
		if #art.items == 0 then return false end
		for _, it in ipairs(art.items) do
			local dx = (e.x + e.w / 2) - (it.x + it.w / 2)
			local dy = (e.y + e.h / 2) - (it.y + it.h / 2)
			if math.sqrt(dx * dx + dy * dy) <= NEAR_ITEM then return true end
		end
		return false
	end

	local paths = {}
	for _, e in ipairs(art.portraits) do
		if withItems(e) then
			paths[#paths + 1] = e.path
		else
			LOGF("ITB Pod: %s is drawn at (%d,%d), away from the pod's own "
				.. "items, so it is not counted as pod contents",
				e.path, e.x, e.y)
		end
	end

	local function nameOf(id)
		if ITBScreenText == nil or ITBScreenText.raw == nil then return nil end
		local t = ITBScreenText.raw(id .. "_Name")
		if type(t) == "string" and t ~= "" and t ~= (id .. "_Name") then
			return t
		end
		return nil
	end

	local said = {}
	for _, p in ipairs(paths) do
		local file = tostring(p):match("([^/]+)%.png$")
		if file then
			-- Pilot_Original_glare.png and Pilot_Original_blink.png are
			-- the same pilot as Pilot_Original.png.
			local nm = nameOf(file)
			if nm == nil then
				local base = file:match("^(.*)_[^_]+$")
				if base then nm = nameOf(base) end
			end
			if nm and not said[nm] then
				said[nm] = true
				out[#out + 1] = nm
			end
		end
	end
	return out
end

--[[
	2.11.2: STOP LOOKING AT THE PICTURE. ASK THE GAME WHAT IT GAVE.

	    "the time pod is still staying just core and nothing about weapon"

	Four pods have now been logged, and the weapon's picture has never
	once been among the images the scanner holds. 2.11.1 widened the
	tracking to every path containing "weapons/", 653 images became 698,
	and his 07:48 pod still listed seventeen images inside the panel
	with not one weapon among them - only the island map drawn behind,
	the pod's own frame, and a handful of ui icons.

	The same log says why no amount of widening will help. The mod's
	click opens the door at render (961,441) and the game answers it,
	yet the scanner reports the door artwork at (776,357). The positions
	these images carry are not where they are on screen, so a rectangle
	can neither find a reward nor rule the island out. That approach is
	finished.

	THE GAME WRITES IT DOWN INSTEAD. drops.lua, the game's own:

	    function removeWeapon(weapon)
	        checkWeaponDeck()
	        remove_element(weapon, GAME.WeaponDeck)
	        remove_element(weapon, GAME.PodWeaponDeck)
	    end

	    function getWeaponDrop(pod)
	        local origin_list = pod and GAME.PodWeaponDeck or GAME.WeaponDeck
	        ...
	        local drop = random_drop(dropList)
	        removeWeapon(drop)
	        return drop
	    end

	and the same shape for pilots - getPilotDrop takes from
	GAME.PilotDeck and remove_element takes it out.

	So whatever the pod hands over LEAVES one of those decks at the
	moment it is drawn. The mod keeps a copy of both while no pod is
	open, and when one opens it asks which entry has gone. That is the
	game's own record of what it just gave, by its global name, with no
	picture, no pixel and no position in it anywhere.

	The name becomes words the way every other weapon name in this mod
	does - the game's text for <id>_Name.
--]]
local DECKS = { PodWeaponDeck = "weapon", WeaponDeck = "weapon",
                PilotDeck = "pilot" }

--[[
	2.11.3: AND THE CARD ITSELF, WHICH SAYS WHAT KIND OF POD THIS IS.

	game.lua holds the whole deck in ten cards:

	    local PodCards = {
	        { cores = 1 }, 3,
	        { weapon = "random", cores = 1 }, 4,
	        { pilot = "random", cores = 1 }, 3,
	    }

	and getPodList takes one with random_removal(GAME.PodDeck). So the
	card that has gone from that deck says whether this pod is a core, a
	core and a weapon, or a core and a pilot - which is exactly the
	answer he asked for - even if the weapon's own name cannot be found.

	The cards are tables, so they are compared by their contents rather
	than by identity: two {cores=1} cards are the same card as far as
	this is concerned, and the count of each kind is what moves.
--]]
local function cardKind(card)
	if type(card) ~= "table" then return nil end
	if card.weapon ~= nil then return "weapon" end
	if card.pilot  ~= nil then return "pilot"  end
	if card.cores  ~= nil then return "cores"  end
	return nil
end

local function deckSnapshot()
	local out = {}
	pcall(function()
		local g = rawget(_G, "GAME")
		if type(g) ~= "table" then return end
		for field in pairs(DECKS) do
			local deck = g[field]
			if type(deck) == "table" then
				local copy = {}
				for _, id in ipairs(deck) do copy[#copy + 1] = id end
				out[field] = copy
			end
		end

		-- The pod card deck, counted by kind.
		if type(g.PodDeck) == "table" then
			local tally = {}
			for _, card in ipairs(g.PodDeck) do
				local k = cardKind(card)
				if k then tally[k] = (tally[k] or 0) + 1 end
			end
			out.PodCards = tally
		end
	end)
	return out
end
ITBPod.deckSnapshot = deckSnapshot

--[[
	What left the decks since the snapshot, as { kind, id } pairs.
--]]
function ITBPod.deckLosses(before)
	local out = {}
	if type(before) ~= "table" then return out end
	local now = deckSnapshot()

	--[[
		2.11.2: once per thing, however many decks it left.

		removeWeapon strips the drawn weapon from WeaponDeck AND
		PodWeaponDeck, both in the game's own two lines, so one weapon
		always goes missing twice. Without this the pod would be read
		out as "Vice Fist, Vice Fist, Reactor Core" - which the suite
		caught before he ever saw it.
	--]]
	local already = {}

	for field, kind in pairs(DECKS) do
		local was, is = before[field], now[field]
		if type(was) == "table" and type(is) == "table" then
			local have = {}
			for _, id in ipairs(is) do have[id] = (have[id] or 0) + 1 end
			for _, id in ipairs(was) do
				if (have[id] or 0) > 0 then
					have[id] = have[id] - 1
				elseif not already[id] then
					already[id] = true
					out[#out + 1] = { kind = kind, id = id, deck = field }
				end
			end
		end
	end
	return out
end

--[[
	2.11.4: THE GAME WRITES THE POD'S CARD DOWN, AND HIS SAVE HAS IT.

	His saveData.lua, in RegionData, one line:

	    ["podRewards"] = {CreateEffect({weapon = "random", cores = 1,}), },

	That is the pod standing on his board at Point(4,5) in region 3, and
	the game has already recorded what is inside it: a weapon and a core.
	No picture, no scanner, no deck to compare against, no baseline to
	have taken earlier.

	A second part of the same save agrees without being asked. GAME.PodDeck
	holds nine cards -

	    [1][2][3] = { cores = 1 }
	    [4][5][6] = { cores = 1, weapon = "random" }
	    [7][8][9] = { cores = 1, pilot  = "random" }

	- and game.lua's full deck is ten: three core cards, FOUR weapon, three
	pilot. The missing weapon card is the one now in podRewards.

	WHAT THE ENTRIES ARE. CreateEffect is events.lua:197; it builds an
	Effect(), which has no Lua definition and so is a C++ object, then
	copies the card's fields into it:

	    for i, v in pairs(values) do
	        if effect[i] ~= nil then effect[i] = v end
	    end

	So the fields are read back by name off the object, the same way the
	game's own Buttons are. Which names exist is the one thing a save file
	cannot tell me, so every field this mod might want is tried and
	whatever answers is written to the log. If none of them answer, the
	card still counted - the mod says how many rewards the pod holds and
	falls back to the deck comparison for what they are.

	It also corrects 2.11.3's timing. The weapon still reads "random"
	halfway through the mission (region3.player.iCurrentTurn = 2), so the
	game picks the actual weapon when the pod is OPENED, not when the
	mission is built.
--]]
local CARD_FIELDS = { "weapon", "pilot", "cores", "power", "money",
                      "skill1", "skill2", "stock", "reward" }

--[[
	The pod cards the game has written down, as { kind, id } pairs.
	Logs the shape of each card every time, named fields and all.
--]]
function ITBPod.rewardCards()
	local out = {}
	pcall(function()
		local rd = rawget(_G, "RegionData")
		local list = type(rd) == "table" and rd.podRewards or nil
		if list == nil then
			LOG("ITB Pod: RegionData has no podRewards on this install")
			return
		end
		if type(list) ~= "table" then
			LOGF("ITB Pod: RegionData.podRewards is a %s, not a list",
				type(list))
			return
		end

		local n = 0
		for _, card in pairs(list) do
			n = n + 1
			local shape, found = { "type=" .. type(card) }, {}
			for _, field in ipairs(CARD_FIELDS) do
				local v = nil
				pcall(function() v = card[field] end)
				if v ~= nil and v ~= false then
					shape[#shape + 1] = field .. "=" .. tostring(v)
					found[field] = v
				end
			end
			LOGF("ITB Pod: podRewards card %d { %s }", n,
				table.concat(shape, " "))

			--[[
				A core says itself in words on the screen, so only the
				weapon and the pilot are added here. "random" is the
				game's placeholder until the pod is opened; it is a
				weapon either way.
			--]]
			for _, kind in ipairs({ "weapon", "pilot" }) do
				local v = found[kind]
				if v ~= nil and v ~= false and v ~= "" then
					local id = (type(v) == "string" and v ~= "random") and v or nil
					out[#out + 1] = { kind = kind, id = id }
				end
			end
		end

		if n == 0 then
			LOG("ITB Pod: podRewards is there but empty")
		end
	end)
	return out
end

--[[
	2.11.3: which KIND of pod card was taken, when the id cannot be had.

	The card deck is the last line of defence: even if the weapon's own
	name never turns up, the card that left GAME.PodDeck says whether
	this pod was a core, a core and a weapon, or a core and a pilot -
	which is the answer he said is enough.

	Returns "weapon", "pilot", "cores" or nil.
--]]
function ITBPod.cardTaken(before)
	if type(before) ~= "table" or type(before.PodCards) ~= "table" then
		return nil
	end
	local now = deckSnapshot()
	if type(now.PodCards) ~= "table" then return nil end

	for kind, count in pairs(before.PodCards) do
		if (now.PodCards[kind] or 0) < count then return kind end
	end
	return nil
end

--[[
	The game's own words for a weapon or pilot id.
--]]
local function nameOf(id)
	local words = nil
	pcall(function()
		if ITBScreenText == nil or ITBScreenText.raw == nil then return end
		local got = ITBScreenText.raw(id .. "_Name")
		if type(got) == "string" and got ~= "" and got ~= (id .. "_Name") then
			words = got
		end
	end)
	return words
end

function ITBPod.sayContents()
	local before = P.before or {}
	local seen = {}
	for id, e in pairs((ITBScreenText and ITBScreenText.prev) or {}) do
		local t = type(e) == "table" and e.text or nil
		if type(t) == "string" and t ~= "" and t ~= tostring(id)
			and not POD_FURNITURE[t] and before[id] ~= t then
			seen[#seen + 1] = t:gsub("[\r\n]+", " ")
		end
	end

	--[[
		A pilot in the pod is a face, not a word, and a weapon is a
		picture with only its class written beside it. Both are read
		from the artwork, and both are added before the sort so they
		read in the same order as everything else.
	--]]
	--[[
		2.11.2: the decks first, because they are the game's own answer
		and need no picture to have been caught.
	--]]
	local fromDecks = 0
	pcall(function()
		local lost = ITBPod.deckLosses(P.decksBefore)
		for _, item in ipairs(lost) do
			local words = nameOf(item.id)
			LOGF("ITB Pod: %s left %s, so the pod gave %s", item.id,
				item.deck, tostring(words or item.kind))
			seen[#seen + 1] = words or ("a " .. item.kind)
			fromDecks = fromDecks + 1
		end
		if #lost == 0 then
			LOG("ITB Pod: nothing left the weapon or pilot decks")
		end

		--[[
			2.11.4: the game's own record of this pod's card comes
			first. It needs no baseline and no picture, so it answers
			on a pod the mod has only just noticed.
		--]]
		if fromDecks == 0 then
			for _, card in ipairs(ITBPod.rewardCards()) do
				local words = card.id and nameOf(card.id)
				seen[#seen + 1] = words or ("a " .. card.kind)
				fromDecks = fromDecks + 1
				LOGF("ITB Pod: podRewards says this pod holds %s",
					tostring(words or card.kind))
			end
		end

		--[[
			2.11.3: and the card that left the deck, for the case where
			podRewards says nothing. A card of kind "cores" adds nothing
			- the core says itself, in words, on the screen.
		--]]
		local kind = ITBPod.cardTaken(P.decksBefore)
		LOGF("ITB Pod: the card taken from the pod deck was %s "
			.. "(baseline from %s)", tostring(kind), tostring(P.decksFrom))
		if (kind == "weapon" or kind == "pilot") and fromDecks == 0 then
			seen[#seen + 1] = "a " .. kind
			fromDecks = fromDecks + 1
			LOGF("ITB Pod: no id for it, so the pod is reported as holding "
				.. "a %s", kind)
		end
	end)

	local named = fromDecks
	local oka, art = pcall(podArtwork)
	if oka and art ~= nil then
		local okw, weapons = pcall(podWeapons, art)
		if okw then
			for _, nm in ipairs(weapons or {}) do
				seen[#seen + 1] = nm
				named = named + 1
			end
		end
		local okp, pilots = pcall(portraitPilots, art)
		if okp then
			for _, nm in ipairs(pilots or {}) do
				seen[#seen + 1] = nm
				named = named + 1
			end
		end

		--[[
			2.10.98: a slot with something in it that could not be
			named is still a thing he was given, and his own words are
			that the kind is enough: "a core and a weapon, or a core
			and a pilot". So each occupied slot the naming missed is
			counted and described by what folder its picture came from.
		--]]
		local panel = podPanel()
		for _, slot in ipairs(rewardSlots()) do
			local best, bestD = nil, 70
			for _, e in ipairs(art.items) do
				local d = math.sqrt(((e.x + e.w / 2) - slot.x) ^ 2
					+ ((e.y + e.h / 2) - slot.y) ^ 2)
				if d < bestD then best, bestD = e, d end
			end
			for _, e in ipairs(art.portraits) do
				if inPanel(e, panel) ~= false then
					local d = math.sqrt(((e.x + e.w / 2) - slot.x) ^ 2
						+ ((e.y + e.h / 2) - slot.y) ^ 2)
					if d < bestD then best, bestD = e, d end
				end
			end
			if best ~= nil then
				LOGF("ITB Pod: %s at (%d,%d) holds %s", slot.key,
					slot.x, slot.y, tostring(best.path))
			else
				LOGF("ITB Pod: %s at (%d,%d) holds nothing the scanner "
					.. "caught", slot.key, slot.x, slot.y)
			end
		end

		if named < #art.items then
			local short = #art.items - named
			for _ = 1, short do seen[#seen + 1] = "a weapon" end
			LOGF("ITB Pod: %d weapon picture(s) could not be named, so they "
				.. "are reported as a weapon", short)
		end
	end

	if #seen == 0 then
		LOG("ITB Pod: the label is up but nothing new came with it")
		ITBSpeech.say("The pod is open. F8 reads the screen.", false)
		return
	end

	table.sort(seen)
	local what = table.concat(seen, ", ")
	LOGF("ITB Pod: contents read as %s", what)
	ITBSpeech.sayf("The pod held %s. Press Enter to continue.", what)
end

--[[
	Wait for the label, then read. Every 400 ms for about six seconds -
	his took a second, and a slower machine is not a reason to read the
	wrong screen. If it never comes, that is said rather than covered up
	with whatever happened to be in the cache.
--]]
function ITBPod.watchForContents()
	local waited = 0
	local function look()
		if not P.active or P.read then return end
		if contentsLabelUp() then
			P.read = true
			--[[
				2.10.98: sweep now, read in a moment.

				The contents are drawn when the door opens, not when the
				panel appears, so the hurry done at the panel has long
				expired by here - his 22:50 pod read one second after the
				door and the scanner was back to ten images a frame out
				of 653. Hurrying here puts it on ninety a frame, and 400
				ms is three times what a full sweep then takes.
			--]]
			pcall(function() if ITBUiScan then ITBUiScan.hurry() end end)
			modApi:scheduleHook(400, function()
				pcall(ITBPod.sayContents)
			end)
			return
		end
		waited = waited + 400
		if waited < 6000 then
			modApi:scheduleHook(400, function() pcall(look) end)
			return
		end
		P.read = true
		LOGF("ITB Pod: Pod_Contents never appeared in %d ms", waited)
		ITBSpeech.say("The pod is open, but the mod cannot see what was "
			.. "in it. F8 reads the screen.", false)
	end
	modApi:scheduleHook(400, function() pcall(look) end)
end

function ITBPod.install()
	modApi.events.onFrameDrawStart:subscribe(function()
		pcall(function()
			P.active = podVisible()

			--[[
				2.11.2: a copy of the decks is kept while no pod is
				open, and frozen the moment one is, so the comparison
				has something from before the draw to compare against.
				Refreshed every couple of seconds: the decks are a few
				dozen strings and this is a mission-long background job,
				not a per-frame one.
			--]]
			--[[
				2.11.3: THE BASELINE HAS TO PREDATE THE MISSION, NOT THE
				POD SCREEN.

				His 07:59 pod answered

				    nothing left the weapon or pilot decks, so the pod
				    gave neither

				and that is the comparison being too late rather than
				the decks being wrong. game.lua draws the pod's card
				when the MISSION is built -

				    pods[#pods+1] = CreateEffect(random_removal(GAME.PodDeck))

				- in getPodList, and the weapon comes out of
				PodWeaponDeck at the same moment. 2.11.2 refreshed its
				copy every two seconds throughout the mission, so by the
				time the pod screen opened the copy already had the
				weapon missing and the two lists matched.

				The copy is now only taken while the game is NOT in a
				mission - on the island map, in the hangar - so it is
				the state before the mission was built, and it stands
				until the next time he is off the board.
			--]]
			local state = nil
			pcall(function() state = modApi:getGameState() end)
			if state ~= nil and state ~= "Mission" then
				local now = os.clock()
				if (now - (P.decksAt or 0)) > 2.0 then
					P.decksAt = now
					P.decksBefore = ITBPod.deckSnapshot()
					P.decksFrom  = state
				end
			end

			if P.active and not P.wasActive then
				P.read = nil
				P.before = nil
				pcall(ITBPod.snapshot)
				pcall(function() if ITBUiScan then ITBUiScan.hurry() end end)
				modApi:scheduleHook(500, function()
					if P.active then
						ITBSpeech.say("Pod recovered. Press Enter to open the door.", false)
					end
				end)
			end

			--[[
				2.10.19: the trigger is the game's own contents label,
				not the absence of the door.

				"the door has gone" fired a second early on his pod and
				read the HUD instead - see sayContents. The door opened
				at 10:13:14 and the contents were drawn at 10:13:15.
				This also covers a door opened with the mouse rather
				than Enter, which never went through openDoor at all.
			--]]
			if P.active and not P.read and contentsLabelUp() then
				P.read = true
				pcall(ITBPod.sayContents)
			end

			P.wasActive = P.active
		end)
	end)

	sdlext.addPreKeyDownHook(function(keycode)
		if not P.active then return false end
		if keycode == SDLKeycodes.RETURN or keycode == SDLKeycodes.RETURN2 then
			pcall(ITBPod.openDoor)
			return true
		end
		return false
	end)

	LOG("ITB Pod: installed")
end

return ITBPod
