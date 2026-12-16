ITEM.name = "Jukebox Kit"
ITEM.description = "A small portable jukebox kit. These are pretty expensive and rare, but they can pick up even extremely weak radio signals from a long way away and amplify them."
ITEM.category = "Media"
ITEM.model = "models/props_power_comp_electro/vega_108_stereo.mdl"
ITEM.width = 2
ITEM.height = 2
ITEM.exRender = true
ITEM.iconCam = {
	pos = Vector(79.82, 2.05, 91.56),
	ang = Angle(48.22, 179.96, 0),
	fov = 13.75
}

ITEM.functions.Deploy = {
	name = "Deploy Jukebox",
	tip = "Place a jukebox in the world",
	icon = "icon16/wrench.png",
	OnRun = function(item)
		local client = item.player
		if not IsValid(client) then return false end

		if SERVER then
			if not ix.havenMedia.IsMusicStaff(client) and not client:IsAdmin() then
				ix.havenMedia.Toast(client, "Only staff can deploy jukeboxes.")
				return false
			end

			local trace = client:GetEyeTrace()
			if not trace.Hit then
				ix.havenMedia.Toast(client, "Look at a valid surface.")
				return false
			end

			local ent = ents.Create("ix_haven_jukebox")
			if not IsValid(ent) then
				return false
			end

			ent:SetPos(trace.HitPos + trace.HitNormal * 8)
			ent:SetAngles(Angle(0, client:EyeAngles().y + 180, 0))
			ent:Spawn()
			ent:Activate()

			local phys = ent:GetPhysicsObject()
			if IsValid(phys) then
				phys:EnableMotion(false)
			end

			ix.havenMedia.Toast(client, "Jukebox deployed.")
			return true
		end

		return false
	end
}
