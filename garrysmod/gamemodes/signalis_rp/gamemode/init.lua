
AddCSLuaFile("cl_init.lua")
DeriveGamemode("helix")

-- Server browser label (History / Internet). Must not use Helix's "IX: ..." format.
function GM:GetGameDescription()
	return "BABYLON"
end

function GM:PlayerFootstep(ply, pos, foot, sound, volume, filter)
    return true
end

