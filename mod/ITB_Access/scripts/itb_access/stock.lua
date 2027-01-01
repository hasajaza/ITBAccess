--[[
	Four numbers a player needs all the time: the reputation, the reactor cores
	that are in stock, the defense and the power of the grid. On the screen one
	look at the top is enough, in the lists of the mod they stand far down. So
	each has a key of its own that tells it at once, on every screen, also while
	a window or a battle covers the bar at the top.

	The names are those of the game. The combat simulation has a grid of its
	own; reputation and cores are there those of the campaign it is part of.
--]]
local A = ...
local B, C, G = A.board, A.campaign, A.game

local T = {}
A.stock = T

local function value(name, text)
	return (A.game_text("TipTitle_" .. name) or name) .. ": " .. text
end

local function owned()
	local map = C.map()
	return map and C.resources(map) or {}
end

-- The test of a mech has a grid too, always full, which the game does not show.
local function grid()
	local battle, map = B.now(), C.map()
	local at = battle and not battle.test and battle.grid_at ~= 0 and battle.grid_at or map and map.grid
	return at and C.grid(at) or nil
end

T.numbers = {
	{ id = "reputation", words = function()
		local count = owned().reputation
		return count and value("Reputation", count)
	end },
	{ id = "cores", words = function()
		local count = owned().cores
		return count and value("Cores", count)
	end },
	{ id = "defense", words = function()
		local g = grid()
		return g and value("GridDefense", A.text("percent_sign", g.defense))
	end },
	{ id = "power", words = function()
		local g = grid()
		return g and value("PowerGrid", A.text("of", g.power, g.most))
	end },
}

function T.running() return G.campaign_object() ~= nil end

function T.tell(number)
	A.speech.answer(number.words() or A.text("no_campaign"))
end
