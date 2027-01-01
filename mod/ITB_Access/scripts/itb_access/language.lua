--[[
	The language of the mod's own messages. It follows the language that is
	chosen in the game. A language is a file in the folder languages, a table
	with the names of strings.lua and battletexts.lua. What is missing there is
	said in English.

	In a text, %1$s stands for the first value, %2$s for the second and so on,
	for languages that need another order. Where a number is counted, a name
	can have more forms, with these endings:

	  _none   nothing at all
	  _one    1, and in Russian also 21, 31 and so on
	  _two    2, in Arabic
	  _few    2 to 4 and the like, in Polish and Russian; 3 to 10 in Arabic

	The name without an ending is for all other numbers.
--]]
local A = ...

local L = { name = "English", stop = "." }
A.language = L

-- the sign at the end of a sentence, where it is not the usual one
local STOPS = { Chinese_Simplified = "\227\128\130", Chinese_Traditional = "\227\128\130", Japanese = "\227\128\130" }

-- as the game numbers them in its settings
local NAMES = { "English", "Chinese_Simplified", "French", "German", "Italian", "Polish", "Portuguese_Brazil",
	"Russian", "Spanish", "Japanese", "Korean", "Chinese_Traditional", "Spanish_LatAm", "Swedish", "Thai",
	"Turkish", "Arabic" }
L.names = NAMES

local ENGLISH = A.words
L.english = ENGLISH

-- ------------------------------------------------------- forms of numbers

local function only_one(n) return n == 1 and "one" or nil end
local function up_to_one(n) return n <= 1 and "one" or nil end
local function no_forms() return nil end

local function few(n)
	local last, two = n % 10, n % 100
	return last >= 2 and last <= 4 and (two < 12 or two > 14)
end

local FORMS = {
	French = up_to_one, Portuguese_Brazil = up_to_one,
	Polish = function(n) return n == 1 and "one" or few(n) and "few" or nil end,
	Russian = function(n) return n % 10 == 1 and n % 100 ~= 11 and "one" or few(n) and "few" or nil end,
	Arabic = function(n)
		if n == 1 or n == 2 then return n == 1 and "one" or "two" end
		return n % 100 >= 3 and n % 100 <= 10 and "few" or nil
	end,
	Chinese_Simplified = no_forms, Chinese_Traditional = no_forms, Japanese = no_forms, Korean = no_forms,
	Thai = no_forms, Turkish = no_forms,
}

-- A text with a number, in the form that goes with the number.
function A.count(id, n, ...)
	local number = tonumber(n)
	if number == 0 and A.words[id .. "_none"] then return A.text(id .. "_none", ...) end
	local form = number and (FORMS[L.name] or only_one)(math.abs(number))
	local special = form and A.words[id .. "_" .. form]
	-- "once" is not for 0, although French has one form for both
	if special and number == 0 and not special:find("%%") then special = nil end
	return A.text(special and id .. "_" .. form or id, n, ...)
end

-- ---------------------------------------------------------- the choice

-- A form for one or for many things that a language leaves out is not needed
-- there, and the English one must not take its place.
local function with_english(own)
	local words = {}
	for id, text in pairs(ENGLISH) do
		local base = id:match("^(.*)_one$") or id:match("^(.*)_many$")
		if not (base and own[base]) then words[id] = text end
	end
	for id, text in pairs(own) do words[id] = text end
	return words
end

function L.read(name)
	local chunk, problem = loadfile(A.scripts .. "languages/" .. name .. ".lua")
	if not chunk then return nil, problem end
	local ok, own = pcall(chunk, A)
	if ok and type(own) == "table" then return own end
	return nil, ok and "no table" or own
end

--[[
	In the window with the options the game speaks the new language at once,
	but Settings changes only when that window closes. So a text that is
	different in every language tells which one the game uses now.
--]]
local SAMPLE = "Button_Options_Hotkeys"
local sample, number

local function in_use()
	local text = A.game_text(SAMPLE)
	if text ~= sample then
		sample, number = text, nil
		for i = 1, text and GetNativeText and #NAMES or 0 do
			if A.clean(GetNativeText(SAMPLE, i)) == text then number = i break end
		end
	end
	return number or Settings and Settings.language
end
L.in_use = in_use

local function wanted()
	return A.config.game_language and NAMES[in_use()] or "English"
end

-- Asked in every frame: the player can change the language at any time.
function L.follow()
	local name = wanted()
	if name == L.name then return end
	L.name = name
	local own, problem
	if name ~= "English" then own, problem = L.read(name) end
	A.words = own and with_english(own) or ENGLISH
	L.stop = own and STOPS[name] or "."
	A.scene.version = A.scene.version + 1     -- nobody keeps words of the language before
	if problem then A.log("the language %s could not be read: %s", name, tostring(problem)) end
	A.log("language: %s", own and name or "English")
end
