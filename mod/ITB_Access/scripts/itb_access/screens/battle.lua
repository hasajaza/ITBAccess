--[[
	The battle: the cursor on the board, the chosen mech and its weapon, and
	what the keys do. The keys themselves are in battlekeys.lua.

	The cursor is the game's own. The mod puts it on a tile, and the game shows
	and works out everything for that tile as it would for a player with a
	controller. Choosing, moving and firing are presses of the game's own
	button. The mod only looks first whether the press would do something, for
	the game lets go of the mech when a tile is chosen that is no target.

	Every message here comes from comparing what is chosen now with what was
	chosen before. So it does not matter whether a key of the mod, a key of the
	game or a mouse has changed it.
--]]
local A = ...
local G, B, T, W, H, S, R = A.game, A.board, A.tiles, A.tell, A.threats, A.aim, A.narrator

local F = { jumps = {} }
A.battle = F

local STEADY = 2             -- frames without a change, until something is said
local LONGEST = 0.6          -- seconds to wait for the game to work out a shot
local SHOT_DONE = 0.8        -- how long the board is at rest before a shot counts as one without effect

local here = { x = 4, y = 4 } -- the tile the player is on
local last = nil             -- what was chosen when something was said last
local answer = nil           -- a key that still has to be answered
local waiting, waiting_at, steady = nil, 0, 0
local introduced = nil       -- the battle that has been introduced
local opened_whole = false   -- the last opening of the screen was its whole introduction

-- ------------------------------------------------------- where we are

-- The game takes the cursor only while the player can do something, and not
-- before a tip is closed.
local function has_cursor(battle)
	return (battle.phase == B.DEPLOYMENT or battle.phase == B.TURN and battle.may_act) and not A.tips.holds_pointer()
end

--[[
	While the Vek have their turn the game has no cursor, and the player can go
	on looking around. When it is their turn again, the game puts its cursor
	back to where it was before. So it is sent after the player then.
--]]
local had_cursor, sent_in = false, nil

local function send_cursor(battle, x, y)
	here.x, here.y = x, y
	if has_cursor(battle) then
		A.native.tile_cursor(x, y)
		sent_in = A.native.frame()
	end
end

local function cursor(battle)
	local has = has_cursor(battle) and B.inside(battle.cursor_x, battle.cursor_y)
	if has and not had_cursor then
		send_cursor(battle, here.x, here.y)
	elseif has and sent_in ~= A.native.frame() then
		here.x, here.y = battle.cursor_x, battle.cursor_y
	end
	had_cursor = has
	return here.x, here.y
end
F.cursor = cursor

local function is_own(unit)
	return unit ~= nil and unit.team == B.PLAYER and not unit.neutral
end

-- the living unit on a tile
local function living(battle, x, y)
	for _, u in ipairs(B.units_on(battle, x, y)) do
		if u.health > 0 then return u end
	end
	return nil
end
F.living = living

-- The mech that is being placed at the moment, nil when all are.
local function placing(battle)
	if battle.phase ~= B.DEPLOYMENT or battle.placing < 0 or battle.placing > 2 then return nil end
	return B.unit_by_id(battle, battle.placing)
end
F.placing = placing

local function in_zone(battle, x, y)
	for _, p in ipairs(battle.zone) do
		if p.x == x and p.y == y then return true end
	end
	return false
end

-- ------------------------------------------------------------- the tile

-- What the Vek would attack if the chosen mech went to this tile, nil when
-- nothing would change. brief is for the arrow keys, see R.would.
function F.would_text(battle, x, y, brief)
	local aim = S.current(battle)
	return aim and aim.moving and aim.own and S.is_target(aim, x, y) and R.would(battle, brief) or nil
end

-- The tile as the arrow keys say it, with the move or the shot that is chosen.
-- brief leaves out what the tile before was told with as well.
function F.tile_text(battle, x, y, brief)
	if battle.phase == B.DEPLOYMENT then
		return W.tile(battle, x, y, placing(battle) and in_zone(battle, x, y) and A.text("drop_zone") or nil)
	end
	local aim = S.current(battle)
	if not aim then return W.tile(battle, x, y) end
	-- a tip holds the pointer: the game has not worked out a shot at this tile
	if not aim.moving and A.tips.holds_pointer() and S.is_target(aim, x, y) and not S.works_on(aim, x, y) then
		return W.tile(battle, x, y, A.text("a_target"))
	end
	local word, effect = S.words(battle, aim, x, y)
	if effect and not word then return T.name(x, y) .. ": " .. effect end
	local text = W.tile(battle, x, y, word)
	if effect then return text .. "; " .. effect end
	local would = F.would_text(battle, x, y, brief)
	return would and A.join { text, would } or text
end

--[[
	Puts the cursor on a tile. What is said is the tile, once the game has
	worked out what the chosen weapon would do there. before is said in front
	of it.
--]]
function F.go(x, y, before)
	local battle = B.now()
	if not battle then return end
	answer = { before = before, tile = true, at = A.now(), x = x, y = y }
	if has_cursor(battle) then A.native.tile_cursor(x, y) else here.x, here.y = x, y end
end

local EDGE = { up = 3, right = 0, down = 1, left = 2 }

function F.step(dx, dy, count, side)
	local battle = B.now()
	if not battle then return end
	local x, y = cursor(battle)
	local to_x = math.max(0, math.min(B.SIDE - 1, x + dx * count))
	local to_y = math.max(0, math.min(B.SIDE - 1, y + dy * count))
	if to_x == x and to_y == y then
		A.speech.answer(A.text("edge", T.name(x, y)))
		return
	end
	F.go(to_x, to_y)
end

local function answer_lines(lines)
	A.speech.answer(#lines > 0 and A.join(lines) or A.text("nothing_here"))
end
F.answer = answer_lines

--[[
	Goes to the next of several places. Whoever has looked elsewhere in the
	meantime goes on with the one after the last. The attacks are told in their
	order, so they begin with the first. nothing is what is said when there are
	none: the name of a text, or a function that returns it.
--]]
function F.jump(id, places, nothing)
	local battle = B.now()
	if not battle then return end
	if #places == 0 then
		A.speech.answer(A.join { type(nothing) == "function" and nothing(battle) or A.text(nothing or "nothing_found") })
		return
	end
	local x, y = cursor(battle)
	local at = nil
	for i, p in ipairs(places) do
		if p.x == x and p.y == y then at = i end
	end
	if id == "attacked" and not F.jumps[id] then at = 0 end
	at = (at or F.jumps[id] or 0) % #places + 1
	F.jumps[id] = at
	local before = A.config.positions and #places > 1 and A.text("position", at, #places) or nil
	F.go(places[at].x, places[at].y, before)
end

-- The tiles that can be chosen now: to place a mech, to walk to, to fire at.
function F.choices(battle)
	if placing(battle) then return battle.zone end
	local aim = S.current(battle)
	return aim and S.targets(aim) or nil
end

-- One of them after the other, round and round.
function F.next_choice(step)
	local battle = B.now()
	local list = battle and F.choices(battle)
	if not list then A.review.line(step) return end
	if #list == 0 then
		local aim = S.current(battle)
		A.speech.answer(A.text(aim and aim.moving and "reach_none" or "targets_none"))
		return
	end
	local x, y = cursor(battle)
	local at = nil
	for i, p in ipairs(list) do
		if p.x == x and p.y == y then at = i end
	end
	if at then at = (at - 1 + step) % #list + 1 else at = step > 0 and 1 or #list end
	F.go(list[at].x, list[at].y, A.config.positions and A.text("position", at, #list) or nil)
end

-- --------------------------------------------------- pressing buttons

--[[
	Things that take several steps, such as putting a weapon away and then
	walking. ready says when the next step may come.
--]]
local steps = {}
function F.after(ready, run)
	steps[#steps + 1] = { ready = ready, run = run, at = A.now() }
end

-- As long as something still goes on, the game takes no key and no button. A
-- tip that is still to come would be closed by A before anybody has seen it.
local function press(button)
	if button == "a" and A.tips.to_come() then A.speech.answer(A.text("tip_follows")) return end
	answer = { at = A.now(), press = button, answers = A.speech.answers, early = R.busy() }
	A.pad.press(button)
end
F.press = press

-- True when the player can give orders; says so when not.
function F.may_act(battle)
	if battle and battle.phase == B.TURN and battle.may_act then return true end
	A.speech.answer(A.text(battle and battle.phase == B.DEPLOYMENT and "still_deploying" or "not_your_turn"))
	return false
end

local function selected_already(battle, unit)
	local ready = W.readiness(battle, unit)
	return A.join { A.text("selected_already", W.name(unit)) .. (ready and ", " .. ready or "") }
end

-- Why a unit cannot do something, in one sentence.
function F.why_not(unit, moving)
	local name, has = W.name(unit), W.states(unit)
	if not unit.powered then return A.text("why_no_power", name) end
	if moving then
		if unit.frozen then return A.text("why_frozen", name) end
		if unit.webbed then return A.text("why_webbed", name) end
		if not unit.active then return A.text("why_done", name) end
		return A.text("why_moved", name)
	end
	if not unit.active then return A.text("why_done", name) end
	if has.smoke or has.electric_smoke then return A.text("why_smoke", name) end
	if has.water or has.acid_water or has.lava then return A.text("why_water", name) end
	return A.text("cannot_act", name)
end

-- how many mechs still have to be placed
local function to_place(battle)
	local n = 0
	for _, u in ipairs(battle.units) do
		if u.mech and (u.id == battle.placing or not B.inside(u.x, u.y)) then n = n + 1 end
	end
	return n
end

local function deployment_words(battle)
	local mech = placing(battle)
	if not mech then return A.text("deploy_done", G.hotkey(22)) end
	return A.text("deploying", W.unplaced(battle, mech)) .. ", " .. W.count("deploy_left", to_place(battle))
end

-- Enter while mechs are placed.
local function place_mech(battle, x, y)
	local mech = placing(battle)
	if mech then
		if not in_zone(battle, x, y) then A.speech.answer(A.text("cannot_place", T.name(x, y))) return end
		press("a")
		return
	end
	local there = living(battle, x, y)
	if there and there.mech then press("a") return end
	A.speech.answer(deployment_words(battle))
end

-- Enter: what a click on the tile would do.
function F.enter()
	local battle = B.now()
	if not battle then return end
	local x, y = cursor(battle)
	if battle.phase == B.DEPLOYMENT then place_mech(battle, x, y) return end
	if not F.may_act(battle) then return end
	local aim, there = S.current(battle), living(battle, x, y)
	if aim and aim.own then
		if S.is_target(aim, x, y) then press("a") return end
		if there and there ~= aim.unit and is_own(there) then press("a") return end
		if aim.moving then
			A.speech.answer(A.text(there == aim.unit and "stands_here" or "cannot_reach", there == aim.unit and W.name(there) or T.name(x, y)))
		else
			A.speech.answer(A.text("cannot_target", T.name(x, y)))
		end
		return
	end
	if not there then A.speech.answer(A.text("no_unit_here")) return end
	if there == battle.selected then
		A.speech.answer(selected_already(battle, there))
		return
	end
	press("a")
end

-- ------------------------------------------------------- the mech test

--[[
	A mech can be tried out from the window with its upgrades. That is a
	battle of its own without turns: the mech can always act again, the Vek
	never do. The game has only a button to leave it, none of its keys.
--]]
function F.testing()
	local battle = B.now()
	return battle ~= nil and battle.test
end

function F.end_test()
	A.pad.press("y")
end

function F.how_to_end()
	return A.text("test_ends", A.actions.key_name("battle_end_test"))
end

-- K: put the weapon away, or let go of the unit.
function F.cancel()
	local battle = B.now()
	if not battle then return end
	if battle.phase ~= B.DEPLOYMENT and not F.may_act(battle) then return end
	-- in the test the mech always stays chosen
	if battle.test and not (battle.selected and battle.selected.armed > 0) then F.end_test() return end
	if not battle.selected then A.speech.answer(A.text("nothing_selected")) return end
	press("b")
end

--[[
	The unit that the keys for weapons and for walking are about: the chosen
	one, else one of the player's under the cursor, which is chosen first.
	run gets the unit when it is chosen.
--]]
local function with_unit(run)
	local battle = B.now()
	if not battle or not F.may_act(battle) then return end
	if is_own(battle.selected) then run(battle, battle.selected) return end
	local x, y = cursor(battle)
	local there = living(battle, x, y)
	if not is_own(there) then
		A.speech.answer(A.text("none_selected", G.mech_keys()))
		return
	end
	local id = there.id
	A.pad.press("a")
	F.after(function(now) return now.selected and now.selected.id == id end,
		function(now) run(now, now.selected) end)
end

local WEAPON_BUTTON = { "rt", "rb" }

-- W: the next weapon of the unit.
function F.next_weapon()
	with_unit(function(battle, unit)
		local _, acts = W.abilities(unit)
		if not acts then A.speech.answer(F.why_not(unit, false)) return end
		local row, off = W.weapon_row(unit)
		local usable, at, others = {}, 0, {}
		for number, w in ipairs(row) do
			if w.empty then
				others[#others + 1] = w.name .. ", " .. A.text("unit_uses_none")
			elseif WEAPON_BUTTON[number] and not w.passive then
				usable[#usable + 1] = number
				if w.index == unit.armed then at = #usable end
			end
		end
		for _, w in ipairs(off) do others[#others + 1] = A.text("weapon_unpowered", w.name) end
		if #usable == 0 then
			A.speech.answer(A.join({ A.text("no_weapons", W.name(unit)), A.join(others) }))
			return
		end
		if at > 0 and #usable == 1 then
			-- the button of a weapon that is out already would fire it
			A.speech.answer(A.join({ S.title(S.current(battle)), A.text("only_weapon"), A.join(others) }))
			return
		end
		press(WEAPON_BUTTON[usable[at % #usable + 1]])
	end)
end

-- V: back to walking, with the weapon put away.
function F.walk_again(done)
	with_unit(function(battle, unit)
		local moves = W.abilities(unit)
		if not moves then A.speech.answer(F.why_not(unit, true)) return end
		if unit.armed == 0 then
			if done then done(battle) return end
			A.speech.answer(A.join({ W.name(unit), S.title(S.current(battle)) }))
			return
		end
		if not done then press("b") return end
		A.pad.press("b")
		local id = unit.id
		F.after(function(now) return now.selected and now.selected.id == id and now.selected.armed == 0 end, done)
	end)
end

-- P: walk to the tile under the cursor, whatever is chosen.
function F.walk_here()
	F.walk_again(function(battle)
		local x, y = cursor(battle)
		local aim = S.current(battle)
		local here = aim and aim.unit.x == x and aim.unit.y == y
		if aim and S.is_target(aim, x, y) then press("a")
		elseif here then A.speech.answer(A.text("stands_here", W.name(aim.unit)))
		else A.speech.answer(A.text("cannot_reach", T.name(x, y))) end
	end)
end

-- Y: fire at the tile under the cursor.
function F.fire_here()
	local battle = B.now()
	if not battle or not F.may_act(battle) then return end
	local aim = S.current(battle)
	if not aim or aim.moving or not aim.own then
		A.speech.answer(A.text("no_weapon", A.actions.key_name("battle_weapon")))
		return
	end
	F.enter()
end

-- Alt+P: give orders to the unit on this tile, whatever it is.
function F.take_unit()
	local battle = B.now()
	if not battle or not F.may_act(battle) then return end
	local x, y = cursor(battle)
	local there = living(battle, x, y)
	if not there then A.speech.answer(A.text("no_unit_here")) return end
	if there == battle.selected then
		A.speech.answer(selected_already(battle, there))
		return
	end
	-- while a weapon is out the button would fire it at the unit
	if S.current(battle) then
		A.pad.press("b")
		F.after(function(now) return not S.current(now) or S.current(now).moving end, function(now)
			if now.selected then A.pad.press("b") end
			F.after(function(later) return not later.selected end, function() press("a") end)
		end)
		return
	end
	press("a")
end

-- Alt+L: how far the tile is from the chosen mech, counted in steps.
function F.distance_text(battle, x, y)
	local unit = battle.selected
	if not unit then return A.text("none_selected", G.mech_keys()) end
	local side, down = unit.y - y, x - unit.x
	local parts = {}
	if down ~= 0 then parts[#parts + 1] = A.text("distance_part", math.abs(down), A.text(down > 0 and "act_down" or "act_up")) end
	if side ~= 0 then parts[#parts + 1] = A.text("distance_part", math.abs(side), A.text(side > 0 and "act_right" or "act_left")) end
	if #parts == 0 then return A.text("stands_here", W.name(unit)) end
	return A.text("distance", T.name(x, y), math.abs(side) + math.abs(down), W.name(unit), A.list_text(parts))
end

-- L: which mechs are still to be placed, and where they can go.
function F.deployment_lines(battle)
	if battle.phase ~= B.DEPLOYMENT then return { A.text("not_deploying") } end
	local out = { deployment_words(battle) }
	for _, u in ipairs(battle.units) do
		if u.mech then out[#out + 1] = F.own_line(battle, u) end
	end
	if placing(battle) then out[#out + 1] = A.text("zone", #battle.zone, T.names(battle.zone)) end
	return out
end

-- ---------------------------------------------------- keys of the game

-- The game's own keys for a battle as they are set now, for the key list.
local SHOWN = { 4, 5, 6, 7, 8, 9, 13, 14, 15, 16, 19, 20, 21, 2, 3, 22, 18, 17 }

local function game_keys() return G.hotkey_lines(SHOWN) end

--[[
	A key of the game that has no effect does so without a word: on the screen
	the button for it is grey. So when nothing has come of such a key after a
	moment, the mod says why. Every entry returns the reason, by the number of
	the key in the game's list.
--]]
local PATIENCE = 0.5
-- The keys that choose a unit do so at once when the board is at rest.
local AT_ONCE = 0.12
local CHOOSES = { [4] = true, [5] = true, [6] = true, [7] = true, [8] = true, [9] = true, [13] = true, [14] = true }

--[[
	The units behind the keys of the game that choose one, by their places in
	the game's list: 0 to 2 the three mechs, 3 to 5 what these have brought to
	the board, 9 and 10 the units of a mission. The key of a place is the
	hotkey with a number 4 higher. In the combat simulation the units have
	these places as they stand in the list of the board.
--]]
local KEY_OF_PLACE = 4
local function by_place(battle)
	local places, count = {}, 0
	for _, u in ipairs(battle.units) do
		if is_own(u) and (u.health > 0 or u.mech) then
			local at = u.mech and u.number or u.owner < 0 and 9 or 3 + u.owner
			if battle.simulation then at, count = count, count + 1 end
			places[not u.mech and places[at] and at + 1 or at] = u
		end
	end
	return places
end

-- "Artillery Mech, destroyed", for the keys of the three mechs; else nil
local function lost_mech(battle, index)
	local mech = index >= 4 and index <= 6 and by_place(battle)[index - KEY_OF_PLACE]
	return mech and mech.health <= 0 and W.name(mech) .. ", " .. A.text("unit_destroyed") or nil
end

local function mech_reason(place)
	return function(battle)
		local mech = by_place(battle)[place]
		if not mech then return A.text("nothing_found") end
		if battle.phase == B.DEPLOYMENT then
			return placing(battle) == mech and deployment_words(battle) or F.own_line(battle, mech)
		end
		if battle.selected ~= mech then return nil end
		return selected_already(battle, mech)
	end
end

local function unit_reason(place)
	return function(battle)
		if battle.phase == B.DEPLOYMENT then return A.text("still_deploying") end
		local places, asleep = by_place(battle), {}
		for _, u in ipairs(battle.units) do
			if u.team == B.PLAYER and u.neutral and not u.powered and u.health > 0 then
				-- such as the tanks of a mission in the first two turns
				asleep[#asleep + 1] = A.text("unit_unpowered", W.called(battle, u))
			end
		end
		local unit = places[place]
		if not unit then
			local out = place >= 9 and #asleep > 0 and asleep or { A.text("nothing_found") }
			for at = 3, 10 do
				if places[at] then out[#out + 1] = A.text("unit_on_key", W.name(places[at]), G.hotkey(at + KEY_OF_PLACE)) end
			end
			return A.join(out)
		end
		return battle.selected == unit and selected_already(battle, unit) or nil
	end
end

local WEAPON_KEY = 18          -- the hotkeys 19 and 20 are for the weapons
local function weapon_reason(index)
	return function(battle)
		if battle.phase == B.DEPLOYMENT then return A.text("still_deploying") end
		local unit = battle.selected
		if not is_own(unit) then return A.text("none_selected", G.mech_keys()) end
		local _, acts = W.abilities(unit)
		if not acts then return F.why_not(unit, false) end
		if index == B.REPAIR then return unit.armed == index and A.text("only_weapon") or nil end
		local row, off = W.weapon_row(unit)
		local weapon = row[index]
		if weapon then
			if weapon.passive then return A.text("weapon_passive", weapon.name) end
			return weapon.empty and weapon.name .. ", " .. A.text("unit_uses_none") or nil
		end
		-- the row has a gap where a weapon gets no power
		if #off == 0 then return A.text("no_weapon_there", W.name(unit), index) end
		local out = {}
		for _, w in ipairs(off) do out[#out + 1] = A.text("weapon_unpowered", w.name) end
		for number, w in ipairs(row) do
			if number ~= w.index and not w.passive then
				out[#out + 1] = A.text("weapon_moved", w.name, G.hotkey(WEAPON_KEY + number))
			end
		end
		return A.join(out)
	end
end

local function deploying_or(id)
	return function(battle)
		if battle.phase == B.DEPLOYMENT then return A.join(F.deployment_lines(battle)) end
		return A.text(id)
	end
end

local function not_in_test(reason)
	return function(battle)
		if battle.test then return A.text("not_in_test") end
		return reason(battle)
	end
end

local REASONS = {
	[2] = not_in_test(deploying_or("nothing_to_undo")),
	[3] = not_in_test(function(battle)
		if battle.phase == B.DEPLOYMENT then return A.text("still_deploying") end
		if battle.resets < 1 then return W.count("resets_left", 0) end
		-- the game offers the reset only once a weapon has been used
		if #battle.moved > 0 then return A.text("only_moves", G.hotkey(2)) end
		return A.text("nothing_to_reset")
	end),
	[4] = mech_reason(0), [5] = mech_reason(1), [6] = mech_reason(2),
	[7] = unit_reason(3), [8] = unit_reason(4), [9] = unit_reason(5), [13] = unit_reason(9), [14] = unit_reason(10),
	[15] = function(battle)
		if battle.phase == B.DEPLOYMENT then return A.text("still_deploying") end
		for _, u in ipairs(battle.units) do
			if is_own(u) and u.health > 0 then
				local moves, acts = W.abilities(u)
				if moves or acts then return nil end
			end
		end
		return A.text("none_can_act")
	end,
	[16] = function(battle)
		local unit = battle.phase == B.TURN and battle.selected
		-- a unit that can still walk is let go only by button B
		if unit then return A.text("stays_selected", W.name(unit), A.actions.key_name("battle_cancel")) end
		return deploying_or("nothing_selected")(battle)
	end,
	[19] = weapon_reason(1), [20] = weapon_reason(2), [21] = weapon_reason(B.REPAIR),
	[22] = function(battle)
		if battle.test then return F.how_to_end() end
		if battle.held then return A.join { A.text("turn_held"), A.tips.standing() or "" } end
		return deploying_or("nothing_happened")(battle)
	end,
}

-- what the player has chosen, to see whether a key has changed something
local function chosen(battle)
	local x, y = cursor(battle)
	local unit = battle.selected
	local aim = S.current(battle)
	return {
		phase = battle.phase, may_act = battle.may_act, x = x, y = y,
		unit = unit and unit.id, armed = unit and unit.armed or -1,
		first = aim and aim.weapon.first and T.name(aim.weapon.first.x, aim.weapon.first.y),
		placing = battle.phase == B.DEPLOYMENT and battle.placing or nil,
		active = unit and unit.active, moved = #battle.moved, uses = battle.uses,
	}
end

local function same(a, b)
	return a.phase == b.phase and a.may_act == b.may_act and a.x == b.x and a.y == b.y and a.unit == b.unit
		and a.armed == b.armed and a.first == b.first and a.placing == b.placing
end

-- True when a key of the game has done nothing between the two. While the
-- mechs are being placed, only which one it is counts: the selected unit
-- follows that later and is told nowhere.
local function idle(a, b)
	if a.phase == B.DEPLOYMENT and b.phase == a.phase then return a.placing == b.placing end
	return same(a, b) and a.at == b.at and a.moved == b.moved
end

local asked, asked_code_at = nil, 0
local seen = nil               -- the frame before: the game takes a key before the mod does

local function watch_game_keys(battle, now)
	local was = seen or now
	seen = now
	local at = A.keys.last_code_at or 0
	if at ~= asked_code_at then
		asked_code_at, asked = at, nil
		-- a key that the mod has answered itself is not one of these
		if A.pressed_at ~= at then
			for index, key in ipairs(G.hotkeys()) do
				if REASONS[index] and (key[1] == A.keys.last_code or key[2] == A.keys.last_code) then
					local early = R.busy()
					asked = { index = index, at = A.now(), answers = A.speech.answers, before = was, early = early,
						patience = CHOOSES[index] and not early and AT_ONCE or PATIENCE }
					break
				end
			end
		end
	end
	if not asked or A.now() - asked.at < asked.patience then return end
	local index, early, changed = asked.index, asked.early, not idle(asked.before, now)
	local quiet = A.speech.answers == asked.answers and A.speech.news_at < asked.at
	asked = nil
	-- What has come of it may take longer to be told than the reason: a move
	-- that is taken back, or the end of the turn.
	if changed then return end
	local able = battle.phase == B.DEPLOYMENT or battle.phase == B.TURN and battle.may_act
	-- what the player hears meanwhile is not about this key
	if able and early then A.speech.event(A.text("too_early")) return end
	if not quiet then return end
	local reason = lost_mech(battle, index) or not able and A.text("not_your_turn") or able and REASONS[index](battle)
	if reason then A.speech.answer(A.join { reason }) end
end

-- ------------------------------------------------- saying what changed

local function selection_words(battle, was)
	local unit = battle.selected
	if not unit then
		-- a mech that has done its part is let go by the game itself
		local old = was.unit and B.unit_by_id(battle, was.unit)
		if old and was.active and not old.active then return nil end
		return A.text("nothing_selected")
	end
	local out = { A.text("selected", W.name(unit), T.name(unit.x, unit.y)), W.condition(unit) }
	out[#out + 1] = W.readiness(battle, unit)
	local aim = S.current(battle)
	if aim then out[#out + 1] = S.title(aim) end
	return table.concat(out, ", ")
end

local function speak(battle, now)
	local was, parts = last, {}
	local tile = answer ~= nil and answer.tile or now.x ~= was.x or now.y ~= was.y
	if answer and answer.before then parts[1] = answer.before end
	if battle.phase == B.DEPLOYMENT then
		if now.placing ~= was.placing then
			local placed = was.placing and was.placing <= 2 and B.unit_by_id(battle, was.placing)
			if placed and B.inside(placed.x, placed.y) then
				parts[#parts + 1] = A.text("placed", W.name(placed), T.name(placed.x, placed.y))
				tile = false
			end
			parts[#parts + 1] = deployment_words(battle)
		end
	elseif battle.phase == B.TURN and was.phase == B.TURN then
		if now.unit ~= was.unit then
			parts[#parts + 1] = selection_words(battle, was)
			local unit = battle.selected
			if unit and is_own(unit) then
				-- what comes next is counted from the mech, so the cursor goes there
				if now.x ~= unit.x or now.y ~= unit.y then send_cursor(battle, unit.x, unit.y) end
				now.x, now.y = unit.x, unit.y
			end
			tile = now.armed > 0 or tile and not unit
		elseif now.uses > was.uses then
			-- the weapon has been fired, and the narrator tells what came of it
			tile = false
		elseif now.moved < was.moved then
			-- an undone move, which the narrator tells about: only the cursor
			-- goes back with the mech
			local unit = battle.selected
			if is_own(unit) then
				send_cursor(battle, unit.x, unit.y)
				now.x, now.y, tile = unit.x, unit.y, false
			end
		elseif now.armed ~= was.armed or now.first ~= was.first then
			local aim = S.current(battle)
			if aim and aim.moving then
				-- a mech that was chosen before the turn began can walk now
				local before = was.armed > 0 and A.text("weapon_away") or was.armed < 0 and W.name(aim.unit)
				parts[#parts + 1] = (before and before .. ", " or "") .. S.title(aim)
				tile = false
			elseif aim then
				parts[#parts + 1] = S.title(aim)
				-- The cursor may still be where the unit itself stands. That
				-- is a target for a repair and for a few weapons.
				tile = now.x ~= aim.unit.x or now.y ~= aim.unit.y or S.is_target(aim, now.x, now.y)
			elseif was.armed > 0 and battle.selected then
				parts[#parts + 1] = A.text("weapon_away")
			end
		end
	end
	if tile then parts[#parts + 1] = F.tile_text(battle, now.x, now.y, true) end
	if #parts > 0 then
		local text = A.join(parts)
		local pressed = answer and not answer.follows or not answer and A.keys.just_pressed(1.2)
		if pressed then A.speech.answer(text) else A.speech.event(text) end
	elseif answer and answer.press and answer.waited then
		-- the combat simulation refuses what its tip does not ask for
		local why = battle.held and not answer.fired and A.tips.standing()
		local id = answer.fired and "nothing_changed" or answer.early and "too_early" or "nothing_happened"
		A.speech.answer(A.join { A.text(id), why or "" })
	end
	last, answer = now, nil
end

local function tick()
	local battle = B.now()
	if not battle then return end
	local now = chosen(battle)
	now.at = battle.at
	if last and last.at ~= battle.at then last = nil end

	local step = steps[1]
	if step and step.ready(battle) then
		table.remove(steps, 1)
		last, waiting = now, nil
		A.try("battle", step.run, battle)
		return
	elseif step and A.now() - step.at > 1.5 then
		steps = {}
	end

	watch_game_keys(battle, now)
	-- other attacks in the next turn, so Alt+V begins with the first again
	if battle.phase ~= B.TURN then F.jumps.attacked = nil end
	if answer and answer.press == "a" and now.armed > 0 and not answer.early and R.busy() then answer.fired = A.now() end
	if not last then last = now return end
	if waiting and same(waiting, now) then steady = steady + 1 else waiting, waiting_at, steady = now, A.now(), 0 end
	if same(now, last) and not answer then return end
	if #steps > 0 or A.pad.busy() or steady < STEADY then return end
	local long = A.now() - math.max(waiting_at, answer and answer.at or 0) >= LONGEST
	if not long then
		-- the game is still working out what the shot would do there
		if not S.ready(battle) then return end
		if answer and answer.follows and (A.tips.holds_pointer() or not S.has_effect(battle)) then return end
		if answer and answer.tile and (now.x ~= answer.x or now.y ~= answer.y) then return end
	end
	-- a press of a button needs a moment until something comes of it
	if answer and answer.press and same(now, last) then
		if A.speech.news_at > answer.at or A.speech.answers ~= answer.answers then answer = nil return end
		if not long or answer.fired and A.now() - answer.fired < SHOT_DONE then return end
		answer.waited = true
	end
	speak(battle, now)
	A.review.focus_moved()
end

-- ---------------------------------------------------------- the screen

-- In the first moments of the second part of the last battle, the game still
-- has the turns and the objective of the first. It says the new ones later.
local function just_fallen(battle)
	return R.fallen == R.battles and battle.phase ~= B.TURN
end

local before                -- what was chosen when another screen came on top
local AGREED = 3            -- seconds from the answer to a question until the board is back

local function overview(battle)
	R.complete(battle)
	local out = {}
	if battle.test then return { A.text("mech_test"), W.vek_count(battle) } end
	if battle.phase == B.DEPLOYMENT then
		out[1] = A.text("deployment")
		out[2] = deployment_words(battle)
		out[3] = R.turn_word(battle)
		return out
	end
	out[1] = battle.phase == B.TURN and A.text("your_turn") or A.text("enemy_turn")
	if not just_fallen(battle) then out[2] = R.turn_word(battle) end
	if battle.grid then out[#out + 1] = A.text("grid_power", battle.grid, battle.most_grid) end
	out[#out + 1] = W.vek_count(battle)
	return out
end

-- Which keys work, in the player's own turn and before it. Otherwise there is
-- nothing to do yet.
function F.hint(battle)
	if battle.phase == B.DEPLOYMENT then return "hint_deployment" end
	if battle.test then return "hint_test", A.text("hint_test", A.actions.key_name("battle_end_test")) end
	if battle.phase ~= B.TURN then return nil end
	return "hint_battle", A.text("hint_battle", G.mech_keys(), G.hotkey(22))
end

local ending = false          -- the player has just agreed to end the turn

-- True when the tile depends on a shot, which the game works out only once
-- its pointer moves again.
local function works_out(battle)
	local aim = battle.phase == B.TURN and battle.may_act and S.current(battle)
	return aim and aim.own and not aim.moving or false
end

A.screens.register {
	id = "battle",
	order = 5,
	find = function()
		local front = A.scene.front
		if not front or front.class ~= "BoardPlayer" or not B.battle_object() or not R.settled then return nil end
		return { key = front.object, view = front }
	end,
	intro = function()
		local battle = B.now()
		if not battle then return {} end
		last, answer, steps = nil, nil, {}
		-- a key from before the board was in front is no question about it
		local last_key = A.keys.last_code_at or 0
		if last_key <= A.screens.since then asked_code_at = last_key end
		-- a new battle begins where the game puts the cursor
		if introduced ~= R.battles then had_cursor, here.x, here.y = true, 4, 4 end
		local x, y = cursor(battle)
		-- back from a question, a tip or the menu: only where the player is
		if introduced == R.battles and battle.phase ~= B.DEPLOYMENT then
			local was, out = before, {}
			before, opened_whole = nil, false
			-- the question was answered with yes
			local agreed = F.agreed
			F.agreed = nil
			ending = agreed ~= nil and A.now() - agreed < AGREED
			if ending then return {} end
			-- The game's keys choose mechs and weapons under a tip as well. The
			-- one that ends the turn lets go of the mech, even when the question
			-- behind it is answered with no.
			local unit = battle.selected
			if was and battle.phase == B.TURN and (was.unit ~= (unit and unit.id) or unit and was.armed ~= unit.armed) then
				out[1], asked_code_at = selection_words(battle, was), last_key
			end
			if works_out(battle) then
				answer = { tile = true, follows = true, at = A.now(), x = x, y = y }
			else
				out[#out + 1] = F.tile_text(battle, x, y)
			end
			return out
		end
		introduced, opened_whole, ending = R.battles, true, false
		F.jumps = {}
		local out = { not battle.test and A.text("battle") or nil }
		if R.again == R.battles then out = { A.text("event_reset"), W.count("resets_left", battle.resets) } end
		for _, line in ipairs(overview(battle)) do out[#out + 1] = line end
		for _, o in ipairs(just_fallen(battle) and {} or battle.objectives) do out[#out + 1] = o.text end
		-- in the test the mech is chosen from the start
		if battle.test and battle.selected then out[#out + 1] = selection_words(battle, {}) end
		out[#out + 1] = F.tile_text(battle, x, y)
		return out
	end,
	hint = function()
		local battle = B.now()
		if not battle or ending then return nil end
		return F.hint(battle)
	end,
	tick = tick,
	game_keys = game_keys,
	names_all_keys = true,
	where_am_i = function()
		local battle = B.now()
		return battle and F.tile_text(battle, cursor(battle))
	end,
	read = function()
		local battle = B.now()
		if not battle then return {} end
		local out = overview(battle)
		if battle.phase == B.TURN then
			local unit = battle.selected
			out[#out + 1] = unit and selection_words(battle, {}) or A.text("nothing_selected")
		end
		out[#out + 1] = F.tile_text(battle, cursor(battle))
		return out
	end,
	buffers = function(_, only_bound) return F.buffers(only_bound) end,
	left = function() before, last, answer, steps, asked, seen = last, nil, nil, {}, nil, nil end,
	cut_off = function() if opened_whole then introduced = nil end end,
}
