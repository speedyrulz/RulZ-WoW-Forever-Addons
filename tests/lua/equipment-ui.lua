package.path = "tests/lua/?.lua;" .. package.path
-- Runs the real window code against stand-in frames and checks the text it shows.
local H = require("harness")
local describe, it, eq, truthy = H.describe, H.it, H.eq, H.truthy
local Gear = require("gear")
local Start, Item = Gear.Start, Gear.Item

local function Shown(env, pattern)
    for _, frame in ipairs(env.allFrames) do
        local text = rawget(frame, "text")
        if type(text) == "string" and text:find(pattern) then return text end
    end
end

-- A character with something to say in every way.
local function Fixture(options)
    options = options or {}
    local printed = {}
    options.ui = true
    options.print = function(...) printed[#printed + 1] = table.concat({ ... }, " ") end
    local ns, env, game = Start({
        ChestSlot = Item(40, { quality = 3, name = "Tunic", durability = { cur = 15, max = 100 } }),
        HeadSlot = Item(50, { name = "Helm", durability = { cur = 90, max = 100 }, sockets = 2, gems = { 9, 0, 0, 0 } }),
        WristSlot = Item(45, { quality = 3, enchant = 100 }),
    }, options)
    game.bags[0] = { [1] = Item(60, { loc = "INVTYPE_CHEST", name = "Fine Tunic" }) }
    ns.SetPanelShown(true)
    ns.Refresh()
    local function command(text)
        printed = {}
        env.SlashCmdList["RULZEQUIPMENTTRACKER"](text)
        return table.concat(printed, "\n")
    end
    return ns, env, game, command
end

describe("the window", function()
    it("builds and refreshes with nothing worn", function()
        local ns = Start({}, { ui = true })
        ns.SetPanelShown(true)
        ns.Refresh()
    end)
    it("says in the header which gear is most worn out and how many bag upgrades there are", function()
        local _, env = Fixture()
        local text = Shown(env, "^Lowest durability")
        truthy(text, "the status line")
        truthy(text:find("|cffff6b7215%%|r"), text) -- low durability in red
        truthy(text:find("(Chest)", 1, true), text)
        truthy(text:find("Bag upgrades |cff4ade801|r", 1, true), text)
    end)
    it("leaves the status line empty when there is nothing to say", function()
        local ns, env = Start({ NeckSlot = Item(50) }, { ui = true })
        ns.SetPanelShown(true)
        ns.Refresh()
        eq(Shown(env, "^Lowest durability"), nil)
    end)
    it("shows short notes on a row, most useful first", function()
        local _, env = Fixture()
        -- Chest: a bag upgrade, low durability, no enchant.
        local chest = Shown(env, "Bag %+20")
        truthy(chest, "the chest's notes")
        local bag, wear, enchant = chest:find("Bag %+20"), chest:find("Dur 15%%"), chest:find("No enchant")
        truthy(bag and wear and enchant and bag < wear and wear < enchant, chest)
        -- Head: an empty socket (one of two filled).
        truthy(Shown(env, "Empty socket"), "the helm's socket")
        eq(Shown(env, "1 empty sockets"), nil)
    end)
    it("adds the notes to the slot tooltip", function()
        local _, env = Fixture()
        local lines = {}
        env.GameTooltip = {
            SetOwner = function() end, SetText = function() end, Show = function() end,
            SetInventoryItem = function() return true end,
            AddLine = function(_, text) lines[#lines + 1] = text end,
        }
        for _, frame in ipairs(env.allFrames) do
            local row = rawget(frame, "row")
            if row and rawget(row, "label") == "Chest" then
                frame.scripts.OnEnter(frame)
            end
        end
        local text = table.concat(lines, "\n")
        truthy(text:find("Better in your bags: .*Fine Tunic.*%(%+20 item level%)"), text)
        truthy(text:find("No enchant"), text)
    end)
end)

describe("the commands", function()
    it("lists the better items in the bags", function()
        local _, _, _, command = Fixture()
        local text = command("bags")
        truthy(text:find("Chest: .*Fine Tunic.*%(%+20 item level%)"), text)
    end)
    it("says when the bags have nothing better", function()
        local _, _, game, command = Fixture()
        game.bags[0] = {}
        game.fire("BAG_UPDATE_DELAYED")
        truthy(command("bags"):find("nothing in your bags"))
    end)
    it("lists durability, enchant and socket problems", function()
        local _, _, _, command = Fixture()
        local text = command("check")
        truthy(text:find("Chest: .*Dur 15%%.*No enchant"), text)
        truthy(text:find("Head: .*Empty socket"), text)
        eq(text:find("Wrist"), nil, "the wrist is fine")
    end)
    it("says when all is well", function()
        local _, env = Start({ NeckSlot = Item(50) }, { ui = true })
        local out = {}
        env.print = function(...) out[#out + 1] = table.concat({ ... }, " ") end
        env.SlashCmdList["RULZEQUIPMENTTRACKER"]("check")
        truthy(out[1]:find("no worn%-out gear"), out[1])
    end)
    it("explains bag suggestions are off when they are", function()
        local ns, _, _, command = Fixture()
        ns.SetBagSuggestions(false)
        truthy(command("bags"):find("turned off"))
    end)
    it("lists the new commands in the help", function()
        local _, _, _, command = Fixture()
        local text = command("help")
        truthy(text:find("/rgear bags") and text:find("/rgear check"), text)
    end)
end)

H.finish()
