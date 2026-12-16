
ix.currency.symbol = ""
ix.currency.singular = "rationmark"
ix.currency.plural = "rationmarks"
ix.currency.maxDrop = 1000
ix.currency.minAmount = 0.01
ix.currency.unitsPerMark = 100
ix.currency.model = "models/eternalis/currency/banknote_1.mdl"
ix.currency.coinModel = "models/eternalis/currency/coin_025.mdl"

function ix.currency.ToUnits(amount)
	return math.Round(amount * ix.currency.unitsPerMark)
end

function ix.currency.FromUnits(units)
	return units / ix.currency.unitsPerMark
end

function ix.currency.ToQuarters(amount)
	return math.Round(amount * 4)
end

function ix.currency.FromQuarters(quarters)
	return quarters / 4
end

function ix.currency.IsValidAmount(amount)
	if (!isnumber(amount)) then
		return false
	end

	local units = amount * ix.currency.unitsPerMark

	return math.abs(units - math.Round(units)) < 0.001
end

ix.currency.DENOMINATIONS = {
	[0.01] = {
		title = "Pointmark",
		desc = "Eusan pointmark. Worth little on its own, but it adds up.",
	},
	[0.05] = {
		title = "Half-Tenthmark",
		desc = "A half-tenthmark piece. Small change for a vending machine or a guilt purchase.",
	},
	[0.1] = {
		title = "Tenthmark",
		desc = "Standard tenthmark coin. Enough for a cheap ration-bar snack, maybe.",
	},
	[0.25] = {
		title = "Quartermark",
		desc = "Standard Eusan Nation quartermark. Handy.",
	},
	[0.5] = {
		title = "Halfmark",
		desc = "National halfmark. Might get you a decent dinner.",
	},
}

function ix.currency.Get(amount)
	amount = ix.currency.NormalizeAmount(amount)

	local denomination = ix.currency.DENOMINATIONS[amount]

	if (denomination) then
		return denomination.title
	elseif (amount == 1) then
		return "1 " .. ix.currency.singular
	else
		return ix.currency.Format(amount) .. " " .. ix.currency.plural
	end
end

function ix.currency.GetTitle(amount)
	amount = ix.currency.NormalizeAmount(amount)

	local denomination = ix.currency.DENOMINATIONS[amount]

	if (denomination) then
		return denomination.title
	elseif (amount == 1) then
		return "1 Rationmark"
	else
		return ix.currency.Format(amount) .. " Rationmarks"
	end
end

ix.currency.descriptions = {
	bills = {
		[0.01] = ix.currency.DENOMINATIONS[0.01].desc,
		[0.05] = ix.currency.DENOMINATIONS[0.05].desc,
		[0.1] = ix.currency.DENOMINATIONS[0.1].desc,
		[0.25] = ix.currency.DENOMINATIONS[0.25].desc,
		[0.5] = ix.currency.DENOMINATIONS[0.5].desc,
		[1] = "Standardized Eusan rationmark. Just big enough to be valuable, just small enough to be versatile.",
		[2] = "Two rationmark note. Helps keep your pocketbook compressed, that's for sure.",
		[5] = "Five rationmark note. Hefty for a worker to carry around.",
		[10] = "Standard ten rationmark note.",
		[20] = "A hefty twenty mark bill; don't tell your debtors.",
		[50] = "Fifty mark bill, practically a paper paycheck to some people.",
		[100] = "A one hundred mark bill. It's the biggest and the most glamorous to look at, that's for sure.",
	},
}

ix.currency.BUNDLE_TIERS = {
	{
		min = 0.01,
		max = 5,
		mdl = "models/eternalis/currency/banknote_1_cluster_10.mdl",
		desc = "Compact band of low denomination rationmarks.",
	},
	{
		min = 6,
		max = 15,
		mdl = "models/eternalis/currency/banknote_2_cluster_10.mdl",
		desc = "Band of rationmarks.",
	},
	{
		min = 16,
		max = 40,
		mdl = "models/eternalis/currency/banknote_5_cluster_10.mdl",
		desc = "Decently sized band of rationmarks.",
	},
	{
		min = 41,
		max = 100,
		mdl = "models/eternalis/currency/banknote_10_cluster_10.mdl",
		desc = "Hefty band of rationmarks.",
	},
	{
		min = 101,
		max = 250,
		mdl = "models/eternalis/currency/banknote_20_cluster_10.mdl",
		desc = "Stack of premium rationmarks. Valuable.",
	},
	{
		min = 251,
		max = 600,
		mdl = "models/eternalis/currency/banknote_50_cluster_10.mdl",
		desc = "Thick bundle of high denomination rationmarks. A small fortune.",
	},
	{
		min = 601,
		max = 1000,
		mdl = "models/eternalis/currency/banknote_100_cluster_10.mdl",
		desc = "A brick of rationmarks so big, most folks have only ever seen something like it in movies or a monstrous paycheck.",
	},
}

function ix.currency.GetBundleTier(amount, model)
	amount = ix.currency.NormalizeAmount(amount)

	if (model) then
		for _, tier in ipairs(ix.currency.BUNDLE_TIERS) do
			if (model == tier.mdl or model:find(tier.mdl, 1, true)) then
				return tier
			end
		end
	end

	for _, tier in ipairs(ix.currency.BUNDLE_TIERS) do
		if (amount >= tier.min and amount <= tier.max) then
			return tier
		end
	end
end

function ix.currency.GetDescription(amount, model)
	amount = ix.currency.NormalizeAmount(amount)

	if (model and model:find("_cluster_", 1, true)) then
		local tier = ix.currency.GetBundleTier(amount, model)

		if (tier) then
			return tier.desc
		end

		return
	end

	for _, bill in ipairs(ix.currency.RATIONMARK_BILLS or {}) do
		if (ix.currency.ToUnits(bill.value) == ix.currency.ToUnits(amount)) then
			return ix.currency.descriptions.bills[bill.value]
		end
	end

	return ix.currency.descriptions.bills[amount]
end

ix.config.SetDefault("scoreboardRecognition", true)
ix.config.SetDefault("maxAttributes", 60)

ix.config.Add("rationTokens", 20, "The amount of rationmarks that a person will get from a ration", nil, {
	data = {min = 0, max = 1000},
	category = "economy"
})

ix.config.Add("rationInterval", 300, "How long a person needs to wait in seconds to get their next ration", nil, {
	data = {min = 0, max = 86400},
	category = "economy"
})

ix.config.Add("weaponProficiencyRecoil", true, "If to enable calculating weapon recoil based on weapon proficiency", nil, {
	category = "Weapons"
})

ix.config.Add("weaponProficiencySpread", true, "If to enable calculating weapon spread based on weapon proficiency", nil, {
	category = "Weapons"
})

ix.config.Add("weaponProficiencyAnimations", true, "If to enable slowing down of weapon handling animations for lower weapon proficiency", nil, {
	category = "Weapons"
})

ix.config.Add("facilityShortName", "S23", "Facility short name, used in naming replikas, changing this with characters already existing may break things.", nil, {
	category = "Other"
})

ix.config.Add("characterTooltipDescriptionMax", 512, "Maximum UTF-8 characters shown for another player character description in the look-at tooltip.", nil, {
	data = {min = 1, max = 2048},
	category = "characters"
})

/* Currently unused
SIGNALIS_MODEL_HEIGHT_FIXES = {
	["models/citric/signalis_stcr/stcr_pm.mdl"] = -20,
	["models/voxaid/signalis_mynah/mynah_pm.mdl"] = -30,
	["models/voxaid/signalis_star/star_pm.mdl"] = -15,
	["models/citric/signalis_fklr/falke_pm.mdl"] = -20,
}
*/

SIGNALIS_HEADSHOT_SOUNDS = {
	"eternalis/player/headshot/headshot_01.wav",
	"eternalis/player/headshot/headshot_02.wav",
	"eternalis/player/headshot/headshot_03.wav",
	"eternalis/player/headshot/headshot_04.wav",
	"eternalis/player/headshot/headshot_05.wav",
}

SIGNALIS_MALE_DEATH_SOUNDS = {
    {
        snd = "eternalis/player/death/death_gestalt_m_1.wav",
        volume = 1,
        sndLevel = 75,
        pitch = 100
    },
    {
        snd = "eternalis/player/death/death_gestalt_m_2.wav",
        volume = 1,
        sndLevel = 75,
        pitch = 100
    }
}

SIGNALIS_FEMALE_DEATH_SOUNDS = {
    {
        snd = "eternalis/player/death/death_gestalt_f_1.wav",
        volume = 1,
        sndLevel = 75,
        pitch = 100
    },
    {
        snd = "eternalis/player/death/death_gestalt_f_2.wav",
        volume = 1,
        sndLevel = 75,
        pitch = 100
    }
}

SIGNALIS_FEMALE_BREATHING_SOUNDS = {
    snd = "eternalis/player/breathing/breathing_female.wav",
    volume = 1,
    sndLevel = 65,
    pitch = 105,
    minPitch = 90,
    maxPitch = 110
}
