--[[
	Two keys of the game work everywhere: M switches the sound off and on, and
	F11 changes between a window and the whole screen. The game shows neither
	in words outside its options, so the mod says what is on now.
--]]
local A = ...
local G, K = A.game, A.keys

local T = {}
A.toggles = T

-- the number of the key in the game, what it changes, and its name in the options
local KEYS = {
	{ index = 1, now = G.muted, name = "Toggle_Mute" },
	{ index = 23, now = G.full_screen, name = "Toggle_Fullscreen" },
}

local function pressed(index)
	local key = G.hotkeys()[index]
	return key ~= nil and K.last_code ~= nil and (key[1] == K.last_code or key[2] == K.last_code)
end

function T.tick()
	for _, key in ipairs(KEYS) do
		local now = key.now()
		-- a change in the options is told by the options
		if key.was ~= nil and now ~= nil and now ~= key.was and pressed(key.index) then
			A.speech.answer((A.game_text(key.name) or "") .. ", " .. A.text(now and "on" or "off"))
		end
		if now ~= nil then key.was = now end
	end
end
