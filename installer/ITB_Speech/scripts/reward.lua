-- ITB Access - island reward screen (0.86.0)
--
-- Shown when an island is cleared. It comes in TWO stages under the same
-- heading, which 0.84.0 missed: first the CEO thanks you, with a single
-- CONTINUE button, and only then do the three rewards and WAIT appear.
-- Announcing rewards during the speech was simply wrong, so the stages are
-- now told apart by which button is on screen: CONTINUE means the speech,
-- WAIT means the choice.
--
-- Nothing about the choices is in the game's Lua: the 0.83.0 probe found
-- no buttons, no boxes and no positions for them, and the artwork scan
-- could not be used either, because the same reward icons are drawn
-- several times on that screen and only the last position is reported.
-- So the three slots were measured from a screenshot, the way the squad
-- and pilot grids were:
--   choices centred at (688,678), (957,682) and (1227,678)
--   WAIT at (1279,840)
--
-- What each reward IS comes from the game: hovering a slot makes it draw
-- that reward's name and description, which the screen text module reads,
-- exactly as on the squad and island screens.

ITBReward = {
	active    = false,
	wasActive = false,
	focus     = 0,
}

local R = ITBReward

-- The choice stage: three slots and WAIT.
local CHOICES = {
	{ name = "Reward 1",  sx = 688,  sy = 678 },
	{ name = "Reward 2",  sx = 957,  sy = 682 },
	{ name = "Reward 3",  sx = 1227, sy = 678 },
	{ name = "Wait, decide later", sx = 1279, sy = 840, wait = true },
}

-- The speech stage: one button, measured on its own screenshot
-- (frame x 1075-1478, y 743-818).
local SPEECH = {
	{ name = "Continue", sx = 1276, sy = 780 },
}

local function stage()
	if ITBScreenText == nil then return nil end
	if ITBScreenText.visible("Button_Continue") then return "speech" end
	return "choice"
end

local function items()
	return (stage() == "speech") and SPEECH or CHOICES
end

local function visible()
	return ITBScreenText ~= nil
		and (ITBScreenText.visible("Reward_Subheading")
			or ITBScreenText.visible("Reward_Title"))
end

--[[
	Hover a slot and read whatever the game then draws about it.

	Works the same way as the squad and island screens: note what is on
	screen, move the pointer, then read what appeared.
--]]
local function focusItem()
	local it = items()[R.focus]
	if it == nil then return end
	ITBSpeech.say(it.name)

	local before = {}
	for id, e in pairs(ITBScreenText.prev or {}) do before[id] = e.text or true end

	local x, y = ITBSpeech.shotPoint(it.sx, it.sy)
	ITBSpeech.hover(x, y)

	R.seq = (R.seq or 0) + 1
	local mySeq = R.seq

	modApi:scheduleHook(700, function()
		pcall(function()
			if not R.active or R.seq ~= mySeq then return end

			local added = {}
			for id, e in pairs(ITBScreenText.prev or {}) do
				if before[id] ~= e.text and type(e.text) == "string"
					and e.text ~= "" and e.text ~= id
					and not ITBScreenText.spokenRecently(id, 3) then
					added[#added + 1] = { text = e.text, order = e.order or 0 }
				end
			end
			table.sort(added, function(a, b) return a.order < b.order end)

			local parts = {}
			for _, e in ipairs(added) do parts[#parts + 1] = e.text:gsub("[\r\n]+", " ") end
			if #parts > 0 then ITBSpeech.say(table.concat(parts, ". "), false) end
		end)
	end)
end

function ITBReward.move(step)
	local list = items()
	R.focus = R.focus + step
	if R.focus > #list then R.focus = 1 end
	if R.focus < 1 then R.focus = #list end
	focusItem()
end

-- Nothing chosen yet: Enter before moving would pick blindly.
local function chosen()
	return R.focus >= 1 and R.focus <= #items()
end

local function verify(it, point, stageBefore)
	local still = visible()
	local moved = stage() ~= stageBefore    -- the speech giving way counts

	LOGF("ITB Reward: %s click at (%d,%d) -> screen %s, stage %s -> %s",
		it.name, point.x, point.y, still and "still showing" or "closed",
		tostring(stageBefore), tostring(stage()))

	if still and not moved then
		ITBSpeech.say("Nothing happened. Put the cursor on it and press Shift F9.", false)
	end
end

function ITBReward.activate()
	if not chosen() then
		ITBSpeech.say("Move to a reward first with the arrows.")
		return
	end

	local it = items()[R.focus]
	local x, y = ITBSpeech.shotPoint(it.sx, it.sy)
	local point = { x = math.floor(x + 0.5), y = math.floor(y + 0.5) }

	if it.wait then ITBSpeech.say("Waiting")
	elseif stage() == "speech" then ITBSpeech.say("Continuing")
	else ITBSpeech.sayf("Taking %s", it.name) end
	ITBSpeech.click(point.x, point.y)
	local stageBefore = stage()
	modApi:scheduleHook(900, function() pcall(verify, it, point, stageBefore) end)
end

function ITBReward.install()
	modApi.events.onFrameDrawStart:subscribe(function()
		pcall(function()
			R.active = visible()

			-- The speech gives way to the choice without the screen
			-- closing, so the list has to start again.
			local now = R.active and stage() or nil
			if now ~= R.stage then
				R.stage = now
				R.focus = 0
				if now == "choice" and R.wasActive then
					ITBSpeech.say("Three rewards to choose from. Arrows move through them.", false)
				end
			end

			if R.active and not R.wasActive then
				-- Before the first item, so the first press lands on it.
				R.focus = 0
				modApi:scheduleHook(600, function()
					if not R.active then return end
					if stage() == "speech" then
						ITBSpeech.say("Press Enter to continue.", false)
					else
						ITBSpeech.say("Choose a reward. Arrows move through the three rewards "
							.. "and Wait; each one's details are read as you reach it. Enter takes it.", false)
					end
				end)
			end
			R.wasActive = R.active
		end)
	end)

	sdlext.addPreKeyDownHook(function(keycode)
		if not R.active then return false end

		if keycode == SDLKeycodes.ARROW_UP or keycode == SDLKeycodes.ARROW_LEFT then
			pcall(ITBReward.move, -1)   return true
		elseif keycode == SDLKeycodes.ARROW_DOWN or keycode == SDLKeycodes.ARROW_RIGHT then
			pcall(ITBReward.move, 1)    return true
		elseif keycode == SDLKeycodes.HOME then
			-- Straight to the first item, as the FTL mod does.
			R.focus = 0
			pcall(ITBReward.move, 1)      return true
		elseif keycode == SDLKeycodes.END then
			R.focus = 0
			pcall(ITBReward.move, -1)     return true
		elseif keycode == SDLKeycodes.RETURN or keycode == SDLKeycodes.RETURN2 then
			pcall(ITBReward.activate)   return true
		end
		return false
	end)

	LOG("ITB Reward: installed")
end

-- 2.13.26: so Shift+F11 can ask this screen what it is still
-- guessing. Additive; nothing about the screen changes.
if ITBAim ~= nil and ITBAim.register then
	ITBAim.register("the reward window", function() return items() end, "centre",
		{
		  active = function() return ITBReward.active end })
end

-- 2.17.0: what screenbuffers.lua reviews on this screen.
ITBReward.review = { items = items }      -- "Reward 1" says nothing as a list

return ITBReward
