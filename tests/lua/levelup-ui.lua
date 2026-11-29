package.path = "tests/lua/?.lua;" .. package.path
-- Loads the real panel code against stand-in frames, so that mistakes in what it shows (a
-- misspelt name, a bad format string) fail here rather than in the game.
local H = require("harness")
local describe, it, eq, truthy = H.describe, H.it, H.eq, H.truthy

local function Start(level, xp, max, class)
    local state = { level = level, xp = xp, max = max, class = class or "WARRIOR", clock = 1700000000 }
    local printed = {}
    local ns, env = H.NewAddon("RulZLevelUpTracker", { "Core.lua", "Pet.lua", "UI.lua" }, {
        UnitXP = function() return state.xp end,
        UnitXPMax = function() return state.max end,
        UnitLevel = function() return state.level end,
        UnitIsAFK = function() return false end,
        UnitClass = function() return state.class, state.class end,
        UnitExists = function() return false end,
        GetXPExhaustion = function() return nil end,
        GetMaxPlayerLevel = function() return 60 end,
        RequestTimePlayed = function() end,
        C_Timer = { After = function() end },
        time = function() return state.clock end,
        UIParent = {},
        SlashCmdList = {},
        strtrim = function(text) return (text:gsub("^%s+", ""):gsub("%s+$", "")) end,
        GetCursorPosition = function() return 0, 0 end,
        ERR_QUEST_REWARD_EXP_I = "Experience gained: %d.",
        ERR_ZONE_EXPLORED_XP = "Discovered %s: %d experience gained",
        print = function(...) printed[#printed + 1] = table.concat({ ... }, " ") end,
    }, true)
    ns.CreateOptions = function() end
    local engine = env.frames[1]
    local function fire(event, ...) engine.scripts.OnEvent(engine, event, ...) end
    fire("ADDON_LOADED", "RulZLevelUpTracker")
    fire("PLAYER_ENTERING_WORLD", true, false)
    local function tick(seconds)
        state.clock = state.clock + seconds
        engine.scripts.OnUpdate(engine, seconds)
    end
    local function command(text)
        printed = {}
        env.SlashCmdList["RULZLEVELUPTRACKER"](text)
        return table.concat(printed, "\n")
    end
    return ns, state, fire, tick, command, env
end

-- Earns `xp` over a minute so there is a pace to show.
local function WithPace(level, max, xp, class)
    local ns, state, fire, tick, command, env = Start(level, 0, max, class)
    state.xp = xp
    fire("PLAYER_XP_UPDATE", "player")
    for _ = 1, 60 do tick(1) end
    return ns, state, fire, tick, command, env
end

-- The text of the first frame whose text matches the pattern.
local function Shown(env, pattern)
    for _, frame in ipairs(env.allFrames) do
        if type(frame.text) == "string" and frame.text:find(pattern) then return frame.text end
    end
end

-- The value shown beside a row's label: the next piece of text made after it (a row makes its label,
-- then its value).
local function ValueBeside(env, label)
    local frames = env.allFrames
    for index, frame in ipairs(frames) do
        if rawget(frame, "text") == label then
            for next = index + 1, #frames do
                local text = rawget(frames[next], "text")
                if text ~= nil then return text end
            end
        end
    end
end

describe("the panel", function()
    it("builds and refreshes with no data and with a pace", function()
        local ns = Start(10, 0, 10000)
        ns.SetPanelShown(true)
        local ns2 = WithPace(10, 10000, 600)
        ns2.SetPanelShown(true)
        ns2.Refresh()
    end)
    it("builds for a hunter and at the level cap", function()
        local ns = WithPace(40, 100000, 5000, "HUNTER")
        ns.SetPanelShown(true)
        ns.Refresh()
        local capped = Start(60, 0, 1)
        capped.SetPanelShown(true)
        capped.Refresh()
    end)
    it("shows the pace change next to the rate once there are finished levels", function()
        local ns, _, _, _, _, env = WithPace(50, 1000000, 720)
        ns.db.history = {
            { level = 48, seconds = 3600, xp = 36000, partial = false },
            { level = 49, seconds = 3600, xp = 36000, partial = false },
        }
        ns.SetPanelShown(true)
        ns.Refresh()
        local text = Shown(env, "^43,200 ")
        truthy(text, "the XP per hour row")
        truthy(text:find("|cff33cc33%+17%%|r"), text) -- 12 XP/s against 10, adjusted for level, in green
        ns.db.history[1].xp, ns.db.history[2].xp = 360000, 360000
        ns.Refresh()
        truthy(Shown(env, "|cffe64d4d%-%d+%%|r"), "slower shows in red")
    end)
    it("shows the time to the level cap in its own row", function()
        local ns, _, _, _, _, env = WithPace(58, 202300, 20230)
        ns.SetPanelShown(true)
        ns.Refresh()
        local value = ValueBeside(env, "Time to max")
        truthy(value and value:find("^%d+m %d+s$"), "the value beside its label: " .. tostring(value))
        truthy(ValueBeside(env, "Quests left"):find("^~"), "the row above is untouched")
        local capped, _, _, _, _, cappedEnv = Start(60, 0, 1)
        capped.SetPanelShown(true)
        capped.Refresh()
        truthy(Shown(cappedEnv, "^Max level$"))
    end)
end)

describe("the commands", function()
    it("explains time to the cap, with and without data", function()
        local _, _, _, _, command = Start(40, 0, 100000)
        truthy(command("max"):find("not enough data"))
        local _, _, _, _, command2 = WithPace(58, 202300, 20230)
        local text = select(5, WithPace(58, 202300, 20230))("max")
        truthy(text:find("play time to the level cap"), text)
        truthy(command2("max"):find("About"))
        truthy(select(5, Start(60, 0, 1))("max"):find("level cap"))
    end)
    it("explains the pace comparison", function()
        local ns, _, _, _, command = WithPace(50, 1000000, 720)
        truthy(command("pace"):find("no comparison yet"))
        ns.db.history = {
            { level = 48, seconds = 3600, xp = 36000, partial = false },
            { level = 49, seconds = 3600, xp = 36000, partial = false },
        }
        local text = command("pace")
        truthy(text:find("faster than your last 2 finished levels"), text)
    end)
    it("lists XP by source", function()
        local ns, state, fire, _, command = Start(10, 0, 100000)
        truthy(command("sources"):find("no XP tracked"))
        fire("CHAT_MSG_SYSTEM", "Experience gained: 300.")
        state.xp = 1000
        fire("PLAYER_XP_UPDATE", "player")
        local text = command("sources")
        truthy(text:find("Kills and other: 700 XP %(70%%%)"), text)
        truthy(text:find("Quests: 300 XP %(30%%%)"), text)
        truthy(text:find("Exploration: 0 XP %(0%%%)"), text)
        eq(ns.db.mode, "session")
    end)
    it("lists the new commands in the help", function()
        local _, _, _, _, command = Start(10, 0, 100000)
        local text = command("help")
        truthy(text:find("/rulz max") and text:find("/rulz pace") and text:find("/rulz sources"), text)
    end)
end)

H.finish()
