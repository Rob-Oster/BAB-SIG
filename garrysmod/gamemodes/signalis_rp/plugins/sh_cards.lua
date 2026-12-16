PLUGIN.name = "Signalis Playing Cards"
PLUGIN.description = "Creates a Deck of Playing Cards for Signalis RP."
PLUGIN.author = "Haven"

if not ix or not ix.item then
	return
end

local DECK_UID = "cards"
local CARD_BASE_WEIGHT = 0.006
local DECK_BASE_WEIGHT = 0.1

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
local NET_OPEN_SETTINGS = "ixCards_OpenSettings"
local NET_SAVE_SETTINGS = "ixCards_SaveSettings"
local NET_OPEN_RETURN_PICKER = "ixCards_OpenReturnPicker"
local NET_SUBMIT_RETURN_PICKER = "ixCards_SubmitReturnPicker"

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

-- ----------------------------------------------------------------------------
-- Per-deck settings
-- ----------------------------------------------------------------------------

local DEFAULT_ACTION_TEXTS = {
	enabled = true,
	drawCard = "draws a card off the top of the deck. %%acc remain in the deck, %%ahc are in their hand.",
	drawTop = "lifts the top card of the deck. %%acc remain in the deck, %%ahc are in their hand.",
	drawBottom = "slides the bottom card free from the deck. %%acc remain in the deck, %%ahc are in their hand.",
	drawRandom = "fans the deck and pulls a card at random. %%acc remain in the deck, %%ahc are in their hand.",
	drawDrop = "draws %%cName off the top of the deck and drops it where they are looking. %%acc remain in the deck.",
	drawTopDrop = "draws %%cName from the top of the deck and drops it where they are looking. %%acc remain in the deck.",
	drawBottomDrop = "draws %%cName from the bottom of the deck and drops it where they are looking. %%acc remain in the deck.",
	shuffle = "shuffles the deck.",
	searchDeck = "leafs through the deck.",
	safeSearch = "fans the deck out and searches without disturbing its order.",
	returnHandTop = "returns their loose cards onto the top of the deck. Hand went from %%phc to %%ahc; deck from %%pcc to %%acc.",
	returnHandBottom = "tucks their loose cards under the deck. Hand went from %%phc to %%ahc; deck from %%pcc to %%acc.",
	returnCardsTop = "lays selected cards on top of the deck. Deck went from %%pcc to %%acc cards; hand from %%phc to %%ahc.",
	returnCardsBottom = "slips selected cards under the deck. Deck went from %%pcc to %%acc cards; hand from %%phc to %%ahc.",
	storeInDeck = "tucks %%cName into the deck. Deck now holds %%acc cards.",
	mergeDeck = "combines two decks. Target deck went from %%pcc to %%acc cards.",
	createDeckFromCards = "sets two cards aside as a new little deck.",
	deleteEmptyDeck = "",
}

local DEFAULT_SETTINGS = {
	onlyReturnSourceCards = true,
	interact = {
		showReturnHandTop = false,
		showReturnHandBottom = true,
		showDrawCard = false,
		showDrawDrop = false,
		showDrawTop = true,
		showDrawTopDrop = false,
		showDrawBottom = false,
		showDrawBottomDrop = false,
		showDrawRandom = false,
		showShuffle = true,
		showSearch = false,
		showSafeSearch = false,
		showReturnCardsTop = false,
		showReturnCardsBottom = false,
		showEditName = false,
		showEditDescription = false,
	},
	actionTexts = DEFAULT_ACTION_TEXTS,
}

-- Order matters for the settings UI rendering.
local INTERACT_TOGGLES = {
	{ key = "showReturnHandTop", label = "Show Return Hand to Top?" },
	{ key = "showReturnHandBottom", label = "Show Return Hand to Bottom?" },
	{ key = "showDrawCard", label = "Show Draw Card?" },
	{ key = "showDrawDrop", label = "Show Draw & Drop Card?" },
	{ key = "showDrawTop", label = "Show Draw Card from Top?" },
	{ key = "showDrawTopDrop", label = "Show Draw Card from Top & Drop?" },
	{ key = "showDrawBottom", label = "Show Draw Card from Bottom?" },
	{ key = "showDrawBottomDrop", label = "Show Draw Card from Bottom & Drop?" },
	{ key = "showDrawRandom", label = "Show Draw Random Card?" },
	{ key = "showShuffle", label = "Show Shuffle Deck?" },
	{ key = "showSearch", label = "Show Search Deck?" },
	{ key = "showSafeSearch", label = "Show Safe Search Deck?" },
	{ key = "showReturnCardsTop", label = "Show Return Cards to Top?" },
	{ key = "showReturnCardsBottom", label = "Show Return Cards to Bottom?" },
	{ key = "showEditName", label = "Show Edit Name?" },
	{ key = "showEditDescription", label = "Show Edit Description?" },
}

local ACTION_TEXT_FIELDS = {
	{ key = "drawCard", label = "Draw Card" },
	{ key = "drawDrop", label = "Draw & Drop Card" },
	{ key = "drawTop", label = "Draw Card from Top" },
	{ key = "drawTopDrop", label = "Draw Card from Top & Drop" },
	{ key = "drawBottom", label = "Draw Card from Bottom" },
	{ key = "drawBottomDrop", label = "Draw Card from Bottom & Drop" },
	{ key = "drawRandom", label = "Draw Random Card" },
	{ key = "shuffle", label = "Shuffle Deck" },
	{ key = "searchDeck", label = "Search Deck" },
	{ key = "safeSearch", label = "Safe Search Deck" },
	{ key = "returnHandTop", label = "Return Hand to Top" },
	{ key = "returnHandBottom", label = "Return Hand to Bottom" },
	{ key = "returnCardsTop", label = "Return Cards to Top" },
	{ key = "returnCardsBottom", label = "Return Cards to Bottom" },
	{ key = "storeInDeck", label = "Store In Deck (card)" },
	{ key = "mergeDeck", label = "Merge Decks" },
	{ key = "createDeckFromCards", label = "Create Deck from Cards" },
	{ key = "deleteEmptyDeck", label = "Delete Empty Deck" },
}

-- ----------------------------------------------------------------------------
-- Helpers
-- ----------------------------------------------------------------------------

local function shallowCopy(tbl)
	local out = {}

	for k, v in pairs(tbl or {}) do
		out[k] = v
	end

	return out
end

local function deepCopy(tbl)
	if not istable(tbl) then
		return tbl
	end

	local out = {}

	for k, v in pairs(tbl) do
		if istable(v) then
			out[k] = deepCopy(v)
		else
			out[k] = v
		end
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

local function getCardDisplayName(cardID)
	local def = getCardDef(cardID)
	return def and def.name or cardID
end

-- Default order = alphabetical by display name. Searching the deck shows the
-- true top-to-bottom order; shuffling is what actually mixes it up.
local function getDefaultDeckCards()
	local cards = {}

	for _, rank in ipairs(RANKS) do
		for _, suit in ipairs(SUITS) do
			cards[#cards + 1] = "card_" .. rank.id .. "_" .. suit.id
		end
	end

	table.sort(cards, function(a, b)
		local an = string.lower(getCardDisplayName(a))
		local bn = string.lower(getCardDisplayName(b))

		if an == bn then
			return a < b
		end

		return an < bn
	end)

	return cards
end

local function normalizeDeck(deckItem)
	local cards = getDeckCards(deckItem)

	if #cards == 0 and not deckItem:GetData("deckInitialized") then
		cards = getDefaultDeckCards()
		deckItem:SetData("deckInitialized", true)
	end

	setDeckCards(deckItem, cards)
end

local function mergeSettings(stored)
	local merged = deepCopy(DEFAULT_SETTINGS)

	if not istable(stored) then
		return merged
	end

	if stored.onlyReturnSourceCards ~= nil then
		merged.onlyReturnSourceCards = stored.onlyReturnSourceCards == true
	end

	if istable(stored.interact) then
		for k, _ in pairs(merged.interact) do
			if stored.interact[k] ~= nil then
				merged.interact[k] = stored.interact[k] == true
			end
		end
	end

	if istable(stored.actionTexts) then
		if stored.actionTexts.enabled ~= nil then
			merged.actionTexts.enabled = stored.actionTexts.enabled == true
		end

		for k, _ in pairs(DEFAULT_ACTION_TEXTS) do
			if k ~= "enabled" and isstring(stored.actionTexts[k]) then
				merged.actionTexts[k] = string.sub(stored.actionTexts[k], 1, 400)
			end
		end
	end

	return merged
end

local function getSettings(deckItem)
	return mergeSettings(deckItem:GetData("settings", nil))
end

local function setSettings(deckItem, raw)
	deckItem:SetData("settings", mergeSettings(raw))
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

-- Entity context menus are built on the client with item.player unset; use the local viewer.
local function deckMenuPlayer(item)
	local pl = item.player
	if CLIENT and not IsValid(pl) then
		pl = LocalPlayer()
	end
	return pl
end

local function canDeckVerbForMenu(item)
	return IsValid(deckMenuPlayer(item))
end

-- "Show …" toggles control whether a verb appears at all (inventory + in-world).
local function interactToggleAllows(item, toggleKey)
	local settings = getSettings(item)
	return settings.interact[toggleKey] == true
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

local function getPlayerHandCards(inventory, deckItem)
	local hand = {}

	if not inventory then
		return hand
	end

	local settings = deckItem and getSettings(deckItem) or DEFAULT_SETTINGS
	local sourceFilter = settings.onlyReturnSourceCards == true and deckItem and deckItem.id or nil

	for _, invItem in pairs(inventory:GetItems()) do
		if invItem.isPlayingCard == true and invItem.cardID then
			if not sourceFilter or tonumber(invItem:GetData("sourceDeck", 0)) == sourceFilter then
				hand[#hand + 1] = invItem
			end
		end
	end

	return hand
end

local function getHandCount(inventory, deckItem)
	return #getPlayerHandCards(inventory, deckItem)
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
	if not IsValid(client) or not isstring(text) or text == "" then
		return
	end

	if ix.chat and ix.chat.Send then
		ix.chat.Send(client, "me", text)
	else
		client:ConCommand("say /me " .. text)
	end
end

-- Substitute placeholder tokens like %%pcc with values from ctx. Tokens with
-- no provided ctx value pass through as the literal placeholder so missing
-- data is obvious instead of silently zero.
local function applyActionPlaceholders(template, ctx)
	if not isstring(template) or template == "" then
		return ""
	end

	ctx = ctx or {}

	local function replace(token, fallback)
		local pattern = "%%%%" .. token
		template = string.gsub(template, pattern, function()
			local value = ctx[token]
			if value == nil then
				return fallback or ("%%" .. "%" .. token)
			end
			return tostring(value)
		end)
	end

	replace("pcc")
	replace("acc")
	replace("phc")
	replace("ahc")
	replace("pName")
	replace("dName")
	replace("cName")

	return template
end

local function emitAction(client, deckItem, key, ctx)
	if not SERVER or not IsValid(client) or not deckItem then
		return
	end

	local settings = getSettings(deckItem)
	if settings.actionTexts.enabled == false then
		return
	end

	local template = settings.actionTexts[key]
	if not isstring(template) or string.Trim(template) == "" then
		template = DEFAULT_ACTION_TEXTS[key]
	end

	if not isstring(template) or template == "" then
		return
	end

	ctx = ctx or {}
	ctx.pName = ctx.pName or (client.Name and client:Name()) or "they"
	ctx.dName = ctx.dName or (deckItem.GetName and deckItem:GetName()) or deckItem.name or "the deck"
	ctx.cName = ctx.cName or nil

	local text = applyActionPlaceholders(template, ctx)
	if text ~= "" then
		sendMeAction(client, text)
	end
end

local function addCardIDToDeck(deckItem, cardID, position)
	normalizeDeck(deckItem)
	local cards = getDeckCards(deckItem)

	if position == "top" then
		table.insert(cards, 1, cardID)
	else
		cards[#cards + 1] = cardID
	end

	setDeckCards(deckItem, cards)

	return #cards
end

-- Helix PerformInventoryAction removes the item whenever OnRun does not return false.
-- Never return true from a function that already called item:Remove() manually.
local function safeRemoveInventoryItem(item)
	if not item or not item.id then
		return false
	end

	local inv = item.invID and ix.item.inventories and ix.item.inventories[item.invID] or nil
	if inv and inv.GetItemByID and not inv:GetItemByID(item.id) then
		return false
	end

	item.player = nil
	item.entity = nil
	item:Remove()

	return true
end

local function storePlayingCardInDeck(deckItem, cardItem, position)
	if not deckItem or not cardItem or not cardItem.cardID then
		return false
	end

	if deckItem.id == cardItem.id then
		return false
	end

	addCardIDToDeck(deckItem, cardItem.cardID, position or "bottom")

	if not safeRemoveInventoryItem(cardItem) then
		return false
	end

	return true
end

local function sendDeckSearchData(client, deckItem, mode)
	if not SERVER then
		return
	end

	mode = mode or 0 -- 0 = true order, 1 = safe (alphabetical, no order shown)

	local cards = getDeckCards(deckItem)
	local payload = {}

	for index, cardID in ipairs(cards) do
		local def = getCardDef(cardID)
		payload[#payload + 1] = {
			order = index,
			id = cardID,
			name = def and def.name or cardID,
		}
	end

	if mode == 1 then
		-- Safe search: alphabetize so true order is not leaked to the client.
		table.sort(payload, function(a, b)
			local an = string.lower(a.name)
			local bn = string.lower(b.name)
			if an == bn then
				return a.id < b.id
			end
			return an < bn
		end)
	end

	net.Start(NET_SEARCH_DECK)
		net.WriteUInt(deckItem.id or 0, 32)
		net.WriteUInt(mode, 4)
		net.WriteUInt(#payload, 16)
		for _, row in ipairs(payload) do
			net.WriteUInt(row.order or 0, 16)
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

-- ----------------------------------------------------------------------------
-- Combine helpers
-- ----------------------------------------------------------------------------

local function findInventoryByItem(item)
	if not item then return nil end

	if item.invID and ix.item.inventories then
		local inv = ix.item.inventories[item.invID]
		if inv then return inv end
	end

	if IsValid(item.player) then
		local character = item.player:GetCharacter()
		if character then
			return character:GetInventory()
		end
	end

	return nil
end

-- Card → Card combine: create a brand new deck holding {dragged, target}.
local function createDeckFromTwoCards(target, dragged, client)
	if not SERVER then return false end
	if not target or not dragged then return false end
	if target.id == dragged.id then return false end
	if not target.cardID or not dragged.cardID then return false end

	local inventory = findInventoryByItem(target) or findInventoryByItem(dragged)
	if not inventory then return false end

	local deckCards = { dragged.cardID, target.cardID }
	local cardCountBefore = 0
	local handCountBefore = getHandCount(inventory, nil)

	-- inventory:Add seeds item.data with the passed table; OnInstanced will
	-- see cards already populated and skip the default 52-card fill.
	local addOk = inventory:Add(DECK_UID, 1, {
		cards = deckCards,
		deckInitialized = true,
		settings = deepCopy(DEFAULT_SETTINGS),
		weight = DECK_BASE_WEIGHT + (#deckCards * CARD_BASE_WEIGHT),
	})

	if addOk == false then
		if IsValid(client) then
			client:Notify("You do not have room for a new deck.")
		end
		return false
	end

	-- Cards are now logical entries on the new deck.
	safeRemoveInventoryItem(dragged)
	safeRemoveInventoryItem(target)

	if IsValid(client) then
		client:Notify("Created a new deck from two cards.")
		-- New deck has no item handle yet (inventory:Add returns coords, not the
		-- item). Send the default /me directly so the player gets feedback; the
		-- next interaction will go through emitAction with the real deck.
		local template = DEFAULT_ACTION_TEXTS.createDeckFromCards or ""
		if template ~= "" then
			local text = applyActionPlaceholders(template, {
				pcc = cardCountBefore,
				acc = #deckCards,
				phc = handCountBefore,
				ahc = getHandCount(inventory, nil),
				pName = client:Name(),
				dName = "Deck of Cards",
			})
			sendMeAction(client, text)
		end
	end

	return false
end

-- Deck → Deck combine: merge dragged deck's cards onto TOP of target deck.
local function mergeDeckIntoDeck(target, dragged, client)
	if not SERVER then return false end
	if not target or not dragged then return false end
	if target.id == dragged.id then return false end
	if target.uniqueID ~= DECK_UID or dragged.uniqueID ~= DECK_UID then return false end

	normalizeDeck(target)
	normalizeDeck(dragged)

	local targetCards = getDeckCards(target)
	local draggedCards = getDeckCards(dragged)
	local beforeCount = #targetCards

	-- Prepend dragged cards onto target (dragged cards become the new top).
	local combined = {}
	for _, id in ipairs(draggedCards) do
		combined[#combined + 1] = id
	end
	for _, id in ipairs(targetCards) do
		combined[#combined + 1] = id
	end

	setDeckCards(target, combined)
	safeRemoveInventoryItem(dragged)

	if IsValid(client) then
		local afterCount = #combined
		client:Notify(string.format("Merged %d cards into %s.", #draggedCards, target:GetName()))
		emitAction(client, target, "mergeDeck", {
			pcc = beforeCount,
			acc = afterCount,
			dName = target:GetName(),
		})
	end

	return false
end

-- ----------------------------------------------------------------------------
-- Item registration
-- ----------------------------------------------------------------------------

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

	-- Card → Card: drag one playing card onto another to spawn a new mini deck.
	item.functions.combine = {
		OnCanRun = function(target, data)
			local dragged = data and data[1] and ix.item.instances[data[1]]
			if not dragged then return false end
			-- Card → Deck is handled by the deck's combine; bail.
			if dragged.uniqueID == DECK_UID then return false end
			if dragged.isPlayingCard ~= true or not dragged.cardID then return false end
			return dragged.id ~= target.id
		end,
		OnRun = function(target, data)
			if CLIENT then return false end

			local dragged = data and data[1] and ix.item.instances[data[1]]
			if not dragged then return false end

			local client = target.player or dragged.player
			createDeckFromTwoCards(target, dragged, client)
			return false
		end,
	}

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

			local beforeDeck = #getDeckCards(deckItem)
			local beforeHand = getHandCount(inventory, deckItem)
			local cardName = def.name

			if not storePlayingCardInDeck(deckItem, cardItem, "bottom") then
				return false
			end

			normalizeDeck(deckItem)
			client:Notify(string.format("%s added to %s.", cardName, deckItem:GetName()))
			emitAction(client, deckItem, "storeInDeck", {
				pcc = beforeDeck,
				acc = #getDeckCards(deckItem),
				phc = beforeHand,
				ahc = getHandCount(inventory, deckItem),
				cName = cardName,
				dName = deckItem:GetName(),
			})
			-- Must be false: Helix removes the item again if OnRun returns true (can corrupt the whole inventory).
			return false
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

			if not istable(self:GetData("settings", nil)) then
				self:SetData("settings", deepCopy(DEFAULT_SETTINGS))
			end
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
			if #cards == 0 and not self:GetData("deckInitialized") then
				cards = getDefaultDeckCards()
			end

			local row = tooltip:AddRowAfter("description", "cardsCount")
			row:SetText(string.format("Cards in deck: %d", #cards))
			row:SetFont("ixSmallFont")
			row:SizeToContents()
		end
	end

	deckItem.functions = deckItem.functions or {}

	-- Combine: Card → Deck adds card to bottom; Deck → Deck merges decks.
	deckItem.functions.combine = {
		OnCanRun = function(target, data)
			local dragged = data and data[1] and ix.item.instances[data[1]]
			if not dragged then return false end
			if dragged.id == target.id then return false end

			if dragged.uniqueID == DECK_UID then
				return true
			end

			if dragged.isPlayingCard == true and dragged.cardID then
				return true
			end

			return false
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

			if dragged.uniqueID == DECK_UID then
				mergeDeckIntoDeck(target, dragged, client)
				return false
			end

			-- Card → Deck (existing behavior, now with action text).
			local beforeDeck = #getDeckCards(target)
			local inventory = findInventoryByItem(target) or findInventoryByItem(dragged)
			local beforeHand = inventory and getHandCount(inventory, target) or 0
			local cardName = dragged.cardID and (getCardDef(dragged.cardID) and getCardDef(dragged.cardID).name) or "Card"

			if storePlayingCardInDeck(target, dragged, "bottom") then
				normalizeDeck(target)
				if IsValid(client) then
					client:Notify(string.format("%s added to %s.", cardName, target:GetName()))
					emitAction(client, target, "storeInDeck", {
						pcc = beforeDeck,
						acc = #getDeckCards(target),
						phc = beforeHand,
						ahc = inventory and getHandCount(inventory, target) or 0,
						cName = cardName,
						dName = target:GetName(),
					})
				end
			end

			return false
		end,
	}

	-- ----- Draw verbs -------------------------------------------------------

	local function drawFromDeck(item, mode, dropToWorld)
		if CLIENT then return false end

		local client = item.player
		local character = IsValid(client) and client:GetCharacter() or nil
		local inventory = character and character:GetInventory() or nil
		if not inventory then return false end

		normalizeDeck(item)
		local cards = getDeckCards(item)
		if #cards <= 0 then
			client:Notify("This deck is empty.")
			return false
		end

		local index
		if mode == "top" then
			index = 1
		elseif mode == "bottom" then
			index = #cards
		else
			index = math.random(1, #cards)
		end

		local cardID = cards[index]
		local def = getCardDef(cardID)
		if not def then
			client:Notify("This deck has invalid card data.")
			return false
		end

		local beforeDeck = #cards
		local beforeHand = getHandCount(inventory, item)

		table.remove(cards, index)
		setDeckCards(item, cards)

		if dropToWorld then
			if not ix.item or not ix.item.Spawn then
				table.insert(cards, index, cardID)
				setDeckCards(item, cards)
				client:Notify("Could not drop the card.")
				return false
			end

			ix.item.Spawn(cardID, client, nil, nil, { sourceDeck = item.id })
		else
			local ok = inventory:Add(cardID, 1, { sourceDeck = item.id })

			if ok == false then
				table.insert(cards, index, cardID)
				setDeckCards(item, cards)
				client:Notify("You do not have room to draw a card.")
				return false
			end
		end

		local actionKey
		if dropToWorld then
			if mode == "top" then
				actionKey = "drawTopDrop"
			elseif mode == "bottom" then
				actionKey = "drawBottomDrop"
			else
				actionKey = "drawDrop"
			end
		elseif mode == "top" then
			actionKey = "drawTop"
		elseif mode == "bottom" then
			actionKey = "drawBottom"
		elseif mode == "random" then
			actionKey = "drawRandom"
		else
			actionKey = "drawCard"
		end

		if dropToWorld then
			client:Notify("Dropped: " .. def.name)
		else
			client:Notify("Drew: " .. def.name)
		end

		emitAction(client, item, actionKey, {
			pcc = beforeDeck,
			acc = #cards,
			phc = beforeHand,
			ahc = dropToWorld and beforeHand or getHandCount(inventory, item),
			cName = def.name,
			dName = item:GetName(),
		})

		return false
	end

	deckItem.functions.DrawCard = {
		name = "Draw Card",
		icon = "icon16/wand.png",
		OnRun = function(item)
			return drawFromDeck(item, "top")
		end,
		OnCanRun = function(item)
			if not canDeckVerbForMenu(item) then return false end
			return interactToggleAllows(item, "showDrawCard")
		end,
	}

	deckItem.functions.DrawDrop = {
		name = "Draw & Drop Card",
		icon = "icon16/world.png",
		OnRun = function(item)
			return drawFromDeck(item, "top", true)
		end,
		OnCanRun = function(item)
			if not canDeckVerbForMenu(item) then return false end
			return interactToggleAllows(item, "showDrawDrop")
		end,
	}

	deckItem.functions.DrawTop = {
		name = "Draw Card from Top",
		icon = "icon16/arrow_up.png",
		OnRun = function(item)
			return drawFromDeck(item, "top")
		end,
		OnCanRun = function(item)
			if not canDeckVerbForMenu(item) then return false end
			return interactToggleAllows(item, "showDrawTop")
		end,
	}

	deckItem.functions.DrawBottom = {
		name = "Draw Card from Bottom",
		icon = "icon16/arrow_down.png",
		OnRun = function(item)
			return drawFromDeck(item, "bottom")
		end,
		OnCanRun = function(item)
			if not canDeckVerbForMenu(item) then return false end
			return interactToggleAllows(item, "showDrawBottom")
		end,
	}

	deckItem.functions.DrawTopDrop = {
		name = "Draw Card from Top & Drop",
		icon = "icon16/world.png",
		OnRun = function(item)
			return drawFromDeck(item, "top", true)
		end,
		OnCanRun = function(item)
			if not canDeckVerbForMenu(item) then return false end
			return interactToggleAllows(item, "showDrawTopDrop")
		end,
	}

	deckItem.functions.DrawBottomDrop = {
		name = "Draw Card from Bottom & Drop",
		icon = "icon16/world.png",
		OnRun = function(item)
			return drawFromDeck(item, "bottom", true)
		end,
		OnCanRun = function(item)
			if not canDeckVerbForMenu(item) then return false end
			return interactToggleAllows(item, "showDrawBottomDrop")
		end,
	}

	deckItem.functions.DrawRandom = {
		name = "Draw Random Card",
		icon = "icon16/arrow_switch.png",
		OnRun = function(item)
			return drawFromDeck(item, "random")
		end,
		OnCanRun = function(item)
			if not canDeckVerbForMenu(item) then return false end
			return interactToggleAllows(item, "showDrawRandom")
		end,
	}

	-- ----- Shuffle ---------------------------------------------------------

	deckItem.functions.Shuffle = {
		name = "Shuffle Deck",
		icon = "icon16/arrow_refresh.png",
		OnRun = function(item)
			if CLIENT then return false end

			local client = item.player
			if not IsValid(client) then return false end

			normalizeDeck(item)
			local cards = getDeckCards(item)
			if #cards <= 1 then
				client:Notify("Nothing to shuffle.")
				return false
			end

			-- Fisher–Yates.
			for i = #cards, 2, -1 do
				local j = math.random(1, i)
				cards[i], cards[j] = cards[j], cards[i]
			end

			setDeckCards(item, cards)
			client:Notify("Shuffled the deck.")
			emitAction(client, item, "shuffle", {
				pcc = #cards,
				acc = #cards,
				dName = item:GetName(),
			})

			return false
		end,
		OnCanRun = function(item)
			if not canDeckVerbForMenu(item) then return false end
			return interactToggleAllows(item, "showShuffle")
		end,
	}

	-- ----- Return Hand to Top/Bottom ---------------------------------------

	local function returnHand(item, where)
		if CLIENT then return false end

		local client = item.player
		local character = IsValid(client) and client:GetCharacter() or nil
		local inventory = character and character:GetInventory() or nil
		if not inventory then return false end

		normalizeDeck(item)
		local cards = getDeckCards(item)
		local beforeDeck = #cards
		local hand = getPlayerHandCards(inventory, item)
		local beforeHand = #hand

		if beforeHand <= 0 then
			client:Notify("You do not have any matching loose cards to return.")
			return false
		end

		local toAdd = {}

		for _, invItem in ipairs(hand) do
			if invItem.id ~= item.id then
				toAdd[#toAdd + 1] = invItem.cardID
				safeRemoveInventoryItem(invItem)
			end
		end

		if where == "top" then
			-- Prepend in reverse so the first listed card ends up on top.
			for i = #toAdd, 1, -1 do
				table.insert(cards, 1, toAdd[i])
			end
		else
			for _, id in ipairs(toAdd) do
				cards[#cards + 1] = id
			end
		end

		setDeckCards(item, cards)

		local afterDeck = #cards
		local afterHand = getHandCount(inventory, item)
		client:Notify(string.format("Returned %d card(s) to the deck.", #toAdd))
		emitAction(client, item, where == "top" and "returnHandTop" or "returnHandBottom", {
			pcc = beforeDeck,
			acc = afterDeck,
			phc = beforeHand,
			ahc = afterHand,
			dName = item:GetName(),
		})

		return false
	end

	deckItem.functions.ReturnHandTop = {
		name = "Return Hand to Top",
		icon = "icon16/arrow_up.png",
		OnRun = function(item)
			return returnHand(item, "top")
		end,
		OnCanRun = function(item)
			if not canDeckVerbForMenu(item) then return false end
			return interactToggleAllows(item, "showReturnHandTop")
		end,
	}

	deckItem.functions.ReturnHandBottom = {
		name = "Return Hand to Bottom",
		icon = "icon16/arrow_down.png",
		OnRun = function(item)
			return returnHand(item, "bottom")
		end,
		OnCanRun = function(item)
			if not canDeckVerbForMenu(item) then return false end
			return interactToggleAllows(item, "showReturnHandBottom")
		end,
	}

	-- Back-compat alias for the original "Return Cards" verb (= Return Hand to Bottom).
	deckItem.functions.ReturnCards = {
		name = "Return Cards (Legacy)",
		icon = "icon16/arrow_refresh.png",
		OnRun = function(item)
			return returnHand(item, "bottom")
		end,
		OnCanRun = function()
			return false -- hidden by default; new verbs replace it.
		end,
	}

	-- ----- Return Cards to Top/Bottom (picker) -----------------------------

	local function openReturnPicker(item, where)
		if CLIENT then return false end

		local client = item.player
		local character = IsValid(client) and client:GetCharacter() or nil
		local inventory = character and character:GetInventory() or nil
		if not inventory then return false end

		local hand = getPlayerHandCards(inventory, item)
		if #hand <= 0 then
			client:Notify("You do not have any matching cards to return.")
			return false
		end

		local payload = {}
		for _, invItem in ipairs(hand) do
			local def = getCardDef(invItem.cardID)
			payload[#payload + 1] = {
				itemID = invItem.id,
				cardID = invItem.cardID,
				name = def and def.name or invItem.cardID,
			}
		end

		table.sort(payload, function(a, b)
			local an = string.lower(a.name)
			local bn = string.lower(b.name)
			if an == bn then return a.itemID < b.itemID end
			return an < bn
		end)

		net.Start(NET_OPEN_RETURN_PICKER)
			net.WriteUInt(item.id or 0, 32)
			net.WriteString(where or "top")
			net.WriteString(item:GetName() or "Deck")
			net.WriteUInt(#payload, 16)
			for _, row in ipairs(payload) do
				net.WriteUInt(row.itemID, 32)
				net.WriteString(row.cardID)
				net.WriteString(row.name)
			end
		net.Send(client)

		return false
	end

	deckItem.functions.ReturnCardsTop = {
		name = "Return Cards to Top",
		icon = "icon16/arrow_up.png",
		OnRun = function(item)
			return openReturnPicker(item, "top")
		end,
		OnClick = function(item)
			-- Server handles the actual UI open; client just lets the run fire.
			return true
		end,
		OnCanRun = function(item)
			if not canDeckVerbForMenu(item) then return false end
			return interactToggleAllows(item, "showReturnCardsTop")
		end,
	}

	deckItem.functions.ReturnCardsBottom = {
		name = "Return Cards to Bottom",
		icon = "icon16/arrow_down.png",
		OnRun = function(item)
			return openReturnPicker(item, "bottom")
		end,
		OnClick = function(item)
			return true
		end,
		OnCanRun = function(item)
			if not canDeckVerbForMenu(item) then return false end
			return interactToggleAllows(item, "showReturnCardsBottom")
		end,
	}

	-- ----- Search Deck (true order) ----------------------------------------

	deckItem.functions.SearchDeck = {
		name = "Search Deck",
		icon = "icon16/find.png",
		OnRun = function(item)
			if CLIENT then return false end

			local client = item.player
			if not IsValid(client) then return false end

			normalizeDeck(item)
			sendDeckSearchData(client, item, 0)

			emitAction(client, item, "searchDeck", {
				pcc = #getDeckCards(item),
				acc = #getDeckCards(item),
				dName = item:GetName(),
			})

			return false
		end,
		OnCanRun = function(item)
			if not canDeckVerbForMenu(item) then return false end
			return interactToggleAllows(item, "showSearch")
		end,
	}

	-- ----- Safe Search Deck (alphabetical only) ----------------------------

	deckItem.functions.SafeSearchDeck = {
		name = "Safe Search Deck",
		icon = "icon16/zoom.png",
		OnRun = function(item)
			if CLIENT then return false end

			local client = item.player
			if not IsValid(client) then return false end

			normalizeDeck(item)
			sendDeckSearchData(client, item, 1)

			emitAction(client, item, "safeSearch", {
				pcc = #getDeckCards(item),
				acc = #getDeckCards(item),
				dName = item:GetName(),
			})

			return false
		end,
		OnCanRun = function(item)
			if not canDeckVerbForMenu(item) then return false end
			return interactToggleAllows(item, "showSafeSearch")
		end,
	}

	-- ----- Delete Empty Deck -----------------------------------------------

	deckItem.functions.DeleteEmptyDeck = {
		name = "Delete Empty Deck",
		icon = "icon16/bin_closed.png",
		OnRun = function(item)
			if CLIENT then return false end

			local client = item.player
			local cards = getDeckCards(item)
			if #cards > 0 then
				if IsValid(client) then
					client:Notify("Deck is not empty.")
				end
				return false
			end

			if IsValid(client) then
				emitAction(client, item, "deleteEmptyDeck", {
					pcc = 0, acc = 0,
					dName = item:GetName(),
				})
			end

			return true -- destroys the item
		end,
		OnCanRun = function(item)
			local cards = getDeckCards(item)
			if #cards ~= 0 then return false end
			return canDeckVerbForMenu(item)
		end,
	}

	-- ----- Edit Name / Description (inventory only) ------------------------

	deckItem.functions.EditName = {
		name = "Edit Name",
		icon = "icon16/tag_blue_edit.png",
		OnClick = function(item)
			if not CLIENT then return false end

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
		OnRun = function() return false end,
		OnCanRun = function(item)
			if not canRunDeckInventoryOnly(item) then return false end
			return interactToggleAllows(item, "showEditName")
		end,
	}

	deckItem.functions.EditDescription = {
		name = "Edit Description",
		icon = "icon16/note_edit.png",
		OnClick = function(item)
			if not CLIENT then return false end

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
		OnRun = function() return false end,
		OnCanRun = function(item)
			if not canRunDeckInventoryOnly(item) then return false end
			return interactToggleAllows(item, "showEditDescription")
		end,
	}

	-- ----- Deck Settings (inventory only) ----------------------------------

	deckItem.functions.DeckSettings = {
		name = "Deck Settings",
		icon = "icon16/cog.png",
		OnClick = function(item)
			if not CLIENT then return false end

			if IsValid(ix.gui and ix.gui.cardsDeckSettings) then
				ix.gui.cardsDeckSettings:Remove()
			end

			local settings = mergeSettings(item:GetData("settings", nil))
			ix.cards.OpenSettingsFrame(item.id, item:GetName(), settings)

			return false
		end,
		OnRun = function() return false end,
		OnCanRun = canRunDeckInventoryOnly,
	}
end

-- ----------------------------------------------------------------------------
-- Registration entry points
-- ----------------------------------------------------------------------------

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

-- ----------------------------------------------------------------------------
-- Server net handlers
-- ----------------------------------------------------------------------------

if SERVER then
	util.AddNetworkString(NET_SEARCH_DECK)
	util.AddNetworkString(NET_REMOVE_CARD)
	util.AddNetworkString(NET_EDIT_DECK_NAME)
	util.AddNetworkString(NET_EDIT_DECK_DESC)
	util.AddNetworkString(NET_OPEN_SETTINGS)
	util.AddNetworkString(NET_SAVE_SETTINGS)
	util.AddNetworkString(NET_OPEN_RETURN_PICKER)
	util.AddNetworkString(NET_SUBMIT_RETURN_PICKER)

	net.Receive(NET_REMOVE_CARD, function(_, client)
		local deckItemID = net.ReadUInt(32)
		local cardID = net.ReadString()
		local searchMode = net.ReadUInt(4)
		if searchMode ~= 1 then searchMode = 0 end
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
			sendDeckSearchData(client, deckItem, searchMode)
			return
		end

		local cardDef = getCardDef(cardID)
		if not cardDef then
			client:Notify("Could not remove unknown card type.")
			return
		end

		local added = inventory:Add(cardID, 1, { sourceDeck = deckItem.id })
		if added == false then
			client:Notify("You do not have enough inventory space.")
			return
		end

		table.remove(cards, removeIndex)
		setDeckCards(deckItem, cards)
		sendDeckSearchData(client, deckItem, searchMode)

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

	net.Receive(NET_SAVE_SETTINGS, function(_, client)
		local deckItemID = net.ReadUInt(32)
		local raw = net.ReadTable()

		local character = IsValid(client) and client:GetCharacter() or nil
		local inventory = character and character:GetInventory() or nil
		local deckItem = getDeckInInventoryByItemID(inventory, deckItemID)
		if not deckItem then
			return
		end

		setSettings(deckItem, raw)
		client:Notify("Deck settings saved.")
	end)

	net.Receive(NET_SUBMIT_RETURN_PICKER, function(_, client)
		local deckItemID = net.ReadUInt(32)
		local where = net.ReadString()
		local count = net.ReadUInt(16)
		local orderedItemIDs = {}
		for i = 1, count do
			orderedItemIDs[#orderedItemIDs + 1] = net.ReadUInt(32)
		end

		if where ~= "top" and where ~= "bottom" then
			where = "top"
		end

		local character = IsValid(client) and client:GetCharacter() or nil
		local inventory = character and character:GetInventory() or nil
		local deckItem = getDeckInInventoryByItemID(inventory, deckItemID)
		if not deckItem then return end

		normalizeDeck(deckItem)
		local cards = getDeckCards(deckItem)
		local beforeDeck = #cards
		local beforeHand = getHandCount(inventory, deckItem)

		local settings = getSettings(deckItem)
		local sourceFilter = settings.onlyReturnSourceCards == true and deckItem.id or nil

		local toAdd = {}
		local seen = {}
		for _, id in ipairs(orderedItemIDs) do
			if not seen[id] then
				seen[id] = true
				local invItem = inventory:GetItemByID(id)
				if invItem and invItem.isPlayingCard == true and invItem.cardID then
					if not sourceFilter or tonumber(invItem:GetData("sourceDeck", 0)) == sourceFilter then
						toAdd[#toAdd + 1] = { id = id, cardID = invItem.cardID, ref = invItem }
					end
				end
			end
		end

		if #toAdd <= 0 then
			client:Notify("No valid cards selected.")
			return
		end

		for _, entry in ipairs(toAdd) do
			safeRemoveInventoryItem(entry.ref)
		end

		if where == "top" then
			for i = #toAdd, 1, -1 do
				table.insert(cards, 1, toAdd[i].cardID)
			end
		else
			for _, entry in ipairs(toAdd) do
				cards[#cards + 1] = entry.cardID
			end
		end

		setDeckCards(deckItem, cards)

		local afterDeck = #cards
		client:Notify(string.format("Returned %d card(s) %s the deck.", #toAdd, where == "top" and "to the top of" or "to the bottom of"))
		emitAction(client, deckItem, where == "top" and "returnCardsTop" or "returnCardsBottom", {
			pcc = beforeDeck,
			acc = afterDeck,
			phc = beforeHand,
			ahc = getHandCount(inventory, deckItem),
			dName = deckItem:GetName(),
		})
	end)
end

-- ----------------------------------------------------------------------------
-- Client UI
-- ----------------------------------------------------------------------------

if CLIENT then
	local FALLBACK_ITEMFORGE_THEME = {
		frameBg = Color(28, 30, 36, 250),
		frameTitle = Color(240, 242, 248),
		frameRadius = 12,
		framePadding = 24,
		contentBg = Color(32, 35, 42, 255),
		contentRadius = 10,
		cardBg = Color(40, 44, 52, 255),
		btnPrimary = Color(52, 120, 200, 255),
		btnPrimaryHover = Color(62, 140, 220, 255),
		btnText = Color(255, 255, 255),
		btnRadius = 8,
		tabIdle = Color(60, 64, 76, 255),
		tabHover = Color(72, 76, 90, 255),
		tabText = Color(220, 224, 232),
		listHeaderBg = Color(50, 54, 64, 255),
		listHeaderSeparator = Color(60, 64, 76, 255),
		listText = Color(230, 232, 240),
		listTextDim = Color(160, 164, 176),
		listRowHover = Color(58, 62, 74, 255),
		inputBg = Color(24, 26, 32, 255),
		inputBorder = Color(70, 74, 88, 255),
		inputFocus = Color(52, 100, 180, 200),
		inputText = Color(240, 242, 248),
		inputPlaceholder = Color(120, 124, 140),
		inputRadius = 6,
		fontTitle = "ixSubTitleFont",
		fontSmall = "ixSmallFont",
	}

	local function cardsForgeTheme()
		if ix.itemforge and ix.itemforge.GetTheme then
			return ix.itemforge.GetTheme()
		end
		return FALLBACK_ITEMFORGE_THEME
	end

	local function cardsForgeScale()
		if ix.itemforge and ix.itemforge.Scale then
			return ix.itemforge.Scale()
		end
		return math.min(ScrW() / 1920, ScrH() / 1080, 1)
	end

	local function cardsForgeRefreshTheme()
		if ix.itemforge and ix.itemforge.LoadTheme then
			ix.itemforge.LoadTheme()
		end
	end

	-- Haven's lang menu binary checkbox (unchecked = tri 0, checked = tri 3; no partial tiers).
	local function paintLangMenuBinCheck(me, w, h, checked, th)
		local pad = 2
		local x, y, cw, ch = pad, pad, w - pad * 2, h - pad * 2
		local cx, cy = x + cw * 0.5, y + ch * 0.5
		local border = Color(78, 82, 96, 255)

		if not checked then
			draw.RoundedBox(5, x, y, cw, ch, th.inputBg or Color(24, 26, 32, 255))
			surface.SetDrawColor(border)
			surface.DrawOutlinedRect(x, y, cw, ch, 1)
		else
			draw.RoundedBox(5, x, y, cw, ch, Color(28, 48, 34, 255))
			surface.SetDrawColor(120, 210, 140, 255)
			surface.DrawOutlinedRect(x, y, cw, ch, 1)
			draw.SimpleText("✓", th.fontSmall or "ixSmallFont", cx, cy + 1, Color(200, 255, 212, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
	end

	local function styleCardsDialogClose(frame, theme, scale)
		timer.Simple(0, function()
			if not IsValid(frame) then return end
			if IsValid(frame.lblTitle) then
				frame.lblTitle:SetVisible(false)
			end
			local btn = frame.btnClose
			if not IsValid(btn) then return end
			theme = theme or cardsForgeTheme()
			scale = scale or cardsForgeScale()
			btn:SetText("")
			if btn.SetPaintBackground then btn:SetPaintBackground(false) end
			local bg = theme.frameBg or Color(28, 30, 36, 250)
			local idle = Color(math.min(255, bg.r + 28), math.min(255, bg.g + 28), math.min(255, bg.b + 32), 220)
			local hov = Color(math.min(255, idle.r + 20), math.min(255, idle.g + 20), math.min(255, idle.b + 20), 255)
			btn.Paint = function(s, w, h)
				local c = s:IsHovered() and hov or idle
				draw.RoundedBox(4 * scale, 0, 0, w, h, c)
				draw.SimpleText("×", theme.fontTitle or "ixSubTitleFont", w / 2, h / 2 - 1, Color(230, 232, 238), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			end
		end)
	end

	-- Itemforge dialog chrome — theme captured once per frame (no per-frame lookups).
	local function paintCardsForgeDialog(frame, title, theme, scale)
		theme = theme or cardsForgeTheme()
		scale = scale or cardsForgeScale()
		frame:SetTitle("")
		if IsValid(frame.lblTitle) then
			frame.lblTitle:SetVisible(false)
		end
		frame._cardsForgeDlgTitle = title or ""
		local titleFont = theme.fontTitle or "ixSubTitleFont"
		local pad = math.floor((theme.framePadding or 24) * scale * 0.55)
		local headerH = math.floor(44 * scale)
		local r = (theme.frameRadius or 12) * scale
		frame.Paint = function(s, w, h)
			local bg = theme.frameBg or Color(28, 30, 36, 250)
			draw.RoundedBox(r, 0, 0, w, h, bg)
			draw.RoundedBoxEx(math.min(r, 12), 0, 0, w, headerH, Color(14, 16, 24, 255), true, true, false, false)
			surface.SetDrawColor(0, 0, 0, 120)
			surface.DrawRect(0, headerH - 1, w, 1)
			draw.SimpleText(s._cardsForgeDlgTitle or "", titleFont, pad, math.floor(headerH * 0.5), theme.frameTitle or color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
		styleCardsDialogClose(frame, theme, scale)
	end

	local function styleForgeTextEntry(ent, theme, scale)
		theme = theme or cardsForgeTheme()
		scale = scale or cardsForgeScale()
		ent:SetFont(theme.fontSmall or "ixSmallFont")
		ent.Paint = function(s, w, h)
			local bg = theme.inputBg or Color(24, 26, 32)
			local border = theme.inputBorder or Color(70, 74, 88)
			if s:IsEditing() or s:IsHovered() then
				border = theme.inputFocus or Color(52, 100, 180, 200)
			end
			local rad = (theme.inputRadius or 6) * scale
			draw.RoundedBox(rad, 0, 0, w, h, bg)
			draw.RoundedBox(rad, 0, 0, w, h, Color(border.r, border.g, border.b, 80))
			s:DrawTextEntryText(theme.inputText or color_white, theme.inputFocus or color_white, theme.inputPlaceholder or Color(120, 124, 140))
		end
	end

	local function styleForgeButton(btn, kind, theme, scale)
		kind = kind or "primary"
		theme = theme or cardsForgeTheme()
		scale = scale or cardsForgeScale()
		local r = math.max(3, math.floor((theme.btnRadius or 8) * scale))
		local fontS = theme.fontSmall or "ixSmallFont"
		local label = btn:GetText() or ""
		btn:SetText("")
		btn:SetFont(fontS)
		if btn.SetPaintBackground then btn:SetPaintBackground(false) end
		if btn.SetDepressSound then
			btn:SetDepressSound("")
		end
		btn.Paint = function(s, w, h)
			local col, hov, txt
			if kind == "secondary" then
				col = theme.tabIdle or theme.listHeaderBg or Color(60, 64, 76)
				hov = theme.tabHover or theme.listRowHover or Color(72, 76, 90)
				txt = theme.tabText or theme.listText or color_white
			else
				col = theme.btnPrimary or Color(52, 120, 200)
				hov = theme.btnPrimaryHover or Color(62, 140, 220)
				txt = theme.btnText or color_white
			end
			local c = s:IsHovered() and hov or col
			draw.RoundedBox(r, 0, 0, w, h, c)
			if label ~= "" then
				draw.SimpleText(label, fontS, w / 2, h / 2, txt, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			end
		end
	end

	-- Haven's Languages /langmenu checkbox (on/off only).
	local function createLangMenuToggle(parent, theme, scale, initialOn)
		theme = theme or cardsForgeTheme()
		scale = scale or cardsForgeScale()
		local boxSize = math.max(20, math.floor(22 * scale))
		local btn = parent:Add("DButton")
		btn:SetText("")
		btn:SetSize(boxSize, boxSize)
		if btn.SetPaintBackground then btn:SetPaintBackground(false) end
		btn._ixChecked = initialOn and true or false
		btn.GetChecked = function(s)
			return s._ixChecked
		end
		btn.SetChecked = function(s, on)
			s._ixChecked = on and true or false
		end
		btn.Paint = function(s, w, h)
			paintLangMenuBinCheck(s, w, h, s._ixChecked, theme)
		end
		btn.DoClick = function(s)
			s:SetChecked(not s:GetChecked())
		end
		return btn
	end

	local function paintCategoryBand(parent, label, theme, scale)
		theme = theme or cardsForgeTheme()
		scale = scale or cardsForgeScale()
		local band = parent:Add("DPanel")
		band:Dock(TOP)
		band:SetTall(math.max(26, math.floor(28 * scale)))
		band:DockMargin(0, math.floor(8 * scale), 0, math.floor(4 * scale))
		local fontS = theme.fontSmall or "ixSmallFont"
		band.Paint = function(s, w, h)
			local bg = theme.listHeaderBg or Color(50, 54, 64, 255)
			draw.RoundedBox(4, 0, 0, w, h, bg)
			draw.SimpleText(label, fontS, math.floor(10 * scale), h / 2, theme.listText or color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
		return band
	end

	-- ----- Search Deck receiver ------------------------------------------------

	net.Receive(NET_SEARCH_DECK, function()
		cardsForgeRefreshTheme()
		local theme = cardsForgeTheme()
		local scale = cardsForgeScale()
		local fontS = theme.fontSmall or "ixSmallFont"
		local rowBg = theme.contentBg or Color(32, 35, 42, 255)

		local deckItemID = net.ReadUInt(32)
		local mode = net.ReadUInt(4)
		local count = net.ReadUInt(16)
		local rows = {}

		for i = 1, count do
			rows[#rows + 1] = {
				order = net.ReadUInt(16),
				id = net.ReadString(),
				name = net.ReadString(),
			}
		end

		if IsValid(ix.gui and ix.gui.cardsDeckSearch) then
			ix.gui.cardsDeckSearch:Remove()
		end

		local frame = vgui.Create("DFrame")
		frame:SetSize(math.floor(560 * scale), math.floor(600 * scale))
		frame:Center()
		paintCardsForgeDialog(frame, mode == 1 and "Safe Search Deck" or "Search Deck", theme, scale)
		frame:MakePopup()
		ix.gui.cardsDeckSearch = frame

		local pad = frame:Add("DPanel")
		pad:Dock(FILL)
		pad:DockMargin(math.floor(8 * scale), math.floor(44 * scale), math.floor(8 * scale), math.floor(8 * scale))
		pad.Paint = function() end

		local search = pad:Add("DTextEntry")
		search:Dock(TOP)
		search:SetTall(math.floor(30 * scale))
		search:SetPlaceholderText("Search cards...")
		styleForgeTextEntry(search, theme, scale)

		local list = pad:Add("DScrollPanel")
		list:Dock(FILL)
		list:DockMargin(0, math.floor(6 * scale), 0, 0)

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
					line:SetTall(math.floor(30 * scale))
					line:DockMargin(0, 0, 0, math.floor(4 * scale))
					line.Paint = function(s, w, h)
						draw.RoundedBox(4, 0, 0, w, h, rowBg)
					end

					local label = line:Add("DLabel")
					label:Dock(LEFT)
					label:DockMargin(math.floor(8 * scale), 0, 0, 0)
					label:SetWide(math.floor(360 * scale))
					if mode == 0 then
						label:SetText(string.format("%d. %s", row.order or 0, row.name))
					else
						label:SetText(row.name)
					end
					label:SetContentAlignment(4)
					label:SetFont(fontS)
					label:SetTextColor(theme.listText or color_white)

					local button = line:Add("DButton")
					button:Dock(RIGHT)
					button:SetWide(math.floor(120 * scale))
					button:DockMargin(0, math.floor(3 * scale), math.floor(4 * scale), math.floor(3 * scale))
					button:SetText("Remove Card")
					styleForgeButton(button, "primary", theme, scale)
					button.DoClick = function()
						net.Start(NET_REMOVE_CARD)
							net.WriteUInt(deckItemID, 32)
							net.WriteString(row.id)
							net.WriteUInt(mode, 4)
						net.SendToServer()
					end
				end
			end

			if shown == 0 then
				local empty = list:Add("DLabel")
				empty:Dock(TOP)
				empty:DockMargin(math.floor(8 * scale), math.floor(6 * scale), 0, 0)
				empty:SetText("No matching cards.")
				empty:SetFont(fontS)
				empty:SetTextColor(theme.listTextDim or Color(160, 164, 176))
				empty:SizeToContents()
			end
		end

		search.OnValueChange = function()
			buildRows()
		end

		buildRows()
	end)

	-- ----- Return Cards picker ------------------------------------------------

	net.Receive(NET_OPEN_RETURN_PICKER, function()
		cardsForgeRefreshTheme()
		local theme = cardsForgeTheme()
		local scale = cardsForgeScale()
		local fontS = theme.fontSmall or "ixSmallFont"

		local deckID = net.ReadUInt(32)
		local where = net.ReadString()
		local deckName = net.ReadString()
		local count = net.ReadUInt(16)

		local candidates = {}
		for i = 1, count do
			candidates[#candidates + 1] = {
				itemID = net.ReadUInt(32),
				cardID = net.ReadString(),
				name = net.ReadString(),
			}
		end

		if IsValid(ix.gui and ix.gui.cardsReturnPicker) then
			ix.gui.cardsReturnPicker:Remove()
		end

		local frame = vgui.Create("DFrame")
		frame:SetSize(math.floor(640 * scale), math.floor(540 * scale))
		frame:Center()
		paintCardsForgeDialog(frame, string.format("Return Cards to %s: %s", where == "top" and "Top" or "Bottom", deckName), theme, scale)
		frame:MakePopup()
		ix.gui.cardsReturnPicker = frame

		local pad = frame:Add("DPanel")
		pad:Dock(FILL)
		pad:DockMargin(math.floor(8 * scale), math.floor(44 * scale), math.floor(8 * scale), math.floor(8 * scale))
		pad.Paint = function() end

		local intro = pad:Add("DLabel")
		intro:Dock(TOP)
		intro:DockMargin(0, 0, 0, math.floor(4 * scale))
		intro:SetText("Order matters! The first card you add becomes the topmost card placed.")
		intro:SetFont(fontS)
		intro:SetTextColor(theme.listText or color_white)
		intro:SizeToContents()

		local rowsHost = pad:Add("DScrollPanel")
		rowsHost:Dock(FILL)
		rowsHost:DockMargin(0, math.floor(4 * scale), 0, math.floor(4 * scale))

		local rowStates = {}
		local pickerRefreshing = false

		local function selectedSet()
			local set = {}
			for _, st in ipairs(rowStates) do
				if st.itemID then set[st.itemID] = true end
			end
			return set
		end

		local function populateCombo(state)
			if not IsValid(state.combo) then return end

			local combo = state.combo
			combo:Clear()
			combo:SetValue("Select a card...")

			local selected = selectedSet()

			for _, cand in ipairs(candidates) do
				if not selected[cand.itemID] or cand.itemID == state.itemID then
					combo:AddChoice(cand.name, cand.itemID, cand.itemID == state.itemID)
				end
			end
		end

		local function refresh()
			if pickerRefreshing then return end
			pickerRefreshing = true
			for _, st in ipairs(rowStates) do
				populateCombo(st)
			end
			pickerRefreshing = false
		end

		local function addRow()
			if #rowStates >= #candidates then return end

			local row = rowsHost:Add("DPanel")
			row:Dock(TOP)
			row:SetTall(math.floor(28 * scale))
			row:DockMargin(0, 0, 0, math.floor(4 * scale))
			row.Paint = function() end

			local combo = row:Add("DComboBox")
			combo:Dock(FILL)
			combo:SetSortItems(false)
			combo:SetFont(fontS)

			local remove = row:Add("DButton")
			remove:Dock(RIGHT)
			remove:SetWide(math.floor(28 * scale))
			remove:SetText("x")
			remove:DockMargin(math.floor(4 * scale), 0, 0, 0)
			styleForgeButton(remove, "secondary", theme, scale)

			local state = { row = row, combo = combo, itemID = nil }

			combo.OnSelect = function(_, _, _, data)
				if pickerRefreshing then return end
				local id = tonumber(data)
				if state.itemID == id then return end
				state.itemID = id
				refresh()
			end

			remove.DoClick = function()
				for idx, st in ipairs(rowStates) do
					if st.row == row then
						table.remove(rowStates, idx)
						break
					end
				end
				row:Remove()
				refresh()
			end

			rowStates[#rowStates + 1] = state
			pickerRefreshing = true
			populateCombo(state)
			pickerRefreshing = false
		end

		local controls = pad:Add("DPanel")
		controls:Dock(BOTTOM)
		controls:SetTall(math.floor(32 * scale))
		controls:DockMargin(0, math.floor(4 * scale), 0, 0)
		controls.Paint = function() end

		local addBtn = controls:Add("DButton")
		addBtn:Dock(LEFT)
		addBtn:SetWide(math.floor(120 * scale))
		addBtn:SetText("Add Card")
		styleForgeButton(addBtn, "secondary", theme, scale)
		addBtn.DoClick = function() addRow() end

		local submit = controls:Add("DButton")
		submit:Dock(RIGHT)
		submit:SetWide(math.floor(180 * scale))
		submit:SetText("Return Selected Cards")
		styleForgeButton(submit, "primary", theme, scale)
		submit.DoClick = function()
			local ordered = {}
			for _, st in ipairs(rowStates) do
				if st.itemID then ordered[#ordered + 1] = st.itemID end
			end

			if #ordered == 0 then
				LocalPlayer():Notify("Add at least one card.")
				return
			end

			net.Start(NET_SUBMIT_RETURN_PICKER)
				net.WriteUInt(deckID, 32)
				net.WriteString(where)
				net.WriteUInt(#ordered, 16)
				for _, id in ipairs(ordered) do
					net.WriteUInt(id, 32)
				end
			net.SendToServer()

			frame:Close()
		end

		addRow()
	end)

	-- ----- Deck Settings frame -------------------------------------------------

	function ix.cards.OpenSettingsFrame(deckID, deckName, settings)
		if IsValid(ix.gui and ix.gui.cardsDeckSettings) then
			ix.gui.cardsDeckSettings:Remove()
		end

		cardsForgeRefreshTheme()
		local theme = cardsForgeTheme()
		local scale = cardsForgeScale()
		local fontS = theme.fontSmall or "ixSmallFont"

		settings = mergeSettings(settings)

		local frame = vgui.Create("DFrame")
		frame:SetSize(math.floor(620 * scale), math.floor(760 * scale))
		frame:Center()
		paintCardsForgeDialog(frame, "Deck Settings: " .. (deckName or "Deck"), theme, scale)
		frame:MakePopup()
		ix.gui.cardsDeckSettings = frame

		local footer = frame:Add("DPanel")
		footer:Dock(BOTTOM)
		footer:SetTall(math.floor(40 * scale))
		footer:DockMargin(math.floor(8 * scale), 0, math.floor(8 * scale), math.floor(8 * scale))
		footer.Paint = function() end

		local pad = frame:Add("DPanel")
		pad:Dock(FILL)
		pad:DockMargin(math.floor(8 * scale), math.floor(44 * scale), math.floor(8 * scale), math.floor(8 * scale))
		pad.Paint = function() end

		local scroll = pad:Add("DScrollPanel")
		scroll:Dock(FILL)
		scroll:DockMargin(0, 0, 0, 0)

		local interactChecks = {}
		local actionChecksEnabled
		local actionEntries = {}
		local onlyReturnSourceCheck

		local function addRow(parent, label, controlSetup)
			local row = parent:Add("DPanel")
			row:Dock(TOP)
			row:SetTall(math.floor(32 * scale))
			row:DockMargin(0, 0, 0, math.floor(4 * scale))
			row.Paint = function(s, w, h)
				draw.RoundedBox(4, 0, 0, w, h, theme.cardBg or Color(40, 44, 52, 255))
			end

			local lbl = row:Add("DLabel")
			lbl:Dock(LEFT)
			lbl:SetWide(math.floor(340 * scale))
			lbl:DockMargin(math.floor(10 * scale), 0, math.floor(8 * scale), 0)
			lbl:SetContentAlignment(4)
			lbl:SetText(label)
			lbl:SetTextColor(theme.listText or color_white)
			lbl:SetFont(fontS)

			local control = controlSetup(row)
			return row, control
		end

		paintCategoryBand(scroll, "General", theme, scale)
		do
			local _, check = addRow(scroll, "Only Return Source Cards?", function(host)
				local c = createLangMenuToggle(host, theme, scale, settings.onlyReturnSourceCards == true)
				c:Dock(RIGHT)
				c:DockMargin(0, math.max(0, math.floor((32 * scale - c:GetTall()) / 2)), math.floor(10 * scale), math.max(0, math.floor((32 * scale - c:GetTall()) / 2)))
				return c
			end)
			onlyReturnSourceCheck = check
		end

		paintCategoryBand(scroll, "Interact In-World Settings", theme, scale)

		for _, entry in ipairs(INTERACT_TOGGLES) do
			local _, check = addRow(scroll, entry.label, function(host)
				local c = createLangMenuToggle(host, theme, scale, settings.interact[entry.key] == true)
				c:Dock(RIGHT)
				c:DockMargin(0, math.max(0, math.floor((32 * scale - c:GetTall()) / 2)), math.floor(10 * scale), math.max(0, math.floor((32 * scale - c:GetTall()) / 2)))
				return c
			end)
			interactChecks[entry.key] = check
		end

		paintCategoryBand(scroll, "Action Text", theme, scale)

		do
			local _, check = addRow(scroll, "Send Action Texts for this Deck?", function(host)
				local c = createLangMenuToggle(host, theme, scale, settings.actionTexts.enabled ~= false)
				c:Dock(RIGHT)
				c:DockMargin(0, math.max(0, math.floor((32 * scale - c:GetTall()) / 2)), math.floor(10 * scale), math.max(0, math.floor((32 * scale - c:GetTall()) / 2)))
				return c
			end)
			actionChecksEnabled = check
		end

		do
			local help = scroll:Add("DLabel")
			help:Dock(TOP)
			help:DockMargin(math.floor(8 * scale), math.floor(2 * scale), math.floor(8 * scale), math.floor(8 * scale))
			help:SetWrap(true)
			help:SetAutoStretchVertical(true)
			help:SetText("Placeholders: %%pcc (pre card count) | %%acc (after card count) | %%phc (pre hand count) | %%ahc (after hand count) | %%pName (player) | %%dName (deck) | %%cName (card)")
			help:SetTextColor(theme.listTextDim or Color(160, 164, 176))
			help:SetFont(fontS)
		end

		for _, entry in ipairs(ACTION_TEXT_FIELDS) do
			local row = scroll:Add("DPanel")
			row:Dock(TOP)
			row:SetTall(math.floor(56 * scale))
			row:DockMargin(0, 0, 0, math.floor(4 * scale))
			row.Paint = function(s, w, h)
				draw.RoundedBox(4, 0, 0, w, h, theme.cardBg or Color(40, 44, 52, 255))
			end

			local lbl = row:Add("DLabel")
			lbl:Dock(TOP)
			lbl:SetTall(math.floor(20 * scale))
			lbl:DockMargin(math.floor(10 * scale), math.floor(4 * scale), math.floor(10 * scale), 0)
			lbl:SetText(entry.label)
			lbl:SetTextColor(theme.listText or color_white)
			lbl:SetFont(fontS)

			local bottom = row:Add("DPanel")
			bottom:Dock(FILL)
			bottom:DockMargin(math.floor(10 * scale), 0, math.floor(10 * scale), math.floor(6 * scale))
			bottom.Paint = function() end

			local resetBtn = bottom:Add("DButton")
			resetBtn:Dock(RIGHT)
			resetBtn:SetWide(math.floor(64 * scale))
			resetBtn:DockMargin(math.floor(6 * scale), 0, 0, 0)
			resetBtn:SetText("Reset")
			styleForgeButton(resetBtn, "secondary", theme, scale)

			local entryField = bottom:Add("DTextEntry")
			entryField:Dock(FILL)
			entryField:SetText(settings.actionTexts[entry.key] or DEFAULT_ACTION_TEXTS[entry.key] or "")
			styleForgeTextEntry(entryField, theme, scale)

			resetBtn.DoClick = function()
				entryField:SetText(DEFAULT_ACTION_TEXTS[entry.key] or "")
			end

			actionEntries[entry.key] = entryField
		end

		local save = footer:Add("DButton")
		save:Dock(RIGHT)
		save:SetWide(math.floor(160 * scale))
		save:SetText("Save Settings")
		styleForgeButton(save, "primary", theme, scale)
		save.DoClick = function()
			local payload = {
				onlyReturnSourceCards = onlyReturnSourceCheck:GetChecked() == true,
				interact = {},
				actionTexts = {
					enabled = actionChecksEnabled:GetChecked() == true,
				},
			}

			for key, c in pairs(interactChecks) do
				payload.interact[key] = c:GetChecked() == true
			end

			for key, entryField in pairs(actionEntries) do
				payload.actionTexts[key] = entryField:GetValue() or ""
			end

			net.Start(NET_SAVE_SETTINGS)
				net.WriteUInt(deckID, 32)
				net.WriteTable(payload)
			net.SendToServer()

			frame:Close()
		end

		local cancel = footer:Add("DButton")
		cancel:Dock(RIGHT)
		cancel:SetWide(math.floor(120 * scale))
		cancel:DockMargin(0, 0, math.floor(8 * scale), 0)
		cancel:SetText("Cancel")
		styleForgeButton(cancel, "secondary", theme, scale)
		cancel.DoClick = function()
			frame:Close()
		end
	end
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
