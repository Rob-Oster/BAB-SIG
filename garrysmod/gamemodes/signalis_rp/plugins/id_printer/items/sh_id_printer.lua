ITEM.name = "ID Printer"
ITEM.description = "A portable identification printer used to issue replacement ID cards."
ITEM.model = "models/sig_card_reader/sig_card_reader.mdl"
ITEM.category = "Tools"
ITEM.width = 2
ITEM.height = 2
ITEM.weight = 2

ITEM.functions.PrintIDCard = {
    name = "Print ID Card",
    tip = "printIDCard",
    icon = "icon16/vcard_add.png",
    OnRun = function(item)
        local client = item.player
        if (not IsValid(client)) then
            return false
        end

        local plugin = ix.plugin.Get("id_printer")
        if (plugin and plugin.OpenPrinterMenu) then
            plugin:OpenPrinterMenu(client, item)
        end

        return false
    end,
    OnCanRun = function(item)
        return IsValid(item.entity)
    end
}
