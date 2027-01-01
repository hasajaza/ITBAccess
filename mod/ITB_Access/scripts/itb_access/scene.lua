--[[
	What the game shows, put in order.

	The helper writes down every window, control and text the game draws in
	a frame. This module turns that into something that can be read: which
	window is in front, which control has the focus, what it is called and
	in which state it is, and which texts belong to nothing in particular.
--]]
local A = ...

-- version: a number that grows with every change, for what others keep
local S = { number = -1, changed_at = 0, version = 0 }
A.scene = S

--[[
	Parts of the screen during a campaign. The game goes through them in every
	frame, also while they are empty, and none of them takes the keys.
--]]
local PARTS = {
	TopBar = true, MechBar = true, MapInfo = true, MapWarning = true, Speech = true, Tutorial = true,
}

-- Whole screens. They have no title, and modules of their own tell about them.
S.WHOLE = { MainMenu = true, BoardPlayer = true, Hangar = true, HangarMech = true }

-- ------------------------------------------------------------ controls

local function same_row(a, b)
	return math.abs(a.y - b.y) <= 3
end

--[[
	A slider's name is drawn by the window, centred above it. This looks for
	the nearest free text above the control within its width.
--]]
local function name_above(control, texts)
	local best, distance = nil, 60
	for _, t in ipairs(texts) do
		if t.control == 0 and not t.used and (t.role == "text")
			and t.x >= control.x - 20 and t.x <= control.x + control.w + 20
			and t.y < control.y and control.y - t.y < distance then
			best, distance = t, control.y - t.y
		end
	end
	return best
end

local function name_beside(control, texts)
	local best, distance = nil, 260
	for _, t in ipairs(texts) do
		if t.control == 0 and not t.used and t.role == "text"
			and t.y >= control.y - 8 and t.y <= control.y + control.h + 4
			and t.x > control.x and t.x - control.x < distance then
			best, distance = t, t.x - control.x
		end
	end
	return best
end

-- a button without a text of its own is named by what is drawn upon it
local function name_inside(control, texts)
	local parts = {}
	for _, t in ipairs(texts) do
		if t.control == 0 and not t.used and t.role == "text"
			and t.x >= control.x and t.x <= control.x + control.w
			and t.y >= control.y and t.y <= control.y + control.h then
			t.used = true
			parts[#parts + 1] = A.clean(t.s)
		end
	end
	return table.concat(parts, ", ")
end

local function describe_controls(view)
	for _, c in ipairs(view.controls) do
		local parts = {}
		for _, t in ipairs(c.texts) do parts[#parts + 1] = A.clean(t.s) end
		c.name = A.clean(table.concat(parts, " "))
	end
	-- names drawn beside the control: only once all texts are handed out
	for _, c in ipairs(view.controls) do
		if c.name == "" then
			local t = nil
			if c.kind == "slider" then t = name_above(c, view.texts)
			elseif c.kind == "toggle" then t = name_beside(c, view.texts) end
			if t then
				t.used = true
				c.name = A.clean(t.s)
			end
		end
		if c.name == "" and c.kind == "button" then c.name = name_inside(c, view.texts) end
		if c.name == "" and c.id and c.id ~= "" then
			c.name = A.game_text(c.id) or ""
		end
	end
end

-- --------------------------------------------------------------- boxes

-- The boxes in which the game explains a weapon, a pilot and so on.
local BOXES = { weapon = true, upgrade = true, pilot = true, tip = true, unit = true, tile = true }

--[[
	A box is drawn text by text, always beginning with its title. The next box
	of the same kind therefore begins where the title is drawn again, which is
	seen by the place in the program that asks for it.
--]]
local function add_to_box(view, t)
	local box = view.boxes[#view.boxes]
	local text = A.clean(t.s)
	if not box or box.role ~= t.role or box.from == t.from then
		view.boxes[#view.boxes + 1] = {
			role = t.role, from = t.from, title = text, lines = {}, y = t.ay, view = view, first = t.number, ends = {},
		}
		return
	end
	if text == "" then return end
	-- "Damage:" and "1-3" stand side by side
	if #box.lines > 0 and math.abs(t.ay - box.y) <= 6 then
		box.lines[#box.lines] = box.lines[#box.lines] .. " " .. text
	else
		A.lines(t.s, box.lines)
	end
	box.y = t.ay
	box.ends[#box.ends + 1] = { number = t.number, line = #box.lines }
end

--[[
	Below a weapon and below each of its upgrades the game draws a small cell
	for every point of reactor power it takes, lit where the power is there.
	They are drawn right after the text they belong to. Returns for the number
	of a line how many cells it has and how many of them are lit.
--]]
local function power_cells(box)
	local cells, stop = {}, math.huge
	for _, other in ipairs(box.view.boxes) do
		if other.first > box.first then stop = math.min(stop, other.first) end
	end
	for _, p in ipairs(S.pictures(box.view)) do
		local kind = p.name and p.name:match("ui/upgrade/power(.*)%.png$")
		if kind and not kind:find("_bg") and not kind:find("select") and not kind:find("outline")
			and p.order >= box.first and p.order < stop then
			local line = 0
			for _, e in ipairs(box.ends) do
				if e.number <= p.order then line = e.line end
			end
			local c = cells[line] or { all = 0, lit = 0 }
			c.all = c.all + 1
			if kind:find("_on") then c.lit = c.lit + 1 end
			cells[line] = c
		end
	end
	return cells
end

local function lines_of(box, out)
	local cells = box.role == "weapon" and power_cells(box) or {}
	for i = 0, #box.lines do
		local line = i == 0 and (box.title or "") or box.lines[i]
		local power = cells[i]
		if line ~= "" then out[#out + 1] = line end
		if power then
			local words = A.game_text("Pilot_PowerReq", power.all) or ""
			if power.lit == power.all then words = words .. ", " .. (A.game_text("Pilot_Powered") or "") end
			-- the name of an upgrade and its power are one thing
			if line == "" or line:match("[%.!%?]$") then out[#out + 1] = words
			else out[#out] = line .. ". " .. words end
		end
	end
end

-- Everything the boxes of a window say, line by line. With a kind only what
-- the boxes of that kind say.
function S.box_lines(view, kind)
	local out = {}
	for _, box in ipairs({ view.box or false, unpack(view.boxes) }) do
		if box and (not kind or box.role == kind) then lines_of(box, out) end
	end
	return out
end

-- ------------------------------------------------------------- windows

--[[
	One view per window: its own controls and texts, in drawing order.
	offset is the place of a control inside its window's object. It is the
	same in every session, so a control that shows only a picture can be
	named by it.

	View number 0 holds what is drawn outside of every window, such as the
	names on the map.
--]]
local function new_view(index, w)
	return {
		index = index, class = w.class, object = w.object, open = w.open, parent = w.parent,
		controls = {}, texts = {}, hints = {}, boxes = {}, known = {},
	}
end

-- Some windows have no frame for their title. It is the text in large letters.
local TITLE_SIZE = 18

local function find_title(view)
	for _, t in ipairs(view.texts) do
		if t.size == TITLE_SIZE and t.control == 0 and not t.used then
			view.title, t.used = A.clean(t.s), true
			return
		end
	end
end

--[[
	The fonts are told apart by their numbers. In Polish, Russian and Swedish
	the game has others for 30 to 59, for the signs of these languages, and
	their numbers are higher by 30.
--]]
local function usual_font(number)
	return number >= 60 and number < 90 and number - 30 or number
end

local function build_views(scene)
	local views = { [0] = new_view(0, { class = "", object = 0, open = false, parent = 0 }) }
	for i, w in ipairs(scene.windows) do views[i] = new_view(i, w) end
	for i, c in ipairs(scene.controls) do
		c.texts = {}
		c.index = i
		local view = views[c.window]
		if view then
			c.offset = c.object - view.object
			-- some windows draw a control twice in one frame
			c.again = view.known[c.object] or false
			if not c.again then
				view.known[c.object] = true
				view.controls[#view.controls + 1] = c
			end
		end
	end
	for number, t in ipairs(scene.texts) do
		local view = views[t.window]
		local c = scene.controls[t.control]
		t.number = number
		t.size = usual_font(t.size)
		if view and not (c and c.again) then
			if t.role == "hint" then
				view.hints[#view.hints + 1] = t
			elseif t.role == "title" and not view.title then
				view.title = A.clean(t.s)
			elseif t.role == "boxtitle" or t.role == "boxtext" then
				view.box = view.box or { lines = {} }
				if t.role == "boxtitle" then view.box.title = A.clean(t.s)
				else A.lines(t.s, view.box.lines) end
			elseif BOXES[t.role] then
				add_to_box(view, t)
			else
				view.texts[#view.texts + 1] = t
				if c then c.texts[#c.texts + 1] = t end
			end
		end
	end
	for i = 0, #views do
		describe_controls(views[i])
		if i > 0 and not views[i].title and not PARTS[views[i].class] and not S.WHOLE[views[i].class] then
			find_title(views[i])
		end
	end
	return views
end

--[[
	The window in front: the last one drawn that says it is open. Windows
	inside a window are drawn after it, so they win when they are open.
--]]
local function find_front(views)
	for i = #views, 1, -1 do
		local v = views[i]
		if v.open and not PARTS[v.class] and (#v.controls > 0 or #v.texts > 0 or v.title) then
			return v
		end
	end
	return nil
end

-- --------------------------------------------------------------- update

--[[
	Called once per frame. Returns true when something on the screen has
	changed since the last call. The scene is only taken over then.
--]]
--[[
	Each time a kind of window appears it gets a new number here. So a screen
	can tell whether its window was away in the meantime.
--]]
S.born = {}
local births = 0

local function count_births(views)
	local born = {}
	for i = 1, #views do
		local class = views[i].class
		if not born[class] then
			if not S.born[class] then births = births + 1 end
			born[class] = S.born[class] or births
		end
	end
	S.born = born
end

function S.update()
	if not A.native.reading then return false end
	local number, content, state, look = A.native.frame()
	if number == S.number then return false end
	S.number = number
	local same = content == S.content and state == S.state
	if same and look == S.look then return false end
	-- a text that turns grey may do so again and again; it moves nothing
	if not same then S.changed_at = A.now() end
	S.content, S.state, S.look = content, state, look
	S.version = S.version + 1
	local scene = A.native.scene()
	S.raw = scene
	S.views = build_views(scene)
	S.outside = S.views[0]
	count_births(S.views)
	S.front = find_front(S.views)
	return true
end

-- Seconds since anything on the screen changed.
function S.still()
	return A.now() - S.changed_at
end

-- The last window of this kind; with a parent only one that lies in it.
function S.view(class, parent)
	for i = #(S.views or {}), 1, -1 do
		local v = S.views[i]
		if v.class == class and (not parent or v.parent == parent.index) then return v end
	end
	return nil
end

--[[
	Several views as one, for a screen that the game puts together from parts.
	Its texts are those of the parts, one part after the other.
--]]
function S.together(views)
	local out = new_view(0, { class = "", object = 0, open = true, parent = 0 })
	for _, view in pairs(views) do
		for _, name in ipairs({ "controls", "texts", "hints", "boxes" }) do
			for _, thing in ipairs(view[name]) do out[name][#out[name] + 1] = thing end
		end
		out.box = out.box or view.box
	end
	return out
end

-- -------------------------------------------------------------- reading

function S.focused(view)
	for i, c in ipairs(view.controls) do
		if c.focus then return c, i end
	end
	return nil
end

function S.state_words(c)
	local out = {}
	if c.kind == "toggle" then out[#out + 1] = A.text(c.checked and "on" or "off") end
	if c.kind == "slider" then out[#out + 1] = A.text("percent", A.percent(c.value)) end
	if not c.enabled then out[#out + 1] = A.text("unavailable") end
	return out
end

function S.control_name(c)
	if c.name ~= "" then return c.name end
	return A.text("unnamed", A.text("kind_" .. c.kind))
end

function S.control_line(c)
	local out = { S.control_name(c) }
	for _, word in ipairs(S.state_words(c)) do out[#out + 1] = word end
	return table.concat(out, ", ")
end

--[[
	The small title above a group of controls, such as "Video" in the
	options. The groups stand side by side and below one another, so it is
	the nearest one to the left, and of those above the control the lowest.
--]]
function S.section(view, control)
	local best = nil
	for _, t in ipairs(view.texts) do
		if t.role == "heading" and t.y < control.y and t.x <= control.x + 40 then
			if not best or t.x > best.x + 30 or (math.abs(t.x - best.x) <= 30 and t.y > best.y) then best = t end
		end
	end
	return best and A.clean(best.s) or nil
end

--[[
	Texts drawn one after the other in the same row belong together when they
	touch or when the first ends with a colon: "Total Games:" and "4". What
	stands beside a colon can be in larger letters, which begin higher up.
--]]
local function goes_on(last, t)
	if last.colon and t.x > last.x then return math.abs(last.y - t.y) <= 12 end
	return same_row(last, t) and (last.colon or math.abs(t.x - last.x) < 60)
end

-- The free texts of a window as lines. known is a set of texts to leave out.
function S.free_lines(view, without_headings, known)
	local out, last = {}, nil
	for _, t in ipairs(view.texts) do
		if t.control == 0 and not t.used and not (without_headings and t.role == "heading") then
			local text = A.clean(t.s)
			if text ~= "" and not (known and known[text]) then
				if last and goes_on(last, t) then
					out[#out] = out[#out] .. " " .. text
				elseif t.wrap > 0 and t.wrap < 100000 or #text > 90 then
					A.lines(t.s, out)
				else
					out[#out + 1] = text
				end
				last = { x = t.x, y = t.y, colon = text:sub(-1) == ":" }
			end
		end
	end
	return out
end

-- Everything in a window, line by line, for the reading list "Screen".
function S.all_lines(view)
	local out = {}
	if view.title then out[#out + 1] = view.title end
	for _, line in ipairs(S.free_lines(view)) do out[#out + 1] = line end
	for _, c in ipairs(view.controls) do out[#out + 1] = S.control_line(c) end
	for _, line in ipairs(S.box_lines(view)) do out[#out + 1] = line end
	return out
end

-- ------------------------------------------------------------- places

local function inside(area, x, y)
	return x >= area.x and x <= area.x + area.w and y >= area.y and y <= area.y + area.h
end

-- The texts of a window within an area, such as the frame of a control.
function S.texts_in(view, area)
	local out = {}
	for _, t in ipairs(view.texts) do
		if inside(area, t.ax, t.ay) then out[#out + 1] = t end
	end
	return out
end

-- The pictures a window draws, only looked up when somebody asks.
function S.pictures(view)
	if not view.pictures then
		view.pictures = {}
		for _, p in ipairs(A.native.pictures(view.index)) do
			if view.index > 0 or p.window == 0 then view.pictures[#view.pictures + 1] = p end
		end
	end
	return view.pictures
end

-- The names of those within an area. A picture belongs to an area when its
-- middle lies in it.
function S.pictures_in(view, area)
	local out = {}
	for _, p in ipairs(S.pictures(view)) do
		if p.name and inside(area, p.x + p.w / 2, p.y + p.h / 2) then out[#out + 1] = p.name end
	end
	return out
end
