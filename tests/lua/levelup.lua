package.path = "tests/lua/?.lua;" .. package.path
local H = require("harness")
local describe, it, eq, truthy, near = H.describe, H.it, H.eq, H.truthy, H.near

-- Starts the addon with a character at `level`, `xp` of `max`, as after a login.
local function Start(level, xp, max, options)
    options = options or {}
    local state = {
        level = level, xp = xp, max = max, rested = 0, afk = false, clock = 1700000000,
        class = "WARRIOR", pet = nil, -- pet = { name, level, xp, max } while one is out
    }
    local ns, env = H.NewAddon("RulZLevelUpTracker", { "Core.lua", "Pet.lua" }, {
        UnitXP = function() return state.xp end,
        UnitXPMax = function() return state.max end,
        UnitLevel = function(unit)
            if unit == "pet" then return state.pet and state.pet.level end
            return state.level
        end,
        UnitExists = function(unit) return unit == "pet" and state.pet ~= nil end,
        UnitName = function(unit) return unit == "pet" and state.pet and state.pet.name or "Player" end,
        GetPetExperience = function()
            if state.pet then return state.pet.xp, state.pet.max end
        end,
        UNKNOWNOBJECT = "Unknown",
        ERR_QUEST_REWARD_EXP_I = options.questTemplate or "Experience gained: %d.",
        ERR_ZONE_EXPLORED_XP = options.exploreTemplate or "Discovered %s: %d experience gained",
        UnitIsAFK = function() return state.afk end,
        UnitClass = function() return state.class, state.class end,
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

describe("hunter pets", function()
    local function Hunter()
        local ns, state, fire, tick = Start(40, 0, 100000)
        state.class = "HUNTER"
        return ns, state, fire, tick
    end
    local function Pets(ns)
        local names = {}
        for key in pairs(ns.db.pets) do names[#names + 1] = key end
        table.sort(names)
        return table.concat(names, ",")
    end

    it("tracks a pet by name and counts its XP", function()
        local ns, state, _, tick = Hunter()
        state.pet = { name = "Wolf", level = 20, xp = 100, max = 5000 }
        tick(1)
        state.pet.xp = 400
        tick(1)
        eq(Pets(ns), "Wolf")
        eq((ns.GetStats("session", ns.db.pets.Wolf)), 300)
    end)
    it("keeps a same-named pet of a lower level apart", function()
        local ns, state, _, tick = Hunter()
        state.pet = { name = "Wolf", level = 20, xp = 100, max = 5000 }
        tick(1)
        state.pet = { name = "Wolf", level = 5, xp = 10, max = 1000 }
        tick(1)
        eq(Pets(ns), "Wolf,Wolf#2")
        eq(ns.db.pets["Wolf#2"].currentLevel.level, 5)
        eq(ns.db.pets.Wolf.currentLevel.level, 20, "the first pet is untouched")
    end)
    it("goes back to the right tracker when a pet is summoned again", function()
        local ns, state, _, tick = Hunter()
        state.pet = { name = "Wolf", level = 20, xp = 100, max = 5000 }
        tick(1)
        state.pet = { name = "Wolf", level = 5, xp = 10, max = 1000 }
        tick(1)
        state.pet = nil
        tick(1)
        state.pet = { name = "Wolf", level = 20, xp = 100, max = 5000 }
        tick(1)
        state.pet = nil
        tick(1)
        state.pet = { name = "Wolf", level = 6, xp = 10, max = 1000 }
        tick(1)
        eq(Pets(ns), "Wolf,Wolf#2", "no third tracker")
        eq(ns.db.pets["Wolf#2"].currentLevel.level, 6)
    end)
    it("keeps one tracker for a pet that levels up", function()
        local ns, state, _, tick = Hunter()
        state.pet = { name = "Wolf", level = 20, xp = 4900, max = 5000 }
        tick(1)
        state.pet = { name = "Wolf", level = 21, xp = 100, max = 5200 }
        tick(1)
        eq(Pets(ns), "Wolf")
        eq(ns.db.pets.Wolf.currentLevel.level, 21)
        eq((ns.GetStats("session", ns.db.pets.Wolf)), 200, "100 to finish the level plus 100")
    end)
    it("does not track pets for other classes", function()
        local ns, state, _, tick = Start(40, 0, 100000)
        state.pet = { name = "Imp", level = 20, xp = 100, max = 5000 }
        tick(1)
        eq(next(ns.db.pets), nil)
    end)
end)

describe("time to the level cap", function()
    local function Tracked()
        -- Level 58 (202,300 XP needed), 10% of it earned in a minute.
        local ns, state, fire, tick = Start(58, 0, 202300)
        state.xp = 20230
        fire("PLAYER_XP_UPDATE", "player")
        for _ = 1, 60 do tick(1) end
        return ns
    end

    it("adds the later levels, each at a pace scaled by what a kill pays there", function()
        local ns = Tracked()
        local pace = 20230 / 60
        local thisLevel = (202300 - 20230) / pace
        local nextLevel = 209800 * (5 * 58 + 45) / (pace * (5 * 59 + 45))
        near(ns.GetMaxLevelEstimate("session"), thisLevel + nextLevel, 1e-6)
    end)
    it("uses the XP the game reported for a level in place of the table", function()
        local ns = Tracked()
        ns.db.levelMax[59] = 100000
        local pace = 20230 / 60
        near(ns.GetMaxLevelEstimate("session"), (202300 - 20230) / pace + 100000 * 335 / (pace * 340), 1e-6)
    end)
    it("has nothing to say without data or at the cap", function()
        eq((Start(40, 0, 100000)).GetMaxLevelEstimate("session"), nil)
        eq((Start(60, 0, 100000)).GetMaxLevelEstimate("session"), nil)
    end)
    it("adds up a longer climb from the table", function()
        local ns, state, fire, tick = Start(50, 0, 147500)
        state.xp = 14750
        fire("PLAYER_XP_UPDATE", "player")
        for _ = 1, 60 do tick(1) end
        local pace = 14750 / 60
        local expected = (147500 - 14750) / pace
        -- Levels 51 to 59 need these; level 59 is the last before the cap.
        local needed = { 153900, 160400, 167100, 173900, 180800, 187900, 195000, 202300, 209800 }
        for index, xp in ipairs(needed) do
            expected = expected + xp * (5 * 50 + 45) / (pace * (5 * (50 + index) + 45))
        end
        near(ns.GetMaxLevelEstimate("session"), expected, 1e-6)
    end)
end)

describe("the XP table", function()
    it("has 59 levels that add up to the known 4,084,700 XP from 1 to 60", function()
        local source = assert(io.open("addons/RulZLevelUpTracker/Core.lua")):read("*a")
        local body = source:match("local XP_TABLE = {(.-)\n}")
        local count, sum = 0, 0
        for number in body:gmatch("%d+") do
            count = count + 1
            sum = sum + tonumber(number)
        end
        eq(count, 59)
        eq(sum, 4084700)
    end)
end)

describe("pace against finished levels", function()
    local function Tracked(history)
        local ns, state, fire, tick = Start(50, 0, 1000000)
        ns.db.history = history
        state.xp = 720
        fire("PLAYER_XP_UPDATE", "player")
        for _ = 1, 60 do tick(1) end -- 12 XP per second
        return ns
    end
    local function Entry(level, partial, xp)
        return { level = level, seconds = 3600, xp = xp or 36000, partial = partial } -- 10 XP per second
    end

    it("compares the pace with the last finished levels, adjusted for level", function()
        local ns = Tracked({ Entry(48), Entry(49) })
        local expected = (12 / 295) / (((10 / 285) + (10 / 290)) / 2) - 1
        local change, levels = ns.GetPaceComparison("session")
        near(change, expected, 1e-9)
        eq(levels, 2)
        truthy(change > 0.15 and change < 0.25)
    end)
    it("leaves out levels that were only partly tracked", function()
        local ns = Tracked({ Entry(47, true, 999999), Entry(48), Entry(49) })
        local _, levels = ns.GetPaceComparison("session")
        eq(levels, 2)
        near((ns.GetPaceComparison("session")), (12 / 295) / (((10 / 285) + (10 / 290)) / 2) - 1, 1e-9)
    end)
    it("looks only at the latest five", function()
        local history = {}
        for level = 40, 49 do history[#history + 1] = Entry(level, false, level < 45 and 1 or 36000) end
        local ns = Tracked(history)
        local _, levels = ns.GetPaceComparison("session")
        eq(levels, 5)
    end)
    it("needs two finished levels and a pace", function()
        eq((Tracked({ Entry(49) }).GetPaceComparison("session")), nil)
        eq((Tracked({}).GetPaceComparison("session")), nil)
        eq((Start(50, 0, 1000).GetPaceComparison("session")), nil)
    end)
end)

describe("XP by source", function()
    local function Earn(options)
        local ns, state, fire = Start(10, 0, 100000, options)
        return ns, state, fire
    end

    it("counts quest and exploration XP from the game's messages and leaves the rest as kills", function()
        local ns, state, fire = Earn()
        fire("CHAT_MSG_SYSTEM", "Experience gained: 300.")
        fire("CHAT_MSG_SYSTEM", "Discovered Elwynn Forest: 50 experience gained")
        state.xp = 1000
        fire("PLAYER_XP_UPDATE", "player")
        local kills, quest, explore = ns.GetSourceStats("session")
        eq(kills, 650)
        eq(quest, 300)
        eq(explore, 50)
    end)
    it("does not mind whether the message or the XP update comes first", function()
        local ns, state, fire = Earn()
        state.xp = 1000
        fire("PLAYER_XP_UPDATE", "player")
        fire("CHAT_MSG_SYSTEM", "Experience gained: 300.")
        local kills, quest = ns.GetSourceStats("session")
        eq(kills, 700)
        eq(quest, 300)
    end)
    it("counts in every mode", function()
        local ns, state, fire = Earn()
        fire("CHAT_MSG_SYSTEM", "Experience gained: 300.")
        state.xp = 300
        fire("PLAYER_XP_UPDATE", "player")
        for _, mode in ipairs({ "hour", "session", "level", "alltime" }) do
            eq(select(2, ns.GetSourceStats(mode)), 300, mode)
        end
    end)
    it("ignores other messages and messages it cannot read", function()
        local ns, state, fire, _ = Earn()
        fire("CHAT_MSG_SYSTEM", "You are now Away.")
        fire("CHAT_MSG_SYSTEM", "Experience gained: lots.")
        fire("CHAT_MSG_SYSTEM", nil)
        state.xp = 100
        fire("PLAYER_XP_UPDATE", "player")
        local kills, quest, explore = ns.GetSourceStats("session")
        eq(kills, 100); eq(quest, 0); eq(explore, 0)
    end)
    it("ignores a secret message", function()
        local ns, _, fire = Earn()
        local env = getfenv(ns.GetStats)
        env.issecretvalue = function(value) return type(value) == "string" end
        fire("CHAT_MSG_SYSTEM", "Experience gained: 300.")
        env.issecretvalue = nil
        eq(select(2, ns.GetSourceStats("session")), 0)
    end)
    it("reads the number from a translated message that puts it first", function()
        local ns, state, fire = Earn({ exploreTemplate = "%2$d points d'experience: decouverte de %1$s" })
        fire("CHAT_MSG_SYSTEM", "50 points d'experience: decouverte de Elwynn")
        state.xp = 200
        fire("PLAYER_XP_UPDATE", "player")
        eq(select(3, ns.GetSourceStats("session")), 50)
    end)
    it("treats everything as kills when the game has no such messages", function()
        local ns, state, fire = Earn({ questTemplate = "", exploreTemplate = "" })
        fire("CHAT_MSG_SYSTEM", "Experience gained: 300.")
        state.xp = 300
        fire("PLAYER_XP_UPDATE", "player")
        local kills, quest, explore = ns.GetSourceStats("session")
        eq(kills, 300); eq(quest, 0); eq(explore, 0)
    end)
    it("works with counters saved before sources were tracked", function()
        local ns = Earn()
        ns.db.session = { xp = 500, seconds = 60, bonus = 0 }
        local kills, quest, explore = ns.GetSourceStats("session")
        eq(kills, 500); eq(quest, 0); eq(explore, 0)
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
