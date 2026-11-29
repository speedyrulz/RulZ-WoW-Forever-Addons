-- RulZ Auction and Price Tracker: the saved prices as text to copy out of the game.
local ADDON_NAME, ns = ...

local MAX_ROWS = 3000 -- a window of text this long is about as much as the game's edit box handles well

local function Quote(text)
    if text:find('[",\n]') then
        return '"' .. text:gsub('"', '""') .. '"'
    end
    return text
end

local HEADER = "item_id,key,name,lowest_copper,market_copper,quantity,last_seen_unix"

-- CSV of the saved prices for this realm, by the same search and sort as the window. Returns the text,
-- the rows written and the rows there were (the text stops at MAX_ROWS).
function ns.BuildExport(searchText, sortKey, ascending)
    local items = ns.GetItems(searchText, sortKey, ascending) or {}
    local lines = { HEADER }
    for index = 1, math.min(#items, MAX_ROWS) do
        local item = items[index]
        lines[#lines + 1] = table.concat({
            tostring(item.id or ""), Quote(item.key), Quote(item.name or ""), tostring(item.low or ""),
            tostring(item.market or ""), tostring(item.qty or ""), tostring(item.seen or ""),
        }, ",")
    end
    return table.concat(lines, "\n") .. "\n", math.min(#items, MAX_ROWS), #items
end

ns.EXPORT_MAX_ROWS = MAX_ROWS
