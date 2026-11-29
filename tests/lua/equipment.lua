package.path = "tests/lua/?.lua;" .. package.path
local H = require("harness")
local describe, it, eq, truthy, near = H.describe, H.it, H.eq, H.truthy, H.near
local Gear = require("gear")
local Start, Item, SLOT_NAMES = Gear.Start, Gear.Item, Gear.SLOT_NAMES

local function Row(rows, label)
    for _, row in ipairs(rows) do
        if row.label == label then return row end
    end
    error("no row labelled " .. label)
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

describe("missing enchants", function()
    it("flags an unenchanted piece in a slot that takes enchants", function()
        local ns = Start({ ChestSlot = Item(50, { quality = 3 }), WristSlot = Item(50, { quality = 3, enchant = 1883 }) })
        local rows = ns.GetGear()
        eq(Row(rows, "Chest").missingEnchant, true)
        eq(Row(rows, "Wrist").missingEnchant, false)
    end)
    it("leaves alone slots that have no enchants, empty slots and plain items", function()
        local ns = Start({
            NeckSlot = Item(50, { quality = 4 }), Trinket0Slot = Item(50, { quality = 4 }),
            FeetSlot = Item(10, { quality = 1 }), -- white
            HandsSlot = Item(10, { quality = 0 }), -- grey
        })
        local rows = ns.GetGear()
        eq(Row(rows, "Neck").missingEnchant, false)
        eq(Row(rows, "Trinket 1").missingEnchant, false)
        eq(Row(rows, "Feet").missingEnchant, false)
        eq(Row(rows, "Hands").missingEnchant, false)
        eq(Row(rows, "Back").missingEnchant, nil, "an empty slot")
    end)
    it("checks weapons and shields but not an item held in the off hand", function()
        local ns = Start({
            MainHandSlot = Item(50, { quality = 3, loc = "INVTYPE_WEAPON" }),
            SecondaryHandSlot = Item(50, { quality = 3, loc = "INVTYPE_SHIELD" }),
        })
        local rows, _ = ns.GetGear()
        eq(Row(rows, "Main Hand").missingEnchant, true)
        eq(Row(rows, "Off Hand").missingEnchant, true)
        local held = Start({ SecondaryHandSlot = Item(50, { quality = 3, loc = "INVTYPE_HOLDABLE" }) })
        eq(Row((held.GetGear()), "Off Hand").missingEnchant, false)
    end)
    it("can be switched off", function()
        local ns = Start({ ChestSlot = Item(50, { quality = 3, sockets = 1 }) })
        ns.SetWarnings(false)
        local row = Row(ns.GetGear(), "Chest")
        eq(row.missingEnchant, nil)
        eq(row.emptySockets, nil)
        ns.SetWarnings(true)
        eq(Row(ns.GetGear(), "Chest").missingEnchant, true)
    end)
end)

describe("empty sockets", function()
    it("counts the sockets the item has less the gems in it", function()
        local ns = Start({
            HeadSlot = Item(50, { sockets = 3, gems = { 111, 0, 0, 0 } }),
            NeckSlot = Item(50, { sockets = 2, gems = { 111, 222, 0, 0 } }),
            ShoulderSlot = Item(50, { sockets = 1 }),
            BackSlot = Item(50),
        })
        local rows = ns.GetGear()
        eq(Row(rows, "Head").emptySockets, 2)
        eq(Row(rows, "Neck").emptySockets, 0)
        eq(Row(rows, "Shoulder").emptySockets, 1)
        eq(Row(rows, "Back").emptySockets, 0, "no sockets on a client without them")
    end)
    it("counts them in the summary", function()
        local ns = Start({
            HeadSlot = Item(50, { sockets = 1 }),
            ChestSlot = Item(50, { quality = 3 }),
            NeckSlot = Item(50),
        })
        local _, summary = ns.GetGear()
        eq(summary.warnings, 2)
    end)
end)

describe("durability", function()
    it("reads the share left in each slot that wears out", function()
        local ns = Start({
            HeadSlot = Item(50, { durability = { cur = 20, max = 100 } }),
            NeckSlot = Item(50),
        })
        local rows = ns.GetGear()
        near(Row(rows, "Head").durability.pct, 0.2)
        eq(Row(rows, "Neck").durability, nil)
    end)
    it("reports the lowest one", function()
        local ns = Start({
            HeadSlot = Item(50, { durability = { cur = 80, max = 100 } }),
            ChestSlot = Item(50, { durability = { cur = 15, max = 120 } }),
            LegsSlot = Item(50, { durability = { cur = 0, max = 90 } }),
        })
        local _, summary = ns.GetGear()
        eq(summary.lowestDurability.label, "Legs")
        eq(summary.lowestDurability.pct, 0)
    end)
    it("has none to report with nothing that wears out", function()
        local _, summary = Start({ NeckSlot = Item(50) }).GetGear()
        eq(summary.lowestDurability, nil)
    end)
    it("ignores a slot that reports nonsense", function()
        local ns = Start({ HeadSlot = Item(50, { durability = { cur = 5, max = 0 } }) })
        eq(Row(ns.GetGear(), "Head").durability, nil)
    end)
end)

local function Bag(game, ...)
    -- Puts items in bag 0, one after another.
    for slot, item in ipairs({ ... }) do game.bags[0] = game.bags[0] or {}; game.bags[0][slot] = item end
end

describe("better gear in the bags", function()
    it("suggests a bag item with a higher item level for its slot", function()
        local ns, _, game = Start({ HeadSlot = Item(40) })
        Bag(game, Item(55, { loc = "INVTYPE_HEAD", name = "Better Helm" }), Item(30, { loc = "INVTYPE_HEAD" }))
        local rows, summary = ns.GetGear()
        local bag = Row(rows, "Head").bag
        eq(bag.ilvl, 55)
        eq(bag.gain, 15)
        truthy(bag.link:find("Better Helm", 1, true))
        eq(summary.bagUpgrades, 1)
    end)
    it("suggests nothing for an equal or lower item level", function()
        local ns, _, game = Start({ HeadSlot = Item(40) })
        Bag(game, Item(40, { loc = "INVTYPE_HEAD" }), Item(10, { loc = "INVTYPE_HEAD" }))
        eq(Row(ns.GetGear(), "Head").bag, nil)
    end)
    it("suggests anything usable for an empty slot, counting the whole item level as the gain", function()
        local ns, _, game = Start({})
        Bag(game, Item(20, { loc = "INVTYPE_HEAD" }))
        eq(Row(ns.GetGear(), "Head").bag.gain, 20)
    end)
    it("ignores what is not worn gear, and gear for no slot here", function()
        local ns, _, game = Start({})
        Bag(game, Item(90, { notGear = true }), Item(90, { loc = "INVTYPE_BODY" }), Item(90, { loc = "INVTYPE_TABARD" }))
        local _, summary = ns.GetGear()
        eq(summary.bagUpgrades, 0)
    end)
    it("skips an item drawn in red on its tooltip, and picks the next best", function()
        local ns, _, game = Start({ HeadSlot = Item(40) })
        Bag(game,
            Item(70, { loc = "INVTYPE_HEAD", red = { "Plate" }, name = "Plate Helm" }),
            Item(55, { loc = "INVTYPE_HEAD", name = "Cloth Hat" }))
        local bag = Row(ns.GetGear(), "Head").bag
        truthy(bag.link:find("Cloth Hat", 1, true), bag.link)
    end)
    it("skips an item above the character's level", function()
        local ns, _, game = Start({ HeadSlot = Item(40) })
        game.level = 30
        Bag(game, Item(70, { loc = "INVTYPE_HEAD", required = 45 }), Item(50, { loc = "INVTYPE_HEAD", required = 30 }))
        eq(Row(ns.GetGear(), "Head").bag.ilvl, 50)
    end)
    it("gives the best ring to the weaker finger and the next to the other", function()
        local ns, _, game = Start({ Finger0Slot = Item(30), Finger1Slot = Item(50) })
        Bag(game, Item(60, { loc = "INVTYPE_FINGER" }), Item(40, { loc = "INVTYPE_FINGER" }), Item(55, { loc = "INVTYPE_FINGER" }))
        local rows = ns.GetGear()
        eq(Row(rows, "Finger 1").bag.ilvl, 60)
        eq(Row(rows, "Finger 2").bag.ilvl, 55)
    end)
    it("does not offer one ring to both fingers", function()
        local ns, _, game = Start({ Finger0Slot = Item(30), Finger1Slot = Item(31) })
        Bag(game, Item(60, { loc = "INVTYPE_FINGER" }))
        local rows, summary = ns.GetGear()
        eq(Row(rows, "Finger 1").bag.ilvl, 60)
        eq(Row(rows, "Finger 2").bag, nil)
        eq(summary.bagUpgrades, 1)
    end)
    it("pairs trinkets the same way", function()
        local ns, _, game = Start({ Trinket0Slot = Item(40), Trinket1Slot = Item(20) })
        Bag(game, Item(30, { loc = "INVTYPE_TRINKET" }))
        local rows = ns.GetGear()
        eq(Row(rows, "Trinket 2").bag.ilvl, 30)
        eq(Row(rows, "Trinket 1").bag, nil)
    end)
    it("looks in every bag", function()
        local ns, _, game = Start({ HeadSlot = Item(40) })
        game.bags[3] = { [5] = Item(77, { loc = "INVTYPE_HEAD" }) }
        eq(Row(ns.GetGear(), "Head").bag.ilvl, 77)
    end)

end)

describe("better weapons in the bags", function()
    it("suggests a better one-hander for a one-hander, and a two-hander for a two-hander", function()
        local ns, _, game = Start({ MainHandSlot = Item(40, { loc = "INVTYPE_WEAPON" }) })
        Bag(game, Item(60, { loc = "INVTYPE_2HWEAPON" }), Item(50, { loc = "INVTYPE_WEAPON", name = "Sword" }))
        truthy(Row(ns.GetGear(), "Main Hand").bag.link:find("Sword", 1, true), "never swaps to a two-hander")
        local two, _, game2 = Start({ MainHandSlot = Item(40, { twoHand = true }) })
        Bag(game2, Item(50, { loc = "INVTYPE_WEAPON" }), Item(60, { loc = "INVTYPE_2HWEAPON", name = "Maul" }))
        truthy(Row(two.GetGear(), "Main Hand").bag.link:find("Maul", 1, true))
    end)
    it("does not offer a two-hander while a shield is worn", function()
        local ns, _, game = Start({
            MainHandSlot = Item(40, { loc = "INVTYPE_WEAPON" }),
            SecondaryHandSlot = Item(40, { loc = "INVTYPE_SHIELD" }),
        })
        Bag(game, Item(90, { loc = "INVTYPE_2HWEAPON" }))
        eq(Row(ns.GetGear(), "Main Hand").bag, nil)
    end)
    it("offers a two-hander for an empty main hand when the off hand is empty too", function()
        local ns, _, game = Start({})
        Bag(game, Item(60, { loc = "INVTYPE_2HWEAPON" }))
        eq(Row(ns.GetGear(), "Main Hand").bag.ilvl, 60)
    end)
    it("suggests shields and held items for the off hand", function()
        local ns, _, game = Start({
            MainHandSlot = Item(40, { loc = "INVTYPE_WEAPON" }),
            SecondaryHandSlot = Item(30, { loc = "INVTYPE_SHIELD" }),
        })
        Bag(game, Item(45, { loc = "INVTYPE_SHIELD", name = "Tower" }), Item(44, { loc = "INVTYPE_HOLDABLE" }))
        truthy(Row(ns.GetGear(), "Off Hand").bag.link:find("Tower", 1, true))
    end)
    it("offers nothing for the off hand while a two-hander is worn", function()
        local ns, _, game = Start({ MainHandSlot = Item(40, { twoHand = true }) })
        Bag(game, Item(60, { loc = "INVTYPE_SHIELD" }))
        eq(Row(ns.GetGear(), "Off Hand").bag, nil)
    end)
    it("does not offer a one-hander for the off hand (it may not be able to dual wield)", function()
        local ns, _, game = Start({ MainHandSlot = Item(40, { loc = "INVTYPE_WEAPON" }) })
        Bag(game, Item(60, { loc = "INVTYPE_WEAPON" }))
        eq(Row(ns.GetGear(), "Off Hand").bag, nil)
    end)
end)

describe("looking in the bags", function()
    it("scans once, and again when the bags change", function()
        local ns, _, game = Start({ HeadSlot = Item(40) })
        Bag(game, Item(55, { loc = "INVTYPE_HEAD" }))
        ns.GetGear()
        local after = game.calls.bagSlots
        ns.GetGear()
        eq(game.calls.bagSlots, after, "no new scan")
        game.bags[0][2] = Item(80, { loc = "INVTYPE_HEAD" })
        game.fire("BAG_UPDATE_DELAYED")
        eq(Row(ns.GetGear(), "Head").bag.ilvl, 80)
        truthy(game.calls.bagSlots > after)
    end)
    it("checks an item's tooltip once", function()
        local ns, _, game = Start({ HeadSlot = Item(40) })
        Bag(game, Item(55, { loc = "INVTYPE_HEAD" }))
        ns.GetGear(); ns.GetGear(); ns.GetGear()
        eq(game.calls.bagTip, 1)
    end)
    it("asks again about usability after a level up", function()
        local ns, _, game = Start({ HeadSlot = Item(40) })
        Bag(game, Item(55, { loc = "INVTYPE_HEAD" }))
        ns.GetGear()
        game.fire("PLAYER_LEVEL_UP", 61)
        ns.GetGear()
        eq(game.calls.bagTip, 2)
    end)
    it("waits for item data and suggests once it arrives", function()
        local ns, _, game = Start({ HeadSlot = Item(40) })
        Bag(game, Item(55, { loc = "INVTYPE_HEAD" }))
        game.loaded = false
        local rows = ns.GetGear()
        eq(Row(rows, "Head").bag, nil)
        eq(ns.hasPending, true)
        game.loaded = true
        game.fire("GET_ITEM_INFO_RECEIVED")
        eq(Row(ns.GetGear(), "Head").bag.ilvl, 55)
    end)
    it("can be switched off, and then does not look", function()
        local ns, _, game = Start({ HeadSlot = Item(40) })
        Bag(game, Item(55, { loc = "INVTYPE_HEAD" }))
        ns.SetBagSuggestions(false)
        game.calls.bagSlots = 0
        local rows, summary = ns.GetGear()
        eq(Row(rows, "Head").bag, nil)
        eq(summary.bagUpgrades, 0)
        eq(game.calls.bagSlots, 0)
        ns.SetBagSuggestions(true)
        eq(Row(ns.GetGear(), "Head").bag.ilvl, 55)
    end)
    it("copes with a client that has no bag functions", function()
        local ns, env = Start({ HeadSlot = Item(40) })
        env.C_Container = nil
        local rows = ns.GetGear()
        eq(Row(rows, "Head").bag, nil)
    end)
end)

H.finish()
