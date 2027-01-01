-- Small helpers used everywhere: time, safe calls, texts.
local A = ...

function A.now()
	return os.clock()
end

--[[
	Runs f and keeps an error from reaching the game. The first time an
	error shows up it is written to the log with its place in the code, and
	the player is told once per module, because silence would look like a
	game with nothing to say.
--]]
local counted, told = {}, {}

function A.try(name, f, ...)
	local count, values = select("#", ...), { ... }
	local ok, a, b, c = xpcall(function()
		return f(unpack(values, 1, count))
	end, function(problem)
		return debug and debug.traceback and debug.traceback(tostring(problem), 2) or tostring(problem)
	end)
	if ok then return true, a, b, c end

	local key = name .. tostring(a)
	counted[key] = (counted[key] or 0) + 1
	if counted[key] == 1 and A.log then
		A.log("ERROR in %s: %s", name, tostring(a))
	end
	if not told[name] then
		told[name] = true
		if A.speech then A.speech.event(A.text("internal_error", name)) end
	end
	return false
end

-- ---------------------------------------------------------------- texts

-- Spaces are listed one by one: %s would also match parts of letters in
-- some languages.
function A.trim(s)
	return (s:gsub("^[ \t\r\n]+", ""):gsub("[ \t\r\n]+$", ""))
end

function A.clean(s)
	if s == nil then return "" end
	-- some translations of the game have a backslash before a quotation mark
	return A.trim((tostring(s):gsub("[ \t\r\n]+", " "):gsub("\\(['\"])", "%1")))
end

-- A sentence of the game without its full stop, for a place where more words
-- follow. Some languages have one after an objective or a weapon, English has
-- none. That of "A.C.I.D." stays.
function A.phrase(s)
	if s:find("%.%u%.$") then return s end
	return (s:gsub("([^%.])%.$", "%1"):gsub("。$", ""))
end

-- The first letter in capitals, for a line of its own.
function A.capital(s)
	return s:sub(1, 1):upper() .. s:sub(2)
end

-- True when a text ends with a sign that makes the voice pause. Chinese,
-- Japanese and Arabic have signs of their own, two or three bytes long.
local STOPS = { "。", "！", "？", "：", "；", "，", "、", "…", "؟", "،", "؛" }

function A.has_stop(text, only_end)
	if text:find(only_end and "[%.!%?]$" or "[%.!%?:;,]$") then return true end
	for i = 1, only_end and 3 or #STOPS do
		if text:sub(-#STOPS[i]) == STOPS[i] then return true end
	end
	return false
end

-- Puts sentences together so that the voice pauses between them.
function A.join(parts)
	local out = {}
	for _, part in ipairs(parts) do
		local text = A.clean(part)
		if text ~= "" then
			if not A.has_stop(text) then text = text .. A.language.stop end
			out[#out + 1] = text
		end
	end
	return table.concat(out, " ")
end

-- Where the next sentence may end: the number of its last byte. Chinese and
-- Japanese have no space after a sentence.
local function next_stop(line, from)
	local _, best = line:find("[%.!%?]+ ", from)
	for i = 1, 3 do
		local _, e = line:find(STOPS[i], from, true)
		if e and e < #line and (not best or e < best) then best = e end
	end
	return best
end

--[[
	A long text as short lines for reading piece by piece: first at the line
	breaks the game itself has set, then after each sentence.
--]]
function A.lines(text, out)
	out = out or {}
	for line in (tostring(text or "") .. "\n"):gmatch("([^\r\n]*)[\r\n]+") do
		line = A.clean(line)
		while line ~= "" do
			local stop = nil
			local from = 1
			while true do
				local e = next_stop(line, from)
				if not e then break end
				-- not after a number or within a sentence, as in "1. " or "A.C.I.D. and"
				if e >= 12 and line:match("^[^%l]", e + 1) then stop = e break end
				from = e + 1
			end
			if not stop then
				out[#out + 1] = line
				break
			end
			out[#out + 1] = A.trim(line:sub(1, stop))
			line = A.trim(line:sub(stop + 1))
		end
	end
	return out
end

-- "one, two and three"
function A.list_text(list)
	if #list < 2 then return list[1] or "" end
	return A.text("list_and", table.concat(list, ", ", 1, #list - 1), list[#list])
end

-- one character as UTF-8
function A.utf8(code)
	if code < 0x80 then return string.char(code) end
	if code < 0x800 then return string.char(0xc0 + math.floor(code / 0x40), 0x80 + code % 0x40) end
	return string.char(0xe0 + math.floor(code / 0x1000) % 16, 0x80 + math.floor(code / 0x40) % 0x40, 0x80 + code % 0x40)
end

function A.percent(value)
	return tostring(math.floor((tonumber(value) or 0) * 100 + 0.5))
end

-- A length of time as the game writes it: 0:05:33.
function A.clock(seconds)
	seconds = math.floor(seconds)
	return string.format("%d:%02d:%02d", math.floor(seconds / 3600), math.floor(seconds / 60) % 60, seconds % 60)
end

function A.index_of(list, wanted)
	for i, v in ipairs(list) do
		if v == wanted then return i end
	end
	return nil
end

--[[
	The mod loader takes it for an open window when one of these texts is asked
	for. When the mod wants to know one of them, it looks where the loader
	looks for the text itself, so that the loader does not notice.
--]]
local WINDOWS = {}
for _, id in ipairs({ "Escape_Title", "Button_Hangar_Start", "Hangar_Select", "Customize_Instructions",
	"Hangar_Achievements_Title", "Hangar_Pilot", "Toggle_NewEquipment", "Customize_Title", "Options_Title",
	"Language_Title", "Hotkeys_Title", "Profile_Title", "New_Profile_Title", "Delete_Confirm_Title",
	"Stats_Header", "NewGame_Confirm_Title", "Abandon_Confirm_Title", "Unit_Status_Title", "Pod_Title",
	"Reward_Title", "Store_SellTitle", "Button_Editor_Exit" }) do WINDOWS[id] = true end

local function quiet_text(id, ...)
	for _, words in ipairs({ modApi.dictionary or {}, modApi.modLoaderDictionary or {} }) do
		if type(words[id]) == "string" then return words[id] end
	end
	return (GetVanillaText or GetText)(id, ...)
end

--[[
	A text of the game or the loader by its name, in the language in use.
	Nil when there is no such text: the game returns the name itself then.
--]]
function A.game_text(id, ...)
	if type(id) ~= "string" or id == "" or type(GetText) ~= "function" then return nil end
	local ok, text = pcall(WINDOWS[id] and quiet_text or GetText, id, ...)
	if not ok or type(text) ~= "string" then return nil end
	text = A.clean(text)
	if text == "" or text == id then return nil end
	return text
end
