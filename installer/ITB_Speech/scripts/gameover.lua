-- ITB Access - the end-of-timeline pilot pick (0.14.0, rebuilt 2.10.40)
--
-- When a timeline ends the game asks you to keep one pilot for the next
-- one. The screen shows only portraits: the names are not drawn as text,
-- so screen reading alone cannot tell them apart.
--
-- Detection: the screen draws Gameover_Instructions ("Select one pilot to
-- continue the fight in your next timeline.").
--
-- 2.10.40: WHAT THE GAME DREW, INSTEAD OF WHAT THIS MODULE ASSUMED.
--
-- The module shipped in 0.14.0 assumed two things, and his 20 October log
-- shows both of them failing on the same screen:
--
--   "I need to pick a pilot to keep in the next time line but the screen
--    is not accessible"
--
-- IT ASSUMED THREE PILOTS, AT THREE FIXED POSITIONS. That is the Timeline
-- Lost screen. This was Timeline Saved - he had won - and the game offered
-- TWO. The old aim points were the three-pilot ones, so even a correct
-- pick would have clicked between the portraits.
--
-- IT READ THE PILOTS FROM SquadData, which did not answer. Nothing in the
-- whole 1894-line log comes from this module except "installed", and the
-- only lines it can write are the SquadData dump - so SquadData held
-- nothing. With an empty list the arrows said "Pilot 1" with no name, and
-- confirm() fell into `if p == nil then return ITBGameOver.move(1) end`,
-- which means Enter could never commit. The screen was unusable exactly
-- as he describes.
--
-- Both assumptions are gone. The portraits the game actually drew are
-- read from the scanner, which in the same log reported them precisely:
--
--   08:32:46  img/portraits/pilots/Pilot_Aquatic.png at (500,239) size 61x61
--   08:32:46  img/portraits/pilots/Pilot_Warrior.png at (640,239) size 61x61
--
-- Two of them, side by side, and their names come from the game's own
-- tables: Pilot_Aquatic.Name = "Pilot_Aquatic_Name" = "Archimedes",
-- Pilot_Warrior.Name = "Pilot_Warrior_Name" = "Gana" (text_pawns.lua 8-9).
-- The log's own text burst at 08:31:53 carries "Gana", which agrees.
--
-- WHERE TO CLICK, measured rather than assumed. The portraits are drawn at
-- double size: a 61 px image at render (500,239) covers 500-622, and its
-- centre is (561,300), which on his 1920x1080 screenshot is (841,450) -
-- dead centre of the left frame. The right one gives (701,300) -> (1051,450),
-- also exact. So the centre is the top-left plus the image size, and the
-- aim is read off each portrait rather than off a table of fractions.
--
-- Picking is permanent, so Enter has to be pressed twice.

ITBGameOver = {
	active  = false,
	focus   = 0,
	armedAt = nil,     -- time of the first Enter press
	logged  = false,
}

local G = ITBGameOver

-- Only the selectable pilots. back_1.png and the like are not pilots, and
-- the squad column down the left edge is excluded by LEFT_EDGE below.
local PORTRAIT  = "^img/portraits/pilots/Pilot_"
local DRAW_SCALE = 2          -- proven above against his screenshot
local LEFT_EDGE  = 0.15       -- fraction of the screen the side column sits in

local function text(id)
	if id == nil then return nil end
	local t
	if ITBScreenText then t = ITBScreenText.raw(id) else t = GetText(id) end
	if type(t) == "string" and t ~= "" and t ~= id then return t end
	return nil
end

-- "img/portraits/pilots/Pilot_Aquatic.png" -> "Pilot_Aquatic"
local function idOf(path)
	local file = path:match("([^/]+)%.png$") or path:match("([^/]+)$")
	return file
end

local function nameOf(id)
	local def = rawget(_G, id)
	if type(def) == "table" then
		local n = text(def.Name)
		if n then return n end
	end
	-- No definition under that id: the file name without its prefix is
	-- still better than silence, and the log carries the id itself.
	return (id:gsub("^Pilot_", ""))
end

--[[
	Anything SquadData can add - a renamed pilot, a level, experience -
	keyed by pilot id. It is allowed to be missing; on his log it was.
--]]
local function squadExtras()
	local out = {}
	local sd = rawget(_G, "SquadData")
	if type(sd) ~= "table" then return out end

	for i = 0, 2 do
		local p = sd["pawn" .. i]
		local pilot = type(p) == "table" and p.pilot
		if type(pilot) == "table" and type(pilot.id) == "string" then
			out[pilot.id] = {
				name  = (type(pilot.name) == "string" and pilot.name ~= "")
					and pilot.name or nil,
				level = tonumber(pilot.level),
				exp   = tonumber(pilot.exp),
				mech  = type(p.type) == "string" and text(p.type) or nil,
			}
		end
	end
	return out
end

--[[
	The pilots on offer, left to right, read off the screen.

	The row is found rather than assumed: portraits sharing a y are a
	row, and the biggest row that is not the squad column is the one
	being offered. Two pilots, three pilots or one all come out right,
	and everything drawn is logged so a screen that breaks the rule can
	be seen to have broken it.
--]]
function ITBGameOver.pilots()
	local list = {}
	if ITBUiScan == nil or ITBUiScan.drawn == nil then return list end

	local all = {}
	pcall(function()
		for _, e in ipairs(ITBUiScan.drawn(4)) do
			if e.path:find(PORTRAIT) then all[#all + 1] = e end
		end
	end)
	if #all == 0 then return list end

	local edge = LEFT_EDGE * (ScreenSizeX() or 1280)

	local rows = {}
	for _, e in ipairs(all) do
		if e.x > edge then
			rows[e.y] = rows[e.y] or {}
			table.insert(rows[e.y], e)
		end
	end

	local best = nil
	for _, row in pairs(rows) do
		if best == nil or #row > #best then best = row end
	end
	if best == nil then return list end

	table.sort(best, function(a, b) return a.x < b.x end)

	local extras = squadExtras()
	for _, e in ipairs(best) do
		local id = idOf(e.path)
		local x  = extras[id] or {}
		list[#list + 1] = {
			id    = id,
			name  = x.name or nameOf(id),
			mech  = x.mech,
			level = x.level,
			exp   = x.exp,
			aim   = {
				x = math.floor(e.x + e.w * DRAW_SCALE / 2 + 0.5),
				y = math.floor(e.y + e.h * DRAW_SCALE / 2 + 0.5),
			},
		}
	end
	return list
end

local function describe(i)
	local list = G.pilots()
	local p = list[i]
	if p == nil then return string.format("Pilot %d", i) end

	local bits = { string.format("Pilot %d of %d, %s", i, #list, p.name) }
	if p.mech and p.mech ~= "" then bits[#bits + 1] = "flew the " .. p.mech end
	if p.level and p.level > 0 then bits[#bits + 1] = "level " .. p.level end
	if p.exp then bits[#bits + 1] = p.exp .. " experience" end
	return table.concat(bits, ", ")
end

function ITBGameOver.move(step)
	local list = G.pilots()
	if #list == 0 then
		ITBSpeech.say("No pilot portrait is drawn on this screen, so the "
			.. "mod cannot tell you who is on offer. The log lists "
			.. "everything the game drew.")
		LOG("ITB GameOver: arrow pressed but no pilot portrait was found")
		return
	end

	G.focus = G.focus + step
	if G.focus > #list then G.focus = 1 end
	if G.focus < 1 then G.focus = #list end
	G.armedAt = nil
	ITBSpeech.say(describe(G.focus))
end

local function verify(i, point)
	if G.active then
		ITBSpeech.say("The pick was not registered. The screen is still waiting.", false)
		LOGF("ITB GameOver: click for pilot %d at render (%d,%d) of %dx%d MISSED",
			i, point.x, point.y, ScreenSizeX(), ScreenSizeY())
	else
		LOGF("ITB GameOver: pilot %d CHOSEN - click at render (%d,%d) of %dx%d",
			i, point.x, point.y, ScreenSizeX(), ScreenSizeY())
	end
end

function ITBGameOver.confirm()
	local t = os.clock()
	local list = G.pilots()
	local p = list[G.focus]

	-- Nothing reached yet: move onto the first pilot and read them. The
	-- choice is permanent, so it is never made on an unheard portrait.
	if p == nil then return ITBGameOver.move(1) end

	-- First Enter arms; a second within five seconds commits.
	if G.armedAt == nil or (t - G.armedAt) > 5 then
		G.armedAt = t
		ITBSpeech.sayf("Keep %s for the next timeline? Press Enter again to confirm.", p.name)
		return
	end

	G.armedAt = nil
	local point = p.aim

	LOGF("ITB GameOver: choosing %s (%s), aiming at render (%d,%d) of %dx%d",
		p.name, tostring(p.id), point.x, point.y,
		ScreenSizeX(), ScreenSizeY())
	ITBSpeech.sayf("Choosing %s", p.name)
	ITBSpeech.click(point.x, point.y)
	modApi:scheduleHook(900, function() pcall(verify, G.focus, point) end)
end

function ITBGameOver.install()
	modApi.events.onFrameDrawStart:subscribe(function()
		pcall(function()
			local nowActive = ITBScreenText ~= nil
				and (ITBScreenText.visible("Gameover_Instructions")
					or ITBScreenText.visible("Gameover_Saved"))

			if nowActive and not G.active then
				-- Before the first item, so the first arrow press lands on it
				-- rather than skipping past it.
				G.focus   = 0
				G.armedAt = nil

				--[[
					Everything the scanner can see, once. The 0.14.0
					version logged SquadData instead, which on his run
					was empty - so the log said nothing at all about a
					screen he could not use. This logs what was drawn,
					which is the thing that decides what the mod does.
				--]]
				if not G.logged then
					G.logged = true
					pcall(function() ITBUiScan.hurry() end)
					modApi:scheduleHook(700, function()
						pcall(function()
							local shown = {}
							for _, e in ipairs(ITBUiScan.drawn(4)) do
								if e.path:find("^img/portraits/") then
									shown[#shown + 1] = string.format(
										"%s at (%d,%d) %dx%d",
										e.path, e.x, e.y, e.w, e.h)
								end
							end
							LOGF("ITB GameOver: portraits drawn: %s",
								(#shown > 0) and table.concat(shown, " | ")
									or "none")

							local list = ITBGameOver.pilots()
							local who = {}
							for i, p in ipairs(list) do
								who[#who + 1] = string.format(
									"%d %s (%s) aim (%d,%d)", i, p.name,
									tostring(p.id), p.aim.x, p.aim.y)
							end
							LOGF("ITB GameOver: %d pilot(s) on offer: %s",
								#list, (#who > 0) and table.concat(who, " | ")
									or "none")
						end)
					end)
				end

				local hint = "Left and right arrows choose a pilot, Enter twice to keep them."
				if ITBScreenText and ITBScreenText.enabled then
					ITBScreenText.pendingHint = hint
				else
					ITBSpeech.say(hint, false)
				end
			end

			if not nowActive and G.active then G.logged = false end
			G.active = nowActive
		end)
	end)

	-- Registered before the main key handler, so the arrows cannot reach
	-- the board cursor while this screen is up.
	sdlext.addPreKeyDownHook(function(keycode)
		if not G.active then return false end

		if keycode == SDLKeycodes.ARROW_LEFT or keycode == SDLKeycodes.ARROW_UP then
			pcall(ITBGameOver.move, -1)      return true
		elseif keycode == SDLKeycodes.ARROW_RIGHT or keycode == SDLKeycodes.ARROW_DOWN then
			pcall(ITBGameOver.move, 1)       return true
		elseif keycode == SDLKeycodes.HOME then
			G.focus = 0
			pcall(ITBGameOver.move, 1)        return true
		elseif keycode == SDLKeycodes.END then
			G.focus = 0
			pcall(ITBGameOver.move, -1)       return true
		elseif keycode == SDLKeycodes.RETURN or keycode == SDLKeycodes.RETURN2 then
			pcall(ITBGameOver.confirm)       return true
		end
		return false
	end)

	LOG("ITB GameOver: installed")
end

-- 2.17.0: what screenbuffers.lua reviews on this screen.
ITBGameOver.review = {
	items = function() return ITBGameOver.pilots() end,
	words = function(_, i) return describe(i) end,
}

return ITBGameOver
