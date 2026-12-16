if (!CLIENT) then
	return
end

local CATEGORY = "Haven's Tools"

local MODES = {
	haven_cent = true,
	haven_combat = true,
	haven_cent_mover = true,
	haven_mass_insanity = true
}

language.Add("tool.haven_cent.name", "CENT Spawner")
language.Add("tool.haven_cent.desc", "Spawn Haven CENT presets. Click and drag to set facing.")
language.Add("tool.haven_cent.left", "Click-drag on the world: place + face direction")
language.Add("tool.haven_cent.right", "Open CENT creator (aimed CENT if any)")
language.Add("tool.haven_cent.reload", "Refresh preset list")

language.Add("tool.haven_combat.name", "SF2e Combat")
language.Add("tool.haven_combat.desc", "Start fights, pull combatants, or end encounters.")
language.Add("tool.haven_combat.left", "Use the selected combat mode on your aim target")
language.Add("tool.haven_combat.right", "Cycle mode (Pull / Start / End)")
language.Add("tool.haven_combat.reload", "Reset to Pull into combat")

language.Add("tool.haven_cent_mover.name", "CENT Controller")
language.Add("tool.haven_cent_mover.desc", "Possess CENTs and control them in combat from their perspective.")
language.Add("tool.haven_cent_mover.left", "Possess / release the aimed CENT")
language.Add("tool.haven_cent_mover.right", "Click-drag: place the controlled (or aimed) CENT and set facing")
language.Add("tool.haven_cent_mover.reload", "Hold R while possessing to raise/lower; otherwise toggle Speed budget")

language.Add("tool.haven_mass_insanity.name", "The Mass Insanity Gun")
language.Add("tool.haven_mass_insanity.desc", "A toolgun for applying sanity effects to a large group of people at the same time, as well as clearing them.")
language.Add("tool.haven_mass_insanity.left", "Left click to copy your own sanity settings to everyone within range.")
language.Add("tool.haven_mass_insanity.right", "Right click to clear the sanity effects of everyone within range.")

hook.Add("AddToolMenuCategories", "ixSf2eHavenToolsCategory", function()
	spawnmenu.AddToolCategory("Main", CATEGORY, CATEGORY)
end)

local function addOption(mode, build)
	spawnmenu.AddToolMenuOption(
		"Main",
		CATEGORY,
		mode,
		"#tool." .. mode .. ".name",
		"gmod_tool " .. mode,
		mode,
		build
	)
end

hook.Add("PopulateToolMenu", "ixSf2eHavenToolsMenu", function()
	local gmodTool = weapons.GetStored("gmod_tool")
	local tools = gmodTool and gmodTool.Tool or {}

	addOption("haven_cent", tools.haven_cent and tools.haven_cent.BuildCPanel)
	addOption("haven_combat", tools.haven_combat and tools.haven_combat.BuildCPanel)
	addOption("haven_cent_mover", tools.haven_cent_mover and tools.haven_cent_mover.BuildCPanel)
	addOption("haven_mass_insanity", tools.haven_mass_insanity and tools.haven_mass_insanity.BuildCPanel)
end)

-- Match Haven's Farming: refresh toolgun instances, then let the default ActivateTool run.
-- Tool Gun itself comes from pet flags / loadout — we do not Give it here.
local activateTool = spawnmenu.ActivateTool

function spawnmenu.ActivateTool(mode, noCommand)
	if (MODES[mode]) then
		local rpg = ix.haven and ix.haven.rpg

		if (rpg and rpg.RefreshToolgun) then
			rpg.RefreshToolgun(LocalPlayer())
		end

		RunConsoleCommand("ix_sf2e_refresh_toolgun")
	end

	if (activateTool) then
		return activateTool(mode, noCommand)
	end
end

hook.Add("InitPostEntity", "ixSf2eHavenToolsMenuReload", function()
	timer.Simple(1, function()
		local rpg = ix.haven and ix.haven.rpg

		if (rpg and rpg.RefreshToolgun and IsValid(LocalPlayer())) then
			rpg.RefreshToolgun(LocalPlayer())
		end

		RunConsoleCommand("spawnmenu_reload")
	end)
end)
