PLUGIN.name = "Personal /it"
PLUGIN.author = "Chancer, Trade, Haven"
PLUGIN.description = "Personal IT."

ix.config.Add("pitColor", Color(30, 233, 247), "Chat color for /pit.", nil, {category = "chat"})
ix.config.Add("pitbColor", Color(200, 200, 230), "Chat color for /pitb.", nil, {category = "chat"})

ix.chat.Register("pit", {
    CanSay = function(self, speaker, text)
        return speaker:IsAdmin()
    end,
    OnChatAdd = function(self, speaker, text)
        local c = ix.config.Get("pitColor", Color(30, 233, 247))
        if (not istable(c) or c.r == nil) then
            c = Color(30, 233, 247)
        end

        chat.AddText(c, "—"..text)
    end,
    Description = "Performs a personal action visible to a target.",
    Indicator = "chatPerforming"
})

ix.chat.Register("pitb", {
    CanSay = function(self, speaker, text)
        return speaker:IsAdmin()
    end,
    OnChatAdd = function(self, speaker, text)
        local c = ix.config.Get("pitbColor", Color(200, 200, 230))
        if (not istable(c) or c.r == nil) then
            c = Color(200, 200, 230)
        end

        chat.AddText(c, "—"..text)
    end,
    Description = "Performs a personal action (off white) visible to a target.",
    Indicator = "chatPerforming"
})

ix.command.Add("Pit", {
    description = "Send a personal /it action to a specific player.",
    arguments = {ix.type.player, ix.type.text},
    adminOnly = true,
    OnRun = function(self, client, target, message)
        if (IsValid(target)) then
            ix.chat.Send(client, "pit", message, false, {client, target})
        else
            return "Invalid target."
        end
    end
})

ix.command.Add("Pitb", {
    description = "Send a personal /it action (different color) to a specific player.",
    arguments = {ix.type.player, ix.type.text},
    adminOnly = true,
    OnRun = function(self, client, target, message)
        if (IsValid(target)) then
            ix.chat.Send(client, "pitb", message, false, {client, target})
        else
            return "Invalid target."
        end
    end
})
