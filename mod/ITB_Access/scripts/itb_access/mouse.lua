--[[
	A click for the few buttons that a controller cannot reach.

	The game shows some buttons only while it is in mouse mode. This module
	goes into that mode, looks up where the game draws the button now, sends
	it a click there, and goes back to controller mode. The game does the
	rest, with the same code as for a real click. The pointer of Windows is
	not moved.
--]]
local A = ...

local M = { job = nil }
A.mouse = M

local LONGEST = 1.5          -- seconds to wait for the button to be drawn

--[[
	class   the game's name of the window
	button  text name of the button, as in "Button_Hangar_Reroll", or the
	        address of its object for one without a name
	done    optional, gets true when the click was sent
--]]
function M.press(class, button, done)
	if M.job or not A.pad.ready() then return false end
	A.native.mode("mouse")
	M.job = { class = class, button = button, done = done, since = A.now(), step = "find", wait = 2 }
	return true
end

function M.busy()
	return M.job ~= nil
end

local function find(job)
	local view = A.scene.view(job.class)
	for _, c in ipairs(view and view.controls or {}) do
		if (c.id == job.button or c.object == job.button) and c.enabled then return c end
	end
	return nil
end

local function finish(job, sent)
	M.job = nil
	A.pad.ensure_mode()
	if job.done then A.try("mouse", job.done, sent) end
end

function M.tick()
	local job = M.job
	if not job then return end
	-- the game looks at its input once per frame
	if job.wait > 0 then job.wait = job.wait - 1 return end

	if job.step == "find" then
		local c = find(job)
		if c then
			job.x, job.y = A.native.window_point(c.x + c.w / 2, c.y + c.h / 2)
			if not job.x then finish(job, false) return end
			A.native.mouse("move", job.x, job.y)
			job.step, job.wait = "down", 2
		elseif A.now() - job.since > LONGEST then
			finish(job, false)
		end
	elseif job.step == "down" then
		A.native.mouse("down", job.x, job.y)
		job.step, job.wait = "up", 2
	elseif job.step == "up" then
		A.native.mouse("up", job.x, job.y)
		job.step, job.wait = "away", 2
	elseif job.step == "away" then
		-- else the game goes on showing its explanation of the button
		A.native.mouse("move", 0, 0)
		job.step, job.wait = "end", 1
	else
		finish(job, true)
	end
end
