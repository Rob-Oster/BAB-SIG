--- Registered on both realms so Helix chat autocomplete lists them for admins.
local rpg = ix.haven.rpg

function PLUGIN:RegisterSf2eSheetCommands()
	if (self._havenRpgSheetCmdRegistered) then
		return
	end

	self._havenRpgSheetCmdRegistered = true

	ix.command.Add("RpgMenu", {
		description = "Open the SF2e sheet inspector for a player. Defaults to yourself.",
		adminOnly = true,
		arguments = {bit.bor(ix.type.player, ix.type.optional)},
		alias = {"SheetInspect", "Sf2eSheet"},
		OnRun = function(command, client, target)
			target = target or client

			if (!IsValid(target) or !target:IsPlayer()) then
				return "Invalid player."
			end

			if (!target:GetCharacter()) then
				return "That player has no character."
			end

			rpg.SendSheetInspect(client, target)
		end
	})

	ix.command.Add("Sheet", {
		description = "Show a compact summary of your SF2e sheet in chat.",
		OnRun = function(command, client)
			local character = client:GetCharacter()

			if (!character) then
				return "@charNoExist"
			end

			if (!rpg.IsSheetComplete(character)) then
				return "You have no sheet yet. Use /respec to build one."
			end

			local classDef = rpg.GetClassDef(character)
			local budget = rpg.GetBuildBudget(rpg.GetLevel(character), character:GetData(rpg.DATA_CLASS))

			return string.format(
				"Level %d %s | HP %d | AC %d | Speed %dft | Perception %+d | XP %d/%d",
				rpg.GetLevel(character),
				classDef and classDef.name or "Unclassed",
				rpg.GetMaxHitPoints(character),
				rpg.GetArmorClass(character),
				rpg.GetSpeedFeet(character),
				rpg.GetPerceptionModifier(character),
				rpg.GetXp(character),
				rpg.XpToNextLevel(budget.level)
			)
		end
	})
end
