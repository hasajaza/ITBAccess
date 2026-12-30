--[[
	The window in which the mechs get pilots, weapons and power, as the game
	has it in memory. This module only reads and says nothing.

	The window shows one mech at a time. Its slots are a row: two weapons, the
	pilot, and behind them the storage. Power comes from the reactor of the
	mech in whole pieces, and whatever takes some keeps a row of cells, the
	first of which is 0 while it is switched off.
--]]
local A = ...
local G = A.game

local K = {}
A.workshop = K

local function peek(...) return A.native.peek(...) end

local function pointer(object, offset)
	local at = peek("u", object, offset)
	return at and at ~= 0 and at or nil
end

-- places in the window
local SLOTS, OFFERED = 0x68, 0x74                  -- rows; the second holds numbers of slots
local SHOWN, REACTOR = 0x244, 0xc48
local FOCUS, TARGET, PICKED = 0x2724, 0x2728, 0x272c
local CHOOSING = 800                               -- the focus while something is being chosen
-- in a slot
local SLOT_WEAPON, SLOT_PILOT = 0x114, 0x11c
-- numbers of slots
K.PILOT, K.STORAGE = 2, 3
-- in a mech
local MECH_TYPE, MECH_PILOT, BASE_HEALTH, BASE_MOVE = 0x94, 0x980, 0x988, 0x990
local HEALTH_CELLS, MOVE_CELLS = 0xc5c, 0xc4c
-- in a weapon
local WEAPON_COST, COST_UNKNOWN, WEAPON_CELLS = 0x15c, 0x7fffffff, 0x18c
local UPGRADES, UPGRADE_CELLS, UPGRADE_SIZE, CHEAPER = 0x184, 0x164, 0x10, 0x228
local LIMIT = 0x160
-- in a pilot
local ABILITY_COST, ABILITY_CELLS = 0x25c, 0x24c

--[[
	Where the focus of the game can be, by the number the game has for it.
	"first" and "second" are the upgrades of a weapon.
--]]
K.PLACES = {
	pilot = 0, ability = 50, learned1 = 51, learned2 = 52, health = 2, move = 3,
	weapon1 = 4, weapon2 = 5, first1 = 6, first2 = 7, second1 = 8, second2 = 9,
}

-- true when what these cells belong to is switched on
local function fed(object, offset)
	local first, last = peek("u", object, offset), peek("u", object, offset + 4)
	return first ~= nil and first ~= 0 and first ~= last and (peek("d", first, 0) or 0) ~= 0
end

--[[
	The game's own tips lead through this window the first time. While one
	waits for a certain button, the window takes no other: Y to install a
	core, then A to switch the health on. nil when everything is free.
--]]
local TIPS, STEP, STEP_FIRST = 0x1af0, 0x282c, 0x8b9e98
function K.only_button(window)
	if peek("u", window, TIPS) == peek("u", window, TIPS + 4) then return nil end
	local step = peek("d", window, STEP)
	return step == A.native.get("d", STEP_FIRST) and "y" or step == 1 and "a" or nil
end

function K.focus(window) return peek("d", window, FOCUS) or 0 end
function K.choosing(window) return K.focus(window) == CHOOSING end
function K.shown(window) return pointer(window, SHOWN) end

--[[
	A weapon of another class takes one piece of power more. Weapons without a
	class are for everybody, and so are the special ones; those of the Cyborgs
	are for Cyborgs, whose mechs are strangers to all the others.
--]]
local ANYBODY = { [""] = true, Unique = true, Death = true, Enemy = true }

local function stranger(id, class)
	local def = rawget(_G, id)
	local own = type(def) == "table" and type(def.Class) == "string" and def.Class or ""
	if class == "TechnoVek" then return own ~= "TechnoVek" end
	return not ANYBODY[own] and own ~= class
end

-- The class of a mech by its type, such as "Prime".
function K.class_of(kind)
	local def = rawget(_G, kind or "")
	return type(def) == "table" and type(def.Class) == "string" and def.Class or ""
end

--[[
	A weapon.
	  id         its name in the game without the upgrades; full, with them
	  cost       the power it takes. stranger is true when one of that is for
	             the wrong class, cyborg when the mech is a Cyborg
	  on         it has its power, or takes none
	  uses       how often in a battle, nil without a limit
	  upgrades   each { name, about, cost, on }
	class is that of the mech which carries it or would.
--]]
function K.weapon(at, class)
	local full = at and peek("s", at)
	if not full or full == "" then return nil end
	local id = G.plain_weapon(full)
	local def = rawget(_G, id)
	def = type(def) == "table" and def or {}
	local limit = peek("d", at, LIMIT) or 0
	local w = {
		object = at, id = id, full = full, name = G.weapon_name(id), upgrades = {},
		stranger = stranger(id, class), cyborg = class == "TechnoVek", uses = limit > 0 and limit or nil,
	}
	local cost = peek("d", at, WEAPON_COST)
	if not cost or cost == COST_UNKNOWN then cost = tonumber(def.PowerCost) or 0 end
	w.cost = cost + (w.stranger and 1 or 0)
	w.on = w.cost == 0 or fed(at, WEAPON_CELLS)
	local costs = type(def.UpgradeCost) == "table" and def.UpgradeCost or {}
	for i, letter in ipairs({ "A", "B" }) do
		if i <= (peek("d", at, UPGRADES) or 0) then
			w.upgrades[i] = {
				name = A.game_text(id .. "_Upgrade" .. i) or "", about = A.game_text(id .. "_" .. letter .. "_UpgradeDescription"),
				cost = math.max(0, (tonumber(costs[i]) or 0) - (peek("b", at, CHEAPER) == 1 and 1 or 0)),
				on = fed(at, UPGRADE_CELLS + (i - 1) * UPGRADE_SIZE),
			}
		end
	end
	return w
end

-- A pilot as in game.lua, with cost, the power that the ability takes, and on.
function K.pilot(at)
	if not at then return nil end
	local p = G.pilot(at)
	p.cost = math.max(0, peek("d", at, ABILITY_COST) or 0)
	p.on = p.cost == 0 or fed(at, ABILITY_CELLS)
	return p
end

--[[
	The power of the mech that is shown. free is what can still be given out,
	new what was put in on this visit and can be taken back.
	The six numbers are: free, used, and the same of what a pilot brings and
	of what is new. The reactor takes ten cores, what a pilot brings does not
	count.
--]]
local ROOM = 10
function K.reactor(window)
	local at = pointer(window, REACTOR)
	local n = {}
	for i = 0, 5 do n[i] = at and peek("d", at, i * 4) or 0 end
	return {
		free = n[0] + n[2] + n[4], all = n[0] + n[1] + n[2] + n[3] + n[4] + n[5],
		new = n[4] + n[5], full = n[0] + n[1] + n[4] + n[5] >= ROOM,
	}
end

--[[
	Something that changes with everything the player can change here, as one
	text. Power is drawn as pictures, so the texts alone do not tell.
--]]
function K.stamp(window)
	local out, at = { tostring(K.shown(window)), K.focus(window) }, pointer(window, REACTOR)
	for i = 0, 5 do out[#out + 1] = at and peek("d", at, i * 4) or 0 end
	for i = 0, 2 do
		local slot = peek("u", window, SLOTS, i * 4)
		out[#out + 1] = slot and (peek("u", slot, SLOT_WEAPON) or 0) + (peek("u", slot, SLOT_PILOT) or 0) or 0
	end
	return table.concat(out, " ")
end

--[[
	The mech that is shown: object, number (0 to 2), class, base_health and
	base_move, health_on and move_on for the two upgrades of the mech itself.
--]]
function K.mech(window)
	local at = K.shown(window)
	if not at then return nil end
	local m = {
		object = at, class = K.class_of(peek("s", at, MECH_TYPE)), base_health = peek("d", at, BASE_HEALTH) or 0, base_move = peek("d", at, BASE_MOVE) or 0,
		health_on = fed(at, HEALTH_CELLS), move_on = fed(at, MOVE_CELLS), pilot = pointer(at, MECH_PILOT),
	}
	return m
end

--[[
	Everything of the mech that is switched on, as a list of { id, name } in
	which each id also is a key. mech is the mech it belongs to.
--]]
function K.powered(window)
	local mech = K.mech(window)
	local out = { mech = mech and mech.object }
	if not mech then return out end
	local function add(id, name, thing)
		if thing and thing.on and thing.cost > 0 then
			out[#out + 1] = { id = id, name = name }
			out[id] = true
		end
	end
	local p = K.pilot(mech.pilot)
	add("ability", p and p.ability and p.ability.name, p)
	add("health", A.game_text("TipTitle_Health"), { on = mech.health_on, cost = 1 })
	add("move", A.game_text("TipTitle_Move"), { on = mech.move_on, cost = 1 })
	local slots = K.slots(window, mech.class)
	for i = 0, 1 do
		local w = slots[i] and slots[i].weapon
		if w then
			add("weapon" .. i + 1, w.name, w)
			add("first" .. i + 1, w.upgrades[1] and w.upgrades[1].name, w.upgrades[1])
			add("second" .. i + 1, w.upgrades[2] and w.upgrades[2].name, w.upgrades[2])
		end
	end
	return out
end

-- What is in a slot, by its number: a weapon, a pilot, or nil for an empty one.
local function content(slot, class)
	local weapon, pilot = pointer(slot, SLOT_WEAPON), pointer(slot, SLOT_PILOT)
	if weapon then return { weapon = K.weapon(weapon, class) } end
	if pilot then return { pilot = K.pilot(pilot) } end
	return nil
end

-- All slots by their numbers, from 0 on.
function K.slots(window, class)
	local out = { count = 0 }
	for i, at in ipairs(G.vector(window, SLOTS, 4, 200)) do
		out[i - 1] = content(pointer(at, 0) or 0, class)
		out.count = i
	end
	return out
end

--[[
	What the game offers while something is being chosen: target is the slot
	it is for, picked the place of the focus in the list, from 0 on, and the
	list itself numbers of slots. The slot itself comes first when there is
	something in it that can be taken out.
--]]
function K.offered(window)
	local out = { target = peek("d", window, TARGET) or 0, picked = peek("d", window, PICKED) or 0 }
	for i, at in ipairs(G.vector(window, OFFERED, 4, 200)) do out[i] = peek("d", at, 0) end
	return out
end

-- ------------------------------------------------ the ways of the focus

--[[
	The focus of the game goes from place to place by its own rules. ways
	returns where each of the four directions leads from here, so that the
	shortest way to a place can be found.
--]]
local function ways(at, there)
	local by_pilot = at == 0 or at >= 50
	local top = there(50) and 50 or 51
	local out = {}
	if by_pilot then
		out.right = 4
		if at >= 51 then out.left = at - 1 end
		out.up = at == top and 0 or at > top and at - 1 or nil
		out.down = at == 0 and top or at > 0 and at < 52 and at + 1 or nil
	else
		if at % 2 == 0 then out.right = at + 1 end
		out.left = (at == 2 or at > 3 and at % 2 == 0) and 0 or at - 1
		out.up = at > 3 and at - 2 or nil
		out.down = at + 2
	end
	for way, to in pairs(out) do
		if not there(to) then out[way] = nil end
	end
	return out
end

-- the first press on the way to a place, nil when the focus is there or
-- cannot get there
function K.way_to(window, wanted)
	local from = K.focus(window)
	if from == wanted then return nil end
	local mech = K.mech(window)
	local slots = mech and K.slots(window, mech.class) or {}
	local pilot = mech and K.pilot(mech.pilot)
	local function there(place)
		if place == 50 then return pilot ~= nil and pilot.ability ~= nil end
		if place == 51 or place == 52 then return pilot ~= nil end
		if place >= 6 and place <= 9 then
			local slot = slots[place % 2]
			return slot ~= nil and slot.weapon ~= nil and slot.weapon.upgrades[math.floor(place / 2) - 2] ~= nil
		end
		return place >= 0 and place <= 5
	end
	local first, queue = { [from] = "" }, { from }
	for _, at in ipairs(queue) do
		for way, to in pairs(ways(at, there)) do
			if not first[to] then
				first[to] = at == from and way or first[at]
				if to == wanted then return first[to] end
				queue[#queue + 1] = to
			end
		end
	end
	return nil
end
