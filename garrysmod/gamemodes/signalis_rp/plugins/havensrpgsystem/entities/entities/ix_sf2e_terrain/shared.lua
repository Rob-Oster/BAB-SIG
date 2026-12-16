ENT.Type = "anim"
ENT.Base = "base_gmodentity"
ENT.PrintName = "SF2e Terrain Volume"
ENT.Author = "Haven"
ENT.Category = "Haven SF2e"
ENT.Spawnable = true
ENT.AdminOnly = true
ENT.RenderGroup = RENDERGROUP_TRANSLUCENT

function ENT:SetupDataTables()
	self:NetworkVar("Int", 0, "MoveMult") -- 2 = difficult, 3 = greater difficult
	self:NetworkVar("String", 0, "TerrainTag")
end

function ENT:GetTerrainMultiplier()
	local mult = tonumber(self:GetMoveMult()) or 2

	return math.max(1, math.min(4, mult))
end

function ENT:ContainsPoint(pos)
	if (!pos) then
		return false
	end

	local localPos = self:WorldToLocal(pos)
	local mins, maxs = self:GetCollisionBounds()

	return localPos.x >= mins.x and localPos.x <= maxs.x
		and localPos.y >= mins.y and localPos.y <= maxs.y
		and localPos.z >= mins.z and localPos.z <= maxs.z
end
