--[[
	Where the game keeps the things the mod reads.

	All places in the program and in its objects that the Lua side uses are
	written down here and, for a campaign with its maps, in campaign.lua, and
	nowhere else. They belong to Into the Breach 1.2.93.
	The helper compares the program with that version before it reads
	anything; its own list is in native/game_1_2_93.h.

	Most of what is said comes from the texts the game draws. These places
	are for what it shows as a picture or as a frame around something: which
	thing has the focus, which squads are unlocked, which medals are won.

	Everything here only reads. What cannot be read is nil.
--]]
local A = ...

local G = {}
A.game = G

local function get(...) return A.native.get(...) end
local function peek(...) return A.native.peek(...) end
G.peek = peek

-- The addresses of the elements of a list of the game, size bytes each.
function G.vector(object, offset, size, most)
	local out = {}
	local first, last = peek("u", object, offset), peek("u", object, offset + 4)
	if not first or not last or last <= first then return out end
	for i = 0, math.min((last - first) / size, most or 100) - 1 do out[i + 1] = first + i * size end
	return out
end

local function flag(object, offset)
	return (peek("b", object, offset) or 0) ~= 0
end

-- ------------------------------------------------------------ main menu

local PROGRAM, GAME_OBJECT = 0x8b9cf8, 0x18
local MENU_FOCUS = 0x1400                    -- in the game's object
local TEXT_FIELD = 0x8b9c58                  -- above 0 while a text field is open

function G.menu_focus()
	return get("d", PROGRAM, GAME_OBJECT, MENU_FOCUS)
end

function G.typing()
	return (get("d", TEXT_FIELD) or 0) > 0
end

-- True while the console for developers takes the keys, nil when not known.
local CONSOLE = 0x8b9c7d

function G.console_open()
	local open = nil
	if A.native.reading then open = get("b", CONSOLE) end
	if open == nil then return nil end
	return open ~= 0
end

-- The running campaign, nil in the main menu.
local CAMPAIGN = 0x10                        -- in the game's object

function G.campaign_object()
	local object = get("u", PROGRAM, GAME_OBJECT, CAMPAIGN)
	return object and object ~= 0 and object or nil
end

--[[
	The end of a timeline is a part of the main menu's window: kind of ending
	(1 saved, 2 lost), whether the player still has to choose, the pilots who
	are alive, and the one in focus, from 1 on.
--]]
local END_KIND, END_CHOICE, END_PILOTS, END_FOCUS = 0xcd8, 0x11c5, 0x13a8, 0x13b4

function G.ending(menu)
	return flag(menu, END_CHOICE)
end

-- the menu's entries are hidden before and after that, too
function G.menu_covered(menu)
	return flag(menu, END_CHOICE) or (peek("d", menu, END_KIND) or 0) ~= 0
end

function G.ending_pilots(menu)
	local out = {}
	for i, slot in ipairs(G.vector(menu, END_PILOTS, 8, 12)) do out[i] = peek("u", slot, 0) end
	return out
end

function G.ending_focus(menu)
	local at = peek("d", menu, END_FOCUS)
	return at and at >= 0 and at + 1 or nil
end

-- True while the entries of the main menu slide out and as long as they are
-- gone: the game is on its way to the hangar or into a campaign.
function G.menu_leaving(menu)
	return flag(menu, 0x125)
end

--[[
	The keys of the game, as they are now. Lua has them too, but learns of a
	change only when the settings are read again. The numbers are those of
	SDL, -1 or 0 for none; those with an empty name are not in use.

	This is asked for often and hardly ever changes. So it is read as one
	block, and the same table is given back until something has changed.
--]]
local KEY_SIZE, key_shape = 0x20, nil
local hotkeys = {}

function G.hotkeys()
	local first, last = get("u", 0x8d57d4), get("u", 0x8d57d8)
	if not first or not last or last <= first then return {} end
	key_shape = key_shape or A.native.shape("name=s0 one=d18 two=d1c")
	local hash, list = A.native.records(key_shape, first, math.min((last - first) / KEY_SIZE, 40), KEY_SIZE,
		hotkeys.at == first and hotkeys.hash or nil)
	if not hash then return {} end
	if list then
		hotkeys = { at = first, hash = hash, list = {} }
		for i, key in ipairs(list) do hotkeys.list[i] = { key.one, key.two, name = key.name } end
	end
	return hotkeys.list
end

function G.muted()
	local value = get("b", 0x8b9cec)
	return value and value ~= 0
end

--[[
	A setting of the game is an entry of a hash table: its name and a number.
	The entry stays where it is, so it is looked for once and only checked
	when its number has changed.
--]]
local SETTINGS, BUCKETS = 0x8d57f4, 0x8d57e4
local ENTRY_NAME, ENTRY_VALUE = 0x08, 0x20

local function find_setting(name)
	local first, count = get("u", SETTINGS), get("u", BUCKETS)
	local at = first and count and peek("u", first, count * 4)
	for _ = 1, 500 do
		if not at or at == 0 then return nil end
		if peek("s", at, ENTRY_NAME) == name then return at end
		at = peek("u", at)
	end
	return nil
end

-- The number of a setting, nil without one. It goes through all of them, so
-- it is nothing for every frame.
function G.setting(name)
	local at = find_setting(name)
	return at and peek("d", at, ENTRY_VALUE)
end

local full = { looked = -100 }

function G.full_screen()
	local value = full.at and peek("d", full.at, ENTRY_VALUE)
	if value and value == full.value then return value ~= 0 end
	-- without an entry it is not looked for in every frame
	if not value and A.now() - full.looked < 5 then return nil end
	full.at, full.looked = find_setting("fullscreen"), A.now()
	full.value = full.at and peek("d", full.at, ENTRY_VALUE)
	return full.value and full.value ~= 0
end

-- the middle and the two side buttons of a mouse can be hotkeys as well
local MOUSE_KEYS = { [0x7ffffffc] = "Mouse_Middle", [0x7ffffffd] = "Mouse_X1", [0x7ffffffe] = "Mouse_X2" }

-- what the game calls a key; nil for none
function G.key_name(code)
	if not code or code <= 0 then return nil end
	if MOUSE_KEYS[code] then return A.game_text(MOUSE_KEYS[code]) end
	return A.native.key_name(code)
end

-- the words for the key that a function of the game has now, by the number
-- of the function in the list
function G.hotkey(index)
	local key = G.hotkeys()[index]
	local code = key and (key[1] > 0 and key[1] or key[2]) or 0
	if code <= 0 then return A.text("key_none") end
	local name = A.keys.names[code]
	return name and A.keys.speakable(name) or G.key_name(code) or A.text("key_none")
end

-- "A: Select Mech 1, a key of the game", a line for the list of the keys
function G.hotkey_lines(indexes)
	local out = {}
	for i, index in ipairs(indexes) do
		out[i] = A.text("key_of_game", G.hotkey(index), A.keys.game_key_name(index))
	end
	return out
end

G.MECH_KEYS = { 4, 5, 6 }
local NEXT_UNIT = 15

-- On a map these keys open the upgrades of a mech.
function G.mech_key_lines() return G.hotkey_lines(G.MECH_KEYS) end

-- In the window with the upgrades the key for the next unit goes to the next mech as well.
function G.upgrade_key_lines()
	local lines = G.mech_key_lines()
	lines[#lines + 1] = A.text("key_of_game", G.hotkey(NEXT_UNIT), A.text("act_next_mech"))
	return lines
end

-- "A, S and D"
function G.mech_keys()
	local out = {}
	for i, index in ipairs(G.MECH_KEYS) do out[i] = G.hotkey(index) end
	return A.list_text(out)
end

-- in the options: the window for these keys, and whether it waits for one
function G.hotkey_window(options)
	return flag(options, 0x2020)
end

function G.hotkey_waiting(options)
	return (peek("d", options, 0x202c) or -1) >= 0
end

-- typing a name: the window with the keyboard on the screen
G.name_window = {
	name = 0x1c, length = 0x2c, room = 0x30,       -- the name, four bytes for each character
	choices = 0x34, choices_end = 0x38,            -- the open list of accented letters
	keys = 0x50, keys_end = 0x54, key_size = 0x40,
	second_sign = 0x18, accents = 0x30, accents_end = 0x34, choice_size = 0x18,       -- in a key
	longest = 0xc4,
	colour = 0xc8,                                 -- number of the colours, from 0 on
	mech = 0xd0,                                   -- the mech whose colours can be changed here, else 0
}

-- in the main menu's object
function G.credits_open(menu)
	return flag(menu, 0xbd68)
end

-- 4 when they roll; 1 to 3 is the end of the story after a won game
function G.credits_step(menu)
	return peek("d", menu, 0xbdd0)
end

-- -------------------------------------------------------------- hangar

G.TRAVELER, G.SQUAD = 1, 2                   -- which side of the hangar is being edited

-- The hangar is a part of the main menu, which is a part of the game's
-- object. It is there all the time, on the screen or not.
local HANGAR = 0x2c + 0x1778

function G.hangar_object()
	local game = get("u", PROGRAM, GAME_OBJECT)
	return game and game ~= 0 and game + HANGAR or nil
end

--[[
	The state of the hangar. focus is 7 for none, 3 for the medals, 2, 1 and 0
	for the achievements from left to right, 4 to 6 for the mechs. From the
	moment a campaign is started the hangar is on its way out: the mechs light
	up one after the other, and no key does anything any more.
--]]
function G.hangar(object)
	return {
		launching = (peek("d", object, 0xe28) or -2) > -2,
		side = peek("d", object, 0x4068) or 0,
		focus = peek("d", object, 0x406c) or 7,
		choice = peek("d", object, 0x9c),
		traveler_mech = peek("d", object, 0x1a34) or 0,
		editing = flag(object, 0x1a74),      -- a custom squad is being put together
		naming = flag(object, 0x40d4),       -- the keyboard on the screen is open
	}
end

-- A mech as the game holds it: its type and what it is equipped with.
function G.mech(object)
	if not object or object == 0 then return nil end
	local mech = { type = peek("s", object, 0x94), weapons = {} }
	for _, slot in ipairs(G.vector(object, 0x04, 8, 6)) do
		local id = peek("s", slot, 0, 0)
		if id and id ~= "" and id ~= "Move" then mech.weapons[#mech.weapons + 1] = id end
	end
	return mech
end

function G.hangar_mechs(object)
	local out = {}
	for _, slot in ipairs(G.vector(object, 0x50, 4, 3)) do out[#out + 1] = G.mech(peek("u", slot, 0)) end
	return out
end

--[[
	The pilots who can be the Time Traveler, in the order of the game's window.
	The first place is for the pilot of the last timeline; it is empty when
	nobody came through.
--]]
local PILOT_WINDOW = 0x36c0                  -- in the hangar

function G.pilots(object)
	local out = {}
	for i, slot in ipairs(G.vector(object, 0x40, 8, 200)) do
		local pilot = peek("u", slot, 0)
		if pilot and pilot ~= 0 then
			local id = peek("s", pilot, 0x78)
			out[i] = { id = id, name = peek("s", pilot, 0x14), unlocked = i == 1 or G.pilot_unlocked(id) }
		else
			out[i] = false
		end
	end
	return out
end

-- The game offers a random pilot when there are two or more to choose from.
function G.free_pilots(hangar)
	local n = 0
	for i, pilot in ipairs(G.pilots(hangar + PILOT_WINDOW)) do
		if i > 1 and pilot and pilot.unlocked then n = n + 1 end
	end
	return n
end

--[[
	The window for a squad of one's own: the class in front, its mechs, the
	focused one and the ones already chosen, all as numbers of mechs.
--]]
function G.squad_editor(object)
	local e = { class = peek("d", object, 0x1aa0) or 0, focus = peek("d", object, 0x4070), classes = {}, chosen = {}, mechs = {} }
	for _, tab in ipairs(G.vector(object, 0x1a88, 0x30, 12)) do
		local class = { id = peek("s", tab, 0), mechs = {} }
		for _, at in ipairs(G.vector(tab, 0x24, 4, 60)) do class.mechs[#class.mechs + 1] = peek("d", at, 0) end
		e.classes[#e.classes + 1] = class
	end
	for _, at in ipairs(G.vector(object, 0x1c74, 4, 3)) do e.chosen[#e.chosen + 1] = peek("d", at, 0) end
	for i, entry in ipairs(G.vector(object, 0x1a68, 0x50, 200)) do
		e.mechs[i - 1] = {
			unlocked = flag(entry, 0),
			type = peek("s", entry, 0x04),
			squad = peek("s", entry, 0x1c),
			class = peek("s", entry, 0x34),
		}
	end
	return e
end

-- ------------------------------------------------------ list of squads

-- the squads in the order of the list, eight on a page
local SQUAD_ORDER = { 8, 9, 0, 1, 2, 3, 4, 5, 6, 7, 11, 12, 13, 14, 15, 10 }
local SQUADS_ON_PAGE = 8

function G.squad_list(object)
	local page = peek("d", object, 0x1478) or 0
	local list = { page = page, focus = peek("d", object, 0x1470), choices = {} }
	for i = 1, SQUADS_ON_PAGE do list.choices[i] = SQUAD_ORDER[page * SQUADS_ON_PAGE + i] end
	return list
end

-- ------------------------------------------------------ other windows

-- 0 the difficulty, 1 to 4 the switches, 5 Start
function G.difficulty_focus(object)
	return peek("d", object, 0x710)
end

-- The place of the pilot in focus, from 0 on; see G.pilots for the order.
function G.pilot_focus(object)
	return peek("d", object, 0x42c)
end

--[[
	The achievements in the order of the window: three for each squad, then the
	general ones. Each belongs to one of the two pages. open is false for those
	of a locked squad.
--]]
local ACHIEVEMENT_FOCUS, ACHIEVEMENT_PAGE = 0x7fc, 0x7f8
local OF_SQUADS = 45

function G.achievement_focus(object)
	local i = peek("d", object, ACHIEVEMENT_FOCUS)
	return i and i + 1
end

-- 0 the squads, 1 the general ones
function G.achievement_page(object)
	return peek("d", object, ACHIEVEMENT_PAGE) == 1 and 1 or 0
end

function G.achievements(object)
	local out = {
		focus = G.achievement_focus(object),
		page = G.achievement_page(object),
		entries = {},
	}
	for i, at in ipairs(G.vector(object, 0x44, 0x128, 200)) do
		out.entries[i] = { id = peek("s", at, 0x10c), open = flag(at, 0x80), page = i > OF_SQUADS and 1 or 0 }
	end
	return out
end

--[[
	The menu during a campaign: the button in focus, from 0 on, and the
	achievement of the squad that the game explains, from 0 on, -1 for none.
--]]
function G.game_menu_focus(object)
	return peek("d", object, 0xef0) or 0, peek("d", object, 0x1f68) or -1
end

-- What the menu holds; secured has one entry for each island, in the order of
-- the window.
function G.game_menu(object)
	local out = { examined = peek("d", object, 0x1f68) or -1, buttons = {}, achievements = {}, secured = {} }
	for i, at in ipairs(G.vector(object, 0xef4, 4, 10)) do out.buttons[i] = peek("u", at, 0) end
	for i, at in ipairs(G.vector(object, 0x1608, 0x128, 3)) do out.achievements[i] = peek("s", at, 0x10c) end
	local bits = peek("u", object, 0x1734, 0) or 0
	for i = 1, 4 do out.secured[i] = math.floor(bits / 2 ^ (i - 1)) % 2 == 1 end
	return out
end

-- ---------------------------------------------------------- statistics

--[[
	The window lists the best games; the records of them are in an object of
	their own. focus counts from 0 on and is -1 when none of them has it.
	The other parts of the window are frames; they are placed here as the
	program places them.
--]]
local TOP_SCORES = 5

function G.statistics_focus(object)
	return peek("d", object, 0x2840) or -1
end

function G.statistics(object)
	local out = {
		focus = G.statistics_focus(object), filter = flag(object, 0x27c4),
		squad = peek("d", object, 0x9b0) or 0, scores = {},
	}
	local records = peek("u", object, 0x24)
	for _, at in ipairs(records and G.vector(records, 0x54, 0x54, 100) or {}) do
		if #out.scores < TOP_SCORES and (not out.filter or peek("d", at, 0) == out.squad) then
			local score = {
				saved = peek("d", at, 0x34) or 0, kills = peek("d", at, 0x38) or 0, failed = peek("d", at, 0x40) or 0,
				victory = flag(at, 0x48), islands = peek("d", at, 0x4c), seconds = peek("f", at, 0x50) or 0,
				mechs = {}, pilots = {},
			}
			local weapons = G.vector(at, 0x1c, 0x18, 6)
			for i, mech in ipairs(G.vector(at, 0x04, 0x18, 3)) do
				local m = { type = peek("s", mech, 0), weapons = {} }
				for slot = i * 2 - 1, i * 2 do
					local id = weapons[slot] and peek("s", weapons[slot], 0) or ""
					if id ~= "" then m.weapons[#m.weapons + 1] = G.weapon_name(id) end
				end
				score.mechs[i] = m
			end
			for _, pilot in ipairs(G.vector(at, 0x28, 8, 3)) do
				local id = peek("s", pilot, 0, 0x78)
				if id and id ~= "" then score.pilots[#score.pilots + 1] = id end
			end
			out.scores[#out.scores + 1] = score
		end
	end
	local frame = {}
	for i = 0, 3 do frame[i + 1] = peek("d", object, 0x1c, i * 4) or 0 end
	local column = math.floor((frame[3] - 80) / 3)
	local x, y = frame[1] + column + 40, frame[2] + 30
	out.squad_area = { x = x, y = y, w = column, h = 295 }
	out.pilot_area = { x = x, y = y + 325, w = column, h = 205 }
	out.totals_area = { x = x + column + 20, y = y, w = column, h = frame[4] - 50 }
	return out
end

-- ------------------------------------------------------------- profile

local PROFILES, PROFILE_NAME = 0x8d67bc, 0x8d67a4
local PROFILE_LIST, PROFILE_TITLES = 0x8d67d4, 0x8d67e0

local function current_profile()
	local name, buckets, list = get("s", PROFILE_NAME), get("u", PROFILES + 0x04), get("u", PROFILES + 0x14)
	local node = list and list ~= 0 and buckets and peek("u", list, buckets * 4)
	for _ = 1, 100 do
		if not node or node == 0 then return nil end
		if peek("s", node, 8) == name then return node + 0x20 end
		node = peek("u", node, 0)
	end
	return nil
end

-- False after the profile in use has been deleted, until another one is chosen.
function G.has_profile() return current_profile() ~= nil end

local function profile_list(at)
	local out, first, last = {}, get("u", at), get("u", at + 4)
	for i = 0, first and last and math.min((last - first) / 0x18, 100) - 1 or -1 do
		out[i + 1] = peek("s", first + i * 0x18, 0) or ""
	end
	return out
end

--[[
	All profiles, in the order in which the game lets the player choose from
	them. These are the names of their folders, by which the game knows them.
--]]
function G.profile_names() return profile_list(PROFILE_LIST) end

--[[
	The name that the player has given to a profile. The game shows only this
	one. It is another than the name of the folder when it has a space or a
	sign in it: then the folder is called "Alpha", "Beta" and so on. Nil when
	the game has no such profile.
--]]
function G.profile_title(name)
	local names, titles = G.profile_names(), profile_list(PROFILE_TITLES)
	local at = A.index_of(names, name)
	if not at then return nil end
	local title = #names == #titles and titles[at]
	return title and title ~= "" and title or name
end

--[[
	Whether the game has a profile of this name, or one that would lie in the
	same folder: Windows makes no difference between capital and small letters
	and leaves out a full stop at the end. In doubt it has.
--]]
function G.profile_exists(name)
	local function folder(text) return (text:lower():gsub("[%. ]+$", "")) end
	if not get("u", PROFILE_LIST) or not get("u", PROFILE_LIST + 4) then return true end
	if folder(get("s", PROFILE_NAME) or "") == folder(name) then return true end
	for _, other in ipairs(G.profile_names()) do
		if folder(other) == folder(name) then return true end
	end
	return false
end

--[[
	What the profile has reached: for an achievement or a medal the difficulty
	it was won on, 0 easy, 1 normal, 2 hard, 3 unfair. Nil when not won.
--]]
function G.won(name)
	local profile = current_profile()
	if not profile then return nil end
	for _, at in ipairs(G.vector(profile, 0x88, 0x1c, 400)) do
		if peek("s", at, 0) == name then return peek("d", at, 0x18) end
	end
	return nil
end

local bit = { 1, 2, 4, 8, 16, 32, 64, 128, 256, 512, 1024, 2048, 4096, 8192, 16384, 32768 }

function G.squad_unlocked(choice)
	local profile = current_profile()
	if not profile then return nil end
	if flag(profile, 0x55) then return true end
	local bits = peek("u", profile, 0x34, 0)
	if not bits or choice < 0 or choice >= (peek("d", profile, 0x40) or 0) then return false end
	return math.floor(bits / bit[choice + 1]) % 2 == 1
end

-- How many of the four islands this profile has opened.
function G.islands_unlocked()
	local profile = current_profile()
	return profile and peek("d", profile, 0x30) or 0
end

function G.pilot_unlocked(id)
	if id == "Pilot_Original" then return true end
	local profile = current_profile()
	for _, at in ipairs(profile and G.vector(profile, 0x48, 0x18, 400) or {}) do
		if peek("s", at, 0) == id then return true end
	end
	return false
end

-- -------------------------------------------------------------- squads

local CORPORATIONS = { "Archive", "Rust", "Pinnacle", "Detritus" }
local NAMED = {
	[8] = "Random", [9] = "Custom", [10] = "Secret", [11] = "Squad_Bomber", [12] = "Squad_Spiders",
	[13] = "Squad_Mist", [14] = "Squad_Heat", [15] = "Squad_Cataclysm",
}

G.RANDOM_SQUAD, G.CUSTOM_SQUAD = 8, 9

-- The types of the mechs of a squad; the random and the custom one have none.
function G.squad_mechs(choice)
	if choice == G.RANDOM_SQUAD or choice == G.CUSTOM_SQUAD then return {} end
	local ok, squad = pcall(function() return modApi:getSquadForChoice(choice) end)
	return ok and type(squad) == "table" and squad.mechs or {}
end

-- The name under which texts, medals and achievements of a squad are kept.
function G.squad_key(choice)
	return NAMED[choice] or CORPORATIONS[choice % 4 + 1] .. (choice < 4 and "_A" or "_B")
end

-- the other way round; nil when there is no such squad
function G.squad_choice(key)
	for choice = 0, 15 do
		if G.squad_key(choice) == key then return choice end
	end
	return nil
end

function G.squad_title(choice)
	return A.game_text("TipTitle_" .. G.squad_key(choice)) or G.squad_key(choice)
end

function G.squad_about(choice)
	return A.game_text("TipText_" .. G.squad_key(choice))
end

--[[
	A mod can put a squad of its own in the place of one of the game's. The
	mod loader keeps the medals and achievements of those and draws them over
	the game's. Returns the name of such a squad, else nil.
--]]
local function added_squad(choice)
	local ok, id = pcall(function()
		if choice == G.RANDOM_SQUAD or choice == G.CUSTOM_SQUAD then return nil end
		local squad = modApi:getSquadForChoice(choice)
		return squad and modApi:isModdedSquad(squad.id) and squad.id or nil
	end)
	return ok and id or nil
end

--[[
	The squad of the running campaign when a mod has added it, else false. It
	may have lost its place in the list of squads since the campaign began.
--]]
function G.campaign_added_squad()
	local ok, id = pcall(function()
		local id = GAME.additionalSquadData.squad
		return modApi:isModdedSquad(id) and id
	end)
	return ok and id or false
end

local DIFFICULTIES = { [0] = "Toggle_Easy", "Toggle_Normal", "Toggle_Hard", "Toggle_Unfair" }
local LOADER_DIFFICULTIES = { EASY = 0, NORMAL = 1, HARD = 2, UNFAIR = 3 }

--[[
	The three medals of a squad: for winning with two, three and four secured
	islands. Each has the text of the game and its difficulty, nil when the
	medal is not won. added is only given for a campaign.
--]]
function G.medals(choice, added)
	if added == nil then added = added_squad(choice) end
	local key, out = G.squad_key(choice), {}
	local kept = added and modApi.medals:readData(added) or {}
	for islands = 2, 4 do
		local level
		if added then level = LOADER_DIFFICULTIES[kept[islands .. "islands"] or ""]
		else level = G.won(key .. "_Victory_" .. islands) end
		local level_name = A.game_text(level and DIFFICULTIES[level] or "Hangar_None") or ""
		out[#out + 1] = {
			islands = islands, level = level, level_name = level_name,
			text = A.game_text("Hangar_Island_Victory_" .. islands, level_name) or level_name,
		}
	end
	return out
end

-- The three achievements of a squad, each worth a coin. The Secret Squad has
-- none: the game knows no texts for them.
function G.squad_achievements(choice, added)
	if added == nil then added = added_squad(choice) end
	local key, out = G.squad_key(choice), {}
	local kept = added and modApi.achievements:getSquadAchievements(added) or {}
	for i = 1, 3 do
		local a
		if added then
			a = kept[i] and { title = kept[i].name, about = kept[i]:getTooltip(), won = kept[i]:isComplete() }
		else
			local name = key .. "_" .. i
			a = A.game_text("Ach_" .. name .. "_Title") and G.achievement(name)
		end
		if a then out[#out + 1] = a end
	end
	return out
end

-- Medals and achievements of a squad, line by line.
function G.squad_won(choice)
	local out = {}
	for _, m in ipairs(G.medals(choice)) do out[#out + 1] = m.text end
	for _, a in ipairs(G.squad_achievements(choice)) do
		out[#out + 1] = A.join { a.title .. ", " .. A.text(a.won and "won" or "not_won"), a.about }
	end
	return out
end

-- An achievement by its name in the profile, as in "Archive_A_1".
function G.achievement(name)
	name = tostring(name)
	return {
		title = A.game_text("Ach_" .. name .. "_Title") or name,
		about = A.game_text("Ach_" .. name .. "_Text") or "",
		won = G.won(name) ~= nil,
	}
end

-- --------------------------------------------------------------- mechs

--[[
	An upgraded weapon has a type of its own, as in "Ranged_Rocket_A". Its name
	is that of the weapon.
--]]
function G.weapon_name(id)
	local plain = id:gsub("_AB$", ""):gsub("_[AB]$", "")
	local def = rawget(_G, plain)
	return A.phrase(A.game_text(id .. "_Name") or A.game_text(plain .. "_Name") or type(def) == "table" and def.Name or id)
end

-- The words about a weapon in its box: what kind it is and what it does.
function G.weapon_lines(id)
	local def, out = rawget(_G, G.plain_weapon(id)), {}
	if type(def) ~= "table" then return out end
	local passive = type(def.Passive) == "string" and def.Passive ~= ""
	local class = passive and A.game_text("Skill_ClassPassive") or type(def.Class) == "string" and def.Class ~= ""
		and G.class_name(def.Class) or nil
	if class then out[1] = class end
	return G.weapon_about(id, out)
end

-- the name of a weapon without its upgrades
function G.plain_weapon(id)
	return (id:gsub("_AB$", ""):gsub("_[AB]$", ""))
end

-- What the game says a weapon does, without its class.
function G.weapon_about(id, out)
	local plain = G.plain_weapon(id)
	local def = rawget(_G, plain)
	if type(def) ~= "table" then return out or {} end
	-- a weapon that nobody has described, such as the repair of a leader
	local about = def.Description ~= "Null" and def.Description or nil
	return A.lines(A.game_text(plain .. "_Description") or A.game_text(plain .. "_Text") or about, out or {})
end

-- "Ranged Class Weapon" or "Passive Effect", as the game's window has it
function G.weapon_class(id)
	local def = rawget(_G, G.plain_weapon(id))
	if type(def) ~= "table" then return nil end
	if type(def.Passive) == "string" and def.Passive ~= "" then return A.game_text("Skill_ClassPassString") end
	if type(def.Class) ~= "string" or def.Class == "" then return nil end
	return A.game_text("Skill_ClassString", G.class_name(def.Class)) or G.class_name(def.Class)
end

--[[
	The upgrades that a weapon in use has: they are part of its name, as in
	Prime_Punchmech_AB.
--]]
function G.weapon_upgrades(id)
	local plain, out = G.plain_weapon(id), {}
	local which = id:match("_(AB)$") or id:match("_([AB])$") or ""
	for number, letter in ipairs({ "A", "B" }) do
		if which:find(letter) then
			local name = A.game_text(plain .. "_Upgrade" .. number)
			local about = A.game_text(plain .. "_" .. letter .. "_UpgradeDescription")
			if name then out[#out + 1] = about and name .. ": " .. about or name end
		end
	end
	return out
end

-- a weapon that works all the time and is never fired
function G.is_passive(id)
	local def = rawget(_G, id) or rawget(_G, G.plain_weapon(id))
	return type(def) == "table" and type(def.Passive) == "string" and def.Passive ~= ""
end

function G.class_name(id)
	return A.game_text("Skill_Class" .. tostring(id)) or tostring(id)
end

--[[
	What the game writes about the damage of a weapon in its window, nil when
	the weapon does none. The upgraded forms have damage of their own.
--]]
function G.weapon_damage(id)
	local def, out = rawget(_G, id), {}
	if type(def) ~= "table" then return nil end
	local function line(name, value)
		out[#out + 1] = A.clean((A.game_text(name) or name) .. " " .. value)
	end
	local damage = tonumber(def.TipDamage) or -1
	if damage == -1 then damage = tonumber(def.Damage) or 0 end
	local least = tonumber(def.MinDamage) or -1
	if type(def.TipDamageCustom) == "string" and def.TipDamageCustom ~= "" then
		line("Skill_Damage", A.game_text(def.TipDamageCustom) or A.clean(def.TipDamageCustom))
	elseif damage >= 1000 then
		line("Skill_Damage", A.text("does_kill"))
	elseif damage > 0 then
		line("Skill_Damage", least >= 0 and least ~= damage and least .. " - " .. damage or tostring(damage))
	end
	local own = tonumber(def.SelfDamage) or 0
	if own > 0 then line("Skill_SelfDamage", tostring(own)) end
	return out[1] and table.concat(out, ". ") or nil
end

--[[
	A type of mech from the game's own table, for the places where the game
	shows a picture of it only.
--]]
function G.mech_type(id)
	local def = type(id) == "string" and rawget(_G, id)
	if type(def) ~= "table" then return { name = tostring(id), weapons = {} } end
	local weapons = {}
	for _, w in ipairs(def.SkillList or {}) do weapons[#weapons + 1] = G.weapon_name(w) end
	return {
		name = A.game_text(id) or def.Name or id,
		class = def.Class and def.Class ~= "" and G.class_name(def.Class) or nil,
		health = def.Health, move = def.MoveSpeed,
		flying = def.Flying == true, armoured = def.Armor == true,
		weapons = weapons,
	}
end

--[[
	The name of any unit by its type. The Vek have a type for each level, as in
	"Scorpion1" and "Scorpion2", and lists of the game name them without.
--]]
function G.unit_name(id)
	id = tostring(id)
	local def = rawget(_G, id)
	local name = A.game_text(id)
	if name then return name end
	if type(def) == "table" and def.Name and def.Name ~= "Unnamed Pawn" then return A.game_text(def.Name) or A.clean(def.Name) end
	return not id:find("%d$") and A.game_text(id .. "1") or id
end

function G.mech_line(m)
	local out = { m.name }
	if m.class then out[#out + 1] = m.class end
	if m.health then out[#out + 1] = A.text("health", m.health) end
	if m.move then out[#out + 1] = A.text("move", m.move) end
	if m.flying then out[#out + 1] = A.text("flying") end
	if m.armoured then out[#out + 1] = A.text("armoured") end
	for _, w in ipairs(m.weapons) do out[#out + 1] = w end
	return table.concat(out, ", ")
end

-- ------------------------------------------------------------- colours

--[[
	The colours of a mech are those of a squad. The game shows them and has no
	word for them; the mod loader knows whose they are and how they look. A
	mod can bring colours of its own, with a name of their own.
--]]
local PALETTE_SQUADS = {
	["Rift Walkers"] = 0, ["Rusting Hulks"] = 1, ["Zenith Guard"] = 2, ["Blitzkrieg"] = 3,
	["Steel Judoka"] = 4, ["Flame Behemoths"] = 5, ["Frozen Titans"] = 6, ["Hazardous Mechs"] = 7,
	["Secret Squad"] = 10, ["Bombermechs"] = 11, ["Arachnophiles"] = 12, ["Mist Eaters"] = 13,
	["Heat Sinkers"] = 14, ["Cataclysm"] = 15,
}
local PLATES = 2                             -- the largest surface, in full light

local TONES = {
	{ "white", 250, 250, 250 }, { "light_grey", 190, 190, 190 }, { "grey", 125, 125, 125 },
	{ "dark_grey", 70, 75, 70 }, { "black", 20, 20, 20 }, { "red", 190, 50, 50 }, { "red", 235, 40, 40 },
	{ "orange", 215, 125, 45 }, { "yellow", 250, 230, 50 }, { "light_yellow", 250, 250, 160 },
	{ "olive", 130, 125, 65 }, { "brown", 110, 70, 40 }, { "beige", 225, 200, 160 }, { "sand", 185, 160, 130 },
	{ "green", 90, 175, 100 }, { "green", 50, 200, 50 }, { "dark_green", 40, 90, 45 },
	{ "turquoise", 100, 245, 210 }, { "blue_grey", 80, 120, 135 }, { "light_blue", 190, 240, 250 },
	{ "blue", 60, 110, 220 }, { "dark_blue", 35, 45, 120 }, { "violet", 140, 115, 170 },
	{ "violet", 150, 60, 190 }, { "pink", 250, 120, 195 },
}

local function tone(colour)
	local best, distance = nil, math.huge
	for _, t in ipairs(TONES) do
		local r, g, b = colour.r - t[2], colour.g - t[3], colour.b - t[4]
		local d = r * r + g * g + b * b
		if d < distance then best, distance = t[1], d end
	end
	return best and A.text("tone_" .. best)
end

-- number counts from 0, as the game does
function G.palette_name(number)
	local ok, palette = pcall(function() return modApi:getPalette(number + 1) end)
	if not ok or type(palette) ~= "table" then return A.text("palette", tostring(number + 1)) end
	local squad = PALETTE_SQUADS[palette.id]
	local name = squad and G.squad_title(squad) or palette.name or palette.id
	local plates = type(palette.colorMap) == "table" and palette.colorMap[PLATES]
	return A.text("palette", name) .. (plates and ", " .. tone(plates) or "")
end

-- -------------------------------------------------------------- pilots

-- The pilots of the corporations all look alike and have a name each time.
local RECRUITS = {
	Pilot_Archive = "Corp_Grass_Bark", Pilot_Rust = "Corp_Desert_Bark",
	Pilot_Pinnacle = "Corp_Snow_Bark", Pilot_Detritus = "Corp_Factory_Bark",
}

--[[
	A pilot by the name of the type, as in "Pilot_Soldier": the name and the
	ability, in the words the game uses in its own box.
--]]
-- True when a pilot has this ability, by birth or because of the level reached.
function G.pilot_has(pilot, skill)
	if peek("s", pilot, 0x60) == skill then return true end
	for i, at in ipairs(G.vector(pilot, 0xcc, 0x74, 4)) do
		if i <= (peek("d", pilot, 0x5c) or 0) and peek("s", at, 0) == skill then return true end
	end
	return false
end

-- The game's words about an ability: name, what it does.
local function skill(id)
	if not id or id == "" then return nil end
	-- what a pilot was born with and what it has learned are filed differently
	return A.game_text("Pilot_" .. id .. "_Title") or A.game_text("Pilot_" .. id .. "Name"),
		A.game_text("Pilot_" .. id .. "_Text") or A.game_text("Pilot_" .. id .. "Desc")
end

local function skill_line(id)
	local name, about = skill(id)
	return name and about and name .. ": " .. about or name or about
end

--[[
	A pilot in use.
	  ability   { id, name, about } it was born with, nil without one
	  learned   the same for what the levels it has reached have brought
	  has       experience, needs is what the next level takes, 0 at the end
	  artificial  the program that flies a mech without a pilot
--]]
function G.pilot(pilot)
	local function known(id)
		local name, about = skill(id)
		return (name or about) and { id = id, name = name or "", about = about } or nil
	end
	local p = {
		object = pilot, name = A.clean(peek("s", pilot, 0x14)), ability = known(peek("s", pilot, 0x60)), learned = {},
		level = peek("d", pilot, 0x5c) or 0, has = peek("d", pilot, 0x30) or 0, needs = peek("d", pilot, 0x34) or 0,
		artificial = peek("b", pilot, 0x90) == 1,
	}
	for i, at in ipairs(G.vector(pilot, 0xcc, 0x74, 4)) do
		if i <= p.level then p.learned[#p.learned + 1] = known(peek("s", at, 0)) end
	end
	return p
end

--[[
	What a pilot can do and has learned, and how far it is to the next level,
	as the game's window about a unit has it.
--]]
function G.pilot_lines(pilot)
	local p, out = G.pilot(pilot), {}
	out[1] = p.ability and skill_line(p.ability.id)
	for _, learned in ipairs(p.learned) do out[#out + 1] = skill_line(learned.id) end
	if p.needs > 0 then out[#out + 1] = A.text("experience", p.has, p.needs) end
	return out
end

function G.pilot_type(id)
	local def = type(id) == "string" and rawget(_G, id)
	if type(def) ~= "table" then return { name = tostring(id), lines = {} } end
	local p = { lines = {} }
	if RECRUITS[id] then p.name = A.text("recruit", A.game_text(RECRUITS[id]) or "")
	else p.name = A.game_text(def.Name) or A.clean(def.Name) end
	if type(def.Skill) == "string" and def.Skill ~= "" then
		-- the game hands over an object of its own here, with names of texts
		local ok, about = pcall(function() return GetSkillInfo(def.Skill).desc end)
		if ok then A.lines(A.game_text(about) or about, p.lines) end
	end
	if #p.lines == 0 then p.lines[1] = A.game_text("Hangar_NoAbility") end
	return p
end
