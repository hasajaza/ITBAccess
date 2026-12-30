--[[
	Presses for the game, sent the way a controller sends them.

	The game has a controller mode in which every menu has a focus and the
	battle has a tile cursor. The mod uses it, so what a key does is always
	the game's own action with all the game's own rules.

	Presses are spread over several frames, as with a real button: the game
	looks at its input once per frame and must see the button down and up.
--]]
local A = ...

local P = {}
A.pad = P

local BUTTONS = {
	a = 0, b = 1, x = 2, y = 3, back = 4, guide = 5, start = 6, ls = 7, rs = 8, lb = 9, rb = 10,
	up = 11, down = 12, left = 13, right = 14,
}
local TRIGGERS = { lt = 4, rt = 5 }

local DOWN_FRAMES, GAP_FRAMES = 2, 2

local queue, current = {}, nil
P.held = {}

local function send(button, down)
	local number = BUTTONS[button]
	if number then
		A.native.button(number, down)
	else
		A.native.axis(TRIGGERS[button], down and 32767 or 0)
	end
end

function P.ready()
	return A.native.ready and A.native.reading
end

--[[
	The first press outside controller mode only changes the mode and does
	nothing else. The mode is therefore changed first.
--]]
function P.ensure_mode()
	if not P.ready() then return false end
	if A.native.mode() ~= 2 then A.native.mode("controller") end
	return true
end

-- done, optional, is called once the press is over
function P.press(button, done)
	if not P.ready() then return false end
	queue[#queue + 1] = { button = button, done = done }
	return true
end

function P.busy()
	return current ~= nil or #queue > 0
end

-- keeps a button down until let_go
function P.hold(button)
	if not P.ensure_mode() or P.held[button] then return end
	P.held[button] = true
	send(button, true)
end

function P.let_go(button)
	if not P.held[button] then return end
	P.held[button] = nil
	send(button, false)
end

function P.let_go_all()
	for button in pairs(P.held) do send(button, false) end
	P.held = {}
end

function P.tick()
	if current then
		current.frames = current.frames - 1
		if current.frames > 0 then return end
		if current.down then
			send(current.button, false)
			current.down, current.frames = false, GAP_FRAMES
			return
		end
		local done = current.done
		current = nil
		if done then A.try("pad", done) end
	end
	if #queue == 0 then return end
	current = table.remove(queue, 1)
	P.ensure_mode()
	send(current.button, true)
	current.down, current.frames = true, DOWN_FRAMES
end
