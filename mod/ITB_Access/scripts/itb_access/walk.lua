--[[
	Takes the focus of the game to a wanted place.

	The game knows only one step up, down, left or right. A list that goes
	round corners or on to the next page needs several of them. This module
	sends them one by one and looks after each where the game stands now, so
	a press that the game did not take, or a real controller in between,
	does no harm.
--]]
local A = ...

local W = { job = nil }
A.walk = W

local MOST = 24

--[[
	step   returns the next button, nil when the focus is where it should be,
	       and false as long as the game takes no presses
	done   optional, called on arrival
	goal   optional, the place the walk leads to, see W.goal
	A new walk takes the place of one that is still under way.
--]]
function W.to(step, done, goal)
	W.job = { step = step, done = done, goal = goal, presses = 0 }
end

--[[
	Where the walk under way leads to, nil without one. The focus of the game
	passes other places on the way. A list that goes by the game's focus
	counts a new press from the goal, so that two quick presses lead two
	entries on, wherever the focus is at that moment.
--]]
function W.goal()
	return W.job and W.job.goal
end

function W.busy()
	return W.job ~= nil
end

-- Runs something on arrival, or at once when no walk is under way. A key that
-- is pressed while the focus is still moving is meant for the place it goes to.
function W.after(f)
	local job = W.job
	if not job then f() return end
	local done = job.done
	job.done = function()
		if done then done() end
		f()
	end
end

function W.stop()
	W.job = nil
end

function W.tick()
	local job = W.job
	if not job or A.pad.busy() or A.mouse.busy() then return end
	local ok, button = A.try("walk", job.step)
	if not ok then W.job = nil return end
	if button == false then return end
	if button then
		job.presses = job.presses + 1
		if job.presses > MOST then
			A.log("the focus did not get where it should, last press %s", button)
			W.job = nil
			-- somebody waits for what should have come after it
			if job.done then A.speech.answer(A.text("walk_failed")) end
		else
			A.pad.press(button)
		end
		return
	end
	W.job = nil
	if job.done then A.try("walk", job.done) end
end

--[[
	The step from one place to another in a grid that is counted line by
	line. columns is the length of a line, count the number of places.
--]]
function W.in_grid(from, to, columns, count)
	if from == to then return nil end
	local row, wanted = math.floor(from / columns), math.floor(to / columns)
	if wanted > row and from + columns < (count or math.huge) then return "down" end
	if wanted < row then return "up" end
	return to > from and "right" or "left"
end
