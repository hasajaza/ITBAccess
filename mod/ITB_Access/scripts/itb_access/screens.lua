--[[
	Which screen is in front, and what changes on it.

	Every kind of screen registers a description:
	  id       its name in the code
	  order    screens with a higher number are asked first
	  find     returns a table about the screen when it is in front, else nil.
	           The field key tells one opening of the screen from the next
	  intro    lines said when it opens
	  focus    returns four values: something that identifies the focused
	           thing, what is said about it, its state (may be nil), and true
	           when the state glides, as with a slider, and is to be said
	           only once it stands still
	  text     lines of running text, watched for changes (may be missing)
	  text_waits  true: new text comes by itself here and is no answer to a
	           key, so it cuts nothing off
	  buffers  its reading lists
	  hint     id of the text with the keys, said once per session, or a
	           function that returns the id and, when it is not a fixed text,
	           the words as well
	  special_keys  the same for keys that only this kind of screen has, said
	           before the hint
	  waits    true while something else is about to come in front, which would
	           cut the opening off at once
	  menu     true: the keys for menus work here
	  left     called when another screen comes in front
	  cut_off  called before that when nobody can have heard the opening yet
	  back_button  the button of the game that leaves it, usually b
	  arrows_read  true: nothing here can have the focus, so the arrows
	           read the lines
	  tick     called in every frame once the screen has opened, for a screen
	           that finds out by itself what has changed on it
	  game_keys  returns lines about keys of the game itself, for the key list
	  names_all_keys  true: that list needs no line from the window's own hints
	  apart      (context) returns true while the player is on an entry that the
	             focus of the game does not know, so its words for the keys
	             that act on the focus belong to something else
	  key_words  ids of texts for keys that do something special here, by the
	             id of the action; false for one that has nothing to do here
	  where_am_i  returns what is said when the player comes back to a screen
	           without a focus, such as from one of the mod's own lists
	  heard_first  true, or a function (context) that returns it: the keys that
	           go on or choose something do nothing before the opening can have
	           been heard

	Where a key has to do more than press the game's own button:
	  move     (context, button, step, again) for the arrows. button is up,
	           down, left or right, step is -1 or 1, again is true while the
	           key is held down
	  choose, back, info, remove  (context) for Enter, K, I and Delete
	  x_button, y_button, start_button, select_button, next_page,
	  previous_page  (context) for the other buttons, see actions.lua

	This module then says a new screen when it has settled, a new focus when
	it moves, a new state when it changes, and nothing at all otherwise.
--]]
local A = ...

local M = { list = {}, current = nil, context = nil }
A.screens = M

local SETTLE, SETTLE_LONGEST = 0.12, 1.0
local HEARD = 4              -- seconds after which an opening counts as heard
local REACTION = 0.3         -- nobody answers what they hear sooner than this

local hinted = {}

function M.register(def)
	M.list[#M.list + 1] = def
	table.sort(M.list, function(a, b) return a.order > b.order end)
	return def
end

function M.is(id)
	return M.current ~= nil and M.current.id == id
end

local function say(text)
	if A.keys.just_pressed(1.2) then A.speech.answer(text) else A.speech.event(text) end
end

--[[
	A new screen makes what was said before the key press out of date. What
	came by itself after the press is still news and is not cut off.
--]]
local function say_opening(text)
	if A.speech.event_at > A.keys.last_press() then A.speech.event(text) else say(text) end
end

local function with_position(text, i, n)
	if A.config.positions and i and n and n > 1 then
		return text .. (A.has_stop(text, true) and " " or ", ") .. A.text("position", i, n)
	end
	return text
end
M.with_position = with_position

local function find()
	for _, def in ipairs(M.list) do
		local ok, context = A.try("screen " .. def.id, def.find)
		if ok and context then return def, context end
	end
	return nil
end

local function focus_of(def, context)
	if not def.focus then return nil end
	local ok, found = A.try("focus on " .. def.id, function() return { def.focus(context) } end)
	if ok then return found[1], found[2], found[3], found[4] end
	return nil
end

-- The words of a hint, once per session. words is nil when the hint is a
-- fixed text.
function M.take_hint(hint, words)
	if not hint or not A.config.hints or hinted[hint] then return nil end
	hinted[hint] = true
	return words or A.text(hint)
end

-- the hints that the opening has just told
local told = {}

-- What an opening said was not heard, so the next one says it again.
local function not_heard(def)
	for _, hint in ipairs(told) do hinted[hint] = nil end
	if def.cut_off then def.cut_off() end
end

--[[
	Returns true when a key comes too soon: in the first moment of a window that
	tells something new. Nobody can have heard of it yet, so the key was meant
	for what was there before, and it would close the news unheard. The screen
	reader falls silent when a key is pressed, so what had just begun is said
	again, but only once: whoever goes on pressing wants to get through.
--]]
function M.too_soon()
	local def, now = M.current, A.now()
	local rule = def and def.heard_first
	if type(rule) == "function" then rule = rule(M.context) end
	if not rule then return false end
	if M.repeated then return false end
	if not M.entered then return now - M.since <= SETTLE_LONGEST end
	if now - M.opened > REACTION then return false end
	not_heard(def)
	if M.first then M.before = { text = M.first, at = now } end
	M.repeated, M.entered, M.since = true, false, now
	return true
end

local function enter(def, context)
	M.entered, M.expect = true, nil
	A.review.reset()
	M.first = M.before and A.now() - M.before.at < 3 and M.before.text or nil
	M.before = nil
	local parts = { M.first }
	local ok, intro = true, nil
	if def.intro then ok, intro = A.try("opening " .. def.id, def.intro, context) end
	for _, line in ipairs(ok and intro or {}) do parts[#parts + 1] = line end
	M.focus_key, M.focus_text, M.focus_state = focus_of(def, context)
	if M.focus_text then parts[#parts + 1] = M.focus_text end
	M.opened, told = A.now(), {}
	for _, kind in ipairs({ "special_keys", "hint" }) do
		local hint, words = def[kind], nil
		if type(hint) == "function" then hint, words = hint(context) end
		words = M.take_hint(hint, words)
		if words then told[#told + 1], parts[#parts + 1] = hint, words end
	end
	M.lines = def.text and def.text(context) or nil
	A.review.focus_moved()
	A.log("screen: %s", def.id)
	if #parts > 0 then say_opening(A.join(parts)) end
end

--[[
	Lines that are there now and were not before. A text that keeps changing
	by itself, such as a running counter, is left out after three times. The
	next key press lets it be said again.
--]]
local restless = {}
local function new_lines(before, after)
	local had, out = {}, {}
	for _, line in ipairs(before) do had[line] = true end
	for _, line in ipairs(after) do
		if not had[line] then
			local shape = line:gsub("%d+", "#")
			local r = restless[shape]
			if not r or A.now() - r.since > 5 or r.key ~= A.pressed_at then
				r = { count = 0, since = A.now(), key = A.pressed_at }
			end
			r.count = r.count + 1
			restless[shape] = r
			if r.count <= 3 then out[#out + 1] = line end
		end
	end
	return out
end

--[[
	The game may put a window of its own over a screen that has just come,
	such as a tip on the map. What this cut off is said when the player is
	back. A player who has pressed a key since then wanted to go on.
--]]
local function leave(def, now)
	if M.entered and now - M.opened < HEARD and A.keys.last_press() < M.opened then not_heard(def) end
	if def.left then A.try("leaving " .. def.id, def.left) end
end

function M.tick()
	local def, context = find()
	local key = def and def.id .. "/" .. tostring(context.key) or nil
	local now = A.now()

	if key ~= M.key then
		if M.current then leave(M.current, now) end
		M.key, M.current, M.context = key, def, context
		M.entered, M.repeated, M.since, M.expect, M.known = false, false, now, nil, nil
		if not M.through then M.holding = nil end
		-- The menus of the game have a focus in controller mode only. When the
		-- mode comes on, the game gives it to the first entry.
		if context and context.view then A.pad.ensure_mode() end
	else
		M.context = context
	end
	if not def then return end

	if M.through then
		if M.holding() then return end
		M.holding, M.through = nil, nil
	end

	if not M.entered then
		local still = math.min(now - M.since, A.scene.still())
		if still >= SETTLE and not (def.waits and def.waits(context)) or now - M.since >= SETTLE_LONGEST then
			enter(def, context)
		end
		return
	end

	if M.holding then
		if M.holding() then return end
		M.holding = nil
	end

	if def.tick then A.try("screen " .. def.id, def.tick, context) end

	local focus, text, state, glides = focus_of(def, context)
	if M.known then
		M.known = M.known > 1 and M.known - 1 or nil
		M.focus_key, M.focus_text, M.focus_state, M.expect = focus, text, state, nil
	end
	if focus ~= M.focus_key then
		M.focus_key, M.focus_text, M.focus_state, M.expect = focus, text, state, nil
		A.review.focus_moved()
		if text then say(text) end
	elseif state ~= M.focus_state then
		M.expect = nil
		if not glides or A.scene.still() > 0.15 then
			M.focus_text, M.focus_state = text, state
			if state then say(state) end
		end
	else
		M.focus_text = text
	end

	if def.text then
		local lines = def.text(context)
		local added = new_lines(M.lines or {}, lines)
		M.lines = lines
		if #added > 0 then
			local all = table.concat(added, " ")
			if #all > 700 then added = { added[1], A.text("more_text") } end
			-- what comes after the opening of the screen must not cut that off
			if def.text_waits or M.opened > A.keys.last_press() then
				A.speech.event(A.join(added))
			else
				say_opening(A.join(added))
			end
			M.expect = nil
		end
	end

	-- a key that moved nothing: say where the focus still is
	if M.expect and (A.pad.busy() or A.mouse.busy() or A.walk.busy()) then
		M.expect = math.max(M.expect, now + 0.25)
	elseif M.expect and now >= M.expect then
		M.expect = nil
		if A.speech.answers == M.answers then
			local again = not M.keys_wanted and M.focus_text or def.where_am_i and def.where_am_i(context)
			if again then A.speech.answer(again) end
		end
	end
end

--[[
	Several presses in a row can be one step for the player, such as going to
	the next page and there to the first line. Nothing is said while busy
	returns true, and then only where it ended. With through the silence goes
	on when a step leads through other pages.
--]]
function M.hold(busy, through)
	M.holding, M.through = busy, through
end

-- What the player has just done, to be said before the screen that comes next.
function M.say_first(text)
	M.before = { text = text, at = A.now() }
end

-- Called after a key whose own answer tells already what has changed.
function M.told()
	M.known = 3                          -- frames, until the change is drawn
end

--[[
	Called after a key that should move the focus or change something. When
	nothing at all was said until then, the focus is said again. With keys
	where_am_i answers in its place, which tells what can be pressed.
--]]
function M.expect_answer(seconds, keys)
	M.expect, M.answers, M.keys_wanted = A.now() + (seconds or 0.3), A.speech.answers, keys
end

-- After one of the mod's own lists has closed: say where the player is.
function M.say_again_soon()
	M.expect_answer(0.4)
end

-- F2: the whole screen in one go.
function M.read_all()
	local def, context = M.current, M.context
	if not def then
		-- the opening before the hangar has nothing but somebody who speaks
		local lines = A.talk.now()
		A.speech.answer(#lines > 0 and A.join(lines) or A.text("nothing_here"))
		return
	end
	local parts = {}
	if def.read then
		parts = def.read(context)
	else
		if def.intro then for _, line in ipairs(def.intro(context)) do parts[#parts + 1] = line end end
		if M.focus_text then parts[#parts + 1] = M.focus_text end
	end
	parts[#parts + 1] = A.tips and A.tips.standing()
	-- what somebody is saying stands there too
	for i, line in ipairs(A.talk.now()) do table.insert(parts, math.min(#parts, i) + 1, line) end
	if #parts == 0 then parts[1] = A.text("nothing_here") end
	A.speech.answer(A.join(parts))
end
