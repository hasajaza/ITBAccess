--[[
	Reading lists: several short lists about the screen in front, read line
	by line without moving anything in the game.

	  Page Down, Page Up          next and previous line
	  Alt with down and up arrow  the same
	  Alt with right and left     next and previous list

	The habits are those of version 2: moving in the game goes back to the
	list of the focused thing; lists go round, lines do not, and at either
	end the line is said again; an empty list is left out.

	A screen gives its lists through its function buffers, each as
	  { key = "item", label = "Item", lines = {...}, bound = true }
	bound marks the ones that belong to the focused thing. The second value
	buffers gets is true when only those are wanted.
--]]
local A = ...

local R = { at = nil, places = {} }
A.review = R

local function lists(only_bound)
	local screen, context = A.screens.current, A.screens.context
	if not screen or not screen.buffers then return {} end
	local ok, out = A.try("reading lists of " .. screen.id, screen.buffers, context, only_bound)
	local filled = {}
	for _, b in ipairs(ok and out or {}) do
		if #b.lines > 0 then filled[#filled + 1] = b end
	end
	return filled
end

local function place(b)
	local p = R.places[b.key]
	if not p then
		p = { pos = 1, heard = false }
		R.places[b.key] = p
	end
	-- the place is the line, not its number: lines may have been added
	if p.line and b.lines[p.pos] ~= p.line then
		local i = A.index_of(b.lines, p.line)
		if i then p.pos = i end
	end
	p.pos = math.max(1, math.min(p.pos, #b.lines))
	return p
end

local function say(b, p, with_label)
	p.heard, p.line = true, b.lines[p.pos]
	A.speech.answer(with_label and A.join({ b.label, p.line }) or p.line)
end

local function current(all)
	for i, b in ipairs(all) do
		if b.key == R.at then return b, i end
	end
	return all[1], 1
end

-- A screen that is just opening will be read as a whole in a moment.
local function too_early() return A.screens.current ~= nil and not A.screens.entered end

function R.line(step)
	if too_early() then return end
	local all = lists()
	if #all == 0 then A.speech.answer(A.text("nothing_here")) return end
	local b = current(all)
	R.at = b.key
	local p = place(b)
	if not p.heard then say(b, p, true) return end
	local to = p.pos + step
	if to >= 1 and to <= #b.lines then p.pos = to end
	say(b, p, false)
end

function R.list(step)
	if too_early() then return end
	local all = lists()
	if #all == 0 then A.speech.answer(A.text("nothing_here")) return end
	local _, i = current(all)
	i = (i - 1 + step) % #all + 1
	R.at = all[i].key
	say(all[i], place(all[i]), true)
end

--[[
	The focus is on something else. Its own list starts anew; its first line
	was just said out loud, so it counts as heard.
--]]
function R.focus_moved()
	for _, b in ipairs(lists(true)) do
		if b.bound then R.places[b.key] = { pos = 1, heard = true, line = b.lines[1] } end
	end
	R.at = nil
end

function R.reset()
	R.places, R.at = {}, nil
end
