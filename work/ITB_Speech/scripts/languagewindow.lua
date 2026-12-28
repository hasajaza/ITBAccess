-- ITB Access - the language window (2.13.28)
--
--[[
	    "in the options language screen is not read"

	His 15:42 log, exactly:

	    15:42:39  window [Language_Title] shown
	    15:42:39  new text burst of 18 strings: Language | English |
	              简体中文 | 繁體中文 | Français | Deutsch | Italiano |
	              Polski | Português (Brasil) | Русский | ...
	    15:42:39  ITB Options: Select language clicked, shown as nil -> nil

	So the window opened, the mod saw every word in it, and had no module
	to do anything with them. Worse, the options reader stayed active
	underneath: this window is drawn over Options, Options_Title is still
	up, and the arrows went on walking the options list behind a modal
	nobody could see.

	THE ROWS ARE READ FROM THE GAME. screentext records the order the game
	drew each string, so the list comes out in the game's own order, with
	no table of languages here to go stale.

	THE POSITIONS ARE MEASURED, BECAUSE THE GAME WILL NOT GIVE THEM UP.
	2.13.28 could not press a row at all. His Shift+F10 probe says why -
	the game keeps one Button per language and moves it, so the registry
	reports eleven of the seventeen at the same place:

	    English   rect=(668,218) 200x40      Korean    rect=(668,594) 200x40
	    French    rect=(668,312) 200x40      Swedish   rect=(668,594) 200x40
	    German    rect=(668,359) 200x40      Thai      rect=(668,594) 200x40
	    ...                                  Turkish   rect=(668,594) 200x40

	one column at x 668, while the window on screen is three columns wide.
	Those rects are the pause menu's own language list (Boxes
	["escape_language_box"] is 350 wide), not this window, and following
	them would put every click but a few on the same wrong row.

	So this one is measured, from the screenshot he sent, and measured
	properly: the button borders were found by colour rather than by eye.
	On his 1920 x 1080 shot at 125 per cent the three columns are centred
	at x 660, 960 and 1260 and the six rows at y 359, 434, 509, 584, 659
	and 735, each button 271 by 61. In the mod's own measurement space
	that is

	    columns   600, 960, 1320        360 apart
	    rows      323 + 90 per row      six to a column
	    button    325 by 73             a generous target either way

	and the window is centred: its middle works out to render (767.6,
	432.5) on a screen whose centre is (768, 432.5). So the ordinary
	centre anchor carries it to any resolution.

	The order the game draws them in is the order they appear going DOWN
	each column and then across - English, Chinese, Chinese, French,
	German, Italian, then Polish at the top of column two - which his
	screenshot confirms row by row. So the index of a row in the drawn
	list is all that is needed to place it.
--]]

ITBLanguage = {
	active    = false,
	wasActive = false,
	focus     = 0,
}

local L = ITBLanguage

--[[
	Every language the game has a string for (text.lua 1115-1131). This is
	not a list of positions and not an order: it is only how a drawn string
	is recognised as a language row rather than as the window's title or
	something behind it.
--]]
local IDS = {
	Language_English = true,
	Language_Chinese_Simplified = true,
	Language_Chinese_Traditional = true,
	Language_French = true,
	Language_German = true,
	Language_Italian = true,
	Language_Polish = true,
	Language_Portuguese_Brazil = true,
	Language_Russian = true,
	Language_Spanish = true,
	Language_Spanish_LatAm = true,
	Language_Japanese = true,
	Language_Korean = true,
	Language_Swedish = true,
	Language_Thai = true,
	Language_Turkish = true,
	Language_Arabic = true,
}

--[[
	The grid, in the mod's measurement space. See the note above for where
	every number came from and how it was taken.
--]]
local COLUMN_X   = { 600, 960, 1320 }
local FIRST_ROW_Y = 323
local ROW_STEP    = 90
local PER_COLUMN  = 6
local CLOSE       = { sx = 1330, sy = 876 }

--[[
	2.13.31: IN ARABIC THE GRID IS MIRRORED.

	His 16:36 log, with the game already in Arabic:

	    16:36:35  ITB Language: English clicked at render (528,288)
	    16:36:38  new text burst: 설정 | 게임플레이 | 비디오 ...

	He asked for English and got KOREAN. The two are not neighbours in
	any list - English is the first row the game draws and 한국어 is the
	thirteenth - but they ARE the same row of different columns: first
	row of column one and first row of column three. So in a
	right-to-left interface the game fills its columns from the right,
	and the mod clicked the leftmost column expecting the first entry.

	The other three presses in that session all worked, and all three
	were made while the interface was left to right: French from French,
	Arabic from French, English from Korean. Only the one made from
	Arabic missed, and it missed by exactly a mirrored column.

	Arabic is the one right-to-left language the game has, and it is
	recognised from the text the game is drawing rather than from a
	language number: the Mod Loader's own Languages table stops at the
	original ten and answers "English" for Arabic
	(modapi/localization.lua:4-15), while Settings.language is a raw
	index whose newer values are not written down anywhere. The window's
	own title is drawn in the current language - "Language", "언어",
	"اللغة" - and Arabic letters are U+0600 to U+06FF, which in UTF-8
	begin with a byte from 0xD8 to 0xDB. That is a property of the
	script, not of a build.
--]]
local function arabicText(s)
	if type(s) ~= "string" then return false end
	for i = 1, #s do
		local b = s:byte(i)
		if b >= 0xD8 and b <= 0xDB then return true end
	end
	return false
end
ITBLanguage.arabicTextForTest = arabicText

local function mirrored()
	if ITBScreenText == nil or ITBScreenText.textFor == nil then return false end
	local ok, title = pcall(ITBScreenText.textFor, "Language_Title")
	return ok and arabicText(title)
end
ITBLanguage.mirroredForTest = mirrored

local function placeOf(index, rightToLeft)
	local col = math.floor((index - 1) / PER_COLUMN) + 1
	local row = ((index - 1) % PER_COLUMN) + 1
	if rightToLeft then col = #COLUMN_X + 1 - col end
	local x = COLUMN_X[col]
	if x == nil then return nil end
	return x, FIRST_ROW_Y + ROW_STEP * (row - 1)
end
ITBLanguage.placeForTest = placeOf

local function visible()
	return ITBScreenText ~= nil and ITBScreenText.visible("Language_Title")
end

--[[ The rows on screen now, in the order the game drew them. --]]
local function rows()
	local out = {}
	if ITBScreenText == nil then return out end
	for _, e in pairs(ITBScreenText.prev or {}) do
		if type(e.id) == "string" and IDS[e.id]
			and type(e.text) == "string" and e.text ~= "" then
			out[#out + 1] = { id = e.id, text = e.text,
			                  order = e.order or 0 }
		end
	end
	table.sort(out, function(a, b) return a.order < b.order end)
	local rtl = mirrored()
	for i, r in ipairs(out) do
		r.sx, r.sy = placeOf(i, rtl)
		r.rtl = rtl
	end
	out[#out + 1] = { id = "Language_Close", text = "Close",
	                  order = math.huge, sx = CLOSE.sx, sy = CLOSE.sy }
	return out
end
ITBLanguage.rowsForTest = rows

local function announce()
	local list = rows()
	if #list == 0 then
		ITBSpeech.say("Language. The list could not be read. "
			.. "F8 reads the screen.", false)
		LOG("ITB Language: the window is up but no language row was drawn")
		return
	end
	LOGF("ITB Language: %d row(s) in the order the game drew them, %s, "
		.. "with the places they were measured at: %s", #list - 1,
		mirrored() and "the columns MIRRORED because the interface is "
			.. "right to left" or "left to right",
		table.concat((function()
			local n = {}
			for i, r in ipairs(list) do
				n[#n + 1] = string.format("%s (%d,%d)", r.text,
					r.sx or -1, r.sy or -1)
			end
			return n
		end)(), " | "))
	ITBSpeech.sayf("Language. %d choices in three columns. Up and down "
		.. "read them, left and right move a column, Enter chooses. "
		.. "Escape closes this window.", #list - 1)
end

ITBLanguage.announceForTest = announce

local function focusItem()
	local list = rows()
	if #list == 0 then return end
	if L.focus < 1 then L.focus = #list end
	if L.focus > #list then L.focus = 1 end
	local r = list[L.focus]
	if r.id == "Language_Close" then
		ITBSpeech.say("Close, leave the language window")
	else
		ITBSpeech.sayf("%s, %d of %d", r.text, L.focus, #list - 1)
	end

	--[[ The hover is what makes the game light the row, which is the only
	     confirmation available that the aim is on it. This window is
	     centred, so the ordinary conversion carries it. --]]
	local x, y = ITBSpeech.shotPoint(r.sx, r.sy)
	if ITBScreenText then ITBScreenText.forceUntil = os.clock() + 1.0 end
	ITBSpeech.hover(math.floor(x + 0.5), math.floor(y + 0.5))
end

function ITBLanguage.move(step)
	local list = rows()
	if #list == 0 then
		ITBSpeech.say("Nothing to move through here", false)
		return
	end
	L.focus = L.focus + step
	focusItem()
end

--[[
	2.13.28: this says what it cannot do, rather than clicking somewhere.

	The rule this mod is held to is that the game decides and the mod
	reports. A press here would be the mod inventing a position for a row
	the game declares nothing about, which is how the display-scaling
	faults were made in the first place.
--]]
--[[
	2.13.29: and now it presses the row.

	The game relabels its whole interface the moment a language is
	chosen, so the check afterwards is whether this window went away
	rather than whether any particular string appeared.
--]]
function ITBLanguage.activate()
	local list = rows()
	local it = list[L.focus]
	if it == nil then
		ITBSpeech.say("Nothing is selected here", false)
		return
	end

	local x, y = ITBSpeech.shotPoint(it.sx, it.sy)
	local point = { x = math.floor(x + 0.5), y = math.floor(y + 0.5) }

	if it.id == "Language_Close" then
		ITBSpeech.say("Close")
	else
		ITBSpeech.sayf("Choosing %s", it.text)
	end
	LOGF("ITB Language: %s clicked at render (%d,%d) of %dx%d, from the "
		.. "measured (%d,%d)", tostring(it.text), point.x, point.y,
		ScreenSizeX(), ScreenSizeY(), it.sx, it.sy)
	ITBSpeech.click(point.x, point.y)

	--[[
		2.13.31: THE CHECK WAITS, AND IT CHECKS THE RIGHT THING.

		His 16:36 press reported "the window is still open" 1.2 seconds
		after the click, and the window closed at 2.5 - choosing a
		language makes the game reload its whole interface, which takes
		longer than any button press. So this waits the way the main
		menu's own check does.

		It also reads Settings.language before and after. That number is
		a raw index whose newer values are written down nowhere, so the
		mod cannot say WHICH language it now is - but it can say whether
		the setting moved at all, which is the difference between a
		press that did nothing and one that did something.
	--]]
	local before = nil
	pcall(function() before = Settings and Settings.language end)

	local function settled(step)
		local still = visible()
		local now = nil
		pcall(function() now = Settings and Settings.language end)
		LOGF("ITB Language: after %s the window is %s, the language "
			.. "setting is %s (was %s)%s", tostring(it.text),
			still and "still open" or "closed", tostring(now),
			tostring(before), it.rtl and ", columns mirrored" or "")

		if still and step >= 2 then
			if it.id == "Language_Close" then
				ITBSpeech.say("The window is still open. Escape closes it.",
					false)
			else
				ITBSpeech.sayf("%s did not take. Escape closes this window.",
					tostring(it.text))
			end
		elseif not still and it.id ~= "Language_Close"
			and now ~= nil and before ~= nil and now == before then
			ITBSpeech.say("The window closed and the language did not "
				.. "change.", false)
		end
		return still
	end

	modApi:scheduleHook(1200, function()
		pcall(function()
			if settled(1) then
				modApi:scheduleHook(3000, function()
					pcall(settled, 2)
				end)
			end
		end)
	end)
end

--[[ The probe can ask this screen too: seventeen rows and a Close, all
     measured, none of them anything the game will name. --]]
if ITBAim ~= nil and ITBAim.register then
	ITBAim.register("the language window", function() return rows() end,
		"centre", { active = function() return ITBLanguage.active end })
end

function ITBLanguage.install()
	modApi.events.onFrameDrawStart:subscribe(function()
		pcall(function()
			L.active = visible()
			if L.active and not L.wasActive then
				L.focus = 0
				modApi:scheduleHook(600, function()
					if L.active then pcall(announce) end
				end)
			end
			L.wasActive = L.active
		end)
	end)

	--[[
		The arrows and Enter, and nothing else. Escape belongs to the
		game, which closes this window itself - the same rule the Yes/No
		dialog is held to.
	--]]
	--[[
		2.13.30: ARROW_UP, not UP.

		    "in options, select language I clicked on it, but pressing up
		     and down is giving me the main menu options new game,
		     continue..."

		The Mod Loader's keycode table (sdlext/keycode_lookup.lua:183)
		names these ARROW_UP and ARROW_DOWN and has no UP or DOWN at
		all. 2.13.28 compared the key against nil, so the hook never
		took it, the key fell through to the main menu's hook - which is
		registered after this one - and the main menu read out its own
		rows over a window it was not even on.

		Every other screen in this mod had it right; this was the one
		that invented the name. keyname_test now checks all 48 modules
		against the loader's own table so no name can be invented again.

		Left and right move a whole column, because this window is a
		three by six grid rather than a list.
	--]]
	sdlext.addPreKeyDownHook(function(keycode)
		if not L.active then return false end
		if keycode == SDLKeycodes.ARROW_UP then
			pcall(ITBLanguage.move, -1)                return true
		elseif keycode == SDLKeycodes.ARROW_DOWN then
			pcall(ITBLanguage.move, 1)                 return true
		elseif keycode == SDLKeycodes.ARROW_LEFT then
			pcall(ITBLanguage.move, -PER_COLUMN)       return true
		elseif keycode == SDLKeycodes.ARROW_RIGHT then
			pcall(ITBLanguage.move, PER_COLUMN)        return true
		elseif keycode == SDLKeycodes.HOME then
			L.focus = 0
			pcall(ITBLanguage.move, 1)                 return true
		elseif keycode == SDLKeycodes.END then
			L.focus = 0
			pcall(ITBLanguage.move, -1)                return true
		elseif keycode == SDLKeycodes.RETURN
			or keycode == SDLKeycodes.RETURN2 then
			pcall(ITBLanguage.activate)                return true
		end
		return false
	end)

	LOG("ITB Language: installed")
end

-- 2.17.0: what screenbuffers.lua reviews on this screen.
ITBLanguage.review = { items = rows, words = function(it) return it.text end }

return ITBLanguage
