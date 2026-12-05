-- ITB Access - where to point, and why (2.13.26)
--
--[[
	ONE PLACE THAT DECIDES WHERE TO POINT.

	    "I want a general rule that works for all pilot abilities and all
	     weapons and items, because I can test each one and make a fix
	     for it, I want a general fix that allows everythign to work
	     correctly"

	Until now each screen had its own aim function, and most of them had
	only one source: a pair of numbers measured off a 1920 x 1080
	screenshot taken at 150 per cent Windows scaling. A measurement is
	right at one render size and silently wrong at every other, and
	silently wrong is the expensive kind - it cost two months on the
	display-scaling fault and four builds on the weapon power pips.

	So this module holds the chain every screen now asks, in the order of
	how much each source knows:

	    the button registry   the game's own rect, recomputed by
	                          images.lua for the window the player has
	    a Box                 the same, for the parts drawn as panels
	                          rather than pressed as buttons
	    a Location            the layout point, offset to the middle of
	                          a named Box, which covers the entries the
	                          game leaves sitting at (0,0)
	    a drawn picture       where the scanner last saw that image
	    the measurement       a screenshot of one screen at one size

	and the measurement is converted through the ANCHOR of the thing it
	was measured on, which is the second half of the general rule.

	THE ANCHORS, FROM THE GAME AND NOT FROM READING IT.

	scripts/images.lua was run at five render sizes - 1280x721, 1536x865,
	1600x900, 1920x1081 and 2560x1440 - and all 852 of its layout entries
	were classified by how they MOVED. The families that came out:

	    centred     117 entries. The distance from the centre of the
	                window does not change. Nearly everything.
	    panel        83 entries. x does not change at all, y follows the
	                centre: the mech screen, which the game pins to the
	                left at math.min(12 + (ScreenSizeX()-1024), 45).
	    combat       31 entries, plus 22 more measured from the far side
	                of the same box. UI_Box, whose origin is
	                math.max(0, ScreenSizeX()-base)/2 clamped at zero.
	    bar          the top resource bar. Its own box is declared
	                Rect2D(0,0,750,50) and the C++ side places it, so the
	                declaration could not answer and his log did: a cores
	                reading found the core icon at render (506,14) on a
	                1536 x 865 screen, which is the centre followed
	                sideways and the top edge not at all.
	    bottom        the main menu's lower stack - Mod Content, Profile,
	                Achievements, Statistics - which the loader's own
	                source pins to the bottom edge while the five rows
	                above it stay centred. 2.13.28, from his log of
	                pressing Profile and getting Mod Content.
	    right         5 entries pinned to the right edge. No stop in this
	                mod is on one; named here so that the next log that
	                misses by exactly half a screen has somewhere to look.

	At 1280 x 721 every one of these families gives the SAME number,
	because 960/1.5 = 640 = 1280/2 and 540/1.5 = 360 = 721/2. That is the
	whole reason the fault could hide: the screenshots were taken at the
	one render size where a pinned element and a centred one cannot be
	told apart.

	WHAT THIS MODULE DELIBERATELY DOES NOT DO. It does not move a stop
	that already works. A stop on a centred element with no game-side key
	resolves to exactly the number it resolved to before, at every render
	size, because the centred conversion IS ITBSpeech.shotPoint. 86 of the
	mod's 173 measured stops are of that kind and none of them change.
--]]

ITBAim = {}

local A = ITBAim

A.logged = {}

--[[
	A measured point, converted through its own anchor.

	family is one of "centre" (the default), "bar", "panel", "combat".
--]]
function A.convert(sx, sy, family)
	if family == "bar" then return ITBSpeech.barPoint(sx, sy) end
	if family == "panel" then return ITBSpeech.panelPoint(sx, sy) end
	if family == "combat" then return ITBSpeech.combatPoint(sx, sy) end
	if family == "bottom" then return ITBSpeech.bottomPoint(sx, sy) end
	return ITBSpeech.shotPoint(sx, sy)
end

-- Say a thing once per screen visit, not once per arrow key. 2.9.0 logged
-- "no usable rect" twenty times in one session, which buries everything.
local function once(key, fmt, ...)
	if key ~= nil then
		if A.logged[key] then return end
		A.logged[key] = true
	end
	LOGF(fmt, ...)
end
A.once = once

function A.forget()
	A.logged = {}
end

-- ------------------------------------------------------------- the sources

--[[ The game's own button rect. ITBUiButtons.liveByKey refuses a rect it
     cannot use - zero size, or a corner at (0,0), which is how images.lua
     writes the buttons whose position the C++ side supplies. --]]
local function fromButton(key)
	if key == nil or ITBUiButtons == nil or ITBUiButtons.liveByKey == nil then
		return nil
	end
	local ok, e = pcall(ITBUiButtons.liveByKey, key)
	if ok and type(e) == "table" and type(e.cx) == "number" then
		return e.cx, e.cy, string.format("the game's own Buttons[%s] "
			.. "(%d,%d) %dx%d", key, e.x, e.y, e.w, e.h)
	end
	return nil
end

--[[ A Box that carries its own position. w and h are read through pcall
     because some of them are methods and some are fields. --]]
local function boxRect(key)
	if key == nil then return nil end
	local boxes = rawget(_G, "Boxes")
	local b = (type(boxes) == "table") and boxes[key] or nil
	if b == nil then return nil end
	local ok, x, y, w, h = pcall(function()
		local bw = (type(b.w) == "function") and b:w() or b.w
		local bh = (type(b.h) == "function") and b:h() or b.h
		return b.x, b.y, bw, bh
	end)
	if not ok or type(x) ~= "number" or type(w) ~= "number" then return nil end
	return x, y, w, h
end
A.boxRect = boxRect

local function fromBox(key)
	local x, y, w, h = boxRect(key)
	if x == nil or w <= 0 or h <= 0 then return nil end
	if x <= 0 and y <= 0 then return nil end
	return x + w / 2, y + h / 2,
		string.format("the middle of the game's own Boxes[%s] (%d,%d) %dx%d",
			key, x, y, w, h)
end

--[[ A Location, optionally plus a second one the game places relative to
     it, offset to the middle of a named Box. No number in this route is
     the mod's: the position and the size are both the game's. --]]
local function fromLocation(it)
	local key = it.locKey
	if key == nil then return nil end
	local loc = rawget(_G, "Location")
	local base = (type(loc) == "table") and loc[key] or nil
	local ok, px, py = pcall(function() return base.x, base.y end)
	if not ok or type(px) ~= "number" or type(py) ~= "number" then return nil end
	if px <= 0 and py <= 0 then return nil end

	local dx, dy = 0, 0
	if it.locKey2 ~= nil then
		pcall(function()
			local r = loc[it.locKey2]
			dx, dy = r.x, r.y
		end)
	end
	local hw, hh = 0, 0
	if it.locBox ~= nil then
		local _, _, w, h = boxRect(it.locBox)
		if type(w) == "number" then hw, hh = w / 2, h / 2 end
	end
	local x = px + dx + hw + (it.locdx or 0)
	local y = py + dy + hh + (it.locdy or 0)
	if x >= ScreenSizeX() or y >= ScreenSizeY() then return nil end
	return x, y, string.format("the game's own Location[%s]%s%s -> (%d,%d)",
		key,
		it.locKey2 and (" + Location[" .. it.locKey2 .. "]") or "",
		it.locBox and (" + half of Boxes[" .. it.locBox .. "]") or "",
		x, y)
end

--[[ Where the scanner last saw a picture drawn. For the parts of the
     interface that are artwork and carry no rect at all - the storage
     arrows are the standing example. --]]
local function fromDrawn(path)
	if path == nil or ITBUiScan == nil or ITBUiScan.rectOf == nil then
		return nil
	end
	local ok, x, y, w, h = pcall(ITBUiScan.rectOf, path, 6)
	if not ok or type(x) ~= "number" or type(y) ~= "number" then return nil end
	return x + (w or 0) / 2, y + (h or 0) / 2,
		string.format("the drawn %s (%d,%d) %dx%d", path, x, y, w or 0, h or 0)
end

-- ------------------------------------------------------------- the chain

--[[
	Where to point for a stop. Returns x, y, and the name of the source
	that answered, so the caller can log or test it.

	A stop is a table. Any of these keys sends it to a better source than
	its measurement:

	    btnKey   a key in the game's Buttons table
	    boxKey   a key in Boxes, aimed at its middle
	    locKey   a key in Location, with locKey2, locBox, locdx, locdy
	    imgKey   part of the path of a picture the game draws
	    atBottom aim at the bottom edge of the button rather than its
	             middle, which is where this game draws a power pip

	and sx, sy are the measurement, which is always there as the floor.
	family names the anchor the measurement was taken on.
--]]
function A.resolve(it, family)
	if type(it) ~= "table" then return nil end

	local x, y, why = fromButton(it.btnKey)
	if x ~= nil then
		if it.atBottom then
			local e = select(2, pcall(ITBUiButtons.liveByKey, it.btnKey))
			if type(e) == "table" and type(e.h) == "number" then
				y = e.y + e.h
			end
		end
		return x, y, why
	end

	x, y, why = fromBox(it.boxKey)
	if x ~= nil then return x, y, why end

	x, y, why = fromLocation(it)
	if x ~= nil then return x, y, why end

	x, y, why = fromDrawn(it.imgKey)
	if x ~= nil then return x, y, why end

	x, y = A.convert(it.sx or 0, it.sy or 0, it.family or family)
	return x, y, string.format("the measured point (%d,%d) through the %s "
		.. "anchor", it.sx or 0, it.sy or 0, it.family or family or "centre")
end

--[[ The chain, with one log line per stop per visit, rounded for a click. --]]
function A.point(it, family, logKey)
	local x, y, why = A.resolve(it, family)
	if x == nil then return nil end
	x, y = math.floor(x + 0.5), math.floor(y + 0.5)
	once(logKey or it.name, "ITB Aim: %s aimed at (%d,%d) from %s",
		tostring(it.name or logKey or "a stop"), x, y, tostring(why))
	return x, y, why
end

-- ------------------------------------------------------------- the probe

--[[
	WHAT THE MOD IS STILL GUESSING, AND BY HOW MUCH.

	    "tell me where the mod is guessing untill now"

	The 2.10.84 probe answered that for the mech screen alone, by hand.
	This answers it for any screen, and it is the thing that turns the
	remaining measurement debt into a list: of the mod's 173 measured
	stops, 86 stand on elements the game places from the centre and need
	nothing, 29 stand on the mech screen's left-pinned panel, 2 on the
	combat box, and 54 have no entry in the game's layout tables at all.

	Those 54 are the ones only his screen can settle. For each stop this
	logs every source that answered, the measurement, and the distance
	between them - so a stop whose measurement agrees with the game to
	within a pixel can be moved to the game's entry with confidence, and
	a stop with no source at all is named as such rather than assumed.
--]]
function A.probe(list, family, label, aim)
	if type(list) ~= "table" then return end
	LOGF("ITB Aim: ---- %s, %d stop(s) at render %dx%d ----",
		tostring(label or "a screen"), #list, ScreenSizeX(), ScreenSizeY())

	local guessing, placed, nowhere = 0, 0, 0
	for _, it in ipairs(list) do
		if type(it) == "table" then
			--[[
				2.13.28: THE NUMBER THE SCREEN WOULD REALLY CLICK.

				His first probe log named points the mod never uses. The
				island map's three mech rows were reported through the
				centre anchor - (228,301) - while that screen aims them
				at the game's own tab rect, which his own working log puts
				at (111,316). And every one of the hangar's ten stops was
				reported as "measured (0,0) -> (128,73)", because the
				hangar does not keep measurements at all: it keeps a key
				per stop and asks pointFor. A probe that invents a point
				is worse than one that says it has none.

				So the screen's own aim is asked first, the measurement is
				next, and a stop with neither is named as such.
			--]]
			local x, y, how = nil, nil, nil
			if type(aim) == "function" then
				local ok, ax, ay = pcall(aim, it)
				if ok and type(ax) == "number" and type(ay) == "number" then
					x, y, how = ax, ay, "the screen's own aim"
				end
			end
			if x == nil and (it.sx ~= nil or it.sy ~= nil) then
				x, y = A.convert(it.sx or 0, it.sy or 0, it.family or family)
				how = string.format("measured (%d,%d) through the %s anchor",
					it.sx or 0, it.sy or 0,
					tostring(it.family or family or "centre"))
			end

			if x == nil then
				nowhere = nowhere + 1
				LOGF("ITB Aim:   %-28s has no point of its own; this screen "
					.. "places or presses it another way",
					tostring(it.name or it.key or "?"))
			else
				local sources = {}
				local function add(sx, sy, why)
					if sx == nil then return end
					sources[#sources + 1] = string.format(
						"%s -> (%d,%d), %d px away",
						why, math.floor(sx + 0.5), math.floor(sy + 0.5),
						math.floor(math.sqrt((sx - x) ^ 2
							+ (sy - y) ^ 2) + 0.5))
				end
				add(fromButton(it.btnKey))
				add(fromBox(it.boxKey))
				add(fromLocation(it))
				add(fromDrawn(it.imgKey))

				if #sources == 0 then
					guessing = guessing + 1
					LOGF("ITB Aim:   %-28s (%d,%d) from %s; NO GAME ENTRY",
						tostring(it.name or it.key or "?"),
						math.floor(x + 0.5), math.floor(y + 0.5), how)
				else
					placed = placed + 1
					LOGF("ITB Aim:   %-28s (%d,%d) from %s; %s",
						tostring(it.name or it.key or "?"),
						math.floor(x + 0.5), math.floor(y + 0.5), how,
						table.concat(sources, " | "))
				end
			end
		end
	end
	LOGF("ITB Aim: ---- %s: %d stop(s) placed by the game, %d still "
		.. "measured, %d with no point of their own ----",
		tostring(label or "a screen"), placed, guessing, nowhere)
	return placed, guessing
end

--[[
	THE SCREENS THAT CAN BE PROBED.

	Each screen that keeps a list of stops registers its own list here,
	with the anchor family its measurements were taken on. One line per
	module, additive, changing nothing about how that screen behaves: the
	registry exists so that Shift+F11 can ask every screen at once what it
	is still guessing, on HIS machine at HIS scaling, rather than on mine.
--]]
A.screens = {}

--[[
	2.13.28: a screen says whether it is up, and how it aims.

	His first probe log reported all eleven registered screens on every
	press - 1453 lines for six presses - because items() answers whether
	or not its screen is in front of the player. Worse, the numbers were
	misleading: the island map's three mech rows were reported through
	the centre anchor while the screen itself aims them with the game's
	own tab rect, so the probe named a point the mod would never click.

	    opts.active  a function answering whether this screen is up
	    opts.aim     the screen's OWN aim function, so the probe reports
	                 the number that screen would really use
--]]
function A.register(label, provider, family, opts)
	if type(provider) ~= "function" then return end
	opts = opts or {}
	A.screens[#A.screens + 1] = {
		label = label, provider = provider, family = family or "centre",
		active = opts.active, aim = opts.aim,
	}
end

--[[ Every registered screen whose list answers right now. A screen that
     is not in front of the player usually returns an empty list, so the
     report is about what is on screen without having to ask which screen
     that is. --]]
local function isUp(s)
	if type(s.active) ~= "function" then return nil end
	local ok, up = pcall(s.active)
	if not ok then return nil end
	return up and true or false
end

--[[
	The screens in front of the player, or all of them if none says it is.

	A screen that cannot tell is included rather than left out: a probe
	that quietly skips the screen he is standing on is worse than one
	that prints a little too much.
--]]
function A.reportAll()
	local wanted, anyUp = {}, false
	for _, s in ipairs(A.screens) do
		if isUp(s) == true then anyUp = true end
	end
	for _, s in ipairs(A.screens) do
		local up = isUp(s)
		if up == true or up == nil or not anyUp then
			wanted[#wanted + 1] = s
		end
	end

	LOGF("ITB Aim: ==== what the mod is still guessing, render %dx%d, "
		.. "%s ====", ScreenSizeX(), ScreenSizeY(),
		anyUp and "the screen(s) now up" or "no screen says it is up, so "
		.. "every registered one")

	local placed, guessing, screens = 0, 0, 0
	for _, s in ipairs(wanted) do
		local ok, list = pcall(s.provider)
		if ok and type(list) == "table" and #list > 0 then
			screens = screens + 1
			local p, g = A.probe(list, s.family, s.label, s.aim)
			placed = placed + (p or 0)
			guessing = guessing + (g or 0)
		end
	end
	LOGF("ITB Aim: ==== %d screen(s) answered: %d stop(s) placed by the "
		.. "game, %d still measured ====", screens, placed, guessing)
	ITBSpeech.sayf("%d stops placed by the game, %d still measured, "
		.. "across %d screens. The list is in the log.",
		placed, guessing, screens)
	return placed, guessing
end

function ITBAim.install()
	LOG("ITB Aim: installed")
end

return ITBAim
