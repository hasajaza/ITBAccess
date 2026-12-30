--[[
	ITB Access: screen reader access for Into the Breach, with JAWS and NVDA.

	This file only describes the mod to the mod loader and starts it. The
	work is done by the modules in itb_access, which are put together in
	itb_access/main.lua.
--]]
local mod = {
	id = "itb_access",
	name = "ITB Access",
	version = "3.0.0-beta1",
	modApiVersion = "2.9.2",
	gameVersion = "1.2.88",
	description = "Reads the game aloud through JAWS or NVDA and makes it playable with the keyboard.",
	dependencies = {},
}

function mod:init()
	local A = {
		id = self.id,
		version = self.version,
		scripts = self.scriptPath .. "itb_access/",
		resources = self.resourcePath,
	}

	-- Every module file receives A and adds its own part to it.
	function A.part(name)
		local chunk, problem = loadfile(A.scripts .. name .. ".lua")
		if not chunk then
			error("ITB Access: " .. tostring(problem), 0)
		end
		return chunk(A)
	end

	ITBAccess = A
	A.part("main")
	A.start()
end

function mod:load(options, version)
end

return mod
