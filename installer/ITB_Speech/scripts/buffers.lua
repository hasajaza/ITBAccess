-- ITB Access - review buffers (2.14.0)
--
--     "look at say the spire for slay the spire 1 and 2 on github: they
--      have a very good way to represent buffer item by pressing on ctrl
--      and up and down arrow to read the diffrent buffer items"
--
-- The design is Bradley Renshaw's, from Say the Spire: a buffer is a named
-- list of short lines about whatever has the focus. The plain arrows move
-- the focus, as they always have. Ctrl and the arrows READ:
--
--     Ctrl + Down / Up       next / previous line of this buffer
--     Ctrl + Right / Left    next / previous buffer
--     Page Down / Page Up    the same as Ctrl + Down / Up (2.14.1)
--
-- The code is this mod's own; what is kept is how it behaves:
--   - the lines are built when they are asked for, never every frame;
--   - moving the focus goes back to the focused thing's own buffer;
--   - buffers wrap round, lines do not: at either end the line is
--     said again, which is how you hear that it is the end;
--   - a buffer with nothing to offer right now is skipped.
--
-- READING IS ALL IT DOES. No click, no hover, no screen capture. Left Ctrl
-- is the game's INFO_OVERLAY key, so while these keys are down the picture
-- may not be the usual one, and anything read off it could be wrong.
--
-- One screen at a time: a screen makes a set, adds its buffers, and hands
-- its key presses to ITBBuffers.key. The island map was the first, the
-- mech screen (2.15.0) the second and the fight (2.16.0) the third. The
-- rest share one, in screenbuffers.lua (2.17.0).

ITBBuffers = {}

local Set = {}
Set.__index = Set

function ITBBuffers.new(owner)
	return setmetatable({ owner = owner, list = {}, at = nil, visit = nil }, Set)
end

--[[
	def.key      its name in code
	def.label    its name out loud
	def.build    function(ctx) returning a list of lines
	def.enabled  function(ctx), optional; missing means always
	def.bound    true when it describes the focused thing, so its place is
	             forgotten when the focus moves
	def.live     true to rebuild on every press rather than on arrival
	def.empty    what to say when it has no lines
--]]
function Set:add(def)
	def.pos, def.heard, def.items = 1, false, nil
	self.list[#self.list + 1] = def
	return def
end

local function isOn(b, ctx)
	if b.enabled == nil then return true end
	local ok, on = pcall(b.enabled, ctx)
	return ok and on == true
end

--[[
	The place is kept by the LINE, not by its number. A region's panel can
	arrive between two presses and add a line above the one just read; the
	number would then point at a line already heard.
--]]
local function rebuild(self, b, ctx)
	local was = b.items and b.items[b.pos] or nil
	local ok, got = pcall(b.build, ctx)
	if not ok then
		LOGF("ITB Buffers: %s, %s could not be built: %s", self.owner,
			b.key, tostring(got))
		got = nil
	end
	local items = {}
	if type(got) == "table" then
		for _, line in ipairs(got) do
			if type(line) == "string" and line ~= "" then
				-- A region with no name yet is "the region at the left".
				items[#items + 1] = (line:gsub("^%l", string.upper))
			end
		end
	end
	b.items = items
	b.stamp = self.now
	if was ~= nil and items[b.pos] ~= was then
		for i, line in ipairs(items) do
			if line == was then b.pos = i break end
		end
	end
	if b.pos > #items then b.pos = #items end
	if b.pos < 1 then b.pos = 1 end
end

--[[
	The focus has moved. key names the focused thing's own buffer, or nil
	when it has none. Its first line is what the screen has just said out
	loud, so it counts as heard and Ctrl + Down carries on from there.

	unheard (2.15.0) is for a screen whose stops do not say that line: on
	the mech screen "Weapon 1, upgrade 2" belongs to the Weapon 1 buffer,
	and the first press has to say which weapon that is.
--]]
function Set:bind(visit, key, ctx, unheard)
	if self.visit == visit then return end
	self.visit, self.at = visit, nil
	for i, b in ipairs(self.list) do
		if b.bound then b.pos, b.heard, b.items = 1, false, nil end
		if key ~= nil and b.key == key and isOn(b, ctx) then
			self.at = i
			b.heard = not unheard
		end
	end
end

function Set:current(ctx)
	local b = self.at and self.list[self.at] or nil
	if b ~= nil and isOn(b, ctx) then return b end
	for i, other in ipairs(self.list) do
		if isOn(other, ctx) then
			self.at = i
			return other
		end
	end
	return nil
end

local function speak(self, b, withLabel)
	local line = b.items[b.pos]
	if line == nil then
		ITBSpeech.say(b.empty or (b.label .. " is empty."))
		LOGF("ITB Buffers: %s, %s is empty", self.owner, b.key)
		return
	end
	b.heard = true
	ITBSpeech.say(withLabel and (b.label .. ". " .. line) or line)
	LOGF("ITB Buffers: %s, %s, %s %d of %d: %s", self.owner,
		self.pressed or "?", b.key, b.pos, #b.items, line)
end

--[[
	2.16.0: a set may carry a stamp, a function whose answer changes when
	anything its buffers read has changed. A buffer is then built again when
	the stamp is new, and kept when it is not. Without one a buffer is built
	when it is entered, and on every press if it is live.
--]]
local function stale(self, b)
	if b.live or b.items == nil then return true end
	return self.stamp ~= nil and b.stamp ~= self.now
end

function Set:moveItem(step, ctx)
	local b = self:current(ctx)
	if b == nil then ITBSpeech.say("Nothing to review here.") return end
	if stale(self, b) then rebuild(self, b, ctx) end

	-- A buffer nobody has heard yet starts at its first line.
	if not b.heard then speak(self, b, true) return end

	local to = b.pos + step
	if to >= 1 and to <= #b.items then b.pos = to end
	speak(self, b, false)
end

function Set:moveBuffer(step, ctx)
	local n = #self.list
	if self:current(ctx) == nil then
		ITBSpeech.say("Nothing to review here.")
		return
	end
	for i = 1, n do
		local idx = ((self.at - 1 + i * step) % n) + 1
		if isOn(self.list[idx], ctx) then
			self.at = idx
			break
		end
	end
	local b = self.list[self.at]
	if self.stamp == nil or stale(self, b) then rebuild(self, b, ctx) end
	speak(self, b, true)
end

--[[
	2.14.1: CTRL + UP AND DOWN DO NOT ALWAYS ARRIVE.

	    "it's not working"

	His 25 December log, with JAWS speaking: every Ctrl + Left and Right
	reached this module, and not one Ctrl + Up or Down did. In their place
	came three PLAIN arrows inside a fifth of a second:

	    23:08:12  focus 4 of 17
	    23:08:12  focus 3 of 17
	    23:08:12  focus 4 of 17

	Ctrl + Up and Down are JAWS's own previous and next paragraph, so the
	likely reading is that JAWS takes them and types arrows of its own.
	Nothing in here can see a key that never came, and three plain arrows
	cannot be told from three real ones, so they are not guessed at.

	Page Up and Page Down read the lines too. They need no Ctrl, the game
	binds neither, and his 21 December session, also with JAWS, shows each
	press arriving once.

	The trace is for the next log: an arrow with no Ctrl, just after Ctrl
	went down, is what the paragraph above describes.
--]]
local ctrlDownAt = nil

local function noteLostCtrl(owner, keycode)
	if ctrlDownAt == nil then return end
	local ms = (os.clock() - ctrlDownAt) * 1000
	if ms > 1500 then return end
	LOGF("ITB Buffers: %s, arrow %s came WITHOUT Ctrl, %d ms after Ctrl "
		.. "went down", owner, tostring(keycode), ms)
end

--[[
	The keys most screens use: a step through the lines, or a change of
	buffer, and the name of the key for the log. Nothing for any other key.
--]]
function ITBBuffers.usualKeys(owner, keycode)
	local K = SDLKeycodes
	if keycode == K.PAGEDOWN then return 1, nil, "Page Down" end
	if keycode == K.PAGEUP then return -1, nil, "Page Up" end
	if keycode ~= K.ARROW_UP and keycode ~= K.ARROW_DOWN
		and keycode ~= K.ARROW_LEFT and keycode ~= K.ARROW_RIGHT then
		return nil
	end
	local okCtrl, down = pcall(function() return sdlext.isCtrlDown() end)
	if not okCtrl or down ~= true then
		noteLostCtrl(owner, keycode)
		return nil
	end
	if keycode == K.ARROW_DOWN then return 1, nil, "Ctrl Down" end
	if keycode == K.ARROW_UP then return -1, nil, "Ctrl Up" end
	if keycode == K.ARROW_RIGHT then return nil, 1, "Ctrl Right" end
	return nil, -1, "Ctrl Left"
end

-- A set with no buffers, for telling this module that Ctrl went down.
ITBBuffers.none = ITBBuffers.new("none")

--[[
	Returns true when the press was a buffer key. focus() is only called
	for one that is: it returns the visit number, the key of the focused
	thing's buffer or nil, and the context the builders are given.
--]]
function ITBBuffers.key(set, keycode, focus)
	local K = SDLKeycodes
	if keycode == K.CTRL_LEFT or keycode == K.CTRL_RIGHT then
		ctrlDownAt = os.clock()
		return false
	end

	local step, change, name
	-- 2.16.0: a set may have keys of its own. The fight does.
	if set.map ~= nil then step, change, name = set.map(keycode)
	else step, change, name = ITBBuffers.usualKeys(set.owner, keycode) end
	if step == nil and change == nil then return false end

	-- The loader's console scrolls on the page keys.
	local okCon, open = pcall(function() return sdlext.isConsoleOpen() end)
	if okCon and open == true then return false end

	set.pressed = name      -- for the log, which used to give only the line
	local ok, err = pcall(function()
		if set.stamp ~= nil then set.now = set.stamp() end
		local visit, key, ctx, unheard = focus()
		set:bind(visit, key, ctx, unheard)
		if step ~= nil then set:moveItem(step, ctx)
		else set:moveBuffer(change, ctx) end
	end)
	if not ok then
		LOGF("ITB Buffers: %s, the press failed: %s", set.owner, tostring(err))
		ITBSpeech.say("That could not be read.")
	end
	-- Taken either way: a failed reading must not turn into a move.
	return true
end

return ITBBuffers
