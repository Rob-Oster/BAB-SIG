AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

function ENT:Initialize()
	self:SetModel("models/hunter/blocks/cube025x025x025.mdl")
	self:SetMaterial("models/debug/debugwhite")
	self:SetColor(Color(180, 140, 60, 40))
	self:SetRenderMode(RENDERMODE_TRANSCOLOR)
	self:PhysicsInit(SOLID_VPHYSICS)
	self:SetMoveType(MOVETYPE_NONE)
	self:SetSolid(SOLID_BBOX)
	self:SetCollisionGroup(COLLISION_GROUP_IN_VEHICLE)
	self:SetTrigger(true)
	self:DrawShadow(false)

	if (self:GetMoveMult() < 2) then
		self:SetMoveMult(2)
	end

	if (self:GetTerrainTag() == "") then
		self:SetTerrainTag("difficult")
	end

	-- Default footprint ~10 ft cube; editors can scale the entity.
	local mins = Vector(-60, -60, 0)
	local maxs = Vector(60, 60, 72)
	self:SetCollisionBounds(mins, maxs)

	local phys = self:GetPhysicsObject()

	if (IsValid(phys)) then
		phys:EnableMotion(false)
	end
end

function ENT:KeyValue(key, value)
	key = string.lower(tostring(key or ""))

	if (key == "movemult" or key == "mult") then
		self:SetMoveMult(tonumber(value) or 2)
	elseif (key == "tag" or key == "terrain") then
		self:SetTerrainTag(tostring(value or "difficult"))
	end
end

