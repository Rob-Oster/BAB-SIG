ix.handbook.Register({
	id = "pc_c8_afflictions",
	category = "player_core",
	categoryName = "Player Core",
	categorySort = 20,
	sort = 8013,
	title = "Player Core, Chapter 8: Afflictions",
	icon = "models/catps_office/cat203.mdl",
	keywords = "Afflictions Playing The Game player core aonsrd sf2e afflictions",
	sourceUrl = "https://2e.aonsrd.com/rules/437-afflictions",
	lazyBody = true,
	body = [=[
{{h1}}Afflictions

{{source}}Player Core pg. 422

{{p}}Diseases and poisons are types of afflictions, as are curses and radiation. An affliction can infect a creature for a long time, progressing through different and often increasingly debilitating stages.

{{h2}}Format

{{source}}Player Core pg. 422

{{p}}Whether appearing in a spell, as an item, or within a creature's stat block, afflictions appear in the following format.

{{box:Affliction Example}}
To see how a disease works, let's look at severe radiation sickness. **Severe Radiation Sickness** (disease) Exposure to severe radiation causes fatigue and nausea. You can't reduce your sickened condition while affected by severe radiation sickness; **Saving Throw** DC 22 Fortitude; **Onset** 4 hours; **Stage 1** 2d6 poison damage and sickened 1 (1 hour); **Stage 2** 2d6 poison damage and sickened 2 (1 hour); **Stage 3** 2d8 poison damage and sickened 3 (1 hour) If something like a leaky reactor exposed you to severe radiation sickness, you would attempt an initial Fortitude save against the listed DC of 22. If you fail, you advance to stage 1. Because of the onset time, nothing happens for 4 hours, but once this time passes, you take 2d6 poison damage and become sickened 1. As noted, you're unable to reduce the sickened condition. The interval of stage 1 is 1 hour (as shown in parentheses), so you attempt a new save after 1 hour passes. If you succeed, you reduce the stage by 1, recovering from the disease. If you fail again, the stage increases by 1 to stage 2, and you take 2d6 poison damage and become sickened 2. If your initial save against the radiation sickness was a critical failure, after the onset time, you would advance directly to stage 2. After the 4-hour onset time, you would take 2d6 poison damage and become sickened 2. Succeeding at your second save would reduce the stage by 1 to stage 1, and you'd take another 2d6 poison damage. Failing the second save would increase by 1 again to stage 3. If you reach stage 3 of the disease, either by failing while at stage 2 or critically failing while at stage 1, you'd take 2d8 poison damage and be sickened 3. If you failed or critically failed your saving throw while at stage 3, you would repeat the effects of stage 3. Since the disease has no maximum duration, you probably should seek magical or medical aid to help you recover—and find a way to fix that reactor!
{{/box}}

{{h3}}Name and Traits

{{source}}Player Core pg. 422

{{p}}The affliction's name is given first, followed by its traits in parentheses—including the trait for the type of affliction (curse, disease, poison, and so forth). If the affliction needs to have a level specified, it follows the parentheses, followed by any unusual details, such as restrictions on removing the conditions imposed by an affliction. If no level is listed, the affliction matches the level of the creature, hazard, or item causing the affliction.

{{h3}}Saving Throw

{{source}}Player Core pg. 422

{{p}}When you're first exposed to the affliction, you must attempt a saving throw against it. This first attempt to stave off the affliction is called the initial save. An affliction usually requires a Fortitude save, but the exact save and its DC are listed after the name and type of affliction. Spells that can cause an affliction typically use the caster's spell DC.

{{p}}On a successful initial saving throw, you're unaffected by that exposure to the affliction. You don't need to attempt further saving throws against it unless you're exposed to the affliction again.

{{p}}If you fail the initial saving throw, you advance to stage 1 of the affliction and are subjected to the listed effect. On a critical failure, after its onset period (if applicable), you advance to stage 2 of the affliction and are subjected to that effect instead.

{{h3}}Onset

{{source}}Player Core pg. 422

{{p}}Some afflictions have onset times. For these afflictions, once you fail your initial save, you don't gain the effects for the first stage of the affliction until the onset time has elapsed. If this entry is absent, you gain the effects for the first stage (or the second stage on a critical failure) immediately upon failing the initial saving throw.

{{h3}}Maximum Duration

{{source}}Player Core pg. 422

{{p}}If an affliction lasts only a limited amount of time, it lists a maximum duration. Once this duration passes, the affliction ends. Otherwise, it lasts until you succeed at enough saves to recover, as described in Stages below.

{{h3}}Stages

{{source}}Player Core pg. 422

{{p}}An affliction typically has multiple stages, each of which lists an effect followed by an interval in parentheses. When you reach a given stage of an affliction, you're subjected to the effects listed for that stage.

{{p}}At the end of a stage's listed interval, you must attempt a new saving throw. On a success, you reduce the stage by 1; on a critical success, you reduce the stage by 2. You're then subjected to the effects of the new stage. If the affliction's stage is ever reduced below stage 1, the affliction ends and you don't need to attempt further saves unless you're exposed to the affliction again.

{{p}}On a failure, the stage increases by 1; on a critical failure, the stage increases by 2. You're then subjected to the effects listed for the new stage. If a failure or critical failure would increase the stage beyond the highest listed stage, the affliction instead repeats the effects of the highest stage.

{{h2}}Damage and Conditions

{{source}}Player Core pg. 422

{{p}}Any damage listed for a stage happens immediately when you reach that stage. Conditions affect you when you reach the stage and last for their normal duration. For instance, if you were drained for an affliction with a maximum duration of 5 minutes, you remain drained after the affliction ends, as normal for the drained condition. A condition that automatically changes its value or ends under certain circumstances, like frightened, still does so. Any condition that doesn't have a default duration, such as clumsy or paralyzed, lasts as long as you're at that stage unless noted otherwise, as do any penalties or any other effect of the stage that doesn't list a duration.

{{h2}}Multiple Exposures

{{source}}Player Core pg. 422

{{p}}Multiple exposures to the same curse or disease currently affecting you have no effect. For a poison, however, failing the initial saving throw against a new exposure increases the stage by 1 (or by 2 if you critically fail) without affecting the maximum duration. This is true even if you're within the poison's onset period, though it doesn't change the onset length. If the poison doesn't have an onset time or it's already elapsed, you're immediately subject to the effects of the new stage.

{{h2}}Virulent Afflictions

{{source}}Player Core pg. 422

{{p}}Afflictions with the virulent trait are harder to remove. You must succeed at two consecutive saves to reduce a virulent affliction's stage by 1. A critical success reduces a virulent affliction's stage by only 1 instead of by 2.

{{h2}}Removing Afflictions

{{source}}Player Core pg. 423

{{p}}Apart from waiting them out, afflictions can be removed through certain uses of the skills and spells. The Treat Disease and Treat Poison uses of Medicine are commonly used to treat those afflictions.

{{p}}The *cleanse affliction* spell is also available to most spellcasters. Spells that counteract conditions at the source, such as *sound body*, can also be effective against diseases and poisons that cause those conditions.

{{p}}Curses are trickier, requiring solutions that specifically mention them, such as a 4th-rank *cleanse affliction* or the Break Curse skill feat.

{{h2}}Counteracting

{{source}}Player Core pg. 423

{{p}}Some effects try to counteract spells, afflictions, conditions, or other effects. Counteract checks compare the power of two forces and determine which defeats the other. Successfully counteracting an effect disrupts it, preventing it from having any effect, unless noted otherwise.

{{p}}When attempting a counteract check, add the relevant skill modifier or other appropriate modifier to your check against the target's DC. If you're counteracting an affliction, the DC is in the affliction's stat block. If it's a spell, use the caster's DC. The GM can also calculate a DC based on the target effect's level. For spells, the counteract check modifier is your spellcasting attribute modifier plus your spellcasting proficiency bonus, plus any bonuses and penalties that specifically apply to counteract checks.

{{p}}What you can counteract depends on the check result and the target's counteract rank. If an effect is a spell, its rank is the counteract rank. Otherwise, halve its level and round up to determine its counteract rank (minimum counteract rank 0). If an effect's level is unclear and it came from a creature, halve and round up the creature's level. Critical SuccessCounteract the target if its counteract rank is no more than 3 higher than your effect's counteract rank.

{{p}}SuccessCounteract the target if its counteract rank is no more than 1 higher than your effect's counteract rank.

{{p}}FailureCounteract the target if its counteract rank is lower than your effect's counteract rank.

{{p}}Critical FailureYou fail to counteract the target.

{{p}}Counteract RankFailureSuccessCritical Success0—1 (1 to 2)3 (5 to 6)10 (–1 to 0)2 (3 to 4)4 (7 to 8)21 (1 to 2)3 (5 to 6)5 (9 to 10)32 (3 to 4)4 (7 to 8)6 (11 to 12)43 (5 to 6)5 (9 to 10)7 (13 to 14)54 (7 to 8)6 (11 to 12)8 (15 to 16)65 (9 to 10)7 (13 to 14)9 (17 to 18)76 (11 to 12)8 (15 to 16)10 (19 to 20)87 (13 to 14)9 (17 to 18)11 (21 to 22)98 (15 to 16)10 (19 to 20)12 (23 to 24)109 (17 to 18)11 (21 to 22)13 (25 to 26)

{{credit}}Source: https://2e.aonsrd.com/rules/437-afflictions
Text from Archives of Nethys (Starfinder 2e). Starfinder © Paizo Inc. Presented for player reference with credit; prefer the linked page for the canonical layout.
]=],
})
