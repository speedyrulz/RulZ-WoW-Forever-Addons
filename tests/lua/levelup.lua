package.path = "tests/lua/?.lua;" .. package.path
local H = require("harness")
local describe, it, eq, truthy, near = H.describe, H.it, H.eq, H.truthy, H.near

-- Starts the addon with a character at `level`, `xp` of `max`, as after a login.
local function Start(level, xp, max)
    local state = { level = level, xp = xp, max = max, rested = 0, afk = false, clock = 1700000000 }
    local ns, env = H.NewAddon("RulZLevelUpTracker", { "Core.lua", "Pet.lua" }, {
        UnitXP = function() return state.xp end,
        UnitXPMax = function() return state.max end,
        UnitLevel = function() return state.level end,
        UnitIsAFK = function() return state.afk end,
        UnitClass = function() return "Warrior", "WARRIOR" end,
        GetXPExhaustion = function() return state.rested > 0 and state.rested or nil end,
        GetMaxPlayerLevel = function() return 60 end,
        RequestTimePlayed = function() end,
        C_Timer = { After = function() end },
        time = function() return state.clock end,
    })
    local history = {}
    ns.CreateUI, ns.CreateOptions, ns.Refresh = function() end, function() end, function() end
    ns.AnnounceLevel = function(entry) history[#history + 1] = entry end
    local engine = env.frames[1]
    local function fire(event, ...) engine.scripts.OnEvent(engine, event, ...) end
    env.RulZLevelUpTrackerCharDB = nil
    fire("ADDON_LOADED", "RulZLevelUpTracker")
    fire("PLAYER_ENTERING_WORLD", true, false)
    local function tick(seconds)
        state.clock = state.clock + seconds
        engine.scripts.OnUpdate(engine, seconds)
    end
    return ns, state, fire, tick, history
end

describe("earning XP", function()
    it("counts XP gained from the XP bar", function()
        local ns, state, fire = Start(10, 100, 1000)
        state.xp = 400
        fire("PLAYER_XP_UPDATE", "player")
        local xp = ns.GetStats("session")
        eq(xp, 300)
    end)
    it("ignores XP updates for other units", function()
        local ns, state, fire = Start(10, 100, 1000)
        state.xp = 400
        fire("PLAYER_XP_UPDATE", "pet")
        eq((ns.GetStats("session")), 0)
    end)
end)

describe("time", function()
    it("gives a pace only after a minute of data", function()
        local ns, state, fire, tick = Start(10, 0, 10000)
        state.xp = 600
        fire("PLAYER_XP_UPDATE", "player")
        for _ = 1, 30 do tick(1) end
        eq(select(3, ns.GetStats("session")), nil)
        for _ = 1, 30 do tick(1) end
        near(select(3, ns.GetStats("session")), 10, 1e-9)
    end)
    it("does not count time while AFK", function()
        local ns, state, _, tick = Start(10, 0, 10000)
        state.afk = true
        for _ = 1, 10 do tick(1) end
        eq(select(2, ns.GetStats("session")), 0)
    end)
    it("counts a long gap such as a loading screen as at most 5 seconds", function()
        local ns, _, _, tick = Start(10, 0, 10000)
        tick(120)
        eq(select(2, ns.GetStats("session")), 5)
    end)
    it("estimates the time left from the pace", function()
        local ns, state, fire, tick = Start(10, 0, 10000)
        state.xp = 600
        fire("PLAYER_XP_UPDATE", "player")
        for _ = 1, 60 do tick(1) end
        near(ns.GetEstimate("session", 1000), 100, 1e-6)
    end)
end)

describe("levelling up", function()
    it("records the finished level and starts the next with the overflow", function()
        local ns, state, fire, tick, history = Start(10, 900, 1000)
        for _ = 1, 60 do tick(1) end
        state.level, state.xp, state.max = 11, 50, 1100
        fire("PLAYER_LEVEL_UP", 11)
        fire("PLAYER_XP_UPDATE", "player")
        eq(#history, 1)
        eq(history[1].level, 10)
        eq(history[1].seconds, 60)
        eq(ns.db.currentLevel.level, 11)
        eq(ns.db.currentLevel.xp, 50)
        eq((ns.GetStats("session")), 150, "100 to finish the level plus 50 overflow")
    end)
    it("detects a level-up from the XP bar alone", function()
        local ns, state, fire = Start(10, 900, 1000)
        state.level, state.xp, state.max = 11, 20, 1100
        fire("PLAYER_XP_UPDATE", "player")
        eq((ns.GetStats("session")), 120)
    end)
end)

describe("a reward that passes several levels", function()
    it("estimates the skipped level and logs it as partly tracked", function()
        local ns, state, fire, tick, history = Start(10, 900, 1000)
        for _ = 1, 60 do tick(1) end
        state.level, state.xp, state.max = 12, 50, 1300
        fire("PLAYER_LEVEL_UP", 12)
        fire("PLAYER_XP_UPDATE", "player")
        local skipped = math.floor(1000 * (1300 / 1000) ^ 0.5) -- level 11, never seen
        eq(#history, 2)
        eq(history[1].level, 10)
        eq(history[1].xp, 100, "only the XP earned while tracking, not the skipped level's")
        eq(history[2].level, 11)
        eq(history[2].partial, true)
        eq(history[2].xp, skipped)
        eq(ns.db.currentLevel.level, 12)
        eq(ns.db.currentLevel.xp, 50)
        eq((ns.GetStats("session")), 100 + skipped + 50)
    end)
    it("uses the XP needed for a level when it was seen before", function()
        local ns, state, fire, _, history = Start(10, 900, 1000)
        ns.db.levelMax[11] = 1100
        state.level, state.xp, state.max = 12, 50, 1300
        fire("PLAYER_XP_UPDATE", "player")
        eq(history[2].xp, 1100)
        eq((ns.GetStats("session")), 100 + 1100 + 50)
    end)
    it("learns the XP needed for each level it sees", function()
        local ns, state, fire = Start(10, 900, 1000)
        eq(ns.db.levelMax[10], 1000)
        state.level, state.xp, state.max = 11, 20, 1100
        fire("PLAYER_XP_UPDATE", "player")
        eq(ns.db.levelMax[11], 1100)
    end)
    it("treats an implausible jump as one level", function()
        local ns, state, fire, _, history = Start(10, 900, 1000)
        state.level, state.xp, state.max = 40, 10, 5000
        fire("PLAYER_XP_UPDATE", "player")
        eq(#history, 1)
        eq((ns.GetStats("session")), 110)
    end)
end)

describe("rested XP", function()
    it("treats half of the pool drop as bonus", function()
        local ns, state, fire = Start(10, 0, 10000)
        state.rested = 1000
        fire("UPDATE_EXHAUSTION")
        state.xp, state.rested = 200, 800 -- a 200 XP kill took 200 from the pool
        fire("PLAYER_XP_UPDATE", "player")
        local xp, _, _, bonus = ns.GetStats("session")
        eq(xp, 200)
        eq(bonus, 100)
    end)
end)

describe("kills and quests left", function()
    it("counts same-level kills and quests", function()
        local ns = Start(10, 0, 10000)
        local kills, quests = ns.GetKillsAndQuestsLeft(950, 10)
        eq(kills, 10, "950 XP at 95 per kill")
        eq(quests, 2, "950 XP at 540 per quest, rounded up")
    end)
end)

describe("resetting", function()
    it("clears one mode and keeps the others", function()
        local ns, state, fire = Start(10, 0, 10000)
        state.xp = 100
        fire("PLAYER_XP_UPDATE", "player")
        ns.Reset("session")
        eq((ns.GetStats("session")), 0)
        truthy((ns.GetStats("alltime")) > 0)
    end)
end)

H.finish()
