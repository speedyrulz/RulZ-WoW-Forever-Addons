-- RulZ Equipment Tracker: saved variables, events and reading the equipped gear.
local ADDON_NAME, ns = ...

local REFRESH_DELAY = 0.2         -- seconds; bursts of events become one refresh
local UPGRADE_COUNT = 3           -- this many of the lowest item levels are marked for upgrade
local DEFAULT_MINIMAP_ANGLE = 245 -- the Level Up Tracker's button sits at 215
local TWO_HAND_LOC = "INVTYPE_2HWEAPON"
local EQUIP_TRIGGER_FALLBACK = "Equip:"
local EQUIP_COLOR = "|cff1eff00"
local ENCHANT_MIN_QUALITY = 2     -- no enchant warning for grey and white items
local SCAN_TIP_NAME = "RulZEquipmentTrackerScanTip"
local RED_MIN, OTHER_MAX = 0.9, 0.25 -- the game draws what you can't use in red

-- A slot at or below this share of its durability is flagged.
ns.LOW_DURABILITY = 0.30

ns.SORT_MODES = {
    { key = "slot", label = "Slot order" },
    { key = "ilvl", label = "Lowest ilvl first" },
}

-- Rows follow this order. Shirt and tabard are left out: they carry no stats.
local SLOT_DEFINITIONS = {
    { name = "HeadSlot",          label = "Head" },
    { name = "NeckSlot",          label = "Neck" },
    { name = "ShoulderSlot",      label = "Shoulder" },
    { name = "BackSlot",          label = "Back", enchant = true },
    { name = "ChestSlot",         label = "Chest", enchant = true },
    { name = "WristSlot",         label = "Wrist", enchant = true },
    { name = "HandsSlot",         label = "Hands", enchant = true },
    { name = "WaistSlot",         label = "Waist" },
    { name = "LegsSlot",          label = "Legs" },
    { name = "FeetSlot",          label = "Feet", enchant = true },
    { name = "Finger0Slot",       label = "Finger 1" },
    { name = "Finger1Slot",       label = "Finger 2" },
    { name = "Trinket0Slot",      label = "Trinket 1" },
    { name = "Trinket1Slot",      label = "Trinket 2" },
    { name = "MainHandSlot",      label = "Main Hand", mainHand = true, enchant = true },
    { name = "SecondaryHandSlot", label = "Off Hand",  offHand = true, enchant = true },
    { name = "RangedSlot",        label = "Ranged/Relic" },
}

-- Where each kind of item can be worn. Only slots that can be told apart are listed: a one-hander
-- goes in the main hand here, and shirts, tabards and bags are left out.
local EQUIP_LOC_SLOTS = {
    INVTYPE_HEAD = { "HeadSlot" }, INVTYPE_NECK = { "NeckSlot" }, INVTYPE_SHOULDER = { "ShoulderSlot" },
    INVTYPE_CLOAK = { "BackSlot" }, INVTYPE_CHEST = { "ChestSlot" }, INVTYPE_ROBE = { "ChestSlot" },
    INVTYPE_WRIST = { "WristSlot" }, INVTYPE_HAND = { "HandsSlot" }, INVTYPE_WAIST = { "WaistSlot" },
    INVTYPE_LEGS = { "LegsSlot" }, INVTYPE_FEET = { "FeetSlot" },
    INVTYPE_FINGER = { "Finger0Slot", "Finger1Slot" }, INVTYPE_TRINKET = { "Trinket0Slot", "Trinket1Slot" },
    INVTYPE_WEAPON = { "MainHandSlot" }, INVTYPE_WEAPONMAINHAND = { "MainHandSlot" },
    INVTYPE_2HWEAPON = { "MainHandSlot" },
    INVTYPE_SHIELD = { "SecondaryHandSlot" }, INVTYPE_HOLDABLE = { "SecondaryHandSlot" },
    INVTYPE_WEAPONOFFHAND = { "SecondaryHandSlot" },
    INVTYPE_RANGED = { "RangedSlot" }, INVTYPE_RANGEDRIGHT = { "RangedSlot" },
    INVTYPE_THROWN = { "RangedSlot" }, INVTYPE_RELIC = { "RangedSlot" },
}
local OFFHAND_LOCS = { INVTYPE_SHIELD = true, INVTYPE_HOLDABLE = true, INVTYPE_WEAPONOFFHAND = true }
local NO_ENCHANT_LOCS = { INVTYPE_HOLDABLE = true } -- an item held in the off hand has nothing to enchant

-- Stats shown first, in this order, with short names. Anything else the item
-- has follows, sorted by its localized name. "plain" skips the plus sign and
-- "decimals" keeps one decimal place.
local STAT_ORDER = {
    { key = "ITEM_MOD_STRENGTH_SHORT",      short = "Str" },
    { key = "ITEM_MOD_AGILITY_SHORT",       short = "Agi" },
    { key = "ITEM_MOD_STAMINA_SHORT",       short = "Sta" },
    { key = "ITEM_MOD_INTELLECT_SHORT",     short = "Int" },
    { key = "ITEM_MOD_SPIRIT_SHORT",        short = "Spi" },
    { key = "RESISTANCE0_NAME",             short = "Armor", plain = true },
    { key = "ITEM_MOD_ARMOR_SHORT",         short = "Armor", plain = true },
    { key = "RESISTANCE1_NAME",             short = "Holy Res" },
    { key = "RESISTANCE2_NAME",             short = "Fire Res" },
    { key = "RESISTANCE3_NAME",             short = "Nature Res" },
    { key = "RESISTANCE4_NAME",             short = "Frost Res" },
    { key = "RESISTANCE5_NAME",             short = "Shadow Res" },
    { key = "RESISTANCE6_NAME",             short = "Arcane Res" },
    { key = "ITEM_MOD_ATTACK_POWER_SHORT",  short = "AP" },
    { key = "ITEM_MOD_RANGED_ATTACK_POWER_SHORT", short = "RAP" },
    { key = "ITEM_MOD_SPELL_POWER_SHORT",   short = "SP" },
    { key = "ITEM_MOD_SPELL_DAMAGE_DONE_SHORT", short = "Spell Dmg" },
    { key = "ITEM_MOD_HEALING_DONE_SHORT",  short = "Healing" },
    { key = "ITEM_MOD_CRIT_RATING_SHORT",   short = "Crit" },
    { key = "ITEM_MOD_HIT_RATING_SHORT",    short = "Hit" },
    { key = "ITEM_MOD_DEFENSE_SKILL_RATING_SHORT", short = "Defense" },
    { key = "ITEM_MOD_DODGE_RATING_SHORT",  short = "Dodge" },
    { key = "ITEM_MOD_PARRY_RATING_SHORT",  short = "Parry" },
    { key = "ITEM_MOD_BLOCK_RATING_SHORT",  short = "Block" },
    { key = "ITEM_MOD_MANA_REGENERATION_SHORT", short = "MP5" },
    { key = "ITEM_MOD_HEALTH_REGENERATION_SHORT", short = "HP5" },
    { key = "ITEM_MOD_DAMAGE_PER_SECOND_SHORT", short = "DPS", plain = true, decimals = true },
}

-- "Equip:" lines are shortened when they match a known English sentence. Any
-- other line (or another language) is kept whole and cut by the row's width.
local EFFECT_RULES = {
    { "^Increases damage and healing done by magical spells and effects by up to (%d+)%.?$", "+%1 Spell Dmg" },
    { "^Increases healing done by spells and effects by up to (%d+)%.?$", "+%1 Healing" },
    { "^Increases damage done by (%a+) spells and effects by up to (%d+)%.?$", "+%2 %1 Dmg" },
    { "^Improves your chance to get a critical strike with spells by (%d+)%%%.?$", "+%1%% Spell Crit" },
    { "^Improves your chance to get a critical strike by (%d+)%%%.?$", "+%1%% Crit" },
    { "^Improves your chance to hit with spells by (%d+)%%%.?$", "+%1%% Spell Hit" },
    { "^Improves your chance to hit by (%d+)%%%.?$", "+%1%% Hit" },
    { "^Increases your chance to dodge an attack by (%d+)%%%.?$", "+%1%% Dodge" },
    { "^Increases your chance to parry an attack by (%d+)%%%.?$", "+%1%% Parry" },
    { "^Increases your chance to block attacks with a shield by (%d+)%%%.?$", "+%1%% Block" },
    { "^Increases the block value of your shield by (%d+)%.?$", "+%1 Block Value" },
    { "^Restores (%d+) mana per 5 sec%.?$", "+%1 MP5" },
    { "^Restores (%d+) health per 5 sec%.?$", "+%1 HP5" },
    { "^Increases attack power by (%d+)%.?$", "+%1 AP" },
    { "^%+(%d+) Attack Power%.?$", "+%1 AP" },
    { "^Increases defense by (%d+)%.?$", "+%1 Defense" },
}

local db
local slots              -- resolved lazily: { label, id, emptyTexture, mainHand, offHand }
local statCache = {}     -- item link -> finished stat line
local scanTip
local socketCache = {}   -- item ID -> sockets on the bare item
local usableCache = {}   -- item link -> whether this character can use it
local bagCache           -- gear found in the bags, kept until the bags change
local bagDirty, bagPending = true, false
local refreshQueued = false
ns.hasPending = false    -- true while some item's data hasn't arrived yet

-- Values are checked in case the client marks them as secret; arithmetic or a
-- boolean test on a secret value raises an error.
local function IsSecret(value)
    return issecretvalue and issecretvalue(value)
end
ns.IsSecret = IsSecret

local function Clean(value)
    if IsSecret(value) then
        return nil
    end
    return value
end

local function InitDB()
    RulZEquipmentTrackerCharDB = RulZEquipmentTrackerCharDB or {}
    db = RulZEquipmentTrackerCharDB
    if db.shown == nil then db.shown = false end
    db.sortMode = db.sortMode or "slot"
    db.minimapAngle = db.minimapAngle or DEFAULT_MINIMAP_ANGLE
    db.minimapHidden = db.minimapHidden == true
    db.scale = db.scale or 1
    if db.warnings == nil then db.warnings = true end
    if db.bagSuggestions == nil then db.bagSuggestions = true end
    ns.db = db
end

-- Slot IDs come from the game, never from fixed numbers. A slot this client
-- doesn't have is skipped.
function ns.GetSlots()
    if slots then
        return slots
    end
    slots = {}
    for _, definition in ipairs(SLOT_DEFINITIONS) do
        local ok, id, emptyTexture = pcall(GetInventorySlotInfo, definition.name)
        if ok and type(id) == "number" then
            slots[#slots + 1] = {
                name = definition.name,
                enchant = definition.enchant,
                label = definition.label,
                id = id,
                emptyTexture = emptyTexture,
                mainHand = definition.mainHand,
                offHand = definition.offHand,
            }
        end
    end
    return slots
end

-- Item data ------------------------------------------------------------------

-- name, link, quality, item level, required level, ..., equip location
local function FetchItemInfo(link)
    local fetch = GetItemInfo or (C_Item and C_Item.GetItemInfo)
    if not fetch then return end
    return fetch(link)
end

local function ItemLevel(link, fallback)
    local level
    if C_Item and C_Item.GetDetailedItemLevelInfo then
        level = C_Item.GetDetailedItemLevelInfo(link)
    elseif GetDetailedItemLevelInfo then
        level = GetDetailedItemLevelInfo(link)
    end
    level = Clean(level)
    if type(level) ~= "number" or level <= 0 then
        level = Clean(fallback)
    end
    if type(level) ~= "number" then
        return nil
    end
    return level
end

-- Available straight away, with no wait for the item to be cached.
local function EquipLocation(link)
    local instant = GetItemInfoInstant or (C_Item and C_Item.GetItemInfoInstant)
    if not instant then return nil end
    return Clean((select(4, instant(link))))
end

local function ReadStatTable(link)
    local fetch = (C_Item and C_Item.GetItemStats) or GetItemStats
    if not fetch then return {} end
    local ok, stats = pcall(fetch, link)
    if ok and type(stats) == "table" then
        return stats
    end
    return {}
end

local function LocalizedStatName(key)
    local text = _G[key]
    if type(text) == "string" then
        return text
    end
    local words = key:gsub("^ITEM_MOD_", ""):gsub("_SHORT$", ""):gsub("_", " "):lower()
    return (words:gsub("(%a)(%w*)", function(first, rest) return first:upper() .. rest end))
end

local function FormatStat(entry, value)
    if entry.decimals then
        return string.format("%.1f %s", value, entry.short)
    end
    local rounded = math.floor(value + 0.5)
    if entry.plain then
        return string.format("%d %s", rounded, entry.short)
    end
    return string.format("+%d %s", rounded, entry.short)
end

local function StatParts(link)
    local stats = ReadStatTable(link)
    local parts, used = {}, {}
    for _, entry in ipairs(STAT_ORDER) do
        local value = stats[entry.key]
        if type(value) == "number" and value ~= 0 and not used[entry.short] then
            used[entry.short] = true
            parts[#parts + 1] = FormatStat(entry, value)
        end
    end
    local others = {}
    for key, value in pairs(stats) do
        if type(key) == "string" and type(value) == "number" and value ~= 0
            and not key:find("^EMPTY_SOCKET") then
            local known = false
            for _, entry in ipairs(STAT_ORDER) do
                if entry.key == key then known = true break end
            end
            if not known then
                others[#others + 1] = { name = LocalizedStatName(key), value = value }
            end
        end
    end
    table.sort(others, function(a, b) return a.name < b.name end)
    for _, other in ipairs(others) do
        parts[#parts + 1] = string.format("+%d %s", math.floor(other.value + 0.5), other.name)
    end
    return parts
end

-- Tooltip text -----------------------------------------------------------------

local function StripColors(text)
    return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

local function TooltipLinesFromData(slot)
    if not (C_TooltipInfo and C_TooltipInfo.GetInventoryItem) then
        return nil
    end
    local data = C_TooltipInfo.GetInventoryItem("player", slot)
    if type(data) ~= "table" or type(data.lines) ~= "table" then
        return nil
    end
    local texts = {}
    for _, line in ipairs(data.lines) do
        local text = line and line.leftText
        if not IsSecret(text) and type(text) == "string" then
            texts[#texts + 1] = StripColors(text)
        end
    end
    return #texts > 0 and texts or nil
end

local function ScanTip()
    if not scanTip then
        scanTip = CreateFrame("GameTooltip", SCAN_TIP_NAME, nil, "GameTooltipTemplate")
    end
    return scanTip
end

local function TooltipLinesFromScan(slot)
    ScanTip()
    scanTip:SetOwner(WorldFrame, "ANCHOR_NONE")
    scanTip:ClearLines()
    scanTip:SetInventoryItem("player", slot)
    local texts = {}
    for index = 1, scanTip:NumLines() do
        local region = _G[SCAN_TIP_NAME .. "TextLeft" .. index]
        local text = region and region:GetText()
        if not IsSecret(text) and type(text) == "string" then
            texts[#texts + 1] = StripColors(text)
        end
    end
    return #texts > 0 and texts or nil
end

local function ShortenEffect(text)
    for _, rule in ipairs(EFFECT_RULES) do
        local result, count = text:gsub(rule[1], rule[2])
        if count > 0 then
            return result
        end
    end
    return (text:gsub("%.$", ""))
end

-- Green "Equip:" lines of the item in a slot, shortened. Returns nil while the
-- tooltip has no text yet (item data still loading).
local function EquipEffects(slot)
    local texts = TooltipLinesFromData(slot) or TooltipLinesFromScan(slot)
    if not texts then
        return nil
    end
    local trigger = ITEM_SPELL_TRIGGER_ONEQUIP
    if type(trigger) ~= "string" or trigger == "" then
        trigger = EQUIP_TRIGGER_FALLBACK
    end
    local effects = {}
    for _, text in ipairs(texts) do
        if text:sub(1, #trigger) == trigger then
            local body = text:sub(#trigger + 1):match("^%s*(.-)%s*$")
            if body ~= "" then
                effects[#effects + 1] = EQUIP_COLOR .. ShortenEffect(body) .. "|r"
            end
        end
    end
    return effects
end

-- Returns the compact stat line and whether it is final (cached by link).
local function StatLine(link, slot)
    local cached = statCache[link]
    if cached then
        return cached, true
    end
    local effects = EquipEffects(slot)
    local parts = StatParts(link)
    local text = table.concat(parts, "  ")
    if effects and #effects > 0 then
        text = text .. (text ~= "" and "  " or "") .. table.concat(effects, "  ")
    end
    if effects then
        statCache[link] = text
        return text, true
    end
    return text, false
end

-- Enchants, sockets and durability ---------------------------------------------

-- The enchant ID and the four gem IDs in an item link; 0 for none.
local function LinkEnchantAndGems(link)
    local enchant, g1, g2, g3, g4 = link:match("item:%d+:(%d*):(%d*):(%d*):(%d*):(%d*)")
    return tonumber(enchant) or 0, { tonumber(g1) or 0, tonumber(g2) or 0, tonumber(g3) or 0, tonumber(g4) or 0 }
end

local function NeedsEnchant(slotInfo, link, quality)
    if not slotInfo.enchant or type(quality) ~= "number" or quality < ENCHANT_MIN_QUALITY then
        return false
    end
    if slotInfo.offHand and NO_ENCHANT_LOCS[EquipLocation(link)] then
        return false
    end
    return (LinkEnchantAndGems(link)) == 0
end

-- Sockets the item has when bare. The link of a worn item can't say: the game lists only the
-- sockets still empty, or none, depending on the client.
local function TotalSockets(link)
    local id = link:match("item:(%d+)")
    if not id then return 0 end
    if socketCache[id] then return socketCache[id] end
    local stats = ReadStatTable("item:" .. id)
    local total = 0
    for key, value in pairs(stats) do
        if type(key) == "string" and key:find("^EMPTY_SOCKET") and type(value) == "number" then
            total = total + value
        end
    end
    if next(stats) ~= nil then socketCache[id] = total end -- an empty answer may just be data still loading
    return total
end

local function EmptySockets(link)
    local total = TotalSockets(link)
    if total == 0 then return 0 end
    local _, gems = LinkEnchantAndGems(link)
    local filled = 0
    for _, gem in ipairs(gems) do
        if gem ~= 0 then filled = filled + 1 end
    end
    return math.max(total - filled, 0)
end

-- { cur, max, pct } for a slot that wears out, nil for the rest.
local function Durability(slotId)
    if not GetInventoryItemDurability then return nil end
    local ok, cur, max = pcall(GetInventoryItemDurability, slotId)
    cur, max = Clean(cur), Clean(max)
    if not ok or type(cur) ~= "number" or type(max) ~= "number" or max <= 0 then
        return nil
    end
    return { cur = cur, max = max, pct = cur / max }
end

-- Reading the gear -------------------------------------------------------------

local function ReadSlot(slotInfo, index)
    local row = {
        index = index, label = slotInfo.label, slotName = slotInfo.name, slot = slotInfo.id,
        emptyTexture = slotInfo.emptyTexture,
        mainHand = slotInfo.mainHand, offHand = slotInfo.offHand,
    }
    local link = GetInventoryItemLink("player", slotInfo.id)
    if IsSecret(link) then
        row.pending = true
        return row
    end
    if not link then
        row.empty = true
        return row
    end

    row.link = link
    row.icon = Clean(GetInventoryItemTexture("player", slotInfo.id))
    local name, _, quality, baseLevel, requiredLevel = FetchItemInfo(link)
    name, quality, requiredLevel = Clean(name), Clean(quality), Clean(requiredLevel)
    row.name = name or link:match("%[(.-)%]") or "Unknown item"
    row.quality = quality or Clean(GetInventoryItemQuality("player", slotInfo.id))
    row.requiredLevel = type(requiredLevel) == "number" and requiredLevel or nil
    row.ilvl = ItemLevel(link, baseLevel)
    row.twoHand = slotInfo.mainHand and EquipLocation(link) == TWO_HAND_LOC
    local statLine, statsFinal = StatLine(link, slotInfo.id)
    row.stats = statLine
    row.durability = Durability(slotInfo.id)
    if db.warnings then
        row.missingEnchant = NeedsEnchant(slotInfo, link, row.quality)
        row.emptySockets = EmptySockets(link)
    end
    if not name or not row.ilvl or not statsFinal then
        row.pending = true
    end
    return row
end

-- Better gear in the bags ----------------------------------------------------------
-- A bag item is suggested for a slot when it fits there, this character can use it (no red text on
-- its tooltip, which is how the game marks what you can't wear or wield, and not above your level)
-- and its item level beats what is worn. Item level is the measure here, as everywhere in this window.

local function BagFunctions()
    local count = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
    local getLink = (C_Container and C_Container.GetContainerItemLink) or GetContainerItemLink
    return count, getLink
end

-- Everything in the bags that can be worn, with its item level. Also says whether any item's data
-- hasn't arrived yet.
local function ScanBags()
    local found, pending = {}, false
    local count, getLink = BagFunctions()
    if not (count and getLink) then return found, false end
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, count(bag) or 0 do
            local link = getLink(bag, slot)
            local loc = type(link) == "string" and not IsSecret(link) and EquipLocation(link)
            if loc and EQUIP_LOC_SLOTS[loc] then
                local name, _, _, baseLevel, required = FetchItemInfo(link)
                local ilvl = ItemLevel(link, baseLevel)
                if name and ilvl then
                    found[#found + 1] = {
                        link = link, loc = loc, ilvl = ilvl, bag = bag, slot = slot,
                        required = type(Clean(required)) == "number" and required or 0,
                    }
                else
                    pending = true
                end
            end
        end
    end
    return found, pending
end

local function IsRed(region)
    if not region or not region.GetText or not region.GetTextColor then return false end
    local text = Clean(region:GetText())
    if type(text) ~= "string" or text == "" then return false end
    local r, g, b = region:GetTextColor()
    r, g, b = Clean(r), Clean(g), Clean(b)
    return type(r) == "number" and type(g) == "number" and type(b) == "number"
        and r >= RED_MIN and g <= OTHER_MAX and b <= OTHER_MAX
end

-- Whether this character can use the item in a bag slot. Looked up once per link.
local function CanUse(candidate)
    local known = usableCache[candidate.link]
    if known ~= nil then return known end
    local tip = ScanTip()
    tip:SetOwner(WorldFrame, "ANCHOR_NONE")
    tip:ClearLines()
    tip:SetBagItem(candidate.bag, candidate.slot)
    local usable = true
    for index = 1, tip:NumLines() do
        if IsRed(_G[SCAN_TIP_NAME .. "TextLeft" .. index]) or IsRed(_G[SCAN_TIP_NAME .. "TextRight" .. index]) then
            usable = false
            break
        end
    end
    usableCache[candidate.link] = usable
    return usable
end

-- Can an item of this kind go in the hands as they are now? A two-hander needs both hands free of a
-- shield, a one-hander can't replace a two-hander (that would be a different way of playing), and
-- an off-hand item needs a main hand that isn't two-handed.
local function FitsHands(loc, main, off)
    if loc == "INVTYPE_2HWEAPON" then
        return main ~= nil and (main.twoHand == true or (main.empty == true and not (off and off.link)))
    elseif loc == "INVTYPE_WEAPON" or loc == "INVTYPE_WEAPONMAINHAND" then
        return main ~= nil and not main.twoHand
    elseif OFFHAND_LOCS[loc] then
        return off ~= nil and not (main and main.twoHand)
    end
    return true
end

local function CurrentLevel(row)
    if row.empty then return 0 end
    return row.ilvl -- nil while the item is still loading
end

-- Sets row.bag = { link, ilvl, gain } on each slot that has a better item in the bags. Rings and
-- trinkets share their candidates: the weaker slot gets the best one, and so on.
local function AssignBagUpgrades(rows, candidates)
    local byName = {}
    for _, row in ipairs(rows) do
        if row.slotName then byName[row.slotName] = row end
    end
    local playerLevel = Clean(UnitLevel("player"))
    if type(playerLevel) ~= "number" then playerLevel = 0 end

    local groups, order = {}, {}
    for _, candidate in ipairs(candidates) do
        local names = EQUIP_LOC_SLOTS[candidate.loc]
        if candidate.required <= playerLevel and FitsHands(candidate.loc, byName.MainHandSlot, byName.SecondaryHandSlot) then
            local group = groups[names[1]]
            if not group then
                group = { rows = {}, candidates = {} }
                for _, name in ipairs(names) do
                    if byName[name] then group.rows[#group.rows + 1] = byName[name] end
                end
                groups[names[1]] = group
                order[#order + 1] = group
            end
            group.candidates[#group.candidates + 1] = candidate
        end
    end

    for _, group in ipairs(order) do
        table.sort(group.candidates, function(a, b)
            if a.ilvl ~= b.ilvl then return a.ilvl > b.ilvl end
            return a.bag * 1000 + a.slot < b.bag * 1000 + b.slot
        end)
        table.sort(group.rows, function(a, b)
            local x, y = CurrentLevel(a) or math.huge, CurrentLevel(b) or math.huge
            if x ~= y then return x < y end
            return a.index < b.index
        end)
        local used = {}
        for _, row in ipairs(group.rows) do
            local current = CurrentLevel(row)
            if current then
                for position, candidate in ipairs(group.candidates) do
                    if candidate.ilvl <= current then break end
                    if not used[position] and CanUse(candidate) then
                        used[position] = true
                        row.bag = { link = candidate.link, ilvl = candidate.ilvl, gain = candidate.ilvl - current }
                        break
                    end
                end
            end
        end
    end
end

-- How the numbers are worked out:
--  * The average counts equipped items that have a known item level. Empty
--    slots are left out of it (an empty slot would drag it to zero and hide
--    how good the worn gear is); they are counted and flagged separately.
--  * A two-hander counts twice, as the game's own average does, because it
--    fills the Off Hand too. That Off Hand row is not "empty" and is never
--    marked.
--  * Upgrade marks: every empty slot, plus the UPGRADE_COUNT lowest item
--    levels among the filled slots, as long as the item is below the average
--    (so a set of equal items doesn't get arbitrary marks).
local function Analyse(rows)
    local mainHand, offHand
    for _, row in ipairs(rows) do
        if row.mainHand then mainHand = row end
        if row.offHand then offHand = row end
    end
    if mainHand and offHand and mainHand.twoHand and offHand.empty then
        offHand.empty = nil
        offHand.twoHandFill = true
    end

    local sum, count, empty = 0, 0, 0
    local candidates = {}
    for _, row in ipairs(rows) do
        if row.empty then
            empty = empty + 1
            row.upgrade = true
        elseif row.ilvl then
            sum = sum + row.ilvl
            count = count + 1
            if row.twoHand and offHand and offHand.twoHandFill then
                sum = sum + row.ilvl
                count = count + 1
            end
            candidates[#candidates + 1] = row
        end
    end
    local average = count > 0 and sum / count or nil

    table.sort(candidates, function(a, b)
        if a.ilvl ~= b.ilvl then return a.ilvl < b.ilvl end
        return a.index < b.index
    end)
    for position = 1, math.min(UPGRADE_COUNT, #candidates) do
        local row = candidates[position]
        if average and row.ilvl < average then
            row.upgrade = true
        end
    end
    return { average = average, emptyCount = empty }
end

-- Ordering for "Lowest ilvl first": empty slots, then rising item level, then
-- items still loading, then the Off Hand a two-hander fills.
local function SortGroup(row)
    if row.empty then return 0 end
    if row.twoHandFill then return 3 end
    if row.ilvl then return 1 end
    return 2
end

function ns.GetGear()
    local rows = {}
    for index, slotInfo in ipairs(ns.GetSlots()) do
        rows[index] = ReadSlot(slotInfo, index)
    end
    local summary = Analyse(rows)
    if db.bagSuggestions then
        if bagDirty or not bagCache then
            bagCache, bagPending = ScanBags()
            bagDirty = false
        end
        AssignBagUpgrades(rows, bagCache)
    end
    local pending = db.bagSuggestions and bagPending or false
    summary.bagUpgrades, summary.warnings = 0, 0
    for _, row in ipairs(rows) do
        if row.pending then pending = true end
        if row.bag then summary.bagUpgrades = summary.bagUpgrades + 1 end
        if row.missingEnchant or (row.emptySockets or 0) > 0 then summary.warnings = summary.warnings + 1 end
        local wear = row.durability
        if wear and (not summary.lowestDurability or wear.pct < summary.lowestDurability.pct) then
            summary.lowestDurability = { pct = wear.pct, label = row.label }
        end
    end
    ns.hasPending = pending

    if db.sortMode == "ilvl" then
        table.sort(rows, function(a, b)
            local groupA, groupB = SortGroup(a), SortGroup(b)
            if groupA ~= groupB then return groupA < groupB end
            if groupA == 1 and a.ilvl ~= b.ilvl then return a.ilvl < b.ilvl end
            return a.index < b.index
        end)
    end
    return rows, summary
end

function ns.SetWarnings(on)
    db.warnings = on and true or false
    ns.Refresh()
end

function ns.SetBagSuggestions(on)
    db.bagSuggestions = on and true or false
    bagDirty = true
    ns.Refresh()
end

function ns.SetSortMode(mode)
    db.sortMode = mode
    ns.Refresh()
end

-- Events ---------------------------------------------------------------------

-- Many events can arrive together (a full gear swap, item data loading), so
-- they are folded into one refresh.
function ns.RequestRefresh()
    if refreshQueued then return end
    refreshQueued = true
    local function run()
        refreshQueued = false
        ns.Refresh()
    end
    if C_Timer and C_Timer.After then
        C_Timer.After(REFRESH_DELAY, run)
    else
        run()
    end
end

local engine = CreateFrame("Frame")
engine:RegisterEvent("ADDON_LOADED")
engine:SetScript("OnEvent", function(self, event, ...)
    if event == "ADDON_LOADED" then
        if ... == ADDON_NAME then
            self:UnregisterEvent("ADDON_LOADED")
            InitDB()
            ns.CreateUI()
            self:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
            self:RegisterEvent("PLAYER_ENTERING_WORLD")
            self:RegisterEvent("PLAYER_LEVEL_UP")
            self:RegisterEvent("GET_ITEM_INFO_RECEIVED")
            -- Newer than the rest, so a client without one doesn't stop the addon loading.
            pcall(self.RegisterEvent, self, "BAG_UPDATE_DELAYED")
            pcall(self.RegisterEvent, self, "UPDATE_INVENTORY_DURABILITY")
            ns.CreateOptions() -- last, so a settings error can't stop the window
        end
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        -- Fires for every item the game loads; only matters while we wait.
        if ns.hasPending then
            bagDirty = true
            ns.RequestRefresh()
        end
    else
        if event == "PLAYER_ENTERING_WORLD" then
            ns.EnsureCharacterButton()
        elseif event == "BAG_UPDATE_DELAYED" then
            bagDirty = true
        elseif event == "PLAYER_LEVEL_UP" then
            bagDirty = true
            usableCache = {} -- what you can use changes with your level
        end
        ns.RequestRefresh()
    end
end)
