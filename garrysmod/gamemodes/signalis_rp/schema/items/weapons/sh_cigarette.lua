ITEM.name = "Cigarette"
ITEM.description = [[A singular cigarette, rolled and labelled with one of several different brands, promising relief from the drudgery.]]
ITEM.category = "Intermediates and Junk"
ITEM.model = "models/eternalis/items/goods/cigarette.mdl"
ITEM.class = "weapon_ciga"

ITEM.weaponCategory = "smoke"

ITEM.width = 1
ITEM.height = 1

ITEM.weight = .001

ITEM.sfCombat = false
ITEM.exRender = true

ITEM.functions.FinishOff = {
	name = "Finish Off Cigarette",
	icon = "icon16/weather_clouds.png",
	OnRun = function(item)
		item.player:Notify("You finish off your cigarette.")
		return true
	end,
	OnCanRun = function(item)
		return !IsValid(item.entity)
	end
}
ITEM.iconCam = {
	pos = Vector(117.35, 148.66, 89.34),
	ang = Angle(25.25, 231.72, 43.94),
	fov = 2.25
}