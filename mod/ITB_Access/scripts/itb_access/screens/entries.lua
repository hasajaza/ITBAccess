--[[
	Screens that are one list of entries.

	The game spreads much over a screen that a list can hold: places on a map,
	what the player owns, buttons. The arrows go through all of it in reading
	order. Each entry knows what is said about it, what there is to read
	further, and what Enter does.

	A.window.list(def) takes the fields of A.window.define and of screens.lua,
	and in place of index, describe, move, choose and info:

	  entries  (context) returns the list. An entry is a table:
	             id      tells it from the others and stays the same
	             text    what is said about it
	             state   said by itself when only this changes
	             group   title of the group it belongs to, said when the player
	                     comes into that group
	             lines   more about it, for the reading list "Item" and for I
	             info    function, where I has to do more than read the lines
	             choose  function for Enter; without one Enter reads the lines
	             show    function that takes the focus of the game along. When it
	                     returns true, nothing is said before the game is there
	             no      true: not counted and passed over; it is only read
	  begin    (context, list) returns the id of the first entry to be in focus
	  seen     (context) returns the id of the entry that the game's own focus
	           is on. When somebody moves it with a controller or the mouse, the
	           list follows
	  kept     true: coming back, the player is where they were
--]]
local A = ...

function A.window.list(def)
	local L = { at = nil, seen = nil, group = nil }

	local function entry(context)
		local list = def.entries(context)
		for i, e in ipairs(list) do
			if e.id == L.at then return e, i, list end
		end
		local first = def.begin and def.begin(context, list)
		for i, e in ipairs(list) do
			if e.id == first then L.at = e.id return e, i, list end
		end
		L.at = list[1] and list[1].id
		return list[1], 1, list
	end

	local function follow(context)
		local seen = def.seen and def.seen(context)
		if seen and L.seen and seen ~= L.seen and not A.walk.busy() and not A.pad.busy() then L.at = seen end
		L.seen = seen or L.seen
	end

	local function show(context, e)
		if e.show and e.show(context, e) then A.screens.hold(A.walk.busy) end
	end

	-- puts the player on an entry
	function L.go(context, id)
		L.at = id
		show(context, (entry(context)))
	end

	L.entry = entry

	local screen = {
		index = function(context)
			follow(context)
			if L.at == nil then entry(context) end
			return L.at
		end,
		describe = function(context)
			local e, i, list = entry(context)
			if not e then return nil end
			local text = e.text
			if e.group and e.group ~= L.group then text = e.group .. ". " .. text end
			L.group = e.group
			return { text = text, state = e.state, lines = e.lines, i = i, n = #list }
		end,
		intro = function(context)
			if not def.kept then L.at = nil end
			L.seen, L.group = nil, nil
			local out = def.intro and def.intro(context) or {}
			local e = entry(context)
			if e then show(context, e) end
			return out
		end,
		things = function(context)
			local out, group = {}, nil
			for i, e in ipairs(def.entries(context)) do
				out[i] = (e.group and e.group ~= group and e.group .. ". " or "") .. e.text
				group = e.group
			end
			return out
		end,
		move = function(context, _, by)
			local _, i, list = entry(context)
			local next_one = list[i + by]
			if next_one then
				L.at = next_one.id
				show(context, next_one)
			end
			A.screens.expect_answer(0)
		end,
		choose = function(context)
			local e = entry(context)
			if not e then return end
			if e.choose then e.choose(context, e) return end
			A.speech.answer(A.join(e.lines and #e.lines > 0 and e.lines or { e.text }))
		end,
		info = function(context)
			local e = entry(context)
			if e and e.info then e.info(context, e) return end
			A.speech.answer(e and e.lines and #e.lines > 0 and A.join(e.lines) or A.text("no_info"))
		end,
	}
	for name, value in pairs(def) do
		if name ~= "entries" and name ~= "intro" then screen[name] = value end
	end
	if screen.only_list == nil then screen.only_list = true end
	L.screen = A.window.define(screen)
	return L
end
