ix.handbook.Register({
	id = "pc_cond_stunned",
	category = "player_core",
	categoryName = "Player Core",
	categorySort = 20,
	sort = 9065,
	title = "Player Core, Conditions: Stunned",
	icon = "models/catps_office/cat203.mdl",
	keywords = "Stunned Conditions player core aonsrd sf2e stunned",
	sourceUrl = "https://2e.aonsrd.com/conditions/37-stunned",
	lazyBody = true,
	body = [=[
{{h1}}Stunned

{{source}}Player Core pg. 439

{{p}}You've become senseless. You can't act. Stunned usually includes a value, which indicates how many total actions you lose, possibly over multiple turns, from being stunned. Each time you regain actions, reduce the number you regain by your stunned value, then reduce your stunned value by the number of actions you lost. For example, if you were stunned 4, you would lose all 3 of your actions on your turn, reducing you to stunned 1; on your next turn, you would lose 1 more action, and then be able to use your remaining 2 actions normally. Stunned might also have a duration instead, such as “stunned for 1 minute,” causing you to lose all your actions for the duration.

{{p}}Stunned overrides slowed. If the duration of your stunned condition ends while you're slowed, you count the actions lost to the stunned condition toward those lost to being slowed. So, if you were stunned 1 and slowed 2 at the beginning of your turn, you would lose 1 action from stunned, and then lose only 1 additional action by being slowed, so you would still have 1 action remaining to use that turn.

{{h2}}Gaining and Losing Actions

{{box:Note}}
Quickened, slowed, and stunned are the primary ways you can gain or lose actions on a turn. The rules for how this works appear here. In brief, these conditions alter how many actions you regain at the start of your turn; thus, gaining the condition in the middle of your turn doesn't adjust your number of actions on that turn. If you have conflicting conditions that affect your number of actions, you choose which actions you lose. For instance, the action gained from haste lets you only Stride or Strike, so if you need to lose one action because you're also slowed, you might decide to lose the action from haste, letting you keep your other actions that can be used more flexibly. Some conditions prevent you from taking a certain subset of actions, typically reactions. Other conditions simply say you can't act. When you can't act, you're unable to take any actions at all. Unlike slowed or stunned, these don't change the number of actions you regain; they just prevent you from using them. That means if you're somehow cured of paralysis on your turn, you can act immediately.
{{/box}}

{{credit}}Source: https://2e.aonsrd.com/conditions/37-stunned
Text from Archives of Nethys (Starfinder 2e). Starfinder © Paizo Inc. Presented for player reference with credit; prefer the linked page for the canonical layout.
]=],
})
