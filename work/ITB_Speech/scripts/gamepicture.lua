-- ITB Access - the game's own picture of itself (2.15.0)
--
--     "usually full screen should work well and gives me all the info so
--      what happened ?"
--
-- He is right. The companion copies the desktop, and in full screen that
-- copy worked in dozens of sessions, and read 24 figures on his new laptop
-- on 21 December. In others it is pure black - on 5 and 7 December on the
-- old laptop, and every full-screen reading on the new one since the 22nd. When a window covers the screen, Windows or the
-- graphics driver may send it straight to the display, and then the
-- desktop copy holds nothing. The mod cannot forbid that.
--
-- So when the copy is black the picture is taken in here instead. The mod
-- loader's sdl.screenshot() reads the frame out of the graphics card just
-- before it is shown, which full screen makes no difference to. A surface
-- cannot be asked for its pixels, so they are read where it keeps them,
-- through memedit, and handed to the companion as a small bitmap. The
-- companion reads digits and pips from it exactly as it does from the
-- desktop.
--
-- WHAT IS CHECKED BEFORE ANY PIXEL IS READ. From the loader's source
-- (itb-community/DLL-Extensions, sdl-utils.h), a surface is
--
--     pixelData  4 bytes at 0      width   4 bytes at 16
--     textureId  4 bytes at 4      height  4 bytes at 20
--     hash       8 bytes at 8
--
-- and the surface also SAYS its width and height. An address is believed
-- only if the two numbers stored there are the two it says. Anything else
-- and nothing is read.
--
-- It only reads. It is only used after a black capture.

ITBPicture = { fails = 0 }

local DIR   = "mods/ITB_Speech/"
local KEEP  = 6        -- files in rotation, so one is never overwritten
                       -- while the companion may still be opening it
local EDGE  = 3        -- spare pixels round a box, for the enlarging
local MOST  = 60000    -- pixels in one request; a box is under 9000

local dbg = nil

--[[
	memedit's readers. They exist only in its debug mode, so it is put
	there once, the functions are kept, and it is put straight back.
--]]
local function readers()
	if dbg ~= nil then return dbg end
	if ITBMemProbe == nil or ITBMemProbe.openDll == nil then
		return nil, "the memory reader is not loaded"
	end
	local dll, restore, why = ITBMemProbe.openDll()
	if dll == nil then return nil, why end
	local d = dll.debug
	local got = { int = d.getAddrInt, obj = d.getObjAddr,
		bad = d.isAddrNotPointer }
	if restore ~= nil then restore() end
	if type(got.int) ~= "function" then
		return nil, "memedit has no integer reader"
	end
	dbg = got
	return dbg
end

local function unsigned(v)
	if type(v) ~= "number" then return nil end
	return v % 4294967296
end

-- The address of the pixels, or nil and why.
local function pixelsOf(shot, w, h, r)
	local tries = {}
	if type(r.obj) == "function" then
		local ok, at = pcall(r.obj, shot)
		if ok then tries[#tries + 1] = unsigned(at) end
	end
	-- And by hand: the object's address is the second word of what Lua
	-- holds, the first being LuaBridge's own.
	local ud = tonumber((tostring(shot):match("userdata:%s*0?x?(%x+)")) or "", 16)
	if ud ~= nil then
		for _, off in ipairs({ 4, 0 }) do
			local ok, at = pcall(r.int, ud + off)
			if ok then tries[#tries + 1] = unsigned(at) end
		end
	end

	for _, at in ipairs(tries) do
		if at > 65535 then
			local okBad, bad = false, true
			if type(r.bad) == "function" then
				okBad, bad = pcall(r.bad, at, 24)
			end
			if okBad and bad == false then
				local ok, sw, sh, px = pcall(function()
					return r.int(at + 16), r.int(at + 20), r.int(at)
				end)
				if ok and sw == w and sh == h then
					px = unsigned(px)
					local okPx, badPx = pcall(r.bad, px, w * h * 4)
					if okPx and badPx == false then return px end
					return nil, "its pixels cannot be read"
				end
			end
		end
	end
	return nil, "no address holds the size the picture says it is"
end

-- ----------------------------------------------------------- the bitmap

local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local CH = {}
for i = 1, 64 do CH[i - 1] = B64:sub(i, i) end
local floor = math.floor

-- Three bytes, as one number, are four characters.
local function four(n)
	return CH[floor(n / 262144)] .. CH[floor(n / 4096) % 64]
		.. CH[floor(n / 64) % 64] .. CH[n % 64]
end

local function le(n, count)
	local out = {}
	for i = 1, count do
		out[i] = n % 256
		n = floor(n / 256)
	end
	return out
end

local function header(w, h)
	local b = { 66, 77 }
	local function add(n, count)
		for _, v in ipairs(le(n, count)) do b[#b + 1] = v end
	end
	add(54 + w * h * 3, 4) add(0, 4) add(54, 4)
	add(40, 4) add(w, 4) add(h, 4) add(1, 2) add(24, 2)
	add(0, 4) add(w * h * 3, 4) add(0, 4) add(0, 4) add(0, 4) add(0, 4)
	local out = {}
	for i = 1, 54, 3 do
		out[#out + 1] = four(b[i] * 65536 + b[i + 1] * 256 + b[i + 2])
	end
	return table.concat(out)
end

--[[
	The boxes, one under the other in one 24-bit bitmap, as base64: the
	file then holds plain text. The width is a multiple of four, so no row
	needs padding and every pixel is exactly four characters. A pixel sits
	in memory as R, G, B, A, so the low three bytes read as a number are
	already B, G, R in the order a bitmap wants them.
--]]
local function encode(r, px, shotW, rects)
	local wide, high = 4, 0
	for _, b in ipairs(rects) do
		wide = math.max(wide, b.w)
		high = high + b.h
	end
	wide = floor((wide + 3) / 4) * 4

	local memo, brightest = {}, 0
	local int = r.int
	local rows = {}
	for _, b in ipairs(rects) do
		for y = b.y, b.y + b.h - 1 do
			local row = {}
			local at = px + (y * shotW + b.x) * 4
			for i = 1, b.w do
				local n = int(at) % 16777216
				local s = memo[n]
				if s == nil then
					s = four(n)
					memo[n] = s
					local top = math.max(n % 256, floor(n / 256) % 256,
						floor(n / 65536))
					if top > brightest then brightest = top end
				end
				row[i] = s
				at = at + 4
			end
			if b.w < wide then
				row[#row + 1] = string.rep("AAAA", wide - b.w)
			end
			rows[#rows + 1] = table.concat(row)
		end
	end

	-- A bitmap is stored bottom row first.
	local out = { header(wide, high) }
	for i = #rows, 1, -1 do out[#out + 1] = rows[i] end
	return table.concat(out), brightest
end

-- ------------------------------------------------------------ taking it

local turn = 0

local function take(boxes)
	local r, why = readers()
	if r == nil then return nil, why end

	local t0 = os.clock()
	local shot = sdl.screenshot()
	local w, h = shot:w(), shot:h()
	if type(w) ~= "number" or type(h) ~= "number" or w < 64 or h < 64 then
		return nil, "the loader gave no picture"
	end
	local px, whyNot = pixelsOf(shot, w, h, r)
	if px == nil then return nil, whyNot end
	local t1 = os.clock()

	-- The boxes come in the game's coordinates. Normally its frame has
	-- the same ones; the ratio is there for when it has not.
	local rx, ry = w / ScreenSizeX(), h / ScreenSizeY()
	local rects, said, total = {}, {}, 0
	for _, b in ipairs(boxes) do
		local x1 = math.max(0, floor(b[1] * rx) - EDGE)
		local y1 = math.max(0, floor(b[2] * ry) - EDGE)
		local x2 = math.min(w, math.ceil((b[1] + b[3]) * rx) + EDGE)
		local y2 = math.min(h, math.ceil((b[2] + b[4]) * ry) + EDGE)
		if x2 > x1 and y2 > y1 then
			local q = { x = x1, y = y1, w = x2 - x1, h = y2 - y1 }
			rects[#rects + 1] = q
			said[#said + 1] = string.format("%d,%d,%d,%d", q.x, q.y, q.w, q.h)
			total = total + q.w * q.h
		end
	end
	if #rects == 0 then return nil, "the box is off the picture" end
	if total > MOST then
		return nil, string.format("%d pixels is too much to copy", total)
	end

	local text, brightest = encode(r, px, w, rects)

	turn = turn % KEEP + 1
	local name = string.format("picture%d.txt", turn)
	local f, err = io.open(DIR .. name, "wb")
	if not f then return nil, "cannot write " .. name .. ": " .. tostring(err) end
	f:write(text)
	f:close()
	local t2 = os.clock()

	-- Lua thinks a surface is a few bytes and would keep megabytes of them.
	shot = nil
	collectgarbage("collect")
	LOGF("ITB Picture: took the game's own frame, %dx%d, and copied %d "
		.. "pixel(s) from %d box(es) - brightest %d of 255, %d ms to take, "
		.. "%d to copy, %d to tidy", w, h, total, #rects, brightest,
		floor((t1 - t0) * 1000), floor((t2 - t1) * 1000),
		floor((os.clock() - t2) * 1000))
	return string.format("%s|%d,%d|%s", name, w, h, table.concat(said, ";"))
end

function ITBPicture.usable()
	return rawget(_G, "sdl") ~= nil and sdl.screenshot ~= nil
		and rawget(_G, "memedit") ~= nil and ITBPicture.fails < 3
end

--[[
	boxes is a list of { x, y, w, h } in the game's coordinates. done is
	called once, with what the companion needs to find them in the file,
	or with nil.

	One scheduled step, because those run while a frame is finished and
	not yet shown. At any other moment the frame may already be gone.
--]]
function ITBPicture.ask(boxes, done)
	modApi:scheduleHook(1, function()
		local ok, note, why = pcall(take, boxes)
		if not ok then note, why = nil, note end
		if note == nil then
			ITBPicture.fails = ITBPicture.fails + 1
			LOGF("ITB Picture: the game's own frame could not be used: %s",
				tostring(why))
		else
			ITBPicture.fails = 0
		end
		pcall(done, note)
	end)
end

return ITBPicture
