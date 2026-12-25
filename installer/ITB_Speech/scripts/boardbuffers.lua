-- ITB Access - the review buffers of the fight (2.16.0)
--
--     "study the logs and than do the fighting screen"
--
-- Six buffers: the tile under the cursor, the threats, the enemies, your
-- units, the selected unit with its weapons, and the mission. The lines
-- are board.lua's; this file holds the keys and nothing else.
--
-- THE KEYS ARE NOT QUITE THE ONES ON THE MAP, because the board was using
-- some of them first and what works stays:
--
--     Page Down / Up     next / previous line
--     End / Home         next / previous buffer
--
--   Ctrl with the arrows still jumps the cursor four tiles. While a weapon
--   is armed, a move is being chosen or mechs are being landed, Page Down
--   and Up go on stepping through the legal tiles as they always have, and
--   the lines are on Ctrl with Page Down and Up instead. Those work at any
--   other time too. End and Home change buffer always.
--
-- The game binds none of these four. End and Home are in his mission logs
-- from October, arriving once for each press.

ITBBoardBuffers = {}

local function busy()
	local on = false
	pcall(function() on = ITBDeploy ~= nil and ITBDeploy.ready() and true or false end)
	if on then return true end
	pcall(function() on = ITBWeapons ~= nil and ITBWeapons.isActive() and true or false end)
	return on
end

local function map(keycode)
	local K = SDLKeycodes
	if keycode == K.END then return nil, 1, "End" end
	if keycode == K.HOME then return nil, -1, "Home" end
	if keycode ~= K.PAGEDOWN and keycode ~= K.PAGEUP then return nil end

	local step = (keycode == K.PAGEDOWN) and 1 or -1
	local name = (step == 1) and "Page Down" or "Page Up"
	local ok, ctrl = pcall(function() return sdlext.isCtrlDown() end)
	if ok and ctrl == true then return step, nil, "Ctrl " .. name end
	if busy() then return nil end
	return step, nil, name
end

local set = nil

local function build()
	set = ITBBuffers.new("fight")
	set.map = map
	set.stamp = function() return ITBBoard.stamp() end
	set:add({ key = "tile", label = "Tile", bound = true,
		build = function(p) return ITBBoard.tileLines(p) end })
	set:add({ key = "threats", label = "Threats",
		build = function() return ITBBoard.threatLines() end })
	set:add({ key = "enemies", label = "Enemies",
		build = function() return ITBBoard.enemyLines() end })
	set:add({ key = "units", label = "Your units",
		build = function() return ITBBoard.ownLines() end })
	set:add({ key = "selected", label = "Selected unit",
		build = function() return ITBBoard.selectedLines() end })
	set:add({ key = "mission", label = "Mission",
		build = function() return ITBBoard.missionLines() end })
end

-- Is this one of the keys, right now? Cheap, and asked before anything else.
function ITBBoardBuffers.wants(keycode)
	local step, change = map(keycode)
	return step ~= nil or change ~= nil
end

function ITBBoardBuffers.key(keycode)
	if ITBBuffers == nil or ITBBoard == nil or ITBBoard.linesFrom == nil then
		return false
	end
	if set == nil then build() end
	return ITBBuffers.key(set, keycode, function()
		local p = ITBBoard.cursorPoint()
		return p.x .. "," .. p.y, "tile", p
	end)
end

return ITBBoardBuffers
