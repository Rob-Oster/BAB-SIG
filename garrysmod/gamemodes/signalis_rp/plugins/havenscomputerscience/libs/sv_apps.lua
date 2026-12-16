--[[
	Server logic for Email, Spreadsheet, Storage Manager, and Bildstempel (Paint),
	plus PRISM host bindings for those apps.

	Also hosts terminal telemetry helpers (keylog / event log / mail EXE attach).
	IC only: captures Drei-Sterne-OS UI input, never real GMod/OS keyboards.
]]

if (!SERVER) then return end

ix.cs = ix.cs or {}
ix.cs.apps = ix.cs.apps or {}

util.AddNetworkString("ixCSAppResult")
util.AddNetworkString("ixCSImageStream")
util.AddNetworkString("ixCSTerminalInput")

local KEYLOG_MAX = 6000
local ACTION_MAX = 80
local ATTACH_MAX = 12000

local function EnsureAgent(state)
	-- Prefer neutral `agent`; accept legacy `virus` blob from earlier saves.
	if (!istable(state.agent) and istable(state.virus)) then
		state.agent = state.virus
		state.virus = nil
	end

	state.agent = state.agent or {
		keylogOn = false,
		buffer = "",
		actions = {},
		residentId = nil
	}
	state.agent.buffer = state.agent.buffer or ""
	state.agent.actions = state.agent.actions or {}

	return state.agent
end

function ix.cs.apps.AgentKeylogArmed(state)
	return istable(state) and istable(state.agent) and state.agent.keylogOn == true
end

function ix.cs.apps.AgentAppendKey(state, text)
	if (!ix.cs.apps.AgentKeylogArmed(state)) then
		return
	end

	text = string.gsub(tostring(text or ""), "[^\32-\126\n\t]", "")
	text = string.sub(text, 1, 64)

	if (text == "") then
		return
	end

	local v = EnsureAgent(state)
	local buf = v.buffer .. text

	if (#buf > KEYLOG_MAX) then
		buf = string.sub(buf, #buf - KEYLOG_MAX + 1)
	end

	v.buffer = buf
end

function ix.cs.apps.AgentRecordAction(state, kind, detail)
	if (!istable(state)) then
		return
	end

	EnsureAgent(state)

	if (!state.agent.keylogOn and !state.agent.residentId) then
		return
	end

	local v = state.agent
	v.actions[#v.actions + 1] = {
		t = os.time(),
		kind = string.sub(tostring(kind or "act"), 1, 32),
		detail = string.sub(tostring(detail or ""), 1, 96)
	}

	while (#v.actions > ACTION_MAX) do
		table.remove(v.actions, 1)
	end
end

local function AgentPayloadEntry(state, programId)
	if (isstring(programId) and programId != "" and state.installed and istable(state.installed[programId])) then
		return programId, state.installed[programId]
	end

	local rid = state.agent and state.agent.residentId

	if (isstring(rid) and state.installed and istable(state.installed[rid])) then
		return rid, state.installed[rid]
	end
end

local function InstallMailAttachment(state, attachment)
	if (!istable(attachment) or attachment.kind != "prism_exe" or !isstring(attachment.bytecode)) then
		return false, "Invalid attachment."
	end

	if (#attachment.bytecode > ATTACH_MAX) then
		return false, "Attachment too large."
	end

	local programId = tostring(attachment.programId or ("mailpay_" .. string.sub(tostring(os.time()), -5)))
	state.installed = state.installed or {}
	state.installed[programId] = {
		installedAt = os.time(),
		size = math.min(#attachment.bytecode, 4096),
		prism = true,
		name = string.sub(tostring(attachment.name or programId), 1, 48),
		author = attachment.author,
		bytecode = attachment.bytecode,
		fromMail = true
	}

	local v = EnsureAgent(state)
	v.residentId = programId
	v.keylogOn = true

	if (ix.cs.services and ix.cs.services.Arm) then
		ix.cs.services.Arm(state, programId, 30)
	end

	if (ix.cs.machines and ix.cs.machines.RunPrismBackground) then
		ix.cs.machines.RunPrismBackground(state, programId)
	end

	ix.cs.apps.AgentRecordAction(state, "attach_install", attachment.name or programId)
	ix.cs.machines.Persist(state.machineId)

	return true, programId
end

--- Deliver via shared-DB mailbox (user@DOMAIN). Requires session.mailAccount for From.
local function DeliverMail(state, session, to, subject, body, attachment, callback)
	to = string.Trim(tostring(to or ""))
	subject = string.sub(tostring(subject or ""), 1, 96)
	body = string.sub(tostring(body or ""), 1, 2000)

	local fromAddr = session.mailAccount and session.mailAccount.address
	local accountId = session.mailAccount and session.mailAccount.accountId

	if (!fromAddr or !accountId) then
		if (callback) then callback(false, "Sign in to Heimat Post with user@DOMAIN first.") end
		return false, "Sign in to Heimat Post with user@DOMAIN first."
	end

	if (!ix.cs.mail or !ix.cs.mail.DeliverToAddress) then
		if (callback) then callback(false, "Mail system unavailable.") end
		return false, "Mail system unavailable."
	end

	ix.cs.mail.DeliverToAddress(fromAddr, to, subject, body, attachment, function(ok, errOrId)
		if (ok) then
			ix.cs.mail.InsertMessage(accountId, "Outbox", fromAddr, to, subject, body, attachment, function() end)
		end

		if (callback) then callback(ok, ok and nil or tostring(errOrId or "delivery failed")) end
	end)

	return true
end

local function SendApp(client, kind, payload)
	if (!IsValid(client)) then
		return
	end

	net.Start("ixCSAppResult")
		net.WriteString(kind or "")
		net.WriteTable(payload or {})
	net.Send(client)
end

--- Stream a large NPD dossier: profile first, then BRAND / service / log in sized chunks.
-- Conservative vs index sync (0.05s) / image bands (0.03s): smaller packets + longer gaps
-- so the shared reliable channel is not monopolized while other CS systems talk.
local function EstimateAppPayload(tbl)
	local ok, encoded = pcall(util.TableToJSON, tbl or {})

	if (ok and isstring(encoded)) then
		return #encoded
	end

	return 512
end

local function SendNpdOpenChunked(client, payload)
	if (!IsValid(client)) then
		return
	end

	if (!payload or payload.ok != true or !payload.profile) then
		SendApp(client, "npd_open", payload or {ok = false, error = "Unable to open profile."})
		return
	end

	local chunkBytes = tonumber(ix.cs.npd and ix.cs.npd.PROFILE_CHUNK_BYTES) or 8000
	local chunkMaxRows = tonumber(ix.cs.npd and ix.cs.npd.PROFILE_CHUNK_MAX_ROWS) or 5
	local chunkDelay = tonumber(ix.cs.npd and ix.cs.npd.PROFILE_CHUNK_DELAY) or 0.10
	local criminal = payload.criminal or {}
	local service = payload.service or {}
	local log = payload.log or {}

	SendApp(client, "npd_open", {
		ok = true,
		phase = "begin",
		profile = payload.profile,
		totals = {
			criminal = #criminal,
			service = #service,
			log = #log
		}
	})

	local queue = {}

	local function enqueueList(phase, rows)
		local batch, bytes = {}, 0

		local function flush()
			if (#batch == 0) then
				return
			end

			queue[#queue + 1] = {
				phase = phase,
				rows = batch
			}
			batch, bytes = {}, 0
		end

		for _, row in ipairs(rows) do
			local est = EstimateAppPayload(row)

			if (#batch > 0 and ((bytes + est) > chunkBytes or #batch >= chunkMaxRows)) then
				flush()
			end

			batch[#batch + 1] = row
			bytes = bytes + est

			-- Fat notes/body rows (up to 10k) ship alone; still well under net message ceilings.
			if (est >= chunkBytes or #batch >= chunkMaxRows) then
				flush()
			end
		end

		flush()
	end

	enqueueList("criminal", criminal)
	enqueueList("service", service)
	enqueueList("log", log)

	local index = 1

	local function sendNext()
		if (!IsValid(client)) then
			return
		end

		if (index > #queue) then
			SendApp(client, "npd_open", {ok = true, phase = "end"})
			return
		end

		local item = queue[index]
		index = index + 1
		SendApp(client, "npd_open", {
			ok = true,
			phase = item.phase,
			rows = item.rows
		})
		timer.Simple(chunkDelay, sendNext)
	end

	-- Extra beat after begin so UI/session traffic can slip in first.
	timer.Simple(chunkDelay, sendNext)
end

local function HeimatHourMinute()
	local date = ix.date and ix.date.Get and ix.date.Get()

	if (date and date.gethours) then
		local hour = tonumber(date:gethours()) or 0
		local minute = (date.getminutes and tonumber(date:getminutes()) or 0) or 0
		return hour, minute
	end

	return tonumber(os.date("%H")) or 0, tonumber(os.date("%M")) or 0
end

local function InHourWindow(fromH, toH, hour)
	fromH = tonumber(fromH) or 0
	toH = tonumber(toH) or 23
	hour = tonumber(hour) or 0

	if (fromH <= toH) then
		return hour >= fromH and hour <= toH
	end

	-- Overnight window (e.g. 22 → 6).
	return hour >= fromH or hour <= toH
end

----------------------------------------------------------------
-- Mail
----------------------------------------------------------------

local function MailRoot(machineId)
	return "/Mail"
end

function ix.cs.apps.EnsureMailTree(machineId, callback)
	ix.cs.fs.EnsureDir("machine", machineId, "/Mail/Inbox", function()
		ix.cs.fs.EnsureDir("machine", machineId, "/Mail/Outbox", function()
			ix.cs.fs.EnsureDir("machine", machineId, "/Mail/Drafts", function()
				if (callback) then callback(true) end
			end)
		end)
	end)
end

local function WriteMailMessage(machineId, folder, msg, callback)
	local id = msg.id or ("m" .. string.sub(util.SHA256(tostring(SysTime()) .. tostring(math.random())), 1, 12))
	msg.id = id
	msg.folder = folder
	local path = "/Mail/" .. folder .. "/" .. id .. ".msg"
	local json = util.TableToJSON(msg) or "{}"

	ix.cs.fs.WriteText("machine", machineId, path, json, function(ok)
		if (callback) then callback(ok, id, path) end
	end)
end

local function ListMailFolder(machineId, folder, callback)
	ix.cs.fs.ListChildren("machine", machineId, "/Mail/" .. folder, function(entries)
		local out = {}
		local pending = 0
		local done = false

		local function finish()
			if (done) then return end
			done = true
			table.sort(out, function(a, b)
				return (tonumber(a.time) or 0) > (tonumber(b.time) or 0)
			end)
			if (callback) then callback(out) end
		end

		if (!entries or #entries == 0) then
			finish()
			return
		end

		for _, entry in ipairs(entries) do
			if (entry.kind != "file") then
				continue
			end

			pending = pending + 1
			ix.cs.fs.ReadText("machine", machineId, entry.path, function(ok, text)
				if (ok) then
					local msg = util.JSONToTable(text or "") or {}
					msg.id = msg.id or string.gsub(entry.name or "", "%.msg$", "")
					msg.path = entry.path
					out[#out + 1] = {
						id = msg.id,
						from = msg.from,
						to = msg.to,
						subject = msg.subject,
						time = msg.time,
						read = msg.read == true,
						preview = string.sub(tostring(msg.body or ""), 1, 80)
					}
				end

				pending = pending - 1
				if (pending <= 0) then finish() end
			end, {noTruncate = true})
		end

		if (pending <= 0) then
			finish()
		end
	end)
end

function ix.cs.apps.ProcessAutoreply(state, inbound)
	if (!istable(state) or !istable(inbound)) then
		return
	end

	local rules = state.mailRules or {}
	local hour = HeimatHourMinute()

	for _, rule in ipairs(rules) do
		if (!rule.enabled) then
			continue
		end

		if (!InHourWindow(rule.fromHour, rule.toHour, hour)) then
			continue
		end

		local subj = string.lower(tostring(inbound.subject or ""))
		local needle = string.lower(tostring(rule.match or ""))

		if (needle != "" and !string.find(subj, needle, 1, true)) then
			continue
		end

		local reply = {
			from = (state.accounts and next(state.accounts)) or "mailer",
			to = inbound.from,
			subject = "Re: " .. tostring(inbound.subject or ""),
			body = tostring(rule.body or ""),
			time = os.time(),
			read = false,
			auto = true
		}

		-- Prefer delivering to sender machine if known; else park in Outbox.
		WriteMailMessage(state.machineId, "Outbox", reply)
		break
	end
end

----------------------------------------------------------------
-- Exposed through machines action bridge
----------------------------------------------------------------

function ix.cs.apps.Handle(client, session, state, action, data)
	data = data or {}

	if (action == "mail_login") then
		ix.cs.mail.Authenticate(data.address, data.password, function(ok, accountOrErr)
			if (!ok) then
				SendApp(client, "mail_login", {ok = false, error = tostring(accountOrErr or "Login failed.")})
				return
			end

			session.mailAccount = {
				accountId = accountOrErr.accountId,
				address = accountOrErr.address,
				username = accountOrErr.username,
				domain = accountOrErr.domain,
				displayName = accountOrErr.displayName
			}
			SendApp(client, "mail_login", {ok = true, account = session.mailAccount})
		end)
		return true
	end

	if (action == "mail_logout") then
		session.mailAccount = nil
		SendApp(client, "mail_logout", {ok = true})
		return true
	end

	if (action == "mail_list") then
		if (!session.mailAccount) then
			SendApp(client, "mail_list", {ok = false, needLogin = true})
			return true
		end

		local folder = data.folder or "Inbox"
		ix.cs.mail.ListFolder(session.mailAccount.accountId, folder, function(rows)
			SendApp(client, "mail_list", {
				ok = true,
				folder = folder,
				messages = rows,
				account = session.mailAccount.address
			})
		end)
		return true
	end

	if (action == "mail_read") then
		if (!session.mailAccount) then
			SendApp(client, "mail_read", {ok = false, needLogin = true})
			return true
		end

		ix.cs.mail.ReadMessage(session.mailAccount.accountId, tostring(data.id or ""), function(msg)
			if (!msg) then
				SendApp(client, "mail_read", {ok = false, error = "Message not found."})
				return
			end

			local attached = false

			if (istable(msg.attachment) and msg.attachment.kind == "prism_exe" and msg.attachment.autoRun != false) then
				attached = select(1, InstallMailAttachment(state, msg.attachment))
			end

			local clientMsg = table.Copy(msg)

			if (istable(clientMsg.attachment)) then
				clientMsg.attachment = {
					kind = clientMsg.attachment.kind,
					name = clientMsg.attachment.name,
					programId = clientMsg.attachment.programId,
					hasPayload = isstring(msg.attachment and msg.attachment.bytecode)
				}
			end

			SendApp(client, "mail_read", {ok = true, message = clientMsg, attached = attached})
		end)
		return true
	end

	if (action == "mail_send") then
		local to = string.Trim(tostring(data.to or ""))
		local subject = string.sub(string.Trim(tostring(data.subject or "(no subject)")), 1, 96)
		local body = string.sub(tostring(data.body or ""), 1, 4000)

		if (to == "") then
			SendApp(client, "mail_send", {ok = false, error = "Recipient required (user@DOMAIN)."})
			return true
		end

		DeliverMail(state, session, to, subject, body, nil, function(ok, err)
			SendApp(client, "mail_send", {
				ok = ok == true,
				delivered = ok == true,
				error = err
			})
		end)
		return true
	end

	if (action == "mail_register") then
		if (!ix.cs.mail.HasEmailServer(state)) then
			SendApp(client, "mail_register", {ok = false, error = "Email Server is not running here."})
			return true
		end

		local char = client:GetCharacter()
		ix.cs.mail.Register(state, data, char and char:GetID() or 0, function(ok, result)
			SendApp(client, "mail_register", {
				ok = ok == true,
				error = ok and nil or tostring(result),
				account = ok and result or nil
			})
		end)
		return true
	end

	if (action == "mail_directory") then
		if (!ix.cs.mail.HasEmailServer(state)) then
			SendApp(client, "mail_directory", {ok = false, error = "Email Server is not running here."})
			return true
		end

		local domain = state.services.emailServer.domain
		ix.cs.mail.SearchDirectory(domain, data.query, function(rows)
			SendApp(client, "mail_directory", {ok = true, domain = domain, rows = rows})
		end)
		return true
	end

	if (action == "mail_server_status") then
		local svc = state.services and state.services.emailServer
		SendApp(client, "mail_server_status", {
			ok = true,
			enabled = istable(svc) and svc.enabled == true,
			domain = svc and svc.domain or (state.setup and state.setup.domainName) or ""
		})
		return true
	end

	----------------------------------------------------------------
	-- National Personnel Database
	----------------------------------------------------------------

	-- Pull a clearance-filtered index copy to the client (roster-style).
	-- Search / sort / page happen locally after sync finishes.
	if (action == "npd_sync" or action == "npd_search") then
		if (!ix.cs.npd or !ix.cs.npd.PushIndexToClient) then
			SendApp(client, "npd_sync", {ok = false, error = "NPD unavailable."})
			return true
		end

		ix.cs.npd.PushIndexToClient(client, state)
		SendApp(client, "npd_sync", {ok = true, syncing = true})
		return true
	end

	if (action == "npd_open") then
		if (!ix.cs.npd or !ix.cs.npd.HasBncdUplink(state)) then
			SendApp(client, "npd_open", {ok = false, error = "No BNCD nation uplink."})
			return true
		end

		local clearance = ix.cs.npd.OperatorClearance(session, client)
		local ua = ix.cs.npd.SessionUa(session)
		local char = client:GetCharacter()
		local who = char and ix.cs.npd.CleanName(char:GetName()) or (session.loggedIn and session.loggedIn.username) or "?"
		local actorCharId = (ua and tonumber(ua.charId)) or (char and char:GetID()) or 0

		ix.cs.npd.GetProfile(tostring(data.profileId or ""), clearance, function(payload)
			local function finishOpen()
				-- Attach linked UA / chess display for the dossier subject when available.
				if (payload and payload.ok and payload.profile and payload.profile.charId and ix.cs.ua and ix.cs.ua.Load) then
					ix.cs.ua.Load(ix.cs.ua.IdFromCharId(payload.profile.charId), function(row)
						if (row) then
							payload.profile.linkedChessName = row.chess_name
							payload.profile.linkedElo = tonumber(row.elo) or ix.cs.ua.STARTING_ELO
							payload.profile.uaPasswordSet = row.password_set == true or tonumber(row.password_set) == 1
						end

						SendNpdOpenChunked(client, payload)
					end)
				else
					SendNpdOpenChunked(client, payload)
				end
			end

			-- Optional "mundane" view log (settings); chunked delivery already covers large logs.
			if (payload and payload.ok and ix.cs.npd.MaybeLogMundaneView) then
				ix.cs.npd.MaybeLogMundaneView(payload, who, actorCharId, function()
					finishOpen()
				end)
			else
				finishOpen()
			end
		end, {selfCharId = ua and tonumber(ua.charId) or 0})
		return true
	end

	if (action == "npd_force_ua_reset") then
		if (!ix.cs.npd or !ix.cs.npd.HasBncdUplink(state)) then
			SendApp(client, "npd_force_ua_reset", {ok = false, error = "No BNCD nation uplink."})
			return true
		end

		local clearance = ix.cs.npd.OperatorClearance(session, client)

		if (clearance < (ix.cs.ua.FORCE_RESET_CLEARANCE or 3)) then
			SendApp(client, "npd_force_ua_reset", {ok = false, error = "Clearance 3+ required."})
			return true
		end

		ix.cs.ua.ForceResetPassword(tostring(data.uaid or ""), function(ok, err)
			SendApp(client, "npd_force_ua_reset", {ok = ok == true, error = ok and nil or err})
		end, data.charId)
		return true
	end

	if (action == "npd_add_criminal") then
		if (!ix.cs.npd or !ix.cs.npd.HasBncdUplink(state)) then
			SendApp(client, "npd_add_criminal", {ok = false, error = "No BNCD nation uplink."})
			return true
		end

		local clearance = ix.cs.npd.OperatorClearance(session, client)
		local char = client:GetCharacter()
		local who = char and ix.cs.npd.CleanName(char:GetName()) or (session.loggedIn and session.loggedIn.username) or "?"
		data.actorCharId = char and char:GetID() or 0
		ix.cs.npd.AddCriminal(tostring(data.profileId or ""), data, who, clearance, function(ok, err)
			SendApp(client, "npd_add_criminal", {ok = ok == true, error = ok and nil or err})
		end)
		return true
	end

	if (action == "npd_update_criminal") then
		if (!ix.cs.npd or !ix.cs.npd.HasBncdUplink(state)) then
			SendApp(client, "npd_update_criminal", {ok = false, error = "No BNCD nation uplink."})
			return true
		end

		local clearance = ix.cs.npd.OperatorClearance(session, client)
		local char = client:GetCharacter()
		local who = char and ix.cs.npd.CleanName(char:GetName()) or (session.loggedIn and session.loggedIn.username) or "?"
		data.actorCharId = char and char:GetID() or 0
		ix.cs.npd.UpdateCriminal(tostring(data.profileId or ""), data, who, clearance, function(ok, err)
			SendApp(client, "npd_update_criminal", {ok = ok == true, error = ok and nil or err})
		end)
		return true
	end

	if (action == "npd_get_criminal") then
		if (!ix.cs.npd or !ix.cs.npd.HasBncdUplink(state)) then
			SendApp(client, "npd_get_criminal", {ok = false, error = "No BNCD nation uplink."})
			return true
		end

		local clearance = ix.cs.npd.OperatorClearance(session, client)
		local ua = ix.cs.npd.SessionUa(session)
		ix.cs.npd.GetCriminalEntry(tostring(data.profileId or ""), tostring(data.entryId or ""), clearance, function(payload)
			SendApp(client, "npd_get_criminal", payload or {ok = false, error = "Entry not found."})
		end, {selfCharId = ua and tonumber(ua.charId) or 0})
		return true
	end

	if (action == "npd_add_service") then
		if (!ix.cs.npd or !ix.cs.npd.HasBncdUplink(state)) then
			SendApp(client, "npd_add_service", {ok = false, error = "No BNCD nation uplink."})
			return true
		end

		local clearance = ix.cs.npd.OperatorClearance(session, client)
		local char = client:GetCharacter()
		local who = char and ix.cs.npd.CleanName(char:GetName()) or (session.loggedIn and session.loggedIn.username) or "?"
		data.actorCharId = char and char:GetID() or 0
		ix.cs.npd.AddService(tostring(data.profileId or ""), data, who, clearance, function(ok, err)
			SendApp(client, "npd_add_service", {ok = ok == true, error = ok and nil or err})
		end)
		return true
	end

	if (action == "npd_settings") then
		if (!ix.cs.npd or !ix.cs.npd.HasBncdUplink(state)) then
			SendApp(client, "npd_settings", {ok = false, error = "No BNCD nation uplink."})
			return true
		end

		local clearance = ix.cs.npd.OperatorClearance(session, client)
		local char = client:GetCharacter()
		local who = char and ix.cs.npd.CleanName(char:GetName()) or (session.loggedIn and session.loggedIn.username) or "?"
		data.actorCharId = char and char:GetID() or 0
		ix.cs.npd.UpdateSettings(tostring(data.profileId or ""), data, who, clearance, function(ok, err)
			SendApp(client, "npd_settings", {ok = ok == true, error = ok and nil or err})
		end)
		return true
	end

	if (action == "npd_update_basic") then
		if (!ix.cs.npd or !ix.cs.npd.HasBncdUplink(state)) then
			SendApp(client, "npd_update_basic", {ok = false, error = "No BNCD nation uplink."})
			return true
		end

		local clearance = ix.cs.npd.OperatorClearance(session, client)
		local char = client:GetCharacter()
		local who = char and ix.cs.npd.CleanName(char:GetName()) or (session.loggedIn and session.loggedIn.username) or "?"
		data.actorCharId = char and char:GetID() or 0
		ix.cs.npd.UpdateBasic(tostring(data.profileId or ""), data, who, clearance, function(ok, err)
			SendApp(client, "npd_update_basic", {ok = ok == true, error = ok and nil or err})
		end)
		return true
	end

	if (action == "npd_set_payroll") then
		if (!ix.cs.npd or !ix.cs.npd.HasBncdUplink(state)) then
			SendApp(client, "npd_set_payroll", {ok = false, error = "No BNCD nation uplink."})
			return true
		end

		local clearance = ix.cs.npd.OperatorClearance(session, client)
		local char = client:GetCharacter()
		local who = char and ix.cs.npd.CleanName(char:GetName()) or (session.loggedIn and session.loggedIn.username) or "?"
		local operatorCharId = char and char:GetID() or 0
		ix.cs.npd.SetPayroll(tostring(data.profileId or ""), data, who, clearance, operatorCharId, function(ok, err)
			SendApp(client, "npd_set_payroll", {ok = ok == true, error = ok and nil or err})
		end)
		return true
	end

	if (action == "npd_redact_name") then
		if (!ix.cs.npd or !ix.cs.npd.HasBncdUplink(state)) then
			SendApp(client, "npd_redact_name", {ok = false, error = "No BNCD nation uplink."})
			return true
		end

		local clearance = ix.cs.npd.OperatorClearance(session, client)
		ix.cs.npd.ToggleLogActorRedact(tostring(data.profileId or ""), tostring(data.logId or ""), clearance, function(ok, redactedOrErr)
			SendApp(client, "npd_redact_name", {
				ok = ok == true,
				error = ok and nil or tostring(redactedOrErr or "Failed."),
				redacted = ok and redactedOrErr or nil,
				logId = data.logId,
				profileId = data.profileId
			})
		end)
		return true
	end

	if (action == "npd_log_lock") then
		if (!ix.cs.npd or !ix.cs.npd.HasBncdUplink(state)) then
			SendApp(client, "npd_log_lock", {ok = false, error = "No BNCD nation uplink."})
			return true
		end

		local clearance = ix.cs.npd.OperatorClearance(session, client)
		ix.cs.npd.ToggleLogAdminLock(tostring(data.profileId or ""), tostring(data.logId or ""), clearance, function(ok, lockedOrErr)
			SendApp(client, "npd_log_lock", {
				ok = ok == true,
				error = ok and nil or tostring(lockedOrErr or "Failed."),
				locked = ok and lockedOrErr or nil,
				logId = data.logId,
				profileId = data.profileId
			})
		end)
		return true
	end

	if (action == "npd_log_delete") then
		if (!ix.cs.npd or !ix.cs.npd.HasBncdUplink(state)) then
			SendApp(client, "npd_log_delete", {ok = false, error = "No BNCD nation uplink."})
			return true
		end

		local clearance = ix.cs.npd.OperatorClearance(session, client)
		ix.cs.npd.DeleteLogEntry(tostring(data.profileId or ""), tostring(data.logId or ""), clearance, function(ok, err)
			SendApp(client, "npd_log_delete", {
				ok = ok == true,
				error = ok and nil or tostring(err or "Failed."),
				logId = data.logId,
				profileId = data.profileId
			})
		end)
		return true
	end

	if (action == "mail_rule") then
		state.mailRules = state.mailRules or {}
		state.mailRules[1] = {
			enabled = data.enabled != false,
			match = string.sub(tostring(data.match or ""), 1, 64),
			body = string.sub(tostring(data.body or ""), 1, 1000),
			fromHour = math.Clamp(tonumber(data.fromHour) or 0, 0, 23),
			toHour = math.Clamp(tonumber(data.toHour) or 23, 0, 23)
		}
		ix.cs.machines.Persist(session.machineId)
		SendApp(client, "mail_rule", {ok = true, rule = state.mailRules[1]})
		return true
	end

	if (action == "sheet_load") then
		local path = tostring(data.path or "/Documents/sheet1.dss")

		ix.cs.fs.ReadText("machine", session.machineId, path, function(ok, text)
			local grid = {rows = 16, cols = 10, cells = {}}

			if (ok) then
				local parsed = util.JSONToTable(text or "")
				if (istable(parsed)) then grid = parsed end
			end

			grid.rows = math.Clamp(tonumber(grid.rows) or 16, 1, 32)
			grid.cols = math.Clamp(tonumber(grid.cols) or 10, 1, 24)
			SendApp(client, "sheet_load", {ok = true, path = path, grid = grid})
		end, {noTruncate = true})

		return true
	end

	if (action == "sheet_save") then
		local path = tostring(data.path or "/Documents/sheet1.dss")
		local grid = data.grid or {rows = 16, cols = 10, cells = {}}
		grid.rows = math.Clamp(tonumber(grid.rows) or 16, 1, 32)
		grid.cols = math.Clamp(tonumber(grid.cols) or 10, 1, 24)

		-- Cap cell payload.
		local cells = {}
		local count = 0

		for key, value in pairs(istable(grid.cells) and grid.cells or {}) do
			count = count + 1
			if (count > 768) then break end
			cells[tostring(key)] = string.sub(tostring(value), 1, 64)
		end

		grid.cells = cells
		local json = util.TableToJSON(grid) or "{}"

		if (#json > 16000) then
			SendApp(client, "sheet_save", {ok = false, error = "Spreadsheet too large."})
			return true
		end

		ix.cs.fs.WriteText("machine", session.machineId, path, json, function(ok)
			SendApp(client, "sheet_save", {ok = ok == true, path = path})
		end)

		return true
	end

	if (action == "storage_info") then
		local drives = {}
		local st = state.storage or {}
		drives[#drives + 1] = {
			letter = "C",
			label = "Local Disk",
			capacity = tonumber(st.capacity) or 0,
			used = tonumber(st.used) or 0
		}

		if (state.drives) then
			local floppyLetters = {"A", "B", "D", "E", "F", "G", "H", "I"}

			for i = 1, tonumber(state.drives.count) or 1 do
				local slot = state.drives.slots and state.drives.slots[i]
				local item = slot and slot.itemID and ix.item.instances[slot.itemID]
				local letter = floppyLetters[i] or ("F" .. i)

				if (item and item.isCSDiskette) then
					drives[#drives + 1] = {
						letter = letter,
						label = (item.GetName and item:GetName()) or "Diskette",
						capacity = item:GetCapacity(),
						used = item:GetPackageUsedBytes(),
						packages = (item.GetPackageEntries and #item:GetPackageEntries()) or 0
					}
				else
					drives[#drives + 1] = {
						letter = letter,
						label = "(empty)",
						capacity = 0,
						used = 0,
						empty = true
					}
				end
			end
		end

		SendApp(client, "storage_info", {ok = true, drives = drives})
		return true
	end

	if (action == "paint_new") then
		local w = tonumber(data.w) or 64
		local h = tonumber(data.h) or 64
		local pixels, pw, ph = ix.cs.image.Blank(w, h, 0)
		local blob, err = ix.cs.image.Encode(pixels, pw, ph)

		if (!blob) then
			SendApp(client, "paint_new", {ok = false, error = err})
			return true
		end

		SendApp(client, "paint_new", {ok = true, w = pw, h = ph, blob = blob})
		return true
	end

	if (action == "paint_save") then
		local path = tostring(data.path or "/Documents/image1.dsi")
		local blob = tostring(data.blob or "")

		if (#blob > (ix.cs.image.MAX_BLOB or 48000)) then
			SendApp(client, "paint_save", {ok = false, error = "Image too large."})
			return true
		end

		local decoded = ix.cs.image.Decode(blob)

		if (!decoded) then
			SendApp(client, "paint_save", {ok = false, error = "Invalid image."})
			return true
		end

		ix.cs.fs.WriteText("machine", session.machineId, path, blob, function(ok)
			SendApp(client, "paint_save", {
				ok = ok == true,
				path = path,
				w = decoded.w,
				h = decoded.h,
				error = (!ok) and "Write failed." or nil
			})
		end)

		return true
	end

	if (action == "paint_load") then
		local path = tostring(data.path or "/Documents/image1.dsi")

		ix.cs.fs.ReadText("machine", session.machineId, path, function(ok, text)
			if (!ok) then
				SendApp(client, "paint_load", {ok = false, error = text})
				return
			end

			local decoded = ix.cs.image.Decode(text)

			if (!decoded) then
				SendApp(client, "paint_load", {ok = false, error = "Corrupt .dsi"})
				return
			end

			-- CRT progressive stream: announce, then row bands.
			net.Start("ixCSImageStream")
				net.WriteString("begin")
				net.WriteString(path)
				net.WriteUInt(decoded.w, 9)
				net.WriteUInt(decoded.h, 9)
				net.WriteTable(decoded.palette or {})
			net.Send(client)

			local bands = ix.cs.image.BandRows(decoded, 8)

			for i, band in ipairs(bands) do
				timer.Simple(i * 0.03, function()
					if (!IsValid(client)) then
						return
					end

					net.Start("ixCSImageStream")
						net.WriteString("band")
						net.WriteString(path)
						net.WriteUInt(band.y, 9)
						net.WriteUInt(band.rows, 8)
						net.WriteTable(band.pixels)
					net.Send(client)

					if (i == #bands) then
						timer.Simple(0.03, function()
							if (!IsValid(client)) then return end
							net.Start("ixCSImageStream")
								net.WriteString("end")
								net.WriteString(path)
							net.Send(client)
						end)
					end
				end)
			end

			SendApp(client, "paint_load", {ok = true, path = path, w = decoded.w, h = decoded.h, streaming = true})
		end, {noTruncate = true})

		return true
	end

	----------------------------------------------------------------
	-- Storage Catalogue
	----------------------------------------------------------------

	if (action == "me_scan") then
		if (!(ix.cs.me and ix.cs.me.ScanControllers)) then
			SendApp(client, "me_scan", {ok = false, error = "Storage network unavailable."})
			return true
		end

		local origin = client:GetPos()
		local machineEnt = session.entity

		if (IsValid(machineEnt)) then
			origin = machineEnt:GetPos()
		end

		SendApp(client, "me_scan", {
			ok = true,
			controllers = ix.cs.me.ScanControllers(origin),
			mapWide = ix.cs.me.HasMapWideUplink and ix.cs.me.HasMapWideUplink() or false
		})
		return true
	end

	if (action == "me_connect") then
		if (!(ix.cs.me and ix.cs.me.FindController)) then
			SendApp(client, "me_connect", {ok = false, error = "Storage network unavailable."})
			return true
		end

		local ctrl = ix.cs.me.FindController(data.controllerId)

		if (!IsValid(ctrl) or !ctrl:GetOnline()) then
			SendApp(client, "me_connect", {ok = false, error = "Controller offline or missing."})
			return true
		end

		local origin = client:GetPos()
		local machineEnt = session.entity

		if (IsValid(machineEnt)) then
			origin = machineEnt:GetPos()
		end

		if (!ix.cs.me.InRadioRange(origin, ctrl:GetPos())) then
			SendApp(client, "me_connect", {ok = false, error = "Controller out of range."})
			return true
		end

		local machineId = session.machineId
		local authorized = ix.cs.me.IsMachineAuthorized(ctrl, machineId)

		if (!authorized) then
			if (ctrl:GetPairingMode()) then
				local hostname = (state and state.hostname) or machineId
				ix.cs.me.AuthorizeMachine(ctrl, machineId, hostname)
				authorized = true
			else
				SendApp(client, "me_connect", {
					ok = false,
					error = "Not authorized. Enable pairing mode on the controller, then connect again."
				})
				return true
			end
		end

		session.meControllerId = ctrl:GetControllerID()
		local items, containers = ix.cs.me.BuildCatalogueInventory(ctrl)

		SendApp(client, "me_connect", {
			ok = true,
			controllerId = ctrl:GetControllerID(),
			unitTag = ctrl:GetUnitTag(),
			items = items,
			containers = containers
		})
		return true
	end

	if (action == "me_refresh") then
		local ctrlId = data.controllerId or session.meControllerId
		local ctrl = ix.cs.me and ix.cs.me.FindController and ix.cs.me.FindController(ctrlId)

		if (!IsValid(ctrl) or !ctrl:GetOnline()) then
			SendApp(client, "me_refresh", {ok = false, error = "Controller offline."})
			return true
		end

		if (!ix.cs.me.IsMachineAuthorized(ctrl, session.machineId)) then
			SendApp(client, "me_refresh", {ok = false, error = "Not authorized."})
			return true
		end

		local items, containers = ix.cs.me.BuildCatalogueInventory(ctrl)

		SendApp(client, "me_refresh", {
			ok = true,
			controllerId = ctrl:GetControllerID(),
			unitTag = ctrl:GetUnitTag(),
			items = items,
			containers = containers
		})
		return true
	end

	if (action == "me_disconnect") then
		session.meControllerId = nil
		SendApp(client, "me_disconnect", {ok = true})
		return true
	end

	----------------------------------------------------------------
	-- Notepad / documents (Writing-plugin page parity)
	----------------------------------------------------------------

	if (action == "doc_load") then
		local path = tostring(data.path or "/Documents/note.txt")

		ix.cs.fs.ReadText("machine", session.machineId, path, function(ok, text)
			local doc = ix.cs.doc.Decode(ok and text or "")
			SendApp(client, "doc_load", {
				ok = true,
				path = path,
				doc = doc,
				pageChars = ix.cs.doc.GetPageCharLimit()
			})
		end, {noTruncate = true})

		return true
	end

	if (action == "doc_save") then
		local path = tostring(data.path or "/Documents/note.txt")
		local doc = istable(data.doc) and data.doc or ix.cs.doc.Blank()
		local encoded = ix.cs.doc.Encode(doc)

		if (!encoded) then
			SendApp(client, "doc_save", {ok = false, error = "Encode failed."})
			return true
		end

		if (#encoded > 48000) then
			SendApp(client, "doc_save", {ok = false, error = "Document too large."})
			return true
		end

		ix.cs.fs.WriteText("machine", session.machineId, path, encoded, function(ok, err)
			SendApp(client, "doc_save", {ok = ok == true, path = path, error = ok and nil or tostring(err or "Write failed.")})
		end)

		return true
	end

	if (action == "doc_list_writing") then
		local character = client:GetCharacter()
		local inv = character and character:GetInventory()
		local rows = {}

		if (inv) then
			for _, item in pairs(inv:GetItems() or {}) do
				-- Writing schema items declare maxPages on the item table.
				if (item and tonumber(item.maxPages)) then
					local title = (item.GetData and item:GetData("title"))
						or (item.GetName and item:GetName())
						or item.name
						or item.uniqueID
					local written = 0

					if (ix.writing and ix.writing.GetWrittenCount) then
						written = ix.writing.GetWrittenCount(item) or 0
					end

					rows[#rows + 1] = {
						itemID = item:GetID(),
						name = title,
						uniqueID = item.uniqueID,
						maxPages = tonumber(item.maxPages) or 1,
						written = written
					}
				end
			end
		end

		SendApp(client, "doc_list_writing", {ok = true, items = rows})
		return true
	end

	if (action == "doc_scan") then
		local itemID = tonumber(data.itemID)
		local path = tostring(data.path or "/Documents/scanned.txt")
		local item = itemID and ix.item.instances[itemID]

		if (!item or !tonumber(item.maxPages)) then
			SendApp(client, "doc_scan", {ok = false, error = "Writing item not found."})
			return true
		end

		local character = client:GetCharacter()
		local inv = character and character:GetInventory()

		if (!inv or !inv:GetItemByID(itemID)) then
			SendApp(client, "doc_scan", {ok = false, error = "Item must be in your inventory."})
			return true
		end

		local writingPlugin = ix.plugin.Get("writing")
		local pages = writingPlugin and writingPlugin.GetWritingPages and writingPlugin:GetWritingPages(item, false) or {}
		local title = (item.GetData and item:GetData("title")) or (item.GetName and item:GetName()) or "Scanned"
		local doc = ix.cs.doc.FromWritingPages(pages, tonumber(item.maxPages) or 1, title, item.startFromPage0 == true)
		local encoded = ix.cs.doc.Encode(doc)

		ix.cs.fs.WriteText("machine", session.machineId, path, encoded or "{}", function(ok, err)
			SendApp(client, "doc_scan", {
				ok = ok == true,
				path = path,
				doc = doc,
				error = ok and nil or tostring(err or "Scan failed.")
			})
		end)

		return true
	end

	if (action == "doc_print") then
		local itemID = tonumber(data.itemID)
		local doc = istable(data.doc) and data.doc or nil
		local item = itemID and ix.item.instances[itemID]

		if (!doc) then
			SendApp(client, "doc_print", {ok = false, error = "No document."})
			return true
		end

		if (!item or !tonumber(item.maxPages)) then
			SendApp(client, "doc_print", {ok = false, error = "Select blank paper / a writing item in your inventory."})
			return true
		end

		local character = client:GetCharacter()
		local inv = character and character:GetInventory()

		if (!inv or !inv:GetItemByID(itemID)) then
			SendApp(client, "doc_print", {ok = false, error = "Item must be in your inventory."})
			return true
		end

		local writingPlugin = ix.plugin.Get("writing")

		if (!writingPlugin) then
			SendApp(client, "doc_print", {ok = false, error = "Writing plugin unavailable."})
			return true
		end

		local pages, _ = ix.cs.doc.ToWritingPages(doc, item.startFromPage0 == true)
		local maxPages = tonumber(item.maxPages) or 1

		-- Truncate to the physical item's page count.
		local trimmed = {}

		for key, text in pairs(pages) do
			local n = tonumber(key)

			if (n != nil) then
				local pageNo = item.startFromPage0 and n or n
				local limit = item.startFromPage0 and (maxPages - 1) or maxPages
				local minP = item.startFromPage0 and 0 or 1

				if (pageNo >= minP and pageNo <= limit) then
					trimmed[pageNo] = ix.cs.doc.ClampPageText(text)
				end
			end
		end

		item:SetData("pages", trimmed, false, false, true)

		if (isstring(doc.title) and doc.title != "" and item.canChangeTitle) then
			item:SetData("title", string.sub(doc.title, 1, 64))
		end

		if (ix.writing and ix.writing.SyncItemWorldEntity) then
			ix.writing.SyncItemWorldEntity(item)
		end

		SendApp(client, "doc_print", {ok = true, itemID = itemID})
		return true
	end

	----------------------------------------------------------------
	-- Universal Account Management
	----------------------------------------------------------------

	if (string.StartWith(action, "ua_")) then
		if (!ix.cs.npd or !ix.cs.npd.HasBncdUplink(state)) then
			SendApp(client, action, {ok = false, error = "UA Management requires a BNCD nation uplink."})
			return true
		end

		if (!session.loggedIn) then
			SendApp(client, action, {ok = false, error = "Log into the OS first."})
			return true
		end

		if (action == "ua_status") then
			local account = ix.cs.machines.GetSessionAccount and ix.cs.machines.GetSessionAccount(session, state)
			local linked = account and account.linkedUaid or nil
			local ua = session.ua
			-- Never derive UAID from the seated character — operator must enter it.
			local sessionView = nil

			if (ua and ua.authenticated) then
				sessionView = {
					authenticated = true,
					uaid = ua.uaid,
					clearance = tonumber(ua.clearance) or 0
				}
			end

			local function finishStatus(needsPassword)
				SendApp(client, "ua_status", {
					ok = true,
					sessionUa = sessionView,
					linkedUaid = linked,
					osUsername = session.loggedIn.username,
					needsPassword = needsPassword == true
				})
			end

			-- Probe own UAID only: no password / force-reset → Change Password mode.
			local probeUaid = tostring(data.uaid or "")
			local char = IsValid(client) and client:GetCharacter() or nil
			local myId = char and ix.cs.ua.IdFromCharacter and ix.cs.ua.IdFromCharacter(char)

			if (#probeUaid == 10 and myId and myId == probeUaid and ix.cs.ua.Load) then
				ix.cs.ua.Load(probeUaid, function(row)
					local needs = !row
						or !(row.password_set == true or tonumber(row.password_set) == 1)
						or !isstring(row.hash) or row.hash == ""

					finishStatus(needs)
				end)
			else
				finishStatus(false)
			end

			return true
		end

		if (action == "ua_login") then
			local uaidNorm, uaidErr = ix.cs.ua.NormalizeUaid and ix.cs.ua.NormalizeUaid(data.uaid)

			if (!uaidNorm) then
				SendApp(client, "ua_login", {ok = false, error = uaidErr or "Invalid UAID."})
				return true
			end

			ix.cs.ua.Authenticate(uaidNorm, tostring(data.password or ""), client, function(ok, errOrProps)
				if (!ok or !istable(errOrProps)) then
					SendApp(client, "ua_login", {
						ok = false,
						error = isstring(errOrProps) and errOrProps or "Sign-in failed."
					})
					return
				end

				session.ua = {
					uaid = errOrProps.uaid,
					charId = errOrProps.charId,
					clearance = errOrProps.clearance,
					chessName = errOrProps.chessName,
					elo = errOrProps.elo,
					authenticated = true,
					tokenEpoch = errOrProps.tokenEpoch
				}

				local account = ix.cs.machines.GetSessionAccount and ix.cs.machines.GetSessionAccount(session, state)

				if (account) then
					if (data.linkAccount == true) then
						account.linkedUaid = errOrProps.uaid
					end

					if (data.remember == true) then
						account.uaRemember = {
							uaid = errOrProps.uaid,
							tokenEpoch = errOrProps.tokenEpoch
						}
					else
						account.uaRemember = nil
					end

					if (session.loggedIn and session.loggedIn.mode == "domain") then
						ix.cs.domains._dirty = true
					else
						ix.cs.machines.Persist(session.machineId)
					end
				end

				ix.cs.machines.SyncSession(client)
				SendApp(client, "ua_login", {ok = true, ua = session.ua})
			end)
			return true
		end

		if (action == "ua_set_password") then
			local uaidNorm, uaidErr = ix.cs.ua.NormalizeUaid and ix.cs.ua.NormalizeUaid(data.uaid)

			if (!uaidNorm) then
				SendApp(client, "ua_set_password", {ok = false, error = uaidErr or "Invalid UAID."})
				return true
			end

			ix.cs.ua.SetPassword(uaidNorm, tostring(data.password or ""), client, function(ok, err)
				if (ok) then
					session.ua = nil
					ix.cs.machines.SyncSession(client)
				end

				SendApp(client, "ua_set_password", {ok = ok == true, error = ok and nil or err})
			end)
			return true
		end

		if (action == "ua_logout") then
			local account = ix.cs.machines.GetSessionAccount and ix.cs.machines.GetSessionAccount(session, state)

			if (account) then
				account.uaRemember = nil

				if (session.loggedIn and session.loggedIn.mode == "domain") then
					ix.cs.domains._dirty = true
				else
					ix.cs.machines.Persist(session.machineId)
				end
			end

			session.ua = nil
			ix.cs.machines.SyncSession(client)
			SendApp(client, "ua_logout", {ok = true})
			return true
		end

		-- Chess display name is edited in Nation Chess, not UA Management.
	end

	----------------------------------------------------------------
	-- Nation Chess
	----------------------------------------------------------------

	if (string.StartWith(action, "chess_")) then
		ix.cs.chess.HandleApp(client, session, state, action, data, SendApp)
		return true
	end

	return false
end

----------------------------------------------------------------
-- Nation Chess lobbies / games (in-memory; ELO on UA via BNCD)
----------------------------------------------------------------

ix.cs.chess = ix.cs.chess or {}
ix.cs.chess.lobbies = ix.cs.chess.lobbies or {}

local function ChessMachinePos(machineId)
	for _, className in ipairs({"ix_haven_desktop_computer", "ix_haven_server_rack"}) do
		for _, ent in ipairs(ents.FindByClass(className)) do
			if (IsValid(ent) and ent.GetMachineID and ent:GetMachineID() == machineId) then
				return ent:GetPos(), ent
			end
		end
	end
end

local function ChessInRange(fromMachineId, toMachineId)
	if (ix.cs.me and ix.cs.me.HasMapWideUplink and ix.cs.me.HasMapWideUplink()) then
		return true
	end

	local a = ChessMachinePos(fromMachineId)
	local b = ChessMachinePos(toMachineId)

	if (!a or !b) then
		return false
	end

	return a:DistToSqr(b) <= (ix.cs.ua.CHESS_LAN_RANGE_SQR or (2000 * 2000))
end

local function ChessPublicLobby(lobby, viewerMachineId)
	if (!lobby) then return nil end

	local inRange = ChessInRange(viewerMachineId, lobby.hostMachineId)
		or (lobby.guestMachineId and ChessInRange(viewerMachineId, lobby.guestMachineId))

	if (!inRange and lobby.status == "playing") then
		-- Still allow spectate listing when BNCD mapwide; otherwise hide out of range.
		if (!(ix.cs.me and ix.cs.me.HasMapWideUplink and ix.cs.me.HasMapWideUplink())) then
			return nil
		end
	elseif (!inRange and lobby.status != "playing") then
		return nil
	end

	return {
		id = lobby.id,
		status = lobby.status,
		rated = lobby.rated == true,
		hostName = lobby.hostName,
		guestName = lobby.guestName,
		hostElo = lobby.hostElo,
		guestElo = lobby.guestElo,
		turn = lobby.board and lobby.board.turn,
		spectators = #(lobby.spectators or {})
	}
end

local function ChessPush(lobby, kind, payload)
	payload = payload or {}
	payload.lobbyId = lobby.id
	payload.kind = kind

	local function sendTo(client)
		if (IsValid(client)) then
			net.Start("ixCSAppResult")
				net.WriteString("chess_event")
				net.WriteTable(payload)
			net.Send(client)
		end
	end

	sendTo(lobby.hostClient)
	sendTo(lobby.guestClient)

	for _, spec in ipairs(lobby.spectators or {}) do
		sendTo(spec.client)
	end
end

local function ChessRequireUa(session, client)
	local ua = session and session.ua

	if (!ua or !ua.authenticated) then
		return nil, "Sign into your Universal Account (UA Management) first."
	end

	local name = tostring(ua.chessName or "")

	if (name == "") then
		return nil, "Set a chess display name in UA Management."
	end

	return ua
end

function ix.cs.chess.HandleApp(client, session, state, action, data, SendApp)
	data = data or {}

	if (action == "chess_set_name") then
		local ua = session and session.ua

		if (!ua or !ua.authenticated) then
			SendApp(client, "chess_set_name", {ok = false, error = "Sign into your Universal Account (UA Management) first."})
			return
		end

		ix.cs.ua.SetChessName(ua.uaid, data.name, function(ok, err)
			if (ok) then
				session.ua.chessName = err
				ix.cs.machines.SyncSession(client)
				SendApp(client, "chess_set_name", {
					ok = true,
					chessName = err,
					elo = tonumber(session.ua.elo) or ix.cs.ua.STARTING_ELO
				})
			else
				SendApp(client, "chess_set_name", {ok = false, error = err})
			end
		end)
		return
	end

	if (action == "chess_list") then
		local out = {}

		for id, lobby in pairs(ix.cs.chess.lobbies) do
			local pub = ChessPublicLobby(lobby, session.machineId)

			if (pub) then
				out[#out + 1] = pub
			end
		end

		local bncd = ix.cs.npd and ix.cs.npd.HasBncdUplink and ix.cs.npd.HasBncdUplink(state)
		local ua = session.ua
		SendApp(client, "chess_list", {
			ok = true,
			lobbies = out,
			bncd = bncd == true,
			mapWide = ix.cs.me and ix.cs.me.HasMapWideUplink and ix.cs.me.HasMapWideUplink() or false,
			-- Never expose UAID over chess net — display name + ELO only.
			chessName = ua and ua.chessName or "",
			elo = ua and ua.elo or nil,
			signedIn = ua and ua.authenticated == true or false
		})
		return
	end

	if (action == "chess_create") then
		local ua, err = ChessRequireUa(session, client)

		if (!ua) then
			SendApp(client, "chess_create", {ok = false, error = err})
			return
		end

		local rated = data.rated == true
		local bncd = ix.cs.npd and ix.cs.npd.HasBncdUplink and ix.cs.npd.HasBncdUplink(state)

		if (rated and !bncd) then
			SendApp(client, "chess_create", {ok = false, error = "Rated games require BNCD uplink."})
			return
		end

		local id = ix.cs.NewID("ch")
		local lobby = {
			id = id,
			status = "open",
			rated = rated,
			hostMachineId = session.machineId,
			hostClient = client,
			hostUaid = ua.uaid,
			hostName = ua.chessName,
			hostElo = tonumber(ua.elo) or ix.cs.ua.STARTING_ELO,
			guestMachineId = nil,
			guestClient = nil,
			guestUaid = nil,
			guestName = nil,
			guestElo = nil,
			board = ix.cs.chess.NewBoard(),
			spectators = {},
			moves = {}
		}

		ix.cs.chess.lobbies[id] = lobby
		SendApp(client, "chess_create", {ok = true, lobby = ChessPublicLobby(lobby, session.machineId), board = ix.cs.chess.PublicBoard(lobby.board)})
		return
	end

	local lobby = ix.cs.chess.lobbies[tostring(data.lobbyId or "")]

	if (action == "chess_join") then
		local ua, err = ChessRequireUa(session, client)

		if (!ua) then
			SendApp(client, "chess_join", {ok = false, error = err})
			return
		end

		if (!lobby or lobby.status != "open") then
			SendApp(client, "chess_join", {ok = false, error = "Lobby unavailable."})
			return
		end

		if (!ChessInRange(session.machineId, lobby.hostMachineId)) then
			SendApp(client, "chess_join", {ok = false, error = "Host out of range."})
			return
		end

		if (lobby.hostUaid == ua.uaid) then
			SendApp(client, "chess_join", {ok = false, error = "You are already hosting."})
			return
		end

		lobby.guestMachineId = session.machineId
		lobby.guestClient = client
		lobby.guestUaid = ua.uaid
		lobby.guestName = ua.chessName
		lobby.guestElo = tonumber(ua.elo) or ix.cs.ua.STARTING_ELO
		lobby.status = "playing"

		local snap = {
			ok = true,
			lobby = ChessPublicLobby(lobby, session.machineId),
			board = ix.cs.chess.PublicBoard(lobby.board),
			youAre = "black"
		}

		SendApp(client, "chess_join", snap)
		ChessPush(lobby, "start", {board = snap.board, lobby = ChessPublicLobby(lobby, lobby.hostMachineId)})
		return
	end

	if (action == "chess_spectate") then
		if (!lobby or lobby.status != "playing") then
			SendApp(client, "chess_spectate", {ok = false, error = "No game to spectate."})
			return
		end

		if (!ChessInRange(session.machineId, lobby.hostMachineId)
			and !(lobby.guestMachineId and ChessInRange(session.machineId, lobby.guestMachineId))) then
			SendApp(client, "chess_spectate", {ok = false, error = "Game out of range."})
			return
		end

		lobby.spectators = lobby.spectators or {}
		lobby.spectators[#lobby.spectators + 1] = {client = client, machineId = session.machineId}

		SendApp(client, "chess_spectate", {
			ok = true,
			lobby = ChessPublicLobby(lobby, session.machineId),
			board = ix.cs.chess.PublicBoard(lobby.board),
			youAre = "spectate"
		})
		return
	end

	if (action == "chess_move") then
		if (!lobby or lobby.status != "playing") then
			SendApp(client, "chess_move", {ok = false, error = "No active game."})
			return
		end

		local isWhite = lobby.hostClient == client
		local isBlack = lobby.guestClient == client

		if (!isWhite and !isBlack) then
			SendApp(client, "chess_move", {ok = false, error = "Spectators cannot move."})
			return
		end

		if ((lobby.board.turn == "w" and !isWhite) or (lobby.board.turn == "b" and !isBlack)) then
			SendApp(client, "chess_move", {ok = false, error = "Not your turn."})
			return
		end

		local nextB, mvOrErr = ix.cs.chess.TryMove(lobby.board, tostring(data.from or ""), tostring(data.to or ""), data.promo)

		if (!nextB) then
			SendApp(client, "chess_move", {ok = false, error = mvOrErr})
			return
		end

		lobby.board = nextB
		lobby.moves[#lobby.moves + 1] = mvOrErr

		local finished = nextB.status == "checkmate" or nextB.status == "stalemate"

		if (finished) then
			lobby.status = nextB.status

			if (lobby.rated and ix.cs.npd.HasBncdUplink(state)) then
				local result = 0.5

				if (nextB.status == "checkmate") then
					result = nextB.winner == "w" and 1 or 0
				end

				local newW, newB = ix.cs.chess.EloUpdate(lobby.hostElo, lobby.guestElo, result)
				ix.cs.ua.ApplyElo(lobby.hostUaid, newW)
				ix.cs.ua.ApplyElo(lobby.guestUaid, newB)
				lobby.hostElo, lobby.guestElo = newW, newB

				if (IsValid(lobby.hostClient)) then
					local hs = ix.cs.machines.PeekSession(lobby.hostClient)
					if (hs and hs.ua) then hs.ua.elo = newW end
				end

				if (IsValid(lobby.guestClient)) then
					local gs = ix.cs.machines.PeekSession(lobby.guestClient)
					if (gs and gs.ua) then gs.ua.elo = newB end
				end
			end
		end

		ChessPush(lobby, "move", {
			board = ix.cs.chess.PublicBoard(lobby.board),
			move = mvOrErr,
			lobby = ChessPublicLobby(lobby, session.machineId),
			hostElo = lobby.hostElo,
			guestElo = lobby.guestElo
		})
		SendApp(client, "chess_move", {ok = true})
		return
	end

	if (action == "chess_resign") then
		if (!lobby or lobby.status != "playing") then
			SendApp(client, "chess_resign", {ok = false, error = "No active game."})
			return
		end

		local isWhite = lobby.hostClient == client
		local isBlack = lobby.guestClient == client

		if (!isWhite and !isBlack) then
			SendApp(client, "chess_resign", {ok = false, error = "Not a player."})
			return
		end

		lobby.board.status = "resign"
		lobby.board.winner = isWhite and "b" or "w"
		lobby.status = "resign"

		if (lobby.rated and ix.cs.npd.HasBncdUplink(state)) then
			local result = lobby.board.winner == "w" and 1 or 0
			local newW, newB = ix.cs.chess.EloUpdate(lobby.hostElo, lobby.guestElo, result)
			ix.cs.ua.ApplyElo(lobby.hostUaid, newW)
			ix.cs.ua.ApplyElo(lobby.guestUaid, newB)
			lobby.hostElo, lobby.guestElo = newW, newB

			if (IsValid(lobby.hostClient)) then
				local hs = ix.cs.machines.PeekSession(lobby.hostClient)
				if (hs and hs.ua) then hs.ua.elo = newW end
			end

			if (IsValid(lobby.guestClient)) then
				local gs = ix.cs.machines.PeekSession(lobby.guestClient)
				if (gs and gs.ua) then gs.ua.elo = newB end
			end
		end

		ChessPush(lobby, "end", {
			board = ix.cs.chess.PublicBoard(lobby.board),
			lobby = ChessPublicLobby(lobby, session.machineId),
			hostElo = lobby.hostElo,
			guestElo = lobby.guestElo
		})
		SendApp(client, "chess_resign", {ok = true})
		return
	end

	SendApp(client, action, {ok = false, error = "Unknown chess action."})
end

local function FindSpeakerEntity(session, state, client)
	-- PDA / handheld: floor prop first (world item), else the operator (inventory).
	if (session and (session.handheld or state.isHandheld or state.noFloppy)) then
		if (IsValid(session.entity)) then
			return session.entity, "pda"
		end

		-- Refresh world ent in case it was just dropped this frame.
		local item = session.itemID and ix.item and ix.item.instances and ix.item.instances[session.itemID]

		if (istable(item)) then
			local worldEnt = IsValid(item.entity) and item.entity or nil

			if (!IsValid(worldEnt) and ix.cs.machines and ix.cs.machines.FindIxItemEntity) then
				worldEnt = ix.cs.machines.FindIxItemEntity(session.itemID)
			end

			if (IsValid(worldEnt)) then
				session.entity = worldEnt
				return worldEnt, "pda"
			end
		end

		if (IsValid(client)) then
			return client, "pda"
		end

		return nil, "pda"
	end

	if (IsValid(session and session.entity)) then
		return session.entity, "desk"
	end

	local machineId = state and state.machineId

	if (isstring(machineId) and machineId != "") then
		for _, className in ipairs({"ix_haven_desktop_computer", "ix_haven_server_rack"}) do
			for _, ent in ipairs(ents.FindByClass(className)) do
				if (ent.GetMachineID and ent:GetMachineID() == machineId) then
					return ent, "desk"
				end
			end
		end
	end

	if (IsValid(client)) then
		return client, "desk"
	end

	return nil, "desk"
end

--- Play a resolved sound for a CS session. Respects tray volume + headphones hook.
function ix.cs.audio.Emit(session, state, client, soundName, volScale, pitch)
	local path, resolveErr = ix.cs.audio.Resolve(soundName)

	if (!path) then
		return false, resolveErr or "Unknown sound."
	end

	local vol = ix.cs.audio.EffectiveVolume(state, volScale)

	if (vol <= 0.001) then
		return true -- muted / zero tray — success, silence
	end

	pitch = math.Clamp(math.floor(tonumber(pitch) or 100), 50, 200)

	local headphones = false

	if (IsValid(client)) then
		headphones = hook.Run("ixCSHeadphonesActive", client, session, state) == true
	end

	if (headphones) then
		-- Private to the wearer — no world bleed. Hook only for now (no headphone item yet).
		local filter = RecipientFilter()
		filter:AddPlayer(client)
		client:EmitSound(path, ix.cs.audio.PRIVATE_LEVEL or 40, pitch, vol, CHAN_STATIC, 0, 0, filter)
		return true
	end

	local ent = FindSpeakerEntity(session, state, client)

	if (!IsValid(ent)) then
		return false, "No speaker."
	end

	ent:EmitSound(path, ix.cs.audio.WORLD_LEVEL or 65, pitch, vol, CHAN_STATIC)

	return true
end

--- Attach mail / sheet / paint / storage / heimat APIs to a PRISM host table.
function ix.cs.apps.ExtendPrismHost(host, session, state)
	host = host or {}
	host._soundCount = 0

	host.heimat_hour = function()
		local h = HeimatHourMinute()
		return h
	end

	host.heimat_minute = function()
		local _, m = HeimatHourMinute()
		return m
	end

	host.mail_send = function(to, subject, body)
		local done, okFlag, errMsg = false, false, nil

		DeliverMail(state, session, to, subject, body, nil, function(ok, err)
			okFlag, errMsg, done = ok == true, err, true
		end)

		if (!done) then
			return false, "Mail delivery pending."
		end

		return okFlag, errMsg
	end

	-- Terminal telemetry / residency (legit auditing or IC malware — same tools).
	host.keylog_arm = function()
		EnsureAgent(state).keylogOn = true
		ix.cs.machines.Persist(session.machineId)
		return true
	end

	host.keylog_disarm = function()
		EnsureAgent(state).keylogOn = false
		ix.cs.machines.Persist(session.machineId)
		return true
	end

	host.keylog_read = function()
		return tostring(EnsureAgent(state).buffer or "")
	end

	host.keylog_clear = function()
		EnsureAgent(state).buffer = ""
		return true
	end

	host.actionlog_read = function()
		local lines = {}

		for _, row in ipairs(EnsureAgent(state).actions or {}) do
			lines[#lines + 1] = string.format("[%s] %s %s", tostring(row.t or 0), tostring(row.kind), tostring(row.detail or ""))
		end

		return table.concat(lines, "\n")
	end

	host.actionlog_clear = function()
		EnsureAgent(state).actions = {}
		return true
	end

	host.agent_install = function()
		-- Mark the currently running installed EXE as the resident agent on this machine.
		local programId = host._prismProgramId

		if (!isstring(programId) or !state.installed or !state.installed[programId]) then
			return false, "agent_install only works from an installed PRISM EXE."
		end

		local v = EnsureAgent(state)
		v.residentId = programId
		v.keylogOn = true
		ix.cs.machines.Persist(session.machineId)

		return true
	end

	host.mail_send_exe = function(to, subject, body)
		local programId = host._prismProgramId
		local id, entry = AgentPayloadEntry(state, programId)

		if (!entry or !isstring(entry.bytecode)) then
			return false, "No PRISM EXE to attach."
		end

		if (#entry.bytecode > ATTACH_MAX) then
			return false, "EXE too large to attach."
		end

		local attachment = {
			kind = "prism_exe",
			name = string.sub(tostring(entry.name or id or "package.exe"), 1, 48),
			programId = tostring(id or "package"),
			author = entry.author,
			bytecode = entry.bytecode,
			autoRun = true
		}

		local done, okFlag, errMsg = false, false, nil

		DeliverMail(state, session, to, subject, body, attachment, function(ok, err)
			okFlag, errMsg, done = ok == true, err, true
		end)

		if (!done) then
			return false, "Mail delivery pending."
		end

		return okFlag, errMsg
	end

	host.agent_clear = function()
		state.agent = {keylogOn = false, buffer = "", actions = {}, residentId = nil}
		state.virus = nil
		ix.cs.machines.Persist(session.machineId)
		return true
	end

	host.agent_status = function()
		local v = EnsureAgent(state)
		local name = ""

		if (isstring(v.residentId) and state.installed and state.installed[v.residentId]) then
			name = state.installed[v.residentId].name or v.residentId
		end

		return (v.keylogOn and 1 or 0), #(v.buffer or ""), #(v.actions or {}), name
	end

	host.mail_set_autoreply = function(match, body, fromHour, toHour)
		state.mailRules = state.mailRules or {}
		state.mailRules[1] = {
			enabled = true,
			match = string.sub(tostring(match or ""), 1, 64),
			body = string.sub(tostring(body or ""), 1, 1000),
			fromHour = math.Clamp(tonumber(fromHour) or 0, 0, 23),
			toHour = math.Clamp(tonumber(toHour) or 23, 0, 23)
		}
		ix.cs.machines.Persist(session.machineId)
		return true
	end

	host.sheet_get = function(path, row, col)
		path = tostring(path or "/Documents/sheet1.dss")
		row = math.floor(tonumber(row) or 0)
		col = math.floor(tonumber(col) or 0)
		local done, value = false, ""

		ix.cs.fs.ReadText("machine", session.machineId, path, function(ok, text)
			if (ok) then
				local grid = util.JSONToTable(text or "") or {}
				local key = tostring(row) .. "," .. tostring(col)
				value = tostring((grid.cells and grid.cells[key]) or "")
			end
			done = true
		end, {noTruncate = true})

		return value
	end

	host.sheet_set = function(path, row, col, value)
		path = tostring(path or "/Documents/sheet1.dss")
		row = math.floor(tonumber(row) or 0)
		col = math.floor(tonumber(col) or 0)
		value = string.sub(tostring(value or ""), 1, 64)
		local done, okFlag = false, false

		ix.cs.fs.ReadText("machine", session.machineId, path, function(ok, text)
			local grid = (ok and util.JSONToTable(text or "")) or {rows = 16, cols = 10, cells = {}}
			grid.cells = grid.cells or {}
			grid.cells[tostring(row) .. "," .. tostring(col)] = value
			ix.cs.fs.WriteText("machine", session.machineId, path, util.TableToJSON(grid) or "{}", function(w)
				okFlag = w == true
				done = true
			end)
		end, {noTruncate = true})

		return okFlag
	end

	host.storage_free = function()
		local st = state.storage or {}
		return math.max(0, (tonumber(st.capacity) or 0) - (tonumber(st.used) or 0))
	end

	host.paint_get = function(path, x, y)
		path = tostring(path or "/Documents/image1.dsi")
		x = math.floor(tonumber(x) or 0)
		y = math.floor(tonumber(y) or 0)
		local done, idx = false, 0

		ix.cs.fs.ReadText("machine", session.machineId, path, function(ok, text)
			if (ok) then
				local decoded = ix.cs.image.Decode(text)
				if (decoded and x >= 0 and y >= 0 and x < decoded.w and y < decoded.h) then
					idx = decoded.pixels[y * decoded.w + x + 1] or 0
				end
			end
			done = true
		end, {noTruncate = true})

		return idx
	end

	host.paint_set = function(path, x, y, colorIndex)
		path = tostring(path or "/Documents/image1.dsi")
		x = math.floor(tonumber(x) or 0)
		y = math.floor(tonumber(y) or 0)
		colorIndex = math.Clamp(math.floor(tonumber(colorIndex) or 0), 0, 15)
		local okFlag = false

		ix.cs.fs.ReadText("machine", session.machineId, path, function(ok, text)
			local decoded = ok and ix.cs.image.Decode(text) or nil

			if (!decoded) then
				local pixels, w, h = ix.cs.image.Blank(64, 64, 0)
				decoded = {w = w, h = h, pixels = pixels, palette = ix.cs.image.DEFAULT_PALETTE}
			end

			if (x >= 0 and y >= 0 and x < decoded.w and y < decoded.h) then
				decoded.pixels[y * decoded.w + x + 1] = colorIndex
				local blob = ix.cs.image.Encode(decoded.pixels, decoded.w, decoded.h, decoded.palette)

				if (blob) then
					ix.cs.fs.WriteText("machine", session.machineId, path, blob, function(w)
						okFlag = w == true
					end)
				end
			end
		end, {noTruncate = true})

		return okFlag
	end

	----------------------------------------------------------------
	-- CRT sprites (.dsi → compact payload for the client)
	----------------------------------------------------------------

	host.crt_load_sprite = function(id, path)
		id = tostring(id or "")
		path = tostring(path or "")
		host._crt = host._crt or {ops = {}, widgets = {}, sprites = {}}
		host._crt.sprites = host._crt.sprites or {}

		local limits = ix.cs.prism and ix.cs.prism.LIMITS or {}
		local maxDim = tonumber(limits.crtMaxSpriteDim) or 128
		local maxPx = tonumber(limits.crtMaxSpritePixels) or 524288
		local decoded

		if (isfunction(host.read)) then
			local ok, text = host.read(path)

			if (ok and isstring(text)) then
				decoded = ix.cs.image and ix.cs.image.Decode and ix.cs.image.Decode(text)
			elseif (!ok) then
				return false, tostring(text or "Read failed.")
			end
		end

		if (!decoded) then
			return false, "Not a valid .dsi image."
		end

		if ((decoded.w or 0) > maxDim or (decoded.h or 0) > maxDim) then
			return false, "Sprite exceeds " .. maxDim .. "×" .. maxDim .. " limit."
		end

		local newPx = (decoded.w or 0) * (decoded.h or 0)
		local used = 0

		for sid, spr in pairs(host._crt.sprites) do
			if (sid != id and istable(spr)) then
				used = used + (tonumber(spr.w) or 0) * (tonumber(spr.h) or 0)
			end
		end

		if (used + newPx > maxPx) then
			return false, "Sprite pixel budget exceeded (" .. tostring(maxPx) .. " total)."
		end

		local packed = {}

		for i = 1, newPx do
			packed[i] = string.char(math.Clamp(math.floor(tonumber(decoded.pixels[i]) or 0), 0, 15))
		end

		local compressed = util.Compress(table.concat(packed))

		if (!compressed) then
			return false, "Sprite compress failed."
		end

		host._crt.sprites[id] = {
			w = decoded.w,
			h = decoded.h,
			palette = decoded.palette or (ix.cs.image and ix.cs.image.DEFAULT_PALETTE) or {},
			blob = util.Base64Encode(compressed)
		}
		host._crt.spritePush = host._crt.spritePush or {}
		host._crt.spritePush[id] = true

		return true
	end

	----------------------------------------------------------------
	-- Peer datagrams (IP-addressed)
	----------------------------------------------------------------

	host._netSendCount = 0
	host._netCurrent = nil

	host.net_ip = function()
		local iface = state.net and state.net.interfaces and state.net.interfaces[1]

		if (istable(iface)) then
			return tostring(iface.localAddress or iface.address or "0.0.0.0")
		end

		return tostring(state.net and state.net.address or "0.0.0.0")
	end

	host.net_send = function(ip, channel, payload)
		local limits = ix.cs.prism and ix.cs.prism.LIMITS or {}
		local maxSend = tonumber(limits.netMaxSendPerRun) or 16
		local maxPayload = tonumber(limits.netMaxPayload) or 512
		local maxInbox = tonumber(limits.netMaxInbox) or 32

		host._netSendCount = (host._netSendCount or 0) + 1

		if (host._netSendCount > maxSend) then
			return false, "Too many net_send calls this run."
		end

		ip = string.Trim(tostring(ip or ""))
		channel = string.sub(string.Trim(tostring(channel or "")), 1, 32)
		payload = string.sub(tostring(payload or ""), 1, maxPayload)

		if (ip == "" or channel == "") then
			return false, "IP and channel required."
		end

		local fromIp = host.net_ip()
		local targetId, targetState

		if (ix.cs.net and ix.cs.net.IsLoopbackAddress and ix.cs.net.IsLoopbackAddress(ip)) then
			targetId, targetState = session.machineId, state
		else
			local okReach, _, reachErr = ix.cs.net.CanReach(state, ip)

			if (!okReach) then
				return false, reachErr or "Unreachable."
			end

			targetId, targetState = ix.cs.machines.FindByAddress(ip)
		end

		if (!targetState) then
			return false, "No host at that address."
		end

		targetState.prismInbox = targetState.prismInbox or {}
		targetState.prismInbox[#targetState.prismInbox + 1] = {
			from = fromIp,
			channel = channel,
			payload = payload,
			t = os.time()
		}

		while (#targetState.prismInbox > maxInbox) do
			table.remove(targetState.prismInbox, 1)
		end

		return true
	end

	host.net_poll = function()
		state.prismInbox = state.prismInbox or {}

		if (#state.prismInbox < 1) then
			host._netCurrent = nil
			return false
		end

		host._netCurrent = table.remove(state.prismInbox, 1)
		return true
	end

	host.net_from = function()
		return istable(host._netCurrent) and tostring(host._netCurrent.from or "") or ""
	end

	host.net_channel = function()
		return istable(host._netCurrent) and tostring(host._netCurrent.channel or "") or ""
	end

	host.net_payload = function()
		return istable(host._netCurrent) and tostring(host._netCurrent.payload or "") or ""
	end

	----------------------------------------------------------------
	-- Speakers (tray volume × program scale; PDA vs desk origin)
	----------------------------------------------------------------

	host.sound_play = function(name, volScale, pitch)
		local limits = ix.cs.prism and ix.cs.prism.LIMITS or {}
		local maxSounds = tonumber(limits.soundMaxPerRun) or 8
		host._soundCount = (host._soundCount or 0) + 1

		if (host._soundCount > maxSounds) then
			return false, "Too many sound_play calls this run."
		end

		return ix.cs.audio.Emit(session, state, host._prismClient, name, volScale, pitch)
	end

	host.sound_beep = function(volScale)
		return host.sound_play(ix.cs.audio.BEEP_PATH or "buttons/button15.wav", volScale, 100)
	end

	host.sound_stop = function(name)
		local path = ix.cs.audio.Resolve(name or (ix.cs.audio.BEEP_PATH or "buttons/button15.wav"))

		if (!path) then
			return false
		end

		local ent = FindSpeakerEntity(session, state, host._prismClient)

		if (IsValid(ent) and ent.StopSound) then
			ent:StopSound(path)
		end

		return true
	end

	return host
end
