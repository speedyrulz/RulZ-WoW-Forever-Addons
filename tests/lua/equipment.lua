package.path = "tests/lua/?.lua;" .. package.path
local H = require("harness")
local describe, it, eq, truthy, near = H.describe, H.it, H.eq, H.truthy, H.near

local SLOT_NAMES = {
    "HeadSlot", "NeckSlot", "ShoulderSlot", "BackSlot", "ChestSlot", "WristSlot", "HandsSlot",
    "WaistSlot", "LegsSlot", "FeetSlot", "Finger0Slot", "Finger1Slot", "Trinket0Slot",
    "Trinket1Slot", "MainHandSlot", "SecondaryHandSlot", "RangedSlot",
}
local SLOT_ID = {}
for id, name in ipairs(SLOT_NAMES) do SLOT_ID[name] = id end

-- `worn` maps a slot name to { ilvl, name, stats, twoHand, lines, required, quality }.
-- Returns the addon plus the table to change between calls.
local function Start(worn, options)
    options = options or {}
    local byLink = {}
    local game = { worn = worn, loaded = true }

    local function itemAt(id)
        local item
        for name, candidate in pairs(game.worn) do
            if SLOT_ID[name] == id then item = candidate end
        end
        return item
    end

    local ns, env = H.NewAddon("RulZEquipmentTracker", { "Core.lua" }, {
        GetInventorySlotInfo = function(name)
            if options.noRanged and name == "RangedSlot" then error("no such slot") end
            return SLOT_ID[name], "empty-" .. name
        end,
        GetInventoryItemLink = function(_, id)
            local item = itemAt(id)
            if not item then return nil end
            local link = "item:" .. id .. "|h[" .. (item.name or ("Item" .. id)) .. "]|h"
            byLink[link] = item
            return link
        end,
        GetInventoryItemTexture = function(_, id) return "icon-" .. id end,
        GetInventoryItemQuality = function() return 2 end,
        GetItemInfo = function(link)
            local item = byLink[link]
            if not item or not game.loaded then return nil end
            return item.name or "Item", link, item.quality or 3, item.ilvl, item.required or 0
        end,
        GetItemInfoInstant = function(link)
            local item = byLink[link]
            return 1, "Armor", "Cloth", item and item.twoHand and "INVTYPE_2HWEAPON" or "INVTYPE_CHEST"
        end,
        C_Item = {
            GetDetailedItemLevelInfo = function(link)
                local item = byLink[link]
                return item and item.ilvl
            end,
            GetItemStats = function(link)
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
        ITEM_SPELL_TRIGGER_ONEQUIP = "Equip:",
        ITEM_MOD_STRENGTH_SHORT = "Strength",
        ITEM_MOD_STAMINA_SHORT = "Stamina",
        ITEM_MOD_AGILITY_SHORT = "Agility",
        ITEM_MOD_ATTACK_POWER_SHORT = "Attack Power",
    })
    ns.CreateUI, ns.CreateOptions, ns.Refresh = function() end, function() end, function() end
    local engine = env.frames[1]
    engine.scripts.OnEvent(engine, "ADDON_LOADED", "RulZEquipmentTracker")
    return ns, env, game
end

local function Row(rows, label)
    for _, row in ipairs(rows) do
        if row.label == label then return row end
    end
    error("no row labelled " .. label)
end

local function Item(ilvl, extra)
    local item = { ilvl = ilvl }
    for k, v in pairs(extra or {}) do item[k] = v end
    return item
end

describe("reading the slots", function()
    it("lists the slots in order and skips one the client lacks", function()
        local ns = Start({}, { noRanged = true })
        local rows = ns.GetGear()
        eq(#rows, 16)
        eq(rows[1].label, "Head")
        eq(rows[16].label, "Off Hand")
    end)
    it("reads the item, quality, level and required level", function()
        local ns = Start({ HeadSlot = Item(50, { name = "Crown", quality = 4, required = 40 }) })
        local rows = ns.GetGear()
        local head = Row(rows, "Head")
        eq(head.name, "Crown")
        eq(head.quality, 4)
        eq(head.ilvl, 50)
        eq(head.requiredLevel, 40)
        eq(head.icon, "icon-1")
        eq(Row(rows, "Neck").empty, true)
    end)
end)

describe("average item level", function()
    it("averages worn items and leaves empty slots out", function()
        local ns = Start({ HeadSlot = Item(40), NeckSlot = Item(60) })
        local _, summary = ns.GetGear()
        near(summary.average, 50)
        eq(summary.emptyCount, 15)
    end)
    it("has no average with nothing worn", function()
        local ns = Start({})
        local _, summary = ns.GetGear()
        eq(summary.average, nil)
    end)
    it("counts a two-hander twice and does not call the off hand empty", function()
        local ns = Start({ HeadSlot = Item(30), MainHandSlot = Item(60, { twoHand = true }) })
        local rows, summary = ns.GetGear()
        near(summary.average, 50, 1e-9) -- (30 + 60 + 60) / 3
        local offHand = Row(rows, "Off Hand")
        eq(offHand.empty, nil)
        eq(offHand.twoHandFill, true)
        eq(offHand.upgrade, nil)
        eq(summary.emptyCount, 14, "17 slots minus head, main hand and the off hand it fills")
    end)
    it("counts an empty off hand when the main hand is one-handed", function()
        local ns = Start({ MainHandSlot = Item(60) })
        local rows = ns.GetGear()
        eq(Row(rows, "Off Hand").empty, true)
    end)
end)

describe("upgrade marks", function()
    it("marks every empty slot", function()
        local ns = Start({ HeadSlot = Item(50) })
        local rows = ns.GetGear()
        eq(Row(rows, "Neck").upgrade, true)
        eq(Row(rows, "Head").upgrade, nil, "a lone item sits at the average")
    end)
    it("marks the three lowest below the average and no others", function()
        local worn = {}
        local levels = { 10, 20, 30, 40, 100, 100, 100 }
        for index, level in ipairs(levels) do worn[SLOT_NAMES[index]] = Item(level) end
        local ns = Start(worn)
        local rows = ns.GetGear()
        eq(Row(rows, "Head").upgrade, true)
        eq(Row(rows, "Neck").upgrade, true)
        eq(Row(rows, "Shoulder").upgrade, true)
        eq(Row(rows, "Back").upgrade, nil, "fourth lowest is not marked")
        eq(Row(rows, "Chest").upgrade, nil)
    end)
    it("marks nothing among equal items", function()
        local worn = {}
        for index = 1, 6 do worn[SLOT_NAMES[index]] = Item(50) end
        local ns = Start(worn)
        for _, row in ipairs((ns.GetGear())) do
            if not row.empty then eq(row.upgrade, nil, row.label) end
        end
    end)
end)

describe("sorting", function()
    it("keeps slot order by default and sorts by item level when asked", function()
        local ns = Start({ HeadSlot = Item(60), NeckSlot = Item(20), ShoulderSlot = Item(40) })
        eq(ns.GetGear()[1].label, "Head")
        ns.SetSortMode("ilvl")
        local rows = ns.GetGear()
        -- 14 empty slots come first, then the worn items by rising item level.
        eq(rows[14].empty, true)
        eq(rows[15].label, "Neck")
        eq(rows[16].label, "Shoulder")
        eq(rows[17].label, "Head")
    end)
    it("puts the off hand a two-hander fills last", function()
        local ns = Start({ HeadSlot = Item(60), MainHandSlot = Item(30, { twoHand = true }) })
        ns.SetSortMode("ilvl")
        local rows = ns.GetGear()
        eq(rows[#rows].label, "Off Hand")
    end)
end)

describe("stat lines", function()
    it("orders known stats, shows armor plainly and DPS with a decimal", function()
        local ns = Start({ ChestSlot = Item(50, {
            stats = {
                ITEM_MOD_STAMINA_SHORT = 12, ITEM_MOD_STRENGTH_SHORT = 7,
                RESISTANCE0_NAME = 150, ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 12.34,
            },
            lines = {},
        }) })
        eq(Row(ns.GetGear(), "Chest").stats, "+7 Str  +12 Sta  150 Armor  12.3 DPS")
    end)
    it("ignores zero values and empty sockets", function()
        local ns = Start({ ChestSlot = Item(50, {
            stats = { ITEM_MOD_STAMINA_SHORT = 0, EMPTY_SOCKET_RED = 1, ITEM_MOD_AGILITY_SHORT = 3 },
            lines = {},
        }) })
        eq(Row(ns.GetGear(), "Chest").stats, "+3 Agi")
    end)
    it("names stats it does not know from the game's text or the key", function()
        local ns, env = Start({ ChestSlot = Item(50, {
            stats = { ITEM_MOD_FANCY_NEW_STAT_SHORT = 4, ITEM_MOD_OTHER_THING_SHORT = 2 },
            lines = {},
        }) })
        env.ITEM_MOD_OTHER_THING_SHORT = "Other Thing"
        eq(Row(ns.GetGear(), "Chest").stats, "+4 Fancy New Stat  +2 Other Thing")
    end)
    it("shortens known Equip lines and keeps unknown ones whole", function()
        local ns = Start({ Trinket0Slot = Item(50, {
            stats = {},
            lines = {
                "Trinket", "Equip: Increases healing done by spells and effects by up to 33.",
                "Equip: Improves your chance to hit by 2%.",
                "Equip: Does something very unusual.",
                "Use: Not an equip line",
            },
        }) })
        local row = Row(ns.GetGear(), "Trinket 1")
        eq(row.stats, "|cff1eff00+33 Healing|r  |cff1eff00+2% Hit|r  |cff1eff00Does something very unusual|r")
    end)
    it("strips colour codes from tooltip lines", function()
        local ns = Start({ Trinket0Slot = Item(50, { stats = {}, lines = { "|cff1eff00Equip: Increases attack power by 20.|r" } }) })
        eq(Row(ns.GetGear(), "Trinket 1").stats, "|cff1eff00+20 AP|r")
    end)
end)

describe("items that are still loading", function()
    it("marks the row pending until the item data and tooltip arrive", function()
        local ns, _, game = Start({ HeadSlot = Item(50, { stats = {}, lines = { "x" } }) })
        game.loaded = false
        local head = Row(ns.GetGear(), "Head")
        eq(head.pending, true)
        eq(ns.hasPending, true)
        game.loaded = true
        head = Row(ns.GetGear(), "Head")
        eq(head.pending, nil)
        eq(ns.hasPending, false)
    end)
    it("does not trust a stat line before the tooltip text is ready", function()
        local ns, _, game = Start({ HeadSlot = Item(50, {
            stats = { ITEM_MOD_STAMINA_SHORT = 5 }, lines = { "Equip: Increases attack power by 10." },
        }) })
        game.loaded = false
        local early = Row(ns.GetGear(), "Head").stats
        eq(early, "+5 Sta", "stats without the Equip line while loading")
        game.loaded = true
        eq(Row(ns.GetGear(), "Head").stats, "+5 Sta  |cff1eff00+10 AP|r")
    end)
    it("treats a secret link as pending", function()
        local ns, env = Start({ HeadSlot = Item(50) })
        env.issecretvalue = function(value) return type(value) == "string" end
        eq(Row(ns.GetGear(), "Head").pending, true)
    end)
end)

describe("refreshing", function()
    it("folds a burst of requests into one refresh", function()
        local timers = {}
        local ns, env = Start({})
        env.C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
        local refreshes = 0
        ns.Refresh = function() refreshes = refreshes + 1 end
        ns.RequestRefresh(); ns.RequestRefresh(); ns.RequestRefresh()
        eq(#timers, 1)
        timers[1]()
        eq(refreshes, 1)
        ns.RequestRefresh()
        eq(#timers, 2, "a new request after the refresh is queued again")
    end)
end)

H.finish()
