local RECEIVER_LABELS = {
	a3 = "KRYP A3 Receiver",
	kryp08 = "KRYP-08 Receiver",
}

netstream.Hook("ixSpyOpenReceiverMenu", function(receiverID, productLabel)
	local receiver = ix.spy.GetReceiverByID(receiverID)

	if (!ix.spy.IsSpyReceiver(receiver)) then
		return
	end

	local freq = ix.spy.GetReceiverFrequency(receiver)
	local armed = ix.spy.GetReceiverEnabled(receiver)
	local title = RECEIVER_LABELS[tostring(productLabel or "")] or "Intercept Receiver"

	Derma_Query(
		string.format("Frequency: %s MHz\nStatus: %s", freq, armed and "armed" or "disabled"),
		title,
		"Browse Intercepts",
		function()
			netstream.Start("ixSpyOpenReceiverBrowser", receiverID)
		end,
		armed and "Disarm Receiver" or "Arm Receiver",
		function()
			netstream.Start("ixSpySetReceiverArmed", receiverID, armed and 0 or 1)
		end,
		"Set Frequency",
		function()
			if (armed) then
				LocalPlayer():Notify("Disarm the receiver before changing frequency.")

				return
			end

			Derma_StringRequest(
				"Receiver Frequency",
				"Enter the receive frequency in MHz:",
				freq,
				function(text)
					netstream.Start("ixSpySetReceiverFrequency", receiverID, text)
				end
			)
		end,
		"Clear All Intercepts",
		function()
			if (armed) then
				LocalPlayer():Notify("Disarm the receiver before clearing intercepts.")

				return
			end

			ix.spy.ConfirmDestroyRecord(function()
				netstream.Start("ixSpyClearReceiverIntercepts", receiverID)
			end)
		end,
		"Close"
	)
end)
