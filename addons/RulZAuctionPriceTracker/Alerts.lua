-- RulZ Auction and Price Tracker: price alerts. An alert watches one item on this realm and tells
-- you once when a price recorded for it drops below the amount you set.
local ADDON_NAME, ns = ...

local floor = math.floor
local strlower = string.lower
local MAX_ALERT_COPPER = 1000000 * 10000 -- a million gold

local IsSecret = ns.IsSecret

-- Money text ------------------------------------------------------------------

-- "5g", "1g 50s", "20s 5c", "1.5g" and so on, in copper. A bare number is gold. nil when it isn't a
-- usable amount.
function ns.ParseMoney(text)
    if type(text) ~= "string" or IsSecret(text) then return nil end
    text = strlower(text):gsub(",", ""):gsub("^%s+", ""):gsub("%s+$", "")
    local copper
    if text:find("^%d+%.?%d*$") then
        copper = tonumber(text) * 10000
    else
        local units = { g = 10000, s = 100, c = 1 }
        local seen, total = {}, 0
        local rest = text:gsub("(%d+%.?%d*)%s*([gsc])", function(number, unit)
            if seen[unit] then return nil end -- "1g 2g" is not an amount
            seen[unit] = true
            total = total + tonumber(number) * units[unit]
            return ""
        end)
        if next(seen) == nil or rest:find("%S") then return nil end
        copper = total
    end
    copper = floor(copper + 0.5)
    if copper < 1 or copper > MAX_ALERT_COPPER then return nil end
    return copper
end

-- Alerts ----------------------------------------------------------------------

local function Table(create)
    local data = ns.GetScopeData(create)
    if not data then return nil end
    if type(data.alerts) ~= "table" then
        if not create then return nil end
        data.alerts = {}
    end
    return data.alerts
end

-- The name to show for an item key.
function ns.DisplayName(key)
    local root = ns.root
    local stored = root and root.names and root.names[key]
    local name = type(stored) == "string" and stored:match("^%d+:(.*)$")
    if name then return name end
    return "Item " .. tostring(key:match("^(%d+)") or key)
end

function ns.SetAlert(key, below)
    if type(key) ~= "string" or key == "" or type(below) ~= "number" or below < 1 then return false end
    local alerts = Table(true)
    if not alerts then return false end
    -- A price already under the amount is announced at once, so say nothing more for it now.
    local price = ns.GetPrice(key)
    alerts[key] = { below = floor(below), notified = (price and price.low < below) or nil }
    ns.Fire("ALERTS")
    return true
end

function ns.RemoveAlert(key)
    local alerts = Table(false)
    if not alerts or alerts[key] == nil then return false end
    alerts[key] = nil
    ns.Fire("ALERTS")
    return true
end

function ns.GetAlert(key)
    local alerts = Table(false)
    local alert = alerts and type(key) == "string" and alerts[key]
    if type(alert) ~= "table" or type(alert.below) ~= "number" then return nil end
    return alert.below
end

-- { { key, name, below, low }, ... } by name; low is the saved lowest buyout, if any.
function ns.GetAlertList()
    local out = {}
    local alerts = Table(false)
    if not alerts then return out end
    for key, alert in pairs(alerts) do
        if type(key) == "string" and type(alert) == "table" and type(alert.below) == "number" then
            local price = ns.GetPrice(key)
            out[#out + 1] = { key = key, name = ns.DisplayName(key), below = alert.below, low = price and price.low }
        end
    end
    table.sort(out, function(a, b)
        if a.name ~= b.name then return a.name < b.name end
        return a.key < b.key
    end)
    return out
end

local function Say(text)
    if type(print) == "function" then print(ns.PREFIX .. text) end
end

-- Called with every price recorded. Says so once when it is under the alert, and again only after
-- the price has been back at or above it.
function ns.CheckAlert(key, low)
    local alerts = Table(false)
    local alert = alerts and alerts[key]
    if type(alert) ~= "table" or type(alert.below) ~= "number" or type(low) ~= "number" then return end
    if low < alert.below then
        if not alert.notified then
            alert.notified = true
            Say(string.format("Price alert: %s is at %s, below your %s alert.", ns.DisplayName(key),
                ns.FormatMoney(low), ns.FormatMoney(alert.below)))
        end
    elseif alert.notified then
        alert.notified = nil
    end
end
