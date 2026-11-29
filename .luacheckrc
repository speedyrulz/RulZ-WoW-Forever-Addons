-- Lua 5.1 with the World of Warcraft client API.
std = "lua51"
max_line_length = false
exclude_files = { "tests/lua/**" }

-- Saved variables written by the addons.
globals = {
    "RulZLevelUpTrackerCharDB",
    "RulZEquipmentTrackerCharDB",
    "RulZAuctionPriceTrackerDB",
    "SlashCmdList",
}

-- Client functions and constants the addons only read.
read_globals = {
    "CreateFrame", "C_Timer", "C_Item", "C_AuctionHouse", "C_TooltipInfo", "C_CurrencyInfo",
    "Enum", "TooltipDataProcessor", "UIParent", "WorldFrame", "GameTooltip", "Minimap",
    "GetTime", "GetServerTime", "GetMoneyString", "GetItemInfo", "GetItemInfoInstant",
    "GetDetailedItemLevelInfo", "GetItemStats", "GetInventorySlotInfo", "GetInventoryItemLink",
    "GetInventoryItemTexture", "GetInventoryItemQuality", "GetNormalizedRealmName", "GetRealmName",
    "GetXPExhaustion", "GetPetExperience", "GetMaxPlayerLevel", "RequestTimePlayed",
    "UnitXP", "UnitXPMax", "UnitLevel", "UnitName", "UnitClass", "UnitExists", "UnitIsAFK",
    "UnitFactionGroup", "issecretvalue", "geterrorhandler", "debugprofilestop",
    "UNKNOWNOBJECT", "NUM_CHAT_WINDOWS", "ITEM_SPELL_TRIGGER_ONEQUIP", "AuctionHouseFrame",
    "Settings", "InterfaceOptions_AddCategory", "InterfaceOptionsFrame_OpenToCategory",
    "GetCursorPosition", "GameTooltip_SetDefaultAnchor", "PlaySound", "SOUNDKIT",
    "ChatFrame1", "BackdropTemplateMixin", "CharacterFrame", "PaperDollFrame", "STANDARD_TEXT_FONT",
    "RAID_CLASS_COLORS", "ITEM_QUALITY_COLORS", "BAG_ITEM_QUALITY_COLORS", "tinsert", "wipe",
    "IsShiftKeyDown", "IsControlKeyDown", "HIGHLIGHT_FONT_COLOR", "GameFontNormal",
    "time", "date", "strtrim", "C_Container", "GetInventoryItemCount", "GetLootSlotInfo",
    "GetQuestItemInfo", "GetInboxItem", "GetMerchantItemInfo", "GetSendMailItem",
    "GetTradePlayerItemInfo", "GetTradeTargetItemInfo", "ItemRefTooltip", "ChatEdit_InsertLink",
    "UISpecialFrames", "GetInventoryItemDurability", "GetContainerNumSlots", "GetContainerItemLink",
    "NUM_BAG_SLOTS",
    "GameFontHighlight", "GameFontHighlightSmall", "GameFontNormalSmall", "GameFontNormalLarge",
}
-- Slash commands are registered as SLASH_<NAME>1, SLASH_<NAME>2 globals.
ignore = { "111/SLASH_.*", "211/ADDON_NAME" }
