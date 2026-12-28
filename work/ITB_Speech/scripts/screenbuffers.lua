-- ITB Access - review buffers on every other screen (2.17.0)
--
--     "now introduce this to all screens"
--
-- The island map, the mech screen and the fight have buffers of their own,
-- made for them. This file is one rule for all the rest, so a screen does
-- not need code of its own to be reviewed, and a screen nobody has written
-- a module for can be reviewed too:
--
--     Item       what was said about the thing you are on, one sentence to
--                a line. On a panel with nothing to move through it is
--                called Message, and holds what the panel said.
--     Weapon     when that names one weapon: what it does, from the game
--     Mechs      where a squad or a mech is being chosen: each mech
--     List       everything the arrows can reach here, without moving
--     Squad      your three mechs, on the screens between missions
--     Resources  reputation, cores, power
--     Screen     every line of text the game is drawing
--
-- A buffer with nothing in it on this screen is left out.
--
--     Page Down / Up         next / previous line
--     Ctrl + Right / Left    next / previous buffer
--
-- Two exceptions, because what works stays. In Options, Page Down and Up
-- move a slider while you stand on one; Ctrl with them reads there. And on
-- a panel with no list, End and Home change buffer as well, as they do in
-- the fight the panel usually interrupts.
--
-- READING IS ALL IT DOES: no hover, no click, no capture, no save re-read.
-- The Item lines are therefore not worked out a second time. They are the
-- words the mod has just spoken, kept.

ITBScreenBuffers = { reading = false }

local SB = ITBScreenBuffers

local function mod(name)
	local m = rawget(_G, name)
	return type(m) == "table" and m or nil
end

local function text(id)
	if type(id) ~= "string" or id == "" then return nil end
	if ITBScreenText == nil or ITBScreenText.raw == nil then return nil end
	local ok, t = pcall(ITBScreenText.raw, id)
	if ok and type(t) == "string" and t ~= "" and t ~= id then
		return (t:gsub("[\r\n]+", " "))
	end
	return nil
end

-- ------------------------------------------------------------ the screens
--
-- In the order they lie on top of one another: the first that is up is the
-- one being looked at. "panel" means there is nothing to move through.
-- Each screen's own file gives its list, in ITBx.review:
--     items()        what the arrows walk
--     words(it, i)   one of them, in words
--     mechs(it, i)   the mech types to describe, where that applies

local SCREENS = {
	{ mod = "ITBLoaderUi",       name = "mod loader window",
	  up = function(m) return m.isOpen ~= nil and m.isOpen() end },
	{ mod = "ITBDialog",         name = "dialog", panel = true,
	  up = function(m) return m.isOpen ~= nil and m.isOpen() end },
	{ mod = "ITBTutorialPrompt", name = "tutorial prompt" },
	{ mod = "ITBTips",           name = "tip", panel = true },
	{ mod = "ITBNewProfile",     name = "new profile" },
	{ mod = "ITBLanguage",       name = "language" },
	{ mod = "ITBHotkeyScreen",   name = "hotkeys" },
	{ mod = "ITBOptions",        name = "options" },
	{ mod = "ITBProfiles",       name = "profiles" },
	{ mod = "ITBModContent",     name = "mod content" },
	{ mod = "ITBAchievements",   name = "achievements" },
	{ mod = "ITBPauseMenu",      name = "pause menu" },
	{ mod = "ITBPromotion",      name = "pilot news", panel = true },
	{ mod = "ITBIslandUnlock",   name = "island unlocked", panel = true },
	{ mod = "ITBMissionEnd",     name = "mission results", panel = true },
	{ mod = "ITBPod",            name = "pod", panel = true },
	{ mod = "ITBReward",         name = "reward", run = true },
	{ mod = "ITBGameOver",       name = "game over" },
	{ mod = "ITBTestMech",       name = "test mech", panel = true },
	{ mod = "ITBStore",          name = "shop", run = true },
	{ mod = "ITBCeo",            name = "head office", panel = true, run = true },
	{ mod = "ITBDifficulty",     name = "difficulty" },
	{ mod = "ITBPilotSelect",    name = "pilot window" },
	{ mod = "ITBCustomize",      name = "custom squad" },
	{ mod = "ITBSquadSelect",    name = "squad window" },
	{ mod = "ITBHangar",         name = "hangar" },
	{ mod = "ITBWorldMap",       name = "world map", run = true },
	{ mod = "ITBMainMenu",       name = "main menu" },
}

-- A screen with no module, and anything the mod has never heard of.
local OTHER   = { mod = "", name = "screen", panel = true }
-- In a mission with nothing of the above up: the board, or such a panel.
local MISSION = { mod = "", name = "panel", panel = true, mission = true }

local function active(name)
	local m = mod(name)
	return m ~= nil and m.active == true
end

local function inMission()
	local ok, v = pcall(function()
		return ITBBoard ~= nil and ITBBoard.inMission() end)
	return ok and v == true
end

--[[
	Which screen is up, or nil when the keys are somebody else's. The two
	screens with buffers of their own come right after the loader's window,
	so nothing here can take a key they had before this file existed.
--]]
local function current()
	for i, s in ipairs(SCREENS) do
		local m = mod(s.mod)
		if m ~= nil then
			local up
			if s.up ~= nil then
				local ok, v = pcall(s.up, m)
				up = ok and v == true
			else up = m.active == true end
			if up then return s end
		end
		if i == 1 and (active("ITBMechScreen") or active("ITBIslandMap")) then
			return nil
		end
	end
	return inMission() and MISSION or OTHER
end

local function focusOf(s)
	local m = mod(s.mod)
	return m ~= nil and tonumber(m.focus) or 0
end

local function reviewOf(s)
	local m = mod(s.mod)
	return m ~= nil and type(m.review) == "table" and m.review or nil
end

local function itemsOf(s)
	local r = reviewOf(s)
	if r == nil or type(r.items) ~= "function" then return {} end
	local ok, list = pcall(r.items)
	return ok and type(list) == "table" and list or {}
end

-- ------------------------------------------------- what has just been said
--
-- ITBSpeech.say hands every line here. `cut` is where the focused thing's
-- own lines begin. The arrow that moves the focus also speaks the new item,
-- so the place to cut is the count as it stood when that key arrived.

local KEEP  = 80
local lines = {}       -- { n = running number, at = clock, text = ... }
local total = 0
local cut, atKey, atEnter = 0, 0, 0
local muteUntil = -1
local at = { screen = false, focus = 0 }
local visit, sets = 0, {}
local entered = false

-- Has Enter been pressed on this screen since it opened?
function SB.entered() return entered end

function SB.heard(what)
	if SB.reading or os.clock() < muteUntil then return end
	total = total + 1
	lines[#lines + 1] = { n = total, at = os.clock(), text = tostring(what) }
	if #lines > KEEP then table.remove(lines, 1) end
end

-- Has the screen or the focus changed since this was last asked?
local function check()
	local s = current()
	if s ~= at.screen then
		at.screen, at.focus = s, s and focusOf(s) or 0
		visit = visit + 1
		-- A panel can speak in the very frame it opens, just before this.
		cut = total
		for i = #lines, 1, -1 do
			if lines[i].at < os.clock() - 0.25 then break end
			cut = lines[i].n - 1
		end
		atEnter, entered = cut, false
		if s ~= nil then sets[s] = nil end
		return s
	end
	local f = s and focusOf(s) or 0
	if f ~= at.focus then
		at.focus = f
		visit = visit + 1
		cut = atKey
	end
	return s
end

--[[
	One sentence to a line. A full stop ends a sentence when a space and a
	capital follow it, and not after an initial ("R.S.T."), nor after the
	place in the list ("8 of 24. Titan Fist" is one line).
--]]
local function sentences(t, out)
	t = t:gsub("%s*[\r\n]+%s*", " ")
	local from, i = 1, 1
	while true do
		local a, b, mark = t:find("([%.!%?])%s+", i)
		if a == nil then break end
		local part, nxt = t:sub(from, a), t:byte(b + 1)
		local starts = nxt ~= nil and (nxt >= 128
			or t:sub(b + 1, b + 1):find("^[%u%d\"'%+%(]") ~= nil)
		local number = part:find("^%d+%.$") or part:find("^%d+ of %d+%.$")
		local initial = mark == "." and (part:find("%f[%w]%u%.$") ~= nil)
		if starts and not number and not initial then
			out[#out + 1] = part
			from = b + 1
		end
		i = b + 1
	end
	out[#out + 1] = t:sub(from)
	return out
end
SB.sentencesForTest = function(t) return sentences(t, {}) end

local function tidy(line)
	return (line:gsub("^%s+", ""):gsub("%s+$", ""):gsub("%.+$", ""))
end

local function heardLines()
	local out, seen = {}, {}
	for _, l in ipairs(lines) do
		if l.n > cut then
			for _, part in ipairs(sentences(l.text, {})) do
				part = tidy(part)
				if part ~= "" and not seen[part] then
					seen[part] = true
					out[#out + 1] = part
				end
			end
		end
	end
	return out
end

-- --------------------------------------------------------------- weapons

local weaponNames = nil

--[[ Weapon name -> id, from the game's own list. Two weapons under one
     name name neither. --]]
local function weaponByName(name)
	if weaponNames == nil then
		local ok, list = pcall(function() return getWeaponList() end)
		if not ok or type(list) ~= "table" then return nil end
		local map = {}
		for _, id in ipairs(list) do
			local n = text(tostring(id) .. "_Name")
			if n ~= nil and map[n] == nil then map[n] = id
			elseif n ~= nil and map[n] ~= id then map[n] = false end
		end
		weaponNames = map
	end
	return weaponNames[name] or nil
end

--[[
	The one weapon this item is about, or nil. A name counts only when it
	stands by itself between commas or as a line, so a description that
	mentions a weapon does not count. Failing that, the weapon whose name
	the game is drawing this moment - which is what a pod or a tooltip
	does - and only when it is drawing exactly one.
--]]
local function weaponHere(s)
	local found, many = nil, false
	local function add(id)
		if id == nil then return end
		if found ~= nil and found ~= id then many = true end
		found = id
	end
	for _, line in ipairs(heardLines()) do
		line = line:gsub("^%d+ of %d+%. ", ""):gsub("^%d+%. ", "")
		for piece in (line .. ", "):gmatch("(.-),%s") do
			add(weaponByName(tidy(piece)))
		end
	end
	if found ~= nil then return (not many) and found or nil end
	-- The shop draws every weapon it has, and may name one from elsewhere.
	if not (s.panel or s.mod == "ITBReward") or ITBScreenText == nil then
		return nil
	end
	for _, e in pairs(ITBScreenText.prev or {}) do
		local id = type(e) == "table" and type(e.id) == "string"
			and e.id:match("^(.+)_Name$") or nil
		if id ~= nil and type(e.text) == "string"
			and weaponByName((e.text:gsub("[\r\n]+", " "))) ~= nil then
			add(id)
		end
	end
	return (not many) and found or nil
end

local function weaponWords(id)
	local w = mod("ITBWeapons")
	if w == nil or w.weaponLines == nil then return nil end
	local ok, out, ups = pcall(w.weaponLines, id)
	if not ok or type(out) ~= "table" then return nil end
	if w.powerCostOf ~= nil then
		local okc, cost = pcall(w.powerCostOf, id)
		if okc and tonumber(cost) ~= nil then
			out[#out + 1] = (cost == 0) and "Needs no power"
				or string.format("Needs %d point%s of power", cost,
					(cost == 1) and "" or "s")
		end
	end
	for n, line in ipairs(ups or {}) do
		out[#out + 1] = string.format("Upgrade %d. %s", n, line)
	end
	return out
end

-- ----------------------------------------------------- mechs to choose from

local function mechsHere(s, it, i)
	local r = reviewOf(s)
	if r == nil or type(r.mechs) ~= "function" then return {} end
	local ok, ids = pcall(r.mechs, it, i)
	return ok and type(ids) == "table" and ids or {}
end

local function mechTypeLines(ids)
	local out = {}
	for _, id in ipairs(ids) do
		local def = rawget(_G, tostring(id))
		local bits = { text(id) or tostring(id) }
		if type(def) == "table" then
			if type(def.Class) == "string" and def.Class ~= "" then
				bits[#bits + 1] = tidy(text("Skill_Class" .. def.Class) or def.Class)
			end
			if tonumber(def.Health) then bits[#bits + 1] = def.Health .. " health" end
			if tonumber(def.MoveSpeed) then bits[#bits + 1] = def.MoveSpeed .. " move" end
			if def.Flying == true then bits[#bits + 1] = "flying" end
		end
		out[#out + 1] = table.concat(bits, ", ")
		for _, w in ipairs(type(def) == "table" and type(def.SkillList) == "table"
			and def.SkillList or {}) do
			local wl = weaponWords(w)
			if wl ~= nil then out[#out + 1] = table.concat(wl, ". ") end
		end
	end
	return out
end

-- ------------------------------------------------------- the run's figures

local function saved()
	local sd = rawget(_G, "SquadData")
	local st = mod("ITBStats")
	if type(sd) ~= "table" or st == nil or st.saveHasSquad == nil then return nil end
	local ok, has = pcall(st.saveHasSquad)
	return ok and has == true and sd or nil
end

local function squadLines()
	local out, sd = {}, saved()
	if sd == nil or ITBStats.mechWords == nil then return out end
	for i = 0, 2 do
		local ok, w = pcall(ITBStats.mechWords, sd["pawn" .. i], i + 1)
		if ok and type(w) == "string" then out[#out + 1] = w end
	end
	return out
end

--[[
	Reputation and cores are pictures on the top bar. The live figure is the
	one read off it and spoken on this screen since the last Enter; anything
	older may have been spent. Otherwise the saved one, called what it is.
--]]
local function spokenFigure(pattern)
	local n = nil
	for _, l in ipairs(lines) do
		if l.n > atEnter then n = tonumber(l.text:match(pattern)) or n end
	end
	return n
end

local function resourceLines(s)
	local out, sd = {}, saved()
	local function row(live, field, one, many)
		local n = live or (sd ~= nil and tonumber(sd[field])) or nil
		if n == nil then
			out[#out + 1] = string.upper(many:sub(1, 1)) .. many:sub(2)
				.. " not known"
		else
			out[#out + 1] = string.format("%d %s, %s", n,
				(n == 1) and one or many, live
					and "as last read from the top bar"
					or "from the saved squad, which can be behind")
		end
	end
	-- The shop reads it again after every purchase, and keeps it.
	local rep = s.mod == "ITBStore" and tonumber(ITBStore.repLatest)
		or spokenFigure("^(%d+) reputation$")
	row(rep, "money", "reputation", "reputation")
	row(spokenFigure("^(%d+) reactor cores?$"), "cores", "reactor core",
		"reactor cores")
	local ok, v = pcall(function() return Game:GetPower():GetValue() end)
	if ok and type(v) == "number" then out[#out + 1] = v .. " power" end
	return out
end

-- ------------------------------------------------------------- the screen

local function screenLines()
	local b = mod("ITBScreenBrowse")
	if b == nil or b.collect == nil then return {} end
	local ok, list = pcall(b.collect)
	if not ok or type(list) ~= "table" then return {} end
	local out, last, behind = {}, nil, false
	for _, e in ipairs(list) do
		local t = tidy(tostring(e.text))
		if t ~= "" and t ~= last then
			last = t
			if e.background and not behind then
				behind = true
				t = "Behind this. " .. t
			end
			out[#out + 1] = t
		end
	end
	return out
end

-- When the text on the screen changes, what was read from it is out of date.
local function stamp()
	local ids = {}
	for id, e in pairs(ITBScreenText ~= nil and ITBScreenText.prev or {}) do
		ids[#ids + 1] = tostring(id) .. "=" .. tostring(type(e) == "table" and e.text)
	end
	table.sort(ids)
	return total .. ";" .. visit .. ";" .. table.concat(ids, "\1")
end

-- --------------------------------------------------------------- the keys

local function ctrlDown()
	local ok, v = pcall(function() return sdlext.isCtrlDown() end)
	return ok and v == true
end

-- Landing mechs, moving one or aiming: the page keys step the legal tiles.
local function busy()
	local on = false
	pcall(function() on = ITBDeploy ~= nil and ITBDeploy.ready() and true or false end)
	if on then return true end
	pcall(function() on = ITBWeapons ~= nil and ITBWeapons.isActive() and true or false end)
	return on
end

local function mapFor(s)
	return function(keycode)
		local K = SDLKeycodes
		if keycode == K.PAGEDOWN or keycode == K.PAGEUP then
			if not ctrlDown() then
				local r = reviewOf(s)
				if r ~= nil and r.ownsPageKeys ~= nil and r.ownsPageKeys() then
					return nil
				end
				if inMission() and busy() then return nil end
			end
		elseif keycode == K.END or keycode == K.HOME then
			if not s.panel then return nil end
			if keycode == K.END then return nil, 1, "End" end
			return nil, -1, "Home"
		end
		return ITBBuffers.usualKeys(s.name, keycode)
	end
end

local function setFor(s)
	if sets[s] ~= nil then return sets[s] end
	local set = ITBBuffers.new(s.name)
	set.map, set.stamp = mapFor(s), stamp

	set:add({ key = "item", label = s.panel and "Message" or "Item",
		bound = true, build = function() return heardLines() end,
		enabled = function() return #heardLines() > 0 end })
	set:add({ key = "weapon", label = "Weapon", bound = true,
		build = function(c) return weaponWords(c.weapon) end,
		enabled = function(c) return c.weapon ~= nil end })
	set:add({ key = "mechs", label = "Mechs", bound = true,
		build = function(c) return mechTypeLines(c.mechs) end,
		enabled = function(c) return #c.mechs > 0 end })

	local r = reviewOf(s)
	for _, x in ipairs(r ~= nil and r.extra or {}) do
		set:add({ key = x.key, label = x.label, bound = x.bound,
			build = function(c) return x.build(c.it, c.i) end,
			enabled = function(c)
				local ok, got = pcall(x.build, c.it, c.i)
				return ok and type(got) == "table" and #got > 0
			end })
	end

	if r ~= nil and r.words ~= nil then
		set:add({ key = "list", label = r.listLabel or "List",
			build = function(c)
				local out = {}
				for i, it in ipairs(c.items) do
					local ok, w = pcall(r.words, it, i)
					if ok and type(w) == "string" then out[#out + 1] = w end
				end
				return out
			end,
			enabled = function(c) return #c.items > 0 end })
	end
	if s.run then
		set:add({ key = "squad", label = "Squad, as saved", build = squadLines,
			enabled = function() return #squadLines() > 0 end })
		set:add({ key = "resources", label = "Resources",
			build = function() return resourceLines(s) end })
	end
	set:add({ key = "screen", label = "Screen", build = screenLines,
		empty = "Screen. Nothing is written on it." })
	sets[s] = set
	return set
end

-- init.lua gives the test it already uses for "a panel covers the board".
SB.overlay = nil

local function reviewable(s)
	if s == nil then return false end
	if inMission() then
		-- With the board in front, these keys are boardbuffers.lua's.
		local ok, over = pcall(function() return SB.overlay() end)
		if not ok or over ~= true then return false end
	end
	-- Typing a name, or waiting for the key to bind: every key is wanted.
	if s.mod == "ITBNewProfile" and ITBNewProfile.typing then return false end
	if s.mod == "ITBHotkeyScreen" and ITBHotkeyScreen.waiting ~= nil then
		return false
	end
	return true
end

local WANTS = {}
for _, k in ipairs({ "PAGEUP", "PAGEDOWN", "HOME", "END", "ARROW_UP",
                     "ARROW_DOWN", "ARROW_LEFT", "ARROW_RIGHT" }) do
	WANTS[#WANTS + 1] = k
end

--[[
	Every key passes through here, first of all the mod's handlers, and is
	only taken when it reads something. It has to be first: the screens take
	an arrow without asking whether Ctrl is down.
--]]
function SB.key(keycode)
	if ITBBuffers == nil or ITBBuffers.usualKeys == nil then return false end
	local K = SDLKeycodes
	if keycode == K.CTRL_LEFT or keycode == K.CTRL_RIGHT then
		ITBBuffers.key(ITBBuffers.none, keycode)
		return false
	end
	if keycode == K.SHIFT_LEFT or keycode == K.SHIFT_RIGHT
		or keycode == K.ALT_LEFT or keycode == K.ALT_RIGHT then return false end

	local s = check()
	local wanted = false
	for _, name in ipairs(WANTS) do
		if keycode == K[name] then wanted = true break end
	end

	if wanted and reviewable(s) then
		SB.reading = true
		local ok, took = pcall(ITBBuffers.key, setFor(s), keycode, function()
			local f = focusOf(s)
			local list = itemsOf(s)
			local it = list[f]
			local ctx = { items = list, it = it, i = f,
				weapon = weaponHere(s), mechs = mechsHere(s, it, f) }
			-- Standing on something, its first line has just been said.
			return visit, "item", ctx, s.panel or f == 0
		end)
		SB.reading = false
		if not ok then
			LOGF("ITB ScreenBuffers: %s failed: %s", s.name, tostring(took))
		elseif took then
			ITBSpeech.lastKeyAt = os.clock()
			return true
		end
	end

	-- Not ours, so the screen or the game answers it.
	atKey = total
	if keycode == K.RETURN or keycode == K.RETURN2 then
		atEnter, entered = total, true
	end
	-- A function key reads something of its own, not this item.
	muteUntil = -1
	for i = 1, 12 do
		if keycode == K["F" .. i] then muteUntil = os.clock() + 3 end
	end
	return false
end

function SB.install()
	modApi.events.onFrameDrawStart:subscribe(function() pcall(check) end)
	LOG("ITB ScreenBuffers: installed")
end

return ITBScreenBuffers
