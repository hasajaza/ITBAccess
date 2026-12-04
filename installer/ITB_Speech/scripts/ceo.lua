-- ITB Access - CEO dialog and the Head Office screen (0.24.0)
--
-- Arriving on an island shows the corporation's Head Office with a CEO
-- speaking, and a CONTINUE button. The title and button come through
-- GetText (Island_Office "$1 Head Office", Button_Continue), but the CEO's
-- words do not: the game chooses them in Lua with GetPilotDialog, which
-- returns a TEXT KEY, and the engine looks that key up itself.
--
-- So GetPilotDialog is wrapped and every key it returns is remembered per
-- personality and event, then looked up with GetText when needed. Timing
-- matters: the welcome lines of all four CEOs are chosen at the start of
-- the game (log: "Finding dialog for:CEO_Grass, event: Welcome_Message"),
-- long before the island is picked. The screen in the 0.19.0 screenshot
-- shows Welcome_Message_CEO_Grass_5 (localization/Missions.csv line 16) -
-- one of exactly these.
--
-- Which CEO: the mod loader's PreIslandSelection hook passes the
-- corporation; Corp_Grass.CEO_Personality = "CEO_Grass" (corporations.lua).
--
-- CONTINUE measured on the screenshot at (1530, 972).

ITBCeo = {
	lines       = {},     -- personality -> event -> text key
	personality = nil,    -- CEO of the island being entered
	active      = false,
	wasActive   = false,
}

local C = ITBCeo

local function text(key)
	if key == nil or key == "" then return nil end
	local t
	if ITBScreenText then t = ITBScreenText.raw(key) else t = GetText(key) end
	if type(t) == "string" and t ~= "" and t ~= key then return t end
	return nil
end

-- The line the game chose for this personality and event, as text.
function ITBCeo.line(personality, event)
	local byEvent = C.lines[personality]
	if byEvent == nil then return nil end
	return text(byEvent[event])
end

local function ceoName(personality)
	local p = rawget(_G, "Personality")
	local entry = type(p) == "table" and p[personality] or nil
	if type(entry) == "table" and entry.Name then
		return text(entry.Name) or tostring(entry.Name)
	end
	return nil
end

local function personalityOf(corporation)
	local corp = corporation
	if type(corp) == "string" then corp = rawget(_G, corp) end
	if type(corp) == "table" and type(corp.CEO_Personality) == "string" then
		return corp.CEO_Personality
	end
	return nil
end

-- --------------------------------------------------------- Head Office

local function officeVisible()
	return ITBScreenText ~= nil and ITBScreenText.visible("Island_Office")
end

local function announceOffice()
	local parts = {}
	local who = C.personality and ceoName(C.personality)
	local line = C.personality and ITBCeo.line(C.personality, "Welcome_Message")

	if line then
		parts[#parts + 1] = (who and (who .. " says: ") or "The CEO says: ") .. line
	else
		LOGF("ITB Ceo: no welcome line captured for %s", tostring(C.personality))
	end
	parts[#parts + 1] = "Press Enter to continue."

	-- Queued behind the screen's own title, which screen text reads.
	ITBSpeech.say(table.concat(parts, " "), false)
end

local function verifyContinue(point)
	local still = officeVisible()
	LOGF("ITB Ceo: CONTINUE click at render (%d,%d) of %dx%d -> %s",
		point.x, point.y, ScreenSizeX(), ScreenSizeY(),
		still and "office still showing" or "office CLOSED")
	if still then ITBSpeech.say("Still on the head office screen.", false) end
end

function ITBCeo.pressContinue()
	local x, y = ITBSpeech.shotPoint(1530, 972)
	local point = { x = math.floor(x + 0.5), y = math.floor(y + 0.5) }
	ITBSpeech.click(point.x, point.y)
	modApi:scheduleHook(900, function() pcall(verifyContinue, point) end)
end

-- --------------------------------------------------------------- install

function ITBCeo.install()
	-- Once only. The mod loader reloads every mod when a game starts, at
	-- the very moment the welcome lines are chosen; it clears its hooks
	-- (ResetHooks) but not event subscriptions, and cached modules keep
	-- this table. Installing once, at the first load on the main menu,
	-- means the wrapper is already in place when the lines are picked,
	-- and nothing is wrapped twice.
	if C.installed then
		LOG("ITB Ceo: already installed, keeping captured lines")
		return
	end
	C.installed = true

	-- Remember every line the game chooses.
	local original = GetPilotDialog
	if type(original) == "function" then
		GetPilotDialog = function(personality, event, ...)
			local key = original(personality, event, ...)
			pcall(function()
				if type(personality) == "string" and type(event) == "string"
					and type(key) == "string" and key ~= "" then
					C.lines[personality] = C.lines[personality] or {}
					C.lines[personality][event] = key

					--[[
						When it was captured.

						The game fetches a briefing the moment it makes a
						mission, so all the briefings for one island map
						arrive together. Keeping the moment lets the map
						list only the CURRENT missions instead of every
						briefing it has ever seen - the 1.45.0 session was
						read a briefing about an offshore volcano for a
						mission that was nowhere on the island, captured
						nine minutes earlier.
					--]]
					C.at = C.at or {}
					C.at[personality] = C.at[personality] or {}
					C.at[personality][event] = os.clock()

					-- Mission briefings are picked for the island being
					-- entered, by that island's own CEO. This identifies the
					-- island even when a saved game is resumed and the
					-- island selection event never fires (0.21.0 log).
					if event:find("^Mission_.+_Briefing$") and personality:find("^CEO_") then
						C.personality = personality
					end

					-- During a battle these are the speech bubbles of pilots
					-- and the CEO ("Shame about the dam, but it was
					-- necessary." in the 0.23.0 log). Captured before, never
					-- spoken; now read, queued behind other speech.
					local inBattle = Board ~= nil and GetCurrentMission
						and GetCurrentMission() ~= nil
					if inBattle and not event:find("_Briefing$") then
						local words = text(key)
						if words then
							local who = ceoName(personality) or personality
							ITBSpeech.say(who .. ": " .. words, false)
						end
					end
					LOGF("ITB Ceo: %s / %s -> %s = %s", personality, event, key,
						tostring(text(key)):sub(1, 160))
				end
			end)
			return key
		end
	else
		LOG("ITB Ceo: GetPilotDialog not found - CEO lines cannot be captured")
	end

	modApi.events.onPreIslandSelection:subscribe(function(corporation, island)
		pcall(function()
			C.personality = personalityOf(corporation)
			LOGF("ITB Ceo: island selected, corporation %s, CEO %s",
				type(corporation) == "table" and tostring(corporation.Name or corporation)
					or tostring(corporation),
				tostring(C.personality))
		end)
	end)

	modApi.events.onFrameDrawStart:subscribe(function()
		pcall(function()
			C.active = officeVisible()
			if C.active and not C.wasActive then
				--[[
					2.11.47: where this screen's messages begin.

					Everything spoken from here on belongs to the head
					office - the island's name, the CEO's line, how to
					leave - and the arrows are held to it. Before this
					they walked the whole session: his 10:18 log has
					two minutes of profile deletion, hangar and
					difficulty between the mod loading and the office
					opening, all of it spoken, all of it offered.
				--]]
				C.histMark = (ITBSpeech.histTotal or 0) + 1
				modApi:scheduleHook(350, function()
					if C.active then pcall(announceOffice) end
				end)
			end
			C.wasActive = C.active
		end)
	end)

	--[[
		2.11.45: THE ARROWS, ON THIS SCREEN, WALK WHAT WAS SAID.

		    "when I pick and iland, the ceo will say a message, pressing
		     up and down arrows will say nothing ... is there a way that
		     I can reread the message with up and down arrow before
		     clicking enter to continue?"

		They said nothing because nothing wanted them here: the head
		office has one control, CONTINUE, and the arrows fell through
		every hook to the floor. So they are given the job he asked
		them for. Down goes back through what has been said, up comes
		forward again, and Enter still continues - the same walk
		Shift+F1 and Ctrl+F1 do everywhere else, on the keys that are
		free on this screen.

		Nothing here is special-cased to the CEO. The history is the
		mod's own list of every line it has spoken, so the welcome, the
		island's name and the screen title are all reachable in the
		order they were said.
	--]]
	sdlext.addPreKeyDownHook(function(keycode)
		if not C.active then return false end
		if keycode == SDLKeycodes.RETURN or keycode == SDLKeycodes.RETURN2 then
			pcall(ITBCeo.pressContinue)
			return true
		elseif keycode == SDLKeycodes.ARROW_DOWN then
			pcall(ITBSpeech.historyMove, 1, C.histMark)
			return true
		elseif keycode == SDLKeycodes.ARROW_UP then
			pcall(ITBSpeech.historyMove, -1, C.histMark)
			return true
		end
		return false
	end)

	LOG("ITB Ceo: installed")
end

return ITBCeo
