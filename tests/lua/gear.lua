-- A stand-in game for the Equipment Tracker: worn gear, bags, durability and a hidden tooltip.
-- Start(worn, options) loads Core.lua, or Core.lua and UI.lua with options.ui.
package.path = "tests/lua/?.lua;" .. package.path
local H = require("harness")

local SLOT_NAMES = {
    "HeadSlot", "NeckSlot", "ShoulderSlot", "BackSlot", "ChestSlot", "WristSlot", "HandsSlot",
    "WaistSlot", "LegsSlot", "FeetSlot", "Finger0Slot", "Finger1Slot", "Trinket0Slot",
    "Trinket1Slot", "MainHandSlot", "SecondaryHandSlot", "RangedSlot",
}
local SLOT_ID = {}
for id, name in ipairs(SLOT_NAMES) do SLOT_ID[name] = id end

-- `worn` maps a slot name to { ilvl, name, stats, twoHand, lines, required, quality, enchant, gems,
-- sockets, durability = { cur, max }, loc }. Bag items are the same, with `loc` saying where they
-- go and `red` listing tooltip lines drawn in red. Returns the addon plus the table to change
-- between calls.
local function Start(worn, options)
    options = options or {}
    local ui = options.ui
    local byLink = {}
    local game = { worn = worn, loaded = true, level = 60, bags = {}, calls = { bagSlots = 0, bagTip = 0 } }
    local nextId = 1000

    local function linkFor(id, item)
        local gems = item.gems or {}
        return "item:" .. id .. ":" .. (item.enchant or 0) .. ":" .. (gems[1] or 0) .. ":" .. (gems[2] or 0)
            .. ":" .. (gems[3] or 0) .. ":" .. (gems[4] or 0) .. "|h[" .. (item.name or ("Item" .. id)) .. "]|h"
    end
    local byId = {}

    local function itemAt(id)
        local item
        for name, candidate in pairs(game.worn) do
            if SLOT_ID[name] == id then item = candidate end
        end
        return item
    end

    local files = ui and { "Core.lua", "UI.lua" } or { "Core.lua" }
    local ns, env = H.NewAddon("RulZEquipmentTracker", files, {
        GetInventorySlotInfo = function(name)
            if options.noRanged and name == "RangedSlot" then error("no such slot") end
            return SLOT_ID[name], "empty-" .. name
        end,
        GetInventoryItemLink = function(_, id)
            local item = itemAt(id)
            if not item then return nil end
            byId[id] = item
            local link = linkFor(id, item)
            byLink[link] = item
            return link
        end,
        GetInventoryItemDurability = function(id)
            local item = itemAt(id)
            if item and item.durability then return item.durability.cur, item.durability.max end
        end,
        UnitLevel = function() return game.level end,
        NUM_BAG_SLOTS = 4,
        C_Container = {
            GetContainerNumSlots = function(bag)
                game.calls.bagSlots = game.calls.bagSlots + 1
                local count = 0
                for slot in pairs(game.bags[bag] or {}) do count = math.max(count, slot) end
                return count
            end,
            GetContainerItemLink = function(bag, slot)
                local item = (game.bags[bag] or {})[slot]
                if not item then return nil end
                if not item.id then
                    nextId = nextId + 1
                    item.id = nextId
                end
                byId[item.id] = item
                local link = linkFor(item.id, item)
                byLink[link] = item
                return link
            end,
        },
        GetInventoryItemTexture = function(_, id) return "icon-" .. id end,
        GetInventoryItemQuality = function() return 2 end,
        GetItemInfo = function(link)
            local item = byLink[link]
            if not item or not game.loaded then return nil end
            return item.name or "Item", link, item.quality or 3, item.ilvl, item.required or 0
        end,
        GetItemInfoInstant = function(link)
            local item = byLink[link]
            local loc = item and (item.loc or (item.twoHand and "INVTYPE_2HWEAPON")) or "INVTYPE_CHEST"
            if item and item.notGear then loc = "" end
            return 1, "Armor", "Cloth", loc
        end,
        C_Item = {
            GetDetailedItemLevelInfo = function(link)
                local item = byLink[link]
                return item and item.ilvl
            end,
            GetItemStats = function(link)
                local bareId = link:match("^item:(%d+)$")
                if bareId then -- the item without gems: its sockets
                    local item = byId[tonumber(bareId)]
                    if item and item.sockets then return { EMPTY_SOCKET_RED = item.sockets } end
                    return {}
                end
                local item = byLink[link]
                return item and item.stats or {}
            end,
        },
        C_TooltipInfo = {
            GetInventoryItem = function(_, id)
                local item = itemAt(id)
                if not game.loaded or not item or not item.lines then return nil end
                local lines = {}
                for index, text in ipairs(item.lines) do lines[index] = { leftText = text } end
                return { lines = lines }
            end,
        },
        UIParent = {}, UISpecialFrames = {}, tinsert = table.insert, SlashCmdList = {},
        strtrim = function(text) return (text:gsub("^%s+", ""):gsub("%s+$", "")) end,
        print = options.print or function() end,
        ITEM_SPELL_TRIGGER_ONEQUIP = "Equip:",
        ITEM_MOD_STRENGTH_SHORT = "Strength",
        ITEM_MOD_STAMINA_SHORT = "Stamina",
        ITEM_MOD_AGILITY_SHORT = "Agility",
        ITEM_MOD_ATTACK_POWER_SHORT = "Attack Power",
    }, ui)
    ns.CreateOptions = function() end
    if not ui then ns.CreateUI, ns.Refresh = function() end, function() end end
    local engine = env.frames[1]
    engine.scripts.OnEvent(engine, "ADDON_LOADED", "RulZEquipmentTracker")

    -- The hidden tooltip: it shows the lines of the bag item it is pointed at, some in red.
    local tip = { lines = {} }
    function tip.SetOwner() end
    function tip:ClearLines() self.lines = {} end
    function tip:SetInventoryItem() self.lines = {} end
    function tip:NumLines() return #self.lines end
    function tip:SetBagItem(bag, slot)
        game.calls.bagTip = game.calls.bagTip + 1
        local item = (game.bags[bag] or {})[slot]
        self.lines = {}
        for index, line in ipairs(item and item.red or {}) do
            self.lines[index] = line
            env["RulZEquipmentTrackerScanTipTextLeft" .. index] = {
                GetText = function() return line end,
                GetTextColor = function() return 1, 0.1, 0.1 end,
            }
        end
        for index = #self.lines + 1, 3 do env["RulZEquipmentTrackerScanTipTextLeft" .. index] = nil end
    end
    local makeFrame = env.CreateFrame
    env.CreateFrame = function(kind, ...)
        if kind == "GameTooltip" then return tip end
        return makeFrame(kind, ...)
    end
    game.fire = function(event, ...) engine.scripts.OnEvent(engine, event, ...) end
    return ns, env, game
end


local function Item(ilvl, extra)
    local item = { ilvl = ilvl }
    for k, v in pairs(extra or {}) do item[k] = v end
    return item
end

return { Start = Start, Item = Item, SLOT_NAMES = SLOT_NAMES }
