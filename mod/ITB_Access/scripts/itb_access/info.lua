--[[
	The game's own information about the focused thing. With a controller it
	is shown as long as the left shoulder button is held. This module holds
	the button for a moment, reads what appears and lets go again.
--]]
local A = ...

local I = { waiting = nil }
A.info = I

local LONGEST = 0.7          -- seconds to wait for the box

-- What the boxes of the window in front say. Some windows have them drawn
-- outside of themselves, and their screen knows where.
local function shown(kind)
	local context = A.screens.context
	local view = context and (context.boxes or context.view) or A.scene.front
	return view and A.scene.box_lines(view, kind) or {}
end

-- kind: where the game shows several boxes at once, the one that is wanted,
-- "pilot", "weapon" or "tip". instead: lines that are read when the game has
-- nothing to say here
function I.read(kind, instead)
	if not A.pad.ready() then
		A.speech.answer(A.text("no_info"))
		return
	end
	if I.waiting then return end
	I.waiting = { started = A.now(), seen = 0, kind = kind, before = A.join(shown(kind)), instead = instead }
	A.pad.hold("lb")
end

--[[
	A box that was there before the button counts only when no other comes:
	some windows show one all the time and another one with the button.
--]]
function I.tick()
	local w = I.waiting
	if not w then return end
	local lines = shown(w.kind)
	local text = A.join(lines)
	if text ~= "" and text ~= w.before then w.seen = w.seen + 1 end
	-- one more frame, so that the box is complete
	if w.seen >= 2 or A.now() - w.started > LONGEST then
		I.waiting = nil
		A.pad.let_go("lb")
		if text == "" then text = A.join(w.instead or {}) end
		A.speech.answer(text ~= "" and text or A.text("no_info"))
	end
end
