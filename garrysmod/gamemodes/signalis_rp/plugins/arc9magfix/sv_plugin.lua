local PLUGIN = PLUGIN

local function getItemMagazine(item)
	if not item or not item.GetData then
		return 0
	end

	return math.max(0, math.floor(tonumber(item:GetData("ammo", 0)) or 0))
end

local function shouldSync(swep)
	if not IsValid(swep) or not swep.ARC9 then
		return false
	end

	local item = swep.ixItem
	if not item or item.isGrenade then
		return false
	end

	local owner = swep:GetOwner()
	if not IsValid(owner) or not owner:IsPlayer() then
		return false
	end

	return true
end

local function graceKey(client, weaponClass)
	return tostring(client:SteamID64() or client:EntIndex()) .. "_" .. tostring(weaponClass)
end

--- Post-equip/deploy window where ARC9 may briefly show a free-filled mag before our sync wins.
local magGraceUntil = {}

local function markMagGrace(client, weaponClass, duration)
	if not IsValid(client) or not weaponClass or weaponClass == "" then
		return
	end

	magGraceUntil[graceKey(client, weaponClass)] = CurTime() + (duration or 1.35)
end

local function isMagGrace(client, weaponClass)
	if not IsValid(client) or not weaponClass then
		return false
	end

	local expires = magGraceUntil[graceKey(client, weaponClass)]

	return expires ~= nil and CurTime() < expires
end

--- Stop ARC9 Initialize's 0.4s InitialDefaultClip from granting free reserve (Helix owns ammo).
--- sh_arc9_compat also no-ops InitialDefaultClip when ForceDefaultAmmo == 0 / ixItem / AlreadyGaveAmmo.
local function suppressArc9DefaultAmmo(weapon)
	if not IsValid(weapon) or not weapon.ARC9 then
		return
	end

	weapon.ForceDefaultAmmo = 0
	weapon.AlreadyGaveAmmo = true
end

--- Resolve ammo key for GetAmmoCount/SetAmmo (prefer SWEP ammo string; id can be -1 mid-init).
local function getWeaponAmmoKey(weapon)
	if not IsValid(weapon) then
		return nil
	end

	local direct = weapon.Ammo or (weapon.Primary and weapon.Primary.Ammo)

	if isstring(direct) and direct ~= "" and direct ~= "none" then
		return direct
	end

	if weapon.GetValue then
		local processed = weapon:GetValue("Ammo")

		if isstring(processed) and processed ~= "" and processed ~= "none" then
			return processed
		end
	end

	local ammoType = weapon.GetPrimaryAmmoType and weapon:GetPrimaryAmmoType() or -1

	if isnumber(ammoType) and ammoType >= 0 then
		return ammoType
	end

	return nil
end

local function getReserveCount(client, ammoKey)
	if not IsValid(client) or ammoKey == nil then
		return nil
	end

	return math.max(0, math.floor(tonumber(client:GetAmmoCount(ammoKey)) or 0))
end

--- Snapshot reserve before Deploy/PostModify side effects. Returns count, ammoKey (or nil, nil).
local function snapshotReserve(client, weapon)
	local ammoKey = getWeaponAmmoKey(weapon)

	if ammoKey == nil then
		return nil, nil
	end

	return getReserveCount(client, ammoKey), ammoKey
end

--- RestoreClip / PostModify / late InitialDefaultClip can suck reserve into clip then Helix
--- resets Clip1 from item ammo — reserve is left at 0. Put it back if it dropped.
local function restoreReserveIfLower(client, ammoKey, reserveBefore)
	if not IsValid(client) or ammoKey == nil or reserveBefore == nil then
		return
	end

	local before = math.max(0, math.floor(tonumber(reserveBefore) or 0))
	local now = getReserveCount(client, ammoKey)

	if now == nil or now >= before then
		return
	end

	client:SetAmmo(before, ammoKey)
end

--- ARC9 can keep LoadedRounds > Clip1 (e.g. unload-mags only cleared Clip1). Saving max would re-persist ghost rounds.
local function getArc9MagForPersist(weapon)
	if not IsValid(weapon) or not weapon.ARC9 then
		return math.max(0, math.floor(tonumber(weapon:Clip1()) or 0))
	end

	local clip = math.max(0, math.floor(tonumber(weapon:Clip1()) or 0))
	local loaded = clip

	if weapon.GetLoadedRounds then
		local lr = weapon:GetLoadedRounds()

		if isnumber(lr) then
			loaded = math.max(0, math.floor(lr))
		end
	end

	return math.min(clip, loaded)
end

--- Write live SWEP mag onto the linked Helix item (Helix only saves ammo on unequip by default).
local function persistArc9MagToItem(swep)
	if not shouldSync(swep) then
		return
	end

	local item = swep.ixItem
	if not item or not item.SetData then
		return
	end

	local live = getArc9MagForPersist(swep)
	local owner = swep:GetOwner()
	local cls = swep.GetClass and swep:GetClass()

	-- During grace, ARC9 may show a free full mag. Never inflate item ammo above known saved value.
	if IsValid(owner) and cls and isMagGrace(owner, cls) then
		live = math.min(live, getItemMagazine(item))
	end

	item:SetData("ammo", live)
end

--- Apply Helix item mag to SWEP + ARC9 internal counters (does not wipe legitimate engine reserve).
local function syncFromHelixItem(swep, magOverride)
	if not shouldSync(swep) then
		return
	end

	suppressArc9DefaultAmmo(swep)

	local item = swep.ixItem
	local mag = magOverride ~= nil and math.max(0, math.floor(tonumber(magOverride) or 0)) or getItemMagazine(item)

	swep:SetClip1(mag)

	if swep.SetLoadedRounds then
		swep:SetLoadedRounds(mag)
	end

	if swep.SetLastLoadedRounds then
		swep:SetLastLoadedRounds(mag)
	end
end

--[[
	ARC9 Deploy() order: RestoreClip (AutoReload) -> DoDeployAnimation() -> Hook_Deploy.
	Helix Equip also SelectWeapon() *before* linking weapon.ixItem / SetClip1, so the first
	Deploy often runs without our item link. PlayAnimation("draw"/"ready") may schedule
	RestoreClip later via animation.RestoreAmmo. ARC9 Initialize also GiveAmmo via
	InitialDefaultClip at ~0.4s. Re-sync on a stagger so we win after those timers;
	skip while reloading so we do not fight in-progress reloads.
]]
local postDeployResyncGen = {}

local POST_DEPLOY_RESYNC_DELAYS = {
	0.01,
	0.08,
	0.18,
	0.3,
	0.42, -- beat ARC9 InitialDefaultClip (0.4s)
	0.5,
	0.55,
	0.75,
	1.0,
	1.25,
}

local function schedulePostDeployResync(client, weaponClass, item, reserveBefore, ammoKey)
	if not IsValid(client) or not item or not weaponClass or weaponClass == "" then
		return
	end

	local key = graceKey(client, weaponClass)
	local gen = (postDeployResyncGen[key] or 0) + 1
	postDeployResyncGen[key] = gen
	markMagGrace(client, weaponClass, 1.35)

	for _, delay in ipairs(POST_DEPLOY_RESYNC_DELAYS) do
		timer.Simple(delay, function()
			if postDeployResyncGen[key] ~= gen then
				return
			end

			if not IsValid(client) then
				return
			end

			local wep = client:GetWeapon(weaponClass)

			if not IsValid(wep) or wep.ixItem ~= item then
				return
			end

			if wep.GetReloading and wep:GetReloading() then
				return
			end

			syncFromHelixItem(wep)

			-- Mag sync can leave reserve wiped after RestoreClip filled then Clip1 was reset.
			local keyNow = ammoKey or getWeaponAmmoKey(wep)
			restoreReserveIfLower(client, keyNow, reserveBefore)
		end)
	end
end

-- Inventory guns must not AutoReload-from-reserve on draw (creates unloadable free mags).
hook.Add("ARC9_AutoReloadHook", "ixArc9MagFix_NoAutoReload", function(wep, data)
	if IsValid(wep) and wep.ARC9 and istable(wep.ixItem) and not wep.ixItem.isGrenade then
		return false
	end
end)

-- Also block AutoReload for guns we already marked (ixItem may link a tick after SelectWeapon).
hook.Add("ARC9_AutoReloadHook", "ixArc9MagFix_NoAutoReloadForced", function(wep, data)
	if IsValid(wep) and wep.ARC9 and (wep.ForceDefaultAmmo == 0 or wep.AlreadyGaveAmmo) then
		return false
	end
end)

--- Snapshot reserve *before* Deploy's AutoReload RestoreClip (Hook_Deploy is too late).
local function patchArc9DeployReserveGuard()
	local stored = weapons.GetStored("arc9_base")

	if not istable(stored) or stored._ixArc9MagFixDeployPatched then
		return istable(stored) and stored._ixArc9MagFixDeployPatched == true
	end

	local oldDeploy = stored.Deploy

	if not isfunction(oldDeploy) then
		return false
	end

	stored.Deploy = function(self, ...)
		if SERVER then
			local owner = self:GetOwner()

			if IsValid(owner) and owner:IsPlayer() and (istable(self.ixItem) or self.ForceDefaultAmmo == 0 or self.AlreadyGaveAmmo) then
				local before, ammoKey = snapshotReserve(owner, self)
				self._ixHavenReserveBefore = before
				self._ixHavenReserveAmmoKey = ammoKey
			else
				self._ixHavenReserveBefore = nil
				self._ixHavenReserveAmmoKey = nil
			end
		end

		local result = oldDeploy(self, ...)

		if SERVER then
			local owner = self:GetOwner()
			local before = self._ixHavenReserveBefore
			local ammoKey = self._ixHavenReserveAmmoKey or getWeaponAmmoKey(self)

			if IsValid(owner) and before ~= nil then
				restoreReserveIfLower(owner, ammoKey, before)
			end
		end

		return result
	end

	stored._ixArc9MagFixDeployPatched = true

	return true
end

hook.Add("InitPostEntity", "ixArc9MagFix_DeployReserveGuard", function()
	if patchArc9DeployReserveGuard() then
		return
	end

	timer.Create("ixArc9MagFix_DeployReserveGuardRetry", 1, 30, function()
		if patchArc9DeployReserveGuard() then
			timer.Remove("ixArc9MagFix_DeployReserveGuardRetry")
		end
	end)
end)

hook.Add("OnReloaded", "ixArc9MagFix_DeployReserveGuard", function()
	timer.Simple(0, function()
		local stored = weapons.GetStored("arc9_base")

		if istable(stored) then
			stored._ixArc9MagFixDeployPatched = nil
		end

		patchArc9DeployReserveGuard()
	end)
end)

hook.Add("ARC9_Hook_Deploy", "ixArc9MagFix_Deploy", function(swep, data)
	if not shouldSync(swep) then
		return data
	end

	suppressArc9DefaultAmmo(swep)

	local owner = swep:GetOwner()
	local cls = swep.GetClass and swep:GetClass()
	local item = swep.ixItem
	-- Prefer pre-Deploy snapshot (before AutoReload); fall back to live count.
	local reserveBefore = swep._ixHavenReserveBefore
	local ammoKey = swep._ixHavenReserveAmmoKey

	if reserveBefore == nil or ammoKey == nil then
		reserveBefore, ammoKey = snapshotReserve(owner, swep)
	end

	syncFromHelixItem(swep)
	restoreReserveIfLower(owner, ammoKey, reserveBefore)

	if IsValid(owner) and cls and item then
		if reserveBefore == nil or ammoKey == nil then
			reserveBefore, ammoKey = snapshotReserve(owner, swep)
		end

		schedulePostDeployResync(owner, cls, item, reserveBefore, ammoKey)
	end

	return data
end)

--- When the player selects another weapon, Helix never runs OnUnequipWeapon; item "ammo" stays stale.
--- Persist before the next Deploy re-syncs from that stale value and wipes the mag.
local lastActiveWeapon = {}

hook.Add("SetupMove", "ixArc9MagFix_PersistOnWeaponChange", function(ply, mv, cmd)
	if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then
		return
	end

	local pid = ply:EntIndex()
	local cur = ply:GetActiveWeapon()
	local prev = lastActiveWeapon[pid]

	if prev ~= cur then
		if IsValid(prev) then
			persistArc9MagToItem(prev)
		end

		lastActiveWeapon[pid] = cur
	end
end)

hook.Add("PlayerDisconnected", "ixArc9MagFix_ClearActiveWeapon", function(ply)
	if IsValid(ply) then
		local pid = ply:EntIndex()
		lastActiveWeapon[pid] = nil

		local prefix = tostring(ply:SteamID64() or pid) .. "_"
		local prefixLen = #prefix

		for key in pairs(magGraceUntil) do
			if string.sub(key, 1, prefixLen) == prefix then
				magGraceUntil[key] = nil
			end
		end

		for key in pairs(postDeployResyncGen) do
			if string.sub(key, 1, prefixLen) == prefix then
				postDeployResyncGen[key] = nil
			end
		end
	end
end)

-- Beat ARC9 Initialize's 0.4s InitialDefaultClip even when Helix links ixItem a tick later.
hook.Add("WeaponEquip", "ixArc9MagFix_SuppressDefaultAmmo", function(weapon, owner)
	if not IsValid(weapon) or not weapon.ARC9 then
		return
	end

	if not IsValid(owner) or not owner:IsPlayer() then
		return
	end

	suppressArc9DefaultAmmo(weapon)
end)

--- Helix drop hook saves weapon:Clip1() only; ARC9 may disagree with GetLoadedRounds.
local function tryGetArc9DropMag(item)
	if not item or not item.GetData or not item:GetData("equip") then
		return nil
	end

	local inventory = ix.item.inventories[item.invID]
	if not inventory then
		return nil
	end

	local owner
	for client, character in ix.util.GetCharacters() do
		if character:GetID() == inventory.owner then
			owner = client
			break
		end
	end

	if not IsValid(owner) then
		return nil
	end

	owner.carryWeapons = owner.carryWeapons or {}
	local weapon = owner.carryWeapons[item.weaponCategory]
	if not IsValid(weapon) then
		weapon = owner:GetWeapon(item.class)
	end

	if not IsValid(weapon) or not weapon.ARC9 then
		return nil
	end

	local live = getArc9MagForPersist(weapon)
	local cls = item.class

	if cls and isMagGrace(owner, cls) then
		live = math.min(live, getItemMagazine(item))
	end

	return live
end

local function itemClassIsArc9(className)
	if not isstring(className) or className == "" then
		return false
	end

	local stored = weapons.GetStored(className)

	return istable(stored) and stored.ARC9 == true
end

local function snapshotReserveForClass(client, className)
	if not IsValid(client) or not itemClassIsArc9(className) then
		return nil, nil
	end

	local stored = weapons.GetStored(className)
	local ammoKey = stored.Ammo or (stored.Primary and stored.Primary.Ammo)

	if not isstring(ammoKey) or ammoKey == "" or ammoKey == "none" then
		return nil, nil
	end

	return getReserveCount(client, ammoKey), ammoKey
end

function PLUGIN:InitializedPlugins()
	for _, def in pairs(ix.item.list) do
		if not def.isWeapon or def.isGrenade then
			continue
		end

		if not def._ixArc9MagFixDropWrapped and def.hooks and isfunction(def.hooks.drop) then
			def._ixArc9MagFixDropWrapped = true
			local oldDrop = def.hooks.drop

			def:Hook("drop", function(item, data)
				local magOverride = tryGetArc9DropMag(item)
				local ret = oldDrop(item, data)

				if magOverride ~= nil then
					item:SetData("ammo", magOverride)
				end

				return ret
			end)
		end

		-- Helix Equip removes reserve when GetAmmoCount == Clip1 and item ammo is 0.
		-- That coincidentally wipes legitimate ARC9 reserve; restore after Equip.
		if not def._ixArc9MagFixEquipWrapped and isfunction(def.Equip) and itemClassIsArc9(def.class) then
			def._ixArc9MagFixEquipWrapped = true
			local oldItemEquip = def.Equip

			def.Equip = function(item, client, bNoSelect, bNoSound)
				local reserveBefore, ammoKey = snapshotReserveForClass(client, item.class)
				local ret = oldItemEquip(item, client, bNoSelect, bNoSound)

				if IsValid(client) then
					local wep = client.carryWeapons and client.carryWeapons[item.weaponCategory]

					if not IsValid(wep) then
						wep = client:GetWeapon(item.class)
					end

					if IsValid(wep) then
						ammoKey = ammoKey or getWeaponAmmoKey(wep)
					end

					restoreReserveIfLower(client, ammoKey, reserveBefore)
				end

				return ret
			end
		end

		local oldEquip = def.OnEquipWeapon
		def.OnEquipWeapon = function(item, client, weapon)
			if isfunction(oldEquip) then
				oldEquip(item, client, weapon)
			end

			if IsValid(weapon) and weapon.ARC9 and weapon.ixItem == item then
				suppressArc9DefaultAmmo(weapon)

				local reserveBefore, ammoKey = snapshotReserve(client, weapon)

				syncFromHelixItem(weapon)
				restoreReserveIfLower(client, ammoKey, reserveBefore)

				local cls = weapon.GetClass and weapon:GetClass()
				if cls then
					if reserveBefore == nil or ammoKey == nil then
						reserveBefore, ammoKey = snapshotReserve(client, weapon)
					end

					schedulePostDeployResync(client, cls, item, reserveBefore, ammoKey)
				end
			end
		end

		local oldUnequip = def.OnUnequipWeapon
		def.OnUnequipWeapon = function(item, client, weapon)
			-- Helix clears weapon.ixItem before this runs; use item + ARC9 check only.
			if IsValid(weapon) and weapon.ARC9 then
				local live = getArc9MagForPersist(weapon)
				local cls = item.class

				if IsValid(client) and cls and isMagGrace(client, cls) then
					live = math.min(live, getItemMagazine(item))
				end

				item:SetData("ammo", live)
			end

			if isfunction(oldUnequip) then
				oldUnequip(item, client, weapon)
			end
		end
	end
end
