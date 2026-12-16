-- Sealed ammo packaging base (box / carton).
-- Schema also has schema/items/base/sh_ammo_pack.lua so pack items can resolve at schema load.
-- This plugin copy refreshes behavior after itemforge libs are available.
ITEM.name = "Ammo Pack Base"
ITEM.model = "models/Items/BoxSRounds.mdl"
ITEM.width = 1
ITEM.height = 1
ITEM.category = "Ammunition"
ITEM.description = "A sealed package of ammunition."
ITEM.ammo = "pistol"
ITEM.ammoPack = "box"
ITEM.ammoAmount = 1
ITEM.stackable = false
ITEM.spawnfullstack = true
ITEM.useSound = "items/ammo_pickup.wav"

if ix.itemforge and ix.itemforge.ApplyAmmoPackBehavior then
	ix.itemforge.ApplyAmmoPackBehavior(ITEM)
end
