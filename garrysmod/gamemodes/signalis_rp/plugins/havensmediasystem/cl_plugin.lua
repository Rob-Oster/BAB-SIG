if not CLIENT then return end

ix.havenMedia = ix.havenMedia or {}
ix.havenMedia.clientState = ix.havenMedia.clientState or {}
ix.havenMedia.steamNameCache = ix.havenMedia.steamNameCache or {}

ix.util.Include("libs/cl_youtube.lua")
ix.util.Include("libs/cl_audio.lua")
ix.util.Include("derma/cl_music_menu.lua")
ix.util.Include("derma/cl_jukebox_menu.lua")
ix.util.Include("derma/cl_cassette_editor.lua")

local function getTheme()
	if ix.itemforge and ix.itemforge.GetTheme then
		return ix.itemforge.GetTheme()
	end

	return {
		frameBg = Color(28, 30, 36, 250),
		frameTitle = Color(240, 242, 248),
		sidebarBg = Color(22, 24, 30, 255),
		contentBg = Color(32, 35, 42, 255),
		btnPrimary = Color(52, 120, 200, 255),
		btnPrimaryHover = Color(62, 140, 220, 255),
		btnText = Color(255, 255, 255),
		listText = Color(230, 232, 240),
		listTextDim = Color(160, 164, 176),
		tabActive = Color(42, 100, 180, 220)
	}
end

function ix.havenMedia.GetTheme()
	return getTheme()
end

function ix.havenMedia.SendAction(action, payload)
	net.Start("ixHavenMediaAction")
	net.WriteString(action)
	net.WriteTable(payload or {})
	net.SendToServer()
end

hook.Add("PopulateMenuBar", "ixHavenMediaCMenuButton", function(menuBar)
	if not IsValid(menuBar) then return end

	local button = menuBar:AddOrGetMenu("Media")
	button:AddOption("Open Haven Media Console", function()
		ix.havenMedia.SendAction("requestOpen", {})
	end)
end)

net.Receive("ixHavenMediaOpen", function()
	if IsValid(ix.gui.havenMediaFrame) then
		ix.gui.havenMediaFrame:Remove()
	end

	ix.gui.havenMediaFrame = vgui.Create("ixHavenMediaFrame")
end)

net.Receive("ixHavenMediaState", function()
	local payload = net.ReadTable() or {}
	ix.havenMedia.clientState = payload
	ix.havenMedia.ApplyAudioState(payload)

	if IsValid(ix.gui.havenMediaFrame) and ix.gui.havenMediaFrame.OnStateSync then
		ix.gui.havenMediaFrame:OnStateSync(payload)
	end
end)

net.Receive("ixHavenMediaJukeboxState", function()
	local ent = net.ReadEntity()
	local session = net.ReadTable() or {}

	if IsValid(ent) then
		ix.havenMedia.StoreJukeboxState(ent, session)
	end

	if IsValid(ix.gui.havenJukeboxFrame) and ix.gui.havenJukeboxFrame.OnJukeboxSync then
		ix.gui.havenJukeboxFrame:OnJukeboxSync(ent, session)
	end
end)

net.Receive("ixHavenMediaJukeboxOpen", function()
	local ent = net.ReadEntity()
	local session = net.ReadTable() or {}

	if not IsValid(ent) then return end

	ix.havenMedia.StoreJukeboxState(ent, session)

	if IsValid(ix.gui.havenJukeboxFrame) then
		ix.gui.havenJukeboxFrame:Remove()
	end

	ix.gui.havenJukeboxFrame = vgui.Create("ixHavenJukeboxFrame")
	ix.gui.havenJukeboxFrame:SetJukebox(ent, session)
end)

net.Receive("ixHavenMediaToast", function()
	local text = net.ReadString()
	if LocalPlayer().Notify then
		LocalPlayer():Notify(text)
	else
		chat.AddText(Color(120, 180, 255), "[Media] ", color_white, text)
	end
end)
