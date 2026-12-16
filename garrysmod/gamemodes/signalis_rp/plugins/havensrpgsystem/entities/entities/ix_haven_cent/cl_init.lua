include("shared.lua")

ENT.PopulateEntityInfo = true

local PERSISTENT_ACTION_COLOR = Color(255, 140, 0)
local EMERGENT_ACTION_COLOR = Color(255, 0, 0)

--- While possessing this CENT, Helix's short look-trace always hits our own body.
function ENT:OnShouldPopulateEntityInfo()
	local rpg = ix.haven and ix.haven.rpg
	local ply = LocalPlayer()

	if (rpg and rpg.GetPossessedCent and rpg.GetPossessedCent(ply) == self) then
		return false
	end

	return true
end

local function styleActionRow(row, tooltip, color, maxWidth)
	if (!IsValid(row)) then
		return
	end

	-- Match Helix / character tooltip body sizing (not the smaller SF2e menu fonts).
	row:SetFont("ixSmallFont")
	row:SetTextColor(color)

	if (!(tooltip.IsMinimal and tooltip:IsMinimal())) then
		row:SetBackgroundColor(Color(0, 0, 0, 0))
	end

	if (maxWidth) then
		row:SetMaxWidth(maxWidth)
	end
end

function ENT:OnPopulateEntityInfo(tooltip)
	local client = LocalPlayer()
	local maxWidth = math.floor(ScrW() * 0.5)
	local style = ix.haven and ix.haven.rpgUI and ix.haven.rpgUI.StyleHelixTooltip

	if (isfunction(style)) then
		style(tooltip)
	elseif (tooltip.SetBackgroundColor) then
		tooltip:SetBackgroundColor(Color(18, 22, 30, 252))
	end

	local name = tooltip:AddRow("name")
	name:SetImportant() -- Helix ixSmallTitleFont (same as characters / items)
	name:SetText(self:GetDisplayNameFor(client))
	name:SetBackgroundColor(ix.config.Get("color"))
	name:SetMaxWidth(maxWidth)
	name:SizeToContents()

	local anchor = "name"
	local emergent = self:GetEmergentAction()
	local persistent = self:GetPersistentAction()

	if (isstring(emergent) and emergent != "") then
		local row = tooltip:AddRowAfter(anchor, "havenEmergentAction")
		row:SetText(emergent)
		styleActionRow(row, tooltip, EMERGENT_ACTION_COLOR, maxWidth)
		row:SizeToContents()
		anchor = "havenEmergentAction"
	end

	if (isstring(persistent) and persistent != "") then
		local row = tooltip:AddRowAfter(anchor, "havenPersistentAction")
		row:SetText(persistent)
		styleActionRow(row, tooltip, PERSISTENT_ACTION_COLOR, maxWidth)
		row:SizeToContents()
		anchor = "havenPersistentAction"
	end

	local custom = self:GetCustomInfo()

	if (isstring(custom) and custom != "") then
		local row = tooltip:AddRowAfter(anchor, "centCustomInfo")
		row:SetFont("ixSmallFont")
		row:SetText(custom)
		row:SetMaxWidth(maxWidth)
		row:SizeToContents()
		anchor = "centCustomInfo"
	end

	local descriptionText = self:GetCentDesc()

	if (isstring(descriptionText) and descriptionText != "") then
		local description = tooltip:AddRowAfter(anchor, "description")
		description:SetFont("ixSmallFont")
		description:SetText(descriptionText)
		description:SetMaxWidth(math.floor(ScrW() * 0.25))
		description:SizeToContents()
	end
end

function ENT:ClearClientWeaponAttModels()
	for _, entry in ipairs(self.ClientWeaponAttModels or {}) do
		if (IsValid(entry.model)) then
			entry.model:Remove()
		end
	end

	self.ClientWeaponAttModels = {}
end

function ENT:ClearClientWeaponModel()
	self:ClearClientWeaponAttModels()

	if (IsValid(self.ClientWeaponModel)) then
		self.ClientWeaponModel:Remove()
	end

	self.ClientWeaponModel = nil
	self.ClientWeaponModelPath = nil
	self.ClientWeaponClass = nil
	self.ClientWeaponBonemerge = nil
	self.ClientWeaponIsArc9 = nil
	self.ClientWeaponRootDist = nil
end

--- Pose MirrorVMWM / viewmodel-style guns like ARC9 SetupModel (idle sequence + WM scale).
--- Playback stays at 0. Advancing a clientside worldmodel for hours walks its root bone off the hand.
local function poseArc9WorldModel(prop, class, hold)
	if (!IsValid(prop)) then
		return
	end

	local seq = prop:LookupSequence("idle")

	if (seq < 0) then
		seq = prop:LookupSequence("idle_uncycled")
	end

	if (seq < 0) then
		local stored = weapons.GetStored(class)

		if (istable(stored) and istable(stored.Animations) and istable(stored.Animations.idle)) then
			local source = stored.Animations.idle.Source

			if (istable(source)) then
				source = source[1]
			end

			if (isstring(source)) then
				seq = prop:LookupSequence(source)
			elseif (isnumber(source)) then
				seq = source
			end
		end
	end

	if (seq and seq >= 0 and prop:GetSequence() != seq) then
		prop:ResetSequence(seq)
	end

	prop:SetCycle(0)
	prop:SetPlaybackRate(0)

	local scale = tonumber(hold and hold.scale) or 1

	if (scale != 1) then
		local mat = Matrix()
		mat:Scale(Vector(scale, scale, scale))
		prop:EnableMatrix("RenderMultiply", mat)
	else
		prop:DisableMatrix("RenderMultiply")
	end
end

--- Resolve an ARC9 attachment id to a model path. Mag/grip bodygroups often have no Model.
local function resolveArc9AttModel(attId, wm)
	if (!isstring(attId) or attId == "" or !ARC9 or !ARC9.GetAttTable) then
		return nil
	end

	local atttbl = ARC9.GetAttTable(attId)

	if (!istable(atttbl)) then
		return nil
	end

	-- DropMagazineModel is not a drawn attachment — skip those (UPLP default AK mag).
	if (wm and isstring(atttbl.WorldModel) and atttbl.WorldModel != "") then
		return atttbl.WorldModel, atttbl
	end

	if (isstring(atttbl.Model) and atttbl.Model != "") then
		return atttbl.Model, atttbl
	end

	return nil, atttbl
end

local ARC9_BONE_ONE = Vector(1, 1, 1)
local ARC9_BONE_ZERO = Vector(0, 0, 0)

--- Apply ARC9 AttachmentElements bodygroups for default Installed atts (UPLP mag/grip meshes).
--- Mag atts with a Model activate elements like "uplp_ar15_mag" that hide the built-in mag BG.
local function applyArc9DefaultBodygroups(prop, class)
	if (!IsValid(prop)) then
		return
	end

	local stored = weapons.GetStored(class) or weapons.GetStored(string.lower(class or ""))

	if (!istable(stored)) then
		return
	end

	if (isstring(stored.DefaultBodygroups)) then
		prop:SetBodyGroups(stored.DefaultBodygroups)
	end

	if (stored.DefaultSkin) then
		prop:SetSkin(stored.DefaultSkin)
	end

	if (!istable(stored.Attachments)) then
		return
	end

	local elements = istable(stored.AttachmentElements) and stored.AttachmentElements or {}

	for _, slot in ipairs(stored.Attachments) do
		if (!istable(slot)) then
			continue
		end

		local attId = slot.Installed or slot.DefaultInstalled

		if (!isstring(attId) or attId == "") and isstring(slot.Integral) then
			attId = slot.Integral
		end

		if (!isstring(attId) or attId == "" or !ARC9 or !ARC9.GetAttTable) then
			continue
		end

		local atttbl = ARC9.GetAttTable(attId)

		if (!istable(atttbl)) then
			continue
		end

		local keys = {attId}

		if (istable(atttbl.ActivateElements)) then
			for _, ele in ipairs(atttbl.ActivateElements) do
				keys[#keys + 1] = ele
			end
		end

		if (istable(slot.InstalledElements)) then
			for _, ele in ipairs(slot.InstalledElements) do
				keys[#keys + 1] = ele
			end
		end

		for _, key in ipairs(keys) do
			local ele = elements[key]

			if (!istable(ele) or !istable(ele.Bodygroups)) then
				continue
			end

			for _, bg in ipairs(ele.Bodygroups) do
				if (istable(bg) and bg[1] != nil and bg[2] != nil) then
					prop:SetBodygroup(tonumber(bg[1]) or 0, tonumber(bg[2]) or 0)
				end
			end

			if (ele.Skin) then
				prop:SetSkin(ele.Skin)
			end
		end
	end
end

--- ARC9 DoBodygroups / GetHiddenBones: scale HideBones (e.g. "fakemag") to zero in third person.
--- Without this PolyArms shows the reload fake-mag on top of the real mag bodygroup.
local function applyArc9HideBones(prop, class)
	if (!IsValid(prop)) then
		return
	end

	local stored = weapons.GetStored(class) or weapons.GetStored(string.lower(class or ""))

	if (!istable(stored)) then
		return
	end

	local boneCount = prop:GetBoneCount() or 0

	for i = 0, boneCount - 1 do
		prop:ManipulateBoneScale(i, ARC9_BONE_ONE)
	end

	local hideBones = stored.HideBones

	if (!istable(hideBones)) then
		return
	end

	for _, boneName in ipairs(hideBones) do
		if (!isstring(boneName) or boneName == "") then
			continue
		end

		-- Skip commented-style leftovers if a pack ever leaves junk in the table.
		if (string.StartWith(boneName, "--")) then
			continue
		end

		local boneId = prop:LookupBone(boneName)

		if (boneId) then
			prop:ManipulateBoneScale(boneId, ARC9_BONE_ZERO)
		end
	end
end

--- MirrorVMWM third-person base is ViewModel / WorldModelMirror (ARC9 SetupModel), not WorldModel.
local function resolveArc9DrawModel(class, fallback)
	local stored = weapons.GetStored(class) or weapons.GetStored(string.lower(class or ""))

	if (!istable(stored)) then
		return fallback
	end

	if (stored.MirrorVMWM) then
		local mirrored = stored.WorldModelMirror or stored.ViewModel

		if (isstring(mirrored) and mirrored != "" and mirrored != "models/error.mdl") then
			return mirrored
		end
	end

	return fallback
end

--- Build ClientsideModels for default/installed ARC9 attachments that have a Model.
function ENT:EnsureClientWeaponAttachments(class, hold)
	self:ClearClientWeaponAttModels()

	local stored = weapons.GetStored(class) or weapons.GetStored(string.lower(class or ""))

	if (!istable(stored) or !istable(stored.Attachments) or !ARC9 or !ARC9.GetAttTable) then
		return
	end

	local wmScale = tonumber(hold and hold.scale) or 1
	self.ClientWeaponAttModels = {}

	for _, slot in ipairs(stored.Attachments) do
		if (!istable(slot) or slot.NoDraw or slot.Hidden or slot.StickerModel) then
			continue
		end

		-- Packs usually set Installed / DefaultInstalled on the SWEP table for stock mags etc.
		local attId = slot.Installed or slot.DefaultInstalled

		if (!isstring(attId) or attId == "") and isstring(slot.Integral) then
			attId = slot.Integral
		end

		if (!isstring(attId) or attId == "") then
			continue
		end

		local modelPath, atttbl = resolveArc9AttModel(attId, true)

		-- UPLP default mag/grip are bodygroups on the VM — no separate Model.
		if (!modelPath or !istable(atttbl)) then
			continue
		end

		local attProp = ClientsideModel(modelPath)

		if (!IsValid(attProp)) then
			continue
		end

		attProp:SetNoDraw(true)

		local slotScale = tonumber(slot.Scale) or 1
		local attScale = (tonumber(atttbl.Scale) or 1) * slotScale * wmScale

		if (attScale != 1) then
			local mat = Matrix()
			mat:Scale(Vector(attScale, attScale, attScale))
			attProp:EnableMatrix("RenderMultiply", mat)
		end

		if (atttbl.ModelSkin) then
			attProp:SetSkin(atttbl.ModelSkin)
		end

		if (atttbl.ModelBodygroups) then
			attProp:SetBodyGroups(atttbl.ModelBodygroups)
		end

		self.ClientWeaponAttModels[#self.ClientWeaponAttModels + 1] = {
			model = attProp,
			bone = slot.Bone,
			pos = slot.Pos or vector_origin,
			ang = slot.Ang or angle_zero,
			slotScale = slotScale,
			-- PolyArms stocks/grips use large ModelOffset (~9–11u); without it parts float.
			modelOffset = atttbl.ModelOffset,
			modelAngleOffset = atttbl.ModelAngleOffset,
			boneMerge = atttbl.BoneMerge == true
		}
	end
end

--- ARC9 GetAttachmentPos for a part parented to the gun model (not WMBase / hand).
--- Matches necoarctic/ARC-9 cl_model.lua: Y-negate slot pos, then ModelOffset on final axes.
local function arc9PosOnGun(gun, boneName, offsetPos, offsetAng, wmScale, modelOffset, modelAngleOffset, slotScale)
	if (!IsValid(gun)) then
		return nil
	end

	offsetPos = offsetPos or vector_origin
	offsetAng = offsetAng or angle_zero
	wmScale = tonumber(wmScale) or 1
	slotScale = tonumber(slotScale) or 1

	local bpos, bang = gun:GetPos(), gun:GetAngles()

	if (isstring(boneName) and boneName != "") then
		local bone = gun:LookupBone(boneName)

		if (bone) then
			local matrix = gun:GetBoneMatrix(bone)

			if (matrix) then
				bpos = matrix:GetTranslation()
				bang = matrix:GetAngles()
			end
		end
	end

	local scaled = Vector(offsetPos.x, offsetPos.y, offsetPos.z) * wmScale
	local apos = LocalToWorld(Vector(scaled.x, -scaled.y, scaled.z), bang, bpos, bang)

	if (isangle(modelAngleOffset)) then
		offsetAng = Angle(
			offsetAng.p + modelAngleOffset.p,
			offsetAng.y + modelAngleOffset.y,
			offsetAng.r + modelAngleOffset.r
		)
	end

	local aang = Angle(bang.p, bang.y, bang.r)
	local forward, right, up = aang:Forward(), aang:Right(), aang:Up()
	aang:RotateAroundAxis(forward, offsetAng.r)
	aang:RotateAroundAxis(right, offsetAng.p)
	aang:RotateAroundAxis(up, offsetAng.y)

	if (isvector(modelOffset)) then
		local moffset = Vector(modelOffset.x, modelOffset.y, modelOffset.z) * slotScale * wmScale
		apos = apos + aang:Forward() * moffset.x + aang:Right() * moffset.y + aang:Up() * moffset.z
	end

	return apos, aang
end

function ENT:EnsureClientWeaponModel(modelPath, class)
	if (!isstring(modelPath) or modelPath == "") then
		self:ClearClientWeaponModel()
		return nil
	end

	-- PolyArms / ARC9 MirrorVMWM: always draw the viewmodel, even if NW sent WorldModel.
	modelPath = resolveArc9DrawModel(class, modelPath) or modelPath

	if (IsValid(self.ClientWeaponModel) and self.ClientWeaponModelPath == modelPath and self.ClientWeaponClass == class and self.ClientWeaponPoseVersion == 2) then
		return self.ClientWeaponModel
	end

	self:ClearClientWeaponModel()

	local prop = ClientsideModel(modelPath)

	if (!IsValid(prop)) then
		return nil
	end

	prop:SetNoDraw(true)
	prop:DrawShadow(true)
	prop:SetMoveType(MOVETYPE_NONE)
	prop:SetSolid(SOLID_NONE)
	prop:SetNotSolid(true)

	local rpg = ix.haven and ix.haven.rpg
	local hold = rpg and rpg.GetWeaponHoldOffset and rpg.GetWeaponHoldOffset(class) or nil
	local stored = weapons.GetStored(class) or weapons.GetStored(string.lower(class or ""))
	local isArc9 = istable(stored) and (stored.ARC9 or stored.MirrorVMWM or hold and hold.style == "arc9" and hold.preferManual)
	local canMerge = prop:LookupBone("ValveBiped.Bip01_R_Hand") != nil
		or prop:LookupBone("ValveBiped.Weapon_bone") != nil
		or prop:LookupBone("ValveBiped.Bip01_R_Forearm") != nil

	-- ARC9 / ArcCW / TFA publish WorldModelOffset — those must use manual hold pose.
	-- HL2 and other biped worldmodels use engine bonemerge (how players/NPCs hold guns).
	local useBonemerge = canMerge and !(hold and hold.preferManual) and !isArc9

	if (useBonemerge) then
		prop:SetParent(self)
		prop:AddEffects(bit.bor(EF_BONEMERGE, EF_BONEMERGE_FASTCULL))
		prop:SetLocalPos(vector_origin)
		prop:SetLocalAngles(angle_zero)
	elseif (isArc9 or (hold and hold.style == "arc9")) then
		poseArc9WorldModel(prop, class, hold)
		applyArc9DefaultBodygroups(prop, class)
		self:EnsureClientWeaponAttachments(class, hold)
	end

	self.ClientWeaponModel = prop
	self.ClientWeaponModelPath = modelPath
	self.ClientWeaponClass = class
	self.ClientWeaponBonemerge = useBonemerge
	self.ClientWeaponIsArc9 = isArc9 and true or false
	self.ClientWeaponPoseVersion = 2

	return prop
end

function ENT:DrawClientWeaponAttachments(gun, hold)
	if (!IsValid(gun)) then
		return
	end

	local wmScale = tonumber(hold and hold.scale) or 1

	for _, entry in ipairs(self.ClientWeaponAttModels or {}) do
		local att = entry.model

		if (!IsValid(att)) then
			continue
		end

		if (entry.boneMerge) then
			if (att:GetParent() != gun) then
				att:SetParent(gun)
				att:AddEffects(EF_BONEMERGE)
			end

			att:DrawModel()
			continue
		end

		local pos, ang = arc9PosOnGun(
			gun,
			entry.bone,
			entry.pos,
			entry.ang,
			wmScale,
			entry.modelOffset,
			entry.modelAngleOffset,
			entry.slotScale
		)

		if (!pos) then
			continue
		end

		att:SetPos(pos)
		att:SetAngles(ang)
		att:SetRenderOrigin(pos)
		att:SetRenderAngles(ang)
		att:SetupBones()
		att:DrawModel()
	end
end

--- Draw held worldmodel: bonemerge when possible, otherwise SWEP hold offset on the right hand.
function ENT:DrawCentWeapon()
	if (self:GetNW2Bool("ixCentDead", false) or self:Health() <= 0) then
		self:ClearClientWeaponModel()
		return
	end

	local rpg = ix.haven and ix.haven.rpg
	local class = self:GetNW2String("ixCentWeaponClass", "")
	local modelPath = self:GetNW2String("ixCentWeaponModel", "")

	-- Client-side resolve if the server couldn't map the class (addon only on clients, etc.).
	if (modelPath == "" and class != "" and rpg and rpg.ResolveWeaponWorldModel) then
		modelPath = rpg.ResolveWeaponWorldModel(class) or ""
	end

	if (class != "") then
		modelPath = resolveArc9DrawModel(class, modelPath) or modelPath
	end

	if (modelPath == "") then
		self:ClearClientWeaponModel()
		return
	end

	local prop = self:EnsureClientWeaponModel(modelPath, class)

	if (!IsValid(prop)) then
		return
	end

	self:SetupBones()

	if (self.ClientWeaponBonemerge) then
		-- Clientside bonemerge walks off the parent over long sessions. Pin it every draw.
		if (prop:GetParent() != self) then
			prop:SetParent(self)
			prop:AddEffects(bit.bor(EF_BONEMERGE, EF_BONEMERGE_FASTCULL))
		end

		prop:SetLocalPos(vector_origin)
		prop:SetLocalAngles(angle_zero)
		prop:SetPlaybackRate(0)
		prop:SetCycle(0)

		if (prop:GetPos():DistToSqr(self:GetPos()) > (48 * 48)) then
			self:ClearClientWeaponModel()
			return
		end

		prop:DrawModel()
		return
	end

	local bone = self:LookupBone("ValveBiped.Bip01_R_Hand")
		or self:LookupBone("ValveBiped.Anim_Attachment_RH")

	if (!bone) then
		return
	end

	local matrix = self:GetBoneMatrix(bone)

	if (!matrix) then
		return
	end

	local hold = (rpg and rpg.GetWeaponHoldOffset and rpg.GetWeaponHoldOffset(class))
		or {pos = Vector(0, 0, 0), ang = Angle(-5, 0, 180), scale = 1, style = "arc9"}

	local bonePos = matrix:GetTranslation()
	local boneAng = matrix:GetAngles()
	local pos, ang

	if (rpg and rpg.ApplyWeaponHoldOffset) then
		pos, ang = rpg.ApplyWeaponHoldOffset(bonePos, boneAng, hold)
	else
		pos, ang = LocalToWorld(hold.pos, hold.ang, bonePos, boneAng)
	end

	-- Possession aim pitch (body stays yaw-only when not flying).
	local pitch = tonumber(self:GetNW2Float("ixCentWeaponPitch", 0)) or 0

	if (pitch != 0) then
		ang:RotateAroundAxis(ang:Right(), pitch)
	end

	-- Keep ARC9 idle pose alive so mag/attachment bones stay on the gun.
	if (self.ClientWeaponIsArc9) then
		poseArc9WorldModel(prop, class, hold)
	else
		local scale = tonumber(hold.scale) or 1

		if (scale != 1) then
			local mat = Matrix()
			mat:Scale(Vector(scale, scale, scale))
			prop:EnableMatrix("RenderMultiply", mat)
		else
			prop:DisableMatrix("RenderMultiply")
		end
	end

	prop:SetPos(pos)
	prop:SetAngles(ang)
	prop:SetRenderOrigin(pos)
	prop:SetRenderAngles(ang)
	prop:SetLocalVelocity(vector_origin)

	if (self.ClientWeaponIsArc9) then
		applyArc9DefaultBodygroups(prop, class)
		applyArc9HideBones(prop, class)
	end

	prop:InvalidateBoneCache()
	prop:SetupBones()

	-- Idle sequences with playback walk the root bone off the entity origin over long sessions.
	local root = prop:GetBoneMatrix(0)

	if (root) then
		local drift = root:GetTranslation():Distance(pos)

		if (!self.ClientWeaponRootDist) then
			self.ClientWeaponRootDist = drift
		elseif (math.abs(drift - self.ClientWeaponRootDist) > 8) then
			self:ClearClientWeaponModel()
			return
		end
	end

	prop:DrawModel()

	self:DrawClientWeaponAttachments(prop, hold)
end

function ENT:Draw()
	self:DrawModel()
	self:DrawCentWeapon()
end

function ENT:OnRemove()
	self:ClearClientWeaponModel()
end
