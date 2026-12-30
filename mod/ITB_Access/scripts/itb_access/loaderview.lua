--[[
	Keeps the mod loader's picture of the game right.

	The loader notices an open window by the texts the game asks for while it
	draws. In controller mode the game draws the signs of a controller where it
	has buttons for the mouse, so some of these texts are missing and one is
	used for something else. The loader then misses the hangar and the squad
	editor and does not know which squad a campaign was started with, and the
	squads of other mods lose their achievements and medals.

	Here the loader gets the same picture as when the game is played with the
	mouse. The other way round, a question of this mod must not look like an
	open window to the loader: see A.game_text.

	The loader also answers controller mode with a warning that its windows
	cannot be used any more. With this mod they can.
--]]
local A = ...
local G = A.game

local L = {}
A.loaderview = L

--[[
	The two texts that are missing in controller mode. They are asked for in the
	same frames in which the game asks for them in mouse mode.
--]]
function L.tick()
	local view = A.scene.view("Hangar")
	if not view or A.native.mode() ~= 2 then return end
	GetText("Button_Hangar_Start")
	if G.hangar(view.object).editing then GetText("Customize_Instructions") end
end

--[[
	The loader looks at its setting for the warning in every frame, after it
	has drawn. So the setting is off only while the loader draws. Whenever the
	loader stores its settings it finds the value the player gave it.
--]]
local warns

function L.before_drawing()
	if warns == nil and A.native.reading then
		warns = modApi.showGamepadWarning
		modApi.showGamepadWarning = false
	end
end

function L.after_drawing()
	if warns == nil then return end
	modApi.showGamepadWarning = warns
	warns = nil
end

--[[
	The hangar when it is on the screen in controller mode, else nil. The
	loader asks before the scene of the frame is complete, so this does not
	look at the scene.
--]]
local function hangar()
	if not A.native.reading or A.native.mode() ~= 2 or not sdlext.isHangar() then return nil end
	local object = G.hangar_object()
	return object and G.hangar(object)
end

local MEDAL = "img/ui/hangar/victory_2.png"
-- from the top of the hangar to the medals, as the loader knows it
local HEIGHT, HEIGHT_NO_SQUAD = 209, 186
local medal

local replaced = {}

local function replace(owner, name, with)
	local original = owner and owner[name]
	if type(original) ~= "function" then return end
	replaced[#replaced + 1] = { owner = owner, name = name, original = original }
	owner[name] = function(...) return with(original, ...) end
end

function L.start()
	--[[
		The loader tells a random or custom squad from the others by how far
		below the top of the hangar the medals are. In controller mode they are
		further down, so the top is handed out as many points lower.
	--]]
	replace(modApi.hangar, "getOrigin", function(original, ...)
		local origin, state = original(...), hangar()
		if state then
			medal = medal or sdlext.surface(MEDAL)
			if medal:wasDrawn() then
				local no_squad = state.choice == G.RANDOM_SQUAD or state.choice == G.CUSTOM_SQUAD
				origin.y = medal.y - (no_squad and HEIGHT_NO_SQUAD or HEIGHT)
			end
		end
		return origin
	end)
	-- The title of the window for a mech's name and colours. In controller mode
	-- it is also the word next to the button for editing a custom squad.
	replace(sdlext, "isMechColorWindowVisible", function(original, ...)
		local state = hangar()
		return original(...) and (not state or state.naming)
	end)
end

function L.stop()
	for _, r in ipairs(replaced) do r.owner[r.name] = r.original end
	replaced = {}
	L.after_drawing()
end
