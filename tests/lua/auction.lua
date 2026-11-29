package.path = "tests/lua/?.lua;" .. package.path
local H = require("harness")
local describe, it, eq, truthy = H.describe, H.it, H.eq, H.truthy

local DAY = 86400
local now = 1700000000

local function Load()
    local ns, env = H.NewAddon("RulZAuctionPriceTracker", { "Core.lua", "Data.lua" }, {
        GetServerTime = function() return now end,
        GetRealmName = function() return "Test Realm" end,
        GetNormalizedRealmName = function() return "TestRealm" end,
        UnitFactionGroup = function() return "Alliance" end,
        C_Item = {
            GetItemInfoInstant = function() return nil, nil, nil, nil, nil, 0 end, -- not gear
            GetItemNameByID = function(id) return "Item" .. id end,
            RequestLoadItemDataByID = function() end,
        },
    })
    RulZAuctionPriceTrackerDB = nil
    env.RulZAuctionPriceTrackerDB = nil
    ns.InitDB()
    return ns, env
end

describe("base 36 numbers", function()
    local ns = Load()
    it("round-trips small and large numbers", function()
        for _, n in ipairs({ 0, 1, 35, 36, 1295, 123456, 2 ^ 31, 99999999999 }) do
            eq(ns.DecodeBase36(ns.EncodeBase36(n)), n, "round trip of " .. n)
        end
    end)
    it("rejects bad text", function()
        eq(ns.DecodeBase36(""), nil)
        eq(ns.DecodeBase36("ABC"), nil)
        eq(ns.DecodeBase36("a-b"), nil)
        eq(ns.DecodeBase36("12345678901"), nil, "more than ten digits")
    end)
end)

describe("recording prices", function()
    it("keeps the lowest price and its quantity", function()
        local ns = Load()
        truthy(ns.RecordLow("100", 500, 3))
        local price = ns.GetPrice("100")
        eq(price.low, 500)
        eq(price.qty, 3)
        eq(price.seen, now)
    end)
    it("ignores unusable prices", function()
        local ns = Load()
        eq(ns.RecordLow("100", 0, 1), false)
        eq(ns.RecordLow("100", 0 / 0, 1), false)
        eq(ns.GetPrice("100"), nil)
    end)
    it("keeps the day's lowest price but the latest quantity", function()
        local ns = Load()
        ns.RecordLow("100", 500, 3)
        ns.RecordLow("100", 700, 9)
        ns.RecordLow("100", 400, 1)
        local history = ns.GetHistory("100")
        eq(#history, 1)
        eq(history[1].low, 400)
        eq(history[1].qty, 1)
    end)
    it("adds one history entry per day and drops days past 30", function()
        local ns = Load()
        for day = 0, 34 do
            now = 1700000000 + day * DAY
            ns.RecordLow("100", 100 + day, 1)
        end
        local history = ns.GetHistory("100")
        eq(#history, 30)
        eq(history[1].low, 100 + 5, "oldest kept day")
        eq(history[30].low, 100 + 34, "newest day")
        now = 1700000000
    end)
    it("shares data per realm and faction", function()
        local ns, env = Load()
        ns.RecordLow("100", 500, 1)
        env.UnitFactionGroup = function() return "Horde" end
        -- A new scope isn't cached until the faction is known, so ask afresh.
        ns.RecordLow("200", 300, 1)
        truthy(ns.GetPrice("200"))
    end)
end)

describe("full scans", function()
    it("takes the price at the 25% point of the quantity as market", function()
        local ns = Load()
        -- 10 at 100, 10 at 200, 10 at 300, 10 at 400: 25% of 40 is 10 -> price 100.
        ns.RecordFull("100", {
            { unitPrice = 300, quantity = 10 }, { unitPrice = 100, quantity = 10 },
            { unitPrice = 400, quantity = 10 }, { unitPrice = 200, quantity = 10 },
        })
        local price = ns.GetPrice("100")
        eq(price.low, 100)
        eq(price.qty, 40)
        eq(price.market, 100)
    end)
    it("moves the market up when cheap stock is small", function()
        local ns = Load()
        ns.RecordFull("100", {
            { unitPrice = 100, quantity = 1 }, { unitPrice = 200, quantity = 29 },
        })
        eq(ns.GetPrice("100").market, 200)
    end)
    it("skips junk listings and reports no result when none are usable", function()
        local ns = Load()
        eq(ns.RecordFull("100", { { unitPrice = 0, quantity = 5 }, "x" }), false)
        eq(ns.RecordFull("100", nil), false)
    end)
    it("uses the median of the recent days for market", function()
        local ns = Load()
        for day, price in ipairs({ 100, 900, 120 }) do
            now = 1700000000 + day * DAY
            ns.RecordFull("100", { { unitPrice = price, quantity = 1 } })
        end
        eq(ns.GetPrice("100").market, 120, "one outlier day doesn't move it")
        now = 1700000000
    end)
end)

describe("searching and sorting", function()
    local function Filled()
        local ns = Load()
        ns.RecordLow("1", 300, 1); ns.RememberName("1", "Linen Cloth", 1)
        ns.RecordLow("2", 100, 5); ns.RememberName("2", "Iron Ore", 1)
        ns.RecordLow("3", 200, 2); ns.RememberName("3", "Copper Bar", 1)
        return ns
    end
    local function Names(rows)
        local out = {}
        for i, row in ipairs(rows) do out[i] = row.name end
        return table.concat(out, ",")
    end
    it("sorts by name and price in both directions", function()
        local ns = Filled()
        eq(Names(ns.GetItems(nil, "name", true)), "Copper Bar,Iron Ore,Linen Cloth")
        eq(Names(ns.GetItems(nil, "low", true)), "Iron Ore,Copper Bar,Linen Cloth")
        eq(Names(ns.GetItems(nil, "low", false)), "Linen Cloth,Copper Bar,Iron Ore")
    end)
    it("searches names without case or patterns", function()
        local ns = Filled()
        eq(Names(ns.GetItems("  IRON ", "name", true)), "Iron Ore")
        eq(#ns.GetItems("%", "name", true), 0)
    end)
    it("counts items", function()
        eq(Filled().GetSummary().items, 3)
    end)
end)

describe("forgetting old items", function()
    it("removes items not seen for 60 days and their names", function()
        local ns = Load()
        ns.RecordLow("1", 100, 1); ns.RememberName("1", "Old", 1)
        now = now + 61 * DAY
        ns.RecordLow("2", 100, 1); ns.RememberName("2", "New", 1)
        eq(ns.PurgeStale(), 1)
        eq(ns.GetPrice("1"), nil)
        truthy(ns.GetPrice("2"))
        eq(ns.root.names["1"], nil)
        truthy(ns.root.names["2"])
        eq(ns.GetSummary().items, 1)
        now = 1700000000
    end)
    it("keeps everything recent and ignores corrupt records", function()
        local ns = Load()
        ns.RecordLow("1", 100, 1)
        ns.GetScopeData(true).items["bad"] = "not a record"
        eq(ns.PurgeStale(), 0)
        truthy(ns.GetPrice("1"))
    end)
end)

describe("saved data from the game", function()
    it("repairs settings of the wrong type", function()
        local ns, env = Load()
        env.RulZAuctionPriceTrackerDB = { settings = { scale = "big", sortKey = "bogus" }, names = 5 }
        ns.InitDB()
        eq(ns.db.scale, 1)
        eq(ns.db.sortKey, "name")
        eq(type(ns.root.names), "table")
    end)
end)

H.finish()
