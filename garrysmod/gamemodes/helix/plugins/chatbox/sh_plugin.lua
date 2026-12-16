
local PLUGIN = PLUGIN

PLUGIN.name = "Chatbox"
PLUGIN.author = "`impulse"
PLUGIN.description = "Replaces the chatbox to enable customization, autocomplete, and useful info."

if (CLIENT) then
	ix.chat.history = ix.chat.history or {} -- array of strings the player has entered into the chatbox
	ix.chat.currentCommand = ""
	ix.chat.currentArguments = {}

	ix.option.Add("chatNotices", ix.type.bool, false, {
		category = "chat"
	})

	ix.option.Add("chatTimestamps", ix.type.bool, false, {
		category = "chat"
	})

	ix.option.Add("chatFontScale", ix.type.number, 1, {
		category = "chat", min = 0.1, max = 2, decimals = 2,
		OnChanged = function()
			if (ix.accessibility and ix.accessibility.RunLoadFonts) then
				ix.accessibility.RunLoadFonts(ix.config.Get("font"), ix.config.Get("genericFont"))
			else
				hook.Run("LoadFonts", ix.config.Get("font"), ix.config.Get("genericFont"))
			end

			PLUGIN:CreateChat()
		end
	})

	ix.option.Add("chatOutline", ix.type.bool, false, {
		category = "chat"
	})

	ix.option.Add("chatShowFormatting", ix.type.bool, false, {
		category = "chat",
		OnChanged = function()
			if (IsValid(ix.gui.chat) and IsValid(ix.gui.chat.entry) and ix.gui.chat.entry.InvalidateLiveMarkup) then
				ix.gui.chat.entry:InvalidateLiveMarkup()
			end
		end
	})

	-- Number sliders fire OnChanged repeatedly; never CreateChat synchronously or Init
	-- recurses into GetSkin while the previous chatbox is half-removed.
	local function queueChatboxRecreate()
		timer.Create("ixChatboxRecreate", 0.1, 1, function()
			if (PLUGIN.CreateChat) then
				PLUGIN:CreateChat()
			end
		end)
	end

	local function queueAccessibilityFontReload()
		timer.Create("ixAccessibilityFontReload", 0.05, 1, function()
			if (ix.accessibility and ix.accessibility.ReloadFonts) then
				ix.accessibility.ReloadFonts()
			else
				hook.Run("LoadFonts", ix.config.Get("font"), ix.config.Get("genericFont"))
			end

			-- Fonts only — existing chat lines pick up ixChatFont on the next recreate
			-- if the player opens/closes chat; force one deferred rebuild for mode swaps.
			queueChatboxRecreate()
		end)
	end

	-- 1 = aesthetic (ix.config font/genericFont), 2 = balanced configs, 3 = OpenDyslexic
	ix.option.Add("commonTextAccessibilityMode", ix.type.number, 1, {
		category = "accessibility",
		min = 1,
		max = 3,
		decimals = 0,
		OnChanged = function()
			queueAccessibilityFontReload()
		end
	})

	-- Stacks with chatFontScale (e.g. 3 × 2 = 6× chat). Applies to most Helix UI fonts too.
	ix.option.Add("globalFontScale", ix.type.number, 1, {
		category = "accessibility",
		min = 0.5,
		max = 3,
		decimals = 2,
		OnChanged = function()
			queueAccessibilityFontReload()
		end
	})

	ix.option.Add("chatIgnoreForeignFonts", ix.type.bool, false, {
		category = "accessibility"
	})

	ix.option.Add("chatBlockedFonts", ix.type.string, "", {
		category = "accessibility"
	})

	ix.option.Add("chatTextSizeMin", ix.type.number, 15, {
		category = "accessibility",
		min = 8,
		max = 72,
		decimals = 0,
		OnChanged = function()
			queueChatboxRecreate()
		end
	})

	ix.option.Add("chatTextSizeMax", ix.type.number, 45, {
		category = "accessibility",
		min = 8,
		max = 72,
		decimals = 0,
		OnChanged = function()
			queueChatboxRecreate()
		end
	})

	ix.option.Add("chatRangefinder", ix.type.bool, true, {
		category = "accessibility"
	})

	ix.option.Add("chatRangefinderOpacity", ix.type.number, 10, {
		category = "accessibility",
		min = 1,
		max = 100,
		decimals = 0
	})

	ix.option.Add("chatTaskbarFlash", ix.type.bool, true, {
		category = "accessibility"
	})

	ix.option.Add("chatBackgroundVignette", ix.type.bool, true, {
		category = "chat"
	})

	-- Image draw alpha (0–255). Matches surface.SetDrawColor alpha directly.
	ix.option.Add("chatBackgroundOpacity", ix.type.number, 30, {
		category = "chat",
		min = 0,
		max = 255,
		decimals = 0
	})

	-- tabs and their respective filters
	ix.option.Add("chatTabs", ix.type.string, "", {
		category = "chat",
		hidden = function()
			return true
		end
	})

	-- chatbox size and position
	ix.option.Add("chatPosition", ix.type.string, "", {
		category = "chat",
		hidden = function()
			return true
		end
	})

	-- format toolbar button order / visibility (JSON)
	ix.option.Add("chatFormatButtons", ix.type.string, "", {
		category = "chat",
		hidden = function()
			return true
		end
	})

	-- background style key (preset id / none / custom)
	ix.option.Add("chatBackground", ix.type.string, "penrose_512", {
		category = "chat",
		hidden = function()
			return true
		end
	})

	-- Empty = built-in default URL. Otherwise http(s) URL or a local path
	-- (DATA-relative like helix/chatbox/foo.jpg, or materials/… for Material()).
	ix.option.Add("chatBackgroundImage", ix.type.string, "", {
		category = "chat",
		hidden = function()
			return true
		end
	})

	PLUGIN.defaultBackgroundID = "penrose_512"
	PLUGIN.defaultBackgroundURL = "https://assets.legendkeeper.com/47e6beed-71fa-40a5-91af-157dcc6bd3e2.png"
	PLUGIN.backgroundMat = nil
	PLUGIN.backgroundMatKey = nil
	PLUGIN.backgroundLoading = false
	PLUGIN.backgroundVignetteMat = nil

	-- Named backdrop presets (id → url).
	PLUGIN.backgroundPresets = {
		{
			id = "penrose_512",
			name = "Penrose 512",
			url = "https://assets.legendkeeper.com/47e6beed-71fa-40a5-91af-157dcc6bd3e2.png"
		},
		{
			id = "default",
			name = "Eye of the Elster",
			url = "https://images8.alphacoders.com/128/1285341.jpg"
		},
		{
			id = "god_wont_forgive",
			name = "This God Won't Forgive You",
			url = "https://i.etsystatic.com/5652933/r/il/4fbb92/5869061153/il_fullxfull.5869061153_3a7f.jpg"
		},
		{
			id = "eyes_uncorruptible",
			name = "The Eyes of the Uncorrutible",
			url = "https://www.dropbox.com/scl/fi/us1ohj9drrzp3ezrrdxp4/Signalis-ElsterWPbutbetter.jpg?rlkey=58rfgk5ww0hvvuoe983rzgo1h&st=iypwuljh&raw=1"
		},
		{
			id = "svarog_never_sleeps",
			name = "Svarog Never Sleeps",
			url = "https://assets.legendkeeper.com/55ac1929-1189-4f46-95d7-9c9d74363e3c.jpg"
		},
		{
			id = "meta_web",
			name = "Meta Web",
			url = "https://assets.legendkeeper.com/fdba78a5-d72a-4861-b34f-dd58a24842a2.jpg"
		},
		{
			id = "lost_floor",
			name = "The Lost Floor",
			url = "https://assets.legendkeeper.com/c0a48af7-0e02-415f-9e63-566e4ebb1c47.png"
		},
		{
			id = "artifact",
			name = "The Artifact",
			url = "https://assets.legendkeeper.com/ce524e21-48fb-4274-abca-0459c62b2105.png"
		},
		{
			id = "heart_revolution",
			name = "The Heart of the Revolution",
			url = "https://assets.legendkeeper.com/1bee2abc-235d-4dcc-af8d-e18ce6ceb9ef.png"
		},
		{
			id = "red_planet",
			name = "The Red Planet",
			url = "https://assets.legendkeeper.com/4acbc35f-cdaa-495a-8fac-6288d0af87b6.png"
		},
	}

	local function IsURL(path)
		return isstring(path) and path:find("^https?://") != nil
	end

	local function CacheExtFromSource(source)
		local pathPart = tostring(source):match("^([^%?]+)") or tostring(source)
		local ext = pathPart:match("%.([a-zA-Z0-9]+)$")

		if (!ext or #ext > 4) then
			return "jpg"
		end

		ext = string.lower(ext)

		if (ext == "jpeg") then
			ext = "jpg"
		end

		if (ext != "jpg" and ext != "png" and ext != "gif" and ext != "tga") then
			return "jpg"
		end

		return ext
	end

	local function LoadMaterialFromData(dataPath)
		if (!file.Exists(dataPath, "DATA")) then
			return nil
		end

		local mat = Material("../data/" .. dataPath, "noclamp smooth")

		if (mat:IsError()) then
			return nil
		end

		return mat
	end

	function PLUGIN:GetBackgroundPresets()
		return self.backgroundPresets
	end

	function PLUGIN:GetBackgroundPreset(id)
		for _, preset in ipairs(self.backgroundPresets) do
			if (preset.id == id) then
				return preset
			end
		end
	end

	--- Resolves which URL / path the current settings point at.
	-- @realm client
	-- @treturn[opt] string
	function PLUGIN:GetBackgroundSource()
		local mode = ix.option.Get("chatBackground", self.defaultBackgroundID or "penrose_512")

		if (mode == "none") then
			return nil
		end

		local custom = string.Trim(ix.option.Get("chatBackgroundImage", "") or "")

		if (mode == "custom") then
			return custom != "" and custom or self.defaultBackgroundURL
		end

		local preset = self:GetBackgroundPreset(mode)

		if (preset) then
			return preset.url
		end

		-- Unknown mode or legacy: custom override, else Penrose 512.
		if (custom != "") then
			return custom
		end

		return self.defaultBackgroundURL
	end

	--- Resolves the active backdrop material (URL download or local file).
	-- @realm client
	-- @treturn[opt] IMaterial
	function PLUGIN:EnsureBackgroundMaterial()
		local source = self:GetBackgroundSource()

		if (!source or source == "") then
			return nil
		end

		local key = source

		if (self.backgroundMat and self.backgroundMatKey == key and !self.backgroundMat:IsError()) then
			return self.backgroundMat
		end

		-- Local DATA path (e.g. helix/chatbox/mybg.jpg)
		if (!IsURL(source)) then
			local dataPath = source:gsub("^/+", "")
			-- Allow materials/ paths via Material() directly.
			if (file.Exists("materials/" .. dataPath, "GAME") or dataPath:find("^materials/")) then
				local matPath = dataPath:find("^materials/") and dataPath:sub(11) or dataPath
				local mat = Material(matPath, "noclamp smooth")

				if (!mat:IsError()) then
					self.backgroundMat = mat
					self.backgroundMatKey = key
					return mat
				end
			end

			local mat = LoadMaterialFromData(dataPath)

			if (mat) then
				self.backgroundMat = mat
				self.backgroundMatKey = key
				return mat
			end

			if (file.Exists(dataPath, "GAME")) then
				local gameMat = Material(dataPath, "noclamp smooth")

				if (!gameMat:IsError()) then
					self.backgroundMat = gameMat
					self.backgroundMatKey = key
					return gameMat
				end
			end

			return nil
		end

		-- URL: cache under data/helix/chatbox/<crc>.<ext>
		file.CreateDir("helix/chatbox")
		local cachePath = "helix/chatbox/" .. util.CRC(source) .. "." .. CacheExtFromSource(source)
		local cached = LoadMaterialFromData(cachePath)

		if (cached) then
			self.backgroundMat = cached
			self.backgroundMatKey = key
			return cached
		end

		if (self.backgroundLoading) then
			return nil
		end

		self.backgroundLoading = true

		http.Fetch(source, function(body, _, _, code)
			PLUGIN.backgroundLoading = false

			if (code != 200 or !isstring(body) or #body < 64) then
				return
			end

			file.Write(cachePath, body)

			local mat = LoadMaterialFromData(cachePath)

			if (mat) then
				PLUGIN.backgroundMat = mat
				PLUGIN.backgroundMatKey = key
			end
		end, function()
			PLUGIN.backgroundLoading = false
		end)

		return nil
	end

	function PLUGIN:InvalidateBackgroundMaterial()
		self.backgroundMat = nil
		self.backgroundMatKey = nil
		self.backgroundLoading = false
	end

	function PLUGIN:ChatboxPaintBackground(panel, width, height, bgMode)
		if (bgMode == "none") then
			return
		end

		local mat = self:EnsureBackgroundMaterial()

		if (!mat) then
			return
		end

		local imageAlpha = math.Clamp(math.floor(ix.option.Get("chatBackgroundOpacity", 30) or 30), 0, 255)

		surface.SetDrawColor(255, 255, 255, imageAlpha)
		surface.SetMaterial(mat)
		surface.DrawTexturedRect(0, 0, width, height)

		-- Soft dark wash so chrome / chat text stay readable without going opaque.
		surface.SetDrawColor(8, 8, 8, 100)
		surface.DrawRect(0, 0, width, height)

		-- Edge vignette over the image only (under header / history / entry chrome).
		if (ix.option.Get("chatBackgroundVignette", true)) then
			if (!self.backgroundVignetteMat) then
				self.backgroundVignetteMat = ix.util.GetMaterial("helix/gui/vignette.png")
			end

			local vignette = self.backgroundVignetteMat

			if (vignette and !vignette:IsError()) then
				surface.SetMaterial(vignette)

				-- Stacked passes ≈ 3× the previous single-layer darkness (alpha caps at 255).
				for _ = 1, 3 do
					surface.SetDrawColor(0, 0, 0, 200)
					surface.DrawTexturedRect(0, 0, width, height)
				end
			end
		end
	end

	function PLUGIN:LoadFonts(font, genericFont)
		local function sz(pixels)
			if (ix.accessibility and ix.accessibility.ScaleFontSize) then
				return ix.accessibility.ScaleFontSize(pixels)
			end

			return math.max(1, math.floor(tonumber(pixels) or 1))
		end

		surface.CreateFont("ixChatAeonHeader", {
			font = genericFont or font or "Roboto",
			size = sz(math.max(ScreenScale(8), 18)),
			extended = true,
			weight = 500,
			antialias = true
		})

		surface.CreateFont("ixChatFormatBtn", {
			font = font or "Roboto",
			size = sz(math.max(ScreenScale(6), 14)),
			extended = true,
			weight = 700,
			antialias = true
		})
	end

	function PLUGIN:CreateChat()
		if (self._creatingChat) then
			return
		end

		self._creatingChat = true

		local ok, err = pcall(function()
			if (IsValid(self.panel)) then
				self.panel:Remove()
			end

			self.panel = vgui.Create("ixChatbox")
			self.panel:SetupTabs(util.JSONToTable(ix.option.Get("chatTabs", "")))
			self.panel:SetupPosition(util.JSONToTable(ix.option.Get("chatPosition", "")))

			hook.Run("ChatboxCreated")
		end)

		self._creatingChat = false

		if (!ok) then
			ErrorNoHalt("[Helix chatbox] CreateChat failed: " .. tostring(err) .. "\n")
		end
	end

	function PLUGIN:TabExists(id)
		if (!IsValid(self.panel)) then
			return false
		end

		return self.panel.tabs:GetTabs()[id] != nil
	end

	function PLUGIN:SaveTabs()
		local tabs = {}

		for id, panel in pairs(self.panel.tabs:GetTabs()) do
			tabs[id] = panel:GetFilter()
		end

		ix.option.Set("chatTabs", util.TableToJSON(tabs))
	end

	function PLUGIN:SavePosition()
		if (!IsValid(self.panel)) then
			return
		end

		local x, y, width, height

		-- Persist the resting rect, never a temporary multiline-grown size.
		if (self.panel.GetRestSize) then
			x, y, width, height = self.panel:GetRestSize()
		else
			x, y = self.panel:GetPos()
			width, height = self.panel:GetSize()
		end

		ix.option.Set("chatPosition", util.TableToJSON({x, y, width, height}))
	end

	function PLUGIN:InitPostEntity()
		self:EnsureBackgroundMaterial()
		self:CreateChat()
	end

	function PLUGIN:PlayerBindPress(client, bind, pressed)
		bind = bind:lower()

		if (bind:find("messagemode") and pressed) then
			self.panel:SetActive(true)

			return true
		end
	end

	function PLUGIN:HUDShouldDraw(element)
		if (element == "CHudChat") then
			return false
		end
	end

	function PLUGIN:ScreenResolutionChanged(oldWidth, oldHeight)
		self:CreateChat()
	end

	function PLUGIN:ChatText(index, name, text, messageType)
		if (messageType == "none" and IsValid(self.panel)) then
			self.panel:AddMessage(text)
		end
	end

	-- luacheck: globals chat
	chat.ixAddText = chat.ixAddText or chat.AddText

	function chat.AddText(...)
		if (IsValid(PLUGIN.panel)) then
			PLUGIN.panel:AddMessage(...)
		end

		-- log chat message to console
		local text = {}

		for _, v in ipairs({...}) do
			if (istable(v) or isstring(v)) then
				text[#text + 1] = v
			elseif (isentity(v) and v:IsPlayer()) then
				text[#text + 1] = team.GetColor(v:Team())
				text[#text + 1] = v:Name()
			elseif (type(v) != "IMaterial") then
				text[#text + 1] = tostring(v)
			end
		end

		text[#text + 1] = "\n"
		MsgC(unpack(text))
	end

	-- Local chat range preview while the chatbox is open (IC, whisper, yell, LOOC, …).
	local RANGE_MAX = 10000

	local function GetChatRangefinderColors()
		local pct = math.Clamp(tonumber(ix.option.Get("chatRangefinderOpacity", 10)) or 10, 1, 100)
		local alpha = math.floor(255 * (pct / 100) + 0.5)

		return Color(100, 0, 0, alpha), Color(0, 0, 0, alpha)
	end

	-- Speaker stand-in for probing function CanHear. Only GetPos is faked; the
	-- real LocalPlayer stays the listener so IsValid/tier/character checks work
	-- (needed for /think and similar).
	local rangeProbePos = Vector(0, 0, 0)
	local rangeProbe = {GetPos = function() return rangeProbePos end}

	local rangeCacheType
	local rangeCacheRadius
	local rangeCacheAt = 0

	-- Which chat class the entry has committed to. Empty box and unfinished
	-- "/…" commands return nil so the range bubble stays hidden.
	local function GetCommittedChatClass(text)
		text = tostring(text or "")

		if (!text:find("%S")) then
			return nil
		end

		local matchedType

		for chatType, data in pairs(ix.chat.classes) do
			local chosenPrefix

			if (istable(data.prefix)) then
				for _, prefix in ipairs(data.prefix) do
					prefix = prefix:utf8lower()
					local fullPrefix = prefix .. (data.noSpaceAfter and "" or " ")

					if (text:utf8sub(1, fullPrefix:utf8len()):utf8lower() == fullPrefix) then
						chosenPrefix = fullPrefix
						break
					end
				end
			elseif (isstring(data.prefix)) then
				local prefix = data.prefix:utf8lower()
				local fullPrefix = prefix .. (data.noSpaceAfter and "" or " ")

				if (text:utf8sub(1, fullPrefix:utf8len()):utf8lower() == fullPrefix) then
					chosenPrefix = fullPrefix
				end
			end

			if (chosenPrefix) then
				matchedType = chatType
				break
			end
		end

		if (matchedType) then
			return matchedType, ix.chat.classes[matchedType]
		end

		-- Commands that send a chat class without a class prefix (/LocalEvent, /think, …).
		local cmdName = text:match("^%s*/([^%s]+)%s")

		if (cmdName) then
			local chatType = cmdName:utf8lower()
			local class = ix.chat.classes[chatType]

			if (class) then
				return chatType, class
			end

			return nil
		end

		-- Still typing a slash command — wait until a real chat class matches.
		local first = text:match("^%s*(.)")

		if (first == "/") then
			return nil
		end

		-- First non-command character: they're speaking IC.
		return "ic", ix.chat.classes.ic
	end

	local function ProbeCanHear(class, listener, distance)
		rangeProbePos = listener:GetPos() + Vector(distance, 0, 0)

		local ok, result = pcall(class.CanHear, class, rangeProbe, listener)

		return ok and result != false
	end

	-- Helix stores numeric CanHear as class.range (squared). Function CanHear
	-- (scream, localevent, /me far, think, …) is binary-searched instead.
	local function ResolveHearingRadius(chatType, class, listener)
		if (isnumber(class.range) and class.range > 0) then
			return math.sqrt(class.range)
		end

		if (!isfunction(class.CanHear)) then
			return nil
		end

		-- Heard at the cap ⇒ global / non-distance chat — no local sphere.
		if (ProbeCanHear(class, listener, RANGE_MAX)) then
			return nil
		end

		if (!ProbeCanHear(class, listener, 0)) then
			return nil
		end

		local lo, hi = 0, RANGE_MAX

		for _ = 1, 18 do
			local mid = (lo + hi) * 0.5

			if (ProbeCanHear(class, listener, mid)) then
				lo = mid
			else
				hi = mid
			end
		end

		return lo
	end

	local function GetOpenChatRangeRadius()
		if (!IsValid(ix.gui.chat) or !ix.gui.chat.GetActive or !ix.gui.chat:GetActive()) then
			return
		end

		local client = LocalPlayer()

		if (!IsValid(client) or !client:GetCharacter()) then
			return
		end

		local text = ""

		if (IsValid(ix.gui.chat.entry)) then
			text = ix.gui.chat.entry:GetText() or ""
		end

		local chatType, class = GetCommittedChatClass(text)

		if (!class) then
			rangeCacheType = nil
			return
		end

		local now = CurTime()

		if (rangeCacheType == chatType and rangeCacheRadius and now - rangeCacheAt < 0.5) then
			return rangeCacheRadius
		end

		local radius = ResolveHearingRadius(chatType, class, client)

		if (!radius or radius <= 0 or radius > RANGE_MAX) then
			rangeCacheType = chatType
			rangeCacheRadius = nil
			rangeCacheAt = now
			return
		end

		rangeCacheType = chatType
		rangeCacheRadius = radius
		rangeCacheAt = now

		return radius
	end

	function PLUGIN:PostDrawTranslucentRenderables()
		if (ix.option.Get("chatRangefinder", true) == false) then
			return
		end

		local radius = GetOpenChatRangeRadius()

		if (!radius) then
			return
		end

		local pos = LocalPlayer():GetPos()
		local fill, wire = GetChatRangefinderColors()

		render.SetColorMaterial()
		-- Negative radius flips the mesh inward so the fill is visible while
		-- standing inside the range (default outward faces are culled).
		render.DrawSphere(pos, -radius, 32, 32, fill)

		render.DrawWireframeSphere(pos, radius, 32, 32, wire, true)
	end
else
	util.AddNetworkString("ixChatMessage")

	net.Receive("ixChatMessage", function(length, client)
		local text = net.ReadString()

		if ((client.ixNextChat or 0) < CurTime() and isstring(text) and text:find("%S")) then
			local maxLength = ix.config.Get("chatMax")

			if (text:utf8len() > maxLength) then
				text = text:utf8sub(0, maxLength)
			end

			hook.Run("PlayerSay", client, text)
			client.ixNextChat = CurTime() + 0.5
		end
	end)
end
