-- RulZ Auction and Price Tracker: what the items in your bags would fetch at the auction house,
-- from the prices saved for this realm.
local ADDON_NAME, ns = ...

local floor = math.floor
local TOP_COUNT = 5

local IsSecret = ns.IsSecret

local function ContainerInfo(bag, slot)
    local fetch = C_Container and C_Container.GetContainerItemInfo
    if not fetch then return nil end
    local ok, info = pcall(fetch, bag, slot)
    if ok and type(info) == "table" and not IsSecret(info) then return info end
end

local function SlotCount(bag)
    local count = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
    local ok, n = pcall(count or function() return 0 end, bag)
    return ok and type(n) == "number" and not IsSecret(n) and n or 0
end

-- Adds up the bags. Soulbound items can't be sold at the auction house, so they are left out. The
-- price used is the market price where one is saved, else the lowest buyout. Returns:
--   items      { key, link, count, unit, value, vendor } by value, highest first
--   total      the auction value of the items that have a saved price
--   vendor     what a vendor would pay for those same items
--   unpriced   how many items have no saved price (their vendor value is not counted)
--   bound      how many bound stacks were left out
--   pending    true when some item's data hasn't loaded, so the figures may be short
function ns.GetBagValue()
    local byKey, order = {}, {}
    local result = { items = {}, total = 0, vendor = 0, unpriced = 0, bound = 0, pending = false }
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, SlotCount(bag) do
            local info = ContainerInfo(bag, slot)
            local link = info and ns.Clean(info.hyperlink)
            if info and info.isBound then
                result.bound = result.bound + 1
            elseif info and (link or info.itemID) then
                local key, pending = ns.KeyFromLink(link or info.itemID)
                if pending then
                    result.pending = true
                elseif key then
                    local entry = byKey[key]
                    if not entry then
                        entry = { key = key, link = link, id = ns.Clean(info.itemID), count = 0 }
                        byKey[key] = entry
                        order[#order + 1] = entry
                    end
                    local stack = ns.Clean(info.stackCount)
                    entry.count = entry.count + (type(stack) == "number" and stack >= 1 and floor(stack) or 1)
                end
            end
        end
    end
    for _, entry in ipairs(order) do
        local price = ns.GetPrice(entry.key)
        entry.unit = price and (price.market or price.low) or nil
        if entry.unit then
            entry.value = entry.unit * entry.count
            entry.vendor = (ns.SellPrice and ns.SellPrice(entry.link, entry.id) or 0) * entry.count
            result.total = result.total + entry.value
            result.vendor = result.vendor + entry.vendor
            result.items[#result.items + 1] = entry
        else
            result.unpriced = result.unpriced + entry.count
        end
    end
    table.sort(result.items, function(a, b)
        if a.value ~= b.value then return a.value > b.value end
        return a.key < b.key
    end)
    return result
end

ns.BAG_TOP_COUNT = TOP_COUNT
