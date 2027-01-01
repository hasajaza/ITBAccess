--[[
	Puts the modules together, starts them and drives them once per frame.
--]]
local A = ...

for _, name in ipairs({
	"util", "strings", "log", "config", "native", "game", "speech", "keys", "pad", "mouse", "walk", "scene",
	"loaderview", "list", "review", "screens", "info", "toggles", "console", "settings", "selftest", "campaign", "talk", "popups", "tiles",
	"workshop",
	"battletexts", "language", "board", "tell", "threats", "aim", "narrator",
	"maps", "screens/window", "screens/entries", "screens/mainmenu", "screens/loader", "screens/names", "screens/profiles",
	"screens/credits",
	"screens/hangar", "screens/squads", "screens/squadeditor", "screens/pilots", "screens/difficulty",
	"screens/achievements", "screens/statistics", "screens/language",
	"screens/options", "screens/gamemenu", "screens/tips", "screens/islandmap", "screens/regionmap",
	"screens/mission", "screens/victory", "screens/news", "screens/ending", "screens/choice", "screens/offers", "screens/workshop", "screens/battle", "battleinfo",
	"stock", "actions", "battlekeys",
}) do
	A.part(name)
end

local told_clash = {}

-- keys the player has given to the game although the mod uses them
function A.report_clashes()
	for _, c in ipairs(A.keys.clashes) do
		local id = c.key .. c.def.id
		if not told_clash[id] then
			told_clash[id] = true
			A.log("key clash: %s, %s", c.key, c.def.id)
			A.speech.event(A.text("clash", A.keys.speakable(c.key), A.keys.game_key_name(c.index),
				A.actions.describe(c.def)))
		end
	end
end

-- version 2 of this mod has another id and would speak over this one
local function old_mod_active()
	for _, id in ipairs({ "ITB_Speech" }) do
		local options = mod_loader and mod_loader.mod_options and mod_loader.mod_options[id]
		if options and options.enabled then return true end
	end
	return false
end

local timers = { engine = 0, log = 0 }
local was_focused = true

function A.frame()
	local now = A.now()
	A.language.follow()
	if A.native.ready then
		A.native.collect_log()
		A.pad.tick()
		A.mouse.tick()
		A.scene.update()
		A.loaderview.tick()
		A.walk.tick()
		A.info.tick()
		A.toggles.tick()
		A.console.tick()
		A.selftest.tick()
		A.names.tick()
		A.profiles.tick()
		A.popups.tick()
		A.maps.tick()
		A.talk.tick()
		A.tips.tick()
		A.try("narrator", A.narrator.tick)

		local focused = A.native.focused()
		if focused and not was_focused then
			A.keys.forget()
			A.screens.say_again_soon()
		elseif was_focused and not focused then
			A.pad.let_go_all()
		end
		was_focused = focused
	end
	A.screens.tick()

	if now - timers.engine > 0.2 then
		timers.engine = now
		A.speech.watch_engine()
	end
	A.speech.flush()
	if now - timers.log > 0.25 then
		timers.log = now
		A.flush_log()
	end
end

function A.start()
	A.log("ITB Access %s, mod loader %s", A.version, tostring(modApi.version))
	A.config.load()
	A.language.follow()
	A.native.start()
	A.speech.start()
	A.keys.rebuild()
	A.loaderview.start()
	A.console.start()

	local subscriptions = {}
	local function on(event, f)
		subscriptions[#subscriptions + 1] = modApi.events[event]:subscribe(f)
	end
	on("onKeyPressing", function(code)
		local ok, taken = A.try("keyboard", A.keys.press, code)
		return ok and taken or false
	end)
	on("onKeyReleasing", function(code)
		local ok, taken = A.try("keyboard", A.keys.release, code)
		return ok and taken or false
	end)
	on("onFrameDrawStart", A.loaderview.before_drawing)
	on("onFrameDrawn", function()
		A.loaderview.after_drawing()
		A.try("frame", A.frame)
	end)
	on("onSettingsChanged", function()
		A.keys.rebuild()
		A.report_clashes()
	end)
	on("onMainMenuEntered", A.report_clashes)

	-- takes the mod out of the running game, to load changed code
	function A.stop()
		for _, subscription in ipairs(subscriptions) do subscription:unsubscribe() end
		A.loaderview.stop()
		A.console.stop()
		A.pad.let_go_all()
		A.flush_log()
	end

	A.speech.event(A.text("started", A.version))
	if old_mod_active() then A.speech.event(A.text("old_mod_active")) end
	if A.native.ready and not A.native.reading then
		A.speech.event(A.text("not_reading", A.native.problem))
	end
	A.speech.flush()
	A.flush_log()
end
