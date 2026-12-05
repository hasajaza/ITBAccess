-- Stubs enough to run the game's own scripts/images.lua and read the
-- layout tables back out. Nothing here invents geometry: every number
-- that comes out is one images.lua computed from ScreenSizeX/Y.

local PointMT = {}
PointMT.__index = PointMT
local function mkPoint(x, y)
	return setmetatable({ x = x or 0, y = y or 0 }, PointMT)
end
PointMT.__add = function(a, b) return mkPoint(a.x + b.x, a.y + b.y) end
PointMT.__sub = function(a, b) return mkPoint(a.x - b.x, a.y - b.y) end
PointMT.__mul = function(a, b)
	if type(b) == "number" then return mkPoint(a.x * b, a.y * b) end
	return mkPoint(a.x * b.x, a.y * b.y)
end
PointMT.__eq = function(a, b) return a.x == b.x and a.y == b.y end

function Point(x, y)
	if type(x) == "table" then return mkPoint(x.x, x.y) end
	return mkPoint(x, y)
end

local RectMT = {}
RectMT.__index = RectMT
RectMT.__add = function(a, b) return Rect2D(a.x + b.x, a.y + b.y, a.w, a.h) end

function Rect2D(a, b, c, d)
	local x, y, w, h = 0, 0, 0, 0
	if type(a) == "table" and type(b) == "table" then
		x, y, w, h = a.x, a.y, (b.w or b.x), (b.h or b.y)
	elseif type(a) == "table" and type(b) == "number" then
		x, y, w, h = a.x, a.y, b, c
	elseif type(a) == "number" then
		x, y, w, h = a, b, c, d
	end
	return setmetatable({ x = x or 0, y = y or 0, w = w or 0, h = h or 0 },
		RectMT)
end

function Button(a, b, c)
	local rect
	if type(a) == "table" and a.w ~= nil then rect = a
	elseif type(a) == "table" then rect = Rect2D(a.x, a.y, 0, 0)
	else rect = (type(b) == "table") and Rect2D(b.x, b.y, 0, 0) or Rect2D() end
	return {
		kind = "button", image = (type(a) == "string") and a or nil,
		label = (type(b) == "string") and b or ((type(c) == "string") and c or nil),
		pos = mkPoint(rect.x, rect.y),
		hitstats = { w = rect.w, h = rect.h },
		x = rect.x, y = rect.y, w = rect.w, h = rect.h,
	}
end

function Text(id, p, size, align)
	p = p or mkPoint(0, 0)
	return { kind = "text", id = id, x = p.x, y = p.y,
	         size = size, align = align }
end

function GL_Color(r, g, b, a) return { r = r, g = g, b = b, a = a } end

ALIGN_LEFT, ALIGN_CENTER, ALIGN_RIGHT = 0, 1, 2

-- Engine constants images.lua concatenates into key names. The C++ side
-- defines these; the values only have to be distinct and stable, because
-- they appear in Location keys such as "combat_crash_2".
DIR_UP, DIR_RIGHT, DIR_DOWN, DIR_LEFT = 0, 1, 2, 3
LAYER_FLOOR, LAYER_BACK, LAYER_FRONT, LAYER_TEXT = 0, 1, 2, 3
TEAM_PLAYER, TEAM_ENEMY, TEAM_NONE = 0, 1, 2

Location, Boxes, Buttons, Texts, Values, Lines = {}, {}, {}, {}, {}, {}
Images, Colors, Fonts, Animations = {}, {}, {}, {}

function LOG(...) end
function LOGD(...) end

local W, H, SCALE = 1280, 721, 2
function SetScreen(w, h, scale)
	W, H, SCALE = w, h, scale or 2
end
function ScreenSizeX() return W end
function ScreenSizeY() return H end
function GetBoardScale() return SCALE end
function GetDefaultScale() return SCALE end
function GetUIScale() return 1 end
function GetColor() return GL_Color(0, 0, 0, 0) end
function GetBox(k) return Boxes[k] end
function GetButton(k) return Buttons[k] end
function GetImageLoc(k) return Location[k] end
function GetLine(k) return Lines[k] end
function GetTextData(k) return Texts[k] end
function GetValue(k) return Values[k] end
function GetShiftSpeed() return 1 end
function CheckRetrieved() return false end
function GetMechColorsInTexture() return {} end

--[[ Flatten the four tables into one list of named rects, in render
     pixels, for the current screen size. A Location is a point with no
     body, which is still where the thing it names begins. --]]
function DumpLayout()
	local out = {}
	local function put(group, key, x, y, w, h, label)
		if type(x) ~= "number" or type(y) ~= "number" then return end
		out[#out + 1] = { group = group, key = key, label = label,
		                  x = x, y = y, w = w or 0, h = h or 0 }
	end
	for k, v in pairs(Buttons) do
		if type(v) == "table" then
			put("Buttons", k, v.pos and v.pos.x, v.pos and v.pos.y,
				v.hitstats and v.hitstats.w, v.hitstats and v.hitstats.h,
				v.label)
		end
	end
	for k, v in pairs(Boxes) do
		if type(v) == "table" then put("Boxes", k, v.x, v.y, v.w, v.h) end
	end
	for k, v in pairs(Location) do
		if type(v) == "table" then put("Location", k, v.x, v.y, 0, 0) end
	end
	for k, v in pairs(Texts) do
		if type(v) == "table" then put("Texts", k, v.x, v.y, 0, 0, v.id) end
	end
	return out
end
