--[[
	Shared Computer Science core.

	Design notes (optimization / shadowing):
	- Full machine state lives on the SERVER only (ix.cs.machines.shadow).
	- Clients receive a thin session snapshot while using a machine — never the
	  whole filesystem, network graph, or background jobs.
	- Idle machines do not Think. Only open sessions get distance / timeout checks.
	- Durable data (installed programs, files, volumes) belongs in the database so
	  diskette items can move blobs across servers later.
]]

ix.cs = ix.cs or {}
ix.cs.programs = ix.cs.programs or {}

-- Helix IncludeDir loads libs alphabetically; keep a stable plugin handle when present.
timer.Simple(0, function()
	local plugin = ix.plugin and ix.plugin.Get and ix.plugin.Get("havenscomputerscience")

	if (plugin) then
		ix.cs.plugin = plugin
	end
end)

--- Register an installable program. Machines start with none installed.
-- @realm shared
-- @table data {id, name, description?, icon?, category?, CreateWindow?}
function ix.cs.RegisterProgram(data)
	if (!istable(data) or !isstring(data.id) or data.id == "") then
		error("[HavenCS] RegisterProgram requires a string id")
	end

	ix.cs.programs[data.id] = data
	return data
end

function ix.cs.GetProgram(id)
	return ix.cs.programs[id]
end

function ix.cs.GetPrograms()
	return ix.cs.programs
end

--- Opaque machine / volume IDs suitable for DB primary keys and item data.
function ix.cs.NewID(prefix)
	prefix = prefix or "m"
	local raw = util.SHA256(tostring(SysTime()) .. ":" .. tostring(math.random()) .. ":" .. tostring(CurTime()) .. ":" .. tostring(prefix))

	return prefix .. "_" .. string.sub(raw, 1, 24)
end

function ix.cs.DefaultMachineState(machineId)
	local iface = (ix.cs.net and ix.cs.net.DefaultInterface and ix.cs.net.DefaultInterface(machineId)) or {
		name = "Local Area Connection",
		address = "0.0.0.0",
		link = "disconnected"
	}

	return {
		machineId = machineId,
		hostname = "DS-" .. string.upper(string.sub(machineId or "XXXX", -4)),
		-- Empty by design — nothing is preinstalled (system tools are still offered in Start).
		installed = {},
		windows = {},
		wallpaper = "default",
		-- Persisted desktop shortcut positions (XP-style free placement).
		desktopIcons = {
			{
				id = "sys:computer",
				x = 16,
				y = 16,
				programId = "explorer",
				label = "Computer",
				glyph = "▣"
			}
		},
		net = {
			interfaces = {iface},
			address = iface.address,
			networkId = nil
		},
		storage = {
			capacity = ix.cs.DEFAULT_MACHINE_CAPACITY or (32 * 1024 * 1024),
			used = 0
		},
		-- nil mode = never configured (setup wizard required before login).
		setup = {
			configured = false,
			mode = nil, -- "standalone" | "domain"
			domainId = nil,
			domainName = nil
		},
		-- Local accounts for standalone machines: [username] = {hash, salt, ...}
		accounts = {},
		-- Physical floppy bays. Desktop PCs default to 1; racks can raise count.
		drives = {
			count = 1,
			slots = {} -- [index] = {itemID, uniqueID, label, volumeId, skin} or nil
		},
		-- Armed PRISM background EXEs: [programId] = {enabled, interval, lastRun, armedAt}
		prismServices = {},
		-- Speaker tray (0–1). Affects PRISM / OS program sounds from this machine.
		audio = {
			volume = 0.7,
			muted = false
		},
		-- Per-program window geometry (survives relaunch / restart).
		-- [programId] = {x, y, w, h, maximized}
		windowLayouts = {},
		-- SteamID64 → {username, expiresAt} for keep-signed-in
		rememberedLogins = {},
		meta = {}
	}
end

--[[
	Terminal speakers — PRISM sound_play / tray volume.

	Paths are real files under sound/ (copy a path the server mounts).
	Optional prefix lockdown via ix.config (off by default).

	Origin: desktop → computer; PDA on the floor → world item; PDA in inv → player.
	Hook `ixCSHeadphonesActive`(client, session, state) → true = private only.
]]

ix.cs.audio = ix.cs.audio or {}
ix.cs.audio.DEFAULT_VOLUME = 0.7
ix.cs.audio.WORLD_LEVEL = 65 -- SNDLVL: near the desk / device, not map-wide
ix.cs.audio.PRIVATE_LEVEL = 40
ix.cs.audio.BEEP_PATH = "buttons/button15.wav" -- sound_beep() convenience only
ix.cs.audio.LOGON_PATH = "havens/effects/3SOS_LogOn.wav"
ix.cs.audio.LOGOFF_PATH = "havens/ui/3SOS_Logoff.wav"
ix.cs.audio.ERROR_PATH = "havens/effects/3SOS_Error.wav"
ix.cs.audio.NOTIFY_PATH = "havens/effects/3SOS_Notifacation.wav"

-- Used only when csSoundPrefixRestrict is enabled.
ix.cs.audio.DEFAULT_ALLOWED_PREFIXES = {
	"buttons/",
	"ambient/",
	"ui/",
	"garrysmod/",
	"hl1/",
	"friends/",
	"music/",
	"npc/",
	"player/",
	"havens/",
	"vehicles/",
	"weapons/"
}

function ix.cs.audio.EnsureState(state)
	if (!istable(state)) then
		return {volume = ix.cs.audio.DEFAULT_VOLUME, muted = false}
	end

	state.audio = state.audio or {
		volume = ix.cs.audio.DEFAULT_VOLUME,
		muted = false
	}
	state.audio.volume = math.Clamp(tonumber(state.audio.volume) or ix.cs.audio.DEFAULT_VOLUME, 0, 1)
	state.audio.muted = state.audio.muted == true

	return state.audio
end

function ix.cs.audio.GetAllowedPrefixes()
	local raw = ix.config and ix.config.Get and ix.config.Get("csSoundAllowedPrefixes", "") or ""
	local list = {}

	if (isstring(raw) and raw != "") then
		for part in string.gmatch(raw, "[^,;]+") do
			part = string.Trim(string.lower(part))
			part = string.gsub(part, "\\", "/")

			if (part != "" and !string.find(part, "%.%.")) then
				if (string.sub(part, -1) != "/") then
					part = part .. "/"
				end

				list[#list + 1] = part
			end
		end
	end

	if (#list < 1) then
		return ix.cs.audio.DEFAULT_ALLOWED_PREFIXES
	end

	return list
end

--- Sanitize a game sound path (relative to sound/). No catalog aliases.
function ix.cs.audio.Resolve(name)
	name = string.Trim(tostring(name or ""))
	name = string.gsub(name, "\\", "/")

	if (name == "") then
		return nil, "Empty sound path."
	end

	-- Strip optional sound/ prefix authors may paste.
	if (string.StartWith(string.lower(name), "sound/")) then
		name = string.sub(name, 7)
	end

	name = string.lower(name)

	if (#name > 160 or string.find(name, "%.%.") or string.find(name, "%s") or string.find(name, ":")) then
		return nil, "Invalid sound path."
	end

	if (!string.find(name, "%.wav$") and !string.find(name, "%.mp3$") and !string.find(name, "%.ogg$")) then
		return nil, "Sound path must end in .wav, .mp3, or .ogg."
	end

	local restrict = ix.config and ix.config.Get and ix.config.Get("csSoundPrefixRestrict", false)

	if (restrict) then
		local allowed = false

		for _, prefix in ipairs(ix.cs.audio.GetAllowedPrefixes()) do
			if (string.StartWith(name, prefix)) then
				allowed = true
				break
			end
		end

		if (!allowed) then
			return nil, "Sound path blocked by server prefix restrict."
		end
	end

	-- Prefer mounted content; still allow paths EmitSound may resolve (addons / BSP).
	if (SERVER and !file.Exists("sound/" .. name, "GAME")) then
		-- Soft warn path: still attempt EmitSound — some packs register without file.Exists.
		-- Hard-fail only when restrict is on and the file is clearly missing.
		if (restrict) then
			return nil, "Sound file not found on server."
		end
	end

	return name
end

function ix.cs.audio.EffectiveVolume(state, scale)
	local audio = ix.cs.audio.EnsureState(state)

	if (audio.muted) then
		return 0
	end

	scale = math.Clamp(tonumber(scale) or 1, 0, 1)

	return math.Clamp((tonumber(audio.volume) or ix.cs.audio.DEFAULT_VOLUME) * scale, 0, 1)
end

--[[
	Storage network (phase 1 — visibility). Controllers + monitors on world containers.
]]

ix.cs.me = ix.cs.me or {}
ix.cs.me.RANGE = 2000
ix.cs.me.RANGE_SQR = 2000 * 2000
ix.cs.me.CONTAINER_CLASSES = {
	ix_contplus_container = true,
	ix_contplus_locker = true,
	ix_container = true
}

function ix.cs.me.IsStorageContainer(ent)
	return IsValid(ent) and ix.cs.me.CONTAINER_CLASSES[ent:GetClass()] == true
end

function ix.cs.me.DeriveMonitorMac(itemID)
	local crc = tonumber(util.CRC("me-mon:" .. tostring(itemID or 0)), 10) or 0
	local hex = string.format("%08X", crc % 4294967296)

	return string.format("SM:%s:%s:%s:%s", string.sub(hex, 1, 2), string.sub(hex, 3, 4), string.sub(hex, 5, 6), string.sub(hex, 7, 8))
end

function ix.cs.me.NormalizeMac(mac)
	return string.upper(string.Trim(tostring(mac or "")))
end

function ix.cs.me.HasMapWideUplink()
	if (ix.cs.net and ix.cs.net.IsMapWide and ix.cs.net.IsMapWide()) then
		return true
	end

	if (!(ix.cs.net and ix.cs.net.IsBncdShipWide and ix.cs.net.IsBncdShipWide())) then
		return false
	end

	for _, ent in ipairs(ents.FindByClass("ix_haven_bncd")) do
		if (IsValid(ent) and (!ent.GetOnline or ent:GetOnline() != false)) then
			return true
		end
	end

	return false
end

function ix.cs.me.InRadioRange(fromPos, toPos)
	if (!fromPos or !toPos) then
		return false
	end

	if (ix.cs.me.HasMapWideUplink()) then
		return true
	end

	return fromPos:DistToSqr(toPos) <= ix.cs.me.RANGE_SQR
end

----------------------------------------------------------------
-- Documents (.txt) — page parity with the Writing plugin
----------------------------------------------------------------

ix.cs.doc = ix.cs.doc or {}
-- Match writing.PLUGIN.maxLength (characters per page).
ix.cs.doc.PAGE_CHARS = 1024
ix.cs.doc.MAX_PAGES = 64
ix.cs.doc.DEFAULT_PAGES = 2 -- like paper

function ix.cs.doc.GetPageCharLimit()
	local writing = ix.plugin and ix.plugin.Get and ix.plugin.Get("writing")

	if (writing and tonumber(writing.maxLength)) then
		return math.max(1, tonumber(writing.maxLength))
	end

	return ix.cs.doc.PAGE_CHARS
end

function ix.cs.doc.ClampPageText(text)
	text = tostring(text or "")
	local lim = ix.cs.doc.GetPageCharLimit()

	if (#text > lim) then
		return string.sub(text, 1, lim)
	end

	return text
end

function ix.cs.doc.Blank(title, maxPages)
	maxPages = math.Clamp(math.floor(tonumber(maxPages) or ix.cs.doc.DEFAULT_PAGES), 1, ix.cs.doc.MAX_PAGES)

	return {
		v = 1,
		kind = "dsdoc",
		title = string.sub(tostring(title or "Untitled"), 1, 64),
		maxPages = maxPages,
		pages = {["1"] = ""}
	}
end

function ix.cs.doc.Encode(doc)
	if (!istable(doc)) then
		return nil
	end

	doc.v = 1
	doc.kind = "dsdoc"
	doc.title = string.sub(tostring(doc.title or "Untitled"), 1, 64)
	doc.maxPages = math.Clamp(math.floor(tonumber(doc.maxPages) or 1), 1, ix.cs.doc.MAX_PAGES)
	doc.pages = istable(doc.pages) and doc.pages or {}

	local cleaned = {}

	for key, text in pairs(doc.pages) do
		local idx = tonumber(key)

		if (idx and idx >= 1 and idx <= doc.maxPages) then
			cleaned[tostring(math.floor(idx))] = ix.cs.doc.ClampPageText(text)
		end
	end

	doc.pages = cleaned

	return util.TableToJSON(doc)
end

--- Decode a machine file into a document. Plain text becomes a single page.
function ix.cs.doc.Decode(raw)
	raw = tostring(raw or "")

	if (raw == "") then
		return ix.cs.doc.Blank()
	end

	local parsed = util.JSONToTable(raw)

	if (istable(parsed) and parsed.kind == "dsdoc" and tonumber(parsed.v) == 1) then
		parsed.maxPages = math.Clamp(math.floor(tonumber(parsed.maxPages) or 1), 1, ix.cs.doc.MAX_PAGES)
		parsed.pages = istable(parsed.pages) and parsed.pages or {}
		parsed.title = string.sub(tostring(parsed.title or "Untitled"), 1, 64)

		for key, text in pairs(parsed.pages) do
			parsed.pages[tostring(key)] = ix.cs.doc.ClampPageText(text)
		end

		return parsed
	end

	-- Legacy / plain text: split on form-feed if present, else one page (chunked).
	local lim = ix.cs.doc.GetPageCharLimit()
	local pages = {}
	local parts = string.Explode("\f", raw, false)

	if (#parts == 1 and #raw > lim) then
		parts = {}
		for i = 1, #raw, lim do
			parts[#parts + 1] = string.sub(raw, i, i + lim - 1)
		end
	end

	local maxPages = math.Clamp(#parts, 1, ix.cs.doc.MAX_PAGES)

	for i = 1, maxPages do
		pages[tostring(i)] = ix.cs.doc.ClampPageText(parts[i] or "")
	end

	return {
		v = 1,
		kind = "dsdoc",
		title = "Untitled",
		maxPages = maxPages,
		pages = pages
	}
end

function ix.cs.doc.FromWritingPages(pages, maxPages, title, startFromPage0)
	local doc = ix.cs.doc.Blank(title, maxPages)
	pages = pages or {}

	for idx, text in pairs(pages) do
		local n = tonumber(idx)

		if (!n) then
			continue
		end

		local pageNo = startFromPage0 and (n + 1) or n

		if (pageNo >= 1 and pageNo <= doc.maxPages) then
			doc.pages[tostring(pageNo)] = ix.cs.doc.ClampPageText(text)
		end
	end

	return doc
end

function ix.cs.doc.ToWritingPages(doc, startFromPage0)
	doc = doc or ix.cs.doc.Blank()
	local out = {}
	local maxPages = math.Clamp(tonumber(doc.maxPages) or 1, 1, ix.cs.doc.MAX_PAGES)

	for i = 1, maxPages do
		local text = ix.cs.doc.ClampPageText(doc.pages and doc.pages[tostring(i)] or "")
		local key = startFromPage0 and (i - 1) or i
		out[key] = text
	end

	return out, maxPages
end

--- Patch world containers for tooltip + E-menu when a monitor is adhered.
hook.Add("InitializedPlugins", "ixCSMeContainerSharedHooks", function()
	for className in pairs(ix.cs.me.CONTAINER_CLASSES or {}) do
		local stored = scripted_ents.GetStored(className)
		local ENT = stored and stored.t

		if (!ENT or ENT._ixCSMeSharedPatched) then
			continue
		end

		ENT._ixCSMeSharedPatched = true

		function ENT:GetEntityMenu(client)
			if (!self:GetNWBool("ixCSMeHasMonitor", false)) then
				return nil
			end

			return {
				["Open"] = true,
				["Attached Devices"] = true
			}
		end

		if (CLIENT) then
			local oldPopulate = ENT.OnPopulateEntityInfo

			function ENT:OnPopulateEntityInfo(tooltip)
				if (isfunction(oldPopulate)) then
					oldPopulate(self, tooltip)
				end

				if (!self:GetNWBool("ixCSMeHasMonitor", false)) then
					return
				end

				local row = tooltip:AddRow("ixCSMeDevice")
				row:SetText("There is a small device attached.")
				row:SetBackgroundColor(Color(90, 200, 120, 45))
				row:SizeToContents()
			end
		end
	end
end)

----------------------------------------------------------------
-- Universal Account (UA) — Nation identity, clearance, chess ELO
----------------------------------------------------------------

ix.cs.ua = ix.cs.ua or {}
ix.cs.ua.STARTING_ELO = 1200 -- chess.com-style new rating
ix.cs.ua.CHESS_NAME_MAX = 24
ix.cs.ua.FORCE_RESET_CLEARANCE = 3
ix.cs.ua.CHESS_LAN_RANGE = 2000
ix.cs.ua.CHESS_LAN_RANGE_SQR = 2000 * 2000

--- Deterministic 10-digit UAID from Helix character id.
-- Always a non-negative 10-digit string. Never use string.format("%d") on the full
-- value — on GMod/LuaJIT that path is signed 32-bit, so IDs > 2147483647 become
-- negatives like -1628060840.
function ix.cs.ua.IdFromCharId(charId)
	charId = math.floor(tonumber(charId) or 0)

	if (charId < 1) then
		return nil
	end

	local hex = util.SHA256("ix_cs_ua_v1:" .. tostring(charId))
	local n = 0

	for i = 1, 8 do
		n = (n * 16 + tonumber(string.sub(hex, i, i), 16)) % 10000000000
	end

	-- Range 1_000_000_000 … 9_999_999_999, formatted as two safe chunks (< 2^31).
	local body = n % 9000000000
	local hi = 1 + math.floor(body / 1000000000) -- 1..9
	local lo = math.floor(body % 1000000000) -- 0..999999999

	return string.format("%d%09d", hi, lo)
end

--- Normalize typed UAID input: digits only, must be exactly 10 (positive) digits.
function ix.cs.ua.NormalizeUaid(raw)
	local id = string.gsub(tostring(raw or ""), "%D", "")

	if (#id != 10) then
		return nil, "UAID must be exactly 10 digits."
	end

	-- Reject all-zero / leading nonsense that could only appear via hand entry.
	if (id == "0000000000") then
		return nil, "Invalid UAID."
	end

	return id
end

function ix.cs.ua.IdFromCharacter(character)
	if (!character or !character.GetID) then
		return nil
	end

	return ix.cs.ua.IdFromCharId(character:GetID())
end

function ix.cs.ua.ValidateChessName(name)
	name = string.Trim(tostring(name or ""))

	if (name == "" or #name > ix.cs.ua.CHESS_NAME_MAX) then
		return nil, "Chess name must be 1–24 characters."
	end

	if (!string.match(name, "^[%w%s%,%.%-%_]+$")) then
		return nil, "Chess name may only use letters, numbers, spaces, and , . - _"
	end

	return name
end

--- Resolve a materials/-relative path for PRISM CRT image draws (not FS .dsi sprites).
function ix.cs.ResolveMaterialPath(path)
	path = string.gsub(tostring(path or ""), "\\", "/")
	path = string.Trim(path)

	if (string.StartWith(string.lower(path), "materials/")) then
		path = string.sub(path, 11)
	end

	path = string.lower(path)

	if (path == "" or #path > 160 or string.find(path, "%.%.") or string.find(path, "%s") or string.find(path, ":")) then
		return nil, "Invalid material path."
	end

	if (!string.find(path, "%.png$") and !string.find(path, "%.vtf$") and !string.find(path, "%.jpg$")) then
		return nil, "Material path must end in .png, .vtf, or .jpg."
	end

	return path
end

----------------------------------------------------------------
-- Chess (shared board helpers — red/black theme; piece art later)
----------------------------------------------------------------

ix.cs.chess = ix.cs.chess or {}

-- Contentpack materials/chess/{R|B}_{Name}.png
-- Engine white = Red (R_), engine black = Black (B_).
ix.cs.chess.PIECE_ART = {
	p = "Pawn",
	n = "Storch", -- Knight / Stork
	b = "Adler", -- Bishop / Eagle
	r = "Star", -- Rook / Starling
	q = "Falke", -- Queen
	k = "Rev" -- King: Red = Daughter, Black = Revolutionary
}

--- materials/-relative path for a piece char (PNBRQK / pnbrqk), or nil.
function ix.cs.chess.PieceMaterialPath(piece)
	if (!isstring(piece) or piece == "") then
		return nil
	end

	local name = ix.cs.chess.PIECE_ART[string.lower(piece)]

	if (!name) then
		return nil
	end

	local side = (piece == string.upper(piece)) and "R" or "B"

	return "chess/" .. side .. "_" .. name .. ".png"
end

local FILES = "abcdefgh"

function ix.cs.chess.Square(file, rank)
	return FILES:sub(file, file) .. tostring(rank)
end

function ix.cs.chess.ParseSquare(sq)
	sq = string.lower(tostring(sq or ""))
	local f = string.find(FILES, string.sub(sq, 1, 1), 1, true)
	local r = tonumber(string.sub(sq, 2, 2))

	if (!f or !r or r < 1 or r > 8) then
		return nil
	end

	return f, r
end

function ix.cs.chess.NewBoard()
	-- [file][rank] = piece char (PNBRQK / pnbrqk) or nil
	local b = {}

	for f = 1, 8 do
		b[f] = {}
	end

	local back = {"r", "n", "b", "q", "k", "b", "n", "r"}

	for f = 1, 8 do
		b[f][1] = string.upper(back[f])
		b[f][2] = "P"
		b[f][7] = "p"
		b[f][8] = back[f]
	end

	return {
		sq = b,
		turn = "w",
		castling = {K = true, Q = true, k = true, q = true},
		ep = nil,
		halfmove = 0,
		fullmove = 1,
		status = "playing", -- playing | checkmate | stalemate | resign | draw
		winner = nil -- "w" | "b" | nil
	}
end

function ix.cs.chess.IsWhite(piece)
	return isstring(piece) and piece == string.upper(piece)
end

function ix.cs.chess.CopyBoard(board)
	local out = {
		sq = {},
		turn = board.turn,
		castling = table.Copy(board.castling or {}),
		ep = board.ep,
		halfmove = board.halfmove,
		fullmove = board.fullmove,
		status = board.status,
		winner = board.winner
	}

	for f = 1, 8 do
		out.sq[f] = {}

		for r = 1, 8 do
			out.sq[f][r] = board.sq[f][r]
		end
	end

	return out
end

local function inBounds(f, r)
	return f >= 1 and f <= 8 and r >= 1 and r <= 8
end

local function pieceAt(board, f, r)
	return board.sq[f] and board.sq[f][r] or nil
end

local function findKing(board, white)
	local want = white and "K" or "k"

	for f = 1, 8 do
		for r = 1, 8 do
			if (board.sq[f][r] == want) then
				return f, r
			end
		end
	end
end

local function attackedBy(board, f, r, byWhite)
	local enemyPawn = byWhite and "P" or "p"
	local dirs = byWhite and {{ -1, 1}, {1, 1}} or {{ -1, -1}, {1, -1}}

	for _, d in ipairs(dirs) do
		local pf, pr = f + d[1], r + d[2]

		if (inBounds(pf, pr) and pieceAt(board, pf, pr) == enemyPawn) then
			return true
		end
	end

	local kn = {{1, 2}, {2, 1}, {2, -1}, {1, -2}, {-1, -2}, {-2, -1}, {-2, 1}, {-1, 2}}

	for _, d in ipairs(kn) do
		local pf, pr = f + d[1], r + d[2]
		local p = inBounds(pf, pr) and pieceAt(board, pf, pr)

		if (p and string.lower(p) == "n" and ix.cs.chess.IsWhite(p) == byWhite) then
			return true
		end
	end

	local function ray(df, dr, kinds)
		local pf, pr = f + df, r + dr

		while (inBounds(pf, pr)) do
			local p = pieceAt(board, pf, pr)

			if (p) then
				local low = string.lower(p)

				if (ix.cs.chess.IsWhite(p) == byWhite and kinds[low]) then
					return true
				end

				return false
			end

			pf, pr = pf + df, pr + dr
		end

		return false
	end

	local bishop = {b = true, q = true}
	local rook = {r = true, q = true}

	if (ray(1, 1, bishop) or ray(1, -1, bishop) or ray(-1, 1, bishop) or ray(-1, -1, bishop)) then
		return true
	end

	if (ray(1, 0, rook) or ray(-1, 0, rook) or ray(0, 1, rook) or ray(0, -1, rook)) then
		return true
	end

	for df = -1, 1 do
		for dr = -1, 1 do
			if (df != 0 or dr != 0) then
				local pf, pr = f + df, r + dr
				local p = inBounds(pf, pr) and pieceAt(board, pf, pr)

				if (p and string.lower(p) == "k" and ix.cs.chess.IsWhite(p) == byWhite) then
					return true
				end
			end
		end
	end

	return false
end

function ix.cs.chess.InCheck(board, white)
	local kf, kr = findKing(board, white)

	if (!kf) then
		return false
	end

	return attackedBy(board, kf, kr, !white)
end

local function addMove(list, frF, frR, toF, toR, promo)
	list[#list + 1] = {
		from = ix.cs.chess.Square(frF, frR),
		to = ix.cs.chess.Square(toF, toR),
		promo = promo
	}
end

local function genPseudo(board, f, r, list)
	local p = pieceAt(board, f, r)

	if (!p) then
		return
	end

	local white = ix.cs.chess.IsWhite(p)
	local turnWhite = board.turn == "w"

	if (white != turnWhite) then
		return
	end

	local low = string.lower(p)

	local function canLand(tf, tr)
		if (!inBounds(tf, tr)) then
			return false
		end

		local t = pieceAt(board, tf, tr)

		if (!t) then
			return true
		end

		return ix.cs.chess.IsWhite(t) != white
	end

	if (low == "p") then
		local dir = white and 1 or -1
		local startR = white and 2 or 7
		local oneR = r + dir

		if (inBounds(f, oneR) and !pieceAt(board, f, oneR)) then
			if (oneR == 1 or oneR == 8) then
				for _, promo in ipairs({"q", "r", "b", "n"}) do
					addMove(list, f, r, f, oneR, promo)
				end
			else
				addMove(list, f, r, f, oneR)
			end

			local twoR = r + dir * 2

			if (r == startR and !pieceAt(board, f, twoR)) then
				addMove(list, f, r, f, twoR)
			end
		end

		for _, df in ipairs({-1, 1}) do
			local tf, tr = f + df, r + dir

			if (inBounds(tf, tr)) then
				local t = pieceAt(board, tf, tr)
				local ep = board.ep == ix.cs.chess.Square(tf, tr)

				if ((t and ix.cs.chess.IsWhite(t) != white) or ep) then
					if (tr == 1 or tr == 8) then
						for _, promo in ipairs({"q", "r", "b", "n"}) do
							addMove(list, f, r, tf, tr, promo)
						end
					else
						addMove(list, f, r, tf, tr)
					end
				end
			end
		end
	elseif (low == "n") then
		for _, d in ipairs({{1, 2}, {2, 1}, {2, -1}, {1, -2}, {-1, -2}, {-2, -1}, {-2, 1}, {-1, 2}}) do
			local tf, tr = f + d[1], r + d[2]

			if (canLand(tf, tr)) then
				addMove(list, f, r, tf, tr)
			end
		end
	elseif (low == "b" or low == "r" or low == "q") then
		local rays = {}

		if (low == "b" or low == "q") then
			rays = {{1, 1}, {1, -1}, {-1, 1}, {-1, -1}}
		end

		if (low == "r" or low == "q") then
			for _, d in ipairs({{1, 0}, {-1, 0}, {0, 1}, {0, -1}}) do
				rays[#rays + 1] = d
			end
		end

		for _, d in ipairs(rays) do
			local tf, tr = f + d[1], r + d[2]

			while (inBounds(tf, tr)) do
				local t = pieceAt(board, tf, tr)

				if (!t) then
					addMove(list, f, r, tf, tr)
				else
					if (ix.cs.chess.IsWhite(t) != white) then
						addMove(list, f, r, tf, tr)
					end

					break
				end

				tf, tr = tf + d[1], tr + d[2]
			end
		end
	elseif (low == "k") then
		for df = -1, 1 do
			for dr = -1, 1 do
				if (df != 0 or dr != 0) then
					local tf, tr = f + df, r + dr

					if (canLand(tf, tr)) then
						addMove(list, f, r, tf, tr)
					end
				end
			end
		end

		-- Castling (simplified: path empty + not in/through check).
		if (!ix.cs.chess.InCheck(board, white)) then
			local c = board.castling or {}

			if (white and r == 1 and f == 5) then
				if (c.K and !pieceAt(board, 6, 1) and !pieceAt(board, 7, 1)
					and !attackedBy(board, 6, 1, false) and !attackedBy(board, 7, 1, false)) then
					addMove(list, 5, 1, 7, 1)
				end

				if (c.Q and !pieceAt(board, 4, 1) and !pieceAt(board, 3, 1) and !pieceAt(board, 2, 1)
					and !attackedBy(board, 4, 1, false) and !attackedBy(board, 3, 1, false)) then
					addMove(list, 5, 1, 3, 1)
				end
			elseif (!white and r == 8 and f == 5) then
				if (c.k and !pieceAt(board, 6, 8) and !pieceAt(board, 7, 8)
					and !attackedBy(board, 6, 8, true) and !attackedBy(board, 7, 8, true)) then
					addMove(list, 5, 8, 7, 8)
				end

				if (c.q and !pieceAt(board, 4, 8) and !pieceAt(board, 3, 8) and !pieceAt(board, 2, 8)
					and !attackedBy(board, 4, 8, true) and !attackedBy(board, 3, 8, true)) then
					addMove(list, 5, 8, 3, 8)
				end
			end
		end
	end
end

function ix.cs.chess.ApplyMove(board, move)
	local nextB = ix.cs.chess.CopyBoard(board)
	local ff, fr = ix.cs.chess.ParseSquare(move.from)
	local tf, tr = ix.cs.chess.ParseSquare(move.to)

	if (!ff or !tf) then
		return nil, "Bad square."
	end

	local piece = pieceAt(nextB, ff, fr)

	if (!piece) then
		return nil, "No piece."
	end

	local white = ix.cs.chess.IsWhite(piece)
	local low = string.lower(piece)

	-- En passant capture.
	if (low == "p" and nextB.ep == move.to and !pieceAt(nextB, tf, tr)) then
		nextB.sq[tf][fr] = nil
	end

	-- Castling rook move.
	if (low == "k" and math.abs(tf - ff) == 2) then
		if (tf == 7) then
			nextB.sq[6][fr] = nextB.sq[8][fr]
			nextB.sq[8][fr] = nil
		elseif (tf == 3) then
			nextB.sq[4][fr] = nextB.sq[1][fr]
			nextB.sq[1][fr] = nil
		end
	end

	nextB.sq[tf][tr] = piece
	nextB.sq[ff][fr] = nil

	if (move.promo and low == "p" and (tr == 1 or tr == 8)) then
		local promo = string.lower(tostring(move.promo))

		if (promo != "q" and promo != "r" and promo != "b" and promo != "n") then
			promo = "q"
		end

		nextB.sq[tf][tr] = white and string.upper(promo) or promo
	end

	-- Castling rights.
	nextB.castling = nextB.castling or {}

	if (piece == "K") then nextB.castling.K, nextB.castling.Q = false, false end
	if (piece == "k") then nextB.castling.k, nextB.castling.q = false, false end
	if ((ff == 1 and fr == 1) or (tf == 1 and tr == 1)) then nextB.castling.Q = false end
	if ((ff == 8 and fr == 1) or (tf == 8 and tr == 1)) then nextB.castling.K = false end
	if ((ff == 1 and fr == 8) or (tf == 1 and tr == 8)) then nextB.castling.q = false end
	if ((ff == 8 and fr == 8) or (tf == 8 and tr == 8)) then nextB.castling.k = false end

	-- EP target.
	nextB.ep = nil

	if (low == "p" and math.abs(tr - fr) == 2) then
		nextB.ep = ix.cs.chess.Square(ff, (fr + tr) / 2)
	end

	nextB.turn = white and "b" or "w"

	if (!white) then
		nextB.fullmove = (nextB.fullmove or 1) + 1
	end

	return nextB
end

function ix.cs.chess.LegalMoves(board)
	local raw = {}

	for f = 1, 8 do
		for r = 1, 8 do
			genPseudo(board, f, r, raw)
		end
	end

	local legal = {}
	local white = board.turn == "w"

	for _, mv in ipairs(raw) do
		local nextB = ix.cs.chess.ApplyMove(board, mv)

		if (nextB and !ix.cs.chess.InCheck(nextB, white)) then
			legal[#legal + 1] = mv
		end
	end

	return legal
end

function ix.cs.chess.TryMove(board, from, to, promo)
	for _, mv in ipairs(ix.cs.chess.LegalMoves(board)) do
		if (mv.from == from and mv.to == to and (not promo or mv.promo == promo or !mv.promo)) then
			if (mv.promo and !promo) then
				promo = "q"
				mv = {from = mv.from, to = mv.to, promo = "q"}
			elseif (promo and mv.promo) then
				mv = {from = mv.from, to = mv.to, promo = promo}
			end

			local nextB = ix.cs.chess.ApplyMove(board, mv)

			if (!nextB) then
				return nil, "Illegal."
			end

			local oppWhite = nextB.turn == "w"
			local replies = ix.cs.chess.LegalMoves(nextB)

			if (#replies < 1) then
				if (ix.cs.chess.InCheck(nextB, oppWhite)) then
					nextB.status = "checkmate"
					nextB.winner = oppWhite and "b" or "w"
				else
					nextB.status = "stalemate"
					nextB.winner = nil
				end
			end

			return nextB, mv
		end
	end

	return nil, "Illegal move."
end

--- Classic Elo update (K=32). Returns newWhite, newBlack.
function ix.cs.chess.EloUpdate(whiteElo, blackElo, result)
	-- result: 1 white win, 0 black win, 0.5 draw
	whiteElo = tonumber(whiteElo) or ix.cs.ua.STARTING_ELO
	blackElo = tonumber(blackElo) or ix.cs.ua.STARTING_ELO
	result = tonumber(result) or 0.5
	local k = 32
	local expW = 1 / (1 + 10 ^ ((blackElo - whiteElo) / 400))
	local expB = 1 - expW
	local newW = math.floor(whiteElo + k * (result - expW) + 0.5)
	local newB = math.floor(blackElo + k * ((1 - result) - expB) + 0.5)

	return math.max(100, newW), math.max(100, newB)
end

function ix.cs.chess.PublicBoard(board)
	local cells = {}

	for r = 8, 1, -1 do
		local row = {}

		for f = 1, 8 do
			row[f] = board.sq[f][r] or ""
		end

		cells[#cells + 1] = row
	end

	return {
		cells = cells,
		turn = board.turn,
		status = board.status,
		winner = board.winner,
		ep = board.ep
	}
end
