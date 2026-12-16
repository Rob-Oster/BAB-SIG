local PLUGIN = PLUGIN

PLUGIN.name = "Hunger & Thirst system"
PLUGIN.author = "Haven (Original by Kanade)"
PLUGIN.description = "Adds hunger & thirst."
PLUGIN.license = [[meow]]

local HUNGER_DECAY_SPEED = 1000
local HUNGER_DECAY_AMOUNT = 1
local MAX_HUNGER = 200
local HUNGRY = 100
local VERY_HUNGRY = 50
local TOO_HUNGRY = 1

local THIRST_DECAY_SPEED = 125
local THIRST_DECAY_AMOUNT = 1
local MAX_THIRST = 200
local THIRSTY = 100
local VERY_THIRSTY = 50
local TOO_THIRSTY = 1

-- Config keys are prefixed "00." -- "12." so the Helix admin config menu (which
-- sorts alphabetically inside a category) lists them in this exact order:
--   master switch -> decay speeds & amounts -> maxes -> mild tiers -> mid tiers -> damage tiers.
--
-- Every slider has min = 0 so the damage tiers (Too hungry / Too thirsty) can
-- be set to 0 and only deal damage when the bar is fully empty.

ix.config.Add("00. Hunger thirst system enabled", true,
	"Master switch. When OFF: no decay, no damage, no chat warnings, and the hunger/thirst HUD bars are hidden. Admins and spectators are always exempt.",
	function(oldValue, newValue)
		if (!CLIENT) then
			return
		end

		local hookName = newValue != false and "HungerThirstEnabled" or "HungerThirstDisabled"
		local ok, err = pcall(hook.Run, hookName)

		if (!ok) then
			ErrorNoHalt("[Hunger & Thirst] Config bar sync failed: " .. tostring(err) .. "\n")
		end
	end, {
	category = "Hunger And Thirst"
})

ix.config.Add("01. Hunger decay speed", HUNGER_DECAY_SPEED,
	"Seconds between each hunger tick. Each tick subtracts 'Hunger decay amount' from the player's hunger. A -2..+5 s random jitter is added per tick so players don't sync up. Lower = drains faster. Default 1000 s (~16.7 minutes per point); with default Max hunger 200 a full bar empties in roughly 55 hours.",
	nil, {
	data = {min = 0, max = 10000},
	category = "Hunger And Thirst"
})
ix.config.Add("02. Hunger decay amount", HUNGER_DECAY_AMOUNT,
	"Hunger points removed per tick. Tier messages now use range transitions (not strict equality), so values above 1 still trigger 'Hungry' / 'Very hungry' / 'Too hungry' chat exactly once on entry. Setting this to 0 freezes hunger entirely.",
	nil, {
	data = {min = 0, max = 1000},
	category = "Hunger And Thirst"
})

ix.config.Add("03. Thirst decay speed", THIRST_DECAY_SPEED,
	"Seconds between each thirst tick. Each tick subtracts 'Thirst decay amount' from the player's thirst. Same -2..+5 s jitter as hunger. Default 125 s (~2 min per point); with default Max thirst 200 a full bar empties in roughly 7 hours -- thirst is intentionally faster than hunger.",
	nil, {
	data = {min = 0, max = 10000},
	category = "Hunger And Thirst"
})
ix.config.Add("04. Thirst decay amount", THIRST_DECAY_AMOUNT,
	"Thirst points removed per tick. Same tier-range message logic as hunger, so values above 1 still fire the right chat messages. Setting this to 0 freezes thirst entirely.",
	nil, {
	data = {min = 0, max = 1000},
	category = "Hunger And Thirst"
})

ix.config.Add("05. Max hunger", MAX_HUNGER,
	"Maximum hunger a player can have. Also the value the bar is reset to on character load / respawn. The hunger HUD bar fills as current / max.",
	nil, {
	data = {min = 0, max = 1000},
	category = "Hunger And Thirst"
})
ix.config.Add("06. Max thirst", MAX_THIRST,
	"Maximum thirst a player can have. Also the value the bar is reset to on character load / respawn. The thirst HUD bar fills as current / max.",
	nil, {
	data = {min = 0, max = 1000},
	category = "Hunger And Thirst"
})

ix.config.Add("07. Hungry", HUNGRY,
	"Top of the 'Hungry' tier range. When hunger drops into the range (Very hungry, Hungry] -- i.e. above the Very hungry threshold but at or below this value -- the player sees 'You are getting hungry...' exactly once on entry. No damage. The message does NOT fire again until the player recovers above this threshold and re-enters the tier.",
	nil, {
	data = {min = 0, max = 1000},
	category = "Hunger And Thirst"
})
ix.config.Add("08. Thirsty", THIRSTY,
	"Top of the 'Thirsty' tier range. When thirst drops into the range (Very thirsty, Thirsty] the player sees 'You are getting thirsty...' once. No damage. Same recovery-then-re-enter rule as hunger.",
	nil, {
	data = {min = 0, max = 1000},
	category = "Hunger And Thirst"
})

ix.config.Add("09. Very hungry", VERY_HUNGRY,
	"Top of the 'Very hungry' tier range. When hunger drops into the range (Too hungry, Very hungry] the player sees 'You are getting very hungry...' once. Still no damage -- the next downward step is the damage tier. Should sit between 'Too hungry' and 'Hungry'.",
	nil, {
	data = {min = 0, max = 1000},
	category = "Hunger And Thirst"
})
ix.config.Add("10. Very thirsty", VERY_THIRSTY,
	"Top of the 'Very thirsty' tier range. When thirst drops into the range (Too thirsty, Very thirsty] the player sees 'You are getting very thirsty...' once. Should sit between 'Too thirsty' and 'Thirsty'.",
	nil, {
	data = {min = 0, max = 1000},
	category = "Hunger And Thirst"
})

ix.config.Add("11. Too hungry (damage threshold)", TOO_HUNGRY,
	"Hunger DAMAGE threshold. While hunger is AT OR BELOW this value the player loses 1 HP per hunger tick. The first tick that drops hunger into the [0, Too hungry] range also prints 'Your stomach hurts...' once. If HP drops under 2 the system finishes the player with a 20-damage DMG_CLUB hit (starvation kill). Set to 0 to make damage trigger only when the bar is fully empty.",
	nil, {
	data = {min = 0, max = 1000},
	category = "Hunger And Thirst"
})
ix.config.Add("12. Too thirsty (damage threshold)", TOO_THIRSTY,
	"Thirst DAMAGE threshold. While thirst is AT OR BELOW this value the player loses 1 HP per thirst tick. The first tick that drops thirst into the [0, Too thirsty] range also prints 'Your throat feels like sand...' once. If HP drops under 2 the system finishes the player with a 20-damage DMG_ENERGYBEAM hit (dehydration kill). Set to 0 to make damage trigger only when the bar is fully empty.",
	nil, {
	data = {min = 0, max = 1000},
	category = "Hunger And Thirst"
})

local player_meta = FindMetaTable("Player")

-- Factions that do not track hunger or thirst unless an admin toggles it on.
local function factionHasHungerThirstByDefault(character)
	if (!character or !character.GetFaction) then
		return true
	end

	if (FACTION_UNSORTED and character:GetFaction() == FACTION_UNSORTED) then
		return false
	end

	if (FACTION_GAMEMASTER and character:GetFaction() == FACTION_GAMEMASTER) then
		return false
	end

	return true
end

local function getCharacterHungerEnabled(character)
	if (!character) then
		return false
	end

	local stored = character:GetData("hungerEnabled")

	if (stored != nil) then
		return stored != false
	end

	return factionHasHungerThirstByDefault(character)
end

local function getCharacterThirstEnabled(character)
	if (!character) then
		return false
	end

	local stored = character:GetData("thirstEnabled")

	if (stored != nil) then
		return stored != false
	end

	return factionHasHungerThirstByDefault(character)
end

function player_meta:GetMaxHunger()
	return ix.config.Get("05. Max hunger", MAX_HUNGER)
end

function player_meta:GetMaxThirst()
	return ix.config.Get("06. Max thirst", MAX_THIRST)
end

function player_meta:IsHungerEnabled()
	local character = self:GetCharacter()

	return character and getCharacterHungerEnabled(character) or false
end

function player_meta:IsThirstEnabled()
	local character = self:GetCharacter()

	return character and getCharacterThirstEnabled(character) or false
end

if SERVER then
	util.AddNetworkString("update_hunger")

	-- Tier indices (higher = worse). Used for transition detection so messages
	-- fire exactly once when the player slips down into a worse tier, instead
	-- of relying on exact-equality with a single threshold value.
	local TIER_OK   = 0
	local TIER_MILD = 1
	local TIER_MID  = 2
	local TIER_BAD  = 3

	local HUNGER_MESSAGES = {
		[TIER_MILD] = "You are getting hungry...",
		[TIER_MID]  = "You are getting very hungry...",
		[TIER_BAD]  = "Your stomach hurts...",
	}

	local THIRST_MESSAGES = {
		[TIER_MILD] = "You are getting thirsty...",
		[TIER_MID]  = "You are getting very thirsty...",
		[TIER_BAD]  = "Your throat feels like sand...",
	}

	local function getTier(value, mildT, midT, badT)
		if value <= badT then return TIER_BAD end
		if value <= midT then return TIER_MID end
		if value <= mildT then return TIER_MILD end
		return TIER_OK
	end

	local function syncHungerThirstToClient(client)
		if (!IsValid(client) or client.hunger == nil or client.thirst == nil) then
			return
		end

		local character = client:GetCharacter()
		local hungerEnabled = character and getCharacterHungerEnabled(character) or false
		local thirstEnabled = character and getCharacterThirstEnabled(character) or false

		net.Start("update_hunger")
			net.WriteInt(client.hunger, 16)
			net.WriteInt(client.thirst, 16)
			net.WriteBool(hungerEnabled)
			net.WriteBool(thirstEnabled)
		net.Send(client)
	end

	function player_meta:AddHunger(amount)
		if self.hunger == nil then
			self:ResetHungerAndThirst()
		end

		self.hunger = math.Clamp(self.hunger - amount, 0, self:GetMaxHunger())
		syncHungerThirstToClient(self)
	end

	function player_meta:AddThirst(amount)
		if self.thirst == nil then
			self:ResetHungerAndThirst()
		end

		self.thirst = math.Clamp(self.thirst - amount, 0, self:GetMaxThirst())
		syncHungerThirstToClient(self)
	end

	function player_meta:ResetHungerAndThirst()
		self.hunger = self:GetMaxHunger()
		self.thirst = self:GetMaxThirst()
		self.hungerTier = TIER_OK
		self.thirstTier = TIER_OK
		syncHungerThirstToClient(self)
	end

	local function niceTime(seconds)
		local minutes = math.floor(seconds / 60)
		local hours = math.floor(minutes / 60)
		local days = math.floor(hours / 24)

		if days > 0 then
			return days .. " days, " .. hours % 24 .. " hours, " .. minutes % 60 .. " minutes, " .. seconds % 60 .. " seconds"
		elseif hours > 0 then
			return hours .. " hours, " .. minutes % 60 .. " minutes, " .. seconds % 60 .. " seconds"
		elseif minutes > 0 then
			return minutes .. " minutes, " .. seconds % 60 .. " seconds"
		else
			return seconds .. " seconds"
		end
	end

	-- lua_run SanityCheckHungerAndThirstSystem()
	function SanityCheckHungerAndThirstSystem()
		local hungerDecaySpeed = ix.config.Get("01. Hunger decay speed", HUNGER_DECAY_SPEED)
		local hungerDecayAmount = ix.config.Get("02. Hunger decay amount", HUNGER_DECAY_AMOUNT)
		local hungry = ix.config.Get("07. Hungry", HUNGRY)
		local veryHungry = ix.config.Get("09. Very hungry", VERY_HUNGRY)
		local tooHungry = ix.config.Get("11. Too hungry (damage threshold)", TOO_HUNGRY)
		local maxHunger = ix.config.Get("05. Max hunger", MAX_HUNGER)

		print("Time to be hungry: " .. niceTime(((maxHunger - hungry) / hungerDecayAmount) * hungerDecaySpeed) .. ".")
		print("Time to be very hungry: " .. niceTime(((maxHunger - veryHungry) / hungerDecayAmount) * hungerDecaySpeed) .. ".")
		print("Time to be too hungry: " ..  niceTime(((maxHunger - tooHungry) / hungerDecayAmount) * hungerDecaySpeed) .. ".")
		print("Time to lose all hunger: " .. niceTime((maxHunger / hungerDecayAmount) * hungerDecaySpeed) .. ".")

		local thirstDecaySpeed = ix.config.Get("03. Thirst decay speed", THIRST_DECAY_SPEED)
		local thirstDecayAmount = ix.config.Get("04. Thirst decay amount", THIRST_DECAY_AMOUNT)
		local maxThirst = ix.config.Get("06. Max thirst", MAX_THIRST)
		local thirsty = ix.config.Get("08. Thirsty", THIRSTY)
		local veryThirsty = ix.config.Get("10. Very thirsty", VERY_THIRSTY)
		local tooThirsty = ix.config.Get("12. Too thirsty (damage threshold)", TOO_THIRSTY)

		print("")
		print("Time to be thirsty: " .. niceTime(((maxThirst - thirsty) / thirstDecayAmount) * thirstDecaySpeed) .. ".")
		print("Time to be very thirsty: " .. niceTime(((maxThirst - veryThirsty) / thirstDecayAmount) * thirstDecaySpeed) .. ".")
		print("Time to be too thirsty: " .. niceTime(((maxThirst - tooThirsty) / thirstDecayAmount) * thirstDecaySpeed) .. ".")
		print("Time to lose all thirst: " .. niceTime((maxThirst / thirstDecayAmount) * thirstDecaySpeed) .. ".")
	end

	function HandleHungerAndThirst()
		if !ix.config.Get("00. Hunger thirst system enabled", true) then return end

		for k,v in pairs(player.GetAll()) do
			if v and IsValid(v) and v:Alive() and v:Team() != TEAM_SPECTATOR and v:Team() != FACTION_STAFF and v:Team() != FACTION_ADMIN then
				local character = v:GetCharacter()
				local hungerEnabled = character and getCharacterHungerEnabled(character)
				local thirstEnabled = character and getCharacterThirstEnabled(character)

				if (hungerEnabled or thirstEnabled) then
					if v.hunger == nil or v.thirst == nil then
						v:ResetHungerAndThirst()
						syncHungerThirstToClient(v)
					end

					if v.nextHungerCheck == nil then
						local hungerRate = (ix.haven and ix.haven.rpg and ix.haven.rpg.GetHungerDrainRateMult and ix.haven.rpg.GetHungerDrainRateMult(v)) or 1
						local thirstRate = (ix.haven and ix.haven.rpg and ix.haven.rpg.GetThirstDrainRateMult and ix.haven.rpg.GetThirstDrainRateMult(v)) or 1
						v.nextHungerCheck = CurTime() + (ix.config.Get("01. Hunger decay speed", HUNGER_DECAY_SPEED) / hungerRate) + math.random(-2, 5)
						v.nextHungerUpdate = CurTime() + 1
						v.nextThirstCheck = CurTime() + (ix.config.Get("03. Thirst decay speed", THIRST_DECAY_SPEED) / thirstRate) + math.random(-2, 5)
					end

					if hungerEnabled and v.nextHungerCheck < CurTime() then
					local hungerRate = (ix.haven and ix.haven.rpg and ix.haven.rpg.GetHungerDrainRateMult and ix.haven.rpg.GetHungerDrainRateMult(v)) or 1
					v.nextHungerCheck = CurTime() + (ix.config.Get("01. Hunger decay speed", HUNGER_DECAY_SPEED) / hungerRate) + math.random(-2, 5)

					local hungry     = ix.config.Get("07. Hungry", HUNGRY)
					local veryHungry = ix.config.Get("09. Very hungry", VERY_HUNGRY)
					local tooHungry  = ix.config.Get("11. Too hungry (damage threshold)", TOO_HUNGRY)

					if v.hunger <= tooHungry then
						v:SetHealth(v:Health() - 1)
					end

					local newTier  = getTier(v.hunger, hungry, veryHungry, tooHungry)
					local prevTier = v.hungerTier or TIER_OK

					if newTier > prevTier and HUNGER_MESSAGES[newTier] then
						v:PrintMessage(HUD_PRINTTALK, HUNGER_MESSAGES[newTier])
					end
					v.hungerTier = newTier

					-- kill when hp low
					if v:Health() < 2 then
						local fdmginfo = DamageInfo()
						fdmginfo:SetDamage(20)
						fdmginfo:SetAttacker(v)
						fdmginfo:SetDamageType(DMG_CLUB)
						v:TakeDamageInfo(fdmginfo)
					end

					v.hunger = v.hunger - ix.config.Get("02. Hunger decay amount", HUNGER_DECAY_AMOUNT)
					end

					if thirstEnabled and v.nextThirstCheck < CurTime() then
					local thirstRate = (ix.haven and ix.haven.rpg and ix.haven.rpg.GetThirstDrainRateMult and ix.haven.rpg.GetThirstDrainRateMult(v)) or 1
					v.nextThirstCheck = CurTime() + (ix.config.Get("03. Thirst decay speed", THIRST_DECAY_SPEED) / thirstRate) + math.random(-2, 5)

					local thirsty     = ix.config.Get("08. Thirsty", THIRSTY)
					local veryThirsty = ix.config.Get("10. Very thirsty", VERY_THIRSTY)
					local tooThirsty  = ix.config.Get("12. Too thirsty (damage threshold)", TOO_THIRSTY)

					if v.thirst <= tooThirsty then
						v:SetHealth(v:Health() - 1)
					end

					local newTier  = getTier(v.thirst, thirsty, veryThirsty, tooThirsty)
					local prevTier = v.thirstTier or TIER_OK

					if newTier > prevTier and THIRST_MESSAGES[newTier] then
						v:PrintMessage(HUD_PRINTTALK, THIRST_MESSAGES[newTier])
					end
					v.thirstTier = newTier

					if v:Health() < 2 then
						local fdmginfo = DamageInfo()
						if IsValid(v) and IsValid(fdmginfo) then
							fdmginfo:SetDamage(20)
							fdmginfo:SetAttacker(v)
							fdmginfo:SetDamageType(DMG_ENERGYBEAM)
							v:TakeDamageInfo(fdmginfo)
						end
					end

					v.thirst = v.thirst - ix.config.Get("04. Thirst decay amount", THIRST_DECAY_AMOUNT)
					end

					if v.nextHungerUpdate < CurTime() then
						syncHungerThirstToClient(v)
						v.nextHungerUpdate = CurTime() + 1
					end
				end
			end
		end
	end
	hook.Add("Tick", "HandleHungerAndThirst", HandleHungerAndThirst)

	function PLUGIN:PlayerLoadedCharacter(client, character, lastCharacter)
		if not ix.config.Get("00. Hunger thirst system enabled", true) then
			return
		end

		if not IsValid(client) then
			return
		end

		client:ResetHungerAndThirst()
		client.nextHungerCheck = nil
		client.nextThirstCheck = nil
		client.nextHungerUpdate = 0
		syncHungerThirstToClient(client)
	end

	function PLUGIN:SyncHungerThirstToClient(client)
		syncHungerThirstToClient(client)
	end
end

if CLIENT then
	our_hunger = MAX_HUNGER
	our_thirst = MAX_THIRST
	our_hungerEnabled = true
	our_thirstEnabled = true

	net.Receive("update_hunger", function(len)
		our_hunger = net.ReadInt(16)
		our_thirst = net.ReadInt(16)
		our_hungerEnabled = net.ReadBool()
		our_thirstEnabled = net.ReadBool()

		if (ix.haven and ix.haven.bars and ix.haven.bars.RefreshHudBars) then
			ix.haven.bars.RefreshHudBars(true)
		end
	end)

	local function hungerThirstBarsEnabled()
		return ix.config.Get("00. Hunger thirst system enabled", true) != false
	end

	local function hungerBarFraction()
		if (!hungerThirstBarsEnabled() or !our_hungerEnabled) then
			return false
		end

		local client = LocalPlayer()
		if (!IsValid(client)) then
			return false
		end

		local maxHunger = client:GetMaxHunger()
		if (maxHunger <= 0) then
			return false
		end

		return math.Clamp(our_hunger / maxHunger, 0, 1)
	end

	local function thirstBarFraction()
		if (!hungerThirstBarsEnabled() or !our_thirstEnabled) then
			return false
		end

		local client = LocalPlayer()
		if (!IsValid(client)) then
			return false
		end

		local maxThirst = client:GetMaxThirst()
		if (maxThirst <= 0) then
			return false
		end

		return math.Clamp(our_thirst / maxThirst, 0, 1)
	end

	local function registerHungerThirstBars()
		local HB = ix.haven and ix.haven.bars

		ix.bar.Add(hungerBarFraction, Color(59, 194, 25), HB and HB.SLOT_HUNGER or 4, "hunger")
		ix.bar.Add(thirstBarFraction, Color(24, 192, 214), HB and HB.SLOT_THIRST or 5, "thirst")
	end

	local function syncHavenHudBars()
		if (ix.haven and ix.haven.bars and ix.haven.bars.OnBarsContextReady) then
			ix.haven.bars.OnBarsContextReady()
		end
	end

	local function enableHungerThirstBars()
		registerHungerThirstBars()
		syncHavenHudBars()
	end

	local function disableHungerThirstBars()
		ix.bar.Remove("hunger")
		ix.bar.Remove("thirst")
		syncHavenHudBars()
	end

	local function syncBarsFromConfig()
		if (hungerThirstBarsEnabled()) then
			enableHungerThirstBars()
		else
			disableHungerThirstBars()
		end
	end

	local function recoverClientChat()
		if (!ix.chat or !ix.chat.classes) then
			return
		end

		-- A PLUGIN-hook error during InitializedConfig skips Helix's hook.Add listeners (ixChatTypes).
		if (!ix.chat.classes.ic and isfunction(hook.ixCall)) then
			hook.ixCall("InitializedConfig", gmod.GetGamemode())
		end

		local chatPlugin = ix.plugin.Get and ix.plugin.Get("chatbox")

		if (chatPlugin and isfunction(chatPlugin.CreateChat) and (!IsValid(ix.gui.chat) or !IsValid(ix.gui.chat.tabs))) then
			chatPlugin:CreateChat()
		end
	end

	-- Config callback uses `hook.Run`; these PLUGIN hooks are the handlers (same pattern as warmth).
	function PLUGIN:HungerThirstEnabled()
		enableHungerThirstBars()
	end

	function PLUGIN:HungerThirstDisabled()
		disableHungerThirstBars()
	end

	function PLUGIN:InitializedConfig()
		local ok, err = pcall(syncBarsFromConfig)

		if (!ok) then
			ErrorNoHalt("[Hunger & Thirst] Bar sync failed during InitializedConfig: " .. tostring(err) .. "\n")
		end

		timer.Simple(0, recoverClientChat)
	end

	-- Config may already be synced before `InitializedConfig` runs on first join.
	syncBarsFromConfig()
	timer.Simple(0, recoverClientChat)

	hook.Add("InitPostEntity", "KanadeHungerThirstChatRecover", function()
		timer.Simple(0.5, recoverClientChat)
	end)
end

ix.command.Add("CharToggleHunger", {
	description = "Toggle whether a character's hunger is tracked.",
	adminOnly = true,
	arguments = {ix.type.character},
	OnRun = function(self, client, character)
		if (!character) then
			return "@invalidArg", 1
		end

		local enabled = !getCharacterHungerEnabled(character)
		character:SetData("hungerEnabled", enabled)

		local target = character:GetPlayer()
		if (IsValid(target)) then
			target.nextHungerCheck = nil
			PLUGIN:SyncHungerThirstToClient(target)
			target:Notify("Your hunger has been " .. (enabled and "enabled" or "disabled") .. ".")
		end

		return enabled and "Hunger tracking enabled for " .. character:GetName() .. "." or "Hunger tracking disabled for " .. character:GetName() .. "."
	end
})

ix.command.Add("CharToggleThirst", {
	description = "Toggle whether a character's thirst is tracked.",
	adminOnly = true,
	arguments = {ix.type.character},
	OnRun = function(self, client, character)
		if (!character) then
			return "@invalidArg", 1
		end

		local enabled = !getCharacterThirstEnabled(character)
		character:SetData("thirstEnabled", enabled)

		local target = character:GetPlayer()
		if (IsValid(target)) then
			target.nextThirstCheck = nil
			PLUGIN:SyncHungerThirstToClient(target)
			target:Notify("Your thirst has been " .. (enabled and "enabled" or "disabled") .. ".")
		end

		return enabled and "Thirst tracking enabled for " .. character:GetName() .. "." or "Thirst tracking disabled for " .. character:GetName() .. "."
	end
})


--[[
/*
Defaults (matched to admin-set screenshot, hunger decay speed dialed down from 10000 to 1000):

local HUNGER_DECAY_SPEED = 1000
local HUNGER_DECAY_AMOUNT = 1
local MAX_HUNGER = 200
local HUNGRY = 100
local VERY_HUNGRY = 50
local TOO_HUNGRY = 1

local THIRST_DECAY_SPEED = 125
local THIRST_DECAY_AMOUNT = 1
local MAX_THIRST = 200
local THIRSTY = 100
local VERY_THIRSTY = 50
local TOO_THIRSTY = 1

great foods:
ration_k4 1200kj 70
chicken_wrap 70
sandwich 65
ration_f99 900kj 65
ration_c 800kj 60
tritip_cooked 70
steak_cooked (normal sized steak) 60

good foods:
chicken_leg_cooked 40
ration_s 400kj 40
bread 40
cheese 40
fish_steak 35
melon 30
bacon_cooked 25
toast 25

melon_slice 15
corn 15
bellpepper 15
orange 15

tomato 10
bread_slice 10
cheese_slice 10

meh foods:
lettuce 5

raw foods (bad):
steak_raw 25
meat_raw 90
bacon_raw 13
fish_bass_raw 30
*/
]]
