-- Legacy SWEP removed: use Tool Gun → Haven's Tools → CENT Spawner.
SWEP.PrintName = "CENT Spawner (use Tool Gun)"
SWEP.Author = "Haven"
SWEP.Spawnable = false
SWEP.AdminOnly = true
SWEP.Category = "Haven's Tools"
SWEP.DrawAmmo = false
SWEP.DrawCrosshair = false
SWEP.ViewModel = "models/weapons/c_toolgun.mdl"
SWEP.WorldModel = "models/weapons/w_toolgun.mdl"
SWEP.UseHands = true
SWEP.Primary.ClipSize = -1
SWEP.Primary.DefaultClip = -1
SWEP.Primary.Automatic = false
SWEP.Primary.Ammo = "none"
SWEP.Secondary.ClipSize = -1
SWEP.Secondary.DefaultClip = -1
SWEP.Secondary.Automatic = false
SWEP.Secondary.Ammo = "none"

function SWEP:PrimaryAttack()
end

function SWEP:SecondaryAttack()
end

function SWEP:Deploy()
	local owner = self:GetOwner()

	if (SERVER and IsValid(owner) and owner:IsPlayer()) then
		owner:Notify("Use the Tool Gun → Haven's Tools → CENT Spawner.")
		owner:StripWeapon(self:GetClass())

		if (owner:HasWeapon("gmod_tool")) then
			owner:SelectWeapon("gmod_tool")
			owner:ConCommand("gmod_tool haven_cent")
		end

	end

	return true
end
