--[[
	The notice that comes in from the side when an achievement was earned. It
	lies over every screen, also over a battle, and goes by itself, so it is
	said as something that happened.
--]]
local A = ...

local P = { said = nil }
A.popups = P

local NAME_SIZE = 39         -- the font of the name

function P.tick()
	local view, title = A.scene.outside, A.game_text("Achievement_Header")
	if not view or not view.title or view.title ~= title then P.said = nil return end
	for _, t in ipairs(view.texts) do
		if t.size == NAME_SIZE then
			local name = A.clean(t.s)
			t.used = true                -- no text of the screen below
			if name ~= P.said then
				P.said = name
				A.speech.event(title .. " " .. name)
			end
			return
		end
	end
end

--[[
	When one of the game's own scripts fails, the game stops everything and
	shows a black page with the reason. Any key of the keyboard closes it, so
	all keys but the reading keys go on to the game here.
--]]
local ERROR_LENGTH = 0x89605c

A.screens.register {
	id = "game_error",
	order = 200,
	find = function()
		local length = A.native.get("u", ERROR_LENGTH) or 0
		return length > 0 and { key = length } or nil
	end,
	intro = function()
		local out = { A.text("game_error") }
		for _, t in ipairs(A.scene.outside and A.scene.outside.texts or {}) do A.lines(t.s, out) end
		return out
	end,
}
