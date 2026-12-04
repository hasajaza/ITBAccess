-- ITB Access - doing a thing and finding out what happened (2.10.0)
--
-- THE RULE THIS MODULE EXISTS TO ENFORCE
--
--   The game decides what is legal. The mod advises, presses, and reports.
--
-- Written after a session in which the mod refused a legal deployment
-- because the mod loader's drop zone knows nothing about Gana's "Deploy
-- anywhere on the map" - and the player's answer to that was the right
-- one: not "fix the drop zone", but "I want a general rule that works for
-- all pilot abilities and all weapons and items".
--
-- He is right, and the reason is structural. Every ability in this game
-- changes what is LEGAL:
--
--   Deploy_Anywhere  land outside the drop zone
--   Road_Runner      move through enemy units
--   Flying           move over anything
--   Freeze_Walk      stop on water, which freezes under you
--   Post_Move        move again after shooting
--   Shifty           one more tile after attacking
--   Youth_Move       three more movement on the first turn
--   Double_Shot      act twice if you did not move
--
-- and so does every new weapon, every item, every mission's own rules. A
-- mod that keeps its own model of legality is wrong once per ability,
-- forever, and the player finds each one by being stopped from playing.
--
-- So the model goes. What replaces it:
--
--   1. LEGALITY IS NEVER THE MOD'S CALL. A check that would block a press
--      becomes advice that is spoken before the press goes out anyway.
--      The game refuses what it wants to refuse.
--
--   2. CONSEQUENCE STILL EARNS A SECOND PRESS. "This mech will drown
--      there" is not the mod overruling the game - the game allows it, and
--      two mechs were lost that way in one session. A confirm step slows
--      a decision down without forbidding it.
--
--   3. EVERY ACTION IS READ BACK. Press, then watch something the game
--      controls - a reputation, a core count, a mech's tile, the number
--      still to place, a dialog closing - and say what actually happened.
--      Where nothing can be watched, say nothing rather than guess.
--
--   4. A POSITION THAT MIGHT BE WRONG IS TRIED SEVERAL WAYS. When the mod
--      has more than one idea where a button is, it presses each until
--      the watch says one worked. The UNDO MOVE probe and the Yes button
--      both arrived at this independently.
--
-- Two things are still the mod's business, and neither is legality:
--   * what the mod itself cannot do - "I cannot work out where that tile
--     is on screen" is about the mod, not about the rules;
--   * what the game has already said - "RESET USED" is the game's own
--     word for it, not the mod's opinion.
--
-- THE OTHER HALF OF THE RULE (2.10.8)
--
--   The mod must not DO what the game refuses, either.
--
-- The rule above was written one way round only - never forbid what the
-- game allows - and the hole in it cost him a turn:
--
--     18:41:48  Smoke Tile | Units in Smoke cannot attack or repair.
--     18:41:49  Weapon 1 pressed - selected pawn 0, game armed nil
--     18:41:49  game did not arm Weapon 1, starting targeting on pawn 0
--     18:41:49  SMOKE BLOCKING!
--     18:41:53  FireWeapon(6,2) index 1 on pawn 0
--     18:41:54  attack confirmed, Scarab (id 70) is gone from the board
--
-- His mech was standing in smoke. The game said so twice, declined to arm
-- the weapon, and the mod read that refusal, logged it, and went around it
-- - because it fires through Board:FireWeapon rather than through the
-- interface the refusal lives in. A Vek died that the game had not allowed
-- him to kill.
--
-- That is the same error as refusing a legal deployment, pointing the
-- other way. In both the mod substitutes its own idea of what may happen
-- for the game's. So:
--
--   * the game ALLOWING something is not the mod's to refuse;
--   * the game REFUSING something is not the mod's to grant.
--
-- The second one needs the game to be asked rather than modelled. "Is this
-- unit in smoke" is the mod keeping its own rulebook again, and the next
-- status effect breaks it. "Did the game arm the weapon when the player
-- asked for it" is the game's own answer, and it covers smoke, freezing,
-- a spent turn and anything added later.
--
-- rules_test.py holds the whole mod to this and fails the build if a new
-- refusal appears in an action path.

ITBAct = {}

local function say(t, interrupt)
	if ITBSpeech and ITBSpeech.say then ITBSpeech.say(t, interrupt) end
end

local function sayf(f, ...)
	if ITBSpeech and ITBSpeech.sayf then ITBSpeech.sayf(f, ...) end
end

local function log(f, ...)
	if LOGF then pcall(LOGF, f, ...) end
end

-- What is being confirmed right now, and since when.
local armed, armedAt, armedMsg = nil, 0, nil

--[[
	Ask for a second press before something whose CONSEQUENCE is bad.

	Never for legality - the game handles that. Returns true when the
	caller should stop and wait, false when the player has confirmed.
--]]
function ITBAct.confirmed(key, warning)
	if warning == nil or warning == "" then return false end

	local now = os.clock()
	if armed == key and (now - armedAt) <= 8 then
		armed, armedAt, armedMsg = nil, 0, nil
		return false
	end

	armed, armedAt, armedMsg = key, now, warning
	sayf("%s. Press Enter again to do it anyway.", warning)
	log("ITB Act: holding %s for confirmation - %s", tostring(key),
		tostring(warning))
	return true
end

function ITBAct.forget()
	armed, armedAt, armedMsg = nil, 0, nil
end

--[[
	DO A THING AND FIND OUT WHAT HAPPENED.

	    what      what to say before pressing, already in words
	    advice    spoken first and never blocking: the mod's opinion
	    confirm   a consequence worth a second press, or nil
	    key       what the confirm is about, so two different presses
	              cannot confirm each other
	    press     how to do it - one function, or a list of them to try
	              in turn until the watch says one worked
	    watch     returns something the GAME controls; compared before
	              and after
	    tookWhen  given (before, after), true when it worked. Defaults to
	              "it changed".
	    took      called when it worked
	    refused   said when the watch never moved, or nil to stay quiet
	    after     milliseconds to wait before looking. Default 900.
--]]
function ITBAct.attempt(a)
	if type(a) ~= "table" or a.press == nil then return false end

	if a.advice ~= nil and a.advice ~= "" then
		sayf("%s", a.advice)
	end

	if a.confirm ~= nil and ITBAct.confirmed(a.key or a.what, a.confirm) then
		return false
	end

	if a.what ~= nil and a.what ~= "" then sayf("%s", a.what) end

	local presses = a.press
	if type(presses) == "function" then presses = { presses } end

	local before = nil
	if type(a.watch) == "function" then
		local ok, v = pcall(a.watch)
		before = ok and v or nil
	end

	local tookWhen = a.tookWhen or function(b, c) return b ~= c end
	local wait = a.after or 900

	local n = 0
	local function step()
		n = n + 1
		local fn = presses[n]
		if fn == nil then
			--[[
				Out of ideas. The watch never moved, so nothing is claimed
				about what the game did or did not do.
			--]]
			log("ITB Act: %s - %d press(es) and nothing changed",
				tostring(a.what), #presses)
			if a.refused then say(a.refused, false) end
			return
		end

		log("ITB Act: %s - press %d of %d", tostring(a.what), n, #presses)
		pcall(fn)

		modApi:scheduleHook(wait, function()
			pcall(function()
				local after = nil
				if type(a.watch) == "function" then
					local ok, v = pcall(a.watch)
					after = ok and v or nil
				end

				local worked = false
				if a.watch == nil then
					-- Nothing to watch: one press, and no verdict either way.
					worked = true
				else
					local ok, v = pcall(tookWhen, before, after)
					worked = ok and v == true
				end

				if worked then
					log("ITB Act: %s - took on press %d (%s -> %s)",
						tostring(a.what), n, tostring(before), tostring(after))
					if a.took then pcall(a.took, before, after) end
					return
				end
				step()
			end)
		end)
	end

	step()
	return true
end

return ITBAct
