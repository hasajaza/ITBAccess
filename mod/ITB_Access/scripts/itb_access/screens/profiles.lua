--[[
	Choosing a profile.

	The window has three places. The game takes every folder with such a name
	for a profile, so there can be more than that. The others have no button,
	and with one of those in use nothing in the window is marked. The game has
	it chosen all the same: Enter would go on with it, and X asks whether to
	delete it. By then the mark has gone to the last button, so the question
	cannot be understood by what is marked.
--]]
local A = ...
local G = A.game

local CHOSEN = 0xa98         -- in the window: number of the profile
local NEW = 0xa9c            -- a new one is being made, which looks like another window
local TO_DELETE = 0xa7c      -- name of the one that the question is about, as its folder has it

local P = {}
A.profiles = P

local function shows_list(view) return G.peek("b", view.object, NEW) == 0 end

-- Without a profile in use the game does not close this window.
function P.keeps_open(view) return shows_list(view) and not G.has_profile() end

-- the profile chosen here when it has no button
local function hidden(view)
	if A.scene.focused(view) then return nil end
	local at = G.peek("d", view.object, CHOSEN)
	local name = at and at >= #view.controls and G.profile_names()[at + 1]
	return name and G.profile_title(name) or nil
end

local function in_question(view) return G.peek("s", view.object, TO_DELETE) or "" end

-- the names that the player knows them by; the question is still on the screen
-- for a moment when the game has already forgotten the profile
local titles = {}

-- "Delete Profile": the question of the game does not say which one
function P.to_delete(view)
	local name = in_question(view)
	titles[name] = G.profile_title(name) or titles[name]
	return titles[name] or name
end

A.window.define {
	id = "profiles",
	class = "ProfileSelector",
	when = shows_list,
	index = function(context) return hidden(context.view) end,
	describe = function(_, name) return { text = A.text("profile_not_shown", name) } end,
	again = function(context) return { context.view.title } end,
	back = function(context)
		if P.keeps_open(context.view) then
			A.speech.answer(A.text("profile_needed"))
		else
			A.actions.press("b")
		end
	end,
}

--[[
	What a deleted profile leaves behind.

	The game deletes the files it has written and then the folder. The mod
	loader keeps modcontent.lua in there, so Windows refuses to remove the
	folder, and at the next start the game takes it for a profile again. The
	mod finishes the deletion, but only

	- after the game itself has taken the profile out of its list,
	- when the mod loader knows that the profile is no longer in use, since it
	  would go on writing its file,
	- when modcontent.lua is all that is left. The game deletes its files a
	  moment later than it says so, hence the folder is looked at repeatedly.

	Something else can hold the folder. Then the mod goes on trying, but only
	until the game is closed. At the next start it would be too late: the game
	has read the folders before the mods are started, lists the profile and
	counts on its folder.
--]]
local LOADER_FILE = "modcontent.lua"
local AGAIN, LONGEST = 0.25, 5
local SELDOM = 5             -- once the player has been told

local asked, asked_at        -- the profile that the question is about, and when it was there last
local left = {}              -- deleted ones whose folder may still be there

local function can_be_folder(name) return name:find('^[^/\\:*?"<>|]+$') ~= nil end

-- true, or false and why, see remove_folder in native/helper.c
local function remove(name)
	local gone, why, more
	local ok = pcall(function()
		local folder = Directory.savedata():directory("profile_" .. name):path():gsub("[/\\]+$", "")
		gone, why, more = A.native.remove_folder(folder, LOADER_FILE)
	end)
	if gone then
		A.log("the folder of the deleted profile is gone, attributes %s", tostring(more))
		return true
	end
	if why == "other" then return false, "other", "it holds " .. tostring(more) end
	-- a problem of the mod loader names the path, so it is not written down
	return false, "error", ok and ("error %s, attributes %s"):format(tostring(why), tostring(more))
		or "the mod loader does not find it"
end

-- true when nothing more is to be done
local function finish(entry, now)
	local name = entry.name
	-- made anew in the meantime
	if G.profile_exists(name) then return true end
	if Settings and Settings.last_profile == name then
		entry.since = now
		return false
	end

	local gone, why, words = remove(name)
	if gone then
		if entry.told then A.speech.event(A.text("profile_folder_gone", entry.title)) end
		return true
	end
	if entry.told then
		entry.at = now + SELDOM
	elseif now - entry.since > LONGEST then
		entry.told = true
		A.log("the folder of the deleted profile stays, %s", words)
		A.speech.event(A.text(why == "other" and "profile_other_files" or "profile_folder_stays", entry.title, name))
		return why == "other"
	end
	return false
end

function P.tick()
	local now = A.now()
	local view = A.scene.view("ProfileSelector")
	-- the question is still drawn for a moment after the answer
	if view and A.scene.view("ConfirmBox") then
		local name = in_question(view)
		if can_be_folder(name) and G.profile_exists(name) then
			asked, asked_at = name, now
			P.to_delete(view)
		end
	end
	if asked then
		if not G.profile_exists(asked) then
			left[#left + 1] = { name = asked, title = titles[asked] or asked, since = now, at = now }
			asked = nil
		elseif now - asked_at > 1 then
			asked = nil
		end
	end
	for i = #left, 1, -1 do
		local entry = left[i]
		if now >= entry.at then
			entry.at = now + AGAIN
			if finish(entry, now) then table.remove(left, i) end
		end
	end
end
