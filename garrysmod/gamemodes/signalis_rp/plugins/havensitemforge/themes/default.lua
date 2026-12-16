-- default theme: rounded, sleek, luxury feel. other themes can be dropped in and selected via config.

ix.itemforge.themes = ix.itemforge.themes or {}
ix.itemforge.themes.default = {
    -- main frame
    frameBg = Color(28, 30, 36, 250),
    frameTitle = Color(240, 242, 248),
    frameRadius = 12,
    framePadding = 24,

    -- sidebar / tabs
    sidebarBg = Color(22, 24, 30, 255),
    tabIdle = Color(60, 64, 76, 255),
    tabHover = Color(72, 76, 90, 255),
    tabActive = Color(42, 100, 180, 220),
    tabText = Color(220, 224, 232),
    tabTextActive = Color(255, 255, 255),
    tabRadius = 8,

    -- content area
    contentBg = Color(32, 35, 42, 255),
    contentRadius = 10,
    cardBg = Color(40, 44, 52, 255),
    cardRadius = 8,

    -- buttons
    btnPrimary = Color(52, 120, 200, 255),
    btnPrimaryHover = Color(62, 140, 220, 255),
    btnDanger = Color(180, 70, 70, 255),
    btnDangerHover = Color(200, 85, 85, 255),
    btnText = Color(255, 255, 255),
    btnRadius = 8,

    -- list/table
    listHeaderBg = Color(50, 54, 64, 255),
    listRowEven = Color(38, 41, 50, 255),
    listRowOdd = Color(44, 48, 58, 255),
    listRowHover = Color(58, 62, 74, 255),
    listText = Color(230, 232, 240),
    listTextDim = Color(160, 164, 176),

    -- inputs
    inputBg = Color(24, 26, 32, 255),
    inputBorder = Color(70, 74, 88, 255),
    inputFocus = Color(52, 100, 180, 200),
    inputText = Color(240, 242, 248),
    inputPlaceholder = Color(120, 124, 140),
    inputRadius = 6,

    -- fonts (use existing helix or generic)
    fontTitle = "ixSubTitleFont",
    fontSmall = "ixSmallFont",
    fontTiny = "ixSmallFont",
}
