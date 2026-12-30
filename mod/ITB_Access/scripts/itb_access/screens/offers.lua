--[[
	What the CEO of an island offers when it is secured: the store, and the
	reward for an island on which no objective was missed.

	Both show pictures with a price below them. The game's focus goes along
	with the list, so its box of information (I) is about the entry that the
	player has just heard, and Enter is its A button.
--]]
local A = ...
local C, G, Maps = A.campaign, A.game, A.maps

-- What power for a full grid does to its defense stands below the picture, as
-- "+2 Def" in the store and as "+2 Grid Def" with a reward.
local BONUS = { "Store_GridBonus", "Effect_GridBonus" }

local function bonus(view)
	for _, t in ipairs(view and view.texts or {}) do
		local text = A.clean(t.s)
		local shape = text:gsub("%d+", "0")
		for _, id in ipairs(BONUS) do
			if shape == A.game_text(id, 0) then return text end
		end
	end
	return nil
end

-- The game explains power in three ways: the grid can take it, it is full and
-- its defense grows, or that is at its limit as well.
local function power_tip(more)
	local map = C.map()
	local r = map and C.resources(map) or {}
	if (r.power or 0) < (r.most_power or 1) then return "BuyPower" end
	return more and more:find("[1-9]") and "BuyPower_Grid" or "BuyPower_Full"
end

-- name of a thing, and the lines about it; view is the window that shows it
local function describe(thing, view)
	if thing.weapon then return G.weapon_name(thing.weapon), G.weapon_lines(thing.weapon) end
	if thing.pilot then
		local kind = G.pilot_type(thing.pilot)
		local name = thing.pilot_name and thing.pilot_name ~= "" and thing.pilot_name or kind.name
		return A.text("a_pilot", name), kind.lines
	end
	if thing.cores > 0 then
		return A.game_text("Store_Core") .. (thing.cores > 1 and ", " .. thing.cores or ""), Maps.explained("BuyCore")
	end
	local more = bonus(view)
	local tip = power_tip(more)
	local name = A.text("plus", A.game_text("TipTitle_" .. tip) or "", thing.power)
	return name .. (more and ", " .. more or ""), Maps.explained(tip)
end

A.offers = { describe = describe }

-- goes to a place in the game's rows; the game skips empty places itself
local function walk_to(object, row, column, done)
	A.walk.to(function()
		local now = C.store(object)
		if now.row ~= row then return now.row < row and "down" or "up" end
		if now.column ~= column then return now.column < column and "right" or "left" end
		return nil
	end, done)
end

local function press_a(object, row, column)
	walk_to(object, row, column, function()
		A.pad.press("a")
		A.screens.expect_answer(1)
	end)
end

-- ----------------------------------------------------------------- store

local GROUPS = { [0] = "Store_BuyTitle", "Store_SellTitle", "Store_SellTitle" }
local KINDS = { nil, "Store_Weapons", "Store_Pilots" }

local function group_of(row)
	local title = A.game_text(GROUPS[row]) or ""
	return row > 0 and title .. ", " .. (A.game_text(KINDS[row + 1]) or "") or title
end

local function reputation()
	local map = C.map()
	return map and C.resources(map).reputation or 0
end

-- a thing in one of the rows, as it is said, and the lines about it
local function line_of(row, thing, view)
	local name, lines = describe(thing, view)
	if row == 0 then
		local line = name .. ", " .. A.text("costs", thing.price)
		return thing.price > reputation() and line .. ", " .. A.text("too_expensive") or line, lines
	end
	local map = C.map()
	if map and C.in_use(map, thing) then name = name .. ", " .. A.game_text("Store_Equipped") end
	return name .. ", " .. A.text("brings", C.brings(thing)), lines
end

local function store_entries(context)
	local object = context.view.object
	local store, out = C.store(object), {}
	for row = 0, 2 do
		for i, thing in ipairs(store.rows[row]) do
			if thing.count ~= 0 or row > 0 then
				local text, lines = line_of(row, thing, context.view)
				out[#out + 1] = {
					id = row .. "/" .. i, group = group_of(row), text = text, lines = lines,
					show = function() walk_to(object, row, i - 1) return true end,
					choose = function(_, e)
						if row == 0 and thing.price > reputation() then
							A.speech.answer(e.text)
						else
							press_a(object, row, i - 1)
						end
					end,
					info = function() A.walk.after(A.info.read) end,
				}
			end
		end
	end
	if store.can_undo then
		out[#out + 1] = { id = "undo", text = A.text("undo_all"), choose = function() A.pad.press("rb") A.screens.expect_answer(0.5) end }
	end
	out[#out + 1] = { id = "leave", text = A.game_text("Gamepad_Back") or "", choose = function() A.pad.press("b") end }
	return out
end

local function focused(context)
	local store = C.store(context.view.object)
	return store.row .. "/" .. store.column + 1
end

local function reputation_line()
	return (A.game_text("TipTitle_Reputation") or "") .. ": " .. reputation()
end

-- how many of each weapon and pilot are in use
local function equipped(object)
	local map, store, out = C.map(), C.store(object), {}
	for row = 1, map and 2 or 0 do
		for _, thing in ipairs(store.rows[row]) do
			if C.in_use(map, thing) then
				local name = describe(thing)
				out[name] = (out[name] or 0) + 1
			end
		end
	end
	return out
end

--[[
	When the game takes a donation back, the thing lies in the storage and no
	mech carries it any more. "Equipped" is missing below its picture then.
--]]
local visit = { reputation = 0, equipped = {} }

local function taken_off(object)
	local out = {}
	if C.store(object).can_undo then return out end
	local now = equipped(object)
	for name, number in pairs(visit.equipped) do
		if (now[name] or 0) < number then out[#out + 1] = A.text("no_longer_equipped", name) end
	end
	table.sort(out)
	return out
end

local store_list = nil

store_list = A.window.list {
	id = "store",
	class = "CorpStore",
	outside = true,
	title = function() return A.game_text("Gamepad_Spend_Reputation") end,
	hint = "hint_store",
	kept = true,
	entries = store_entries,
	seen = focused,
	begin = focused,
	intro = function(context)
		visit = { reputation = reputation(), equipped = equipped(context.view.object) }
		store_list.at = nil
		return { A.game_text("Gamepad_Spend_Reputation"), reputation_line() }
	end,
	again = function()
		local before = visit.reputation
		visit.reputation = reputation()
		return before ~= visit.reputation and { reputation_line() } or {}
	end,
	-- said again whenever it changes
	text = function(context)
		visit.reputation = reputation()
		local out = taken_off(context.view.object)
		table.insert(out, 1, reputation_line())
		return out
	end,
	undo = function(context)
		if not C.store(context.view.object).can_undo then A.speech.answer(A.text("nothing_to_undo")) return end
		A.pad.press("rb")
		A.screens.expect_answer(0.5)
	end,
}

-- The question before something changes hands shows a picture of the thing
-- again; here its name is said.
local QUESTIONS = { [0] = "Buy_Confirm", "SellWeapon_Confirm", "SellPilot_Confirm" }
local asked = { lines = {}, at = -1 }

A.window.define {
	id = "store_question",
	order = 11,
	hint = false,                    -- the text names the keys
	buttons = true,
	class = "ConfirmBox",
	when = function(view)
		local below = A.scene.views[view.parent]
		return below ~= nil and below.class == "CorpStore"
	end,
	-- The answer changes what the store has while the question still closes, so
	-- what was asked stays the same until then.
	text = function(context)
		local again = A.now() - asked.at < 0.5
		asked.at = A.now()
		if again then return asked.lines end
		local shop = A.scene.view("CorpStore")
		local store = shop and C.store(shop.object)
		local thing = store and store.rows[store.row] and store.rows[store.row][store.column + 1]
		local out = { thing and (line_of(store.row, thing, shop)) or nil }
		A.lines(A.game_text(QUESTIONS[store and store.row or 0]) or "", out)
		for _, line in ipairs(A.window.hint_lines(context.view)) do out[#out + 1] = line end
		asked.lines = out
		return out
	end,
}

-- ---------------------------------------------------------------- reward

local function reward_entries(context)
	local object, out = context.view.object, {}
	local rewards = C.rewards(object)
	for i, thing in ipairs(rewards) do
		local name, lines = describe(thing, context.view)
		local function go(done)
			A.walk.to(function()
				local focus = C.rewards(object).focus
				if focus ~= i - 1 then return focus < i - 1 and "right" or "left" end
				return nil
			end, done)
		end
		out[i] = {
			id = "reward" .. i, text = name, lines = lines,
			show = function() go() return true end,
			choose = function()
				go(function()
					A.pad.press("a")
					A.screens.say_first(A.text("taken", name))
					A.screens.expect_answer(1)
				end)
			end,
			info = function() A.walk.after(A.info.read) end,
		}
	end
	out[#out + 1] = { id = "later", text = A.game_text("Gamepad_Pick_Later") or "", choose = function() A.pad.press("b") end }
	return out
end

A.window.list {
	id = "reward",
	class = "CorpReward",
	title = "Reward_Title",
	hint = "hint_reward",
	heard_first = true,
	when = function(view) return C.rewards(view.object).choosing end,
	entries = reward_entries,
	seen = function(context) return "reward" .. C.rewards(context.view.object).focus + 1 end,
	intro = function() return { A.game_text("Reward_Title"), A.game_text("Reward_Subheading") } end,
	text = function() return {} end,
}
