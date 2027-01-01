--[[
	Settings of the mod, kept in itb_access_settings.lua beside the game's
	own settings in Documents, My Games, Into The Breach.
--]]
local A = ...

local FILE = "itb_access_settings.lua"

local defaults = {
	engine = "auto",          -- auto, JAWS, NVDA or SAPI5
	windows_voice = true,     -- speak with Windows when no reader runs
	voice_rate = 60,          -- Windows voice only, 0 to 100
	braille = false,
	echo = true,              -- say letters while a name is typed
	positions = true,         -- "3 of 9"
	hints = true,             -- which keys work, once per screen and session
	talk = true,              -- say the remarks of pilots and CEOs
	game_language = true,     -- the mod's own messages in the language of the game
}

local C = { keys = {} }       -- keys: action name = key name, changes only
A.config = C

for name, value in pairs(defaults) do C[name] = value end

function C.load()
	local ok, problem = pcall(sdlext.config, FILE, function(stored)
		for name, value in pairs(defaults) do
			if type(stored[name]) == type(value) then C[name] = stored[name] end
		end
		if type(stored.keys) == "table" then
			for action, key in pairs(stored.keys) do
				if type(action) == "string" and type(key) == "string" then C.keys[action] = key end
			end
		end
	end)
	if not ok then A.log("settings could not be read: %s", tostring(problem)) end
end

function C.save()
	local ok, problem = pcall(sdlext.config, FILE, function(stored)
		for name in pairs(defaults) do stored[name] = C[name] end
		stored.keys = {}
		for action, key in pairs(C.keys) do stored.keys[action] = key end
	end)
	if not ok then A.log("settings could not be saved: %s", tostring(problem)) end
	return ok
end

function C.set(name, value)
	C[name] = value
	return C.save()
end
