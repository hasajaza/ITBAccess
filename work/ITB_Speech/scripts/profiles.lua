-- ITB Access - profile selection (0.36.0)
--
-- A profile is a save slot. Each one keeps its own campaign in progress,
-- unlocked squads and pilots, achievements, coins and statistics.
--
-- The window (Profile_Title) lists the profiles, each with an X to delete
-- it, then "Create New Profile". Names are typed by the player, so they are
-- not in the game's text; they are taken from the save folders instead,
-- which are named profile_<name> and sorted the same way the game lists
-- them (the loader does exactly this in easyEdit's cleanProfile screen).
--
-- Rows measured on a 1920 x 1080 screenshot: centres at y 400, 539 and 679,
-- the row itself at x 905 and its delete X at x 1205.
--
-- Deleting cannot be undone, so it needs two presses.

ITBProfiles = {
	active    = false,
	wasActive = false,
	focus     = 0,
	armedAt   = nil,
}

local P = ITBProfiles

local ROWS = { 400, 539, 679 }
local ROW_X, DELETE_X = 905, 1205

--[[
	The profiles that actually exist.

	Deleting a profile in the game empties its folder but leaves the
	folder itself behind, so listing folders kept offering a profile that
	was gone (1.16.0 session). A real profile has files in it; an emptied
	folder is a leftover and is skipped.
--]]
local function profileNames()
	local names = {}
	local ok = pcall(function()
		for _, dir in ipairs(Directory.savedata():directories()) do
			local name = dir:name()
			if name:sub(1, 8):lower() == "profile_" then
				local okFiles, files = pcall(function() return dir:files() end)
				local alive = (not okFiles) or (type(files) == "table" and #files > 0)

				if alive then
					names[#names + 1] = name:sub(9)
				else
					LOGF("ITB Profiles: %s is an empty folder, treating it as deleted", name)
				end
			end
		end
	end)
	if not ok then return {} end

	--[[
		The screen is the authority on which profiles still exist.

		Deleting one does not always empty its folder - Beta survived a
		delete with its files intact in the 1.17.0 session - so the folder
		list alone keeps offering profiles that are gone. The game draws
		the name of each profile it is showing, and since profile names
		are not translated the drawn text is the name itself ("Alpha=Alpha"
		in the log). So the folder list is narrowed to the names actually
		on screen.

		If none match, the screen is not showing yet and the folder list
		stands, which is what the first reading of it needs.
	--]]
	local drawn = {}
	if ITBScreenText and ITBScreenText.prev then
		for _, e in pairs(ITBScreenText.prev) do
			if type(e.text) == "string" then drawn[e.text] = true end
		end
	end

	local onScreen = {}
	for _, name in ipairs(names) do
		if drawn[name] then onScreen[#onScreen + 1] = name end
	end

	--[[
		The screen decides, and its answer is remembered.

		The game does not remove a deleted profile's folder, so the folders
		on disk only ever grow and every restart brought the old names back
		(1.24.0 session). The names drawn on screen are the truth, but at
		the instant the screen opens nothing has been drawn yet - which is
		when the stale list used to be read out. So the last answer the
		screen gave is kept and used until it gives a new one.
	--]]
	if #onScreen > 0 then
		for _, name in ipairs(names) do
			if not drawn[name] then
				LOGF("ITB Profiles: %s has a folder but is not on screen, treating it as deleted", name)
			end
		end
		names = onScreen
		P.lastSeen = onScreen

	--[[
		2.13.29: AN EMPTY SCREEN IS AN ANSWER TOO, ONCE IT HAS DRAWN.

		    "after deleting profile I clicked on create new profile but
		     it didn't work, I need to press on profile alpha which
		     should be deleted to create a new profile"

		His 16:04 log, exactly:

		    16:04:20  Dialog: yes closed the dialog
		    16:04:21  text burst: None | Profile: None
		    16:04:32  Create new profile click at render (731,432)
		              -> window still open, profile
		    16:04:43  click at render (731,339)
		              -> window [New_Profile_Title] shown

		Alpha was gone, the window had moved Create New Profile up into
		the first row, and the mod was still offering three stops for a
		profile that no longer existed - so Create was clicked one row
		below itself and the first row, which the mod called "Profile
		Alpha", was the thing that worked.

		The cause is the memory just above. lastSeen was written so that
		the instant the window opens, before anything is drawn, the old
		answer stands rather than a stale folder list. But "nothing
		drawn" also means "there are no profiles", and the two cases
		were not told apart, so the last profile could never be deleted
		from the mod's list.

		They can be told apart. Button_Profile is the window's own
		Create New Profile caption - his burst has it at 16:03:49, the
		moment the window opened - so once THAT is on screen the window
		has drawn its contents, and a name missing from them is a
		profile that is gone rather than one that has not been painted
		yet.
	--]]
	elseif ITBScreenText ~= nil and ITBScreenText.visible("Button_Profile") then
		if #names > 0 or (type(P.lastSeen) == "table" and #P.lastSeen > 0) then
			LOGF("ITB Profiles: the window has drawn and names nobody, so "
				.. "the %d folder(s) and the %d name(s) last seen are all "
				.. "gone", #names,
				(type(P.lastSeen) == "table") and #P.lastSeen or 0)
		end
		names = {}
		P.lastSeen = {}

	elseif type(P.lastSeen) == "table" and #P.lastSeen > 0 then
		-- Nothing drawn yet: the previous answer beats the folder list.
		names = P.lastSeen
	end

	table.sort(names, function(a, b) return a:lower() < b:lower() end)
	return names
end

local function currentProfile()
	local ok, s = pcall(function() return Settings.last_profile end)
	if ok and type(s) == "string" then return s end
	return nil
end

local function items()
	local list = {}
	local names = profileNames()
	local current = currentProfile()

	for i, name in ipairs(names) do
		if ROWS[i] then
			local label = "Profile " .. name
			if name == current then label = label .. ", in use" end
			list[#list + 1] = { kind = "profile", name = label, sx = ROW_X, sy = ROWS[i] }
			list[#list + 1] = { kind = "delete", name = "Delete profile " .. name,
				sx = DELETE_X, sy = ROWS[i] }
		end
	end

	local nextRow = ROWS[#names + 1]
	if nextRow then
		list[#list + 1] = { kind = "create", name = "Create new profile", sx = ROW_X, sy = nextRow }
	end

	return list
end

local function visible()
	if ITBScreenText == nil then return false end

	--[[
		The New Profile screen opens over this one and has its own
		controls - a name field, a tutorial tips toggle and CREATE - so
		the profile list must let go of the keys, and above all must not
		swallow letters while a name is being typed.
	--]]
	if ITBScreenText.visible("New_Profile_Title")
		or ITBScreenText.visible("New_Profile_Name")
		or ITBScreenText.visible("Button_Create") then
		return false
	end

	return ITBScreenText.visible("Profile_Title")
end

function ITBProfiles.move(step)
	local list = items()
	if #list == 0 then return end

	P.focus = P.focus + step
	if P.focus > #list then P.focus = 1 end
	if P.focus < 1 then P.focus = #list end
	P.armedAt = nil

	local it = list[P.focus]
	ITBSpeech.say(it.name)

	local x, y = ITBSpeech.shotPoint(it.sx, it.sy)
	if ITBScreenText then ITBScreenText.forceUntil = os.clock() + 1.0 end
	ITBSpeech.hover(x, y)
end

function ITBProfiles.activate()
	local list = items()
	local it = list[P.focus]
	if it == nil then return end

	-- Deleting a profile cannot be undone.
	if it.kind == "delete" then
		local t = os.clock()
		if P.armedAt == nil or (t - P.armedAt) > 5 then
			P.armedAt = t
			ITBSpeech.sayf("%s. This cannot be undone. Press Enter again to confirm.", it.name)
			return
		end
		P.armedAt = nil
	end

	if it.kind == "create" then
		ITBSpeech.say("Create new profile. Type a name, then press Enter.")
	else
		ITBSpeech.sayf("Selecting %s", it.name)
	end

	local x, y = ITBSpeech.shotPoint(it.sx, it.sy)
	local point = { x = math.floor(x + 0.5), y = math.floor(y + 0.5) }
	ITBSpeech.click(point.x, point.y)

	modApi:scheduleHook(900, function()
		pcall(function()
			LOGF("ITB Profiles: %s click at render (%d,%d) -> window %s, profile %s",
				it.name, point.x, point.y,
				visible() and "still open" or "closed", tostring(currentProfile()))
		end)
	end)
end

function ITBProfiles.install()
	modApi.events.onFrameDrawStart:subscribe(function()
		pcall(function()
			-- The name box and its confirmation take over when creating.
			local busy = ITBScreenText and (ITBScreenText.visible("New_Profile_Title")
				or ITBScreenText.visible("Delete_Confirm_Title"))

			P.active = visible() and not busy
			if P.active and not P.wasActive then
				-- Before the first item, so the first press lands on it
				-- rather than skipping past it.
				P.focus = 0
				P.armedAt = nil
				modApi:scheduleHook(400, function()
					if P.active then
						local n = #profileNames()
						ITBSpeech.sayf("Select profile. %d %s. A profile is a save slot with its own "
							.. "game, unlocks and achievements. Arrows move through them, Enter selects. "
							.. "Escape closes.", n, (n == 1) and "profile" or "profiles")
					end
				end)
			end
			P.wasActive = P.active
		end)
	end)

	sdlext.addPreKeyDownHook(function(keycode)
		if not P.active then return false end

		if keycode == SDLKeycodes.ARROW_UP or keycode == SDLKeycodes.ARROW_LEFT then
			pcall(ITBProfiles.move, -1)    return true
		elseif keycode == SDLKeycodes.ARROW_DOWN or keycode == SDLKeycodes.ARROW_RIGHT then
			pcall(ITBProfiles.move, 1)     return true
		elseif keycode == SDLKeycodes.HOME then
			-- Straight to the first item, as the FTL mod does.
			P.focus = 0
			pcall(ITBProfiles.move, 1)      return true
		elseif keycode == SDLKeycodes.END then
			P.focus = 0
			pcall(ITBProfiles.move, -1)     return true
		elseif keycode == SDLKeycodes.RETURN or keycode == SDLKeycodes.RETURN2 then
			pcall(ITBProfiles.activate)    return true
		end
		return false   -- Escape, and typing a new name, stay with the game
	end)

	LOG("ITB Profiles: installed")
end

-- 2.13.26: so Shift+F11 can ask this screen what it is still
-- guessing. Additive; nothing about the screen changes.
if ITBAim ~= nil and ITBAim.register then
	ITBAim.register("the profile window", function() return items() end, "centre",
		{
		  active = function() return ITBProfiles.active end })
end

-- 2.17.0: what screenbuffers.lua reviews on this screen.
ITBProfiles.review = { items = items, words = function(it) return it.name end }

return ITBProfiles
