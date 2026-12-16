-- Respec flags, stat masking, and major-patch forcing for the SF2e sheet.
-- Masked characters read as an empty sheet until they finish /respec.

ix.haven = ix.haven or {}
ix.haven.rpg = ix.haven.rpg or {}

local rpg = ix.haven.rpg

rpg.DATA_ALLOW_RESPEC = "haven_rpg_allow_respec"
rpg.DATA_ALLOW_RESPEC_LANG = "haven_rpg_allow_respec_lang"
rpg.DATA_FORCE_RESPEC = "haven_rpg_force_respec"
rpg.DATA_FORCE_RESPEC_LANG = "haven_rpg_force_respec_lang"
rpg.DATA_LAST_RESPEC = "haven_rpg_last_respec"
rpg.DATA_LAST_RESPEC_LANG = "haven_rpg_last_respec_lang"
rpg.DATA_MAJOR_PATCH = "haven_rpg_major_patch"
rpg.DATA_MAJOR_LANGUAGE_PATCH = "haven_rpg_major_language_patch"

rpg._storedReadDepth = rpg._storedReadDepth or 0

--- @realm shared
function rpg.GetCurrentMajorPatch()
	local plugin = ix.plugin and ix.plugin.Get and ix.plugin.Get("havensrpgsystem")

	return math.max(0, math.floor(tonumber(plugin and plugin.majorPatch) or 0))
end

--- True sheet level for /respec (ignores force-respec stat masking).
--- Live GetLevel returns 1 while forced, which would wrongly cap skills at Trained.
-- @realm shared
function rpg.GetRespecSheetLevel(character)
	if (!character) then
		return 1
	end

	local function readLevel()
		local fromData = math.Clamp(math.floor(tonumber(character:GetData(rpg.DATA_LEVEL, 1)) or 1), 1, 20)
		local fromBuild = 1
		local build = character:GetData(rpg.DATA_BUILD)

		if (istable(build) and tonumber(build.level)) then
			fromBuild = math.Clamp(math.floor(tonumber(build.level) or 1), 1, 20)
		end

		local startLevel = rpg.StartingLevelForCharacter and rpg.StartingLevelForCharacter(character) or 1

		return math.max(fromData, fromBuild, startLevel)
	end

	if (rpg.WithStoredStats) then
		return rpg.WithStoredStats(readLevel)
	end

	return readLevel()
end

--- @realm shared
function rpg.GetCurrentMajorLanguagePatch()
	local plugin = ix.plugin and ix.plugin.Get and ix.plugin.Get("havensrpgsystem")

	return math.max(0, math.floor(tonumber(plugin and plugin.majorLanguagePatch) or 0))
end

--- Runs `fn` with masking disabled so storage can be read directly.
-- @realm shared
function rpg.WithStoredStats(fn)
	rpg._storedReadDepth = (rpg._storedReadDepth or 0) + 1

	local ok, a, b, c, d = pcall(fn)

	rpg._storedReadDepth = math.max(0, (rpg._storedReadDepth or 1) - 1)

	if (!ok) then
		error(a)
	end

	return a, b, c, d
end

--- @realm shared
function rpg.IsReadingStoredStats()
	return (rpg._storedReadDepth or 0) > 0
end

local function flagOn(character, key)
	return character and character.GetData and character:GetData(key) == true
end

--- @realm shared
function rpg.IsAllowRespec(character)
	return flagOn(character, rpg.DATA_ALLOW_RESPEC)
end

--- @realm shared
function rpg.IsAllowRespecLanguages(character)
	return flagOn(character, rpg.DATA_ALLOW_RESPEC_LANG)
end

--- @realm shared
function rpg.IsForceRespec(character)
	return flagOn(character, rpg.DATA_FORCE_RESPEC)
end

--- @realm shared
function rpg.IsForceRespecLanguages(character)
	return flagOn(character, rpg.DATA_FORCE_RESPEC_LANG)
end

--- Stats read as empty while a forced respec is pending.
-- @realm shared
function rpg.ShouldMaskStats(character)
	return rpg.IsForceRespec(character) and !rpg.IsReadingStoredStats()
end

--- @realm shared
function rpg.ShouldMaskLanguages(character)
	return rpg.IsForceRespecLanguages(character) and !rpg.IsReadingStoredStats()
end

--- Players may open /respec when allowed, forced, or their sheet was never built.
-- @realm shared
function rpg.CanPlayerRespec(character)
	if (!character) then
		return false
	end

	if (rpg.IsAllowRespec(character) or rpg.IsForceRespec(character)) then
		return true
	end

	return character:GetData(rpg.DATA_SHEET_COMPLETE) != true
end

--- Staff-granted / forced language rebuild.
-- @realm shared
function rpg.CanPlayerRespecLanguages(character)
	return rpg.IsAllowRespecLanguages(character) or rpg.IsForceRespecLanguages(character)
end

--- Open /respeclanguages: granted respec, forced patch, or unspent pool (e.g. linguist feats).
-- @realm shared
function rpg.CanPlayerOpenLanguageSpend(character)
	if (!character) then
		return false
	end

	if (rpg.CanPlayerRespecLanguages(character)) then
		return true
	end

	return rpg.GetUnspentLanguagePoints and rpg.GetUnspentLanguagePoints(character) > 0
end

--- @realm shared
function rpg.GetLastRespecTime(character, languages)
	if (!character) then
		return 0
	end

	local key = languages and rpg.DATA_LAST_RESPEC_LANG or rpg.DATA_LAST_RESPEC

	return math.max(0, math.floor(tonumber(character:GetData(key, 0)) or 0))
end

--- @realm shared
function rpg.FormatRespecTimeAgo(unix)
	unix = math.floor(tonumber(unix) or 0)

	if (unix <= 0) then
		return "never"
	end

	local delta = math.max(0, os.time() - unix)
	local days = math.floor(delta / 86400)
	local hours = math.floor((delta % 86400) / 3600)
	local mins = math.floor((delta % 3600) / 60)

	return string.format("%dd %dh %dm ago", days, hours, mins)
end

--- @realm shared
function rpg.BuildRespecFlagSnapshot(character)
	if (!character) then
		return {}
	end

	local storedPatch = character:GetData(rpg.DATA_MAJOR_PATCH)
	local storedLangPatch = character:GetData(rpg.DATA_MAJOR_LANGUAGE_PATCH)

	return {
		allow = rpg.IsAllowRespec(character),
		allowLang = rpg.IsAllowRespecLanguages(character),
		force = rpg.IsForceRespec(character),
		forceLang = rpg.IsForceRespecLanguages(character),
		complete = character:GetData(rpg.DATA_SHEET_COMPLETE) == true,
		last = rpg.GetLastRespecTime(character, false),
		lastLang = rpg.GetLastRespecTime(character, true),
		majorPatch = storedPatch == nil and nil or math.floor(tonumber(storedPatch) or 0),
		currentPatch = rpg.GetCurrentMajorPatch(),
		majorLanguagePatch = storedLangPatch == nil and nil or math.floor(tonumber(storedLangPatch) or 0),
		currentLanguagePatch = rpg.GetCurrentMajorLanguagePatch()
	}
end

if (SERVER) then
	--- Stamp the live major-patch ids onto a newly created character.
	function rpg.StampCharacterMajorPatch(character)
		if (!character) then
			return
		end

		character:SetData(rpg.DATA_MAJOR_PATCH, rpg.GetCurrentMajorPatch())
		character:SetData(rpg.DATA_MAJOR_LANGUAGE_PATCH, rpg.GetCurrentMajorLanguagePatch())
	end

	local function applyOutdatedPatch(character, storedKey, current, forceKey)
		if (!character) then
			return false
		end

		current = math.max(0, math.floor(tonumber(current) or 0))
		local stored = character:GetData(storedKey)

		if (stored == nil) then
			if (current <= 1) then
				return false
			end
		else
			stored = math.floor(tonumber(stored) or 0)

			if (stored >= current) then
				return false
			end
		end

		character:SetData(forceKey, true)
		character:SetData(storedKey, current)

		return true
	end

	--- Outdated stat patch forces a full SF2e rebuild.
	--- Keep the stored sheet so /respec can prefill it; gameplay reads stay masked
	--- via ShouldMaskStats until the player finishes the rebuild.
	function rpg.ApplyMajorPatchOnLoad(character)
		return applyOutdatedPatch(character, rpg.DATA_MAJOR_PATCH, rpg.GetCurrentMajorPatch(), rpg.DATA_FORCE_RESPEC)
	end

	function rpg.ApplyMajorLanguagePatchOnLoad(character)
		return applyOutdatedPatch(character, rpg.DATA_MAJOR_LANGUAGE_PATCH, rpg.GetCurrentMajorLanguagePatch(), rpg.DATA_FORCE_RESPEC_LANG)
	end

	function rpg.SetRespecFlags(character, flags)
		if (!character or !istable(flags)) then
			return
		end

		character:SetData(rpg.DATA_ALLOW_RESPEC, flags.allow == true)
		character:SetData(rpg.DATA_ALLOW_RESPEC_LANG, flags.allowLang == true)
		character:SetData(rpg.DATA_FORCE_RESPEC, flags.force == true)
		character:SetData(rpg.DATA_FORCE_RESPEC_LANG, flags.forceLang == true)
	end

	function rpg.NotifyRespecState(character)
		local ply = character and character.GetPlayer and character:GetPlayer()

		if (!IsValid(ply)) then
			return
		end

		net.Start("ixRpgRespecState")
		net.WriteTable(rpg.BuildRespecFlagSnapshot(character))
		net.Send(ply)
	end
end
