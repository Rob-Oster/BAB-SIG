-- Server browser gamemode column. Helix defaults to "IX: <Schema.name>".
-- Schema loads inside Initialize, so patch GAMEMODE (not only GM).
do
	local function gameDescription()
		return "BABYLON"
	end

	local function applyGameDescription()
		local gm = (gmod and gmod.GetGamemode()) or GAMEMODE or GM

		if (gm) then
			gm.GetGameDescription = gameDescription
		end

		if (GM) then
			GM.GetGameDescription = gameDescription
		end
	end

	applyGameDescription()
	hook.Add("Initialized", "ixBabylonGameDescription", applyGameDescription)
	hook.Add("InitPostEntity", "ixBabylonGameDescription", applyGameDescription)
end

function Schema:LoadData()
	self:LoadRationDispensers()
	self:LoadVendingMachines()
	self:LoadForceFields()
end

function Schema:SaveData()
	self:SaveRationDispensers()
	self:SaveVendingMachines()
	self:SaveForceFields()
end

function Schema:PlayerUse(client, entity)
	if (IsValid(client.ixScanner)) then
		return false
	end

	if ((client:Team() == FACTION_ADMIN) and entity:IsDoor() and IsValid(entity.ixLock) and client:KeyDown(IN_SPEED)) then
		entity.ixLock:Toggle(client)
		return false
	end

	if (!client:IsRestricted() and entity:IsPlayer() and entity:IsRestricted() and !entity:GetNetVar("untying")) then
		entity:SetAction("@beingUntied", 5)
		entity:SetNetVar("untying", true)

		client:SetAction("@unTying", 5)

		client:DoStaredAction(entity, function()
			entity:SetRestricted(false)
			entity:SetNetVar("untying")
		end, 5, function()
			if (IsValid(entity)) then
				entity:SetNetVar("untying")
				entity:SetAction()
			end

			if (IsValid(client)) then
				client:SetAction()
			end
		end)
	end
end

function Schema:GetFallDamage(client, speed)
	-- SF2e: bludgeoning equal to half the distance fallen, in feet, after 5 feet.
	-- Same Hit Point pool as combat. Class physical multipliers do not scale this.
	local rpg = ix.haven and ix.haven.rpg

	if (rpg and rpg.ComputeFallDamage) then
		return rpg.ComputeFallDamage(speed)
	end

	return 0
end

function Schema:PlayerLoadout(client)
	client:SetNetVar("restricted")
end

local function havenUnpackSavedPos(position)
	if (!istable(position)) then
		return nil, nil
	end

	local mapName = position[3]

	if (!isstring(mapName) or mapName:lower() != game.GetMap():lower()) then
		return nil, nil
	end

	local rawPos = position[1]
	local worldPos

	if (isvector(rawPos)) then
		worldPos = rawPos
	elseif (istable(rawPos)) then
		worldPos = Vector(
			tonumber(rawPos.x or rawPos[1]) or 0,
			tonumber(rawPos.y or rawPos[2]) or 0,
			tonumber(rawPos.z or rawPos[3]) or 0
		)
	end

	local rawAng = position[2]
	local worldAng

	if (isangle(rawAng)) then
		worldAng = rawAng
	elseif (istable(rawAng)) then
		worldAng = Angle(
			tonumber(rawAng.p or rawAng[1]) or 0,
			tonumber(rawAng.y or rawAng[2]) or 0,
			tonumber(rawAng.r or rawAng[3]) or 0
		)
	end

	return worldPos, worldAng
end

local function havenCharHasPriorSession(character)
	local created = tonumber(character:GetCreateTime()) or 0
	local lastJoin = tonumber(character:GetLastJoinTime()) or 0

	return lastJoin > created
end

local function havenShouldRestoreSavedPos(character, position)
	local worldPos = havenUnpackSavedPos(position)

	if (!worldPos) then
		return false
	end

	if (character:GetData("posValid") == true) then
		return true
	end

	-- Legacy saves (before posValid) or characters that never finished a first load.
	if (character:GetData("posValid") == nil and havenCharHasPriorSession(character)) then
		return true
	end

	return false
end

local function havenApplyFactionClassSpawn(client, character)
	local spawnsPlug = ix.plugin.Get("spawns")

	if (!spawnsPlug or !spawnsPlug.spawns or table.IsEmpty(spawnsPlug.spawns)) then
		return false
	end

	local factionIndex = character:GetFaction()
	local factionInfo = ix.faction.indices[factionIndex]
	local points

	if (factionInfo) then
		points = spawnsPlug.spawns[factionInfo.uniqueID]
	end

	if (!points or table.IsEmpty(points)) then
		return false
	end

	local class = character:GetClass()
	local className = "default"

	for _, v in ipairs(ix.class.list) do
		if (class == v.index) then
			className = v.uniqueID
			break
		end
	end

	points = points[className] or points["default"]

	if (!points or table.IsEmpty(points)) then
		return false
	end

	client:SetPos(table.Random(points))

	return true
end

function Schema:PrePlayerLoadedCharacter(client, character, oldCharacter)
	if (IsValid(client.ixScanner)) then
		client.ixScanner:Remove()
	end

	if (!IsValid(client) or !character) then
		return
	end

	-- Stash the incoming character's saved position before Setup()/CharacterLoaded can trigger a premature Save().
	client.ixHavenIncomingCharId = character:GetID()
	client.ixHavenRestorePos = character:GetData("pos")
end

function Schema:PlayerLoadedCharacter(client, character, lastCharacter)
	if (!IsValid(client) or !character) then
		return
	end

	-- Inter-server teledoor arrival: place at reserved exit(s) and never restore the previous node's pos.
	local isl = ix.plugin.Get("havensinterserverlink")
	local skipLastPos = character:GetData("islSkipLastPos") == true or istable(character:GetData("islTravelArrival"))

	if (skipLastPos and isl and isl.ApplyTravelArrivalPlacement) then
		isl:ApplyTravelArrivalPlacement(client, character)
		character:SetData("islSkipLastPos", nil, true)
		character:SetData("islTravelArrival", nil, true)
		character:SetData("pos", nil, true)
		character:SetData("posValid", nil, true)
		client.ixHavenRestorePos = nil
		client.ixHavenIncomingCharId = nil
		return
	end

	local position = client.ixHavenRestorePos or character:GetData("pos")
	local worldPos, worldAng = havenUnpackSavedPos(position)

	if (havenShouldRestoreSavedPos(character, position)) then
		client:SetPos(worldPos)

		if (worldAng) then
			client:SetEyeAngles(worldAng)
		end
	elseif (!havenApplyFactionClassSpawn(client, character)) then
		-- PlayerLoadout should have already tried; this covers first-time loads with no saved pos.
	end

	-- Clear immediately so a deferred Save cannot persist the previous character's coordinates.
	character:SetData("pos", nil, true)
	character:SetData("posValid", nil, true)

	client.ixHavenRestorePos = nil
	client.ixHavenIncomingCharId = nil
end

hook.Add("CharacterPreSave", "HavenCharacterPosGuard", function(character)
	local client = character:GetPlayer()

	if (!IsValid(client)) then
		return
	end

	-- Never fight an in-flight ISL travel stamp (would re-mark empty/origin coords as valid).
	if (character.ixISLBlockPosSave or character:GetData("islSkipLastPos") == true or istable(character:GetData("islTravelArrival"))) then
		return
	end

	-- Player is still at the old character's world position until PlayerLoadedCharacter restores the new one.
	if (client.ixHavenIncomingCharId == character:GetID() and client.ixHavenRestorePos) then
		character:SetData("pos", client.ixHavenRestorePos, true)
		character:SetData("posValid", true, true)

		return
	end

	local activeChar = client:GetCharacter()

	if (activeChar and activeChar:GetID() == character:GetID()) then
		-- Spawn Saver already wrote pos; only mark saves from the active character as restorable.
		character:SetData("posValid", true, true)
	else
		-- Post-creation or other saves while another character is loaded must not inherit their position.
		character:SetData("pos", nil, true)
		character:SetData("posValid", nil, true)
	end
end, HOOK_LOW)

function Schema:CharacterVarChanged(character, key, oldValue, value)
	local client = character:GetPlayer()
	if (key == "name") then
		local factionTable = ix.faction.Get(client:Team())

		if (factionTable.OnNameChanged) then
			factionTable:OnNameChanged(client, oldValue, value)
		end
	end
end

function Schema:PlayerNoClip(client)
end

function Schema:EntityTakeDamage(entity, dmgInfo)
    if IsValid(entity) and entity:IsPlayer() then
		-- SF2e overhaul: Helix CLASS physical_damage_taken no longer scales combat HP.
		-- Armor Class / resistances come from Haven RPG sheet + armor items.
    end
end

function Schema:OnNPCKilled(npc, attacker, inflictor)
	if (IsValid(npc.ixPlayer)) then
		hook.Run("PlayerDeath", npc.ixPlayer, inflictor, attacker)
	end
end

function Schema:PlayerMessageSend(speaker, chatType, text, anonymous, receivers, rawText)
	if (chatType == "ic" or chatType == "w" or chatType == "y" or chatType == "dispatch") then
		local class = self.voices.GetClass(speaker)

		for k, v in ipairs(class) do
			local info = self.voices.Get(v, rawText)

			if (info) then
				local volume = 80

				if (chatType == "w") then
					volume = 60
				elseif (chatType == "y") then
					volume = 150
				end

				if (info.sound) then
					if (info.global) then
						netstream.Start(nil, "PlaySound", info.sound)
					else
						local sounds = {info.sound}

						ix.util.EmitQueuedSounds(speaker, sounds, nil, nil, volume)
					end
				end

				return info.text
			end
		end
	end
end

function Schema:CanPlayerJoinClass(client, class, info)
	if (client:IsRestricted()) then
		client:Notify("You cannot change classes when you are restrained!")

		return false
	end
end

function Schema:PlayerSpawnObject(client)
	if client:IsRestricted() then
		return false
	end
end

function Schema:PlayerSpray(client)
	return true
end

---------------------------------------------------------------------------
-- ARC9: ignore client presets; force item-instance attachments instead.
-- Item data keys (first match wins): arc9Attachments, arc9atts, attachments, atts
-- Value = ARC9 slot tree ({ [i] = { Installed = "att_id", ... } }) or { [i] = "att_id" }
---------------------------------------------------------------------------

local HAVEN_ARC9_ATT_KEYS = { "arc9Attachments", "arc9atts", "attachments", "atts" }

local function havenGetARC9ItemAttData(item)
	if (!istable(item)) then
		return nil
	end

	for _, key in ipairs(HAVEN_ARC9_ATT_KEYS) do
		local data = item.GetData and item:GetData(key)

		if (istable(data)) then
			return data
		end

		-- Class default on the item definition (not instance data)
		if (istable(item[key])) then
			return item[key]
		end
	end
end

local function havenBuildARC9TreeFromItem(weapon, raw)
	local stored = weapons.GetStored(weapon:GetClass())
	local baseSlots = (stored and stored.Attachments) or weapon.Attachments

	if (!istable(baseSlots)) then
		return nil
	end

	weapon.Attachments = table.Copy(baseSlots)

	local tree = {}

	for i, slot in ipairs(weapon.Attachments) do
		tree[i] = {
			Installed = slot.Installed,
			ToggleNum = slot.ToggleNum,
			SubAttachments = slot.SubAttachments,
		}
	end

	for i, v in pairs(raw) do
		local idx = tonumber(i)

		if (!idx or !tree[idx]) then
			continue
		end

		if (isstring(v)) then
			tree[idx] = { Installed = v }
		elseif (istable(v)) then
			tree[idx] = v
		end
	end

	return tree
end

local function havenLockARC9ToItem(weapon)
	if (!IsValid(weapon) or !weapon.ARC9) then
		return
	end

	if (weapon.SetNoPresets) then
		weapon:SetNoPresets(true)
	end

	-- Reject client-sent attachment trees / customize menu for Helix-linked guns.
	if (!weapon.ixHavenARC9Locked) then
		weapon.ixHavenARC9Locked = true

		local oldReceive = weapon.ReceiveWeapon

		if (isfunction(oldReceive)) then
			weapon.ReceiveWeapon = function(self)
				if (istable(self.ixItem)) then
					if (self.SendWeapon) then
						self:SendWeapon()
					end

					return
				end

				return oldReceive(self)
			end
		end

		local oldToggle = weapon.ToggleCustomize

		if (isfunction(oldToggle)) then
			weapon.ToggleCustomize = function(self, on)
				if (istable(self.ixItem) and on) then
					return
				end

				return oldToggle(self, on)
			end
		end
	end
end

local function havenSnapshotARC9Reserve(weapon)
	local owner = IsValid(weapon) and weapon:GetOwner() or NULL

	if (!IsValid(owner) or !owner:IsPlayer()) then
		return nil, nil
	end

	local ammoKey = weapon.Ammo or (weapon.Primary and weapon.Primary.Ammo)

	if ((!isstring(ammoKey) or ammoKey == "" or ammoKey == "none") and weapon.GetValue) then
		ammoKey = weapon:GetValue("Ammo")
	end

	if (!isstring(ammoKey) or ammoKey == "" or ammoKey == "none") then
		local ammoType = weapon.GetPrimaryAmmoType and weapon:GetPrimaryAmmoType() or -1

		if (!isnumber(ammoType) or ammoType < 0) then
			return nil, nil
		end

		ammoKey = ammoType
	end

	return math.max(0, math.floor(tonumber(owner:GetAmmoCount(ammoKey)) or 0)), ammoKey
end

local function havenRestoreARC9Reserve(weapon, reserveBefore, ammoKey)
	local owner = IsValid(weapon) and weapon:GetOwner() or NULL

	if (!IsValid(owner) or ammoKey == nil or reserveBefore == nil) then
		return
	end

	local now = math.max(0, math.floor(tonumber(owner:GetAmmoCount(ammoKey)) or 0))
	local before = math.max(0, math.floor(tonumber(reserveBefore) or 0))

	if (now < before) then
		owner:SetAmmo(before, ammoKey)
	end
end

local function havenApplyARC9FromItem(weapon)
	if (!IsValid(weapon) or !weapon.ARC9) then
		return
	end

	havenLockARC9ToItem(weapon)

	local item = weapon.ixItem

	if (!istable(item)) then
		return
	end

	local raw = havenGetARC9ItemAttData(item)

	if (!istable(raw) or !weapon.BuildSubAttachments) then
		-- Still locked away from client presets; keep SWEP defaults.
		if (weapon.SendWeapon) then
			weapon:SendWeapon()
		end

		return
	end

	local tree = havenBuildARC9TreeFromItem(weapon, raw)

	if (!tree) then
		return
	end

	local reserveBefore, ammoKey = havenSnapshotARC9Reserve(weapon)

	weapon:BuildSubAttachments(tree)

	if (weapon.PruneAttachments) then
		weapon:PruneAttachments()
	end

	-- PostModify Unloads when LastAmmo/LastClipSize disagree after AlreadyGaveAmmo.
	-- Seed both from the rebuilt tree so item-att apply does not dump/wipe reserve.
	weapon.AlreadyGaveAmmo = true
	weapon.ForceDefaultAmmo = 0

	if (weapon.GetValue) then
		local ammoName = weapon:GetValue("Ammo")

		if (isstring(ammoName) and ammoName ~= "") then
			weapon.LastAmmo = ammoName
		end

		weapon.LastClipSize = math.Round(tonumber(weapon:GetValue("ClipSize")) or weapon.LastClipSize or 0)
	end

	if (weapon.PostModify) then
		weapon:PostModify()
	end

	havenRestoreARC9Reserve(weapon, reserveBefore, ammoKey)

	-- PostModify schedules a timer.Simple(0) ammo check — restore again after it.
	timer.Simple(0, function()
		if (IsValid(weapon)) then
			havenRestoreARC9Reserve(weapon, reserveBefore, ammoKey or select(2, havenSnapshotARC9Reserve(weapon)))
		end
	end)

	if (weapon.SendWeapon) then
		weapon:SendWeapon()
	end
end

--- Helix sets weapon.ixItem after Give returns; defer so the link exists.
function Schema:WeaponEquip(weapon, owner)
	if (!IsValid(weapon) or !weapon.ARC9) then
		return
	end

	-- Beat the client Think preset timer (~0.075s) — set before ixItem is linked.
	if (weapon.SetNoPresets) then
		weapon:SetNoPresets(true)
	end

	timer.Simple(0, function()
		if (IsValid(weapon)) then
			havenApplyARC9FromItem(weapon)
		end
	end)

	-- Re-push after ARC9 client init in case anything raced.
	timer.Simple(0.15, function()
		if (IsValid(weapon) and istable(weapon.ixItem)) then
			havenApplyARC9FromItem(weapon)
		end
	end)
end

--- Force ARC9's Arctic Systems LCD HUD off for everyone (clashes with Helix UI).
--- Replicated server convar: clients cannot override while connected.
local function havenForceDisableARC9Hud()
	local cv = GetConVar("arc9_hud_force_disable")

	if (!cv) then
		return
	end

	if (!cv:GetBool()) then
		cv:SetBool(true)
	end
end

hook.Add("InitPostEntity", "ixHavenARC9ForceHudOff", function()
	havenForceDisableARC9Hud()
	-- ARC9 may finish creating convars slightly later depending on addon order.
	timer.Simple(1, havenForceDisableARC9Hud)
	timer.Simple(5, havenForceDisableARC9Hud)
end)

hook.Add("PlayerInitialSpawn", "ixHavenARC9ForceHudOff", function()
	timer.Simple(0, havenForceDisableARC9Hud)
end)
