
ITEM.name = "T-39 Defensive Grenade"
ITEM.description = [[A stick hand-grenade with a single explosive head with a shrapnel sleeve. The charge is labeled 'Defensive'; unlike its 'Offensive' cousin, this can be thrown from an entrenched posture, but should never be chased due to friendly fire risks; this grenade splatters shrapnel in a horrifying area. A reproduction made in the image of model from a long-dead empire. Also called a Stielhandgranate.]]

ITEM.model = "models/weapons/tfa_doi/w_stielhandgranate.mdl"
ITEM.class = "tfa_doi_m24"

ITEM.weaponCategory = "grenade"

ITEM.width = 1
ITEM.height = 1

ITEM.weight = 1

ITEM.exRender = true

ITEM.isGrenade = true
ITEM.ixSingleUseThrowable = true
ITEM.sfGrenade = true

ITEM.sfCombat = true
ITEM.sfCategory = "martial"
ITEM.sfGroup = "grenade"
ITEM.sfDamage = "2d6"
ITEM.sfDamageType = "piercing"
ITEM.sfExtraDamage = "2d6"
ITEM.sfExtraDamageType = "sonic"
ITEM.sfTraits = { "splash", "thrown", "analog" }
-- sfRange = throw / placement distance. sfBurstRadius = detonation radius.
ITEM.sfPersistentDamage = {
  { damage = "1d6", damageType = "bleed", on = "failure" },
}
ITEM.sfRange = 35
ITEM.sfBurstRadius = 25
ITEM.sfReload = 0
ITEM.sfBulk = 1
ITEM.sfHands = 1

if SERVER then
	local WEP_CLASS = "tfa_doi_m24"
	local lastLoaded = {}

	local function stickTimerName(itemId)
		return "ix_sticknade_" .. tostring(itemId)
	end

	local function stopSticknadeWatch(itemId)
		local name = stickTimerName(itemId)
		if timer.Exists(name) then
			timer.Remove(name)
		end
		lastLoaded[itemId] = nil
	end

	local function roundsOnWeapon(wep, client)
		if not IsValid(wep) or not IsValid(client) then
			return 0
		end

		local clip = math.max(0, math.floor(tonumber(wep:Clip1()) or 0))
		local ammoType = wep:GetPrimaryAmmoType()
		local reserve = (ammoType and ammoType >= 0) and client:GetAmmoCount(ammoType) or 0

		return math.max(0, clip + reserve)
	end

	local function consumeSticknade(itemInst, client, itemId)
		if itemInst and itemInst.Remove then
			itemInst:Remove()
		end

		if IsValid(client) and IsValid(client:GetWeapon(WEP_CLASS)) then
			client:StripWeapon(WEP_CLASS)
		end

		stopSticknadeWatch(itemId)
	end

	local function startSticknadeWatch(item, client)
		local itemId = item.id
		if not itemId then
			return
		end

		stopSticknadeWatch(itemId)

		local name = stickTimerName(itemId)
		timer.Create(name, 0.05, 0, function()
			if not IsValid(client) or not client:Alive() then
				stopSticknadeWatch(itemId)
				return
			end

			local char = client:GetCharacter()
			if not char then
				stopSticknadeWatch(itemId)
				return
			end

			local inv = char:GetInventory()
			local itemInst = inv and inv.GetItemByID and (inv:GetItemByID(itemId) or inv:GetItemByID(itemId, true))
			if not itemInst or not itemInst.ixSingleUseThrowable or not itemInst:GetData("equip") then
				stopSticknadeWatch(itemId)
				return
			end

			local wep = client:GetWeapon(WEP_CLASS)
			local prev = lastLoaded[itemId]

			if not IsValid(wep) or wep:GetClass() ~= WEP_CLASS then
				if prev and prev > 0 then
					consumeSticknade(itemInst, client, itemId)
				end

				return
			end

			if wep.ixItem and wep.ixItem ~= itemInst then
				return
			end

			local loaded = roundsOnWeapon(wep, client)

			if prev == nil then
				lastLoaded[itemId] = loaded
				return
			end

			if loaded <= 0 and prev > 0 then
				consumeSticknade(itemInst, client, itemId)
				return
			end

			lastLoaded[itemId] = loaded
		end)
	end

	function ITEM:OnEquipWeapon(client, weapon)
		if IsValid(client) and self.uniqueID then
			client.ixSf2eLastGrenadeUID = self.uniqueID
		end

		startSticknadeWatch(self, client)
	end

	function ITEM:OnUnequipWeapon(client, weapon)
		if self.id then
			stopSticknadeWatch(self.id)
		end
	end
end

ITEM.iconCam = {
	pos = Vector(-85.18, -7.09, -181.09),
	ang = Angle(-65.29, 4.78, 43.99),
	fov = 2.5
}