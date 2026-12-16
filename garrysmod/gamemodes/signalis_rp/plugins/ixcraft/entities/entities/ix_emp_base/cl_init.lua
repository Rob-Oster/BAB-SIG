include("shared.lua")

ENT.PopulateEntityInfo = true

function ENT:OnShouldPopulateEntityInfo()
	local client = LocalPlayer()
	local shooter = self.GetShooter and self:GetShooter() or nil

	if (IsValid(client) and IsValid(shooter) and shooter == client) then
		return false
	end

	return true
end

function ENT:OnPopulateEntityInfo(tooltip)
	local client = LocalPlayer()
	local shooter = self.GetShooter and self:GetShooter() or nil

	-- Active gunner already has the gred HUD — skip our tip.
	if (IsValid(client) and IsValid(shooter) and shooter == client) then
		return
	end

	if (self:GetDeconstructing()) then
		if (ix.buildmode and ix.buildmode.PopulateBuildableDeconstructTooltip) then
			ix.buildmode.PopulateBuildableDeconstructTooltip(tooltip, self)
		end

		return
	end

	if (ix.buildmode and ix.buildmode.PopulateEmplacementStatusTooltip) then
		ix.buildmode.PopulateEmplacementStatusTooltip(tooltip, self)
	end
end
