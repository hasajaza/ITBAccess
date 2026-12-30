--[[
	Loads the helper, native/itb_access.dll. It gives the mod four things
	the game's Lua cannot do: read what the interface draws, hand the game
	controller events, ask Windows for the modifier keys, and speak through
	Universal Speech.
--]]
local A = ...

local N = { ready = false, reading = false, problem = nil }
A.native = N

--[[
	Without the helper nothing can be spoken, and silence would explain
	nothing. A text opened in Notepad is read by every screen reader.
--]]
local function tell_in_notepad(why)
	pcall(function()
		local file = Directory.savedata():file("itb_access_problem.txt")
		file:write_string(A.text("problem_file", why))
		os.execute('start "" notepad.exe "' .. file:path():gsub("/", "\\") .. '"')
	end)
end

function N.start()
	local path = (A.resources .. "native/itb_access.dll"):gsub("/", "\\")
	local open, problem = package.loadlib(path, "luaopen_itb_access")
	if not open then
		N.problem = tostring(problem)
		A.log("helper not loaded: %s", N.problem)
		tell_in_notepad(N.problem)
		return false
	end
	local helper = open()
	for name, value in pairs(helper) do
		if N[name] == nil then N[name] = value end
	end
	N.ready = true
	A.log("helper %s loaded", tostring(helper.version))

	local installed, why = N.install()
	N.reading = installed
	if not installed then
		N.problem = tostring(why)
		A.log("the helper does not read the game: %s", N.problem)
	end
	return true
end

-- Lines the helper has written since the last call.
function N.collect_log()
	for _ = 1, 20 do
		local line = N.log()
		if not line then return end
		A.log("%s", line)
	end
end

-- True while the game takes letters for a name or another text.
function N.typing()
	return N.reading and A.game.typing()
end
