--[[
	What people say: pilots, the CEOs and the voices of the opening story.

	The game shows their words in a box with a portrait, on the maps, in
	battle and in several windows. They appear and go by themselves, so they
	are said as something that happened, each once. The last ones of a campaign
	can be read again in the reading list "Said".
--]]
local A = ...
local C, G = A.campaign, A.game

local T = { list = {} }
A.talk = T

local KEEP = 12
local NAME_SIZE = 47         -- the font of the name; the words have another
local STILL = 0.1            -- seconds, until the words are complete

local LONGEST_PAUSE = 4      -- seconds, until nobody speaks in a new window any more

local open = {}              -- object of a box = { words, since, said, line }

--[[
	Who is speaking. The game writes a name above the words of most pilots.
	The others have a portrait beside them, and its picture tells who that is.
--]]
local function by_portrait(view)
	for _, p in ipairs(A.native.pictures(view.index)) do
		local kind, name = tostring(p.name):match("portraits/(%a+)/(.+)%.png$")
		if kind == "ceo" then return C.ceo_by_picture(name .. ".png") end
		-- "back_1" is the picture behind a pilot
		if kind == "pilots" and not name:find("^back_") then return G.pilot_type(name).name end
	end
	return nil
end

-- In the window for the upgrades the box points at the picture of the pilot
-- whose mech is shown.
local function by_window(view)
	local window = A.scene.view("ResearchControl")
	local mech = window and view.parent == window.index and A.workshop.mech(window.object)
	return mech and mech.pilot and G.pilot(mech.pilot).name or nil
end

-- Lines that the game itself has set apart are sentences of their own: an
-- artificial pilot reports in short lines without a full stop.
local function sentences(text)
	return A.clean((tostring(text):gsub("([^%s%.!%?:;,])[ \t]*[\r\n]%s*(%S)", "%1. %2")))
end

local function words_in(view)
	local speaker, parts = nil, {}
	for i, t in ipairs(view.texts) do
		local text = sentences(t.s)
		if i == 1 and t.size == NAME_SIZE and #view.texts > 1 then speaker = text
		elseif text ~= "" then parts[#parts + 1] = text end
	end
	return table.concat(parts, " "), speaker
end

function T.tick()
	local now, here = A.now(), {}
	local campaign = G.campaign_object()
	if campaign ~= T.campaign then T.campaign, T.list = campaign, {} end
	for _, view in ipairs(A.scene.views or {}) do
		local words, speaker = "", nil
		if view.class == "Speech" and #view.texts > 0 then words, speaker = words_in(view) end
		if words ~= "" then
			local box = open[view.object]
			if not box or box.words ~= words then box = { words = words, since = now } end
			here[view.object] = box
			-- after the screen itself, when a new one has just come
			if not box.said and now - box.since >= STILL and (A.screens.entered or not A.screens.current) then
				box.said = true
				speaker = speaker or by_portrait(view) or by_window(view) or ""
				box.line = (speaker ~= "" and speaker .. ": " or "") .. words
				T.list[#T.list + 1] = box.line
				if #T.list > KEEP then table.remove(T.list, 1) end
				if A.config.talk then A.speech.event(box.line, true) end
			end
		end
	end
	open = here
end

--[[
	True while somebody in this window has not said yet what they are there
	for. Their words come after the button that goes on, and who does not see
	the box coming would go on without them.
--]]
function T.pending(view)
	for _, v in ipairs(A.scene.views or {}) do
		if v.class == "Speech" and v.parent == view.index then
			local box = open[v.object]
			if box then return not box.said end
			return #v.texts > 0 or A.now() - (A.screens.since or 0) < LONGEST_PAUSE
		end
	end
	return false
end

-- What is being said right now, for reading a screen again. view is a window
-- and optional: then only what somebody says in it.
function T.now(view)
	local out = {}
	for _, v in ipairs(A.scene.views or {}) do
		local box = v.class == "Speech" and open[v.object]
		if box and box.line and (not view or v.parent == view.index) then out[#out + 1] = box.line end
	end
	return out
end

-- Adds the reading list, the newest first, when there is anything in it.
function T.add_to(lists)
	if #T.list == 0 then return end
	local lines = {}
	for i = #T.list, 1, -1 do lines[#lines + 1] = T.list[i] end
	lists[#lists + 1] = { key = "talk", label = A.text("buffer_talk"), lines = lines }
end
