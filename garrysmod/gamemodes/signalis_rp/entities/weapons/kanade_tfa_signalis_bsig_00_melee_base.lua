-- Shared melee base for BSig content-pack weapons (golden-sword style).
-- When dropped / spawned in world, draw WorldModel once.
-- When held, hide WorldModel and use WElements on the hand (avoids double models).

SWEP.Base 			= "tfa_melee_base"
DEFINE_BASECLASS(SWEP.Base)

SWEP.Author 		= "Kanade"
SWEP.PrintName 		= "BSig Melee"
SWEP.Spawnable 		= false
SWEP.AdminSpawnable = false
SWEP.Category 		= "Kanade's TFA Signalis"
SWEP.Pickupable 	= true

SWEP.ViewModel 		= "models/weapons/c_stunstick.mdl"
SWEP.WorldModel 	= "models/eternalis/items/weapons/fklr_sword.mdl"
SWEP.HoldType 		= "melee"

SWEP.ShowViewModel = false
SWEP.ShowWorldModel = false
SWEP.UseHands = true

SWEP.Primary.Attacks = {
	{
		["act"] = ACT_VM_MISSCENTER,
		["len"] = 50,
		["dir"] = Vector(15, 0, 5),
		["dmg"] = 70,
		["dmgtype"] = DMG_SLASH,
		["delay"] = 0.2,
		["spr"] = true,
		["snd"] = Sound("Weapon_Crowbar.Single"),
		["snd_delay"] = 0.1,
		["viewpunch"] = Angle(5, 5, 0),
		["end"] = 2,
		["hull"] = 15,
		["direction"] = "L",
		["hitflesh"] = Sound("Weapon_Melee_Sharp.Impact_Light"),
		["hitworld"] = Sound("Weapon_Melee.Impact_Concrete"),
		["combotime"] = 0
	}
}

-- Optional named bodygroups, e.g. { Blade = 1, Guard = 2, Grip = 1 }
SWEP.BsigBodygroups = nil

local function handElement(mdl, bodygroup)
	return {
		type = "Model",
		model = mdl,
		bone = "ValveBiped.Bip01_R_Hand",
		rel = "",
		pos = Vector(3, 1, 10),
		angle = Angle(180, 61.111, 3.332),
		size = Vector(1, 1, 1),
		color = Color(255, 255, 255, 255),
		surpresslightning = false,
		material = "",
		skin = 0,
		bodygroup = istable(bodygroup) and bodygroup or {}
	}
end

function SWEP:SetBsigModel(mdl)
	self.WorldModel = mdl
	self.WElements = {["knife"] = handElement(mdl)}
	self.VElements = {["knife"] = handElement(mdl)}
end

--- Apply SWEP.BsigBodygroups (name → value) onto an entity.
function SWEP:ApplyBsigBodygroups(ent)
	if (!IsValid(ent) or !istable(self.BsigBodygroups)) then
		return
	end

	for name, val in pairs(self.BsigBodygroups) do
		local id = tonumber(name)

		if (!id and ent.FindBodygroupByName) then
			id = ent:FindBodygroupByName(tostring(name))
		end

		if (id and id >= 0) then
			ent:SetBodygroup(id, math.floor(tonumber(val) or 0))
		end
	end
end

--- Resolve names → numeric ids into TFA element bodygroup tables (TFA only reads numeric keys).
function SWEP:SyncBsigBodygroupsToElements()
	if (!istable(self.BsigBodygroups)) then
		return
	end

	local function syncList(elements)
		if (!istable(elements)) then
			return
		end

		for _, el in pairs(elements) do
			if (!istable(el)) then
				continue
			end

			local ent = el.modelEnt or el.curmodel

			if (!IsValid(ent)) then
				continue
			end

			self:ApplyBsigBodygroups(ent)
			el.bodygroup = el.bodygroup or {}

			for name, val in pairs(self.BsigBodygroups) do
				local id = tonumber(name) or (ent.FindBodygroupByName and ent:FindBodygroupByName(tostring(name)))

				if (id and id >= 0) then
					el.bodygroup[id] = math.floor(tonumber(val) or 0)
				end
			end
		end
	end

	syncList(self.WElements)
	syncList(self.VElements)
end

function SWEP:Deploy(...)
	self:ApplyBsigBodygroups(self)

	if (CLIENT) then
		self:SyncBsigBodygroupsToElements()
	end

	if (BaseClass.Deploy) then
		return BaseClass.Deploy(self, ...)
	end

	return true
end

function SWEP:Think(...)
	if (CLIENT and istable(self.BsigBodygroups)) then
		self:SyncBsigBodygroupsToElements()
	end

	if (BaseClass.Think) then
		return BaseClass.Think(self, ...)
	end
end

function SWEP:DrawWorldModel(...)
	-- Unowned (spawn menu / dropped): single WorldModel draw.
	-- Owned: TFA WElements only (ShowWorldModel is false).
	if (!IsValid(self:GetOwner())) then
		local mdl = self.WorldModel

		if (isstring(mdl) and mdl != "") then
			if (self:GetModel() != mdl) then
				self:SetModel(mdl)
			end

			self:ApplyBsigBodygroups(self)
			self:DrawModel()
		end

		return
	end

	if (CLIENT) then
		self:SyncBsigBodygroupsToElements()
	end

	return BaseClass.DrawWorldModel(self, ...)
end

function SWEP:SmackEffect(trace, dmg)
	local vSrc = trace.StartPos
	local bFirstTimePredicted = IsFirstTimePredicted()
	local bHitWater = bit.band(util.PointContents(vSrc), MASK_WATER) ~= 0
	local bEndNotWater = bit.band(util.PointContents(trace.HitPos), MASK_WATER) == 0

	local trSplash = bHitWater and bEndNotWater and util.TraceLine({
		start = trace.HitPos,
		endpos = vSrc,
		mask = MASK_WATER
	}) or not (bHitWater or bEndNotWater) and util.TraceLine({
		start = vSrc,
		endpos = trace.HitPos,
		mask = MASK_WATER
	})

	if (trSplash and bFirstTimePredicted) then
		local data = EffectData()
		data:SetOrigin(trSplash.HitPos)
		data:SetScale(1)

		if (bit.band(util.PointContents(trSplash.HitPos), CONTENTS_SLIME) ~= 0) then
			data:SetFlags(1)
		end

		util.Effect("watersplash", data)
	end

	local dam, force, dt = dmg:GetBaseDamage(), dmg:GetDamageForce(), dmg:GetDamageType()

	if (trace.Hit and bFirstTimePredicted and (not trSplash)) then
		local data = EffectData()
		data:SetOrigin(trace.HitPos)
		data:SetStart(vSrc)
		data:SetSurfaceProp(trace.SurfaceProps)
		data:SetDamageType(dt)
		data:SetHitBox(trace.HitBox)
		data:SetEntity(trace.Entity)
		util.Effect("Impact", data)
	end

	dmg:SetDamage(dam)
	dmg:SetDamageForce(force)
end
