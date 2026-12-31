--[[
	The keyboard.

	Every function of the mod is an action with a name, a key and a layer.
	Layers are asked from top to bottom which of them wants a key:

	  global   repeat, silence, settings: on every screen, also while typing
	  own      the mod's own lists; keeps every key while one is open
	  screen   whatever the screen in front offers
	  game     keys nobody took go on to the game, untouched

	Rules:
	  - a key the game uses is never taken. If the player gives the game a
	    key of the mod, the game wins and the mod says so;
	  - a key is taken together with its release, so the game never sees half
	    of a press;
	  - while the game or the loader takes text, only the global keys work.
--]]
local A = ...

local K = { actions = {}, layers = {}, clashes = {}, capture = nil }
A.keys = K

-- ---------------------------------------------------------------- names

local codes = {
	Enter = 0x0D, Escape = 0x1B, Backspace = 0x08, Tab = 0x09, Space = 0x20, Delete = 0x7F,
	Insert = 0x40000049, Home = 0x4000004A, PageUp = 0x4000004B, End = 0x4000004D, PageDown = 0x4000004E,
	Right = 0x4000004F, Left = 0x40000050, Down = 0x40000051, Up = 0x40000052,
	Pause = 0x40000048, Menu = 0x40000065,
	Comma = 0x2C, Minus = 0x2D, Period = 0x2E, Slash = 0x2F, Semicolon = 0x3B, Equals = 0x3D,
	LeftBracket = 0x5B, Backslash = 0x5C, RightBracket = 0x5D, Quote = 0x27, Backquote = 0x60,
}
for i = 1, 12 do codes["F" .. i] = 0x40000039 + i end
for c in ("abcdefghijklmnopqrstuvwxyz"):gmatch(".") do codes[c:upper()] = c:byte() end
for c in ("0123456789"):gmatch(".") do codes[c] = c:byte() end

local names = {}
for name, code in pairs(codes) do names[code] = name end
K.codes, K.names = codes, names

-- how the names are spoken
local spoken = {
	PageUp = "Page Up", PageDown = "Page Down", Up = "Up arrow", Down = "Down arrow",
	Left = "Left arrow", Right = "Right arrow", LeftBracket = "Left bracket", RightBracket = "Right bracket",
}

-- keys the mod must not offer: Windows, Steam, screen readers, the game
local forbidden = {
	F8 = true, F9 = true, F11 = true, F12 = true, Insert = true, Escape = true, Backquote = true,
	["Alt+Tab"] = true, ["Alt+F4"] = true, ["Alt+Space"] = true, ["Alt+Escape"] = true, ["Alt+Enter"] = true,
	F4 = true, ["Shift+F4"] = true, ["Alt+Shift+F4"] = true, ["Alt+Shift+Tab"] = true,
}

function K.parse(text)
	local key = { shift = false, alt = false }
	for part in tostring(text or ""):gmatch("[^%+]+") do
		if part == "Shift" then key.shift = true
		elseif part == "Alt" then key.alt = true
		else key.code = codes[part] end
	end
	if not key.code then return nil end
	key.text = K.format(key.code, key.shift, key.alt)
	return key
end

function K.format(code, shift, alt)
	return (alt and "Alt+" or "") .. (shift and "Shift+" or "") .. (names[code] or "?")
end

function K.speakable(text)
	if not text then return A.text("key_none") end
	local out = {}
	for part in text:gmatch("[^%+]+") do out[#out + 1] = spoken[part] or part end
	return table.concat(out, " ")
end

-- -------------------------------------------------------------- actions

--[[
	def.id       name in the settings file
	def.layer    "global", "own" or "screen"
	def.key      default key, for example "Alt+Down"
	def.text     id of its description
	def.where    function, true where it works; missing means everywhere
	def.run      what it does; gets true while the key is held down
	def.repeats  true when holding the key repeats it
	def.fixed    true when the player cannot change the key
	def.shared   true when the game has a use for the key as well, which only
	             changes what is shown: the key then goes on to the game
--]]
function K.define(def)
	K.actions[#K.actions + 1] = def
	return def
end

function K.key_of(def)
	local own = A.config.keys[def.id]
	if own and not def.fixed then
		local key = K.parse(own)
		if key then return key end
	end
	return K.parse(def.key)
end

--[[
	The game's own key settings, as key number to a list of names. Holds
	the first and the second set of keys.
--]]
function K.game_keys()
	local out = {}
	local function add(set)
		if type(set) ~= "table" then return end
		for index, code in pairs(set) do
			if type(code) == "number" and code > 0 and type(index) == "number" then
				out[code] = out[code] or index
			end
		end
	end
	if A.native.reading then
		local first, second = {}, {}
		for index, key in ipairs(A.game.hotkeys()) do first[index], second[index] = key[1], key[2] end
		add(first)
		add(second)
	elseif type(Settings) == "table" then
		add(Settings.hotkeys)
		add(Settings.hotkeys2)
	end
	return out
end

--[[
	In menus the game only reacts to the keys for mute and full screen. The
	others work in battle, so a menu action may share their letter.
--]]
function K.game_key_counts(def, index)
	return not def.menu or index == 1 or index == 23
end

-- the game's own words for what one of its keys does
function K.game_key_name(index)
	local key = A.native.reading and A.game.hotkeys()[index]
	return key and key.name and A.game_text(key.name .. "_Title") or A.text("game_function")
end

--[[
	Works out which key belongs to which action. Called at the start, after
	a change in the mod's settings and after a change in the game's.
--]]
function K.rebuild()
	local taken = K.game_keys()
	K.clashes = {}
	for _, def in ipairs(K.actions) do
		local key = K.key_of(def)
		def.now = key
		if key and not key.alt and not def.fixed and taken[key.code]
			and K.game_key_counts(def, taken[key.code]) then
			def.now = nil
			K.clashes[#K.clashes + 1] = { key = key.text, def = def, index = taken[key.code] }
		end
	end
end

-- ---------------------------------------------------------- key presses

local held, consumed, pressed = {}, {}, {}
local closing = {}            -- the key that has closed the console, until it is let go
local HOLD_GAP = 1.2          -- seconds after which a press counts as new
local QUICK = 0.35            -- screen readers may let go of a held key each time

--[[
	Which modifier keys are down. The key events tell it in the right order,
	even when Alt is let go before the game has looked at the arrow pressed
	with it. A release is missed when the player leaves the window with Alt
	and Tab, so Windows is asked whether a key that seems to be held for
	longer really is.
--]]
local LEFT_CTRL, LEFT_SHIFT, LEFT_ALT = 0x400000E0, 0x400000E1, 0x400000E2
local RIGHT_CTRL, RIGHT_SHIFT, RIGHT_ALT = 0x400000E4, 0x400000E5, 0x400000E6
local MODIFIERS = {
	[LEFT_CTRL] = true, [LEFT_SHIFT] = true, [LEFT_ALT] = true, [0x400000E3] = true,
	[RIGHT_CTRL] = true, [RIGHT_SHIFT] = true, [RIGHT_ALT] = true, [0x400000E7] = true,
}
local down = {}               -- modifier code = time it went down
local LONG = 1.0

local function is_down(left, right, really)
	for _, code in ipairs({ left, right }) do
		if down[code] and not really and A.now() - down[code] > LONG then down[code] = nil end
	end
	return down[left] ~= nil or down[right] ~= nil
end

-- shift, alt, ctrl
function K.modifiers()
	local shift, ctrl, alt = true, true, true
	if A.native.ready then shift, ctrl, alt = A.native.modifiers() end
	shift = is_down(LEFT_SHIFT, RIGHT_SHIFT, shift)
	ctrl = is_down(LEFT_CTRL, RIGHT_CTRL, ctrl)
	alt = is_down(LEFT_ALT, RIGHT_ALT, alt)
	-- the right Alt key of many keyboards reports itself as Ctrl and Alt
	if ctrl and down[LEFT_CTRL] and down[RIGHT_ALT] and not down[RIGHT_CTRL] then ctrl = false end
	return shift, alt, ctrl
end

local function matches(def, layer, code, shift, alt)
	local key = def.now
	return def.layer == layer and key and key.code == code and key.shift == shift and key.alt == alt
		and (def.where == nil or def.where())
end

function K.find(layer, code, shift, alt)
	for _, def in ipairs(K.actions) do
		if matches(def, layer, code, shift, alt) then return def end
	end
	return nil
end

-- Which key was pressed goes to the log, which tells what became of it. While
-- a name is typed it does not.
local function write_down(code)
	if K.typing or K.text_entry() then return end
	local shift, alt, ctrl = K.modifiers()
	local name = names[code] or A.native.ready and A.native.key_name(code) or tostring(code)
	if not MODIFIERS[code] then
		name = (ctrl and "Ctrl+" or "") .. (alt and "Alt+" or "") .. (shift and "Shift+" or "") .. name
	end
	A.log("key: %s", name)
end

function K.press(code)
	local now = A.now()
	if MODIFIERS[code] then
		-- one of them alone can be a key of the game, as Left Shift is
		if not down[code] and not A.console.is_open() then
			K.last_code, K.last_code_at = code, now
			write_down(code)
		end
		down[code] = down[code] or now
		return false
	end
	local again = held[code] ~= nil and now - held[code] < HOLD_GAP
	held[code] = now
	-- again: the key is held down and repeats itself
	K.again = again or now - (pressed[code] or -100) < QUICK
	pressed[code] = now
	if not again then closing[code] = nil end
	if closing[code] then return true end
	if A.console.is_open() then
		local taken = A.console.key(code, again)
		consumed[code], closing[code] = taken or nil, taken or nil
		return taken
	end
	if not again then
		K.last_code, K.last_code_at = code, now
		write_down(code)
	end

	-- the game waits for one of its own keys to be chosen
	if A.hotkeys.waiting() then
		consumed[code] = nil
		A.game_key_at = now
		return false
	end

	local shift, alt, ctrl = K.modifiers()

	-- waiting for the player to choose a new key
	if K.capture then
		consumed[code] = true
		if not again then A.try("key choice", K.capture, code, shift, alt, ctrl) end
		return true
	end

	local def = nil
	if not ctrl then
		def = K.find("global", code, shift, alt)
		if not def then
			if A.list and A.list.is_open() then
				consumed[code] = true
				A.pressed_at = now
				if not again or A.list.repeats(code) then A.try("list", A.list.key, code, shift, alt) end
				return true
			end
			-- a name is being typed: the letters belong to it
			if K.typing then
				local ok, taken = A.try("typing", K.typing, code, shift, alt)
				if ok and taken then
					consumed[code] = true
					A.pressed_at = now
				end
				return ok and taken
			end
			if not K.text_entry() then def = K.find("screen", code, shift, alt) end
		end
	end
	if not def then
		consumed[code] = nil
		A.game_key_at = now
		-- another window will be in front: the steps that are left were not meant for it
		if code == codes.Escape then A.walk.stop() end
		return false
	end

	consumed[code] = not def.shared or nil
	A.pressed_at = now
	if not again or def.repeats then A.try("key " .. def.id, def.run, again) end
	return not def.shared
end

function K.release(code)
	if MODIFIERS[code] then
		down[code] = nil
		return false
	end
	held[code] = nil
	if consumed[code] then
		consumed[code] = nil
		return true
	end
	return false
end

-- After the window was left: releases that happened elsewhere never arrive.
function K.forget()
	held, consumed, down = {}, {}, {}
end

-- True while a text field of the game or the loader has the keyboard.
function K.text_entry()
	if A.native.typing and A.native.typing() then return true end
	local root = sdlext.getUiRoot()
	local focus = root and root.focuschild
	-- every text field of the loader has a caret, whatever its class
	return focus ~= nil and focus.setCaret ~= nil and focus.visible ~= false
end

-- True for the keys that write something, for Tab and for Backspace. The others
-- may belong to the screen reader.
function K.is_plain(code)
	return code ~= nil and (code >= 0x20 and code < 0x7F or code == codes.Tab or code == codes.Backspace)
end

-- when the player last pressed a key, one of the mod's or one of the game's
function K.last_press()
	return math.max(A.pressed_at or -100, A.game_key_at or -100)
end

-- What changes on the screen right after a key press is the answer to it.
function K.just_pressed(seconds)
	return A.now() - K.last_press() < (seconds or 0.8)
end

function K.is_forbidden(text)
	return forbidden[text] == true
end

-- All actions that work at this moment, for the key list.
function K.active(layer)
	local out = {}
	for _, def in ipairs(K.actions) do
		if (layer == nil or def.layer == layer) and def.now and (def.where == nil or def.where()) then
			out[#out + 1] = def
		end
	end
	return out
end
