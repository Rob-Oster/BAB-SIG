ITEM.name = "Bullet Casing, 50mm"
ITEM.description = "Empty 50mm brass case for field gun shells. Fresh-drawn or recovered after firing."
ITEM.model = "models/gredwitch/bombs/75mm_shell.mdl"
ITEM.wholescale = 50 / 75
ITEM.width = 1
ITEM.height = 2
ITEM.weight = 0.45
ITEM.category = "Ammunition"
ITEM.shellType = "Empty"
-- Casing visible, empty warhead tip (same look as spent ejecta).
ITEM.bodygroups = "02"
ITEM.bodygroup = {
	[0] = 0,
	[1] = 2,
	["75mm shell casing"] = 0,
	["75mm shell warhead"] = 2,
}

ITEM.stackable = true
ITEM.stacklimit = 5
ITEM.exRender = true
ITEM.iconCam = {
	pos = Vector(12, 0, 200),
	ang = Angle(90, 0, 0),
	fov = 8,
}

if (ix.itemforge and ix.itemforge.SetupStackBehavior) then
	ix.itemforge.SetupStackBehavior(ITEM, ITEM)
end
