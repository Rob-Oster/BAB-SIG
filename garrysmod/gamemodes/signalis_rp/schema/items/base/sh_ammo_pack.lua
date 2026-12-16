-- Sealed ammo packaging (box / carton). Not loadable, not stack-counted like loose rounds.
-- Lives in schema/items/base so it exists before schema/items/ammo/* register
-- (plugins load after the schema).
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

-- Behavior is applied by havensitemforge (patchExistingAmmoItems / ApplyAmmoPackBehavior)
-- after the plugin libs load; schema initializes before plugins.
if ix.itemforge and ix.itemforge.ApplyAmmoPackBehavior then
	ix.itemforge.ApplyAmmoPackBehavior(ITEM)
end
