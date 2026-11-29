package.path = "tests/lua/?.lua;" .. package.path
-- Runs the real window code against stand-in frames and checks the text it shows.
local H = require("harness")
local describe, it, eq, truthy = H.describe, H.it, H.eq, H.truthy

local now = 1700000000

local function Start()
    local said = {}
    local ns, env = H.NewAddon("RulZAuctionPriceTracker",
        { "Core.lua", "Data.lua", "Alerts.lua", "Bags.lua", "Export.lua", "Scan.lua", "Tooltip.lua", "UI.lua" }, {
        GetServerTime = function() return now end,
        GetRealmName = function() return "Test Realm" end,
        GetNormalizedRealmName = function() return "TestRealm" end,
        UnitFactionGroup = function() return "Alliance" end,
        C_Item = {
            GetItemInfoInstant = function() return nil, nil, nil, nil, nil, 0 end,
            GetItemNameByID = function(id) return "Item" .. id end,
            RequestLoadItemDataByID = function() end,
        },
        UIParent = {}, UISpecialFrames = {}, tinsert = table.insert, SlashCmdList = {},
        strtrim = function(text) return (text:gsub("^%s+", ""):gsub("%s+$", "")) end,
        GameTooltip = { IsShown = function() return false end },
        GetCursorPosition = function() return 0, 0 end,
        IsShiftKeyDown = function() return false end,
        print = function(...) said[#said + 1] = table.concat({ ... }, " ") end,
    }, true)
    local engine = env.frames[1]
    env.RulZAuctionPriceTrackerDB = nil
    engine.scripts.OnEvent(engine, "ADDON_LOADED", "RulZAuctionPriceTracker")
    local function command(text)
        said = {}
        env.SlashCmdList["RULZAUCTIONPRICETRACKER"](text)
        return table.concat(said, "\n")
    end
    return ns, env, command, function() return said end
end

local function Shown(env, pattern)
    for _, frame in ipairs(env.allFrames) do
        local text = rawget(frame, "text")
        if type(text) == "string" and text:find(pattern) then return text end
    end
end

local function WithItems()
    local ns, env, command, said = Start()
    ns.SetPanelShown(true)
    ns.RecordFull("123", { { unitPrice = 100, quantity = 1 }, { unitPrice = 400, quantity = 40 } })
    ns.RememberName("123", "Linen Cloth", 1)
    ns.RecordLow("456", 50, 3)
    ns.RememberName("456", "Copper Bar", 1)
    return ns, env, command, said
end

describe("the window", function()
    it("builds and shows saved items", function()
        local ns = Start()
        ns.SetPanelShown(true)
        ns.RecordLow("1", 100, 1)
    end)
    it("shows the margin of each item beside its prices", function()
        local _, env = WithItems()
        truthy(Shown(env, "^%+300%%$"), "300% above the lowest")
        truthy(Shown(env, "^%+0%%$"), "an item with one price")
    end)
    it("has a margin column header that sorts", function()
        local _, env = WithItems()
        truthy(Shown(env, "^Margin"))
    end)
end)

describe("the commands", function()
    it("shows the value of the bags", function()
        local ns, env, command = WithItems()
        env.NUM_BAG_SLOTS = 0
        env.C_Container = {
            GetContainerNumSlots = function() return 2 end,
            GetContainerItemInfo = function(_, slot)
                if slot == 1 then return { itemID = 123, stackCount = 10, hyperlink = "item:123::::::::60|h[Linen Cloth]|h" } end
                return { itemID = 999, stackCount = 2, hyperlink = "item:999::::::::60|h[Unknown]|h" }
            end,
        }
        local text = command("bags")
        truthy(text:find("fetch about 40s"), text) -- 10 at 400 copper
        truthy(text:find("Linen Cloth.* x10: 40s"), text)
        truthy(text:find("2 items have no saved price"), text)
        eq(ns.GetBagValue().total, 4000)
    end)
    it("says when there is nothing to value", function()
        local _, _, command = Start()
        truthy(command("bags"):find("no item in your bags"))
    end)
    it("sets, lists and removes an alert for an item given by link", function()
        local ns, _, command = WithItems()
        local link = "|cff1eff00|Hitem:123::::::::60|h[Linen Cloth]|h|r"
        local text = command("alert " .. link .. " 3s 50c")
        truthy(text:find("Alert set: Linen Cloth below 3s 50c"), text)
        eq(ns.GetAlert("123"), 350)
        truthy(command("alerts"):find("Linen Cloth: below 3s 50c %(saved lowest: 1s%)"))
        truthy(command("alert remove " .. link):find("alert removed for Linen Cloth"))
        eq(ns.GetAlert("123"), nil)
        truthy(command("alerts"):find("no price alerts"))
        truthy(command("alert remove " .. link):find("no alert set"))
    end)
    it("uses the item selected in the window when no link is given", function()
        local ns, env, command = WithItems()
        truthy(command("alert 5g"):find("which item"), "nothing selected yet, so it asks")
        local clicked
        for _, frame in ipairs(env.allFrames) do
            local item = rawget(frame, "item")
            if item and frame.scripts and frame.scripts.OnClick and not clicked then
                clicked = item
                frame.scripts.OnClick(frame)
            end
        end
        truthy(clicked, "a row to click")
        eq(ns.GetSelectedKey(), clicked.key)
        truthy(command("alert 40c"):find("Alert set: .* below 40c"))
        eq(ns.GetAlert(clicked.key), 40)
    end)
    it("says what was wrong with an alert command", function()
        local _, _, command = WithItems()
        local link = "|Hitem:123::::::::60|h[Linen Cloth]|h"
        truthy(command("alert " .. link .. " lots"):find("amount wasn't clear"))
        truthy(command("alert 5g"):find("which item"))
        truthy(command("alert"):find("which item"))
    end)
    it("tells you when a price drops below an alert", function()
        local ns, _, command, said = WithItems()
        command("alert |Hitem:456::::::::60|h[Copper Bar]|h 40c")
        ns.RecordLow("456", 30, 1)
        truthy(table.concat(said(), "\n"):find("Price alert: Copper Bar is at 30c, below your 40c alert."))
    end)
    it("opens the export window with the saved prices selected for copying", function()
        local _, env, command = WithItems()
        command("export")
        local text = Shown(env, "^item_id,key,name")
        truthy(text, "the exported text")
        truthy(text:find("123,123,Linen Cloth,100,400,41," .. now, 1, true), text)
        truthy(Shown(env, "^2 of 2 items"), "the note above it")
    end)
    it("says when there is nothing to export", function()
        local _, env, command = Start()
        command("export")
        truthy(Shown(env, "^No saved prices to export"))
    end)
    it("lists the new commands in the help", function()
        local _, _, command = Start()
        local text = command("help")
        truthy(text:find("bags") and text:find("export") and text:find("alerts") and text:find("alert %["), text)
    end)
end)

H.finish()
