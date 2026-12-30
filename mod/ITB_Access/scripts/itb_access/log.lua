--[[
	The log file of the mod: itb_access.log, beside the game's own log.txt
	in Documents, My Games, Into The Breach. It starts anew with every start
	of the game, and the one before is kept as itb_access_previous.log.

	Paths are never written to it, so it can be sent to somebody without
	giving away the name of the Windows account.
--]]
local A = ...

local LIMIT = 30000         -- lines per session
local waiting, written = {}, 0
local file, broken

local function open()
	if file or broken then return file end
	local ok = pcall(function()
		local folder = Directory.savedata()
		local f = folder:file("itb_access.log")
		-- the previous log is a convenience, so a failure here does not count
		pcall(function()
			if f:exists() then
				folder:file("itb_access_previous.log"):write_string(f:read_to_string())
			end
		end)
		f:write_string("")
		file = f
	end)
	if not ok then
		broken = true
		LOG("ITB Access: the log file itb_access.log cannot be written.")
	end
	return file
end

function A.log(format, ...)
	if written >= LIMIT then return end
	written = written + 1
	local ok, line = pcall(string.format, format, ...)
	if not ok then line = tostring(format) end
	if written == LIMIT then line = "The log is full, nothing more is written in this session." end
	waiting[#waiting + 1] = os.date("%H:%M:%S ") .. line .. "\r\n"
end

function A.flush_log()
	if #waiting == 0 then return end
	local text = table.concat(waiting)
	waiting = {}
	local f = open()
	if f then
		local ok = pcall(function() f:append(text) end)
		if not ok then file, broken = nil, true end
	end
end
