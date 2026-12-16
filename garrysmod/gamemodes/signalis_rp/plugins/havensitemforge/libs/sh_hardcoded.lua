-- Hardcoded forge modules (landmine, etc.): menu entries + server behavior.
-- Loaded before sh_template.lua (alphabetical). Serializes via template.hardcodedModules (JSON).

ix.itemforge = ix.itemforge or {}

ix.itemforge.FORGE_IMAGE_VIEWER_DEFAULTS = {
	useText = "Image Viewer",
	icon = "icon16/picture_go.png",
	imageUrls = "",
	viewSound = "",
	viewSoundLocal = false,
	viewSoundRange = 300,
	exitSound = "",
	exitSoundLocal = false,
	exitSoundRange = 300,
	stretchToFill = false,
}

ix.itemforge.FORGE_DOCUMENT_VIEWER_DEFAULTS = {
	useText = "Document Viewer",
	icon = "icon16/page_white_world.png",
	webUrl = "",
	viewSound = "",
	viewSoundLocal = false,
	viewSoundRange = 300,
	exitSound = "",
	exitSoundLocal = false,
	exitSoundRange = 300,
	stretchToFill = true,
}

ix.itemforge.FORGE_LANDMINE_DEFAULTS = {
	proximity = false,
	-- When proximity = true, players within this range detonate (no touch required).
	proximityRange = 128,
	-- When proximity = false, poll distance to player; ix_item often never fires StartTouch for footsteps.
	contactRadius = 56,
	blastDamage = 100,
	blastRadius = 200,
	physicsRadius = nil, -- nil = use blastRadius
	blastMagnitude = 120,
	effectScale = 1,
	armLabel = "Arm",
	disarmLabel = "Disarm",
	armSound = "",
	disarmSound = "",
	explodeSound = "",
}

local function boolish(v, default)
	if v == nil then return default end
	if v == true or v == 1 or v == "1" then return true end
	if v == false or v == 0 or v == "0" then return false end
	if isstring(v) then
		local s = v:lower():Trim()
		if s == "yes" or s == "true" or s == "on" then return true end
		if s == "no" or s == "false" or s == "off" then return false end
	end
	return default
end

function ix.itemforge.NormalizeImageViewerOptions(opts)
	opts = istable(opts) and opts or {}
	local d = ix.itemforge.FORGE_IMAGE_VIEWER_DEFAULTS
	local useText = isstring(opts.useText) and opts.useText:Trim() or d.useText
	if useText == "" then useText = d.useText end
	local icon = isstring(opts.icon) and opts.icon:Trim() or d.icon
	if icon == "" then icon = d.icon end
	local vr = tonumber(opts.viewSoundRange) or d.viewSoundRange
	local er = tonumber(opts.exitSoundRange) or d.exitSoundRange
	vr = math.Clamp(math.floor(vr + 0.5), 1, 8192)
	er = math.Clamp(math.floor(er + 0.5), 1, 8192)
	return {
		useText = useText,
		icon = icon,
		imageUrls = isstring(opts.imageUrls) and opts.imageUrls or d.imageUrls,
		viewSound = isstring(opts.viewSound) and opts.viewSound or "",
		viewSoundLocal = boolish(opts.viewSoundLocal, d.viewSoundLocal),
		viewSoundRange = vr,
		exitSound = isstring(opts.exitSound) and opts.exitSound or "",
		exitSoundLocal = boolish(opts.exitSoundLocal, d.exitSoundLocal),
		exitSoundRange = er,
		stretchToFill = boolish(opts.stretchToFill, d.stretchToFill),
	}
end

function ix.itemforge.ParseImageViewerUrls(raw)
	local t = {}
	if not isstring(raw) then return t end
	for piece in string.gmatch(raw, "[^,]+") do
		local u = string.Trim(piece)
		if u ~= "" then
			t[#t + 1] = u
		end
	end
	return t
end

function ix.itemforge.NormalizeLandmineOptions(opts)
	opts = istable(opts) and opts or {}
	local d = ix.itemforge.FORGE_LANDMINE_DEFAULTS
	local out = {
		proximity = boolish(opts.proximity, d.proximity),
		proximityRange = math.max(8, tonumber(opts.proximityRange) or d.proximityRange),
		contactRadius = math.max(8, tonumber(opts.contactRadius) or d.contactRadius),
		blastDamage = math.max(0, tonumber(opts.blastDamage) or d.blastDamage),
		blastRadius = math.max(1, tonumber(opts.blastRadius) or d.blastRadius),
		physicsRadius = tonumber(opts.physicsRadius),
		blastMagnitude = math.max(0, tonumber(opts.blastMagnitude) or d.blastMagnitude),
		effectScale = math.max(0.1, tonumber(opts.effectScale) or d.effectScale),
		armLabel = isstring(opts.armLabel) and opts.armLabel ~= "" and opts.armLabel or d.armLabel,
		disarmLabel = isstring(opts.disarmLabel) and opts.disarmLabel ~= "" and opts.disarmLabel or d.disarmLabel,
		armSound = isstring(opts.armSound) and opts.armSound or "",
		disarmSound = isstring(opts.disarmSound) and opts.disarmSound or "",
		explodeSound = isstring(opts.explodeSound) and opts.explodeSound or "",
	}
	if not out.physicsRadius or out.physicsRadius <= 0 then
		out.physicsRadius = out.blastRadius
	end
	return out
end

function ix.itemforge.GetHardcodedModuleIds()
	return { "image_viewer", "document_viewer", "landmine" }
end

function ix.itemforge.GetHardcodedModuleTitle(id)
	id = tostring(id or "")
	if id == "landmine" then return "Landmine" end
	if id == "image_viewer" then return "Image Viewer" end
	if id == "document_viewer" then return "Document Viewer" end
	return id
end

function ix.itemforge.NormalizeDocumentViewerOptions(opts)
	opts = istable(opts) and opts or {}
	local d = ix.itemforge.FORGE_DOCUMENT_VIEWER_DEFAULTS
	local useText = isstring(opts.useText) and opts.useText:Trim() or d.useText
	if useText == "" then useText = d.useText end
	local icon = isstring(opts.icon) and opts.icon:Trim() or d.icon
	if icon == "" then icon = d.icon end
	local webUrl = isstring(opts.webUrl) and opts.webUrl:Trim() or d.webUrl
	local vr = tonumber(opts.viewSoundRange) or d.viewSoundRange
	local er = tonumber(opts.exitSoundRange) or d.exitSoundRange
	vr = math.Clamp(math.floor(vr + 0.5), 1, 8192)
	er = math.Clamp(math.floor(er + 0.5), 1, 8192)
	return {
		useText = useText,
		icon = icon,
		webUrl = webUrl,
		viewSound = isstring(opts.viewSound) and opts.viewSound or "",
		viewSoundLocal = boolish(opts.viewSoundLocal, d.viewSoundLocal),
		viewSoundRange = vr,
		exitSound = isstring(opts.exitSound) and opts.exitSound or "",
		exitSoundLocal = boolish(opts.exitSoundLocal, d.exitSoundLocal),
		exitSoundRange = er,
		stretchToFill = boolish(opts.stretchToFill, d.stretchToFill),
	}
end

function ix.itemforge.LandmineArmedDataKey(idx)
	return "forge_lm_armed_" .. tostring(idx)
end

local function isArmedItem(item, idx)
	if not item or not item.GetData then return false end
	local v = item:GetData(ix.itemforge.LandmineArmedDataKey(idx), false)
	return v == true or v == 1 or v == "1" or v == "true"
end

-- Append hardcoded function buttons to `out` (same pattern as attached functions).
function ix.itemforge.AppendHardcodedFunctions(out, t, forClient)
	if not istable(out) or not istable(t) then return end
	local modules = t.hardcodedModules or {}
	for i, entry in ipairs(modules) do
		local mid = tostring(entry.moduleId or entry.id or "")
		if mid == "landmine" then
			local opts = ix.itemforge.NormalizeLandmineOptions(entry.options)
			local base = "hc_landmine_" .. i
			local armKey = base .. "_arm"
			local disKey = base .. "_disarm"

			out[armKey] = {
				name = opts.armLabel,
				tip = opts.armLabel,
				icon = "icon16/bomb.png",
				_isForgeHardcoded = true,
				_forgeHardcodedModule = "landmine",
				_forgeHardcodedIndex = i,
				_forgeHardcodedRole = "arm",
				OnCanRun = function(item)
					return not isArmedItem(item, i)
				end,
				OnRun = function(item)
					if forClient then return false end
					local ply = item.player
					if not SERVER or not IsValid(ply) then return false end
					if item.SetData then
						item:SetData(ix.itemforge.LandmineArmedDataKey(i), true)
					end
					if opts.armSound and opts.armSound ~= "" then
						ply:EmitSound(opts.armSound, 60)
					end
					return false
				end,
			}

			out[disKey] = {
				name = opts.disarmLabel,
				tip = opts.disarmLabel,
				icon = "icon16/shield.png",
				_isForgeHardcoded = true,
				_forgeHardcodedModule = "landmine",
				_forgeHardcodedIndex = i,
				_forgeHardcodedRole = "disarm",
				OnCanRun = function(item)
					return isArmedItem(item, i)
				end,
				OnRun = function(item)
					if forClient then return false end
					local ply = item.player
					if not SERVER or not IsValid(ply) then return false end
					if item.SetData then
						item:SetData(ix.itemforge.LandmineArmedDataKey(i), false)
					end
					if opts.disarmSound and opts.disarmSound ~= "" then
						ply:EmitSound(opts.disarmSound, 60)
					end
					return false
				end,
			}
		elseif mid == "image_viewer" then
			local opts = ix.itemforge.NormalizeImageViewerOptions(entry.options)
			local fnKey = "hc_imageviewer_" .. i
			local iconPath = opts.icon
			if not iconPath or iconPath == "" then
				iconPath = "icon16/picture_go.png"
			end

			out[fnKey] = {
				name = opts.useText,
				tip = opts.useText,
				icon = iconPath,
				_isForgeHardcoded = true,
				_forgeHardcodedModule = "image_viewer",
				_forgeHardcodedIndex = i,
				OnCanRun = function()
					return true
				end,
				OnRun = function(item)
					if forClient then return false end
					local ply = item.player
					if not SERVER or not IsValid(ply) then return false end

					local urls = ix.itemforge.ParseImageViewerUrls(opts.imageUrls)
					if #urls == 0 then
						ply:Notify("This item has no image URLs configured.")
						return false
					end

					if ix.itemforge.SendImageViewerOpen then
						ix.itemforge.SendImageViewerOpen(ply, urls, opts, item)
					end
					return false
				end,
			}
		elseif mid == "document_viewer" then
			local opts = ix.itemforge.NormalizeDocumentViewerOptions(entry.options)
			local fnKey = "hc_docviewer_" .. i
			local iconPath = opts.icon
			if not iconPath or iconPath == "" then
				iconPath = "icon16/page_white_world.png"
			end

			out[fnKey] = {
				name = opts.useText,
				tip = opts.useText,
				icon = iconPath,
				_isForgeHardcoded = true,
				_forgeHardcodedModule = "document_viewer",
				_forgeHardcodedIndex = i,
				OnCanRun = function()
					return true
				end,
				OnRun = function(item)
					if forClient then return false end
					local ply = item.player
					if not SERVER or not IsValid(ply) then return false end

					local webUrl = tostring(opts.webUrl or ""):Trim()
					if webUrl == "" then
						ply:Notify("This item has no webpage URL configured.")
						return false
					end

					if ix.itemforge.SendDocumentViewerOpen then
						ix.itemforge.SendDocumentViewerOpen(ply, webUrl, opts, item)
					end
					return false
				end,
			}
		end
	end
end

-- Chain ITEM.OnEntityCreated for world-only behavior (uses self.forgeTemplate each call).
function ix.itemforge.ApplyHardcodedWorldHooks(ITEM, t)
	if not ITEM then return end
	if ITEM._forgeOldOnEntityCreated == nil then
		ITEM._forgeOldOnEntityCreated = ITEM.OnEntityCreated
	end
	local base = ITEM._forgeOldOnEntityCreated
	ITEM.OnEntityCreated = function(self, ent)
		if base then
			base(self, ent)
		end
		if SERVER and ix.itemforge.SetupLandmineWorldEntity then
			local tmpl = self.forgeTemplate or t
			if istable(tmpl) then
				local modules = tmpl.hardcodedModules or {}
				for _, entry in ipairs(modules) do
					if tostring(entry.moduleId or entry.id or "") == "landmine" then
						ix.itemforge.SetupLandmineWorldEntity(ent, tmpl)
						return
					end
				end
			end
		end
	end
end

if SERVER then
	-- Template table keys are normalized (spaces -> _) in SaveTemplate; instance uniqueID may not be.
	local function normalizedTemplateUid(item)
		if not item or not item.uniqueID then return nil end
		return string.gsub(tostring(item.uniqueID), "%s+", "_")
	end

	-- Library template can be replaced on save (new table); world timers must not keep a stale `template` closure.
	local function resolveLiveForgeTemplate(item, spawnTimeTemplate)
		local nuid = normalizedTemplateUid(item)
		if nuid and ix.itemforge.templates and ix.itemforge.templates[nuid] then
			return ix.itemforge.templates[nuid]
		end
		if item and istable(item.forgeTemplate) then
			return item.forgeTemplate
		end
		return spawnTimeTemplate
	end

	--- After Save Item / RestoreFromBackup, rebind landmine timers & touch on world ix_item props for this UID.
	function ix.itemforge.RefreshHardcodedWorldEntitiesForTemplate(uid)
		if not uid then return end
		uid = string.gsub(tostring(uid), "%s+", "_")
		local tpl = ix.itemforge.templates and ix.itemforge.templates[uid]
		local hasLandmine = false
		if tpl and istable(tpl.hardcodedModules) then
			for _, e in ipairs(tpl.hardcodedModules) do
				if tostring(e.moduleId or e.id or "") == "landmine" then
					hasLandmine = true
					break
				end
			end
		end

		for _, ent in ipairs(ents.FindByClass("ix_item")) do
			if IsValid(ent) and ent.ixItemID then
				local inst = ix.item.instances[ent.ixItemID]
				if inst and normalizedTemplateUid(inst) == uid then
					local hadSetup = ent.ixForgeLandmineSetup
					if ent.ixForgeLandmineTimer and timer.Exists(ent.ixForgeLandmineTimer) then
						timer.Remove(ent.ixForgeLandmineTimer)
					end
					ent.ixForgeLandmineTimer = nil
					ent.ixForgeLandmineSetup = false

					if hasLandmine and tpl then
						ix.itemforge.SetupLandmineWorldEntity(ent, tpl)
					elseif hadSetup then
						-- Landmine removed from template: drop scripted touch overrides from a prior setup.
						ent.StartTouch = nil
						ent.Touch = nil
					end
				end
			end
		end
	end

	local function findLandmineOptsForIndex(t, idx)
		if not istable(t) then return nil end
		local modules = t.hardcodedModules or {}
		local entry = modules[idx]
		if not entry then return nil end
		if tostring(entry.moduleId or entry.id or "") ~= "landmine" then return nil end
		return ix.itemforge.NormalizeLandmineOptions(entry.options)
	end

	--- Staff noclip / Helix-style observer flight and spectating should not trip landmines.
	local function landmineSkipPlayerForTrigger(ply)
		if not IsValid(ply) or not ply:IsPlayer() then return true end
		local mt = ply:GetMoveType()
		if mt == MOVETYPE_NOCLIP then return true end
		if mt == MOVETYPE_OBSERVER then return true end
		if TEAM_SPECTATOR ~= nil and ply.Team and ply:Team() == TEAM_SPECTATOR then return true end
		if ply.GetObserverMode then
			local om = ply:GetObserverMode()
			if om ~= nil and om ~= OBS_MODE_NONE then return true end
		end
		return false
	end

	function ix.itemforge.SetupLandmineWorldEntity(ent, template)
		if not IsValid(ent) or ent:GetClass() ~= "ix_item" then return end
		if not istable(template) then return end
		if ent.ixForgeLandmineSetup then return end
		ent.ixForgeLandmineSetup = true

		local itemID = ent.ixItemID
		if not itemID then return end

		ent:CallOnRemove("ixitemforge_landmine_cleanup_" .. ent:EntIndex(), function()
			local tid = ent.ixForgeLandmineTimer
			if tid and timer.Exists(tid) then
				timer.Remove(tid)
			end
		end)

		local function getItem()
			return ix.item.instances[itemID]
		end

		local function detonate(landIdx)
			if ent.ixForgeLandmineDetonated then return end
			local item = getItem()
			if not item then return end
			local liveT = resolveLiveForgeTemplate(item, template)
			local opts = findLandmineOptsForIndex(liveT, landIdx)
			if not opts then return end
			if not isArmedItem(item, landIdx) then return end

			ent.ixForgeLandmineDetonated = true
			local pos = ent:GetPos()
			-- Helix GM:EntityTakeDamage sets damage to 0 when inflictor is class "ix_item"
			-- (world item props). Never use the mine entity as inflictor for blast damage.
			local world = game.GetWorld()

			-- World as inflictor: Helix zeros damage when inflictor is class "ix_item".
			-- Do not add a second player damage pass here — that doubled damage once BlastDamage worked.
			util.BlastDamage(world, world, pos, opts.blastRadius, opts.blastDamage)

			local physR = opts.physicsRadius or opts.blastRadius
			for _, e in ipairs(ents.FindInSphere(pos, physR)) do
				if IsValid(e) and e:GetMoveType() == MOVETYPE_VPHYSICS then
					local phys = e:GetPhysicsObject()
					if IsValid(phys) then
						local dir = (e:GetPos() - pos)
						if dir:LengthSqr() < 1 then dir = Vector(0, 0, 1) end
						dir:Normalize()
						phys:ApplyForceCenter(dir * (opts.blastMagnitude * phys:GetMass() * 0.02))
					end
				end
			end

			local ed = EffectData()
			ed:SetOrigin(pos)
			ed:SetMagnitude(math.floor((opts.blastMagnitude or 100) * (opts.effectScale or 1)))
			util.Effect("Explosion", ed, true, true)

			util.ScreenShake(pos, math.min(opts.blastMagnitude, 50), 4, 0.75, physR * 2)

			if opts.explodeSound and opts.explodeSound ~= "" then
				sound.Play(opts.explodeSound, pos, 100, 100, 1)
			end

			item:Remove()
		end

		-- Distance poll: ix_item often does not receive StartTouch when a player walks on the prop.
		-- Proximity mode uses proximityRange; otherwise contactRadius (~step-on distance).
		local function landmineModulesForItem(item)
			local liveT = resolveLiveForgeTemplate(item, template)
			if not istable(liveT) then return {} end
			return liveT.hardcodedModules or {}
		end
		local modulesSnap = template.hardcodedModules or {}
		local hasLandmine = false
		for _, entry in ipairs(modulesSnap) do
			if tostring(entry.moduleId or entry.id or "") == "landmine" then
				hasLandmine = true
				break
			end
		end
		if hasLandmine then
			local tid = "ixforge_lm_" .. ent:EntIndex()
			ent.ixForgeLandmineTimer = tid
			timer.Create(tid, 0.2, 0, function()
				if not IsValid(ent) then
					if tid and timer.Exists(tid) then timer.Remove(tid) end
					return
				end
				local item = getItem()
				if not item then return end
				local minePos = ent:GetPos()
				local modules = landmineModulesForItem(item)
				for idx, entry in ipairs(modules) do
					if tostring(entry.moduleId or entry.id or "") == "landmine" then
						local opts = ix.itemforge.NormalizeLandmineOptions(entry.options)
						if isArmedItem(item, idx) then
							local r = opts.proximity and opts.proximityRange or opts.contactRadius
							for _, ply in ipairs(player.GetAll()) do
								if IsValid(ply) and ply:Alive() and not landmineSkipPlayerForTrigger(ply) and ply:GetPos():Distance(minePos) <= r then
									detonate(idx)
									return
								end
							end
						end
					end
				end
			end)
		end

		-- Extra touch paths (some setups still fire these)
		local function landmineTouch(other)
			if ent.ixForgeLandmineDetonated then return end
			if not IsValid(other) or not other:IsPlayer() then return end
			if landmineSkipPlayerForTrigger(other) then return end
			local item = getItem()
			if not item then return end
			local mods = landmineModulesForItem(item)
			for idx, entry in ipairs(mods) do
				if tostring(entry.moduleId or entry.id or "") == "landmine" then
					local opts = ix.itemforge.NormalizeLandmineOptions(entry.options)
					if isArmedItem(item, idx) then
						local r = opts.proximity and opts.proximityRange or opts.contactRadius
						if other:GetPos():Distance(ent:GetPos()) <= r * 1.1 then
							detonate(idx)
							return
						end
					end
				end
			end
		end
		function ent:StartTouch(other)
			landmineTouch(other)
		end
		function ent:Touch(other)
			landmineTouch(other)
		end
	end
end
