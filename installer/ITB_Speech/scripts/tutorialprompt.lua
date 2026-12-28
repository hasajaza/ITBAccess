-- ITB Access - the Combat Simulation prompt (1.30.0)
--
-- Shown over the world map at the start of a new timeline: a titled box
-- offering a training mission, with three numbered choices.
--
-- Everything on it is ordinary game text, and the 1.29.0 log named every
-- id:
--   Tutorial_Combat_Title    "Combat Simulation"
--   Tutorial_Combat_Text     "There is a Combat Simulation available ...
--                             Would you like to launch the simulation?"
--   Tutorial_StartCombat     "1. Start Simulation"
--   Tutorial_DeclineCombat   "2. Decline"
--   Tutorial_DeclineAll      "3. No, I know what I'm doing (hide ALL
--                             future tutorial tips)"
--
-- The choices are NOT in the game's button registry: the same log reports
-- "114 buttons ... 0 drawn now", and "no modal box drawn", so neither the
-- registry nor the loader's shadow rectangle can place them. They are
-- clicked at measured positions instead.
--
-- Measured on the 1920 x 1080 screenshot of this prompt, by finding the
-- lit pixels of each row:
--   Start Simulation    text x 514-701,  y 571-586  -> (607, 578)
--   Decline             text x 512-610,  y 632-647  -> (561, 639)
--   Hide all tips       text x 512-1117, y 694-713  -> (814, 703)
-- Each point is inside its own line of text, so a click cannot land
-- between two rows.
--
-- The third choice turns off every future tutorial tip, which the game
-- gives no way to undo from here, so it takes a second Enter.

ITBTutorialPrompt = {
	active    = false,
	wasActive = false,
	focus     = 0,
	armedAt   = nil,
}

local T = ITBTutorialPrompt

local function text(id)
	if type(id) ~= "string" then return nil end
	local t
	if ITBScreenText then t = ITBScreenText.raw(id) else t = GetText(id) end
	if type(t) == "string" and t ~= "" and t ~= id then return t end
	return nil
end

local CHOICES = {
	{ id = "Tutorial_StartCombat",   fallback = "Start Simulation", sx = 607, sy = 578 },
	{ id = "Tutorial_DeclineCombat", fallback = "Decline",          sx = 561, sy = 639 },
	{ id = "Tutorial_DeclineAll",    fallback = "No, I know what I'm doing, hide all future tutorial tips",
	  sx = 814, sy = 703, confirm = true },
}

local function items()
	local list = {}
	for i, c in ipairs(CHOICES) do
		list[#list + 1] = {
			number = i,
			name   = string.format("%d. %s", i, text(c.id) or c.fallback),
			sx = c.sx, sy = c.sy, confirm = c.confirm,
		}
	end
	return list
end

local function visible()
	return ITBScreenText ~= nil and ITBScreenText.visible("Tutorial_Combat_Title")
end

-- The whole prompt, read as one piece: heading, the question, then the
-- three choices in the order they are printed.
local function readAll()
	local parts = {}
	parts[#parts + 1] = text("Tutorial_Combat_Title") or "Combat Simulation"

	local body = text("Tutorial_Combat_Text")
	if body then
		-- The game's text carries a blank line in the middle of it.
		parts[#parts + 1] = body:gsub("[\r\n]+", " "):gsub("%s+", " ")
	end

	for _, it in ipairs(items()) do parts[#parts + 1] = it.name end
	parts[#parts + 1] = "Arrows move through the choices, or press 1, 2 or 3. Enter picks."

	local out = {}
	for i, p in ipairs(parts) do
		if i < #parts and not p:find("[%.%?!:,]$") then p = p .. "." end
		out[#out + 1] = p
	end
	ITBSpeech.say(table.concat(out, " "), false)
end

function ITBTutorialPrompt.move(step)
	local list = items()
	T.focus = T.focus + step
	if T.focus > #list then T.focus = 1 end
	if T.focus < 1 then T.focus = #list end
	T.armedAt = nil
	ITBSpeech.say(list[T.focus].name)
end

--[[
	Press a choice and see it through.

	The 1.30.0 log showed one click of the three going unanswered: the
	first Enter on Start Simulation reached Windows at 08:00:33.568 and
	the prompt was still up twelve seconds later, while an identical
	click at 08:00:45.093 started the simulation at once. Rather than
	leave the player pressing Enter again, the click is repeated once,
	and only a second failure is worth saying out loud.
--]]
local function press(it, attempt)
	local x, y = ITBSpeech.shotPoint(it.sx, it.sy)
	local point = { x = math.floor(x + 0.5), y = math.floor(y + 0.5) }

	LOGF("ITB TutorialPrompt: %s, attempt %d, click at render (%d,%d) of %dx%d",
		it.name, attempt, point.x, point.y, ScreenSizeX(), ScreenSizeY())
	ITBSpeech.click(point.x, point.y)

	ITBSpeech.waitUntilGone(function() return not visible() end, 4000,
		function(waited)
			LOGF("ITB TutorialPrompt: %s took on attempt %d after %d ms",
				it.name, attempt, waited)
		end,
		function()
			if attempt == 1 then
				LOGF("ITB TutorialPrompt: %s did not take, clicking once more", it.name)
				press(it, 2)
			else
				LOGF("ITB TutorialPrompt: %s did not take twice; the row is not "
					.. "clickable where its text is", it.name)
				ITBSpeech.say("That did not take. The choice is still on screen.", false)
			end
		end)
end

function ITBTutorialPrompt.activate()
	local it = items()[T.focus]
	-- Nothing reached yet: move onto the first choice and read it, rather
	-- than picking something the player has not heard.
	if it == nil then return ITBTutorialPrompt.move(1) end

	-- Hiding every future tip cannot be undone from this prompt.
	if it.confirm then
		local t = os.clock()
		if T.armedAt == nil or (t - T.armedAt) > 5 then
			T.armedAt = t
			ITBSpeech.say("This hides every tutorial tip from now on. "
				.. "Press Enter again to confirm.")
			return
		end
		T.armedAt = nil
	end

	ITBSpeech.sayf("Choosing %s", it.name)
	press(it, 1)
end

-- 1, 2 and 3 go straight to that choice, because the game numbers them.
function ITBTutorialPrompt.choose(n)
	local list = items()
	if list[n] == nil then return end
	if T.focus ~= n then
		T.focus = n
		T.armedAt = nil
		ITBSpeech.say(list[n].name)
		return
	end
	ITBTutorialPrompt.activate()
end

function ITBTutorialPrompt.install()
	modApi.events.onFrameDrawStart:subscribe(function()
		pcall(function()
			T.active = visible()
			if T.active and not T.wasActive then
				-- Before the first choice, so the first arrow press lands
				-- on it rather than skipping past it.
				T.focus   = 0
				T.armedAt = nil
				modApi:scheduleHook(400, function()
					if T.active then pcall(readAll) end
				end)
			elseif T.wasActive and not T.active then
				LOG("ITB TutorialPrompt: the prompt closed")
			end
			T.wasActive = T.active
		end)
	end)

	sdlext.addPreKeyDownHook(function(keycode)
		if not T.active then return false end

		if keycode == SDLKeycodes.ARROW_UP or keycode == SDLKeycodes.ARROW_LEFT then
			pcall(ITBTutorialPrompt.move, -1)   return true
		elseif keycode == SDLKeycodes.ARROW_DOWN or keycode == SDLKeycodes.ARROW_RIGHT then
			pcall(ITBTutorialPrompt.move, 1)    return true
		elseif keycode == SDLKeycodes.HOME then
			T.focus = 0
			pcall(ITBTutorialPrompt.move, 1)    return true
		elseif keycode == SDLKeycodes.END then
			T.focus = 0
			pcall(ITBTutorialPrompt.move, -1)   return true
		elseif keycode == SDLKeycodes.RETURN or keycode == SDLKeycodes.RETURN2 then
			pcall(ITBTutorialPrompt.activate)   return true
		elseif keycode == SDLKeycodes["1"] or keycode == SDLKeycodes.KP_1 then
			pcall(ITBTutorialPrompt.choose, 1)  return true
		elseif keycode == SDLKeycodes["2"] or keycode == SDLKeycodes.KP_2 then
			pcall(ITBTutorialPrompt.choose, 2)  return true
		elseif keycode == SDLKeycodes["3"] or keycode == SDLKeycodes.KP_3 then
			pcall(ITBTutorialPrompt.choose, 3)  return true
		end
		return false
	end)

	LOG("ITB TutorialPrompt: installed")
end

-- 2.13.26: so Shift+F11 can ask this screen what it is still
-- guessing. Additive; nothing about the screen changes.
if ITBAim ~= nil and ITBAim.register then
	ITBAim.register("the tutorial prompt", function() return items() end, "centre",
		{
		  active = function() return ITBTutorialPrompt.active end })
end

-- 2.17.0: what screenbuffers.lua reviews on this screen.
ITBTutorialPrompt.review = { items = items, words = function(it) return it.name end }

return ITBTutorialPrompt
