--[[
	Typing a name: profile, pilot or mech.

	For players with a controller the game shows a keyboard on the screen.
	Here the real keyboard is used: every character typed is looked up on the
	game's keyboard and pressed there. The game's own rules about the length
	and the letters stay in force.
--]]
local A = ...

local T = {}
A.names = T

local AT = A.game.name_window          -- the places inside the game's window

-- the names of signs, see char_ in strings.lua
local SIGNS = {
	[" "] = "space", ["."] = "dot", [","] = "comma", ["-"] = "dash", ["_"] = "underline",
	["'"] = "apostrophe", ['"'] = "quote", ["!"] = "exclamation", ["?"] = "question",
	["("] = "left_paren", [")"] = "right_paren", ["["] = "left_bracket", ["]"] = "right_bracket",
	[":"] = "colon", [";"] = "semicolon", ["/"] = "slash", ["|"] = "bar", ["*"] = "star",
	["+"] = "plus", ["="] = "equals", ["<"] = "less", [">"] = "greater",
	["^"] = "caret", ["~"] = "tilde", ["`"] = "grave", ["#"] = "number", ["@"] = "at",
	["$"] = "dollar", ["%"] = "percent", ["&"] = "and",
}

--[[
	What was typed and is not in the name yet, in its order. An entry has the
	character as sign, or takes one away (delete). The first one stays until
	the game has done it; length is the length of the name before.
--]]
local queue = {}
local waiting = nil           -- set while the first one needs the list of accents
local accept = false          -- Enter was pressed, the name is accepted afterwards
--[[
	JAWS reads the letter that Backspace deletes before it passes the key on.
	When Backspace is held down, some of the key presses arrive only after the
	first letters of the new name, and would delete those. They follow each
	other faster than anybody can type a letter and take it back.
--]]
local LATE = 0.5
local deleted_at, typed_since = -100, false
local catcher = nil           -- receives typed text from the loader

local function peek(...) return A.native.peek(...) end

local function window()
	local view = A.scene.front
	return view and view.class == "OnScreenRename" and view.object or nil
end

-- the name as it stands in the game, one table entry per character
local function name(object)
	local out = {}
	local length, room = peek("u", object, AT.length) or 0, peek("u", object, AT.room) or 0
	for i = 0, math.min(length, 64) - 1 do
		local code
		if room > 3 then code = peek("u", object, AT.name, 4 * i) else code = peek("u", object, AT.name + 4 * i) end
		out[#out + 1] = A.utf8(code or 63)
	end
	return out
end

-- the colours of the mech; nil when a profile or a pilot gets the name
local function colour(object)
	if (peek("u", object, AT.mech) or 0) == 0 then return nil end
	return A.game.palette_name(peek("d", object, AT.colour) or 0)
end

local function spoken(sign)
	if SIGNS[sign] then return A.text("char_" .. SIGNS[sign]) end
	if sign:match("^%u$") then return A.text("capital", sign) end
	return sign
end

--[[
	Where each character is on the game's keyboard: the key, whether Shift or
	the second sign is needed, or its place in the key's list of accents.
--]]
local function sign(...)
	local s = peek("s", ...)
	-- the keyboard stores its signs in one byte each, typed text is UTF-8
	if s and #s == 1 and s:byte() >= 0x80 then return A.utf8(s:byte()) end
	return s
end

local function find_keys(object)
	local places = {}
	local first, last = peek("u", object, AT.keys), peek("u", object, AT.keys_end)
	if not first or not last then return places end
	for i = 0, math.min((last - first) / AT.key_size, 60) - 1 do
		local key = first + i * AT.key_size
		local main, second = sign(key), sign(key, AT.second_sign)
		if main and #main == 1 then
			places[main] = places[main] or { key = i }
			if main:match("%l") then places[main:upper()] = { key = i, shift = true } end
			if second and second ~= "" and not places[second] then places[second] = { key = i, second = true } end
			local from, to = peek("u", key, AT.accents), peek("u", key, AT.accents_end)
			for n = 0, (from and to) and math.min((to - from) / AT.choice_size, 20) - 1 or -1 do
				local accent = sign(from + n * AT.choice_size)
				if accent and accent ~= "" and not places[accent] then places[accent] = { key = i, accent = n } end
			end
		end
	end
	return places
end

-- ------------------------------------------------------------- typing

-- the name as it will be when everything typed has arrived in the game
local function typed_name(object)
	local signs = name(object)
	local length = #signs
	for _, place in ipairs(queue) do
		local done = place.length and place.length ~= length
		if place.delete and not done then
			signs[#signs] = nil
		elseif place.sign and not done then
			signs[#signs + 1] = place.sign
		end
	end
	return signs
end

function T.typed(text)
	local object = window()
	if not object then return end
	T.places = T.places or find_keys(object)
	for sign in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
		local place = sign == " " and { button = "y" } or T.places[sign]
		if #typed_name(object) >= (peek("d", object, AT.longest) or 14) then
			A.speech.answer(A.text("name_full"))
			return
		elseif not place then
			A.speech.answer(A.text("sign_not_allowed", spoken(sign)))
		else
			typed_since = true
			queue[#queue + 1] = { sign = sign, button = place.button, key = place.key, shift = place.shift,
				second = place.second, accent = place.accent }
			if A.config.echo then A.speech.answer(spoken(sign)) end
		end
	end
end

local function read_name(object)
	local signs = typed_name(object)
	if #signs == 0 then return A.text("name_empty") end
	return table.concat(signs)
end

-- one character after another, each when the one before is done
local function tick()
	local object = window()
	if not object then
		queue, waiting, accept, T.places = {}, nil, false, nil
		return
	end
	if waiting then
		-- the key is held until the game opens its list of accents
		local open = peek("u", object, AT.choices) ~= peek("u", object, AT.choices_end)
		if waiting.step == "open" and open then
			for _ = 1, waiting.accent do A.pad.press("right") end
			waiting.step = "choose"
		elseif waiting.step == "choose" and not A.pad.busy() then
			A.pad.let_go("a")
			waiting = nil
		elseif waiting.step == "open" and A.now() - waiting.since > 2 then
			A.pad.let_go("a")
			waiting = nil
		end
		return
	end
	if A.pad.busy() then return end
	if queue[1] and queue[1].length then table.remove(queue, 1) end
	local place = queue[1]
	if not place then
		if accept then
			accept = false
			A.pad.press("x")
			A.screens.expect_answer(0.8)
		end
		return
	end
	place.length = #name(object)
	if place.button then
		A.pad.press(place.button)
	elseif A.native.name_key(object, place.key, place.shift, place.second) then
		if place.accent then
			waiting = { step = "open", accent = place.accent, since = A.now() }
			A.pad.hold("a")
		else
			A.pad.press("a")
		end
	end
end
T.tick = tick

--[[
	While a name is typed the letters belong to the name. The keys of the mod
	that are no letters go on working.
--]]
function T.key(code, shift, alt)
	local K = A.keys.codes
	local object = window()
	if not object then return false end
	if alt then
		-- nothing here; signs made with the right Alt key arrive as text
	elseif code == K.Enter then
		accept = true
	elseif code == K.Escape then
		queue = {}
		A.pad.press("b")
		A.screens.expect_answer(0.8)
	elseif code == K.Backspace then
		local late = typed_since and A.now() - deleted_at < LATE
		deleted_at = A.now()
		if late then return true end
		typed_since = false
		local signs = typed_name(object)
		if #signs == 0 then
			A.speech.answer(A.text("name_empty"))
		else
			A.speech.answer(A.text("deleted", spoken(signs[#signs])))
			queue[#queue + 1] = { button = "rt", delete = true }
		end
	elseif code == K.Up or code == K.Down then
		A.speech.answer(read_name(object))
	elseif code == K.Left or code == K.Right then
		if colour(object) then
			A.pad.press(code == K.Left and "lb" or "rb")
		else
			A.speech.answer(read_name(object))
		end
	elseif code < 0x20 or code == 0x7f or code >= 0x40000000 then
		return false               -- function keys and the like go to the game
	end
	return true
end

A.screens.register {
	id = "name",
	order = 50,
	find = function()
		local view = A.scene.front
		if not view or view.class ~= "OnScreenRename" then return nil end
		return { key = view.object, view = view }
	end,
	intro = function(context)
		-- typed characters come through the loader, as for its own text fields
		local root = sdlext.getUiRoot()
		if root and (not catcher or catcher.parent ~= root) then
			catcher = Ui():addTo(root)
			function catcher:textinput(text)
				if not window() then return false end
				A.try("typing", T.typed, text)
				return true
			end
		end
		if root then root:setfocus(catcher) end
		A.keys.typing = T.key
		local object = context.view.object
		return {
			context.view.title or A.text("window"),
			read_name(object),
			colour(object) or "",
			A.text(colour(object) and "hint_name_mech" or "hint_name"),
		}
	end,
	-- the colours are said when they change
	focus = function(context) return "name", nil, colour(context.view.object) end,
	left = function()
		A.keys.typing = nil
		local root = sdlext.getUiRoot()
		if root and root.focuschild == catcher then root:setfocus(nil) end
	end,
	buffers = function(context)
		return { { key = "item", label = A.text("buffer_item"), lines = { read_name(context.view.object) }, bound = true } }
	end,
}
