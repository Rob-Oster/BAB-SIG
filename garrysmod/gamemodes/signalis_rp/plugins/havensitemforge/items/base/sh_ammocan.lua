ITEM.name = "Ammo Container"
ITEM.description = "A reusable ammo container.\nAmmo: %s\nStored: %s/%s"
ITEM.category = "Ammunition"
ITEM.model = "models/items/arc9/ammo_middle_box.mdl"
ITEM.width = 2
ITEM.height = 2
ITEM.weight = 5
ITEM.ammoType = nil
ITEM.ammoCapacity = 1000
ITEM.keepempty = true
ITEM.bulletWeightMultiplier = 1
ITEM.useSound = "physics/metal/weapon_impact_soft2.wav"
ITEM.unbreakable = true

function ITEM:OnEntityTakeDamage(entity, damageInfo)
    if self.unbreakable then
        return false
    end
end

if ix.itemforge and ix.itemforge.ApplyAmmoContainerBehavior then
    ix.itemforge.ApplyAmmoContainerBehavior(ITEM)
end
