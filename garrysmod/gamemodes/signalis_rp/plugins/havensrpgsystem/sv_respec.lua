if (!SERVER) then return end

util.AddNetworkString("ixRpgRespecOpen")
util.AddNetworkString("ixRpgRespecApply")
util.AddNetworkString("ixRpgRespecState")
util.AddNetworkString("ixRpgRespecRequestOpen")
util.AddNetworkString("ixRpgLevelUpOpen")
util.AddNetworkString("ixRpgLevelUpApply")
util.AddNetworkString("ixRpgLevelUpRequestOpen")

local rpg = ix.haven.rpg

--- Trims a definition registry down to the fields the client wizard actually draws.
local function slim(list, fields)
	local out = {}

	for id, def in pairs(list or {}) do
		local row = {id = id, name = def.name, description = def.description}

		for _, field in ipairs(fields or {}) do
			row[field] = def[field]
		end

		out[id] = row
	end

	return out
end

--- Player-specific /respec open payload. Catalog tables stay on the client
--- (shared definition load); shipping them here overflows the net message.
function rpg.BuildSf2eCatalog(character)
	local helixClass = rpg.GetHelixClassId(character) or ""
	local force = rpg.IsForceRespec and rpg.IsForceRespec(character)
	local hasStoredBuild = character and istable(character:GetData(rpg.DATA_BUILD))
	local sheetComplete = character and rpg.IsSheetComplete and rpg.IsSheetComplete(character)
	-- Forced major-patch respec masks live stats but must still prefill the wizard.
	local shouldPrefill = character and rpg.BuildDraftFromCharacter
		and (force or sheetComplete or hasStoredBuild)

	local function readStored(fn)
		if (rpg.WithStoredStats) then
			return rpg.WithStoredStats(fn)
		end

		return fn()
	end

	-- Use unmasked sheet level so skill rank caps (Expert/Master/Legendary) match the character.
	local level = (rpg.GetRespecSheetLevel and rpg.GetRespecSheetLevel(character))
		or math.max(rpg.GetLevel(character), rpg.StartingLevelForCharacter(character))
	local currentBuild = shouldPrefill and readStored(function()
		return rpg.BuildDraftFromCharacter(character)
	end) or nil

	if (istable(currentBuild) and tonumber(currentBuild.level)) then
		level = math.max(level, math.Clamp(math.floor(tonumber(currentBuild.level) or 1), 1, 20))
	end

	local customBackground = readStored(function()
		return rpg.SanitizeCustomBackground(character and character:GetData(rpg.DATA_CUSTOM_BACKGROUND))
	end)

	return {
		mode = "sf2e",
		force = force == true,
		ancestryLock = rpg.AncestryIdForHelixClass(helixClass),
		heritageLock = rpg.HeritageIdForHelixClass(helixClass),
		heritageUnlock = character and character:GetData(rpg.DATA_HERITAGE_UNLOCK) == true,
		startLevel = rpg.StartingLevelForCharacter(character),
		level = level,
		bioTier = rpg.GetCharacterBioresonanceTier and (rpg.GetCharacterBioresonanceTier(character) or 0) or 0,
		bioAttuned = rpg.CharacterHasBioresonance and rpg.CharacterHasBioresonance(character) or false,
		helixClass = helixClass,
		attributeKeys = rpg.ATTR_KEYS,
		rankNames = rpg.RANK_NAMES,
		pendingLevels = rpg.GetPendingLevels and rpg.GetPendingLevels(character) or 0,
		customBackground = customBackground,
		currentBuild = currentBuild
	}
end

function rpg.BuildPlayerStatRespecSnapshot(character)
	return rpg.BuildSf2eCatalog(character)
end

function rpg.BuildPlayerLanguageRespecSnapshot(character)
	if (rpg.MigrateLanguagePoolGrantToAdminFloors) then
		rpg.MigrateLanguagePoolGrantToAdminFloors(character)
	end

	local snapshot = {
		mode = "languages",
		pool = (rpg.GetLanguagePointPool and rpg.GetLanguagePointPool(character))
			or math.max(0, math.floor(tonumber(ix.config.Get("havenRpgCreationPointsLanguage", 300)) or 300)),
		languages = {},
		current = {},
		adminFloors = rpg.GetLanguageAdminFloorMap and rpg.GetLanguageAdminFloorMap(character) or {}
	}

	-- Ensure server default has a 100% floor when players must keep a default language.
	-- This matches the CharacterLoaded logic so the respec UI enforces the same rules.
	local srvDefault = ix.config.Get("languagesServerDefault", "")
	srvDefault = tostring(srvDefault or ""):Trim()

	if (srvDefault ~= "" and ix.config.Get("languagesAllowNoLanguage", true) == false
		and !(rpg.DATA_LANGUAGE_FLOORS_EXPLICIT and character.GetData and character:GetData(rpg.DATA_LANGUAGE_FLOORS_EXPLICIT) == true)
		and rpg.SetLanguageAdminFloor and rpg.GetLanguageAdminFloor) then

		if (rpg.GetLanguageAdminFloor(character, srvDefault) < 100) then
			rpg.SetLanguageAdminFloor(character, srvDefault, 100)
		end

		-- Also ensure the character actually has 100% fluency in the server default.
		-- The floor protects the minimum, but fluency must be set separately.
		if (character and character.AddLanguage and !character:CanSpeakLanguage(srvDefault)) then
			character:AddLanguage(srvDefault)
		end

		character:Save()
		snapshot.adminFloors = rpg.GetLanguageAdminFloorMap(character) or {}
	end

	rpg.RefreshLanguageListFromHavensLanguages()

	if (character and character.GetLanguageFluencyMap) then
		snapshot.current = character:GetLanguageFluencyMap() or {}
	end

	for id, def in pairs(rpg.languages.list or {}) do
		-- Include hidden languages if the character already knows them, marked as hidden.
		local known = snapshot.current[id] ~= nil
		if (!def.isHidden or known) then
			snapshot.languages[id] = {
				name = def.name,
				category = def.category or "",
				isHidden = def.isHidden or false
			}
		end
	end

	-- Clamp current fluency to admin floors so the UI shows correct costs.
	if (rpg and rpg.ClampLanguageAllocToAdminFloors) then
		snapshot.current = rpg.ClampLanguageAllocToAdminFloors(snapshot.current, snapshot.adminFloors)
	end

	return snapshot
end

function rpg.BuildLevelUpCatalog(character)
	local base = rpg.BuildDraftFromCharacter(character)

	if (!base) then
		return nil
	end

	local fromLevel = rpg.GetAppliedBuildLevel(character)
	local toLevel = math.min(20, fromLevel + 1)

	return {
		mode = "levelup",
		fromLevel = fromLevel,
		toLevel = toLevel,
		pending = rpg.GetPendingLevels(character),
		delta = rpg.GetLevelDeltaBudget(
			fromLevel,
			toLevel,
			base.class,
			base.background,
			base.ancestry,
			base.customBackground
		),
		base = base,
		bioTier = rpg.GetCharacterBioresonanceTier and (rpg.GetCharacterBioresonanceTier(character) or 0) or 0,
		bioAttuned = rpg.CharacterHasBioresonance and rpg.CharacterHasBioresonance(character) or false,
		attributeKeys = rpg.ATTR_KEYS,
		rankNames = rpg.RANK_NAMES
	}
end

function rpg.SendPlayerRespecOpen(client, languages)
	if (!IsValid(client) or !client:IsPlayer()) then
		return false
	end

	local character = client:GetCharacter()

	if (!character) then
		client:Notify("You need a character.")
		return false
	end

	languages = languages == true

	if (languages) then
		local canLang = (rpg.CanPlayerOpenLanguageSpend and rpg.CanPlayerOpenLanguageSpend(character))
			or rpg.CanPlayerRespecLanguages(character)

		if (!canLang) then
			client:Notify("Language spend / respec is not available right now.")
			return false
		end
	elseif (!rpg.CanPlayerRespec(character)) then
		client:Notify("Respec is not available right now.")
		return false
	end

	local snapshot = languages and rpg.BuildPlayerLanguageRespecSnapshot(character)
		or rpg.BuildPlayerStatRespecSnapshot(character)

	net.Start("ixRpgRespecOpen")
	net.WriteBool(languages)
	net.WriteTable(snapshot)
	net.Send(client)

	return true
end

function rpg.SendPlayerLevelUpOpen(client)
	if (!IsValid(client) or !client:IsPlayer()) then
		return false
	end

	local character = client:GetCharacter()

	if (!character) then
		client:Notify("You need a character.")
		return false
	end

	if (!rpg.CanPlayerLevelUp(character)) then
		client:Notify("Level up is not available right now.")
		return false
	end

	local snapshot = rpg.BuildLevelUpCatalog(character)

	if (!snapshot) then
		client:Notify("No sheet to level up from.")
		return false
	end

	net.Start("ixRpgLevelUpOpen")
	net.WriteTable(snapshot)
	net.Send(client)

	return true
end

net.Receive("ixRpgRespecRequestOpen", function(_, client)
	if (!IsValid(client)) then
		return
	end

	rpg.SendPlayerRespecOpen(client, net.ReadBool())
end)

net.Receive("ixRpgLevelUpRequestOpen", function(_, client)
	if (!IsValid(client)) then
		return
	end

	rpg.SendPlayerLevelUpOpen(client)
end)

net.Receive("ixRpgRespecApply", function(_, client)
	if (!IsValid(client)) then
		return
	end

	local character = client:GetCharacter()

	if (!character) then
		return
	end

	local languages = net.ReadBool()
	local payload = net.ReadTable()

	if (!istable(payload)) then
		client:Notify("Respec failed: malformed payload.")
		return
	end

	if (languages) then
		local canLang = (rpg.CanPlayerOpenLanguageSpend and rpg.CanPlayerOpenLanguageSpend(character))
			or rpg.CanPlayerRespecLanguages(character)

		if (!canLang) then
			client:Notify("Language spend / respec is not available right now.")
			return
		end

		local ok, err = rpg.ApplyLanguageRespec(character, payload.languages or payload)

		if (!ok) then
			client:Notify("Language respec failed: " .. tostring(err or "invalid"))
			return
		end

		client:Notify("Languages updated.")
		rpg.NotifyRespecState(character)

		return
	end

	if (!rpg.CanPlayerRespec(character)) then
		client:Notify("Respec is not available right now.")
		return
	end

	-- Never trust a client-sent level; use the real stored sheet level (not masked force-respec 1).
	payload.level = math.Clamp(
		(rpg.GetRespecSheetLevel and rpg.GetRespecSheetLevel(character))
			or math.max(rpg.GetLevel(character), rpg.StartingLevelForCharacter(character)),
		1, 20
	)

	local ok, err = rpg.ApplySf2eBuild(character, payload)

	if (!ok) then
		client:Notify("Respec failed: " .. tostring(err or "invalid build"))
		return
	end

	character:Save()
	character:Sync(client)

	local pending = rpg.GetPendingLevels(character)

	client:Notify(string.format("Sheet complete. Level %d %s.",
		rpg.GetLevel(character),
		(rpg.GetClassDef(character) or {}).name or "character"))

	if (pending > 0) then
		client:Notify(string.format("You have %d Level Up%s ready on your Character panel.",
			pending, pending == 1 and "" or "s"))
	end

	rpg.NotifyRespecState(character)
	hook.Run("HavenRpgSheetUpdated", client, character)
end)

net.Receive("ixRpgLevelUpApply", function(_, client)
	if (!IsValid(client)) then
		return
	end

	local character = client:GetCharacter()

	if (!character) then
		return
	end

	local payload = net.ReadTable()

	if (!istable(payload)) then
		client:Notify("Level up failed: malformed payload.")
		return
	end

	if (!rpg.CanPlayerLevelUp(character)) then
		client:Notify("Level up is not available right now.")
		return
	end

	local ok, err, toLevel = rpg.ApplyLevelUpBuild(character, payload)

	if (!ok) then
		client:Notify("Level up failed: " .. tostring(err or "invalid"))
		return
	end

	character:Save()
	character:Sync(client)

	local pending = rpg.GetPendingLevels(character)

	client:Notify(string.format("Level %d choices applied.", toLevel or rpg.GetLevel(character)))

	if (pending > 0) then
		client:Notify(string.format("%d Level Up%s remaining.", pending, pending == 1 and "" or "s"))
	end

	rpg.NotifyRespecState(character)
	hook.Run("HavenRpgSheetUpdated", client, character)
end)
