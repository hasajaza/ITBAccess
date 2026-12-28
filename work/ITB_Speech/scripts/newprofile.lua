-- ITB Access - naming a new profile (1.27.0)
--
-- The screen has three controls: a name field, an Enable Tutorial Tips
-- toggle, and CREATE. None of them is in the game's button registry (the
-- 1.19.0 probe found 0 buttons there), and typing was impossible because
-- the name field has to be clicked before it accepts letters, while Enter
-- goes straight to CREATE.
--
-- Measured on a 1920 x 1080 screenshot of the real screen:
--   name field   x 818 to 1229, y 473 to 546   centre (1024, 510)
--   tips checkbox x 812 to 848, y 585 to 622   centre (830, 603)
--   CREATE                                      centre (1120, 695)
--
-- An earlier version placed these as fractions of the window box the mod
-- loader reports, which failed: CREATE sits OUTSIDE that box, below it,
-- so no fraction of the box could ever reach it.

ITBNewProfile = {
	active    = false,
	wasActive = false,
	focus     = 0,
	typing    = false,
}

local N = ITBNewProfile

local SPOTS = {
	{ name = "Name field",           sx = 1024, sy = 510, kind = "field" },
	{ name = "Enable tutorial tips", sx = 830,  sy = 603, kind = "toggle" },
	{ name = "Create",               sx = 1120, sy = 695, kind = "create" },
}

local function visible()
	if ITBScreenText == nil then return false end
	return ITBScreenText.visible("New_Profile_Title")
		or ITBScreenText.visible("New_Profile_Name")
		or ITBScreenText.visible("Button_Create")
end

local function spotPoint(spot)
	local x, y = ITBSpeech.shotPoint(spot.sx, spot.sy)
	return math.floor(x + 0.5), math.floor(y + 0.5)
end

--[[
	Is the tutorial tips box ticked?

	The state is drawn, not written, so there is nothing to read as text.
	A ticked box and an empty one are different pictures though, so the
	artwork scanner is asked which one is on screen. Until the two images
	are known by name, what IS on screen is logged, so one session names
	them.
--]]
--[[
	Is the tutorial tips box ticked?

	Guessing at image names failed - nothing matched "check" or "box" -
	so the question is asked by position instead: what artwork is drawn
	where the box sits? Whatever is found is logged, so the two images
	name themselves after one visit, and the one seen when the box is
	ticked is remembered for next time.
--]]
--[[
	The tutorial tips box is drawn as a plain rectangle, with no artwork
	and no text: the scanner found nothing at its position (1.24.0 log).
	So its interior is measured instead.

	Two screenshots of the same box settled which way round it goes:
	ticked, the square is FILLED - 100% bright inside - and unticked it is
	empty and dark, 0%. (1.26.0 had this backwards, from one picture and
	an assumption about it.) The gold border of a focused box does not
	reach the sampled middle, so focus does not change the reading.

	Measured box: x 812 to 848, y 585 to 622 on a 1920 x 1080 screen.
--]]
local TIPS_BOX = { sx = 820, sy = 593, sw = 20, sh = 20 }

local function readTips()
	if ITBSpeech.readBox == nil then return end

	local x, y = ITBSpeech.shotPoint(TIPS_BOX.sx, TIPS_BOX.sy)
	local w, h = ITBSpeech.shotSize(TIPS_BOX.sw, TIPS_BOX.sh)
	-- Filled means ticked; the two states measure 100% and 0%, so the
	-- halfway mark is a safe line to draw.
	ITBSpeech.readBox(x, y, w, h, 50, "tips on", "tips off")
end

local function focusItem()
	local spot = SPOTS[N.focus]
	if spot == nil then return end

	local words = spot.name
	if spot.kind == "field" then
		words = words .. ". Enter puts the cursor in it, then type the name."
	elseif spot.kind == "toggle" then
		words = words .. ". Enter turns it on or off."
	end

	ITBSpeech.sayf("%d of %d. %s", N.focus, #SPOTS, words)

	-- The state follows, read off the screen.
	if spot.kind == "toggle" then
		modApi:scheduleHook(250, function()
			pcall(function() if N.active then readTips() end end)
		end)
	end
end

function ITBNewProfile.move(step)
	N.focus = N.focus + step
	if N.focus > #SPOTS then N.focus = 1 end
	if N.focus < 1 then N.focus = #SPOTS end
	focusItem()
end

--[[
	Act on the focused control by clicking where it sits inside the box.
--]]
function ITBNewProfile.activate()
	local spot = SPOTS[N.focus]
	if spot == nil then
		ITBSpeech.say("Move to a control first with the arrows.")
		return
	end

	local x, y = spotPoint(spot)

	if spot.kind == "field" then
		N.typing = true
		ITBSpeech.say("Type the name. Enter creates the profile when you are done.")
	elseif spot.kind == "toggle" then
		ITBSpeech.click(spotPoint(spot))

		-- Read the box back, so the result is heard rather than assumed.
		modApi:scheduleHook(400, function()
			pcall(function() if N.active then readTips() end end)
		end)
		return

	else
		ITBSpeech.say("Creating the profile")
	end

	ITBSpeech.click(x, y)
	LOGF("ITB NewProfile: %s clicked at (%d,%d)", spot.name, x, y)
end

function ITBNewProfile.install()
	modApi.events.onFrameDrawStart:subscribe(function()
		pcall(function()
			N.active = visible()

			if N.active and not N.wasActive then
				N.focus = 0
				N.typing = false
				modApi:scheduleHook(500, function()
					if N.active then
						ITBSpeech.say("New profile. Arrows move through the name field, the tutorial "
							.. "tips toggle and Create. Enter uses the one you are on.", false)
					end
				end)
			end

			N.wasActive = N.active
		end)
	end)

	sdlext.addPreKeyDownHook(function(keycode)
		if not N.active then return false end

		--[[
			Once the name field has been clicked, the keyboard belongs to
			the game: every letter must reach it, and Enter accepts the
			name. Only Escape comes back here.
		--]]
		if N.typing then
			if keycode == SDLKeycodes.ESCAPE then
				N.typing = false
				ITBSpeech.say("Back to the controls", false)
			end
			return false
		end

		if keycode == SDLKeycodes.ARROW_DOWN or keycode == SDLKeycodes.ARROW_RIGHT then
			pcall(ITBNewProfile.move, 1)     return true
		elseif keycode == SDLKeycodes.ARROW_UP or keycode == SDLKeycodes.ARROW_LEFT then
			pcall(ITBNewProfile.move, -1)    return true
		elseif keycode == SDLKeycodes.HOME then
			N.focus = 0
			pcall(ITBNewProfile.move, 1)     return true
		elseif keycode == SDLKeycodes.END then
			N.focus = 0
			pcall(ITBNewProfile.move, -1)    return true
		elseif keycode == SDLKeycodes.RETURN or keycode == SDLKeycodes.RETURN2 then
			if N.focus > 0 then
				pcall(ITBNewProfile.activate)
				return true
			end
			-- Nothing chosen: let the game have the key, since it treats
			-- Enter as Create.
			return false
		end

		return false
	end)

	LOG("ITB NewProfile: installed")
end

-- 2.17.0: what screenbuffers.lua reviews on this screen.
ITBNewProfile.review = { items = function() return SPOTS end,
	words = function(it) return it.name end }

return ITBNewProfile
