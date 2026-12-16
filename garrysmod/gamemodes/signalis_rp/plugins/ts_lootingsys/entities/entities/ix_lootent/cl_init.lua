
include("shared.lua")

ENT.PopulateEntityInfo = true

function ENT:OnPopulateEntityInfo(tooltip)
	local toolDisplay = self:GetToolDisplayAttribute()
	local descAttribute = self:GetDescAttribute()

	local title = tooltip:AddRow("name")
	title:SetImportant()
	title:SetText(toolDisplay.displayName)
	title:SetBackgroundColor(ix.config.Get("color"))
	title:SizeToContents()

	if (descAttribute.description != "") then
		local description = tooltip:AddRow("description")
		description:SetText(descAttribute.description)
		description:SizeToContents()
	end
end
