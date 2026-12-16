ITEM.name = "Document Case"
ITEM.model = Model("models/wick/wrbstalker/anomaly/items/wick_box_toolkit_ammo.mdl")
ITEM.description = "A small polymer case for securely storing sensitive documents."
ITEM.category = "Storage: Bags"
ITEM.skin = 0

ITEM.width = 1
ITEM.height = 1

ITEM.invWidth = 4
ITEM.invHeight = 3

ITEM.weight = 0.5

ITEM.AcceptableItems = {
    ["paper"] = true,
    ["diary"] = true,
    ["magazine"] = true,
    ["book_slim"] = true,
    ["book_small"] = true,
    ["doorlock_keycard"] = true,
    ["kohlibri_doodle"] = true,
    ["bioresonance_book"] = true,
    ["cookbook"] = true,
    ["eig_book"] = true,
    ["dictionary"] = true,
}

ITEM.AcceptableCategories = {
    ["Photos"] = true,
    ["Cards"] = true,
    ["Writing"] = true,
}
ITEM.canrename = true
ITEM.organizationenabled = true
