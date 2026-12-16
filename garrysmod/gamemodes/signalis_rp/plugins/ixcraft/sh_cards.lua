PLUGIN.name = "Signalis Playing Cards"
PLUGIN.description = "Creates a Deck of Playing Cards for Signalis RP."
PLUGIN.author = "Haven"

if not ix or not ix.item then
	return
end

local DECK_UID = "cards"
local CARD_BASE_WEIGHT = 0.006
local DECK_BASE_WEIGHT = 0.1

-- Helix item bases live in ix.item.base (from schema items/base/*.lua).
-- Normal item files (sh_tea.lua, sh_coffee_filter.lua) omit ITEM.base entirely;
-- only ix.item.Register() needs an explicit base id. Register after plugins init.
local ITEM_BASE_CANDIDATES = {
	"base_item",
	"base_forge_item",
}

local MODEL_DECK = "models/eternalis/items/solitaire/solitaire_card_pack.mdl"
local MODEL_SPADES = "models/eternalis/items/solitaire/solitaire_card_spades.mdl"
local MODEL_HEARTS = "models/eternalis/items/solitaire/solitaire_card_hearts.mdl"
local MODEL_DIAMONDS = "models/eternalis/items/solitaire/solitaire_card_diamonds.mdl"
local MODEL_CLUBS = "models/eternalis/items/solitaire/solitaire_card_branches.mdl"
local MODEL_JOKER = "models/eternalis/items/solitaire/solitaire_card_joker.mdl"

local NET_SEARCH_DECK = "ixCards_SearchDeck"
local NET_REMOVE_CARD = "ixCards_RemoveDeckCard"
local NET_EDIT_DECK_NAME = "ixCards_EditDeckName"
local NET_EDIT_DECK_DESC = "ixCards_EditDeckDesc"

ix.cards = ix.cards or {}
ix.cards.catalog = ix.cards.catalog or {}

local SUITS = {
	{
		id = "clubs",
		name = "Clubs",
		model = MODEL_CLUBS,
	},
	{
		id = "diamonds",
		name = "Diamonds",
		model = MODEL_DIAMONDS,
	},
	{
		id = "hearts",
		name = "Hearts",
		model = MODEL_HEARTS,
	},
	{
		id = "spades",
		name = "Spades",
		model = MODEL_SPADES,
	},
}

local SUIT_SKIN_FOR_RANK = {
	["2"] = 0,
	["3"] = 1,
	["4"] = 2,
	["5"] = 3,
	["6"] = 4,
	["7"] = 5,
	["8"] = 6,
	["9"] = 7,
	["10"] = 8,
	eagle = 9,
	falcon = 10,
	crane = 11,
	ace = 12,
}

local RANKS = {
	{ id = "2", name = "2" },
	{ id = "3", name = "3" },
	{ id = "4", name = "4" },
	{ id = "5", name = "5" },
	{ id = "6", name = "6" },
	{ id = "7", name = "7" },
	{ id = "8", name = "8" },
	{ id = "9", name = "9" },
	{ id = "10", name = "10" },
	{ id = "eagle", name = "Eagle" },
	{ id = "crane", name = "Crane" },
	{ id = "falcon", name = "Falcon" },
	{ id = "ace", name = "Ace" },
}

local RARE_NO_SUIT = {
	"Grand Empress",
	"Raven",
	"Svarog",
	"Sol",
	"Prefekt",
}

local RARE_SUITED = {
	"Imperial Kommando",
}

local function shallowCopy(tbl)
	local out = {}

	for k, v in pairs(tbl or {}) do
		out[k] = v
	end

	return out
end

local function getCardDef(cardID)
	return ix.cards.catalog[cardID]
end

local function getDeckCards(deckItem)
	local cards = deckItem:GetData("cards", nil)
	if not istable(cards) then
		cards = {}
	end

	return shallowCopy(cards)
end

local function setDeckCards(deckItem, cards)
	deckItem:SetData("cards", cards)
	deckItem:SetData("weight", DECK_BASE_WEIGHT + (#cards * CARD_BASE_WEIGHT))
end

local function getDefaultDeckCards()
	local cards = {}

	for _, rank in ipairs(RANKS) do
		for _, suit in ipairs(SUITS) do
			cards[#cards + 1] = "card_" .. rank.id .. "_" .. suit.id
		end
	end

	return cards
end

local function normalizeDeck(deckItem)
	local cards = getDeckCards(deckItem)

	if #cards == 0 then
		cards = getDefaultDeckCards()
	end

	setDeckCards(deckItem, cards)
end

local function getDeckInInventoryByItemID(inventory, itemID)
	if not inventory or not itemID then
		return nil
	end

	local item = inventory:GetItemByID(itemID)
	if not item or item.uniqueID ~= DECK_UID then
		return nil
	end

	return item
end

local function sanitizeDeckName(value)
	value = string.Trim(tostring(value or ""))
	if value == "" then
		return nil
	end

	return string.sub(value, 1, 96)
end

local function sanitizeDeckDescription(value)
	value = string.Trim(tostring(value or ""))
	if value == "" then
		return nil
	end

	return string.sub(value, 1, 512)
end

local function canRunDeckInventoryOnly(item)
	if IsValid(item.entity) then
		return false
	end

	local client = item.player
	if CLIENT and not IsValid(client) then
		client = LocalPlayer()
	end

	if not IsValid(client) then
		return false
	end

	local character = client:GetCharacter()
	local inventory = character and character:GetInventory()
	if not inventory or not item.id then
		return false
	end

	return inventory:GetItemByID(item.id) ~= nil
end

local function findFirstDeckInInventory(inventory)
	if not inventory then
		return nil
	end

	for _, item in pairs(inventory:GetItems()) do
		if item.uniqueID == DECK_UID then
			return item
		end
	end

	return nil
end

local function deckContainsUnknownCard(cards)
	for _, cardID in ipairs(cards) do
		if not getCardDef(cardID) then
			return true
		end
	end

	return false
end

local function sendMeAction(client, text)
	if not IsValid(client) then
		return
	end

	if ix.chat and ix.chat.Send then
		ix.chat.Send(client, "me", text)
	else
		client:ConCommand("say /me " .. text)
	end
end

local function addCardIDToDeck(deckItem, cardID)
	normalizeDeck(deckItem)
	local cards = getDeckCards(deckItem)
	cards[#cards + 1] = cardID
	setDeckCards(deckItem, cards)

	return #cards
end

local function storePlayingCardInDeck(deckItem, cardItem)
	if not deckItem or not cardItem or not cardItem.cardID then
		return false
	end

	if deckItem.id == cardItem.id then
		return false
	end

	addCardIDToDeck(deckItem, cardItem.cardID)
	cardItem:Remove()

	return true
end

local function sendDeckSearchData(client, deckItem)
	if not SERVER then
		return
	end

	local cards = getDeckCards(deckItem)
	local payload = {}

	for _, cardID in ipairs(cards) do
		local def = getCardDef(cardID)
		payload[#payload + 1] = {
			id = cardID,
			name = def and def.name or cardID,
		}
	end

	table.sort(payload, function(a, b)
		local an = string.lower(a.name)
		local bn = string.lower(b.name)
		if an == bn then
			return a.id < b.id
		end

		return an < bn
	end)

	net.Start(NET_SEARCH_DECK)
		net.WriteUInt(deckItem.id or 0, 32)
		net.WriteUInt(#payload, 16)
		for _, row in ipairs(payload) do
			net.WriteString(row.id)
			net.WriteString(row.name)
		end
	net.Send(client)
end

local function resolveItemBase()
	if not ix.item or not ix.item.base then
		return nil
	end

	for _, baseID in ipairs(ITEM_BASE_CANDIDATES) do
		if ix.item.base[baseID] then
			return baseID
		end
	end

	return nil
end

local function registerCard(def, itemBase)
	ix.cards.catalog[def.id] = def

	local item = ix.item.Register(def.id, itemBase, false, nil, true)
	if not item then
		return
	end

	item.name = def.name
	item.description = def.description
	item.model = def.model
	item.skin = def.skin or 0
	item.width = 1
	item.height = 1
	item.weight = CARD_BASE_WEIGHT
	item.category = "Cards"
	item.isPlayingCard = true
	item.cardID = def.id

	item.functions = item.functions or {}
	item.functions.StoreInDeck = {
		name = "Store in Deck",
		icon = "icon16/package_add.png",
		OnRun = function(cardItem)
			if CLIENT then
				return false
			end

			local client = cardItem.player
			local character = IsValid(client) and client:GetCharacter() or nil
			local inventory = character and character:GetInventory() or nil
			if not inventory then
				return false
			end

			local deckItem = findFirstDeckInInventory(inventory)
			if not deckItem then
				client:Notify("You do not have a deck in this inventory.")
				return false
			end

			if deckItem.id == cardItem.id then
				return false
			end

			if not storePlayingCardInDeck(deckItem, cardItem) then
				return false
			end

			client:Notify(string.format("%s added to %s.", def.name, deckItem:GetName()))
			return true
		end,
		OnCanRun = function(cardItem)
			return not IsValid(cardItem.entity)
		end,
	}
end

local function registerDeckItem(itemBase)
	local deckItem = ix.item.Register(DECK_UID, itemBase, false, nil, true)
	if not deckItem then
		return
	end

	ix.cards.deckItem = deckItem
	deckItem.name = "Deck of Cards"
	deckItem.description = "A deck of cards - this one is probably Nation approved!"
	deckItem.model = MODEL_DECK
	deckItem.width = 1
	deckItem.height = 1
	deckItem.weight = DECK_BASE_WEIGHT
	deckItem.category = "Cards"

	function deckItem:OnInstanced()
		if SERVER then
			normalizeDeck(self)
		end
	end

	function deckItem:GetName()
		return self:GetData("customName", self.name)
	end

	function deckItem:GetDescription()
		return self:GetData("customDesc", self.description)
	end

	if CLIENT then
		function deckItem:PopulateTooltip(tooltip)
			local cards = getDeckCards(self)
			if #cards == 0 then
				cards = getDefaultDeckCards()
			end

			local row = tooltip:AddRowAfter("description", "cardsCount")
			row:SetText(string.format("Cards in deck: %d", #cards))
			row:SetFont("ixSmallFont")
			row:SizeToContents()
		end
	end

	deckItem.functions = deckItem.functions or {}

	-- Drag a playing card onto the deck (Helix combine: target = deck, data[1] = dragged item id).
	deckItem.functions.combine = {
		OnCanRun = function(target, data)
			local dragged = data and data[1] and ix.item.instances[data[1]]
			if not dragged or dragged.isPlayingCard ~= true or not dragged.cardID then
				return false
			end

			return dragged.id ~= target.id
		end,
		OnRun = function(target, data)
			if CLIENT then
				return false
			end

			local dragged = data and data[1] and ix.item.instances[data[1]]
			if not dragged then
				return false
			end

			local client = target.player or dragged.player
			if storePlayingCardInDeck(target, dragged) then
				if IsValid(client) then
					local def = getCardDef(dragged.cardID)
					client:Notify(string.format("%s added to %s.", def and def.name or "Card", target:GetName()))
				end
			end

			return false
		end,
	}

	deckItem.functions.DrawCard = {
		name = "Draw Card",
		icon = "icon16/wand.png",
		OnRun = function(item)
			if CLIENT then
				return false
			end

			local client = item.player
			local character = IsValid(client) and client:GetCharacter() or nil
			local inventory = character and character:GetInventory() or nil
			if not inventory then
				return false
			end

			normalizeDeck(item)
			local cards = getDeckCards(item)
			if #cards <= 0 then
				client:Notify("This deck is empty.")
				return false
			end

			local index = math.random(1, #cards)
			local cardID = cards[index]
			local def = getCardDef(cardID)
			if not def then
				client:Notify("This deck has invalid card data.")
				return false
			end

			local ok = inventory:Add(cardID, 1)
			if not ok then
				client:Notify("You do not have room to draw a card.")
				return false
			end

			table.remove(cards, index)
			setDeckCards(item, cards)

			local remaining = #cards
			sendMeAction(client, string.format("draws a card from the deck. %d remain.", remaining))
			client:Notify("Drew: " .. def.name)
			return false
		end,
		OnCanRun = function(item)
			return IsValid(item.player)
		end,
	}

	deckItem.functions.ReturnCards = {
		name = "Return Cards",
		icon = "icon16/arrow_refresh.png",
		OnRun = function(item)
			if CLIENT then
				return false
			end

			local client = item.player
			local character = IsValid(client) and client:GetCharacter() or nil
			local inventory = character and character:GetInventory() or nil
			if not inventory then
				return false
			end

			normalizeDeck(item)
			local cards = getDeckCards(item)
			local beforeCount = #cards
			local returned = 0

			for _, invItem in pairs(inventory:GetItems()) do
				if invItem.id ~= item.id and invItem.isPlayingCard == true and invItem.cardID then
					cards[#cards + 1] = invItem.cardID
					invItem:Remove()
					returned = returned + 1
				end
			end

			if returned > 0 then
				setDeckCards(item, cards)
				local afterCount = #cards
				sendMeAction(client, string.format(
					"returns their cards to the deck. They returned %d card(s), bringing the deck from %d to %d cards.",
					returned,
					beforeCount,
					afterCount
				))
				client:Notify(string.format("Returned %d card(s) to the deck.", returned))
			else
				client:Notify("You do not have any loose cards to return.")
			end

			return false
		end,
		OnCanRun = function(item)
			return IsValid(item.player)
		end,
	}

	deckItem.functions.SearchDeck = {
		name = "Search Deck",
		icon = "icon16/find.png",
		OnRun = function(item)
			if CLIENT then
				return false
			end

			local client = item.player
			if not IsValid(client) then
				return false
			end

			normalizeDeck(item)
			sendDeckSearchData(client, item)

			return false
		end,
		OnCanRun = function(item)
			return not IsValid(item.entity)
		end,
	}

	deckItem.functions.EditName = {
		name = "Edit Name",
		icon = "icon16/tag_blue_edit.png",
		OnClick = function(item)
			if not CLIENT then
				return false
			end

			local current = item:GetData("customName", item.name or "")
			Derma_StringRequest(
				"Edit Deck Name",
				"Set a custom name for this deck (leave blank to reset).",
				current,
				function(text)
					net.Start(NET_EDIT_DECK_NAME)
						net.WriteUInt(item.id or 0, 32)
						net.WriteString(text or "")
					net.SendToServer()
				end
			)

			return false
		end,
		OnRun = function()
			return false
		end,
		OnCanRun = canRunDeckInventoryOnly,
	}

	deckItem.functions.EditDescription = {
		name = "Edit Description",
		icon = "icon16/note_edit.png",
		OnClick = function(item)
			if not CLIENT then
				return false
			end

			local current = item:GetData("customDesc", item.description or "")
			Derma_StringRequest(
				"Edit Deck Description",
				"Set a custom description for this deck (leave blank to reset).",
				current,
				function(text)
					net.Start(NET_EDIT_DECK_DESC)
						net.WriteUInt(item.id or 0, 32)
						net.WriteString(text or "")
					net.SendToServer()
				end
			)

			return false
		end,
		OnRun = function()
			return false
		end,
		OnCanRun = canRunDeckInventoryOnly,
	}
end

function ix.cards.RegisterAll()
	if ix.cards._registered then
		return true
	end

	local itemBase = resolveItemBase()
	if not itemBase then
		local loaded = {}
		if ix.item and ix.item.base then
			for baseID in pairs(ix.item.base) do
				loaded[#loaded + 1] = baseID
			end
			table.sort(loaded)
		end

		ErrorNoHalt(string.format(
			"[Signalis Playing Cards] No item base found (tried: %s). Loaded bases: %s\n",
			table.concat(ITEM_BASE_CANDIDATES, ", "),
			#loaded > 0 and table.concat(loaded, ", ") or "(none)"
		))
		return false
	end

	for _, rank in ipairs(RANKS) do
		for _, suit in ipairs(SUITS) do
			local cardID = "card_" .. rank.id .. "_" .. suit.id
			local cardName = string.format("%s of %s", rank.name, suit.name)
			local skin = SUIT_SKIN_FOR_RANK[rank.id] or 0

			registerCard({
				id = cardID,
				name = cardName,
				description = "A playing card. " .. cardName .. ".",
				model = suit.model,
				skin = skin,
			}, itemBase)
		end
	end

	for _, rareName in ipairs(RARE_NO_SUIT) do
		local slug = string.lower(string.Replace(rareName, " ", "_"))
		registerCard({
			id = "card_" .. slug,
			name = rareName,
			description = "An extremley rare playing card. It's unsuited.",
			model = MODEL_JOKER,
			skin = 0,
		}, itemBase)
	end

	for _, rareName in ipairs(RARE_SUITED) do
		local slug = string.lower(string.Replace(rareName, " ", "_"))

		for _, suit in ipairs(SUITS) do
			registerCard({
				id = string.format("card_%s_%s", slug, suit.id),
				name = string.format("%s of %s", rareName, suit.name),
				description = "A rare suited playing card.",
				model = suit.model,
				skin = SUIT_SKIN_FOR_RANK.falcon,
			}, itemBase)
		end
	end

	registerDeckItem(itemBase)
	ix.cards._registered = true
	ix.cards.itemBase = itemBase

	if deckContainsUnknownCard(getDefaultDeckCards()) then
		ErrorNoHalt("[ixcards] Deck contains unresolved card IDs in default list.\n")
	end

	return true
end

-- Paste custom cards after load; uses the same base resolved at init.
function ix.cards.RegisterCustomCard(def)
	if not ix.cards.itemBase then
		ix.cards.RegisterAll()
	end

	if not ix.cards.itemBase then
		return false
	end

	registerCard(def, ix.cards.itemBase)
	return true
end

function PLUGIN:InitializedPlugins()
	ix.cards.RegisterAll()
end

hook.Add("InitializedPlugins", "IxCardsRegisterItems", function()
	ix.cards.RegisterAll()
end)

if SERVER then
	util.AddNetworkString(NET_SEARCH_DECK)
	util.AddNetworkString(NET_REMOVE_CARD)
	util.AddNetworkString(NET_EDIT_DECK_NAME)
	util.AddNetworkString(NET_EDIT_DECK_DESC)

	net.Receive(NET_REMOVE_CARD, function(_, client)
		local deckItemID = net.ReadUInt(32)
		local cardID = net.ReadString()
		if not deckItemID or not cardID or cardID == "" then
			return
		end

		local character = IsValid(client) and client:GetCharacter() or nil
		local inventory = character and character:GetInventory() or nil
		local deckItem = getDeckInInventoryByItemID(inventory, deckItemID)
		if not deckItem then
			return
		end

		normalizeDeck(deckItem)
		local cards = getDeckCards(deckItem)
		local removeIndex = nil

		for i, id in ipairs(cards) do
			if id == cardID then
				removeIndex = i
				break
			end
		end

		if not removeIndex then
			client:Notify("That card is no longer in this deck.")
			sendDeckSearchData(client, deckItem)
			return
		end

		local cardDef = getCardDef(cardID)
		if not cardDef then
			client:Notify("Could not remove unknown card type.")
			return
		end

		local added = inventory:Add(cardID, 1)
		if not added then
			client:Notify("You do not have enough inventory space.")
			return
		end

		table.remove(cards, removeIndex)
		setDeckCards(deckItem, cards)
		sendDeckSearchData(client, deckItem)

		client:Notify(cardDef.name .. " removed from deck.")
	end)

	net.Receive(NET_EDIT_DECK_NAME, function(_, client)
		local deckItemID = net.ReadUInt(32)
		local rawName = net.ReadString()
		local character = IsValid(client) and client:GetCharacter() or nil
		local inventory = character and character:GetInventory() or nil
		local deckItem = getDeckInInventoryByItemID(inventory, deckItemID)
		if not deckItem then
			return
		end

		local newName = sanitizeDeckName(rawName)
		deckItem:SetData("customName", newName)
		client:Notify(newName and "Deck name updated." or "Deck name reset.")
	end)

	net.Receive(NET_EDIT_DECK_DESC, function(_, client)
		local deckItemID = net.ReadUInt(32)
		local rawDesc = net.ReadString()
		local character = IsValid(client) and client:GetCharacter() or nil
		local inventory = character and character:GetInventory() or nil
		local deckItem = getDeckInInventoryByItemID(inventory, deckItemID)
		if not deckItem then
			return
		end

		local newDesc = sanitizeDeckDescription(rawDesc)
		deckItem:SetData("customDesc", newDesc)
		client:Notify(newDesc and "Deck description updated." or "Deck description reset.")
	end)
end

if CLIENT then
	net.Receive(NET_SEARCH_DECK, function()
		local deckItemID = net.ReadUInt(32)
		local count = net.ReadUInt(16)
		local rows = {}

		for i = 1, count do
			rows[#rows + 1] = {
				id = net.ReadString(),
				name = net.ReadString(),
			}
		end

		if IsValid(ix.gui and ix.gui.cardsDeckSearch) then
			ix.gui.cardsDeckSearch:Remove()
		end

		local frame = vgui.Create("DFrame")
		frame:SetSize(520, 560)
		frame:Center()
		frame:SetTitle("Search Deck")
		frame:MakePopup()
		ix.gui.cardsDeckSearch = frame

		local search = frame:Add("DTextEntry")
		search:Dock(TOP)
		search:SetTall(28)
		search:SetPlaceholderText("Search cards...")

		local list = frame:Add("DScrollPanel")
		list:Dock(FILL)
		list:DockMargin(0, 6, 0, 0)

		local function buildRows()
			list:Clear()

			local query = string.lower(string.Trim(search:GetValue() or ""))
			local shown = 0

			for _, row in ipairs(rows) do
				local lowerName = string.lower(row.name)
				local matches = (query == "") or string.find(lowerName, query, 1, true)

				if matches then
					shown = shown + 1

					local line = list:Add("DPanel")
					line:Dock(TOP)
					line:SetTall(30)
					line:DockMargin(0, 0, 0, 4)

					local label = line:Add("DLabel")
					label:Dock(LEFT)
					label:DockMargin(8, 0, 0, 0)
					label:SetWide(330)
					label:SetText(row.name)
					label:SetContentAlignment(4)

					local button = line:Add("DButton")
					button:Dock(RIGHT)
					button:SetWide(120)
					button:SetText("Remove Card")
					button.DoClick = function()
						net.Start(NET_REMOVE_CARD)
							net.WriteUInt(deckItemID, 32)
							net.WriteString(row.id)
						net.SendToServer()
					end
				end
			end

			if shown == 0 then
				local empty = list:Add("DLabel")
				empty:Dock(TOP)
				empty:DockMargin(8, 6, 0, 0)
				empty:SetText("No matching cards.")
				empty:SizeToContents()
			end
		end

		search.OnValueChange = function()
			buildRows()
		end

		buildRows()
	end)
end

--[[ Add super custom cards below this line, here's some formats:

-- Custom no-suit card
registerCard({
	id = "card_archon", -- uniqueID; lowercase + underscores
	name = "Archon",
	description = "A relic card carried by senior officers.",
	model = MODEL_JOKER, -- or any model path string
	skin = 0,
})

-- Custom suited card (single)
registerCard({
	id = "card_archon_spades",
	name = "Archon of Spades",
	description = "A rare suited Archon card.",
	model = MODEL_SPADES, -- MODEL_HEARTS / MODEL_DIAMONDS / MODEL_CLUBS
	skin = SUIT_SKIN_FOR_RANK.falcon, -- or eagle/crane/ace/2..10 mapping
})

registerCard({
	id = "card_imperial_champion_clubs",
	name = "Imperial Champion of Clubs",
	description = "A decorated officer card.",
	model = MODEL_CLUBS,
	skin = SUIT_SKIN_FOR_RANK.falcon,
})

registerCard({
	id = "card_imperial_champion_diamonds",
	name = "Imperial Champion of Diamonds",
	description = "A decorated officer card.",
	model = MODEL_DIAMONDS,
	skin = SUIT_SKIN_FOR_RANK.falcon,
})

registerCard({
	id = "card_imperial_champion_hearts",
	name = "Imperial Champion of Hearts",
	description = "A decorated officer card.",
	model = MODEL_HEARTS,
	skin = SUIT_SKIN_FOR_RANK.falcon,
})

registerCard({
	id = "card_imperial_champion_spades",
	name = "Imperial Champion of Spades",
	description = "A decorated officer card.",
	model = MODEL_SPADES,
	skin = SUIT_SKIN_FOR_RANK.falcon,
})
]]