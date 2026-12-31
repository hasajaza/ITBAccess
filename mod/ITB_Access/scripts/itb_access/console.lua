--[[
	The game and the mod loader have a console for developers. The key left of
	1, right below Escape, opens it, and from then on it takes every key: no
	unit can be chosen, the turn cannot be ended and no window answers. On the
	screen it covers half of the picture. A player who does not see it has to
	be told, and needs a way out that does not depend on the keyboard layout.

	The loader counts the presses of that key on its own and goes wrong with
	Shift and Enter, which closes the console for the loader only. What counts
	is the game: it holds the keys back.
--]]
local A = ...
local G, K = A.game, A.keys

local C = {}
A.console = C

-- A key that is held down opens and closes the console many times a second.
local SETTLED = 0.25
-- Somebody who types does not pause for as long as this.
local TYPING = 2

local loader_says = nil        -- the loader's own function
local told = false
local was, since = false, 0
local last_key = -100

function C.is_open()
	local open = G.console_open()
	if open == nil and loader_says then open = loader_says() end
	return open == true
end

function C.start()
	loader_says = sdlext.isConsoleOpen
	sdlext.isConsoleOpen = C.is_open
end

function C.stop()
	if loader_says then sdlext.isConsoleOpen = loader_says end
end

local function is_function_key(code)
	return code >= K.codes.F1 and code <= K.codes.F12
end

-- A press while the console is open. Returns true when the key is used up.
function C.key(code, again)
	local now = A.now()
	local pause = now - last_key
	last_key = now
	if code == K.codes.Escape then
		if not again and A.native.ready then
			A.native.key(K.codes.Backquote, true)
			A.native.key(K.codes.Backquote, false)
		end
		return true
	end
	if told and not again and code ~= K.codes.Backquote and (is_function_key(code) or pause > TYPING) then
		A.speech.answer(A.text("console_open"))
	end
	return false
end

function C.tick()
	local now, open = A.now(), C.is_open()
	if open ~= was then was, since = open, now end
	if open == told or now - since < SETTLED then return end
	told, last_key = open, now
	A.log("console: %s", open and "open" or "closed")
	A.speech.answer(A.text(open and "console_open" or "console_closed"))
end
