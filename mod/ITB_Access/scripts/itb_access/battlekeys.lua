--[[
	The keys of the battle.

	The letters are those of version 2. What was on Ctrl there is on Alt here,
	because Left Ctrl is a key of the game. Left Shift is one as well, it takes
	a move back, so nothing in a battle needs Shift.

	T is a key of the game too: it opens and closes the box that explains the
	tile. It goes on to the game, and the mod reads the threats besides.
--]]
local A = ...
local B, T, W, H, S, F = A.board, A.tiles, A.tell, A.threats, A.aim, A.battle

local function in_battle() return A.screens.is("battle") end

local function key(id, name, run, more)
	local def = { id = "battle_" .. id, key = name, text = "act_battle_" .. id, run = run, layer = "screen", where = in_battle }
	for k, v in pairs(more or {}) do def[k] = v end
	A.actions.define(def)
end

-- runs f with the battle and the tile the player is on
local function with(f)
	return function()
		local battle = B.now()
		if not battle then return end
		f(battle, F.cursor(battle))
	end
end

local function read(lines)
	return with(function(battle, x, y) F.answer(lines(battle, x, y)) end)
end

local ARROWS = { fixed = true, repeats = true }

key("up", "Up", function() F.step(-1, 0, 1) end, ARROWS)
key("down", "Down", function() F.step(1, 0, 1) end, ARROWS)
key("left", "Left", function() F.step(0, 1, 1) end, ARROWS)
key("right", "Right", function() F.step(0, -1, 1) end, ARROWS)
key("choose", "Enter", F.enter, { fixed = true })
key("cancel", "K", F.cancel)

key("next_choice", "PageDown", function() F.next_choice(1) end, { repeats = true })
key("previous_choice", "PageUp", function() F.next_choice(-1) end, { repeats = true })
key("weapon", "W", F.next_weapon)
key("fire", "Y", F.fire_here)
key("move", "V", function() F.walk_again() end)
key("move_here", "P", F.walk_here)

key("tile", "I", read(function(battle, x, y)
	local out = {}
	local aim = S.current(battle)
	if aim and not aim.moving and S.is_target(aim, x, y) then
		-- the place first, so that it is clear which tile the effect is for
		for i, line in ipairs(S.effects(battle, aim)) do out[i] = i == 1 and T.name(x, y) .. ": " .. line or line end
	end
	for _, line in ipairs(W.tile_lines(battle, x, y)) do out[#out + 1] = line end
	out[#out + 1] = F.would_text(battle, x, y)
	-- The game shows a box about the chosen weapon beside the one about the
	-- tile. On the tile of the mech itself its weapons have just been read.
	local read = aim and aim.unit.x == x and aim.unit.y == y and aim.unit.armed ~= B.REPAIR
	if aim and not aim.moving and not read then
		out[#out + 1] = A.game.weapon_name(aim.weapon.id)
		out[#out + 1] = aim.unit.mech and A.game.weapon_class(aim.weapon.id) or nil
		S.about(aim, out)
	end
	return out
end))
key("threats", "T", read(function(battle)
	if battle.phase == B.DEPLOYMENT then return { A.text("still_deploying") } end
	return H.lines(battle)
end), { shared = true })
key("vek", "E", read(function(battle) return F.vek_lines(battle) end))
key("units", "U", read(function(battle) return F.own_lines(battle) end))
key("mission", "O", read(function(battle) return F.mission_lines(battle) end))
key("board", "B", read(function(battle) return F.board_lines(battle) end))
key("next_vek", "N", function() F.next_place("vek", W.vek_count) end)
key("end_test", "J", F.end_test, { where = function() return in_battle() and F.testing() end })
key("deployment", "L", read(function(battle) return F.deployment_lines(battle) end))

-- ------------------------------------------------------ the Alt layer

key("far_up", "Alt+Up", function() F.step(-1, 0, 4) end, ARROWS)
key("far_down", "Alt+Down", function() F.step(1, 0, 4) end, ARROWS)
key("far_left", "Alt+Left", function() F.step(0, 1, 4) end, ARROWS)
key("far_right", "Alt+Right", function() F.step(0, -1, 4) end, ARROWS)
key("line_next", "Alt+PageDown", function() A.review.line(1) end, { repeats = true })
key("line_previous", "Alt+PageUp", function() A.review.line(-1) end, { repeats = true })
key("list_next", "End", function() A.review.list(1) end)
key("list_previous", "Home", function() A.review.list(-1) end)

key("next_mech", "Alt+M", function() F.next_place("mechs") end)
key("take_unit", "Alt+P", F.take_unit)
key("squad", "Alt+U", read(function(battle) return F.squad_lines(battle) end))
key("order", "Alt+A", read(function(battle)
	if battle.phase == B.DEPLOYMENT then return { A.text("still_deploying") } end
	return F.order_lines(battle)
end))
key("active", "Alt+W", with(function(battle)
	if F.may_act(battle) then F.answer(F.active_lines(battle)) end
end))
key("selected", "Alt+I", read(function(battle) return F.selected_lines(battle) end))
key("distance", "Alt+L", read(function(battle, x, y) return { F.distance_text(battle, x, y) } end))
key("row", "Alt+R", read(function(battle, x, y) return F.line_of_tiles(battle, x, y, false) end))
key("column", "Alt+C", read(function(battle, x, y) return F.line_of_tiles(battle, x, y, true) end))
key("next_building", "Alt+B", function() F.next_place("buildings") end)
key("next_objective", "Alt+O", function() F.next_place("objectives") end)
key("next_hazard", "Alt+H", function() F.next_place("hazards") end)
key("arrivals", "Alt+S", read(function(battle) return { H.arrivals_text(battle) } end))
key("next_arrival", "Alt+J", function() F.next_place("arrivals", "emerge_none") end)
key("next_object", "Alt+N", function() F.next_place("objects") end)
key("pod", "Alt+T", function() F.next_place("pods", "no_pod") end)
key("environment", "Alt+E", read(function(battle) return F.surroundings_lines(battle) end))
key("next_special", "Alt+F", function() F.next_place("special") end)
-- before the Vek have chosen, nobody can say that nothing will be hit
local function none_attacked(battle)
	if battle.phase == B.DEPLOYMENT then return A.text("still_deploying") end
	local remark = H.remarks(battle)[1]
	if remark and battle.phase ~= B.TURN then return remark end
	return A.join { remark or "", A.text("none_attacked") }
end
key("next_attacked", "Alt+V", function() F.next_place("attacked", none_attacked) end)
key("next_marked", "Alt+G", function() F.next_place("marked", "no_environment") end)
