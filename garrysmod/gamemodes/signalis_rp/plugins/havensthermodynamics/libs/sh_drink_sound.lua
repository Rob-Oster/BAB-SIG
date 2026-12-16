--[[
  Drink sound resolution: substance < container < water-source station (sip only).
  Defaults: 65% volume, 200 unit audibility radius (mapped to Source sound level).
]]

ix.thermo = ix.thermo or {}

ix.thermo.DEFAULT_CONSUME_SOUND_VOLUME = 65
ix.thermo.DEFAULT_CONSUME_SOUND_RADIUS = 200
ix.thermo.DEFAULT_CONSUME_SOUND = "npc/barnacle/barnacle_gulp2.wav"
ix.thermo.DEFAULT_WATER_SOURCE_CONSUME_SOUND = "uh/eat/slurp.wav"

local function trimString(v)
	if not isstring(v) then
		return nil
	end

	v = string.Trim(v)

	if v == "" then
		return nil
	end

	return v
end

local function normalizeVolumePercent(v)
	if v == nil then
		return ix.thermo.DEFAULT_CONSUME_SOUND_VOLUME
	end

	v = tonumber(v)

	if not v then
		return ix.thermo.DEFAULT_CONSUME_SOUND_VOLUME
	end

	-- Allow 0.65 style fractions as well as 65 percent.
	if v > 0 and v <= 1 then
		v = v * 100
	end

	return math.Clamp(v, 0, 100)
end

local function normalizeRadiusUnits(r)
	if r == nil then
		return ix.thermo.DEFAULT_CONSUME_SOUND_RADIUS
	end

	r = tonumber(r)

	if not r or r <= 0 then
		return ix.thermo.DEFAULT_CONSUME_SOUND_RADIUS
	end

	return r
end

--- Map audible radius (Hammer units) to a Source sound level for Entity:EmitSound.
function ix.thermo.DrinkSoundRadiusToLevel(radius)
	radius = normalizeRadiusUnits(radius)

	return math.Clamp(math.floor(48 + 12 * math.log10(radius)), 60, 100)
end

local function resolveDrinkSoundPath(item, substance, waterSource, fallback)
	if item then
		local snd = trimString(item.thermoDrinkSound)
		if snd then return snd end
	end

	if waterSource then
		local snd = trimString(waterSource.drinkSound)
		if snd then return snd end
	end

	if substance then
		local snd = trimString(substance.drinkSound)
		if snd then return snd end
	end

	return trimString(fallback) or ix.thermo.DEFAULT_CONSUME_SOUND
end

local function resolveDrinkVolumePath(item, substance, waterSource)
	if item and item.thermoDrinkSoundVolume ~= nil then
		return normalizeVolumePercent(item.thermoDrinkSoundVolume)
	end

	if waterSource and waterSource.drinkSoundVolume ~= nil then
		return normalizeVolumePercent(waterSource.drinkSoundVolume)
	end

	if substance and substance.drinkSoundVolume ~= nil then
		return normalizeVolumePercent(substance.drinkSoundVolume)
	end

	return ix.thermo.DEFAULT_CONSUME_SOUND_VOLUME
end

local function resolveDrinkRadiusPath(item, substance, waterSource)
	if item and item.thermoDrinkSoundRadius ~= nil then
		return normalizeRadiusUnits(item.thermoDrinkSoundRadius)
	end

	if waterSource and waterSource.drinkSoundRadius ~= nil then
		return normalizeRadiusUnits(waterSource.drinkSoundRadius)
	end

	if substance and substance.drinkSoundRadius ~= nil then
		return normalizeRadiusUnits(substance.drinkSoundRadius)
	end

	return ix.thermo.DEFAULT_CONSUME_SOUND_RADIUS
end

--- @param opts table|nil item, substance, waterSource (station meta), fallbackSound
--- @return table sound, volumePercent, radius, volumeEmit, soundLevel
function ix.thermo.ResolveDrinkSound(opts)
	opts = opts or {}

	local item = opts.item
	local substance = opts.substance
	local waterSource = opts.waterSource

	local sound = resolveDrinkSoundPath(item, substance, waterSource, opts.fallbackSound)
	local volumePercent = resolveDrinkVolumePath(item, substance, waterSource)
	local radius = resolveDrinkRadiusPath(item, substance, waterSource)

	return {
		sound = sound,
		volumePercent = volumePercent,
		radius = radius,
		volumeEmit = volumePercent / 100,
		soundLevel = ix.thermo.DrinkSoundRadiusToLevel(radius),
	}
end

function ix.thermo.EmitDrinkSound(ent, opts)
	if not IsValid(ent) then
		return
	end

	local params = ix.thermo.ResolveDrinkSound(opts)

	if not params.sound then
		return
	end

	ent:EmitSound(params.sound, params.soundLevel, 100, params.volumeEmit, CHAN_BODY)
end
