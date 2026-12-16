ix.supply = ix.supply or {}

ix.supply.RESTOCK_RANGE = 500
ix.supply.RESTOCK_RANGE_SQR = ix.supply.RESTOCK_RANGE * ix.supply.RESTOCK_RANGE
ix.supply.SECONDS_PER_RM = 5
ix.supply.MAX_RESTOCK_DURATION = 120
ix.supply.MOVE_CANCEL_DIST = 4
ix.supply.MOVE_CANCEL_DIST_SQR = ix.supply.MOVE_CANCEL_DIST * ix.supply.MOVE_CANCEL_DIST

function ix.supply.GetRestockOrigin(item)
	if (!item) then
		return
	end

	if (IsValid(item.entity)) then
		return item.entity:GetPos()
	end

	local client = item.player

	if (IsValid(client)) then
		return client:GetPos()
	end

	if (CLIENT) then
		local localClient = LocalPlayer()

		if (IsValid(localClient)) then
			return localClient:GetPos()
		end
	end
end

function ix.supply.FindNearestVendor(origin)
	if (!origin) then
		return
	end

	local nearest
	local nearestDistSqr

	for _, ent in ipairs(ents.FindByClass("ix_vendor")) do
		if (IsValid(ent)) then
			local distSqr = origin:DistToSqr(ent:GetPos())

			if (distSqr <= ix.supply.RESTOCK_RANGE_SQR and (!nearestDistSqr or distSqr < nearestDistSqr)) then
				nearest = ent
				nearestDistSqr = distSqr
			end
		end
	end

	return nearest
end

function ix.supply.GetVendorBuyPrice(vendor, uniqueID)
	if (ix.currency.GetVendorPrice) then
		return ix.currency.NormalizeAmount(ix.currency.GetVendorPrice(vendor, uniqueID, false))
	end

	if (IsValid(vendor) and isfunction(vendor.GetPrice)) then
		return ix.currency.NormalizeAmount(vendor:GetPrice(uniqueID, false))
	end

	return 0
end

function ix.supply.BuildRestockCandidates(vendor, maxValueRestock)
	local candidates = {}

	if (!IsValid(vendor) or !vendor.items) then
		return candidates
	end

	maxValueRestock = ix.currency.NormalizeAmount(tonumber(maxValueRestock) or 0)

	for uniqueID, data in pairs(vendor.items) do
		if (!istable(data)) then
			continue
		end

		local maxStock = data[VENDOR_MAXSTOCK]

		if (!maxStock) then
			continue
		end

		local mode = data[VENDOR_MODE]

		if (mode != VENDOR_SELLANDBUY and mode != VENDOR_SELLONLY) then
			continue
		end

		if (!ix.item.list[uniqueID]) then
			continue
		end

		local stock = data[VENDOR_STOCK] or 0
		local headroom = maxStock - stock

		if (headroom <= 0) then
			continue
		end

		local price = ix.supply.GetVendorBuyPrice(vendor, uniqueID)

		if (price <= 0 or price > maxValueRestock) then
			continue
		end

		candidates[#candidates + 1] = {
			uniqueID = uniqueID,
			price = price,
			headroom = headroom,
			priceUnits = ix.currency.ToUnits(price)
		}
	end

	table.sort(candidates, function(a, b)
		if (a.priceUnits == b.priceUnits) then
			return a.uniqueID < b.uniqueID
		end

		return a.priceUnits < b.priceUnits
	end)

	return candidates
end

function ix.supply.AllocateRestockPlan(candidates, budget)
	local plan = {}
	local totalValue = 0
	local budgetUnits = budget and ix.currency.ToUnits(ix.currency.NormalizeAmount(budget)) or nil

	for _, candidate in ipairs(candidates) do
		local quantity = candidate.headroom

		if (budgetUnits) then
			if (budgetUnits < candidate.priceUnits) then
				continue
			end

			quantity = math.min(quantity, math.floor(budgetUnits / candidate.priceUnits))
		end

		if (quantity <= 0) then
			continue
		end

		local costUnits = candidate.priceUnits * quantity

		plan[#plan + 1] = {
			uniqueID = candidate.uniqueID,
			quantity = quantity,
			price = candidate.price,
			cost = ix.currency.FromUnits(costUnits)
		}

		totalValue = ix.currency.NormalizeAmount(totalValue + ix.currency.FromUnits(costUnits))

		if (budgetUnits) then
			budgetUnits = budgetUnits - costUnits
		end
	end

	return plan, totalValue
end

function ix.supply.ComputeRestockPlan(vendor, maxValueRestock, supplyValue)
	local candidates = ix.supply.BuildRestockCandidates(vendor, maxValueRestock)
	local _, capacityValue = ix.supply.AllocateRestockPlan(candidates, nil)
	local plan, totalValue = ix.supply.AllocateRestockPlan(candidates, supplyValue)

	return plan, totalValue, capacityValue
end

function ix.supply.FormatSupplyTooltipValue(amount)
	if (ix.currency.Get) then
		return ix.currency.Get(amount)
	end

	return tostring(amount)
end

function ix.supply.IsNearVendor(origin)
	return IsValid(ix.supply.FindNearestVendor(origin))
end

function ix.supply.CanShowRestockOption(item)
	if (!item) then
		return false
	end

	if (SERVER and ix.supply.IsRestockBusy and ix.supply.IsRestockBusy(item.player)) then
		return false
	end

	local origin = ix.supply.GetRestockOrigin(item)

	if (!origin or !ix.supply.IsNearVendor(origin)) then
		return false
	end

	if (CLIENT) then
		return true
	end

	local vendor = ix.supply.FindNearestVendor(origin)
	local plan, totalValue = ix.supply.ComputeRestockPlan(vendor, item.maxValueRestock, item.supplyValue)

	return totalValue > 0 and #plan > 0
end

function ix.supply.GetRestockContext(item)
	local origin = ix.supply.GetRestockOrigin(item)

	if (!origin) then
		return
	end

	local vendor = ix.supply.FindNearestVendor(origin)

	if (!IsValid(vendor)) then
		return
	end

	local plan, totalValue, capacityValue = ix.supply.ComputeRestockPlan(
		vendor,
		item.maxValueRestock,
		item.supplyValue
	)

	if (totalValue <= 0 or #plan == 0) then
		return
	end

	return vendor, plan, totalValue, capacityValue
end
