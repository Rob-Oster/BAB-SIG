ix.handbook.Register({
	id = "pc_c8_checks",
	category = "player_core",
	categoryName = "Player Core",
	categorySort = 20,
	sort = 8004,
	title = "Player Core, Chapter 8: Checks",
	icon = "models/catps_office/cat203.mdl",
	keywords = "Checks Playing The Game player core aonsrd sf2e checks",
	sourceUrl = "https://2e.aonsrd.com/rules/326-checks",
	lazyBody = true,
	body = [=[
{{h1}}Checks

{{source}}Player Core pg. 392

{{p}}When success isn't certain—whether you're firing a laser pistol at a sentry robot, attempting to balance on a moving conveyor belt, or straining to remember the name of the ambassador's pet squox at a soiree—you attempt a check.

{{p}}All types of checks, from skill checks to attack rolls to saving throws, follow these basic steps. • **Roll a d20** and identify the modifiers, bonuses, and penalties that apply.

{{p}}• **Calculate the result.**

{{p}}• **Compare to the DC.**

{{p}}• Determine the **degree of success** and the effect.

{{p}}Checks and Difficulty Classes (DCs) both come in many forms. When you fire your laser pistol at that sentry robot, you make an attack roll against its Armor Class, which is the DC to hit another creature. As you try to balance on that conveyor belt, you attempt an Acrobatics skill check with a DC based on the terrain you're traversing. When calling to mind the name of the ambassador's pet squox, you attempt a check to Recall Knowledge. You might use either the Society skill or a Lore skill you have that's relevant to the task, and the DC depends on how common the knowledge of the pet's name might be, or possibly how many drinks your character had when the ambassador showed them the pet's infosphere page the night before.

{{p}}No matter the details, for any check you must roll the d20 and achieve a result equal to or greater than the DC to succeed. Each of these steps is explained below.

{{box:Flat Checks}}
When the likelihood something will happen or fail to happen is based purely on chance, you'll attempt a flat check. A flat check never includes any modifiers, bonuses, or penalties—you just roll a d20 and compare the result on the die to the DC. Only abilities that specifically apply to flat checks can change the checks' DCs; most such effects affect only certain types of flat checks. If more than one flat check would ever cause or prevent the same thing, just roll once and use the highest DC. In the rare circumstance that a flat check has a DC of 1 or lower, skip rolling; you automatically succeed. Conversely, if one ever has a DC of 21 or higher, you automatically fail.
{{/box}}

{{box:Secret Checks}}
Sometimes you as the player shouldn't know the exact result and effect of a check. In these situations, the rules (or the GM) will call for a secret check. The secret trait appears on anything that uses secret checks. This type of check uses the same formulas you normally would use for that check, but is rolled by the GM, who doesn't reveal the result. Instead, the GM simply describes the information or effects determined by the check's result. If you don't know a secret check is happening (for instance, if the GM rolls a secret Fortitude save against a poison that you failed to notice), you can't use any fortune or misfortune abilities (see the sidebar here) on that check, but if a fortune or misfortune effect would apply automatically, the GM applies it to the secret check. If you know that the GM is attempting a secret check—as often happens with Recall Knowledge or Seek—you can usually activate fortune or misfortune abilities for that check. Just tell the GM, and they'll apply the ability to the check. The GM can choose to make any check secret, even if it's not usually rolled secretly. Conversely, the GM can let you roll any check yourself, even if that check would usually be secret. Some groups find it simpler to have players roll all secret checks and just try to avoid acting on any out-of-character knowledge, while others enjoy the mystery.
{{/box}}

{{h2}}Step 1: Roll D20

{{source}}Player Core pg. 392

{{p}}Start by rolling your d20. You'll then identify all the relevant modifiers, bonuses, and penalties that apply. A **modifier** can be either positive or negative, but a **bonus** is always positive, and a **penalty** is always negative. The sum of all the modifiers, bonuses, and penalties you apply to the d20 roll is called your total modifier for that statistic.

{{box:Fortune and Misfortune}}
Fortune and misfortune effects can alter how you roll your dice. These abilities might allow you to reroll a failed roll, force you to reroll a successful roll, allow you to roll twice and use the higher result, or force you to roll twice and use the lower result. You can never have more than one fortune effect or misfortune effect come into play on a single roll. For instance, if an effect lets you roll twice and use the higher roll, you can't then use Meyel's Chosen (a fortune effect) to reroll if you fail. If multiple fortune effects would apply, you have to pick which to use. If two misfortune effects apply, the GM decides which is worse and applies it. If both a fortune effect and a misfortune effect would apply to the same roll, the two cancel each other out, and you roll normally.
{{/box}}

{{h3}}Attribute Modifier

{{source}}Player Core pg. 392

{{p}}Nearly all checks allow you to add an **attribute modifier** to the roll. Attribute modifiers represent your raw capability and are described in the sidebar here. Exactly which attribute modifier you use is determined by what you're trying to accomplish. Usually, firing a gun applies your Dexterity modifier, whereas remembering the name of the ambassador's pet uses your Intelligence modifier.

{{h3}}Bonuses

{{source}}Player Core pg. 392

{{p}}When attempting a check that involves something you have some training in, you also add your **proficiency bonus**. This bonus depends on your proficiency rank: untrained, trained, expert, master, or legendary. If you're untrained, your bonus is +0—you must rely on raw talent and any situational bonuses. Otherwise, the bonus equals your character's level plus a certain amount depending on your rank. If your proficiency rank is trained, this bonus is equal to your level + 2, and higher proficiency ranks further increase the amount you add to your level.

{{p}}Proficiency RankProficiency BonusUntrained0TrainedYour level + 2ExpertYour level + 4MasterYour level + 6LegendaryYour level + 8

{{h3}}Penalties

{{source}}Player Core pg. 392

{{p}}Penalties work very much like bonuses. You can have **circumstance penalties**, **status penalties**, and sometimes even **item penalties**. Like bonuses of the same type, you take only the worst all of various penalties of a given type. However, you can apply both a bonus and a penalty of the same type on a single roll. For example, if you had a +1 status bonus from an *akashic download* spell but a –2 status penalty from the sickened condition, you'd apply them both to your roll—so *akashic download* still helps even though you're feeling unwell.

{{p}}Unlike bonuses, penalties can also be **untyped**, in which case they won't be classified as “circumstance,” “item,” or “status.” Unlike other penalties, you always add all your untyped penalties together rather than simply taking the worst one. For instance, when you use attack actions, you incur a multiple attack penalty on each attack you make on your turn after the first attack of the turn, and when you attack a target that's beyond your weapon's normal range increment, you incur a range penalty on the attack. Because these are both untyped penalties, if you make multiple attacks at a faraway target, you'd apply both the multiple attack penalty and the range penalty to your roll.

{{p}}Once you've identified all your various modifiers, bonuses, and penalties, you move on to the next step.

{{box:Writing Down Statistics}}
When creating your character and adventuring you'll record the total modifier for various important checks on your character sheet. Since many bonuses and penalties are due to the immediate circumstances, spells, and other temporary magical effects, you typically won't apply them to your notations. For example, the number you write down for your **attack modifier** with your doshko would likely be your Strength modifier + your proficiency bonus with martial weapons. Your **spell attack modifier** is typically just your spellcasting attribute modifier + your proficiency bonus, and your **spell DC** is usually the same number + 10. Item bonuses and penalties are often more persistent, so you'll often want to record them ahead of time. For instance, if you upgraded to a tactical doshko, you'll want to add the +1 item bonus into your attack modifier with the doshko since you'll include that bonus every time you attack with that weapon.
{{/box}}

{{h2}}Step 2: Calculate Result

{{source}}Player Core pg. 393

{{p}}This step is simple. Add up all the various modifiers, bonuses, and penalties you identified in Step 1—this is your total modifier. Next add that to the number that came up on your d20 roll. This total is your check result.

{{h2}}Step 3: Compare to DC

{{source}}Player Core pg. 393

{{p}}Whenever you attempt a check, you compare your result against the **Difficulty Class (DC)** of the check. Your check succeeds if it's equal to or greater than the DC. If you roll anything less than the DC, you fail.

{{p}}Sometimes you'll know the DC and make the comparison yourself. Other times, you might not know the DC right away. Unlocking a looted comm unit would require a Computers check, but it doesn't have a specified DC—so how will you know if you succeed or fail? You call out your result to the GM and they'll let you know if it's a success, failure, or otherwise. While you might learn the exact DC through trial and error, DCs sometimes change, so asking the GM whether a check is successful is best.

{{h3}}Getting a DC From a Modifier

{{source}}Player Core pg. 393

{{p}}When someone attempts a check against you, you might need to defend with one of your statistics that's normally a modifier, such as your “Reflex DC.” Rather than rolling a check of your own, you need to generate a fixed DC based on your modifier. Your DC for a given statistic is 10 + the total modifier for that statistic. So if you have a +4 Reflex save, your Reflex DC is 14.

{{h2}}Step 4: Degrees of Success

{{source}}Player Core pg. 393

{{p}}Many times, it's important to determine not only if you succeed or fail, but also how spectacularly you succeed or fail. Exceptional results—either good or bad—can cause you to critically succeed or critically fail at a check.

{{p}}You **critically succeed** when the check's result meets or exceeds the DC by 10 or more. If the check is an attack roll, this is also known as a critical hit. You can also **critically fail** a check. The rules for critical failure—sometimes called a fumble—are the same as those for a critical success, but in the other direction: if you fail a check by 10 or more, that's a critical failure.

{{p}}Some actions and abilities have stronger effects on a critical success or failure. For example, a Strike deals double damage on a critical hit. If an effect doesn't list a critical success effect, the critical success effect is the same as the success effect, and the same goes for critical failures.

{{h3}}Natural 1 and Natural 20

{{source}}Player Core pg. 393

{{p}}If you rolled a 20 on the die (a “natural 20”), your result is one degree of success better than it would be by numbers alone. If you roll a 1 on the d20 (a “natural 1”), your result is one degree worse. This means that a natural 20 usually results in a critical success and natural 1 usually results in a critical failure. However, if you were going up against a very high DC, you might get only a success with a natural 20, or even a failure if 20 plus your total modifier is 10 or more below the DC. Likewise, if your modifier for a statistic is so high that adding it to a 1 from your d20 roll exceeds the DC by 10 or more, you can succeed even if you roll a natural 1!

{{p}}Certain abilities can change the degree of success on a roll. When resolving such an ability, apply the adjustment from a natural 20 or natural 1 before anything else.

{{h2}}Attack Rolls

{{source}}Player Core pg. 394

{{p}}When you use a Strike action or make a spell attack, you attempt a check called an attack roll. Attack rolls take a variety of forms and are often highly variable based on the weapon you are using for the attack, but there are three main types: melee attack rolls, ranged attack rolls, and spell attack rolls. Spell attack rolls work a little bit differently, so they are explained separately at Spell Attack Rolls.

{{p}}**Melee** attack rolls use Strength as their attribute modifier by default. If you're using a weapon or attack with the finesse trait, then you can use your Dexterity modifier instead.

{{p}}**Melee attack roll result = d20 roll + Strength modifier** (or optionally Dexterity modifier for a finesse weapon) **+ proficiency bonus + other bonuses + penalties**

{{p}}**Ranged** attack rolls use Dexterity as their attribute modifier.

{{p}}**Ranged attack roll result = d20 roll + Dexterity modifier + proficiency bonus + other bonuses + penalties**

{{p}}When attacking with a weapon, whether melee or ranged, you add your proficiency bonus for the weapon you're using. Your class determines your proficiency rank for various weapons. Sometimes, you'll have different proficiency ranks for different weapons or groups of weapons.

{{p}}The bonuses you might apply to attack rolls can come from a variety of sources. Circumstance bonuses can come from the aid of an ally or a beneficial situation. Status bonuses are typically granted by spells and other magical aids. The item bonus to attack rolls comes from tracking weapons.

{{p}}Penalties to attack rolls come from situations and effects as well. Circumstance penalties come from risky tactics or detrimental circumstances, status penalties come from spells and magic working against you, and item penalties occur when you use a shoddy item. When making attack rolls, two main types of untyped penalties are likely to apply. The first is the multiple attack penalty, and the second is the range penalty. The first applies any time you make more than one attack action during the course of your turn, and the other applies only with ranged or thrown weapons. Both are described below.

{{h3}}Multiple Attack Penalty

{{source}}Player Core pg. 394

{{p}}The more attacks you make beyond your first in a single turn, the less accurate you become, represented by the **multiple attack penalty**. The second time you use an attack action during your turn, you take a –5 penalty to your check. The third time you attack, and on any subsequent attacks, you take a –10 penalty to your check. Every check that has the attack trait counts toward your multiple attack penalty, including Strikes, spell attack rolls, certain skill actions like Shove, and many others.

{{p}}Some weapons and abilities reduce multiple attack penalties, such as agile weapons, which reduce these penalties to –4 on the second attack or –8 on further attacks.

{{p}}AttackMultiple Attack PenaltyAgileFirstNoneNoneSecond–5–4Third or subsequent–10–8

{{h3}}Range Penalty

{{source}}Player Core pg. 394

{{p}}Ranged and thrown weapons each have a listed **Range** increment, and attacks with them grow less accurate against targets farther away (range and range increments are covered in depth here). As long as your target is at or within the listed range increment, also called the first range increment, you take no penalty to the attack roll. If you're attacking beyond that range increment, you take a –2 penalty for each additional increment beyond the first. You can attempt to attack with a ranged weapon or thrown weapon up to six range increments away, but the farther away you are, the harder it is to hit your target.

{{p}}For example, the range increment of a commercial seeker rifle is 120 feet. If you're shooting at a target no farther away than that distance, you take no penalty due to range. If they're beyond 120 feet but no more than 240 feet away, you take a –2 penalty due to range. If they're beyond 240 feet but no more than 360 feet away, you take a –4 penalty due to range, and so on, until you reach the last range increment: beyond 600 feet but no more than 720 feet away, where you take a –10 penalty due to range.

{{h3}}Compare to AC

{{source}}Player Core pg. 394

{{p}}You compare your attack roll to Armor Class (AC), a special type of DC. Learn how to calculate it here.

{{h2}}Spell Attack Rolls

{{source}}Player Core pg. 394

{{p}}If you cast spells, you might need to make a spell attack roll. These rolls are usually made when you cast a spell that targets a creature's AC.

{{p}}The attribute modifier for a spell attack roll depends on how you gained the spell. If your class grants you spellcasting, use your key attribute modifier (such as Wisdom for a mystic). Innate spells use your Charisma modifier unless the ability that granted them states otherwise. Focus spells and other sources of spells specify which attribute modifier you use for spell attack modifiers in the ability that granted them. If you have spells from multiple sources or traditions, you might use different attribute modifiers for spell attack modifiers for these different sources of spells. For example, a lashunta healing mystic with the Psychic Talent ancestry feat would use their Charisma modifier when casting a cantrip from that feat since it's an occult innate spell, but they would use their Wisdom modifier when casting *infusion* and other spells using their mystic divine spellcasting.

{{p}}If you have the ability to cast spells, you'll have a proficiency rank for your spell attack modifier, so you'll always add a proficiency bonus. Spell attack rolls can benefit from circumstance bonuses and status bonuses, though item bonuses to spell attack rolls are rare. Penalties affect spell attack rolls just like any other attack roll—including your multiple attack penalty.

{{p}}Calculate a spell attack roll with the following formula.

{{p}}**Spell attack roll result = d20 roll + spellcasting attribute modifier + proficiency bonus + other bonuses + penalties**

{{h2}}Spell DC

{{source}}Player Core pg. 395

{{p}}Many times, instead of requiring you to make a spell attack roll, the spells you cast require those within the area or targeted by the spell to attempt a saving throw against your **spell DC** to determine how the spell affects them. Calculate it using the following formula.

{{p}}**Spell DC = 10 + spellcasting attribute modifier + proficiency bonus + other bonuses + penalties**

{{h2}}Defenses

{{source}}Player Core pg. 395

{{p}}Multiple statistics help you defend against attacks, spells, hazards, and other dangers of adventuring: Armor Class and three saving throws.

{{h3}}Armor Class

{{source}}Player Core pg. 395

{{p}}Attack rolls are compared to a special DC called **Armor Class (AC)**, which measures how hard it is for your foes to hit you with Strikes, spell attack rolls, and other attacks. Just like for any other check and DC, the result of an attack roll must meet or exceed your AC to be successful, which allows your foe to deal damage to you. AC is calculated using the following formula.

{{p}}**Armor Class = 10 + Dexterity modifier (up to your armor's Dex Cap) + proficiency bonus + armor's item bonus to AC + other bonuses + penalties**

{{p}}Use your proficiency bonus for the category (light, medium, or heavy) or the specific type of armor you're wearing. If you're not wearing armor, use your proficiency in unarmored defense.

{{p}}Armor Class can benefit from bonuses with a variety of sources, much like attack rolls. Armor itself grants an item bonus, so other item bonuses usually won't apply to your AC, but magic armor can increase the item bonus granted by your armor.

{{p}}Penalties to AC come from situations and effects in much the same way bonuses do. Circumstance penalties come from unfavorable situations, and status penalties come from effects that impede your abilities or from broken armor. You take an item penalty when you wear shoddy armor.

{{h3}}Saving Throws

{{source}}Player Core pg. 396

{{p}}There are three types of saving throws: Fortitude saves, Reflex saves, and Will saves. These are frequently called “saves”— it's the same thing. Saving throws measure your ability to shrug off harmful effects in the form of afflictions, damage, or conditions. You'll always add a proficiency bonus to each save. Your class might give a different proficiency to each save, but you'll be trained at minimum. Some circumstances and spells might give you circumstance or status bonuses to saves, and you might find a medpatch or other items that give an item bonus.

{{p}}**Fortitude** saving throws allow you to reduce the effects of abilities and afflictions that can debilitate the body. They use your Constitution modifier and are calculated as shown in the formula below.

{{p}}**Fortitude save result = d20 roll + Constitution modifier + proficiency bonus + other bonuses + penalties**

{{p}}**Reflex** saving throws measure how well you can respond quickly to a situation and how gracefully you can avoid effects that have been thrown at you. They use your Dexterity modifier and are calculated as shown in the formula below.

{{p}}**Reflex save result = d20 roll + Dexterity modifier + proficiency bonus + other bonuses + penalties**

{{p}}**Will** saving throws measure how well you can resist attacks to your mind and spirit. They use your Wisdom modifier and are calculated as shown in the formula below.

{{p}}**Will save result = d20 roll + Wisdom modifier + proficiency bonus + other bonuses + penalties**

{{p}}Sometimes you'll need to know your DC for a given saving throw (such as a Grapple attempt requiring a roll against your Fortitude DC). Like any other DC derived from a modifier, the DC for a saving throw is 10 + the total modifier for that saving throw.

{{p}}Most of the time, when you attempt a saving throw, you don't have to use your actions or your reaction. You don't even need to be able to act to attempt saving throws. However, in some special cases you might have to take an action to attempt a save. For instance, you can try to recover from the sickened condition by spending an action to attempt a Fortitude save.

{{source}}Player Core pg. 396

{{p}}Sometimes you will be called on to attempt a basic saving throw (or “basic save”). This type of saving throw works just like any other saving throw—the “basic” part refers to the effects. For a basic save, you'll attempt the check and determine whether you critically succeed, succeed, fail, or critically fail like you would any other saving throw. Then one of the following outcomes applies based on your degree of success—no matter what caused the saving throw. Some spells or abilities add an additional effect on certain results but still use a basic saving throw for brevity.Critical SuccessYou take no damage from the effect.

{{p}}SuccessYou take half the listed damage from the effect.

{{p}}FailureYou take the full damage listed from the effect.

{{p}}Critical FailureYou take double the listed damage from the effect.

{{h2}}Perception

{{source}}Player Core pg. 396

{{p}}Perception measures your ability to be aware of your environment. Every creature has Perception, which works with and is limited by a creature's senses. (Details on senses and detecting things begin here.) Whenever you need to attempt a check based on your awareness, you'll attempt a Perception check. Your Perception uses your Wisdom modifier, so you'll use the following formula when attempting a Perception check.

{{p}}**Perception check result = d20 roll + Wisdom modifier + proficiency bonus + other bonuses + penalties**

{{p}}Nearly all creatures are at least trained in Perception, so you will almost always add a proficiency bonus to your Perception modifier. You might add a circumstance bonus for advantageous situations or environments and typically get status bonuses from spells or other magical effects. Items can also grant you a bonus to Perception, typically in a certain situation. For instance, the retinal reflectors augmentation grants a +1 item bonus to Perception checks to Seek.

{{p}}Circumstance penalties to Perception occur when an environment or situation (such as fog) hampers your senses, while status penalties typically come from conditions, spells, and magic effects that foil the senses. You'll rarely encounter item penalties or untyped penalties for Perception.

{{p}}Many abilities are compared to your **Perception DC** to determine whether they succeed. As with any DC based on a modifier, your Perception DC is 10 + your total Perception modifier.

{{h3}}Perception for Initiative

{{source}}Player Core pg. 397

{{p}}Often, you'll roll a Perception check to determine your order in initiative. When you do this, instead of comparing the result against a DC, the GM will put the results for everyone in the encounter in order. The creature with the highest result acts first, the creature with the second-highest result goes second, and so on. Sometimes you may be called on to roll a skill check for initiative instead, but you'll compare results just as if you had rolled Perception. The full rules for initiative are found in the rules for encounter mode.

{{h2}}Skill Checks

{{source}}Player Core pg. 397

{{p}}Starfinder has a variety of skills for many different situations, from Athletics to Computers to Piloting. Each grants you a set of related actions that rely on you rolling a skill check. Each skill has a key attribute modifier, based on the scope of the skill in question. For instance, Athletics deals with feats of physical prowess, like swimming and jumping, so its key attribute modifier is Strength. Computers deals with the ability to work with computer systems and other technological equipment, so its key attribute modifier is Intelligence. The key attribute modifier for each skill is listed in Chapter 4: Skills. No matter which skill you're using, you calculate a check for it using the following formula.

{{p}}**Skill check result = d20 roll + the skill's key attribute modifier + proficiency bonus + other bonuses + penalties**

{{p}}You're unlikely to be trained in every skill. As normal, when using a skill in which you're untrained, your proficiency bonus is +0; otherwise, it equals your level plus 2 for trained, or higher once you become expert or better. The proficiency rank is specific to the skill you're using. Aid from another character or some other beneficial situation might grant you a circumstance bonus. A status bonus might come from a helpful spell or magical effect. Sometimes tools related to the skill grant you an item bonus to your skill checks. Conversely, unfavorable situations might give you a circumstance penalty to your skill check, while harmful spells, magic, or conditions might also impose a status penalty. Using shoddy or makeshift tools might cause you to take an item penalty. Sometimes a skill action can be an attack, and in these cases, the skill check might take a multiple attack penalty.

{{p}}When an ability calls for you to use the DC for a specific skill, you can calculate it by adding 10 + your total modifier for that skill.

{{credit}}Source: https://2e.aonsrd.com/rules/326-checks
Text from Archives of Nethys (Starfinder 2e). Starfinder © Paizo Inc. Presented for player reference with credit; prefer the linked page for the canonical layout.
]=],
})
