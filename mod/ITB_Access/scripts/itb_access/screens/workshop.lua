--[[
	The window for the upgrades of a mech: its pilot, health and moves, its
	weapons with their upgrades, the reactor that feeds all of them, and the
	storage of the squad.

	The game shows this as pictures with a cell for each piece of power. Here
	it is one list. Where the game's own focus can go, it goes along with the
	list, so Enter is its A button there and I its box of information.

	While a weapon or a pilot is being chosen, the game shows a short list of
	what fits. That is a page of its own here.
--]]
local A = ...
local C, G, K = A.campaign, A.game, A.workshop

-- What the window looked like before, to tell what a key has changed.
local last = {}
local list

-- "2 power, powered", or that it takes none. In the storage nothing is
-- switched on, so stored leaves that out.
local function state_of(thing, stored)
	if thing.cost == 0 then return A.text("no_power") end
	local cost = A.text(thing.stranger and "power_wrong_class" or "power", thing.cost)
	return stored and cost or cost .. ", " .. A.text(thing.on and "powered" or "not_powered")
end

local function add(out, line)
	if line and line ~= "" then out[#out + 1] = line end
end

local function about_lines(...)
	local out = {}
	for _, line in ipairs({ ... }) do A.lines(line, out) end
	return out
end

-- ------------------------------------------------------------ the parts

-- a weapon as it is said, and the lines about it
local function weapon_words(w, stored)
	local lines = {}
	add(lines, G.weapon_class(w.full))
	if w.stranger then A.lines(A.game_text(w.cyborg and "Skill_CyborgOnly" or "Skill_WrongClass") or "", lines) end
	G.weapon_about(w.full, lines)
	add(lines, G.weapon_damage(w.full))
	if w.uses then add(lines, (A.game_text("Skill_Limited") or "") .. " " .. w.uses) end
	for _, u in ipairs(w.upgrades) do add(lines, A.join { u.name .. ", " .. state_of(u, stored), u.about }) end
	return w.name .. ", " .. (G.is_passive(w.full) and A.text("is_passive") .. ", " or "") .. state_of(w, stored), lines
end

local function pilot_words(p)
	local parts = { A.text("a_pilot", p.name) }
	if not p.artificial then
		parts[2] = A.text("pilot_level", p.level)
		if p.needs > 0 then parts[3] = A.text("experience", p.has, p.needs) end
	end
	return table.concat(parts, ", "), G.pilot_lines(p.object)
end

-- something from the storage
local function thing_words(thing)
	if thing.weapon then return weapon_words(thing.weapon, true) end
	return pilot_words(thing.pilot)
end

--[[
	"Health 5, base 3, upgrade +2, powered": the whole first and then what it
	is made of. What neither the mech nor the upgrade gives comes from the
	pilot or from a weapon that works all the time.
--]]
local function stat_words(id, total, base, upgrade, on)
	local parts = { A.text("stat_" .. id, total), A.text("stat_base", base) }
	local more = total - base - (on and upgrade or 0)
	if more ~= 0 then parts[#parts + 1] = A.text("stat_more", (more > 0 and "+" or "") .. more) end
	parts[#parts + 1] = A.text("stat_upgrade", upgrade)
	parts[#parts + 1] = state_of { cost = 1, on = on }
	return table.concat(parts, ", ")
end

local function reactor_line(window)
	local r = K.reactor(window)
	return A.text("reactor_state", A.game_text("TipTitle_UpgradeReactor") or "", r.free, r.all)
end

local function cores()
	local map = C.map()
	return map and C.resources(map).cores or 0
end

local function cores_line()
	return (A.game_text("TipTitle_Cores") or "") .. ": " .. cores()
end

local function mech_line(window)
	local at = K.shown(window)
	for _, mech in ipairs(C.mechs(C.map())) do
		if mech.object == at then return G.mech_line(mech), mech end
	end
	return "", {}
end

-- --------------------------------------------------------- what keys do

--[[
	A tip that waits for a button lets no other through and keeps the focus
	of the game where it is. Whoever tries something else hears the tip again,
	and so does who presses Enter at another place than the one it is for: the
	game would switch on something else than the player means.
--]]
local PLACE_IDS = {}
for id, place in pairs(K.PLACES) do PLACE_IDS[place] = id end

local function held_up(window, button)
	local only = K.only_button(window)
	if not only then return false end
	local place = PLACE_IDS[K.focus(window)]
	if only == button and (button ~= "a" or list.at == place) then return false end
	if only == button then
		list.at = place
		A.screens.told()
	end
	A.speech.answer(A.tips.line() or A.text("nothing_happened"))
	return true
end

local function go(window, place, done)
	if K.only_button(window) then
		if done then done() end
		return
	end
	A.walk.to(function()
		if K.choosing(window) then return nil end
		return K.way_to(window, place)
	end, done)
end

local function press_at(window, place, button)
	if held_up(window, button) then return end
	go(window, place, function()
		A.pad.press(button)
		A.screens.expect_answer(0.7)
	end)
end

-- An entry for a place of the game's focus. Enter is its A button.
local function at_place(window, id, entry)
	local place = K.PLACES[id]
	entry.id = id
	entry.state = entry.state or entry.text
	entry.show = function() go(window, place) end
	entry.choose = entry.choose or function() press_at(window, place, "a") end
	entry.info = function(_, e) A.walk.after(function() A.info.read(nil, e.lines) end) end
	return entry
end

--[[
	Puts something from the storage into one of the places of the mech, by the
	game's own way: open the choice at that place, go to the thing, take it.
--]]
local SLOT_PLACES = { [0] = "weapon1", [1] = "weapon2", [2] = "pilot" }

local function put(window, slot, target)
	-- what is on the way there is not said
	local ends = A.now() + 4
	local function finish()
		ends = A.now() + 0.3
		list.at = SLOT_PLACES[target]
	end
	A.screens.hold(function() return A.now() < ends end, true)
	last.choosing = true
	go(window, K.PLACES[SLOT_PLACES[target]], function()
		A.pad.press("x")
		local began = A.now()
		A.walk.to(function()
			if not K.choosing(window) then
				if A.now() - began > 1 then finish() return nil end
				return false
			end
			local offered = K.offered(window)
			for i, s in ipairs(offered) do
				if s == slot then
					if offered.picked == i - 1 then return nil end
					return offered.picked < i - 1 and "down" or "up"
				end
			end
			return nil
		end, function()
			local offered = K.offered(window)
			if K.choosing(window) and offered[offered.picked + 1] == slot then A.pad.press("a", finish) end
			A.screens.expect_answer(1)
		end)
	end)
end

--[[
	The mechs of the Cyborgs are their own pilots, and the game lets nobody
	else in. This gives its reason, which stands with their ability; nil for
	all other mechs.
--]]
local function own_pilot(mech)
	if mech.class ~= "TechnoVek" or not mech.pilot then return nil end
	local p = K.pilot(mech.pilot)
	return p and p.ability and about_lines(p.ability.about)[1] or A.text("nothing_happened")
end

-- Asks where something from the storage shall go.
local function ask_where(window, slot, thing)
	local mech = K.mech(window)
	local refused = thing.pilot and own_pilot(mech)
	if refused then A.speech.answer(refused) return end
	local slots, items = K.slots(window, mech.class), {}
	for _, target in ipairs(thing.weapon and { 0, 1 } or { K.PILOT }) do
		local now = slots[target]
		local text
		if target == K.PILOT then
			local pilot = now and now.pilot and now.pilot.name or ""
			text = pilot ~= "" and A.text("as_pilot", pilot) or A.text("as_pilot_empty", A.game_text("Research_No_Pilot") or "")
		else
			text = A.text(now and "as_weapon" or "as_weapon_empty", target + 1, now and now.weapon.name)
		end
		items[#items + 1] = { text = text, run = function()
			A.list.close(true)
			put(window, slot, target)
		end }
	end
	local name = thing.weapon and thing.weapon.name or thing.pilot.name
	A.list.open { title = A.text("where_to", name), hint = A.text("where_hint"), items = items }
end

-- ------------------------------------------------------ the page of a mech

-- "Weapon Available" and "Pilot Available" stand over an empty place when the
-- storage has something for it.
local function available(slots, kind, id)
	for slot = K.STORAGE, slots.count - 1 do
		if slots[slot] and slots[slot][kind] then return ", " .. A.clean(A.game_text(id) or "") end
	end
	return ""
end

local function pilot_entries(window, mech, slots, out)
	local group = A.game_text("Upgrade_Pilot")
	local p = K.pilot(mech.pilot)
	if not p or p.name == "" then
		out[#out + 1] = at_place(window, "pilot", {
			group = group, text = (A.game_text("Research_No_Pilot") or "") .. available(slots, "pilot", "Pilot_Available"),
		})
		return
	end
	local text, lines = pilot_words(p)
	local refused = own_pilot(mech)
	out[#out + 1] = at_place(window, "pilot", { group = group, text = text, lines = lines,
		choose = refused and function() A.speech.answer(refused) end or nil })
	if p.ability then
		out[#out + 1] = at_place(window, "ability", {
			group = group, text = p.ability.name .. ", " .. state_of(p), lines = about_lines(p.ability.about),
		})
	end
	if p.artificial then return end
	for i = 1, 2 do
		local learned = p.learned[i]
		out[#out + 1] = at_place(window, "learned" .. i, {
			group = group, text = learned and learned.name or A.game_text("Pilot_Unknown") or "",
			lines = about_lines(learned and learned.about or A.game_text("Pilot_UnknownText")),
			-- there is nothing to switch
			choose = learned and learned.about and function() A.speech.answer(A.clean(learned.about)) end or nil,
		})
	end
end

local function weapon_entries(window, slots, out)
	local group = A.game_text("Upgrade_Weapons")
	for target = 0, 1 do
		local number, thing = target + 1, slots[target]
		local w = thing and thing.weapon
		if not w then
			out[#out + 1] = at_place(window, "weapon" .. number, {
				group = group, text = A.text("weapon_empty", number) .. available(slots, "weapon", "Weapon_Available"),
			})
		else
			local text, lines = weapon_words(w)
			out[#out + 1] = at_place(window, "weapon" .. number, {
				group = group, text = A.text("unit_weapon", number, text), lines = lines,
			})
			for i, u in ipairs(w.upgrades) do
				out[#out + 1] = at_place(window, (i == 1 and "first" or "second") .. number, {
					group = group, text = A.text("weapon_upgrade", number, u.name .. ", " .. state_of(u)), lines = about_lines(u.about),
				})
			end
		end
	end
end

-- Puts a core from the stock into the reactor.
local function put_core(window)
	if held_up(window, "y") then return end
	if K.reactor(window).full then A.speech.answer(A.text("reactor_full")) return end
	if cores() < 1 then A.speech.answer(A.text("no_cores")) return end
	A.pad.press("y")
	A.screens.expect_answer(0.7)
end

local function reactor_entries(window, out)
	local group, r = A.game_text("Upgrade_Reactor"), K.reactor(window)
	out[#out + 1] = {
		id = "reactor", group = group, text = reactor_line(window) .. ". " .. cores_line(),
		lines = about_lines(A.game_text("TipText_UpgradeReactor")),
		choose = function() put_core(window) end,
	}
	if r.new > 0 then
		out[#out + 1] = {
			id = "undo", group = group, text = A.game_text("TipTitle_UndoCore") or A.text("undo_all"),
			lines = about_lines(A.game_text("TipText_UndoCore")),
			choose = function() A.pad.press("rb") A.screens.expect_answer(0.7) end,
		}
	end
end

local function storage_entries(window, slots, out)
	local group = A.game_text("Upgrade_Armory")
	for slot = K.STORAGE, slots.count - 1 do
		local thing = slots[slot]
		if thing then
			local text, lines = thing_words(thing)
			out[#out + 1] = {
				id = "storage" .. slot, group = group, text = text, lines = lines,
				choose = function()
					if not held_up(window) then ask_where(window, slot, thing) end
				end,
			}
		end
	end
	if #out == 0 or out[#out].group ~= group then
		out[#out + 1] = { id = "storage", group = group, text = A.text("empty") }
	end
end

local function button(window, id, text, press)
	return { id = id, group = A.text("more_here"), text = text or "", choose = function()
		if held_up(window, press) then return end
		A.walk.after(function()
			A.pad.press(press)
			A.screens.expect_answer(1)
		end)
	end }
end

local function mech_entries(window)
	local out, mech = {}, K.mech(window)
	if not mech then return out end
	local slots = K.slots(window, mech.class)
	pilot_entries(window, mech, slots, out)
	local _, now = mech_line(window)
	local group = A.game_text("Upgrade_Stats")
	out[#out + 1] = at_place(window, "health", {
		group = group, text = stat_words("health", now.health or mech.base_health, mech.base_health, 2, mech.health_on),
	})
	out[#out + 1] = at_place(window, "move", {
		group = group, text = stat_words("move", now.move or mech.base_move, mech.base_move, 1, mech.move_on),
	})
	weapon_entries(window, slots, out)
	reactor_entries(window, out)
	storage_entries(window, slots, out)
	out[#out + 1] = button(window, "test", A.game_text("Gamepad_Test_Mech"), "back")
	-- coming back from the test, the player is here again
	local choose = out[#out].choose
	out[#out].choose = function()
		last.testing = true
		choose()
	end
	out[#out + 1] = button(window, "customize", A.text("mech_edit_entry", now.name or ""), "rs")
	if mech.pilot and not G.pilot(mech.pilot).artificial then
		out[#out + 1] = { id = "rename", group = A.text("more_here"), text = A.game_text("TipTitle_RenamePilot") or "",
			choose = function() press_at(window, K.PLACES.pilot, "ls") end }
	end
	out[#out + 1] = button(window, "close", A.game_text("Gamepad_Close"), "b")
	return out
end

-- ---------------------------------------------------- the page of a choice

local function choice_entries(window)
	local out, mech, offered = {}, K.mech(window), K.offered(window)
	local slots = K.slots(window, mech and mech.class)
	for i, slot in ipairs(offered) do
		local thing = slots[slot]
		local text, lines = A.text("empty"), nil
		if thing then text, lines = thing_words(thing) end
		if slot == offered.target then text = A.text("take_out", A.game_text("Upgrade_Unequip") or "", text) end
		local function walk(done)
			A.walk.to(function()
				if not K.choosing(window) then return nil end
				local at = K.offered(window).picked
				if at == i - 1 then return nil end
				return at < i - 1 and "down" or "up"
			end, done)
		end
		out[i] = {
			id = "offer" .. slot, text = text, lines = lines,
			show = function() walk() end,
			choose = function() walk(function() A.pad.press("a") A.screens.expect_answer(0.7) end) end,
			info = function() A.walk.after(function() A.info.read(nil, lines) end) end,
		}
	end
	out[#out + 1] = { id = "cancel", text = A.game_text("Gamepad_Cancel") or "", choose = function() A.pad.press("b") end }
	return out
end

-- ------------------------------------------------------------- the screen

local held                      -- the button a tip has waited for a moment ago

-- True on an entry that only the mod has, such as the storage. The focus of
-- the game stays where it was then.
local function apart(context)
	return list.at ~= nil and not K.PLACES[list.at] and not K.choosing(context.view.object)
end

local function focused(context)
	local window = context.view.object
	if K.choosing(window) then
		local offered = K.offered(window)
		local slot = offered[offered.picked + 1]
		return slot and "offer" .. slot or nil
	end
	local place = PLACE_IDS[K.focus(window)]
	-- the second tip comes with the focus on what it is about
	local only = K.only_button(window)
	if only ~= held and only == "a" then list.at = place end
	held = only
	return place
end

--[[
	What the game writes over a place for a moment when a key could not do
	what it should: no power left, or the weapon has none for its upgrade. For
	the upgrade of a passive weapon the program takes the wrong one of its own
	texts, "Requires $1 power!" without a number; the mod says the one it has
	for this case.
--]]
local known = {}

local function learn_notices()
	known = {}
	local function learn(shown, meant)
		if shown then known[shown] = meant or shown end
	end
	for _, id in ipairs({ "Upgrade_NoPowerSingle", "Upgrade_PowerWeapon", "Upgrade_PowerPassive" }) do
		learn(A.game_text(id))
	end
	for number = 1, 5 do learn(A.game_text("Upgrade_NoPower", number)) end
	learn(A.game_text("Upgrade_NoPower"), A.game_text("Upgrade_PowerPassive"))
end

local function add_notices(view, out)
	local had = {}
	for _, t in ipairs(view.texts) do
		if known[t.s] and not had[t.s] then
			had[t.s] = true
			out[#out + 1] = known[t.s]
		end
	end
end

--[[
	What has lost its power without the player switching it off: the cores
	were taken back, or a weapon has gone. It is said once.
--]]
local lost = { line = nil, at = 0 }

local function watch_power(window)
	local on, out = K.powered(window), {}
	if last.on and last.on.mech == on.mech then
		for _, before in ipairs(last.on) do
			if not on[before.id] and before.id ~= list.at then out[#out + 1] = before.name end
		end
	end
	last.on = on
	if #out > 0 then lost = { line = A.text("lost_power", A.list_text(out)), at = A.now() } end
end

list = A.window.list {
	id = "workshop",
	class = "ResearchControl",
	hint = function() return "hint_workshop", A.text("hint_workshop", G.mech_keys()) end,
	game_keys = G.upgrade_key_lines,
	kept = true,
	title = function(context) return (mech_line(context.view.object)) end,
	page = function(window) return (K.choosing(window) and "choice" or "mech") .. tostring(K.shown(window)) end,
	-- power is drawn as pictures only
	fresh = function(context) return K.stamp(context.view.object) end,
	entries = function(context)
		local window = context.view.object
		return K.choosing(window) and choice_entries(window) or mech_entries(window)
	end,
	seen = focused,
	-- after a choice the player is where it was opened
	begin = function(context) return last.by_game and focused(context) or nil end,
	intro = function(context)
		local window, out = context.view.object, {}
		-- opened anew, and not after a test
		if context.first and not last.testing then last, list.at = {}, nil end
		local choosing, mech = K.choosing(window), K.shown(window)
		local reactor = reactor_line(window)
		learn_notices()
		if choosing then
			local target = K.offered(window).target
			out[1] = A.text("choose_for", target == K.PILOT and A.game_text("Upgrade_Pilot") or A.text("weapon_number", target + 1))
		else
			if mech ~= last.mech then
				if not last.mech then out[1] = A.game_text("Gamepad_Upgrades") end
				out[#out + 1] = mech_line(window)
				out[#out + 1] = cores_line()
			end
			if mech ~= last.mech or reactor ~= last.reactor then out[#out + 1] = reactor end
		end
		last = { mech = mech, choosing = choosing, by_game = choosing or last.choosing, reactor = reactor, on = last.on }
		return out
	end,
	-- said again whenever it changes
	text = function(context)
		local window = context.view.object
		if K.choosing(window) then return {} end
		local stamp = K.stamp(window) .. " " .. cores()
		if stamp ~= last.stamp then
			last.stamp = stamp
			watch_power(window)
			last.reactor, last.cores = reactor_line(window), cores_line()
		end
		local out = { last.reactor, last.cores }
		if lost.line and A.now() - lost.at < 1 then out[3] = lost.line end
		add_notices(context.view, out)
		return out
	end,
	back = function(context)
		if not held_up(context.view.object, "b") then A.pad.press("b") end
	end,
	x_button = function(context)
		local window = context.view.object
		local mech = K.mech(window)
		if mech and not K.choosing(window) then
			local refused = list.at == "pilot" and own_pilot(mech)
			if refused then A.speech.answer(refused) return end
			-- the game would open the choice for the place that has its focus
			if apart(context) then
				local slot = tonumber(list.at:match("^storage(%d+)$"))
				if slot then
					list.screen.choose(context)
				else
					A.speech.answer(A.text("equip_where", A.actions.key_name("x_button")))
				end
				return
			end
		end
		A.walk.after(function() A.pad.press("x") end)
	end,
	apart = apart,
	y_button = function(context)
		local window = context.view.object
		if K.choosing(window) then A.pad.press("y") else A.walk.after(function() put_core(window) end) end
	end,
	undo = function(context)
		if held_up(context.view.object, "rb") then return end
		if K.reactor(context.view.object).new == 0 then A.speech.answer(A.text("nothing_to_undo")) return end
		A.pad.press("rb")
		A.screens.expect_answer(0.7)
	end,
	extra = function(context)
		local window = context.view.object
		local mech = K.mech(window)
		if not mech then return {} end
		local slots = K.slots(window, mech.class)
		local out = {}
		local function buffer(key, label, lines) out[#out + 1] = { key = key, label = label, lines = lines } end
		buffer("mech", A.text("buffer_mech"), { (mech_line(window)), reactor_line(window), cores_line() })
		local p = K.pilot(mech.pilot)
		if p then
			local text, lines = pilot_words(p)
			table.insert(lines, 1, text)
			buffer("pilot", A.game_text("Upgrade_Pilot") or "", lines)
		end
		for target = 0, 1 do
			local thing = slots[target]
			if thing and thing.weapon then
				local text, lines = weapon_words(thing.weapon)
				table.insert(lines, 1, text)
				buffer("weapon" .. target + 1, A.text("weapon_number", target + 1), lines)
			end
		end
		local stored = {}
		for slot = K.STORAGE, slots.count - 1 do
			if slots[slot] then
				local text, lines = thing_words(slots[slot])
				table.insert(lines, 1, text)
				stored[#stored + 1] = A.join(lines)
			end
		end
		buffer("storage", A.game_text("Upgrade_Armory") or "", stored)
		return out
	end,
}
