local PLUGIN = PLUGIN

PLUGIN.name = "Signalis Main Menu"
PLUGIN.author = "Haven"
PLUGIN.description = "Signalis-style main menu and load progress UI."

-- Content: havens_contentpack → materials/signalis_menu/, sound/signalis_menu/

ix.config.Add("signalisTitleScroll", "", "Top newscaster scroll line on the Signalis character menu. Leave empty to hide.", nil, {
	category = "Signalis Menu"
})

ix.config.Add("signalisHeadlineScroll", "", "Second newscaster scroll line on the Signalis character menu. Leave empty to hide.", nil, {
	category = "Signalis Menu"
})

ix.lang.AddTable("english", {
	optDisableTooltipScanlines = "Disable Tooltip Scanlines?",
	optdDisableTooltipScanlines = "Turns off the CRT scanline plate on styled HUD tooltips.",
	optDisableTooltipBorders = "Disable Tooltip Borders?",
	optdDisableTooltipBorders = "Hides the white Signalis-esque frame rails around HUD tooltips.",
	optDisableLightenedTooltipRows = "Disable Lightened Tooltip Rows?",
	optdDisableLightenedTooltipRows = "Disables the subtle alternating lighter row stripes on plain tooltip rows.",
})

ix.option.Add("disableTooltipScanlines", ix.type.bool, false, {
	category = "Accessibility"
})

ix.option.Add("disableTooltipBorders", ix.type.bool, false, {
	category = "Accessibility"
})

ix.option.Add("disableLightenedTooltipRows", ix.type.bool, false, {
	category = "Accessibility"
})

ix.util.Include("sv_plugin.lua")
ix.util.Include("cl_backdrop.lua")
ix.util.Include("cl_menubar.lua")
ix.util.Include("cl_notice.lua")
ix.util.Include("cl_tooltip.lua")
ix.util.Include("cl_charload.lua")
