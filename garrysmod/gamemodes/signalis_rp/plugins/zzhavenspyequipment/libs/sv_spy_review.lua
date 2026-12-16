ix.spy.reviewBusy = ix.spy.reviewBusy or {}
ix.spy.deleteBusy = ix.spy.deleteBusy or {}

ix.spy.REVIEW_MOVE_CANCEL_DIST = 4
ix.spy.REVIEW_MOVE_CANCEL_DIST_SQR = ix.spy.REVIEW_MOVE_CANCEL_DIST * ix.spy.REVIEW_MOVE_CANCEL_DIST

function ix.spy.GetReviewMoveTimerName(client)
	if (!IsValid(client)) then
		return
	end

	return "ixSpyReviewMove" .. client:UniqueID()
end

function ix.spy.IsReviewActionActive(client)
	if (!IsValid(client)) then
		return false
	end

	local steamID = client:SteamID64()

	return ix.spy.reviewBusy[steamID] == true or ix.spy.deleteBusy[steamID] == true
end

function ix.spy.CancelReviewAction(client, reason)
	if (!IsValid(client)) then
		return
	end

	if (!ix.spy.IsReviewActionActive(client)) then
		timer.Remove(ix.spy.GetReviewMoveTimerName(client) or "")

		return
	end

	local steamID = client:SteamID64()

	timer.Remove(ix.spy.GetReviewMoveTimerName(client))
	client:SetAction(false)

	ix.spy.reviewBusy[steamID] = nil
	ix.spy.deleteBusy[steamID] = nil

	if (isstring(reason) and reason != "") then
		client:Notify(reason)
	end
end

-- timed review/delete action, cancels if the player moves. busyType: "review" or "delete"
function ix.spy.BeginTimedReviewAction(client, actionText, duration, busyType, onComplete)
	if (!IsValid(client) or !isfunction(onComplete)) then
		return false
	end

	duration = tonumber(duration) or 0

	if (duration <= 0) then
		onComplete(client)

		return true
	end

	local steamID = client:SteamID64()

	if (busyType == "delete") then
		ix.spy.deleteBusy[steamID] = true
	else
		ix.spy.reviewBusy[steamID] = true
	end

	local startPos = client:GetPos()
	local moveTimer = ix.spy.GetReviewMoveTimerName(client)

	timer.Create(moveTimer, 0.1, 0, function()
		if (!IsValid(client)) then
			timer.Remove(moveTimer)

			return
		end

		if (!ix.spy.IsReviewActionActive(client)) then
			timer.Remove(moveTimer)

			return
		end

		if (client:GetPos():DistToSqr(startPos) > ix.spy.REVIEW_MOVE_CANCEL_DIST_SQR) then
			ix.spy.CancelReviewAction(client, "That operation was cancelled because you moved.")
		end
	end)

	client:SetAction(actionText, duration, function(ply)
		timer.Remove(moveTimer)

		if (busyType == "delete") then
			ix.spy.deleteBusy[steamID] = nil
		else
			ix.spy.reviewBusy[steamID] = nil
		end

		if (!IsValid(ply)) then
			return
		end

		onComplete(ply)
	end)

	return true
end

function ix.spy.ClearReviewActionState(client)
	if (!IsValid(client)) then
		return
	end

	local steamID = client:SteamID64()

	timer.Remove(ix.spy.GetReviewMoveTimerName(client))
	ix.spy.reviewBusy[steamID] = nil
	ix.spy.deleteBusy[steamID] = nil
end

hook.Add("DoPlayerDeath", "ixSpyReviewCancelOnDeath", function(client)
	if (!IsValid(client) or !ix.spy.IsReviewActionActive(client)) then
		return
	end

	ix.spy.CancelReviewAction(client, "That operation was cancelled.")
end)
