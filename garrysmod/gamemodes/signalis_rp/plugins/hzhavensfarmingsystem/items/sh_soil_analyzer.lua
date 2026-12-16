ITEM.name = "Soil Analyzer"
ITEM.description = "Handheld scanner for soil NPK and moisture. Detailed readouts improve with Plants skill when the skill system is enabled."
ITEM.model = "models/props_lab/huladoll.mdl"
ITEM.category = "Farming"
ITEM.width = 1
ITEM.height = 1

ITEM.functions.Analyze = {
	name = "Analyze Soil",
	icon = "icon16/magnifier.png",
	OnCanRun = function(item)
		return not IsValid(item.entity)
	end,
	OnRun = function(item)
		local client = item.player
		local tr = client:GetEyeTrace()

		if not tr.Hit then
			client:Notify("Aim at soil inside a growing zone.")

			return false
		end

		if SERVER then
			ix.farm.AnalyzeSoilAt(client, tr.HitPos)
		end

		return false
	end,
}
