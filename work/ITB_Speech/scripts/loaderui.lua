-- ITB Access - the mod loader's own windows (2.11.41)
--
--     "now I want you to fix the mod content screen"
--
-- Mod Content, and everything it opens, is built by the mod loader's
-- own Lua UI layer rather than by the game. The game's button registry
-- has never heard of any of it - every probe on one of these screens
-- says "114 buttons, 0 drawn now" - and 1.36.0 found that a synthetic
-- click on the Mod Content button did not reach the loader either. So
-- ITBModContent stopped clicking and offered its own list of the eight
-- entry functions instead, which gets you INTO a window and then says:
--
--     "Its own buttons cannot be reached by keyboard yet."
--
-- That sentence is what this module removes.
--
-- THE WINDOWS ARE A LUA TREE, AND IT IS WALKABLE. The loader keeps one
-- root (modui/root.lua):
--
--     local uiRoot = nil
--     function sdlext.getUiRoot()
--         return uiRoot
--     end
--
-- and every widget under it is a plain Lua object with the fields this
-- needs (ui/widgets/base.lua):
--
--     self.children = {}        self.visible = true
--     self.screenx, self.screeny, self.w, self.h
--     self.decorations          self.disabled = false
--
-- A widget is pressable when it has an onclicked, and Ui:clicked is the
-- loader's own entry point for a press:
--
--     function Ui:clicked(button)
--         if self.onclicked ~= nil then
--             local ret = self:onclicked(button)
--
-- so calling it is not a synthetic anything - it is the same call the
-- loader makes when the mouse goes down on that widget. Words come off
-- the decorations, which carry their text in the open (DecoText:new
-- sets self.text), and a checkbox carries self.checked beside it.
--
-- WHEN THIS MODULE OWNS THE KEYS. sdlext.dialogVisible() is the
-- loader's own answer, and it is exact:
--
--     function sdlext.dialogVisible()
--         return #dialogStack > 0
--
-- Mod Content is one of those dialogs - modui/modcontent.lua builds it
-- with sdlext.showDialog - and so is every window it opens. Escape is
-- left alone, because the loader closes its own dialogs with it.

ITBLoaderUi = ITBLoaderUi or {}
local L = ITBLoaderUi

L.active = false
L.focus = 0

local function say(t, interrupt)
	if ITBSpeech and ITBSpeech.say then ITBSpeech.say(t, interrupt) end
end

local function sayf(f, ...)
	if ITBSpeech and ITBSpeech.sayf then ITBSpeech.sayf(f, ...) end
end

--[[
	The words a widget carries.

	A decoration's text first - that is where a button's caption lives -
	then the widget's own, then one sweep of its children, because the
	loader builds rows whose label is a child of the pressable part.
--]]
local function ownText(w)
	local out = nil
	pcall(function()
		for _, d in ipairs(w.decorations or {}) do
			local t = rawget(d, "text")
			if type(t) == "string" and t ~= "" and out == nil then out = t end
		end
	end)
	if out == nil then
		pcall(function()
			local t = rawget(w, "text")
			if type(t) == "string" and t ~= "" then out = t end
		end)
	end
	return out
end

local function labelOf(w, depth)
	local out = ownText(w)
	if out ~= nil then return out end
	if (depth or 0) > 3 then return nil end
	local found = nil
	pcall(function()
		for _, c in ipairs(w.children or {}) do
			if found == nil and c.visible ~= false then
				found = labelOf(c, (depth or 0) + 1)
			end
		end
	end)
	return found
end
ITBLoaderUi.labelOf = labelOf

local function pressable(w)
	local ok = false
	pcall(function() ok = type(w.onclicked) == "function" end)
	return ok
end

--[[
	Every pressable widget under one subtree, in the order the loader
	laid them out - top to bottom, then left to right, which is the
	order a sighted player reads them in.
--]]
--[[
	2.11.43: THE BACKDROP IS NOT A CONTROL, IT IS THE WAY OUT.

	Every loader window opened with the first stop reading as the
	window's own name, and Enter on it shut the window. His 08:57 log:

	    08:57:26  window under root child 2 holds 9 pressable widget(s):
	              Mod Content@(0,0) | Configure Mods@(396,132) | ...
	    08:57:45  the loader's window closed

	and again at 08:58:28 / 08:58:40. He was pressing Enter on what
	sounded like the window's first entry.

	modui/dialog_helper.lua builds that widget:

	    local function buildBackgroundPane()
	        local pane = Ui():width(1):height(1)
	        pane.dismissible = true
	        pane.onclicked = function(self, button)
	            if self.dismissible then popDialog() end

	It is the full-screen backdrop behind the dialog, it is pressable
	only so that a click outside the window dismisses it, and it has no
	words of its own - labelOf walked into it and came back with the
	first text inside, which is the window's title. So it was wearing
	the window's name while doing the opposite of opening it.

	dismissible is the field it carries and nothing else does, so it is
	taken out of the stop list and its label is kept as the TITLE: he
	now hears which window he is in, and Escape - which the loader
	already handles on this same pane - is the way out.
--]]
local function isBackdrop(w)
	local has = false
	pcall(function() has = (rawget(w, "dismissible") ~= nil) end)
	return has
end

local function collect(w, out, depth, info)
	if w == nil or (depth or 0) > 24 then return end
	local vis = true
	pcall(function() vis = (w.visible ~= false) end)
	if not vis then return end

	if isBackdrop(w) then
		if info ~= nil and info.title == nil then info.title = labelOf(w) end
		pcall(function()
			for _, c in ipairs(w.children or {}) do
				collect(c, out, (depth or 0) + 1, info)
			end
		end)
		return
	end

	if pressable(w) then
		local e = { w = w }
		pcall(function()
			e.x = tonumber(w.screenx) or 0
			e.y = tonumber(w.screeny) or 0
			e.disabled = (w.disabled == true)
			e.checked = rawget(w, "checked")
		end)
		--[[
			2.11.42: and what a dropdown is set to.

			UiDropDown keeps self.choice as the index and self.strings
			as the words (ui/widgets/dropdown.lua), so "Sort by" can
			be read as "Sort by, Name" rather than as a bare label
			with no answer in it.
		--]]
		pcall(function()
			local n = tonumber(rawget(w, "choice"))
			local strings = rawget(w, "strings")
			if n ~= nil and type(strings) == "table"
				and type(strings[n]) == "string" then
				e.choice = strings[n]
			end
		end)

		e.name = labelOf(w)

		--[[
			2.11.44: the nameless box beside a mod group.

			    "what is this mod: unnamed control, not ticked"

			His 08:57 log had it sitting in Mod Configuration with no
			words at all:

			    ITB Access Speech@(268,132) | nil@(268,178) |
			    Mod Loader Extensions@(314,178)

			and it is not a mod. mod_configuration.lua:

			    -- Add a collapse button for nested mods.
			    -- This is just a checkbox, but skinned differently.
			    local collapse = UiCheckbox()
			        :widthpx(41):heightpx(41)
			    collapse.dropdownHolder = nestedEntriesHolder
			    collapse.owner = entryBoxHolder

			It is the arrow that opens a group, 41 wide and drawn just
			left of the group's name - 268 against 314 on the same row.
			It has no caption because it is a picture, so it is named
			after the group it belongs to, through the owner the loader
			hands it.

			And "not ticked" was the wrong word for it twice over:
			DecoCheckbox:new(checked, unchecked, ...) is given
			(dropdownOpenRight, dropdownClosed), so ticked means the
			group is OPEN. It says expanded or collapsed instead.
		--]]
		pcall(function()
			if rawget(w, "dropdownHolder") ~= nil then
				e.collapse = true
				if e.name == nil then
					local o = rawget(w, "owner")
					if o ~= nil then e.name = labelOf(o) end
				end
			end
		end)

		out[#out + 1] = e
	end

	pcall(function()
		for _, c in ipairs(w.children or {}) do
			collect(c, out, (depth or 0) + 1, info)
		end
	end)
end

--[[
	The topmost window's widgets.

	2.11.42: THE FIRST CHILD, NOT THE LAST.

	    "now work on the screen to enable me to check and uncheck mods"

	His 08:43 log, with the Mod Configuration dialog open on screen:

	    ITB ModContent: pressed the loader's own Mod Content button
	    ITB LoaderUi: window under root child 6 holds 1 pressable
	      widget(s): Mod Content@(0,535)

	One widget, and it was the MAIN MENU's Mod Content button sitting
	behind the dialog - so the only thing Enter could do on that screen
	was press it again and close the window, which is what the next two
	lines show happening.

	2.11.41 took the last top-level child holding anything, on the
	reasoning that a stack grows upwards. The loader stacks the other
	way round. pushDialog does

	    ui:addTo(root):bringToTop()

	and bringToTop ends with

	    table.insert(list, 1, self)

	so the dialog goes to index ONE, and handleMouseEvent walks the
	children in order and stops at the first that takes the click.
	Index 1 is the front. The main menu was simply the last thing left
	in the list.
--]]
function ITBLoaderUi.items()
	local root = nil
	pcall(function() root = sdlext.getUiRoot() end)
	if root == nil then return {} end

	local best, from, title = {}, nil, nil
	local counts = {}
	pcall(function()
		for i, child in ipairs(root.children or {}) do
			local out, info = {}, {}
			collect(child, out, 0, info)
			counts[#counts + 1] = string.format("%d:%d", i, #out)
			if #out > 0 and from == nil then
				best, from, title = out, i, info.title
			end
		end
	end)
	L.childCounts = table.concat(counts, " ")
	L.title = title

	table.sort(best, function(a, b)
		if (a.y or 0) ~= (b.y or 0) then return (a.y or 0) < (b.y or 0) end
		return (a.x or 0) < (b.x or 0)
	end)

	L.fromChild = from
	return best
end

--[[
	2.11.42: a mod row has THREE states, not two.

	mod_configuration.lua gives a parent entry a mixed one when some of
	its children are on and some are off:

	    elseif count == -#nestedEntriesHolder.children then
	        self.checked = false
	    else
	        self.checked = "mixed"

	which is the dash he can see in the Mod Loader Extensions box,
	against the empty square and the tick. Saying "not ticked" for it
	would be wrong in both directions.
--]]
--[[
	The words for one control, without the "4 of 9" in front, so that
	activate can say the state a press left behind in exactly the
	wording move would have used for it. 2.11.43 had its own copy of
	the tick wording and so went on calling an opened group "ticked".
--]]
local function wordsFor(e)
	local label = e.name or "unnamed control"
	if e.collapse == true then
		if e.name ~= nil then label = label .. ", show the mods inside" end
		if e.checked == true then label = label .. ", expanded"
		else label = label .. ", collapsed" end
	elseif e.checked == true then label = label .. ", ticked"
	elseif e.checked == false then label = label .. ", not ticked"
	elseif e.checked == "mixed" then label = label .. ", partly ticked" end
	if e.choice ~= nil then label = label .. ", " .. e.choice end
	if e.disabled then label = label .. ", unavailable" end
	return label
end

local function nameFor(e, i, n)
	return string.format("%d of %d. %s", i, n, wordsFor(e))
end

function ITBLoaderUi.move(step)
	local list = ITBLoaderUi.items()
	if #list == 0 then
		say("This window has nothing the keyboard can reach. "
			.. "Shift F8 reads it, Escape closes it.", false)
		return
	end
	L.focus = L.focus + step
	if L.focus > #list then L.focus = 1 end
	if L.focus < 1 then L.focus = #list end
	say(nameFor(list[L.focus], L.focus, #list))
end

--[[
	Press it, the loader's own way.

	Ui:clicked is what the loader calls on a real press, so this is the
	press - not a click aimed at a rectangle and hoped for. The list is
	rebuilt afterwards because most of these buttons replace the window
	they are in.
--]]
function ITBLoaderUi.activate()
	local list = ITBLoaderUi.items()
	local e = list[L.focus]
	if e == nil then return ITBLoaderUi.move(1) end

	if e.disabled then
		sayf("%s is unavailable", e.name or "That")
		return
	end

	LOGF("ITB LoaderUi: pressing %s", tostring(e.name))
	local ok, err = pcall(function() return e.w:clicked(1) end)
	if not ok then
		LOGF("ITB LoaderUi: %s would not take the press: %s",
			tostring(e.name), tostring(err))
		say("The loader refused that one.", false)
		return
	end

	--[[
		A tick answers at once and says its new state; anything else
		has probably replaced the window, so the first stop of
		whatever is now in front is read.
	--]]
	local nowChecked = nil
	pcall(function() nowChecked = rawget(e.w, "checked") end)
	if nowChecked ~= nil then
		e.checked = nowChecked
		e.disabled = false      -- it was pressed, so it is not
		say(wordsFor(e))
		return
	end

	L.seq = (L.seq or 0) + 1
	local mine = L.seq
	modApi:scheduleHook(500, function()
		pcall(function()
			if not L.active or L.seq ~= mine then return end
			L.focus = 0
			ITBLoaderUi.move(1)
		end)
	end)
end

--[[
	What is on screen, written down once per window, so a window the
	keyboard cannot reach says which widgets it DOES have rather than
	leaving the next session to guess.
--]]
local lastCount, lastFrom = nil, nil
local function logWindow()
	local list = ITBLoaderUi.items()
	local bits = {}
	for i, e in ipairs(list) do
		if i <= 40 then
			bits[#bits + 1] = string.format("%s@(%d,%d)%s",
				tostring(e.name), e.x or 0, e.y or 0,
				e.disabled and " disabled" or "")
		end
	end
	LOGF("ITB LoaderUi: window %q under root child %s holds %d pressable "
		.. "widget(s): %s", tostring(L.title), tostring(L.fromChild), #list,
		(#bits > 0) and table.concat(bits, " | ") or "none")
	-- Every top-level child and its count, so a window picked out of
	-- the wrong one cannot hide again.
	LOGF("ITB LoaderUi: root children by pressable count - %s",
		tostring(L.childCounts))
end

function ITBLoaderUi.isOpen()
	local ok, v = pcall(function() return sdlext.dialogVisible() == true end)
	return ok and v == true
end

--[[
	2.12.6: THE KEYS, SO THE GATE IN init.lua CAN HAND THEM OVER.

	    "I got a message create a new profile, I pressed enter nothing
	     happened, I used ocr I found this message that I need to click
	     it before creating the profile"

	His 17:26 log, the very first launch of a fresh install:

	    17:26:04  window "New Mode - Debug Mode" ... holds 2 pressable
	              widget(s): OK@(109,295) | GOT IT, DON'T TELL ME
	              AGAIN@(254,295)
	    17:26:04  window "News" ... holds 2 pressable widget(s)
	    17:26:04  window [Profile_Title] shown
	    17:26:04  burst: Select profile | Create New Profile
	    17:26:21  Create new profile click ... -> window still open
	    17:26:4x  Create new profile click ... -> window still open
	    17:26:5x  Create new profile click ... -> window still open

	This module SAW both of the loader's first-run dialogs and wrote them
	down. What it could not do was receive a key. Enter went to
	profiles.lua instead, which clicked Create New Profile four times
	against a modal that was covering it.

	The cause is hook order, not this module. sdlext runs pre-key-down
	hooks in the order they were registered, and load() requires
	loaderui at init.lua:1698, after thirty of the thirty-one modules
	that take keys - so every one of them got first refusal on a key
	meant for a dialog sitting on top of them all.

	Editing thirty modules to stand down would be thirty chances to miss
	one. Instead the handling moves out here, where a single gate
	registered at the very top of load() can call it before any module
	exists. See "THE LOADER'S OWN DIALOG COMES FIRST" in init.lua.
--]]
function ITBLoaderUi.handleKey(keycode)
	if not L.active then return false end

	if keycode == SDLKeycodes.ARROW_UP or keycode == SDLKeycodes.ARROW_LEFT then
		pcall(ITBLoaderUi.move, -1)   return true
	elseif keycode == SDLKeycodes.ARROW_DOWN or keycode == SDLKeycodes.ARROW_RIGHT then
		pcall(ITBLoaderUi.move, 1)    return true
	elseif keycode == SDLKeycodes.HOME then
		L.focus = 0
		pcall(ITBLoaderUi.move, 1)    return true
	elseif keycode == SDLKeycodes.END then
		L.focus = 0
		pcall(ITBLoaderUi.move, -1)   return true
	elseif keycode == SDLKeycodes.RETURN or keycode == SDLKeycodes.RETURN2 then
		pcall(ITBLoaderUi.activate)   return true
	end
	-- Escape closes the loader's dialogs itself; it is not taken.
	return false
end

function ITBLoaderUi.install()
	modApi.events.onFrameDrawStart:subscribe(function()
		pcall(function()
			local open = ITBLoaderUi.isOpen()
			if open ~= L.active then
				L.active = open
				L.focus = 0
				lastCount, lastFrom = nil, nil
				if open then
					pcall(logWindow)

					--[[
						2.12.6: and nothing talks over it.

						His 17:26 log has the profile screen opening
						BEHIND the loader's first-run dialogs, in the
						same second:

						    17:26:04  window "New Mode - Debug Mode" ...
						    17:26:04  window "News" ...
						    17:26:04  window [Profile_Title] shown
						    17:26:04  burst: Select profile | Create
						              New Profile

						So this announcement was made and then buried
						under the panel of a screen he could not reach.
						The automatic reader is quieted while the
						dialog comes up, the way the squad and
						achievement hovers do it - see
						ITBScreenText.hush.
					--]]
					if ITBScreenText and ITBScreenText.hush then
						ITBScreenText.hush(2.5)
					end

					local list = ITBLoaderUi.items()
					--[[
						2.11.43: the window's own title, taken off the
						backdrop that used to stand in the list as a
						control. "Mod loader window" told him nothing
						about which of the eight he had opened.
					--]]
					sayf("%s. %d control%s. Arrows move, Enter presses, "
						.. "Escape closes.", L.title or "Mod loader window",
						#list, (#list == 1) and "" or "s")
				else
					LOG("ITB LoaderUi: the loader's window closed")
				end
				return
			end

			--[[
				The window can change under us without closing - most
				of these buttons swap the dialog's contents - so the
				count is watched and the log keeps up.
			--]]
			if not open then return end
			local list = ITBLoaderUi.items()
			if #list ~= lastCount or L.fromChild ~= lastFrom then
				lastCount, lastFrom = #list, L.fromChild
				pcall(logWindow)
			end
		end)
	end)

	sdlext.addPreKeyDownHook(ITBLoaderUi.handleKey)

	LOG("ITB LoaderUi: installed")
end

-- 2.17.0: what screenbuffers.lua reviews on this screen.
ITBLoaderUi.review = {
	items = function() return ITBLoaderUi.items() end, words = wordsFor,
}
