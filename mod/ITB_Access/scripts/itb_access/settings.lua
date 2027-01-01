--[[
	The mod's settings as a spoken list, opened with F5. Every change counts
	at once and is saved at once.
--]]
local A = ...
local K = A.keys

local S = {}
A.settings = S

local ENGINES = { "auto", "JAWS", "NVDA", "SAPI5" }
local ENGINE_TEXT = { auto = "engine_auto", JAWS = "engine_jaws", NVDA = "engine_nvda", SAPI5 = "engine_sapi" }

local function on_off(name, text)
	local function flip()
		A.config.set(name, not A.config[name])
		A.language.follow()
		A.speech.start()
	end
	return {
		text = function() return A.text(text) .. ", " .. A.text(A.config[name] and "on" or "off") end,
		run = function() flip() A.list.refresh() end,
		adjust = flip,
	}
end

--[[
	The next speech program, said by that program. Works without hearing the
	list, for the case that the chosen one stays silent.
--]]
function S.next_engine()
	local i = A.index_of(ENGINES, A.config.engine) or 1
	A.config.set("engine", ENGINES[i % #ENGINES + 1])
	A.speech.start()
	A.speech.announce_engine_soon()
end

function S.engine_label(engine)
	return A.text(ENGINE_TEXT[engine] or "engine_auto")
end

function S.engine_text()
	return A.text("set_engine") .. ", " .. S.engine_label(A.config.engine)
end

local function engine_item()
	return {
		text = S.engine_text,
		adjust = function(step)
			local i = A.index_of(ENGINES, A.config.engine) or 1
			A.config.set("engine", ENGINES[(i - 1 + step) % #ENGINES + 1])
			A.speech.start()
		end,
	}
end

local function rate_item()
	return {
		text = function() return A.text("set_rate") .. ", " .. A.text("percent", A.config.voice_rate) end,
		adjust = function(step)
			A.config.set("voice_rate", math.max(0, math.min(100, A.config.voice_rate + step * 10)))
			A.speech.start()
		end,
	}
end

-- ------------------------------------------------------- choosing keys

local function key_text(def)
	return A.actions.describe(def) .. ", " .. (def.now and K.speakable(def.now.text) or A.text("key_none"))
end

-- two actions may share a key when they never work on the same screen
local function other_action(def, text)
	for _, other in ipairs(K.actions) do
		if other ~= def and other.now and other.now.text == text and other.text
			and (other.layer ~= "screen" or def.layer ~= "screen" or other.menu == def.menu) then
			return other
		end
	end
	return nil
end

local function choose_key(def)
	local before = def.now and K.speakable(def.now.text) or A.text("key_none")
	K.capture = function(code, shift, alt, ctrl)
		if code == K.codes.Escape then
			K.capture = nil
			A.speech.answer(A.text("key_kept", before))
			return
		end
		local text = K.format(code, shift, alt)
		local name = K.speakable(text)
		if ctrl or not K.names[code] or K.is_forbidden(text) then
			A.speech.answer(A.text("key_not_allowed", name))
			return
		end
		local index = K.game_keys()[code]
		if index and not alt and K.game_key_counts(def, index) then
			A.speech.answer(A.text("key_taken_game", name, K.game_key_name(index)))
			return
		end
		local other = other_action(def, text)
		if other then
			A.speech.answer(A.text("key_taken_mod", name, A.actions.describe(other)))
			return
		end
		K.capture = nil
		A.config.keys[def.id] = text
		A.config.save()
		K.rebuild()
		A.speech.answer(A.text("key_set", A.actions.describe(def), name))
	end
	A.speech.answer(A.text("press_new_key", A.actions.describe(def), before))
end

local function open_keys()
	local items = {}
	for _, def in ipairs(K.actions) do
		if def.text and not def.fixed then
			items[#items + 1] = {
				text = function() return key_text(def) end,
				run = function() choose_key(def) end,
			}
		end
	end
	A.list.open { title = A.text("set_keys"), items = items }
end

-- ------------------------------------------------------------- the list

function S.open()
	if S.is_open then
		A.list.close_all()
		S.is_open = false
		A.speech.answer(A.text("closed"))
		A.screens.say_again_soon()
		return
	end
	S.is_open = true
	A.list.open {
		title = A.text("settings"),
		hint = A.text("settings_hint"),
		on_close = function() S.is_open = false end,
		items = {
			engine_item(),
			on_off("windows_voice", "set_voice"),
			rate_item(),
			on_off("braille", "set_braille"),
			on_off("echo", "set_echo"),
			on_off("positions", "set_positions"),
			on_off("talk", "set_talk"),
			on_off("hints", "set_hints"),
			on_off("game_language", "set_language"),
			{ text = A.text("set_keys"), run = open_keys },
			{ text = A.text("set_reset_keys"), run = function()
				A.config.keys = {}
				A.config.save()
				K.rebuild()
				A.speech.answer(A.text("keys_reset"))
			end },
			{ text = A.text("set_close"), run = function() A.list.close() end },
		},
	}
end
