if (!CLIENT) then return end

ix.cs = ix.cs or {}
ix.cs.actions = ix.cs.actions or {}

-- GMod reliable messages top out near 64KB. Leave headroom for action + id WriteStrings.
local NET_EXTRA_MAX = 48000

function ix.cs.actions.Send(action, id, extra)
	action = tostring(action or "")
	id = tostring(id or "")

	if (#action > 64) then
		action = string.sub(action, 1, 64)
	end

	if (#id > 512) then
		id = string.sub(id, 1, 512)
	end

	if (isstring(extra) and #extra > NET_EXTRA_MAX) then
		local ply = LocalPlayer()

		if (IsValid(ply)) then
			ply:Notify("That request is too large to send. Shorten the text and try again.")
		end

		return false
	end

	net.Start("ixCSAction")
		net.WriteString(action)
		net.WriteString(id)

		if (isstring(extra)) then
			net.WriteString(extra)
		end
	net.SendToServer()

	return true
end

function ix.cs.actions.Install(programId)
	ix.cs.actions.Send("install", programId)
end

function ix.cs.actions.Uninstall(programId)
	ix.cs.actions.Send("uninstall", programId)
end

function ix.cs.actions.ServiceArm(programId, intervalSeconds)
	local json = util.TableToJSON({interval = tonumber(intervalSeconds) or 30}) or "{}"
	ix.cs.actions.Send("service_arm", programId or "", json)
end

function ix.cs.actions.ServiceDisarm(programId)
	ix.cs.actions.Send("service_disarm", programId or "")
end

function ix.cs.actions.Launch(programId)
	ix.cs.actions.Send("launch", programId)
end

function ix.cs.actions.ElevateLaunch(programId, username, password, purpose)
	local json = util.TableToJSON({
		username = username,
		password = password,
		purpose = purpose or "launch"
	}) or "{}"
	ix.cs.actions.Send("elevate_launch", programId, json)
end

function ix.cs.actions.CreateLocalProfile(username, password)
	local json = util.TableToJSON({username = username, password = password}) or "{}"
	ix.cs.actions.Send("create_profile", "", json)
end

function ix.cs.actions.ChangeOwnPassword(oldPassword, newPassword)
	local json = util.TableToJSON({oldPassword = oldPassword, newPassword = newPassword}) or "{}"
	ix.cs.actions.Send("change_password", "", json)
end

function ix.cs.actions.InstallFromDomain(programId)
	ix.cs.actions.Send("domain_install", programId or "")
end

function ix.cs.actions.DomainPromote(domainName)
	local json = util.TableToJSON({domain = domainName}) or "{}"
	ix.cs.actions.Send("domain_promote", "", json)
end

function ix.cs.actions.DomainShareProgram(programId, bShare)
	local json = util.TableToJSON({programId = programId, share = bShare != false}) or "{}"
	ix.cs.actions.Send("domain_share", programId or "", json)
end

function ix.cs.actions.DomainSetSettings(settings)
	local json = util.TableToJSON(settings or {}) or "{}"
	ix.cs.actions.Send("domain_settings", "", json)
end

function ix.cs.actions.CloseWindow(windowId)
	ix.cs.actions.Send("close_window", windowId)
end

function ix.cs.actions.SaveWindowLayout(windowId, layout)
	local json = util.TableToJSON(layout or {}) or "{}"
	ix.cs.actions.Send("window_layout", windowId or "", json)
end

function ix.cs.actions.DomainDirectory()
	ix.cs.actions.Send("domain_directory", "")
end

function ix.cs.actions.DomainUserCreate(username, password, roleId, mustChangePassword)
	local json = util.TableToJSON({
		username = username,
		password = password,
		roleId = roleId,
		mustChangePassword = mustChangePassword == true
	}) or "{}"
	ix.cs.actions.Send("domain_user_create", "", json)
end

function ix.cs.actions.DomainUserSetPassword(username, password, mustChangePassword)
	local json = util.TableToJSON({
		username = username,
		password = password,
		mustChangePassword = mustChangePassword == true
	}) or "{}"
	ix.cs.actions.Send("domain_user_password", "", json)
end

function ix.cs.actions.DomainUserSetRole(username, roleId)
	local json = util.TableToJSON({username = username, roleId = roleId}) or "{}"
	ix.cs.actions.Send("domain_user_role", "", json)
end

function ix.cs.actions.DomainUserDelete(username)
	local json = util.TableToJSON({username = username}) or "{}"
	ix.cs.actions.Send("domain_user_delete", "", json)
end

function ix.cs.actions.SaveLayout(layout)
	local json = util.TableToJSON(layout or {}) or "[]"
	ix.cs.actions.Send("save_layout", "", json)
end

function ix.cs.actions.SetupStandalone(username, password)
	local json = util.TableToJSON({username = username, password = password}) or "{}"
	ix.cs.actions.Send("setup_standalone", "", json)
end

function ix.cs.actions.SetupDomain(domain, username, password)
	local json = util.TableToJSON({domain = domain, username = username, password = password}) or "{}"
	ix.cs.actions.Send("setup_domain", "", json)
end

function ix.cs.actions.Login(username, password, keepSignedIn)
	local json = util.TableToJSON({
		username = username,
		password = password,
		keepSignedIn = keepSignedIn == true
	}) or "{}"
	ix.cs.actions.Send("login", "", json)
end

function ix.cs.actions.Logout()
	ix.cs.actions.Send("logout", "")
end

function ix.cs.actions.ListFs(path)
	ix.cs.actions.Send("list_fs", path or "Computer")
end

function ix.cs.actions.InsertDiskette(itemID, slotIndex)
	local json = util.TableToJSON({itemID = itemID, slot = slotIndex or 1}) or "{}"
	ix.cs.actions.Send("insert_diskette", tostring(itemID or ""), json)
end

function ix.cs.actions.EjectDiskette(slotIndex)
	ix.cs.actions.Send("eject_diskette", tostring(slotIndex or 1))
end

function ix.cs.actions.CopyFs(fromPath, toPath)
	local json = util.TableToJSON({from = fromPath or "", to = toPath or ""}) or "{}"
	ix.cs.actions.Send("fs_copy", fromPath or "", json)
end

function ix.cs.actions.SetHostname(hostname)
	local json = util.TableToJSON({hostname = hostname}) or "{}"
	ix.cs.actions.Send("set_hostname", "", json)
end

function ix.cs.actions.SetWallpaper(wallpaperId)
	local json = util.TableToJSON({wallpaper = wallpaperId}) or "{}"
	ix.cs.actions.Send("set_wallpaper", "", json)
end

function ix.cs.actions.SetAudio(volume, muted)
	local json = util.TableToJSON({
		volume = volume,
		muted = muted
	}) or "{}"
	ix.cs.actions.Send("set_audio", "", json)
end

function ix.cs.actions.CmdMkdir(path)
	ix.cs.actions.Send("cmd_mkdir", path or "/")
end

function ix.cs.actions.CmdDel(path)
	ix.cs.actions.Send("cmd_del", path or "")
end

function ix.cs.actions.CmdType(path)
	ix.cs.actions.Send("cmd_type", path or "")
end

function ix.cs.actions.CmdTree(path)
	ix.cs.actions.Send("cmd_tree", path or "/")
end

function ix.cs.actions.CmdPing(target)
	ix.cs.actions.Send("cmd_ping", target or "")
end

function ix.cs.actions.CmdNetUser(username)
	ix.cs.actions.Send("cmd_netuser", username or "")
end

function ix.cs.actions.PrismRun(source, path)
	local json = util.TableToJSON({source = source or "", path = path or ""}) or "{}"
	ix.cs.actions.Send("prism_run", "", json)
end

function ix.cs.actions.PrismSave(source, path)
	local json = util.TableToJSON({source = source or "", path = path or ""}) or "{}"
	ix.cs.actions.Send("prism_save", "", json)
end

function ix.cs.actions.PrismLoad(path)
	ix.cs.actions.Send("prism_load", path or "/Projects/main.prm")
end

function ix.cs.actions.PrismCompile(source, name, bInstall, bPublish)
	local json = util.TableToJSON({
		source = source or "",
		name = name or "PRISM App",
		install = bInstall == true,
		publish = bPublish == true
	}) or "{}"
	ix.cs.actions.Send("prism_compile", "", json)
end

function ix.cs.actions.PrismExec(programId, eventKind, eventId, extra)
	extra = istable(extra) and extra or {}
	local json = util.TableToJSON({
		eventKind = eventKind or "",
		eventId = eventId or "",
		key = extra.key or eventId or "",
		dt = tonumber(extra.dt) or 0,
		mx = tonumber(extra.mx) or 0,
		my = tonumber(extra.my) or 0
	}) or "{}"
	ix.cs.actions.Send("prism_exec", programId or "", json)
end

function ix.cs.actions.App(appAction, data)
	data = istable(data) and data or {}
	data.action = appAction
	local json = util.TableToJSON(data) or "{}"

	-- Last-resort trim for huge string fields (notes/body/blob) so SAVE cannot overflow.
	if (#json > NET_EXTRA_MAX) then
		local budget = math.max(256, NET_EXTRA_MAX - 2048)

		for _, key in ipairs({"notes", "body", "blob", "source", "details", "text"}) do
			if (isstring(data[key]) and #data[key] > 256) then
				data[key] = string.sub(data[key], 1, math.min(#data[key], budget))
			end
		end

		json = util.TableToJSON(data) or "{}"
	end

	return ix.cs.actions.Send("app", appAction or "", json)
end
