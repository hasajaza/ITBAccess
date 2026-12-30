--[[
	What is said, when, and what was said before.

	Two ways to speak:
	  answer(text)  the reaction to a key press. It cuts off whatever is
	                being said, because the player has moved on.
	  event(text)   something that happened by itself. It waits its turn, and
	                the same line is not said twice in a row.

	Everything said within one frame goes out as one message, so a new
	screen, its text and the focused entry are one line in the history.
--]]
local A = ...

-- answers: how many there were; event_at: when the last event came; news_at:
-- the same without what somebody in the game only remarks
local S = { engine = nil, answers = 0, event_at = -100, news_at = -100 }
A.speech = S

local HISTORY = 300
local SAME_AGAIN = 1.5        -- seconds in which an equal event is dropped

local waiting = {}
local history, at = {}, 0
local last_event, last_event_time = nil, -100

local NAMES = {
	Jaws = "engine_jaws", NVDA = "engine_nvda", SAPI5 = "engine_sapi", none = "engine_none",
}

function S.engine_name(engine)
	local id = NAMES[engine or ""]
	if id then return A.text(id) end
	if engine == nil or engine == "" then return A.text("engine_none") end
	return engine
end

function S.start()
	if not A.native.ready then return end
	local c = A.config
	A.native.speech_start(c.engine, c.windows_voice, c.voice_rate)
end

local function add(text, interrupt)
	text = A.clean(text)
	if text == "" then return end
	waiting[#waiting + 1] = { text = text, interrupt = interrupt }
end

function S.answer(text)
	S.answers = S.answers + 1
	add(text, true)
end

function S.event(text, remark)
	text = A.clean(text)
	local now = A.now()
	if text == last_event and now - last_event_time < SAME_AGAIN then return end
	last_event, last_event_time, S.event_at = text, now, now
	if not remark then S.news_at = now end
	add(text, false)
end

local function send(text, interrupt)
	if not A.native.ready then return end
	A.native.say(text, interrupt)
	if A.config.braille then A.native.braille(text) end
	A.log("said%s: %s", interrupt and "" or " in turn", text)
end

function S.stop()
	waiting = {}
	if A.native.ready then A.native.hush() end
end

--[[
	The newest answer makes everything before it out of date, so what was
	collected in front of it in the same frame is dropped, except when it
	belongs to the same press: answers in one frame are kept together.
--]]
function S.flush()
	if #waiting == 0 then return end
	local list = waiting
	waiting = {}
	local interrupt, parts = false, {}
	for _, item in ipairs(list) do
		interrupt = interrupt or item.interrupt
		parts[#parts + 1] = item.text
	end
	local text = #parts == 1 and parts[1] or A.join(parts)
	-- a key that is held down at the end of a list brings nothing new
	if interrupt and A.keys.again and text == history[#history] then return end
	history[#history + 1] = text
	if #history > HISTORY then table.remove(history, 1) end
	at = #history
	send(text, interrupt)
end

-- ------------------------------------------------------------- history

function S.last()
	return history[#history]
end

function S.again()
	if #history == 0 then
		send(A.text("nothing_said"), true)
		return
	end
	at = #history
	send(history[at], true)
end

function S.step(step)
	if #history == 0 then
		send(A.text("nothing_said"), true)
		return
	end
	local to = at + step
	if to < 1 then
		at = 1
		send(A.join({ A.text("first_message"), history[1] }), true)
	elseif to > #history then
		at = #history
		send(A.join({ A.text("last_message"), history[at] }), true)
	else
		at = to
		send(history[at], true)
	end
end

-- -------------------------------------------------------------- engine

--[[
	Tells the player when another screen reader has taken over, for example
	after JAWS was started later than the game, and where they are.
--]]
function S.watch_engine()
	if not A.native.ready then return end
	local engine, ready, problem = A.native.speech_state()
	if problem ~= "" and problem ~= S.problem then
		S.problem = problem
		A.log("speech problem: %s", problem)
	end
	local asked = S.asked and A.now() >= S.asked
	if engine == "" or (engine == S.engine and not asked) then return end
	local first = S.engine == nil or S.engine == "none"
	S.engine = engine
	if asked then
		-- the answer to a key: which program was chosen, and which one speaks
		S.asked = nil
		local wanted, name = A.config.engine, S.engine_name(engine)
		local missing = wanted ~= "auto" and wanted:lower() ~= engine:lower()
		S.answer(A.join({ A.settings.engine_text(), missing
			and A.text("engine_missing", A.settings.engine_label(wanted), name)
			or A.text("engine_changed", name) }))
	elseif ready and not first and not S.asked then
		S.event(A.join({ A.text("engine_changed", S.engine_name(engine)), A.screens.focus_text or "" }))
	end
end

function S.announce_engine_soon()
	S.asked = A.now() + 0.4
end
