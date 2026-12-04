-- ITB Access - panels that take over the screen (0.83.0)
--
-- A panel can open over a map or a mission without the mod knowing it
-- exists, and the module underneath keeps the arrow keys - so the panel is
-- unreachable. That happened with the island reward screen: "Perfect
-- Island! Select one free reward" appeared, and the island map carried on
-- moving between regions.
--
-- The panels are recognised by a heading the game draws, which is the one
-- thing every screen has. Adding an id here is enough to make the map or
-- the board stand aside, so the generic reader and the text browser can
-- take over.

ITBScreens = {}

-- Headings that mean "a panel is in front of everything else".
ITBScreens.PANEL_IDS = {
	"Reward_Title",          -- Perfect Island, choose a reward
	"Reward_Subheading",
	"Alert_Secured",         -- REGION SECURED
	"Island_Office",         -- the corporation's head office
	"Victory_Title",         -- mission results
	"Pod_Title",             -- a recovered pod
	"Escape_Title",          -- the game menu
	"Options_Title",
	"Hangar_Select",         -- squad selection
	"Hangar_Pilot",          -- pilot selection
	"Profile_Title",
	"Toggle_NewEquipment",   -- difficulty settings
	"Upgrade_Reactor",       -- the mech screen
	"Tutorial_Dismiss",      -- a tutorial tip
	"Tutorial_Combat_Title", -- the Combat Simulation offer
	--[[
		2.11.19: THE MISSION REWARDS WINDOW, WHICH NOTHING KNEW ABOUT.

		    "notice that the mod didn't have the option to press on this
		     message to continue, is this the problem?"

		It is the problem. His 06:22 log, in order:

		    06:22:35  ITB Tips: dismissed after 0 ms
		    06:22:35  new text burst: MISSION REWARDS | Every mission has
		              different potential rewards ... | Safeguard Valley
		              | REACTOR CORES ... | WARNING: Mi...
		    06:22:41  no panel for Region at the right, middle, upper
		    ... every region, the same, for the next twenty seconds
		    06:23:16  23 image(s) on this screen ...
		              img/ui/strategy/mission_tut.png

		The window was still being drawn when he reached the mech screen
		forty seconds later. It is modal: the map behind it takes no
		hover and no click, which is why no region panel has EVER been
		read on a first island, and why his three clicks on the mechs did
		nothing while the key press got through.

		Nothing recognised it because it is the other kind of tutorial
		window. A tip carries Tutorial_Dismiss, "(Click to Dismiss)", and
		ITBTips watches for exactly that string; this one has no dismiss
		line at all. It has the game's CONTINUE button instead, which the
		22:50 probe found drawn and usable while everything else was not:

		    victory_done label=Button_Victory_Done text="CONTINUE"
		    114 buttons, 114 with a rect, 1 drawn now, 1 of those usable
	--]]
	"Tutorial_Rewards",         -- MISSION REWARDS, with a CONTINUE button
	"Tutorial_Rewards_Cores",
	"Tutorial_Rewards_Power",
	"Tutorial_Rewards_Reputation",
	"Tutorial_Rewards_Difficulty",
	"Button_Confirm_Yes",    -- any confirmation
	"PilotNews_Promoted",    -- a pilot gaining a level and a skill
	"Button_Pilot_News_Done",
	"New_Profile_Title",     -- naming a new profile
	"New_Profile_Name",
	"Button_Create",
	"Store_BuyTitle",        -- the corporation's shop
	"Store_SellTitle",
	"Store_Purchase",
}

--[[
	Is a panel covering the screen right now? Returns its heading id too,
	so a caller can say what took over.
--]]
function ITBScreens.panelVisible()
	if ITBScreenText == nil then return nil end

	for _, id in ipairs(ITBScreens.PANEL_IDS) do
		if ITBScreenText.visible(id) then return id end
	end
	return nil
end

return ITBScreens
