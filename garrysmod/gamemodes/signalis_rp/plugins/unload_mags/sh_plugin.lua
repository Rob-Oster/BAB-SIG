PLUGIN.name = "Unload mags"
PLUGIN.author = "STEAM_0:1:29606990"
PLUGIN.desc = "Unload mags for weapons."

ix.lang.AddTable("russian", {
	["Unload mags"] = "Разгрузить обойму"
})

local cache_ammo = {}

--- ARC9 (and some TFA builds) can disagree with Clip1 vs LoadedRounds.
--- Use the higher live magazine count so unload stays available and empties the gun fully.
local function getWeaponMagazineRounds(weapon, item)
	if not IsValid(weapon) then
		if item and item.GetData then
			local raw = item:GetData("ammo")
			if raw ~= nil then
				return math.max(0, math.floor(tonumber(raw) or 0))
			end
		end

		return 0
	end

	local clip = 0
	if weapon.Clip1 then
		clip = math.max(0, math.floor(tonumber(weapon:Clip1()) or 0))
	end

	local loaded = clip
	if weapon.GetLoadedRounds then
		local rawLr = weapon:GetLoadedRounds()
		if rawLr ~= nil then
			local lr = tonumber(rawLr)
			if lr and lr >= 0 then
				loaded = math.max(loaded, math.floor(lr))
			end
		end
	end

	-- Equipped item data can be ahead of a desynced Clip1 after ARC9 reload/fire.
	if item and item.GetData then
		local raw = item:GetData("ammo")
		if raw ~= nil then
			local saved = tonumber(raw)
			if saved and saved > loaded then
				loaded = math.floor(saved)
			end
		end
	end

	return loaded
end

local function clearWeaponMagazine(weapon, item)
	if IsValid(weapon) then
		if weapon.SetClip1 then
			weapon:SetClip1(0)
		end
		if weapon.SetLoadedRounds then
			weapon:SetLoadedRounds(0)
		end
		if weapon.SetLastLoadedRounds then
			weapon:SetLastLoadedRounds(0)
		end
	end

	if item and item.SetData then
		item:SetData("ammo", nil)
	end
end

local function resolveWeaponAmmoName(weaponItem, weapon)
	if IsValid(weapon) then
		-- Prefer SWEP.Ammo string used by ARC9 / custom packs (e.g. "8x22mm").
		local direct = weapon.Ammo or weapon.Primary and weapon.Primary.Ammo
		if isstring(direct) and direct ~= "" then
			return direct
		end

		local ammoType = weapon.GetPrimaryAmmoType and weapon:GetPrimaryAmmoType() or -1
		if isnumber(ammoType) and ammoType >= 0 then
			local name = game.GetAmmoName(ammoType)
			if isstring(name) and name ~= "" then
				return name
			end
		end
	end

	if weaponItem then
		if isstring(weaponItem.ammo) and weaponItem.ammo ~= "" then
			return weaponItem.ammo
		end
		if isstring(weaponItem.Ammo) and weaponItem.Ammo ~= "" then
			return weaponItem.Ammo
		end
	end

	return nil
end

local function resolveAmmoItemForUnload(weaponItem, weapon, ammoCount)
	local itemID = weaponItem and weaponItem.AmmoID or nil
	local ammoName = resolveWeaponAmmoName(weaponItem, weapon)
	if not ammoName or ammoName == "" then return nil end

	ammoCount = math.max(math.floor(tonumber(ammoCount) or 0), 0)
	if ammoCount <= 0 then return nil end

	if ix.itemforge and ix.itemforge.NormalizeAmmoType then
		ammoName = ix.itemforge.NormalizeAmmoType(ammoName) or ammoName
	end

	if ix.itemforge and ix.itemforge.GetAmmoItemDefinitions and ix.itemforge.BuildAmmoDenominationPlan then
		local defs = ix.itemforge.GetAmmoItemDefinitions(ammoName)
		local plan = ix.itemforge.BuildAmmoDenominationPlan(defs, ammoCount)
		if istable(plan) and #plan > 0 and plan[1] and plan[1].uniqueID then
			return plan[1].uniqueID
		end
	end

	if itemID then
		return itemID
	end

	itemID = cache_ammo[ammoName]
	if itemID then
		return itemID
	end

	local needle = string.lower(ammoName)
	for k, v in pairs(ix.item.list) do
		if not v.ammo then continue end
		if string.lower(tostring(v.ammo)) == needle then
			itemID = k
			cache_ammo[ammoName] = itemID
			break
		end
	end

	return itemID
end

local function getEquippedWeaponForItem(client, item)
	if not IsValid(client) or not item then return nil end

	client.carryWeapons = client.carryWeapons or {}

	local weapon = item.weaponCategory and client.carryWeapons[item.weaponCategory] or nil
	if not IsValid(weapon) and item.class then
		weapon = client:GetWeapon(item.class)
	end

	return weapon
end

local function isItemforgeAmmoDef(def)
	if not istable(def) then
		return false
	end

	if ix.itemforge and ix.itemforge.IsAmmoCountItemDef and ix.itemforge.IsAmmoCountItemDef(def) then
		return true
	end

	if ix.itemforge and ix.itemforge.IsAmmoItemDef and ix.itemforge.IsAmmoItemDef(def) then
		return true
	end

	return false
end

function PLUGIN:InitializedPlugins()
	for k, v in pairs(ix.item.list) do
		-- Legacy mag-box items only. Itemforge ammo uses rounds/stack + ixSmallFont PaintOver;
		-- stomping those after lua refresh shows stale mags_ammo in DermaDefault and breaks Split Stack UI.
		if v.ammo and v.ammoAmount and not isItemforgeAmmoDef(v) then
			v.functions.use = { -- sorry, for name order.
				name = "Load",
				tip = "useTip",
				icon = "icon16/add.png",
				OnRun = function(item)
					local ammo = item:GetData("mags_ammo", item.ammoAmount)
					if ammo < 1 then
						return true
					end

					item.player:GiveAmmo(ammo, item.ammo)
					item.player:EmitSound("items/ammo_pickup.wav", 110)

					return true
				end,
			}

			function v:OnInstanced(invID, x, y, item)
				if item.data and item.data.mags_ammo then
					item:SetData("mags_ammo", item.data.mags_ammo)
				end
			end

			if CLIENT then
				function v:PaintOver(item, w, h)
					draw.SimpleText(item:GetData("mags_ammo", item.ammoAmount), "DermaDefault", w - 5, h - 5, color_white, TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM, 1, color_black)
				end

				function v:GetDescription()
					return Format(self.description, self:GetData("mags_ammo", self.ammoAmount))
				end
			end
		elseif v.isWeapon and not v.isGrenade then
			v.functions.unloadAmmo = {
				name = "Unload Magazine",
				tip = "Unload the magazine into inventory ammo.",
				icon = "icon16/bullet_wrench.png",
				OnRun = function(item)
					local client = item.player
					if not IsValid(client) then return false end

					local char = client:GetCharacter()
					if not char then return false end

					local weapon = getEquippedWeaponForItem(client, item)
					local ammo = getWeaponMagazineRounds(weapon, item)
					if ammo <= 0 then
						client:Notify("That weapon has no rounds loaded.")
						return false
					end

					local ammoName = resolveWeaponAmmoName(item, weapon)

					-- Prefer the full ammo denomination plan so we respect per-item stack limits.
					local spawnedAny = false
					local spawnedRounds = 0
					if ix.itemforge and ammoName and ammoName ~= "" and ix.itemforge.GetAmmoItemDefinitions and ix.itemforge.BuildAmmoDenominationPlan then
						local normalized = ix.itemforge.NormalizeAmmoType and ix.itemforge.NormalizeAmmoType(ammoName) or ammoName
						local defs = ix.itemforge.GetAmmoItemDefinitions(normalized)
						local plan = ix.itemforge.BuildAmmoDenominationPlan(defs, ammo)

						if istable(plan) and #plan > 0 then
							for _, entry in ipairs(plan) do
								if entry and entry.uniqueID and entry.rounds and entry.rounds > 0 then
									local itemID = entry.uniqueID
									local rounds = math.floor(tonumber(entry.rounds) or 0)
									if rounds > 0 then
										local tbl = {
											mags_ammo = rounds,
											rounds = rounds,
											_ixforgePreserveCount = true
										}
										if (not char:GetInventory():Add(itemID, nil, tbl)) then
											ix.item.Spawn(itemID, client, nil, nil, tbl)
										end
										spawnedAny = true
										spawnedRounds = spawnedRounds + rounds
									end
								end
							end
						end
					end

					-- Fallback: old behavior if plan couldn't be built.
					if not spawnedAny then
						local itemID = resolveAmmoItemForUnload(item, weapon, ammo)
						if itemID then
							local tbl = {
								mags_ammo = ammo,
								rounds = ammo,
								_ixforgePreserveCount = true
							}
							if (not char:GetInventory():Add(itemID, nil, tbl)) then
								ix.item.Spawn(itemID, client, nil, nil, tbl)
							end
							spawnedAny = true
							spawnedRounds = ammo
						end
					end

					if not spawnedAny then
						client:Notify("No ammo item exists for " .. tostring(ammoName or "this weapon") .. ".")
						return false
					end

					clearWeaponMagazine(weapon, item)
					client:EmitSound("items/ammo_pickup.wav", 70)
					client:Notify("Unloaded " .. tostring(spawnedRounds) .. " rounds.")

					return false
				end,
				OnCanRun = function(item)
					local client = item.player
					if not IsValid(client) or not client.GetCharacter or not client:GetCharacter() then
						return false
					end

					if IsValid(item.entity) or item:GetData("equip") ~= true then
						return false
					end

					-- Allow main inv and nested bags/backpacks owned by this character.
					local owner = item.GetOwner and item:GetOwner()
					if owner ~= client then
						return false
					end

					if not item.isWeapon or item.isGrenade then
						return false
					end

					local weapon = getEquippedWeaponForItem(client, item)
					return getWeaponMagazineRounds(weapon, item) > 0
				end
			}
		end
	end
end
