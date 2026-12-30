--[[
	The mod's own spoken lists: the settings, the keys of a screen, and later
	lists of units and tiles. While one is open it has the whole keyboard, so
	no key can do something in the game by accident.

	An entry is a table:
	  text    what is said, or a function that returns it
	  run     optional, what Enter does
	  adjust  optional, what left and right arrow do; gets -1 or 1
--]]
local A = ...

local L = {}
A.list = L

local open = nil              -- the list in front
local stack = {}              -- lists it was opened from

function L.is_open()
	return open ~= nil
end

-- the list in front, as it was given to L.open
function L.front()
	return open
end

local function text_of(item)
	local text = item.text
	if type(text) == "function" then text = text() end
	return A.clean(text)
end

local function line()
	local item = open.items[open.at]
	if not item then return A.text("empty") end
	local text = text_of(item)
	if A.config.positions then
		text = text .. ", " .. A.text("position", open.at, #open.items)
	end
	return text
end

function L.open(def)
	if open then stack[#stack + 1] = open end
	open = def
	open.at = math.max(1, math.min(def.at or 1, #def.items))
	A.speech.answer(A.join({ def.title, line(), A.config.hints and def.hint or "" }))
end

function L.close(quiet)
	if not open then return end
	local was = open
	open = table.remove(stack)
	if was.on_close then was.on_close() end
	if quiet then return end
	if open then
		A.speech.answer(A.join({ open.title, line() }))
	else
		A.speech.answer(A.text("closed"))
		A.screens.say_again_soon()
	end
end

function L.close_all()
	open, stack = nil, {}
end

-- says the entry again, after its text has changed
function L.refresh()
	if open then A.speech.answer(line()) end
end

local function move(to)
	open.at = math.max(1, math.min(to, #open.items))
	A.speech.answer(line())
end

local KEYS = nil
function L.repeats(code)
	return code == A.keys.codes.Up or code == A.keys.codes.Down
end

function L.key(code, shift, alt)
	KEYS = KEYS or A.keys.codes
	if alt then return end
	local item = open.items[open.at]
	if code == KEYS.Down then move(open.at + 1)
	elseif code == KEYS.Up then move(open.at - 1)
	elseif code == KEYS.Home or code == KEYS.PageUp then move(1)
	elseif code == KEYS.End or code == KEYS.PageDown then move(#open.items)
	elseif code == KEYS.Escape or code == KEYS.K then L.close()
	elseif code == KEYS.Enter then
		if item and item.run then item.run()
		elseif item and item.adjust then item.adjust(1) L.refresh()
		else L.refresh() end
	elseif code == KEYS.Left or code == KEYS.Right then
		if item and item.adjust then
			item.adjust(code == KEYS.Right and 1 or -1)
		end
		L.refresh()
	elseif code >= KEYS.A and code <= KEYS.Z then
		-- the next entry that begins with this letter
		local letter = string.char(code)
		for step = 1, #open.items do
			local i = (open.at - 1 + step) % #open.items + 1
			if text_of(open.items[i]):sub(1, 1):lower() == letter then move(i) return end
		end
		L.refresh()
	end
end
