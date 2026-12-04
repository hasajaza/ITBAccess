-- ITB Access - interface scanner (0.56.0)
--
-- Until now every button position was measured by hand from a screenshot,
-- which meant a round trip for each new screen. It was never necessary.
--
-- The mod loader can ask the game where any image it draws currently is:
--   surface = sdlext.getSurface{ path = "img/ui/pod.png" }
--   surface:wasDrawn()      -- on screen this frame?
--   surface.x, surface.y    -- exactly where
-- The loader itself uses this to tell the main menu from the hangar
-- (modui/root.lua 241) and to find tooltip boxes (getShadowSurfaceRect).
--
-- And modApi.resource:inner_paths() lists every file inside the game's
-- resource archive, so the interface artwork can be enumerated on the
-- player's own machine rather than guessed from pictures.
--
-- Timing matters: the mod loader destroys modApi.resource as soon as mods
-- are INITIALISED, before they are loaded (modapi/ftldat.lua finalize,
-- called at mod_loader.lua 171). Asking for the list during loading found
-- nothing, which is what happened in the 0.50.0 session. The list is now
-- taken during initialisation and kept in a global, so it survives the
-- mod reload that happens when a game starts.
--
-- This module is the discovery step: it loads the interface images a few
-- at a time, then reports which are drawn and where. What it finds turns
-- into a list of real buttons that can be arrowed through and pressed.
--
-- 0.52.0: tracking only img/ui found nothing drawn, so every path is now
-- listed and counted by folder.
--
-- 0.53.0: still nothing, for a different reason. wasDrawn() is a per-frame
-- flag, and the mod loader only ever reads it inside its drawing hook
-- (modui/root.lua 241). Reading it from a key press, after the frame had
-- finished, always found it clear. The images are now sampled while the
-- game is drawing, in slices so the frame is not held up, and F10 reports
-- what was seen over the last moment.

ITBUiScan = {
	paths    = nil,    -- every interface image in the archive
	surfaces = {},     -- path -> surface, built gradually
	built    = 0,      -- how many have been loaded so far
	ready    = false,
}

local U = ITBUiScan

-- Loading every image at once would stall the game, so a few are added
-- each frame until the list is done.
local PER_FRAME = 12
--[[
	The scanner used to examine 90 images EVERY frame, for the whole
	session, which is most of a board's worth of work sixty times a second
	and showed up as speech lagging behind the arrow keys (1.12.0
	session). It now samples slowly in the background and only speeds up
	for a few seconds after a report is asked for, which is the only time
	fresh positions matter.
--]]
local CHECKED_IDLE = 10         -- images examined per frame, normally
local CHECKED_BUSY = 90         -- and for a moment after F10
local BUSY_FOR     = 4          -- seconds counted as busy
local MAX_IMAGES = 900

-- Folders worth tracking. Board and unit artwork is deliberately left out:
-- it is huge and the board is already read from the game's data.
local WANTED = {
	"^img/ui/", "^img/hangar/", "^img/strategy/", "^img/buttons?/",
	"^img/main_menus/", "^img/menus?/", "^img/title/", "^img/tutorial/",
	"^img/numbers/", "button",
	--[[
		2.10.21: pilot portraits, because on one screen a portrait IS
		the information.

		    "again in this time pod I received 2 items but the mod only
		     read the core"

		and his sighted reading of that screen:

		    A detailed close-up illustration of a helmet or headgear ...
		    Below that, an item labelled "Reactor Core"

		The pod drew a pilot and a core. game.lua's PodCards has exactly
		that card - { pilot = "random", cores = 1 } - and his log shows
		the mod reading the half of it that is written in words:

		    10:55:35  ITB Pod: contents read as Reactor Core
		    10:55:36  burst: Reactor Core | Pod Contents: | CONTINUE

		The pilot has no text at all. It is a picture, and every pilot's
		picture is named after them: animations.lua draws
		"portraits/pilots/Pilot_Original_glare.png", so the folder is the
		mapping from portrait to pilot id to name.

		Only the pilots subfolder is added, not all 141 portraits - CEOs
		and vek portraits say nothing this mod needs, and the scanner
		holds a surface per tracked image.
	--]]
	"^img/portraits/pilots/",
	--[[
		2.10.24: weapon icons, for the same reason as the portraits -
		on the shop screen the picture IS whether the slot holds
		anything.

		    "after undo what I did in the shop the 3 weapons I baught
		     didn't go back in the shop instead empty places"

		The shop's "empty" was inferred from the game saying nothing
		when the slot was hovered, and silence has more than one cause.
		A weapon that is really there draws its own picture, and every
		weapon names it: weapons_science.lua carries
		Icon = "weapons/science_repulse.png", so the folder is the
		mapping from picture to weapon id to name, exactly as the
		portraits folder is for pilots.

		131 files, on top of the 516 already tracked. The sweep is ten
		images a frame, so a full pass goes from about a second to
		about 1.1, and anything that needs an answer now calls hurry().
	--]]
	"^img/weapons/",
	--[[
		2.11.1: AND THE OTHER WEAPON FOLDER, WHICH IS WHERE HIS POD'S
		WEAPON WAS HIDING.

		His 23:20 pod held a weapon and a core - his own description of
		the screen - and the mod listed every image it had inside the
		pod's panel:

		    island1x_0.png | islands/island_0_1.png | waterbg.png |
		    ui/combat/pod_back.png | ui/combat/pod_base.png |
		    ui/combat/pod_door.png | ui/combat/pod_door_OL.png |
		    ui/combat/pod_door_selected.png | ui/pod.png |
		    ui/pod_off.png | ui/power.png | ui/star.png |
		    ui/star_strat.png

		Fourteen images, and not one from img/weapons/. The scanner
		cannot miss an image that is drawn for as long as that panel is
		up - it had been hurried and given 400 ms, which is three full
		sweeps - so the weapon's picture is not one of the 653 it
		tracks.

		There is exactly one other place a weapon's artwork lives, and
		this module's own startup line names a file in it:

		    img/advanced/weapons/Science_TelePush.png

		"^img/weapons/" does not match that, because it is under
		img/advanced. Matching "weapons/" anywhere in the path picks up
		both folders and nothing else - no other folder in the archive
		is called weapons.
	--]]
	"weapons/",
	--[[
		2.10.74: the teleport pads, for the same reason as the weapon
		icons - on his board the picture IS the information.

		    "the mode wit hctrl+f told me it can't pair each 2"

		2.10.73 asked this scanner where img/combat/tele_A.png was
		drawn and got nothing, four times over:

		    teleport pad(s): D6 letter unknown, G5 letter unknown,
		                     B4 letter unknown, E2 letter unknown

		Not because the image is never drawn - his board has four of
		them on it - but because nothing here was ever tracking it.
		WANTED has no img/combat entry, so no surface was made and
		wasDrawn could never be true. I went looking for the position
		of a picture this module had been told not to watch.

		Only the two pad images, not the folder: img/combat holds 615
		of them and the scanner keeps a surface per tracked image.
	--]]
	"^img/combat/tele_",
	--[[
		2.10.74 tracked only the two pad images and his 13:03 log came
		back with one letter out of four:

		    4 teleport pad(s): D6 B, G5 letter unknown,
		                       B4 letter unknown, E2 letter unknown

		tele_B.png was caught and tele_A.png never was. His own pairing
		says E2 and G5 are a pair, so with D6 reading B the other two
		must be A - the image exists and is on the board. Two things
		could hide it, and both are cheap to remove: the sampler might
		never have looked at it in the window (see watched, below),
		or the colour might live in the small icon rather than the pad
		art. The icons are four more surfaces, which is nothing.
	--]]
	"^img/combat/icons/icon_tele_",
}

local function wanted(path)
	for _, pattern in ipairs(WANTED) do
		if path:find(pattern) then return true end
	end
	return false
end

--[[
	Take the list while the archive is still open. Called from the mod's
	init phase, and kept in a global so a mod reload does not lose it.
--]]
function ITBUiScan.capturePaths()
	if rawget(_G, "ITB_UI_PATHS") ~= nil then return end

	local ok, err = pcall(function()
		local out, folders = {}, {}
		for _, p in ipairs(modApi.resource:inner_paths()) do
			if type(p) == "string" and p:match("%.png$") and not p:find("easyEdit") then
				out[#out + 1] = p
				-- Count by folder, so the log shows where the art lives.
				local folder = p:match("^([^/]+/[^/]+)/") or p:match("^([^/]+)/") or "(root)"
				folders[folder] = (folders[folder] or 0) + 1
			end
		end
		table.sort(out)
		_G.ITB_UI_PATHS = out

		local counts = {}
		for folder, n in pairs(folders) do counts[#counts + 1] = { folder = folder, n = n } end
		table.sort(counts, function(a, b) return a.n > b.n end)
		local shown = {}
		for i = 1, math.min(#counts, 25) do
			shown[#shown + 1] = counts[i].folder .. "=" .. counts[i].n
		end
		LOGF("ITB UiScan: image folders: %s", table.concat(shown, " "))
	end)

	--[[
		2.10.36: WHAT THE ATTACK ORDER IS MADE OF.

		    "in the upper right screen there is attack order can you
		     find a way to let the mod read the order because it's
		     important for strategy"

		He is right that it matters, and the mod has said twice that it
		cannot be read. That was a conclusion about the Lua tables and
		memedit's pawn API - board.lua: "memedit's pawn API has no
		getter for it either (GetQueuedTarget, GetUndoLoc,
		GetWeaponLimitedUses and the rest - nothing about order)" -
		which is true and does not settle the question, because the
		order is also DRAWN. images.lua has the button:

		    Buttons["combat_order"] = Button("ui/combat/attackorder", ...)

		and the badges over each Vek carry a number. If those numbers
		are sprites with names, the scanner can say which number is
		drawn where, and a position on screen is a tile.

		So before anything is built: the names. This lists every image
		in the archive whose path mentions a number or an order, once,
		at startup. It needs nothing drawn and nothing pressed - the
		whole archive is already in hand here - and it is the
		difference between knowing and another guess.
	--]]
	pcall(function()
		local paths = rawget(_G, "ITB_UI_PATHS")
		if type(paths) ~= "table" then return end
		local hits = {}
		for _, p in ipairs(paths) do
			local l = p:lower()
			if l:find("number") or l:find("order") or l:find("/digit")
				or l:find("attackorder") then
				hits[#hits + 1] = p
			end
		end
		LOGF("ITB UiScan: %d image name(s) mentioning a number or an "
			.. "order: %s", #hits,
			(#hits > 0) and table.concat(hits, " "):sub(1, 1200) or "none")

		--[[
			2.10.72: and whatever the game calls its teleport art.

			    "the telports are 2 blue and 2 red but the mod doesn't
			     mention that"

			Two independent descriptions of his screenshot agree:
			"Two blue diamond-shaped platforms" and "Two red
			diamond-shaped target markers". So the colour is drawn,
			and the pairing he wants is right there on screen.

			Nothing the BOARD offers knows about it. His 12:0x log:

			    every tile with a custom image or terrain icon:
			    none at all

			on a board with four pads. No custom tile, no terrain
			icon, and all three teleport getters absent.

			This archive is the one place left that might name them -
			2713 image names, read from the game's own files - and it
			costs one line to ask. If the colours are separate images
			the next log says so; if nothing matches, the board draws
			these without a named sprite and the colour has to come
			off the pixels instead.
		--]]
		local tele = {}
		for _, path in ipairs(_G.ITB_UI_PATHS or {}) do
			local l = path:lower()
			if l:find("tele") or l:find("warp") or l:find("portal") then
				tele[#tele + 1] = path
			end
		end
		LOGF("ITB UiScan: %d image name(s) mentioning a teleport: %s",
			#tele,
			(#tele > 0) and table.concat(tele, " "):sub(1, 1200) or "none")
	end)

	if ok and type(rawget(_G, "ITB_UI_PATHS")) == "table" then
		LOGF("ITB UiScan: captured %d image names", #_G.ITB_UI_PATHS)
	else
		LOGF("ITB UiScan: could not list the archive: %s", tostring(err))
	end
end

local function collectPaths()
	local captured = rawget(_G, "ITB_UI_PATHS")
	if type(captured) == "table" and #captured > 0 then
		local out = {}
		for _, p in ipairs(captured) do
			if wanted(p) then
				out[#out + 1] = p
				if #out >= MAX_IMAGES then break end
			end
		end
		LOGF("ITB UiScan: %d of %d images match the interface folders",
			#out, #captured)
		return out
	end

	-- Still try directly, in case this runs while the archive is open.
	local out = {}
	local ok = pcall(function()
		for _, p in ipairs(modApi.resource:inner_paths()) do
			if type(p) == "string"
				and p:match("^img/ui/.*%.png$")
				and not p:find("easyEdit") then
				out[#out + 1] = p
				if #out >= MAX_IMAGES then return end
			end
		end
	end)
	if not ok then return nil end
	table.sort(out)
	return out
end

local function buildSome()
	if U.paths == nil then
		U.paths = collectPaths()
		if U.paths == nil then
			LOG("ITB UiScan: the resource archive could not be listed")
			U.ready = true
			return
		end
		LOGF("ITB UiScan: %d interface images to track", #U.paths)
	end

	local stop = math.min(U.built + PER_FRAME, #U.paths)
	for i = U.built + 1, stop do
		local path = U.paths[i]
		pcall(function()
			U.surfaces[path] = sdlext.getSurface({ path = path })
		end)
	end
	U.built = stop

	if U.built >= #U.paths and not U.ready then
		U.ready = true
		LOGF("ITB UiScan: ready, %d images loaded", U.built)
	end
end

--[[
	Sample a slice of the images while the game is drawing.

	wasDrawn() is only true during the frame the image was drawn, so this
	has to run from a draw hook. Checking every image each frame would be
	wasteful, so a slice is taken each time and what is found is remembered
	with the moment it was seen.
--]]
U.seen = {}      -- path -> { x, y, w, h, at }
U.cursor = 0

--[[
	2.10.73: EVERY PLACE A WATCHED IMAGE IS DRAWN, NOT JUST THE LAST.

	U.seen holds one position per path because the engine reuses one
	surface per image: draw it twice and srf.x afterwards is wherever
	it landed last. That is why this scanner can say WHERE a coin icon
	is and never HOW MANY there are.

	His teleporter board has four pads drawn from two images -

	    img/combat/tele_A.png
	    img/combat/tele_B.png

	- so one position each is exactly half of what the pairing needs.
	But the surface is sampled on many frames, and which of the two
	draws is caught depends on where in the frame the sample lands. So
	for a short watch list every DISTINCT position is kept, and a few
	seconds of sampling may turn up both.

	It may also not. If only one position per image ever appears, the
	engine is drawing them in a fixed order and this cannot answer the
	question - which the log will say plainly rather than leaving the
	pairing to be guessed.
--]]
U.watch = {}     -- path -> true
U.allSeen = {}   -- path -> list of { x, y, w, h, at }

function ITBUiScan.watchAll(paths)
	U.watch, U.allSeen = {}, {}
	local missing = {}
	for _, p in ipairs(paths or {}) do
		U.watch[p] = true
		--[[
			2.10.74: and say so at once when a watched image is not
			one this module tracks. "letter unknown" four times over
			read like the pads being unreadable; it was this.
		--]]
		if U.surfaces == nil or U.surfaces[p] == nil then
			missing[#missing + 1] = p
		end
	end
	if #missing > 0 then
		LOGF("ITB UiScan: asked to watch %d image(s) that are not tracked, "
			.. "so they can never be found: %s", #missing,
			table.concat(missing, " "))
	end
end

local function noteAll(path, x, y, w, h, at)
	if not U.watch[path] then return end
	local list = U.allSeen[path]
	if list == nil then list = {} U.allSeen[path] = list end
	for _, e in ipairs(list) do
		if math.abs(e.x - x) < 4 and math.abs(e.y - y) < 4 then
			e.at = at
			return
		end
	end
	list[#list + 1] = { x = x, y = y, w = w or 0, h = h or 0, at = at }
end

--[[
	2.13.15: WATCHING AN IMAGE THIS MODULE DOES NOT TRACK.

	Unit artwork is left out of the tracked set on purpose - there are
	hundreds of sprites and the board is read from the game's data
	instead. But the hangar draws one mech sprite in the Time Traveler's
	box, and which sprite it is is the only thing on that screen that
	says which mech the pilot will fly.

	So a handful of them can be loaded on demand and watched like any
	other. Sixty-odd surfaces, built once, against the 698 already there.

	2.13.16: ADDED TO THE WATCH LIST, NOT PUT IN PLACE OF IT.

	This called watchAll, which empties U.watch first. Two screens keep
	a watch list of their own - the board watches the teleport pads and
	the difficulty window watches its toggles - and clearing it from
	the hangar would take their images away from them. Nothing here
	removes another screen's watch any more; a screen that is done with
	its own images calls unwatch for them.
--]]
function ITBUiScan.watchExtra(paths)
	if U.surfaces == nil then U.surfaces = {} end
	local built, added = 0, 0
	for _, path in ipairs(paths or {}) do
		if U.surfaces[path] == nil then
			local ok = pcall(function()
				U.surfaces[path] = sdlext.getSurface({ path = path })
			end)
			if ok and U.surfaces[path] ~= nil then built = built + 1 end
		end
		if U.surfaces[path] ~= nil and not U.watch[path] then
			U.watch[path] = true
			added = added + 1
		end
	end
	if built > 0 or added > 0 then
		LOGF("ITB UiScan: built %d surface(s) outside the tracked set, "
			.. "now watching %d more", built, added)
	end
end

--[[ Stop watching those images, without touching anyone else's. A watch
     list costs a wasDrawn call per image per frame, so a screen that has
     left the screen gives its images back. --]]
function ITBUiScan.unwatch(paths)
	local gone = 0
	for _, path in ipairs(paths or {}) do
		if U.watch[path] then
			U.watch[path] = nil
			U.allSeen[path] = nil
			gone = gone + 1
		end
	end
	if gone > 0 then
		LOGF("ITB UiScan: stopped watching %d image(s)", gone)
	end
end

function ITBUiScan.positionsOf(path)
	return U.allSeen[path] or {}
end

local function sample()
	if not U.ready or U.paths == nil or #U.paths == 0 then return end

	local now = os.clock()

	--[[
		2.10.75: A WATCHED IMAGE IS CHECKED EVERY FRAME, NOT IN TURN.

		The budgeted sweep below looks at a slice of the 649 tracked
		images each frame and comes round to any one of them every
		seventh frame or so. wasDrawn() is only true DURING the frame
		an image was drawn, so a slice that arrives on the wrong frame
		sees nothing and the image looks absent.

		That is a reasonable trade for 649 images and a bad one for
		the two or six on a watch list. His 13:03 log had tele_B found
		and tele_A not, from the same board, in the same second - the
		kind of result that is timing rather than truth. Checking the
		watch list every frame removes the question entirely: if the
		image is drawn at all, it is seen.
	--]]
	for path in pairs(U.watch) do
		local srf = U.surfaces[path]
		if srf then
			local ok, was = pcall(function() return srf:wasDrawn() end)
			if ok and was then
				local okr, x, y, w, h = pcall(function()
					return srf.x, srf.y, srf:w(), srf:h()
				end)
				if okr and type(x) == "number" then
					U.seen[path] = { x = x, y = y, w = w or 0, h = h or 0,
						at = now }
					noteAll(path, x, y, w, h, now)
				end
			end
		end
	end
	local budget = CHECKED_IDLE
	if U.wantedAt and (now - U.wantedAt) < BUSY_FOR then budget = CHECKED_BUSY end

	for i = 1, budget do
		U.cursor = U.cursor + 1
		if U.cursor > #U.paths then U.cursor = 1 end

		local path = U.paths[U.cursor]
		local srf = U.surfaces[path]
		if srf then
			local ok, was = pcall(function() return srf:wasDrawn() end)
			if ok and was then
				local okr, x, y, w, h = pcall(function()
					return srf.x, srf.y, srf:w(), srf:h()
				end)
				if okr and type(x) == "number" then
					U.seen[path] = { x = x, y = y, w = w or 0, h = h or 0, at = now }
					noteAll(path, x, y, w, h, now)
				end
			end
		end
	end
end

--[[
	Everything seen drawn in the last few seconds, as { path, x, y, w, h }.
--]]
--[[
	Scan at full speed for the next few seconds, without saying anything.

	1.55.0. The scanner normally examines ten images a frame to stay out
	of the way, which is far too slow to catch a panel that is only on
	screen while the mouse rests on a region. Anything that needs an
	accurate picture of what is drawn RIGHT NOW asks for the hurry first.
--]]
function ITBUiScan.hurry()
	U.wantedAt = os.clock()
end

function ITBUiScan.drawn(maxAge)
	maxAge = maxAge or 3
	local now = os.clock()
	local found = {}

	for path, e in pairs(U.seen) do
		if (now - e.at) <= maxAge then
			found[#found + 1] = { path = path, x = e.x, y = e.y, w = e.w, h = e.h }
		end
	end

	table.sort(found, function(a, b)
		if a.y ~= b.y then return a.y < b.y end
		return a.x < b.x
	end)
	return found
end

--[[
	Report what is on screen into the log, with the text the game drew at
	the same moment, so artwork can be matched to what it says.
--]]
function ITBUiScan.report()
	U.wantedAt = os.clock()
	if not U.ready then
		ITBSpeech.sayf("Still loading the interface images, %d of %d.",
			U.built, U.paths and #U.paths or 0)
		return
	end

	local found = ITBUiScan.drawn(3)
	LOGF("ITB UiScan: ---- %d images drawn, screen %dx%d ----",
		#found, ScreenSizeX(), ScreenSizeY())
	for _, e in ipairs(found) do
		LOGF("ITB UiScan: %s at (%d,%d) size %dx%d, centre (%d,%d)",
			e.path, e.x, e.y, e.w, e.h,
			e.x + math.floor(e.w / 2), e.y + math.floor(e.h / 2))
	end

	-- What the screen says right now, to pair with the artwork.
	if ITBScreenText and ITBScreenText.prev then
		local words = {}
		for id, entry in pairs(ITBScreenText.prev) do
			if type(entry.text) == "string" and entry.text ~= "" then
				words[#words + 1] = id .. "=" .. entry.text
			end
		end
		table.sort(words)
		LOGF("ITB UiScan: text on screen: %s", table.concat(words, " | "))
	end
	LOG("ITB UiScan: ---- end ----")

	if #found == 0 then
		-- Nothing drawn means the wrong folders are being tracked, so show
		-- a sample of what IS tracked to narrow it down.
		local examples = {}
		for i = 1, math.min(#(U.paths or {}), 12) do examples[#examples + 1] = U.paths[i] end
		local sample = examples
		LOGF("ITB UiScan: nothing drawn. Tracking %d images, for example: %s",
			U.built, table.concat(sample, " "))
	end

	ITBSpeech.sayf("%d interface images on screen, written to the log.", #found)
end

--[[
	Where a piece of artwork was last seen drawn, by name.

	pattern is matched against the image's path, so "minimap_outline" finds
	img/strategy/minimap_outline.png. Returns x, y, w, h in the game's own
	coordinates, or nil if it has not been drawn recently.
--]]
function ITBUiScan.rectOf(pattern, maxAge)
	maxAge = maxAge or 3
	local now = os.clock()
	for path, e in pairs(U.seen) do
		if path:find(pattern) and (now - e.at) <= maxAge then
			return e.x, e.y, e.w, e.h
		end
	end
	return nil
end

--[[
	Every image drawn recently whose path matches a pattern.

	Useful for anything whose state is a picture rather than a word: a
	ticked box and an empty one are different images, so asking which one
	is on screen answers "is it on or off" without reading pixels.
--]]
function ITBUiScan.drawnMatching(pattern, maxAge)
	maxAge = maxAge or 3
	local now = os.clock()
	local found = {}

	for path, e in pairs(U.seen) do
		if path:find(pattern) and (now - e.at) <= maxAge then
			found[#found + 1] = path
		end
	end

	table.sort(found)
	return found
end

--[[
	Images drawn near a point, nearest first.

	When something's state is a picture whose name is unknown, asking what
	is drawn WHERE it sits finds it without knowing anything about naming:
	the tutorial tips box matched neither "check" nor "box" in the 1.23.0
	session, so patterns were the wrong approach.
--]]
function ITBUiScan.drawnNear(x, y, radius, maxAge)
	radius = radius or 40
	maxAge = maxAge or 3
	local now = os.clock()
	local found = {}

	for path, e in pairs(U.seen) do
		if (now - e.at) <= maxAge then
			local cx = e.x + (e.w or 0) / 2
			local cy = e.y + (e.h or 0) / 2
			local dx, dy = cx - x, cy - y
			local dist = math.sqrt(dx * dx + dy * dy)
			if dist <= radius then
				found[#found + 1] = { path = path, dist = dist, x = e.x, y = e.y,
					w = e.w, h = e.h }
			end
		end
	end

	table.sort(found, function(a, b) return a.dist < b.dist end)
	return found
end

--[[
	2.13.16: EVERY REMEMBERED POSITION OF A WATCHED IMAGE, NOT THE LAST.

	U.seen holds one position per image - wherever it was drawn most
	recently. That is enough for an image that appears once, and wrong
	for one the screen draws twice: the hangar draws a mech sprite on
	the platform AND, for one of the three, in the Time Traveler's box.
	Whichever of the two the engine draws second is the one U.seen
	keeps, so asking about the box can miss a picture that is in it.

	U.allSeen already keeps every distinct position of a watched image,
	for exactly this kind of question. This reads that instead.
--]]
function ITBUiScan.everyDrawnNear(x, y, radius, maxAge)
	radius = radius or 40
	maxAge = maxAge or 3
	local now = os.clock()
	local found = {}

	for path, list in pairs(U.allSeen) do
		for _, e in ipairs(list) do
			if (now - e.at) <= maxAge then
				local cx = e.x + (e.w or 0) / 2
				local cy = e.y + (e.h or 0) / 2
				local dx, dy = cx - x, cy - y
				local dist = math.sqrt(dx * dx + dy * dy)
				if dist <= radius then
					--[[ age matters to the caller here: a picture that
					     has just been swapped leaves the old one in this
					     list until it ages out, so whoever asks needs to
					     know which answer is the fresher. --]]
					found[#found + 1] = { path = path, dist = dist,
						x = e.x, y = e.y, w = e.w, h = e.h,
						age = now - e.at }
				end
			end
		end
	end

	table.sort(found, function(a, b) return a.dist < b.dist end)
	return found
end

function ITBUiScan.install()
	modApi.events.onFrameDrawStart:subscribe(function()
		if not U.ready then
			pcall(buildSome)
		else
			pcall(sample)
		end
	end)

	LOG("ITB UiScan: installed")
end

return ITBUiScan
