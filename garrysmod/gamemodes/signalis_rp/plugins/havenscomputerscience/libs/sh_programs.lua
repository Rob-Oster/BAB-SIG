--[[
	Built-in program definitions.
	Machines ship with zero user installs normally.
]]

ix.cs = ix.cs or {}

local KB = 1024

ix.cs.RegisterProgram({
	id = "notepad",
	name = "Notepad",
	description = "A simple text editor.",
	category = "Accessories",
	icon = "signalis_os/icons/notepad.png",
	installSize = 64 * KB, -- fits on a DD diskette with room left
	-- Window factory id handled client-side by derma/cl_window_*.lua later.
	windowClass = "ixCSNotepad"
})

ix.cs.RegisterProgram({
	id = "explorer",
	name = "File Explorer",
	description = "Browse folders on this computer.",
	category = "System",
	icon = "signalis_os/icons/explorer.png",
	windowClass = "ixCSExplorer",
	system = true
})

ix.cs.RegisterProgram({
	id = "installer",
	name = "Add/Remove Programs",
	description = "Install or remove software on this computer.",
	category = "System",
	icon = "signalis_os/icons/manage_programs.png",
	windowClass = "ixCSInstaller",
	system = true
})

ix.cs.RegisterProgram({
	id = "network",
	name = "Network Connections",
	description = "View wireless link status.",
	category = "System",
	icon = "signalis_os/icons/network.png",
	windowClass = "ixCSNetwork",
	system = true
})

ix.cs.RegisterProgram({
	id = "control",
	name = "Control Panel",
	description = "System settings: computer name and other computer settings.",
	category = "System",
	icon = "signalis_os/icons/control.png",
	windowClass = "ixCSControlPanel",
	system = true
})

ix.cs.RegisterProgram({
	id = "domain_controller",
	name = "Domain Controller",
	description = "Directory services for a domain. Manage users, roles, and passwords. This host is DHCP + LAN DNS authority when the role is running. Nation/FTL DNS is relayed through BNCD.",
	category = "Server",
	icon = "signalis_os/icons/3SOS_Domain_Controller.png",
	installSize = 512 * KB, -- needs HD diskette or better
	windowClass = "ixCSDomainController",
	-- Install from Domain Controller media on a standalone host, then promote.
	system = false,
	serverRole = true,
	requireAdmin = true,
	requirePermission = "domain.manage"
})

ix.cs.RegisterProgram({
	id = "cmd",
	name = "Command Prompt",
	description = "Elevated command shell. Requires an administrator.",
	category = "System",
	icon = "signalis_os/icons/cmd.png",
	windowClass = "ixCSCmd",
	system = true,
	requireAdmin = true,
	requirePermission = "cmd.run"
})

ix.cs.RegisterProgram({
	id = "telescope",
	name = "Telescope Studio",
	description = "Integrated development environment for the PRISM language.",
	category = "Development",
	icon = "signalis_os/icons/telescope.png",
	installSize = 768 * KB, -- needs HD diskette or better
	windowClass = "ixCSTelescope"
})

ix.cs.RegisterProgram({
	id = "email",
	name = "Heimat Post",
	description = "Electronic mail client. Sign in with a real user@DOMAIN address registered on an Email Server.",
	category = "Internet",
	icon = "icon16/email.png",
	installSize = 256 * KB,
	windowClass = "ixCSEmail"
})

ix.cs.RegisterProgram({
	id = "email_server",
	name = "Email Server",
	description = "National mail host for a domain.",
	category = "Server",
	icon = "signalis_os/icons/email_server.png",
	installSize = 640 * KB,
	windowClass = "ixCSEmailServer",
	serverRole = true,
	requireAdmin = true,
	requirePermission = "domain.manage"
})

ix.cs.RegisterProgram({
	id = "npd_viewer",
	name = "National Personnel Database",
	description = "Search basic National personnel files. Requires a network uplink through a BNCD.",
	category = "Internet",
	icon = "signalis_os/icons/npd_viewer.png",
	installSize = 512 * KB,
	windowClass = "ixCSNpdViewer"
})

ix.cs.RegisterProgram({
	id = "spreadsheet",
	name = "Rechentafel",
	description = "Spreadsheet software.",
	category = "Office",
	icon = "icon16/table.png",
	installSize = 192 * KB,
	windowClass = "ixCSSpreadsheet"
})

ix.cs.RegisterProgram({
	id = "storage_mgr",
	name = "Storage Manager",
	description = "Inspect fixed disks and floppy capacity, packages, and free space.",
	category = "System",
	icon = "signalis_os/icons/storage_mgr.png",
	installSize = 96 * KB,
	windowClass = "ixCSStorage"
})

ix.cs.RegisterProgram({
	id = "storage_catalogue",
	name = "Storage Catalogue",
	description = "Scan for Storage Controllers and browse networked container inventories.",
	category = "Internet",
	icon = "signalis_os/icons/storage_catalogue.png",
	installSize = 256 * KB,
	windowClass = "ixCSStorageCatalogue"
})

ix.cs.RegisterProgram({
	id = "paint",
	name = "Bildstempel",
	description = "Indexed bitmap editor (up to 256×256). Saves .dsi image files.",
	category = "Accessories",
	icon = "signalis_os/icons/paint.png",
	installSize = 384 * KB,
	windowClass = "ixCSPaint"
})

ix.cs.RegisterProgram({
	id = "ua_management",
	name = "UA Management",
	description = "Universal Account Management Service. Sign-in, password, and OS account linking. Requires BNCD nation uplink.",
	category = "System",
	icon = "signalis_os/icons/users.png",
	windowClass = "ixCSUaManagement",
	system = true
})

ix.cs.RegisterProgram({
	id = "chess",
	name = "Nation Chess",
	description = "Nation Chess. Set display name and ELO here. Casual anytime; rated/mapwide need BNCD + UA.",
	category = "Games",
	icon = "chess/B_Pawn.png",
	installSize = 256 * KB,
	windowClass = "ixCSChess"
})
