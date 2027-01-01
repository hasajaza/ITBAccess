--[[
	A question of the game with several answers, such as whether to play the
	Combat Simulation first.

	With a controller each answer has a button of its own and there is no
	focus. The button for "back" is one of them, so the key for it must not
	press it: here every answer is an entry of a list, and Enter gives the
	answer that the player has just heard.
--]]
local A = ...

local BUTTONS = { "x", "y", "b", "a" }
local CLOSED = 1             -- state of an answer that cannot be given

--[[
	The game leaves room for the picture of the button with a text of blanks
	and writes the answer behind it. Everything before the first of them is
	the question.
--]]
local function read(view)
	local question, answers, next_one = {}, {}, false
	for _, t in ipairs(view.texts) do
		local text = A.clean(t.s)
		if text == "" then
			next_one = true
		elseif next_one then
			answers[#answers + 1], next_one = text, false
		elseif #answers == 0 then
			A.lines(t.s, question)
		else
			answers[#answers] = answers[#answers] .. " " .. text
		end
	end
	return question, answers
end

local function entries(context)
	local _, answers = read(context.view)
	local states = A.game.vector(context.view.object, 0x34, 0x34, #BUTTONS)
	local out = {}
	for i, text in ipairs(answers) do
		local closed = states[i] and A.game.peek("d", states[i], 0) == CLOSED
		out[i] = {
			id = "answer" .. i, text = closed and A.phrase(text) .. ", " .. A.text("unavailable") or text,
			choose = function()
				A.pad.press(BUTTONS[i])
				A.screens.expect_answer(1)
			end,
		}
	end
	return out
end

local function no_way_back()
	A.speech.answer(A.text("no_way_back"))
end

for _, class in ipairs({ "ChoiceBox", "ChoiceEvent" }) do
	A.window.list {
		id = "choice_" .. class,
		class = class,
		hint = "hint_choice",
		entries = entries,
		title = function(context) return read(context.view)[1] or A.text("window") end,
		intro = function(context)
			local question = read(context.view)
			return question
		end,
		text = function(context)
			local question = read(context.view)
			table.remove(question, 1)
			return question
		end,
		extra = function(context)
			return { { key = "screen", label = A.text("buffer_screen"), lines = (read(context.view)) } }
		end,
		key_words = { back = false, info = false },
		back = no_way_back,
		x_button = no_way_back,
		y_button = no_way_back,
	}
end
