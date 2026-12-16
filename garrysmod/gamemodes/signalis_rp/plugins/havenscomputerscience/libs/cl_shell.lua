if (!CLIENT) then return end

ix.cs = ix.cs or {}
ix.cs.shell = ix.cs.shell or {}

ix.cs.shell.session = nil
ix.cs.shell.entity = nil
ix.cs.shell.frame = nil

function ix.cs.shell.Close(bNotifyServer)
	if (IsValid(ix.cs.shell.frame)) then
		ix.cs.shell.frame:Remove()
	end

	ix.cs.shell.frame = nil
	ix.cs.shell.session = nil
	ix.cs.shell.entity = nil

	if (bNotifyServer != false) then
		net.Start("ixCSCloseDesktop")
		net.SendToServer()
	end
end

function ix.cs.shell.Open(entity, session)
	ix.cs.shell.Close(false)

	ix.cs.shell.entity = entity
	ix.cs.shell.session = session

	local frame = vgui.Create("ixCSDesktop")
	frame:SetSession(session, entity)
	frame:MakePopup()
	-- Size/pos already restored from client cookies in ixCSDesktop:Init.

	ix.cs.shell.frame = frame
end

function ix.cs.shell.ApplySync(session)
	ix.cs.shell.session = session

	if (IsValid(ix.cs.shell.frame) and ix.cs.shell.frame.SetSession) then
		ix.cs.shell.frame:SetSession(session, ix.cs.shell.entity)
	end
end

net.Receive("ixCSOpenDesktop", function()
	local entity = net.ReadEntity()
	local session = net.ReadTable()

	if (!istable(session)) then
		return
	end

	ix.cs.shell.Open(entity, session)
end)

net.Receive("ixCSCloseDesktop", function()
	ix.cs.shell.Close(false)
end)

net.Receive("ixCSSessionSync", function()
	local session = net.ReadTable()

	if (istable(session)) then
		ix.cs.shell.ApplySync(session)
	end
end)

net.Receive("ixCSFsList", function()
	local path = net.ReadString()
	local entries = net.ReadTable() or {}

	if (IsValid(ix.cs.shell.frame) and ix.cs.shell.frame.DispatchFsList) then
		ix.cs.shell.frame:DispatchFsList(path, entries)
	end
end)

net.Receive("ixCSDomainDirectory", function()
	local directory = net.ReadTable() or {}

	if (IsValid(ix.cs.shell.frame) and ix.cs.shell.frame.ApplyDomainDirectory) then
		ix.cs.shell.frame:ApplyDomainDirectory(directory)
	end
end)

net.Receive("ixCSCmdReply", function()
	local kind = net.ReadString()
	local payload = net.ReadTable() or {}

	if (IsValid(ix.cs.shell.frame) and ix.cs.shell.frame.DispatchCmdReply) then
		ix.cs.shell.frame:DispatchCmdReply(kind, payload)
	end
end)

net.Receive("ixCSPrismResult", function()
	local ok = net.ReadBool()
	local result = net.ReadTable() or {}
	result.ok = ok

	if (IsValid(ix.cs.shell.frame) and ix.cs.shell.frame.DispatchPrismResult) then
		ix.cs.shell.frame:DispatchPrismResult(result)
	end
end)

net.Receive("ixCSAppResult", function()
	local kind = net.ReadString()
	local payload = net.ReadTable() or {}

	if (IsValid(ix.cs.shell.frame) and ix.cs.shell.frame.DispatchAppResult) then
		ix.cs.shell.frame:DispatchAppResult(kind, payload)
	end
end)

net.Receive("ixCSImageStream", function()
	local phase = net.ReadString()
	local path = net.ReadString()
	local meta = {}

	if (phase == "begin") then
		meta.w = net.ReadUInt(9)
		meta.h = net.ReadUInt(9)
		meta.palette = net.ReadTable() or {}
	elseif (phase == "band") then
		meta.y = net.ReadUInt(9)
		meta.rows = net.ReadUInt(8)
		meta.pixels = net.ReadTable() or {}
	end

	if (IsValid(ix.cs.shell.frame) and ix.cs.shell.frame.DispatchImageStream) then
		ix.cs.shell.frame:DispatchImageStream(phase, path, meta)
	end
end)
