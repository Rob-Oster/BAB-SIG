ITEM.name = "50mm HE Shell"
ITEM.description = "High-explosive 50mm shell for Keule-L60 'Mace' and Lanza-50 field guns."
ITEM.model = "models/gredwitch/bombs/75mm_shell.mdl"
ITEM.modelScale = 50 / 75
ITEM.width = 1
ITEM.height = 2
ITEM.weight = 1.8
ITEM.category = "Emplacement"
ITEM.shellType = "HE"
-- Casing 0 = visible, warhead 1 = HE.
ITEM.bodygroups = "01"
ITEM.bodygroup = {
	["75mm shell casing"] = 0,
	["75mm shell warhead"] = 1,
}
