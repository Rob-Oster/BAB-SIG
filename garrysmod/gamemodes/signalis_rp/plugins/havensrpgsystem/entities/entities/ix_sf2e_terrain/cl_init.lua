include("shared.lua")

function ENT:Draw()
	if (!LocalPlayer():IsAdmin()) then
		return
	end

	local mins, maxs = self:GetCollisionBounds()
	local color = Color(200, 160, 60, 35)

	if ((tonumber(self:GetMoveMult()) or 2) >= 3) then
		color = Color(200, 80, 40, 40)
	end

	render.SetColorMaterial()
	render.DrawBox(self:GetPos(), self:GetAngles(), mins, maxs, color, true)
	render.DrawWireframeBox(self:GetPos(), self:GetAngles(), mins, maxs, Color(color.r, color.g, color.b, 180), true)

	local label = string.format("Terrain x%d (%s)", self:GetTerrainMultiplier(), self:GetTerrainTag() or "difficult")
	local ang = LocalPlayer():EyeAngles()
	ang:RotateAroundAxis(ang:Forward(), 90)
	ang:RotateAroundAxis(ang:Right(), 90)

	cam.Start3D2D(self:GetPos() + Vector(0, 0, maxs.z + 8), Angle(0, ang.y, 90), 0.15)
		draw.SimpleText(label, "DermaDefault", 0, 0, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	cam.End3D2D()
end
