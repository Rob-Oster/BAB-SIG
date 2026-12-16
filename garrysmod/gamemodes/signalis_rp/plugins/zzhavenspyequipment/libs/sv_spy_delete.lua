function ix.spy.BeginDestroyRecord(client, actionText, onComplete)
	if (!IsValid(client) or !isfunction(onComplete)) then
		return false
	end

	local steamID = client:SteamID64()

	if (ix.spy.reviewBusy[steamID]) then
		client:Notify("You are already reviewing a recording.")

		return false
	end

	if (ix.spy.deleteBusy[steamID]) then
		client:Notify("You are already deleting a recording.")

		return false
	end

	return ix.spy.BeginTimedReviewAction(
		client,
		actionText or "Deleting record...",
		ix.spy.DELETE_RECORD_DURATION,
		"delete",
		function(ply)
			if (!IsValid(ply)) then
				return
			end

			onComplete(ply)
		end
	)
end
