package.path = "tests/lua/?.lua;" .. package.path
local H = require("harness")
local describe, it, eq, truthy = H.describe, H.it, H.eq, H.truthy

local DAY = 86400
local now = 1700000000

local function Load()
    local ns, env = H.NewAddon("RulZAuctionPriceTracker", { "Core.lua", "Data.lua", "Alerts.lua", "Bags.lua", "Export.lua", "Tooltip.lua" }, {
        GetServerTime = function() return now end,
        GetRealmName = function() return "Test Realm" end,
        GetNormalizedRealmName = function() return "TestRealm" end,
        UnitFactionGroup = function() return "Alliance" end,
        C_Item = {
            GetItemInfoInstant = function() return nil, nil, nil, nil, nil, 0 end, -- not gear
            GetItemNameByID = function(id) return "Item" .. id end,
            RequestLoadItemDataByID = function() end,
        },
        print = function() end,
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

describe("the margin", function()
    -- A record with no market price, as only a damaged or very old save would have.
    local function NoMarket(ns, key, low)
        ns.GetScopeData(true).items[key] = ns.EncodeBase36(low) .. "|" .. ns.EncodeBase36(now) .. "|1||"
    end
    local function Filled()
        local ns = Load()
        ns.RecordFull("1", { { unitPrice = 100, quantity = 1 } })
        ns.RememberName("1", "Cheap", 1)
        NoMarket(ns, "2", 200)
        ns.RememberName("2", "No market", 1)
        ns.RecordFull("3", { { unitPrice = 100, quantity = 1 }, { unitPrice = 400, quantity = 40 } })
        ns.RememberName("3", "Wide", 1)
        return ns
    end
    it("is how far the market price is above the lowest buyout", function()
        local ns = Load()
        ns.RecordFull("3", { { unitPrice = 100, quantity = 1 }, { unitPrice = 400, quantity = 40 } })
        local row = ns.GetItems("", "name", true)[1]
        eq(row.low, 100)
        eq(row.market, 400)
        H.near(row.margin, 3, 1e-9)
    end)
    it("is zero for an item seen only at one price", function()
        local ns = Load()
        ns.RecordLow("1", 100, 1)
        eq(ns.GetItems("", "name", true)[1].margin, 0)
    end)
    it("is nothing without a market price", function()
        local ns = Filled()
        for _, row in ipairs(ns.GetItems("", "name", true)) do
            if row.key == "2" then eq(row.margin, nil) end
        end
    end)
    it("sorts, with items that have none last", function()
        local ns = Filled()
        local function Keys(ascending)
            local out = {}
            for _, row in ipairs(ns.GetItems("", "margin", ascending)) do out[#out + 1] = row.key end
            return table.concat(out, ",")
        end
        eq(Keys(true), "1,3,2")
        eq(Keys(false), "3,1,2")
    end)
    it("is a setting the saved sort key may hold", function()
        local ns, env = Load()
        env.RulZAuctionPriceTrackerDB = { settings = { sortKey = "margin" } }
        ns.InitDB()
        eq(ns.db.sortKey, "margin")
    end)
end)

describe("typed amounts", function()
    local ns = Load()
    it("reads gold, silver and copper", function()
        eq(ns.ParseMoney("5g"), 50000)
        eq(ns.ParseMoney("1g 50s"), 15000)
        eq(ns.ParseMoney("1g50s20c"), 15020)
        eq(ns.ParseMoney("20s 5c"), 2005)
        eq(ns.ParseMoney("7c"), 7)
        eq(ns.ParseMoney("1.5g"), 15000)
        eq(ns.ParseMoney("1,200g"), 12000000)
        eq(ns.ParseMoney("  5G  "), 50000)
    end)
    it("takes a bare number as gold", function()
        eq(ns.ParseMoney("12"), 120000)
        eq(ns.ParseMoney("0.5"), 5000)
    end)
    it("refuses what is not an amount", function()
        for _, text in ipairs({ "", "g", "abc", "5x", "5g gold", "1g 2g", "0", "0g", "-5g", "5g -3s", "99999999g" }) do
            eq(ns.ParseMoney(text), nil, "'" .. text .. "'")
        end
        eq(ns.ParseMoney(nil), nil)
        eq(ns.ParseMoney(5), nil)
    end)
end)

describe("price alerts", function()
    local function WithPrints()
        local ns, env = Load()
        local said = {}
        env.print = function(...) said[#said + 1] = table.concat({ ... }, " ") end
        ns.RememberName("123", "Linen Cloth", 1)
        return ns, said
    end
    it("keeps, lists and removes alerts for this realm", function()
        local ns = WithPrints()
        truthy(ns.SetAlert("123", 5000))
        eq(ns.GetAlert("123"), 5000)
        ns.RecordLow("123", 7000, 1)
        local list = ns.GetAlertList()
        eq(#list, 1)
        eq(list[1].name, "Linen Cloth")
        eq(list[1].below, 5000)
        eq(list[1].low, 7000)
        truthy(ns.RemoveAlert("123"))
        eq(ns.GetAlert("123"), nil)
        eq(ns.RemoveAlert("123"), false)
    end)
    it("says so once when a recorded price drops below the amount", function()
        local ns, said = WithPrints()
        ns.SetAlert("123", 5000)
        ns.RecordLow("123", 6000, 1)
        eq(#said, 0, "not below yet")
        ns.RecordLow("123", 4000, 1)
        eq(#said, 1)
        truthy(said[1]:find("Price alert: Linen Cloth is at 40s, below your 50s alert."), said[1])
        ns.RecordLow("123", 3000, 1)
        ns.RecordLow("123", 4500, 1)
        eq(#said, 1, "still under it, so no repeat")
    end)
    it("says so again after the price has been back at the amount", function()
        local ns, said = WithPrints()
        ns.SetAlert("123", 5000)
        ns.RecordLow("123", 4000, 1)
        ns.RecordLow("123", 5000, 1) -- at the amount is not under it
        ns.RecordLow("123", 4999, 1)
        eq(#said, 2)
    end)
    it("does not announce a price that was already under the amount when it was set", function()
        local ns, said = WithPrints()
        ns.RecordLow("123", 4000, 1)
        ns.SetAlert("123", 5000)
        ns.RecordLow("123", 3900, 1)
        eq(#said, 0)
        ns.RecordLow("123", 6000, 1)
        ns.RecordLow("123", 4000, 1)
        eq(#said, 1)
    end)
    it("also hears of prices from a full scan", function()
        local ns, said = WithPrints()
        ns.SetAlert("123", 5000)
        ns.RecordFull("123", { { unitPrice = 3000, quantity = 5 } })
        eq(#said, 1)
    end)
    it("is kept apart for each realm and faction", function()
        local ns, env = Load()
        ns.SetAlert("123", 5000)
        env.GetNormalizedRealmName = function() return "OtherRealm" end
        env.GetRealmName = function() return "Other Realm" end
        -- The scope is remembered once the faction is known, so ask afresh through a new load.
        local other = Load()
        eq(other.GetAlert("123"), nil)
    end)
    it("refuses nonsense", function()
        local ns = Load()
        eq(ns.SetAlert("", 5000), false)
        eq(ns.SetAlert("123", 0), false)
        eq(ns.SetAlert(nil, 5000), false)
        eq(ns.SetAlert("123", "5g"), false)
    end)
    it("keeps the name of an item that has an alert when old items are forgotten", function()
        local ns = WithPrints()
        ns.RecordLow("123", 100, 1)
        ns.RecordLow("456", 100, 1)
        ns.RememberName("456", "Copper Bar", 1)
        ns.SetAlert("123", 50)
        now = now + 61 * DAY
        eq(ns.PurgeStale(), 2, "both prices are old and forgotten")
        eq(ns.GetPrice("123"), nil)
        eq(ns.root.names["123"], "1:Linen Cloth", "the alert still needs the name")
        eq(ns.root.names["456"], nil, "no alert, so the name goes")
        eq(ns.GetAlert("123"), 50, "and the alert stays")
        now = 1700000000
    end)
    it("ignores damaged saved alerts", function()
        local ns, said = WithPrints()
        ns.GetScopeData(true).alerts = { ["123"] = "junk", ["456"] = { below = "x" } }
        ns.RecordLow("123", 1, 1)
        eq(#said, 0)
        eq(#ns.GetAlertList(), 0)
        eq(ns.GetAlert("123"), nil)
    end)
end)

describe("the value of the bags", function()
    local function Bags(items, env)
        env.NUM_BAG_SLOTS = 1
        env.C_Container = {
            GetContainerNumSlots = function(bag) return bag == 0 and #items or 0 end,
            GetContainerItemInfo = function(bag, slot) if bag == 0 then return items[slot] end end,
        }
    end
    local function Entry(id, count, extra)
        local info = { itemID = id, stackCount = count, hyperlink = "item:" .. id .. "::::::::60|h[Item" .. id .. "]|h" }
        for k, v in pairs(extra or {}) do info[k] = v end
        return info
    end
    it("adds up the stacks at market price, and at the lowest buyout without one", function()
        local ns, env = Load()
        ns.RecordFull("1", { { unitPrice = 100, quantity = 1 }, { unitPrice = 400, quantity = 40 } }) -- market 400
        ns.RecordLow("2", 50, 1)
        Bags({ Entry(1, 5), Entry(2, 20), Entry(1, 3) }, env)
        local result = ns.GetBagValue()
        eq(result.total, 400 * 8 + 50 * 20)
        eq(#result.items, 2)
        eq(result.items[1].key, "1", "most valuable first")
        eq(result.items[1].count, 8, "stacks of one item are added up")
        eq(result.unpriced, 0)
    end)
    it("counts items without a saved price but not their value", function()
        local ns, env = Load()
        ns.RecordLow("1", 100, 1)
        Bags({ Entry(1, 1), Entry(9, 4) }, env)
        local result = ns.GetBagValue()
        eq(result.total, 100)
        eq(result.unpriced, 4)
    end)
    it("leaves out bound items, which can't be sold", function()
        local ns, env = Load()
        ns.RecordLow("1", 100, 1)
        Bags({ Entry(1, 1, { isBound = true }), Entry(1, 2) }, env)
        local result = ns.GetBagValue()
        eq(result.total, 200)
        eq(result.bound, 1)
    end)
    it("says what a vendor would pay for the same items", function()
        local ns, env = Load()
        env.C_Item.GetItemInfo = function() return "n", "l", 1, 1, 1, "", "", 1, "", 0, 30 end
        ns.RecordLow("1", 100, 1)
        Bags({ Entry(1, 4) }, env)
        eq(ns.GetBagValue().vendor, 120)
    end)
    it("says when an item's data is still loading", function()
        local ns, env = Load()
        env.C_Item.GetItemInfoInstant = function() return nil end -- not known yet
        Bags({ Entry(1, 1) }, env)
        local result = ns.GetBagValue()
        eq(result.pending, true)
        eq(result.total, 0)
    end)
    it("copes with a client with no bag functions or odd answers", function()
        local ns, env = Load()
        eq(ns.GetBagValue().total, 0)
        Bags({ "junk", false }, env)
        eq(ns.GetBagValue().total, 0)
        env.C_Container = nil
        eq(ns.GetBagValue().total, 0)
    end)
end)

describe("exporting", function()
    it("writes a header and a line per saved item, in the window's order", function()
        local ns = Load()
        ns.RecordFull("1", { { unitPrice = 100, quantity = 1 }, { unitPrice = 400, quantity = 40 } })
        ns.RememberName("1", "Linen Cloth", 1)
        ns.RecordLow("2", 50, 3); ns.RememberName("2", "Copper Bar", 1)
        local text, written, total = ns.BuildExport("", "name", true)
        local lines = {}
        for line in text:gmatch("[^\n]+") do lines[#lines + 1] = line end
        eq(lines[1], "item_id,key,name,lowest_copper,market_copper,quantity,last_seen_unix")
        eq(lines[2], "2,2,Copper Bar,50,50,3," .. now)
        eq(lines[3], "1,1,Linen Cloth,100,400,41," .. now)
        eq(written, 2); eq(total, 2)
    end)
    it("quotes names with commas and quotes", function()
        local ns = Load()
        ns.RecordLow("1", 5, 1)
        ns.RememberName("1", 'Sword of "Fury", Mk II', 1)
        local text = ns.BuildExport("", "name", true)
        truthy(text:find('"Sword of ""Fury"", Mk II"', 1, true), text)
    end)
    it("follows the search", function()
        local ns = Load()
        ns.RecordLow("1", 5, 1); ns.RememberName("1", "Linen Cloth", 1)
        ns.RecordLow("2", 5, 1); ns.RememberName("2", "Copper Bar", 1)
        local text, written, total = ns.BuildExport("linen", "name", true)
        eq(written, 1); eq(total, 1)
        truthy(text:find("Linen Cloth", 1, true))
        eq(text:find("Copper", 1, true), nil)
    end)
    it("stops at the most the window holds", function()
        local ns = Load()
        for id = 1, ns.EXPORT_MAX_ROWS + 5 do ns.RecordLow(tostring(id), 5, 1) end
        local _, written, total = ns.BuildExport("", "name", true)
        eq(written, ns.EXPORT_MAX_ROWS)
        eq(total, ns.EXPORT_MAX_ROWS + 5)
    end)
    it("has only the header with nothing saved", function()
        local ns = Load()
        local text, written = ns.BuildExport("", "name", true)
        eq(written, 0)
        eq(text, "item_id,key,name,lowest_copper,market_copper,quantity,last_seen_unix\n")
    end)
end)

H.finish()
