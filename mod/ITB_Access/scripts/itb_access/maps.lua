--[[
	What the map of the islands and the map of one island have in common.

	With a controller the game moves a pointer over its maps and shows a box
	about the place under it; the A button then chooses that place. The mod
	puts the pointer on the place the player has reached in the list, so the
	box is there for everybody who looks at the screen, and Enter is the
	game's own A.

	The other half of this module are the entries that both maps end with:
	what the player owns, as shown in the bar at the top, and the three mechs.
--]]
local A = ...
local C, G = A.campaign, A.game

local M = { visit = 0, campaigns = 0, news = {} }
A.maps = M

-- ------------------------------------------------------- in front or not

--[[
	The campaign while one of its maps is in front and can be used, else nil.
	A window over the map, a battle and the flight from one map to the other
	come first.
--]]
function M.in_front()
	local map = C.map()
	if not map or map.battle or map.moving or A.scene.front or not A.scene.view("TopBar") then return nil end
	return map
end

--[[
	True while a tip comes up or goes away, which has no words in that time, and
	when one of the game's explanations is about to open over the map.
--]]
local EXPLANATION = 0xd674    -- in the campaign: one is open
function M.covered_soon()
	local map, tip = C.map(), A.scene.view("Tutorial")
	return tip ~= nil and not tip.box or map ~= nil and G.peek("b", map.campaign, EXPLANATION) == 1
end

local joined = {}

-- the parts of the map as one view: hints and loose texts
function M.view()
	if joined.raw ~= A.scene.raw then
		joined.raw = A.scene.raw
		joined.view = A.scene.together({ A.scene.outside, A.scene.view("MechBar"), A.scene.view("MapInfo") })
	end
	return joined.view
end

--[[
	What the game writes over the map for a moment, such as the warning before
	the last mission of an island. The names of the regions stand there too,
	and those are in the list, like the buttons of a finished island. "REGION
	SECURED" and "REGION LOST" say no name; the list and the news do.
--]]
local written = {}
local TOLD_ELSEWHERE = {
	"Island_Secured_Text", "Island_Unavailable_Text", "Alert_Secured", "Alert_Lost",
	"Gamepad_Spend_Reputation", "Gamepad_Claim_Reward", "Gamepad_Leave_Island",
}

function M.texts()
	if written.changed == A.scene.version then return written.lines end
	local map, names = C.map(), {}
	for _, id in ipairs(TOLD_ELSEWHERE) do names[A.game_text(id) or ""] = true end
	for _, r in ipairs(map and not map.world and C.regions(map) or { map and C.last_region(map) }) do
		names[r.name or ""] = true
	end
	local lines = {}
	for _, view in pairs({ A.scene.outside, A.scene.view("MapWarning") }) do
		for _, line in ipairs(A.scene.free_lines(view, false, names)) do lines[#lines + 1] = line end
	end
	for _, t in ipairs(A.scene.view("TopBar") and A.scene.view("TopBar").texts or {}) do
		if A.clean(t.s) == A.game_text("Alert_Cores") then lines[#lines + 1] = A.clean(t.s) end
	end
	for _, line in ipairs(M.alert_lines()) do lines[#lines + 1] = line end
	written = { changed = A.scene.version, lines = lines }
	return lines
end

function M.no_way_back()
	A.speech.answer(A.text("map_no_way_back"))
end

-- ----------------------------------------------------------- the pointer

local function reached(map, target)
	if target.island then return map.over == target.island end
	return map.hovered == target.region
end

--[[
	Points at which the pointer may find its place, the best first: where the
	name is drawn, the middle, then a net over the whole of it. Islands and
	regions have odd shapes, so the middle can lie outside.
--]]
local function points(target)
	local area = C.area(target.island or target.region)
	if not area then return {} end
	local out = {}
	for _, t in ipairs(target.name and A.scene.outside.texts or {}) do
		if A.clean(t.s) == target.name then out[#out + 1] = { x = t.ax, y = t.ay } end
	end
	local function add(across, down)
		out[#out + 1] = { x = area.x + area.w * across, y = area.y + area.h * down }
	end
	add(0.5, 0.5)
	if target.once then return out end
	for ring = 1, 4 do
		for i = -ring, ring do
			for j = -ring, ring do
				if math.max(math.abs(i), math.abs(j)) == ring then add(0.5 + i * 0.11, 0.5 + j * 0.11) end
			end
		end
	end
	return out
end

--[[
	Moves the pointer.
	target  island or region: number or object; name, if it is drawn there;
	        once is true for a place that the game does not take notice of
	done    optional, gets true when the pointer is there
--]]
function M.point_at(target, done)
	local list, tried, wait = nil, 0, 0
	A.walk.to(function()
		local map = C.map()
		if not map or reached(map, target) then return nil end
		if wait > 0 then wait = wait - 1 return false end
		-- while a tip waits for a certain step the game takes no notice of the
		-- pointer, and there is no use in trying every place
		if tried >= 3 and A.tips.standing() then return nil end
		list = list or points(target)
		tried = tried + 1
		local p = list[tried]
		if not p then return nil end
		A.native.map_pointer(p.x, p.y)
		wait = 2                             -- the game looks at it once per frame
		return false
	end, done and function()
		local map = C.map()
		done(map ~= nil and reached(map, target))
	end)
end

--[[
	The A button on a place. When the pointer does not get there, the game
	takes no choice now. That is so while one of its tips waits for something
	else, and then the tip says what.
--]]
function M.choose(target)
	M.point_at(target, function(there)
		if there then
			A.pad.press("a")
			A.screens.expect_answer(1)
		else
			A.speech.answer(A.tips.line() or A.text("not_now"))
		end
	end)
end

-- ---------------------------------------------------- what the player owns

-- what the game explains about a thing, from the texts of its boxes
local function explained(name)
	local out = { A.game_text("TipTitle_" .. name) }
	return A.lines(A.game_text("TipText_" .. name), out)
end
M.explained = explained

-- the numbers that are only drawn: the font tells them from the rest
local FONT_NUMBER, FONT_DEFENSE = 700, 702

local function drawn(view)
	local people, defense, clock = nil, nil, nil
	for _, t in ipairs(view and view.texts or {}) do
		local text = A.clean(t.s)
		if t.size == FONT_DEFENSE then defense = text
		elseif text:find("^%d+:%d+") then clock = text
		elseif t.size == FONT_NUMBER and (not people or t.x > people.x) then people = { x = t.x, text = text } end
	end
	return people and people.text, defense, clock
end

--[[
	The bar at the top as entries. The game explains each of them, and says
	something else about the grid when it is full.
--]]
function M.status(map)
	local r = C.resources(map)
	local people, defense, clock = drawn(A.scene.view("TopBar"))
	local out = {}
	local function add(name, value)
		if not value then return end
		out[#out + 1] = {
			id = "status_" .. name, group = A.text("resources"), lines = explained(name),
			text = (A.game_text("TipTitle_" .. name) or name) .. ": " .. value,
		}
	end
	add("Reputation", r.reputation)
	add("Cores", r.cores)
	add("PowerGrid", r.power and A.text("of", r.power, r.most_power))
	add("GridDefense", defense)
	add("Saved", people)
	add("TimerBattle", clock)
	return out
end

function M.status_lines(map)
	local out = {}
	for i, e in ipairs(M.status(map)) do out[i] = e.text end
	return out
end

-- ------------------------------------------------------------- the mechs

-- opens the window for the upgrades and goes on to this mech
local function open_workshop(object)
	A.walk.to(function()
		local map = C.map()
		local shown = map and C.workshop_mech(map)
		if not map or shown == object then return nil end
		return shown and "rt" or "x"
	end)
end

--[[
	Beside a mech the game writes what is still to be done for it, such as
	"POWER AVAILABLE". These are the places of the three in its panel, which
	are the same on every screen. The words begin a little to the right of the
	mech that they are about.
--]]
local MECH_PLACES = { 142, 85, 199 }
local ALERTS = { "Alert_NoWeapon", "Alert_Unused", "Alert_Pilot", "Alert_PilotCores" }
local FIRST_MECH = 3           -- the game's hotkeys 4 to 6 choose the mechs

local function alerts()
	local words, out = {}, {}
	for _, id in ipairs(ALERTS) do words[A.game_text(id) or ""] = true end
	local view = A.scene.view("MechBar")
	for _, t in ipairs(view and view.texts or {}) do
		local text, best = A.clean(t.s), nil
		for i, x in ipairs(MECH_PLACES) do
			if x <= t.ax and (not best or x > MECH_PLACES[best]) then best = i end
		end
		if words[text] and best then out[best] = text end
	end
	return out
end

function M.mechs(map)
	local out, now = {}, alerts()
	for i, mech in ipairs(C.mechs(map)) do
		local line = G.mech_line(mech)
		out[i] = {
			id = "mech" .. i, group = A.text("buffer_mechs"),
			text = now[i] and now[i] .. ": " .. line or line,
			lines = { line, mech.pilot and A.text("a_pilot", mech.pilot) or nil },
			choose = function() open_workshop(mech.object) end,
		}
		if now[i] then table.insert(out[i].lines, 1, now[i]) end
	end
	return out
end

-- The same in short: "POWER AVAILABLE: Combat Mech, Cannon Mech". Mechs of
-- the same name are told apart by the keys that choose them.
function M.alert_lines()
	local map, now, by_text, out = C.map(), alerts(), {}, {}
	local mechs, bearers = map and next(now) and C.mechs(map) or {}, {}
	for _, mech in ipairs(mechs) do bearers[mech.name] = (bearers[mech.name] or 0) + 1 end
	for i, mech in ipairs(mechs) do
		local text = now[i]
		if text then
			if not by_text[text] then
				by_text[text] = {}
				out[#out + 1] = text
			end
			table.insert(by_text[text], bearers[mech.name] > 1 and A.text("mech_on_key", mech.name, G.hotkey(FIRST_MECH + i)) or mech.name)
		end
	end
	for i, text in ipairs(out) do out[i] = text .. ": " .. table.concat(by_text[text], ", ") end
	return out
end

local told = {}

-- Those of these lines that were not said yet, or all when a map opens.
function M.new_alerts(opening)
	local out, now = {}, {}
	for _, line in ipairs(M.alert_lines()) do
		now[line] = true
		if opening or not told[line] then out[#out + 1] = line end
	end
	told = now
	return out
end

-- the first words on a map, with what is to be done for the mechs
function M.opening(lines)
	for _, line in ipairs(M.new_alerts(true)) do lines[#lines + 1] = line end
	return lines
end

-- -------------------------------------------------- what happens by itself

--[[
	Called once per frame. A visit is one stay on a map: a window opened there
	and closed again does not begin a new one, a battle does.

	A region changes its state after a battle. A player who sees the map
	notices that at once, so it is said. The news wait until the map is in
	front, and for each other.
--]]
local known, looked = {}, nil
local TOGETHER = 0.4                         -- seconds without further news

--[[
	The names of its regions tell an island from the same one in the next
	campaign, which can lie at the same place in the memory.
--]]
function M.island_key(regions)
	local names = {}
	for i, r in ipairs(regions) do names[i] = r.true_name end
	return table.concat(names, "/")
end

local function look_at_regions(map)
	if map.world or map.battle or map.moving or looked == A.scene.version then return end
	looked = A.scene.version
	local regions = C.regions(map)
	local island = M.island_key(regions)
	if known.island ~= island then
		known = { island = island }
		for _, r in ipairs(regions) do known[r.number] = r.state end
		return
	end
	for _, r in ipairs(regions) do
		if known[r.number] ~= r.state then
			known[r.number] = r.state
			M.news[#M.news + 1] = r.object
			M.news_at = A.now()
		end
	end
end

function M.tick()
	local map = C.map()
	if not map then
		-- what comes after the main menu is another campaign, or one that was loaded
		if M.place then M.place, M.campaigns = nil, M.campaigns + 1 end
		return
	end
	local place = map.campaign .. "/" .. (map.battle and "battle" or map.world and "islands" or map.island)
	if place ~= M.place then M.place, M.visit = place, M.visit + 1 end
	look_at_regions(map)
	if #M.news > 0 and A.now() - M.news_at > TOGETHER and A.screens.is("region_map") and A.screens.entered then
		local text = A.region_map.news(map, M.news)
		M.news = {}
		if text then A.speech.event(text) end
	end
end
