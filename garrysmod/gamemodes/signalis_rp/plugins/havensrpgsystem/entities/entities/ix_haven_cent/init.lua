AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

local rpg = ix.haven.rpg

local function newPersistId()
	return string.format("cent_%s_%s", os.time(), string.sub(tostring(math.random()), 3, 10))
end

local function copyColor(col)
	if (IsColor(col)) then
		return Color(col.r, col.g, col.b, col.a)
	end

	if (istable(col)) then
		return Color(tonumber(col.r) or 255, tonumber(col.g) or 255, tonumber(col.b) or 255, tonumber(col.a) or 255)
	end

	return Color(255, 255, 255, 255)
end

function ENT:ClearCentWeaponProp()
	if (IsValid(self.WeaponProp)) then
		self.WeaponProp:Remove()
	end

	self.WeaponProp = nil
	self:SetNW2String("ixCentWeaponClass", "")
	self:SetNW2String("ixCentWeaponModel", "")
end

function ENT:ResolveCentWeaponWorldModel(class)
	return rpg.ResolveWeaponWorldModel and rpg.ResolveWeaponWorldModel(class) or nil
end

--- Sync weapon class/model to clients. Mesh is drawn clientside (bonemerge / hold offset).
function ENT:RefreshCentWeaponProp()
	if (IsValid(self.WeaponProp)) then
		self.WeaponProp:Remove()
		self.WeaponProp = nil
	end

	local class = string.Trim(tostring(self.WeaponClass or ""))

	if (class == "") then
		self:SetNW2String("ixCentWeaponClass", "")
		self:SetNW2String("ixCentWeaponModel", "")
		return
	end

	self.WeaponClass = class

	local model = self:ResolveCentWeaponWorldModel(class)

	self:SetNW2String("ixCentWeaponClass", class)
	self:SetNW2String("ixCentWeaponModel", model or "")
end

function ENT:QueueRefreshCentWeaponProp()
	local token = (tonumber(self._centWeaponRefreshToken) or 0) + 1
	self._centWeaponRefreshToken = token

	timer.Simple(0, function()
		if (!IsValid(self) or self._centWeaponRefreshToken != token) then
			return
		end

		self:RefreshCentWeaponProp()
	end)
end

--- Place this CENT so its feet sit on the floor under its current XY.
function ENT:SnapToGround(lift)
	if (!rpg.SnapCentGroundPos) then
		return
	end

	self:SetPos(rpg.SnapCentGroundPos(self:GetPos(), self, lift or 0))
end

function ENT:PlayCentAnimSlot(slotId, force)
	local anims = rpg.GetCentAnimTable(self)
	local seqName = anims[slotId]

	if (!isstring(seqName) or seqName == "") then
		-- Fallbacks through the slot chain.
		local fallbacks = {
			combat_idle_armed = {"idle_armed", "combat_idle_unarmed", "idle_unarmed"},
			combat_idle_unarmed = {"idle_unarmed"},
			idle_armed = {"idle_unarmed"},
			idle_unarmed = {}
		}

		for _, key in ipairs(fallbacks[slotId] or {}) do
			if (isstring(anims[key]) and anims[key] != "") then
				seqName = anims[key]
				break
			end
		end
	end

	if (!isstring(seqName) or seqName == "") then
		return
	end

	if (!force and self.SequenceName == seqName) then
		return
	end

	local seq = self:LookupSequence(seqName)

	if (!seq or seq < 0) then
		return
	end

	self:ResetSequence(seq)
	self:SetCycle(0)
	self:SetPlaybackRate(1)
	self.SequenceName = seqName
	self.ActiveAnimSlot = slotId
end

--- Player models often have no phys mesh, so the default hull is a torso box.
--- Expand to the full model bounds so aim traces hit limbs, not only head/chest.
function ENT:FitCollisionToModel()
	local mins, maxs = self:GetModelBounds()

	if (!isvector(mins) or !isvector(maxs)) then
		return
	end

	self:SetCollisionBounds(mins, maxs)
	self:SetSurroundingBounds(mins, maxs)
end

function ENT:Initialize()
	self:SetModel(self.CentModel or "models/player/kleiner.mdl")
	self:SetMoveType(MOVETYPE_NONE)
	self:SetSolid(SOLID_BBOX)
	self:SetUseType(SIMPLE_USE)
	self:FitCollisionToModel()

	if (!isstring(self:GetPersistID()) or self:GetPersistID() == "") then
		self:SetPersistID(self.PersistID or newPersistId())
	end

	self:SetCentName(self.CentName or "Hostile Unit")
	self:SetCentDesc(self.CentDesc or "A combat entity preset.")
	self:SetAllegiance(self.CentAllegiance or rpg.CENT_DEFAULT_ALLEGIANCE or "Hostiles")
	self:SetUnrecognizedName(self.UnrecognizedName or "Unknown Figure")
	self:SetPersistentAction(self.PersistentAction or "")
	self:SetEmergentAction(self.EmergentAction or "")
	self:SetCustomInfo(self.CustomInfo or "")
	self:SetAllowInspect(self.AllowInspect == true)
	self:SetKnownPublicly(self.KnownPublicly == true)
	self:SetSheetLevel(self.SheetLevel or 1)
	self:SetSheetAC(self.SheetAC or 15)
	self:SetSheetMaxHP(self.SheetMaxHP or 20)
	self:SetMaxHealth(self:GetSheetMaxHP())
	self:SetHealth(self.StoredHealth or self:GetSheetMaxHP())

	self.SheetSpeed = self.SheetSpeed or 25
	self.SheetFlyingSpeed = self.SheetFlyingSpeed or tonumber(self.ExtraData and self.ExtraData.flyingSpeed) or 0
	if (self.SheetRotatePitchWhenFlying == nil) then
		local fromExtra = self.ExtraData and (
			self.ExtraData.rotateWholeModelPitchWhenFlying
			or self.ExtraData.rotateWholeModelYawWhenFlying
		)

		if (self.SheetRotateYawWhenFlying != nil) then
			self.SheetRotatePitchWhenFlying = self.SheetRotateYawWhenFlying != false
		elseif (fromExtra == nil) then
			self.SheetRotatePitchWhenFlying = true
		else
			self.SheetRotatePitchWhenFlying = fromExtra != false
		end
	end
	self.SheetRotateYawWhenFlying = self.SheetRotatePitchWhenFlying
	self.SheetPerception = self.SheetPerception or 4
	self.SheetAttackMod = self.SheetAttackMod or 5
	self.SheetWeapons = istable(self.SheetWeapons) and self.SheetWeapons or {}
	self.ExtraData = istable(self.ExtraData) and self.ExtraData or {}
	self.Languages = rpg.NormalizeCentLanguages(self.Languages or self.ExtraData.languages)
	self.DefaultSpeakLanguage = self.DefaultSpeakLanguage or self.ExtraData.defaultSpeakLanguage or ""
	self.Anims = rpg.GetCentAnimTable(self)
	self.CentFaction = self.CentFaction or self.ExtraData.faction or "Unsorted"
	self.WeaponClass = self.WeaponClass or self.ExtraData.weaponClass or ""

	self:SetNWInt("ixCentFlyingSpeed", self.SheetFlyingSpeed or 0)
	self:SetNWBool("ixCentRotatePitchFly", self.SheetRotatePitchWhenFlying != false)
	self:SetNWBool("ixCentRotateYawFly", self.SheetRotatePitchWhenFlying != false)
	self:SetNWBool("ixCentFlightMode", false)

	self.CombatSheet = nil
	self:GetCombatSheet()
	self:QueueRefreshCentWeaponProp()
	self:PlayCentAnimSlot(rpg.ResolveCentAnimSlot(self), true)
end

function ENT:OnRemove()
	self:ClearCentWeaponProp()

	if (IsValid(self.CentRagdoll) and !self._centLeavingCorpse) then
		self.CentRagdoll:Remove()
	end
end

--- Revive a dead CENT corpse (prop_ragdoll) into a living CENT at full HP with its gun.
function rpg.ReviveCentCorpse(corpse, client)
	if (!IsValid(corpse) or !rpg.IsCentCorpse(corpse)) then
		return nil, "invalid"
	end

	if (IsValid(client) and !client:IsAdmin()) then
		return nil, "admin"
	end

	local state = corpse.ixCentReviveState

	if (!istable(state)) then
		return nil, "nostate"
	end

	state = rpg.BuildCentPresetFromState(table.Copy(state))
	state.hp = tonumber(state.maxHp) or state.hp or 20

	local pos = corpse:GetPos()
	local ang = Angle(0, corpse:GetAngles().y, 0)

	-- Prefer pelvis / root if the ragdoll has settled oddly.
	local bone = corpse:LookupBone("ValveBiped.Bip01_Pelvis") or corpse:LookupBone("ValveBiped.Bip01_Spine")

	if (bone) then
		local bonePos = corpse:GetBonePosition(bone)

		if (bonePos) then
			pos = bonePos
		end
	end

	local ent = ents.Create("ix_haven_cent")

	if (!IsValid(ent)) then
		return nil, "spawn"
	end

	ent:SetPos(pos)
	ent:SetAngles(ang)
	ent:Spawn()
	ent:ApplyPreset(state)
	ent:SetHealth(ent:GetMaxHealth())
	ent:SetNW2Bool("ixCentDead", false)

	if (ent.SnapToGround) then
		ent:SnapToGround(0)
	elseif (rpg.SnapCentGroundPos) then
		ent:SetPos(rpg.SnapCentGroundPos(ent:GetPos(), ent, 0))
	end

	corpse.ixCentReviveState = nil
	corpse:Remove()

	return ent
end

--- Drop a prop_ragdoll corpse, strip the held gun, leave combat, then remove this entity.
--- The ragdoll keeps the CENT tooltip (and Inspect Sheet only when AllowInspect is on).
--- Admins can Heal CENT on the corpse to revive it with gun + full HP.
function ENT:KillCent(reason)
	if (self:GetNW2Bool("ixCentDead", false)) then
		return self.CentRagdoll
	end

	-- Snapshot BEFORE stripping the weapon so Heal CENT can restore it.
	local reviveState = self:SerializeState()
	reviveState.hp = tonumber(reviveState.maxHp) or reviveState.hp or 20

	self:SetNW2Bool("ixCentDead", true)
	self:SetHealth(0)
	self.WeaponClass = ""
	self:ClearCentWeaponProp()

	if (rpg.UnpossessCent) then
		for _, ply in ipairs(player.GetAll()) do
			if (IsValid(ply) and ply:GetNWInt("ixSf2ePossessCent", 0) == self:EntIndex()) then
				rpg.UnpossessCent(ply, true)
			end
		end
	end

	local enc = rpg.combat and rpg.combat.FindForEntity and select(1, rpg.combat.FindForEntity(self))

	if (enc and rpg.combat.RemoveCombatant) then
		local combatant = enc.combatants and enc.combatants[self:EntIndex()]

		if (combatant) then
			combatant.downed = true
			combatant.hp = 0
		end

		rpg.combat.RemoveCombatant(enc, self, false)

		if (rpg.combat.RefreshOrder) then
			rpg.combat.RefreshOrder(enc)
		end

		if (reason != "silent" and rpg.combat.BroadcastMsg) then
			local fallenName = self:GetCentName() or "A combatant"

			rpg.combat.BroadcastMsg(enc, fallenName .. " is down.")
		end

		if (rpg.combat.ShouldEnd and rpg.combat.ShouldEnd(enc)) then
			rpg.combat.AwardAndEnd(enc)
		elseif (rpg.combat.Sync) then
			rpg.combat.Sync(enc)
		end
	elseif (self.SetCombatId) then
		self:SetCombatId(0)
	end

	local rag = ents.Create("prop_ragdoll")

	if (!IsValid(rag)) then
		self._centLeavingCorpse = true
		self:Remove()
		return nil
	end

	rag:SetModel(self:GetModel())
	rag:SetPos(self:GetPos())
	rag:SetAngles(self:GetAngles())
	rag:SetSkin(self:GetSkin())
	rag:SetMaterial(self:GetMaterial())
	rag:SetColor(self:GetColor())
	rag:SetRenderMode(self:GetRenderMode())

	for i = 0, (self:GetNumBodyGroups() - 1) do
		rag:SetBodygroup(i, self:GetBodygroup(i))
	end

	local mats = self:GetMaterials()

	if (istable(mats)) then
		for i = 0, #mats - 1 do
			local sub = self:GetSubMaterial(i)

			if (isstring(sub) and sub != "") then
				rag:SetSubMaterial(i, sub)
			end
		end
	end

	rag:Spawn()
	rag:Activate()
	rag:SetCollisionGroup(COLLISION_GROUP_WEAPON)

	local velocity = self:GetVelocity()

	for i = 0, rag:GetPhysicsObjectCount() - 1 do
		local physObj = rag:GetPhysicsObjectNum(i)

		if (!IsValid(physObj)) then
			continue
		end

		physObj:SetVelocity(velocity)

		local bone = rag:TranslatePhysBoneToBone(i)

		if (bone and bone >= 0) then
			local position, angles = self:GetBonePosition(bone)

			if (position) then
				physObj:SetPos(position)
				physObj:SetAngles(angles or angle_zero)
			end
		end
	end

	rag:SetNW2Bool("ixCentCorpse", true)
	rag:SetNW2Bool("ixCentAllowInspect", self:GetAllowInspect() == true)
	rag:SetNW2Bool("ixCentKnownPublicly", self:GetKnownPublicly() == true)
	rag:SetNW2String("ixCentName", self:GetCentName() or "CENT")
	rag:SetNW2String("ixCentUnrecognizedName", self:GetUnrecognizedName() or "Unknown Figure")
	rag:SetNW2String("ixCentDesc", self:GetCentDesc() or "")
	rag:SetNW2String("ixCentPersistentAction", self:GetPersistentAction() or "")
	rag:SetNW2String("ixCentEmergentAction", self:GetEmergentAction() or "")
	rag:SetNW2String("ixCentCustomInfo", self:GetCustomInfo() or "")
	rag:SetNW2String("ixCentPersistID", self:GetPersistID() or "")
	rag:SetNW2Int("ixCentSheetLevel", self:GetSheetLevel() or 1)
	rag:SetNW2Int("ixCentSheetAC", self:GetSheetAC() or 10)
	rag:SetNW2Int("ixCentSheetMaxHP", self:GetSheetMaxHP() or 1)
	rag.ixCentReviveState = reviveState

	rag.OnOptionSelected = function(corpse, client, option)
		if (!IsValid(client)) then
			return
		end

		if (option == "Heal CENT") then
			if (!client:IsAdmin()) then
				return
			end

			local revived, err = rpg.ReviveCentCorpse(corpse, client)

			if (IsValid(revived)) then
				client:Notify("CENT healed and returned to life.")
			else
				client:Notify("Could not revive CENT" .. (err and (" (" .. err .. ")") or "."))
			end

			return
		end

		if (option != "Inspect Sheet") then
			return
		end

		if (!rpg.CentCorpseAllowInspect(corpse)) then
			client:Notify("You cannot inspect this unit.")
			return
		end

		local character = client:GetCharacter()
		local persistId = corpse:GetNW2String("ixCentPersistID", "")

		if (character and rpg.CentRecognize and persistId != "") then
			rpg.CentRecognize(character, persistId)
		end

		local shownName = rpg.GetCentCorpseDisplayName(corpse, client)

		client:Notify(string.format("%s: level %d, AC %d, HP 0/%d (dead)",
			shownName,
			corpse:GetNW2Int("ixCentSheetLevel", 1),
			corpse:GetNW2Int("ixCentSheetAC", 10),
			corpse:GetNW2Int("ixCentSheetMaxHP", 1)))

		local desc = corpse:GetNW2String("ixCentDesc", "")

		if (desc != "") then
			client:Notify(desc)
		end

		local custom = corpse:GetNW2String("ixCentCustomInfo", "")

		if (custom != "") then
			client:Notify(custom)
		end
	end

	self.CentRagdoll = rag
	self._centLeavingCorpse = true
	self:Remove()

	return rag
end

function ENT:GetCombatSheet()
	self.CombatSheet = self.CombatSheet or {}
	self.CombatSheet.name = self:GetCentName()
	self.CombatSheet.level = self:GetSheetLevel()
	self.CombatSheet.ac = self:GetSheetAC()
	self.CombatSheet.maxHp = self:GetSheetMaxHP()
	self.CombatSheet.hp = self:Health()
	self.CombatSheet.speed = self.SheetSpeed or 25
	self.CombatSheet.flyingSpeed = self.SheetFlyingSpeed or 0
	self.CombatSheet.rotateWholeModelPitchWhenFlying = self.SheetRotatePitchWhenFlying != false
	self.CombatSheet.rotateWholeModelYawWhenFlying = self.SheetRotatePitchWhenFlying != false
	self.CombatSheet.perception = self.SheetPerception or 4
	self.CombatSheet.attackMod = self.SheetAttackMod or 5
	self.CombatSheet.allegiance = self:GetAllegiance()
	self.CombatSheet.weapons = istable(self.SheetWeapons) and self.SheetWeapons or {}
	self.CombatSheet.weaponClass = self.WeaponClass or ""
	self.CombatSheet.unrecognizedName = self:GetUnrecognizedName()
	self.CombatSheet.persistentAction = self:GetPersistentAction()
	self.CombatSheet.emergentAction = self:GetEmergentAction()
	self.CombatSheet.customInfo = self:GetCustomInfo()
	self.CombatSheet.allowInspect = self:GetAllowInspect()
	self.CombatSheet.knownPublicly = self:GetKnownPublicly()
	self.CombatSheet.persistId = self:GetPersistID()
	self.CombatSheet.faction = self.CentFaction or "Unsorted"
	self.CombatSheet.languages = rpg.GetCentLanguages(self)
	self.CombatSheet.defaultSpeakLanguage = rpg.GetCentDefaultLanguage(self)
	self.CombatSheet.anims = rpg.GetCentAnimTable(self)

	return self.CombatSheet
end

function ENT:ApplyAppearance(data)
	if (!istable(data)) then
		return
	end

	if (isstring(data.model) and data.model != "") then
		self:SetModel(data.model)
		self.CentModel = data.model
		self:FitCollisionToModel()
	end

	if (data.skin != nil) then
		self:SetSkin(tonumber(data.skin) or 0)
	end

	if (data.color != nil) then
		self:SetColor(copyColor(data.color))
	end

	if (data.material != nil) then
		self:SetMaterial(tostring(data.material or ""))
	end

	-- Always zero every group first so clearing a bodygroup back to 0 actually applies
	-- (drafts/presets often omit zero entries).
	for _, group in ipairs(self:GetBodyGroups() or {}) do
		if (group and group.id != nil) then
			self:SetBodygroup(group.id, 0)
		end
	end

	if (istable(data.bodygroups)) then
		for id, value in pairs(data.bodygroups) do
			local index = tonumber(id)

			if (index == nil and isstring(id) and self.FindBodygroupByName) then
				index = self:FindBodygroupByName(id)
			end

			if (index != nil and index >= 0) then
				self:SetBodygroup(index, tonumber(value) or 0)
			end
		end
	end

	if (istable(data.submaterials)) then
		for id, path in pairs(data.submaterials) do
			if (isnumber(tonumber(id)) and isstring(path)) then
				self:SetSubMaterial((tonumber(id) or 1) - 1, path)
			end
		end
	end
end

function ENT:ApplyPreset(preset)
	if (!istable(preset)) then
		return
	end

	preset = rpg.BuildCentPresetFromState(preset)

	self:ApplyAppearance(preset)

	if (isstring(preset.persistId) and preset.persistId != "") then
		self:SetPersistID(preset.persistId)
	end

	self:SetCentName(preset.name or "CENT")
	self:SetCentDesc(preset.description or "")
	self:SetAllegiance(preset.allegiance or rpg.CENT_DEFAULT_ALLEGIANCE or "Hostiles")
	self:SetUnrecognizedName(preset.unrecognizedName or preset.unrecognized or "Unknown Figure")
	self:SetPersistentAction(preset.persistentAction or "")
	self:SetEmergentAction(preset.emergentAction or "")
	self:SetCustomInfo(preset.customInfo or "")
	self:SetAllowInspect(preset.allowInspect == true)
	self:SetKnownPublicly(preset.knownPublicly == true)
	self:SetSheetLevel(tonumber(preset.level) or 1)
	self:SetSheetAC(tonumber(preset.ac) or 15)
	self:SetSheetMaxHP(tonumber(preset.maxHp) or 20)
	self:SetMaxHealth(self:GetSheetMaxHP())
	self:SetHealth(math.Clamp(tonumber(preset.hp) or self:GetSheetMaxHP(), 0, self:GetSheetMaxHP()))
	self.SheetSpeed = tonumber(preset.speed) or 25
	self.SheetFlyingSpeed = tonumber(preset.flyingSpeed or (preset.extra and preset.extra.flyingSpeed)) or 0
	self.SheetRotatePitchWhenFlying = preset.rotateWholeModelPitchWhenFlying
	if (self.SheetRotatePitchWhenFlying == nil) then
		self.SheetRotatePitchWhenFlying = preset.rotateWholeModelYawWhenFlying
	end
	if (self.SheetRotatePitchWhenFlying == nil and preset.extra) then
		self.SheetRotatePitchWhenFlying = preset.extra.rotateWholeModelPitchWhenFlying
		if (self.SheetRotatePitchWhenFlying == nil) then
			self.SheetRotatePitchWhenFlying = preset.extra.rotateWholeModelYawWhenFlying
		end
	end
	if (self.SheetRotatePitchWhenFlying == nil) then
		self.SheetRotatePitchWhenFlying = true
	end
	self.SheetRotateYawWhenFlying = self.SheetRotatePitchWhenFlying
	self.SheetPerception = tonumber(preset.perception) or 4
	self.SheetAttackMod = tonumber(preset.attackMod) or 5
	self.SheetWeapons = istable(preset.weapons) and table.Copy(preset.weapons) or {}
	self.ExtraData = istable(preset.extra) and table.Copy(preset.extra) or {}
	self.Languages = rpg.NormalizeCentLanguages(preset.languages)
	self.DefaultSpeakLanguage = preset.defaultSpeakLanguage or ""
	self.Anims = rpg.GetCentAnimTable(preset)
	self.CentFaction = preset.faction or "Unsorted"
	self.WeaponClass = preset.weaponClass or ""

	self.ExtraData.languages = self.Languages
	self.ExtraData.defaultSpeakLanguage = self.DefaultSpeakLanguage
	self.ExtraData.anims = self.Anims
	self.ExtraData.faction = self.CentFaction
	self.ExtraData.weaponClass = self.WeaponClass
	self.ExtraData.flyingSpeed = self.SheetFlyingSpeed or 0
	self.ExtraData.rotateWholeModelPitchWhenFlying = self.SheetRotatePitchWhenFlying != false
	self.ExtraData.rotateWholeModelYawWhenFlying = self.SheetRotatePitchWhenFlying != false

	local partyId = preset.partyId or (preset.extra and preset.extra.partyId) or self.ExtraData.partyId or ""

	if (self.SetPartyId) then
		self:SetPartyId(partyId)
	else
		self.ExtraData.partyId = tostring(partyId or "")
	end

	-- Keep organization metadata on ExtraData for serialize/round-trip.
	self.ExtraData.archived = preset.archived == true
	self.ExtraData.folder = tostring(preset.folder or self.ExtraData.folder or "")

	self:SetNWInt("ixCentFlyingSpeed", self.SheetFlyingSpeed or 0)
	self:SetNWBool("ixCentRotatePitchFly", self.SheetRotatePitchWhenFlying != false)
	self:SetNWBool("ixCentRotateYawFly", self.SheetRotatePitchWhenFlying != false)

	-- Flight mode is runtime-only; keep it if they already had it on and still can fly.
	if ((self.SheetFlyingSpeed or 0) <= 0) then
		self:SetNWBool("ixCentFlightMode", false)
	end

	self:QueueRefreshCentWeaponProp()
	self:PlayCentAnimSlot(rpg.ResolveCentAnimSlot(self), true)

	self.CombatSheet = nil
	self:GetCombatSheet()
end

function ENT:SerializeState()
	local bodygroups = {}

	for _, group in ipairs(self:GetBodyGroups() or {}) do
		local value = self:GetBodygroup(group.id)

		if (value > 0) then
			bodygroups[group.id] = value
		end
	end

	local submaterials = {}
	local materials = self:GetMaterials()

	if (istable(materials)) then
		for index in pairs(materials) do
			local path = self:GetSubMaterial(index - 1)

			if (isstring(path) and path != "") then
				submaterials[index] = path
			end
		end
	end

	local color = self:GetColor()
	local anims = rpg.GetCentAnimTable(self)
	local languages = rpg.GetCentLanguages(self)

	local extra = istable(self.ExtraData) and table.Copy(self.ExtraData) or {}
	local partyId = (self.GetPartyId and self:GetPartyId()) or extra.partyId or ""
	local folder = tostring(extra.folder or "")
	local archived = extra.archived == true

	extra.partyId = partyId
	extra.folder = folder
	extra.archived = archived

	return rpg.BuildCentPresetFromState({
		persistId = self:GetPersistID(),
		name = self:GetCentName(),
		description = self:GetCentDesc(),
		unrecognizedName = self:GetUnrecognizedName(),
		persistentAction = self:GetPersistentAction(),
		emergentAction = self:GetEmergentAction(),
		customInfo = self:GetCustomInfo(),
		allowInspect = self:GetAllowInspect() == true,
		knownPublicly = self:GetKnownPublicly() == true,
		allegiance = self:GetAllegiance(),
		faction = self.CentFaction or "Unsorted",
		partyId = partyId,
		folder = folder,
		archived = archived,
		level = self:GetSheetLevel(),
		ac = self:GetSheetAC(),
		maxHp = self:GetSheetMaxHP(),
		hp = self:Health(),
		speed = self.SheetSpeed or 25,
		flyingSpeed = self.SheetFlyingSpeed or 0,
		rotateWholeModelPitchWhenFlying = self.SheetRotatePitchWhenFlying != false,
		rotateWholeModelYawWhenFlying = self.SheetRotatePitchWhenFlying != false,
		perception = self.SheetPerception or 4,
		attackMod = self.SheetAttackMod or 5,
		weapons = istable(self.SheetWeapons) and table.Copy(self.SheetWeapons) or {},
		weaponClass = self.WeaponClass or "",
		languages = languages,
		defaultSpeakLanguage = self.DefaultSpeakLanguage or rpg.GetCentDefaultLanguage(self) or "",
		anims = anims,
		sequence = self.SequenceName or anims.idle_unarmed,
		pos = self:GetPos(),
		angles = self:GetAngles(),
		model = self:GetModel(),
		skin = self:GetSkin(),
		color = {r = color.r, g = color.g, b = color.b, a = color.a},
		material = self:GetMaterial(),
		bodygroups = bodygroups,
		submaterials = submaterials,
		collisionGroup = self:GetCollisionGroup(),
		extra = extra
	})
end

function ENT:Think()
	local slot = rpg.ResolveCentAnimSlot(self)

	if (self.ActiveAnimSlot != slot) then
		self:PlayCentAnimSlot(slot)
	end

	-- First snap often runs before bones exist and uses a zero offset, which leaves the mesh hovering.
	if (!self._feetPlanted and !self:GetNWBool("ixCentFlightMode", false) and self.SnapToGround) then
		local foot = self:LookupBone("ValveBiped.Bip01_L_Foot") or self:LookupBone("ValveBiped.Bip01_R_Foot")

		if (foot) then
			self:SnapToGround(0)
			self._feetPlanted = true
		end
	end

	if (self.SequenceName) then
		self:FrameAdvance(FrameTime())
	end

	self:NextThink(CurTime())

	return true
end

function ENT:OnOptionSelected(client, option)
	local rpgRef = ix.haven.rpg

	if (!IsValid(client)) then
		return
	end

	if (option == "Edit CENT" and client:IsAdmin()) then
		if (rpgRef.OpenCentEditor) then
			rpgRef.OpenCentEditor(client, self)
		end

		return
	end

	if (option == "Bind Speak" and client:IsAdmin()) then
		rpgRef.BindSpeakCent(client, self)
		client:Notify("Speaking as " .. (self:GetCentName() or "CENT") .. ". Use /centsay, /centw, /centy, /cents, /centme, /centradio.")
		return
	end

	if (option == "Allow Inspect" and client:IsAdmin()) then
		self:SetAllowInspect(true)
		client:Notify("Players can now Inspect this CENT.")
		return
	end

	if (option == "Disallow Inspect" and client:IsAdmin()) then
		self:SetAllowInspect(false)
		client:Notify("Inspect disabled for this CENT.")
		return
	end

	if (option == "Make Publicly Known" and client:IsAdmin()) then
		self:SetKnownPublicly(true)
		client:Notify("CENT true name is public.")
		return
	end

	if (option == "Make Anonymous" and client:IsAdmin()) then
		self:SetKnownPublicly(false)
		client:Notify("CENT uses unrecognized name until recognized.")
		return
	end

	if (option == "Start Combat" or option == "Pull Into Combat") then
		if (self:IsDead()) then
			client:Notify("That unit is dead.")
			return
		end

		local character = client:GetCharacter()

		if (!character or !rpgRef.IsSheetComplete(character)) then
			client:Notify("Build your character sheet with /respec first.")
			return
		end

		rpgRef.combat.StartBetween(client, self)
	elseif (option == "Inspect Sheet") then
		if (!self:CanInspect(client)) then
			client:Notify("You cannot inspect this unit.")
			return
		end

		local sheet = self:GetCombatSheet()
		local character = client:GetCharacter()

		if (character and rpgRef.CentRecognize) then
			rpgRef.CentRecognize(character, self:GetPersistID())
		end

		local shownName = self:GetDisplayNameFor(client)

		client:Notify(string.format("%s: level %d, AC %d, HP %d/%d, Spd %d, Atk %+d, %s",
			shownName, sheet.level, sheet.ac, self:Health(), sheet.maxHp,
			sheet.speed or 25, sheet.attackMod or 0, sheet.allegiance or "?"))

		local desc = self:GetCentDesc()

		if (isstring(desc) and desc != "") then
			client:Notify(desc)
		end

		local custom = self:GetCustomInfo()

		if (isstring(custom) and custom != "") then
			client:Notify(custom)
		end
	elseif (option == "Heal CENT" and client:IsAdmin()) then
		self:SetHealth(self:GetMaxHealth())
		client:Notify("CENT healed.")
	elseif (option == "Remove CENT" and client:IsAdmin()) then
		local enc = rpgRef.combat.FindForEntity(self)

		if (enc) then
			rpgRef.combat.RemoveCombatant(enc, self, false)
		end

		client:Notify("CENT removed.")
		self:Remove()
	end
end
