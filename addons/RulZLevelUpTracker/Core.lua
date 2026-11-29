-- RulZ Level Up Tracker: XP tracking and rate calculations.
local ADDON_NAME, ns = ...

local HOUR_BUCKETS = 60       -- the past hour is stored as one bucket per minute
local MIN_SAMPLE_SECONDS = 60 -- below this an estimate would be mostly noise
local FALLBACK_MAX_LEVEL = 60
local PLAYED_REQUEST_DELAY = 3
local PLAYED_REPLY_TIMEOUT = 10
local LEVEL_UP_XP_WAIT = 1     -- seconds to wait for the XP update after a level-up
local COMPLETE_LEVEL_SHARE = 0.98 -- below this, a level wasn't fully tracked
local MAX_SKIPPED_LEVELS = 10 -- more than this in one jump means the level data is off
local MAX_TICK_SECONDS = 5    -- longer gaps (loading screens, hitches) aren't time spent earning XP

-- A typical same-level quest's XP at levels 1 to 59, from Wowhead's WoW Forever
-- experience calculator.
local QUEST_XP = {
    80, 170, 250, 360, 450, 540, 630, 700, 780, 840,
    880, 910, 910, 980, 1050, 1150, 1250, 1350, 1450, 1550,
    1650, 1750, 1850, 1950, 2000, 2100, 2200, 2300, 2350, 2450,
    2500, 2550, 2650, 2700, 2750, 2800, 2850, 2850, 3000, 3150,
    3300, 3450, 3600, 3750, 3900, 4050, 4200, 4400, 4550, 4700,
    4900, 5100, 5250, 5450, 5650, 5800, 6000, 6200, 6400,
}

-- XP needed to go from level 1 to 2, 2 to 3 and so on up to 59 to 60 (4,084,700 in all). The game
-- only reports the figure for your current level, so this stands in for levels not seen yet; a
-- figure the addon has seen itself (db.levelMax) is used instead.
local XP_TABLE = {
    400, 900, 1400, 2100, 2800, 3600, 4500, 5400, 6500, 7600,
    8800, 10100, 11400, 12900, 14400, 16000, 17700, 19400, 21300, 23200,
    25200, 27300, 29400, 31700, 34000, 36400, 38900, 41400, 44300, 47400,
    50800, 54500, 58600, 62800, 67100, 71600, 76100, 80800, 85700, 90700,
    95800, 101000, 106300, 111800, 117500, 123200, 129100, 135100, 141200, 147500,
    153900, 160400, 167100, 173900, 180800, 187900, 195000, 202300, 209800,
}
local BEYOND_TABLE_GROWTH = 1.03 -- per level, for a cap above 60
local COMPARE_LEVELS = 5          -- the pace is compared with this many finished levels
local MIN_COMPARE_LEVELS = 2

ns.MODES = {
    { key = "hour",    label = "1 Hour" },
    { key = "session", label = "Session" },
    { key = "level",   label = "Level" },
    { key = "alltime", label = "All Time" },
}

local db
local ready = false
local pendingLevel -- set when PLAYER_LEVEL_UP arrives before the matching XP update
local tickElapsed = 0
local mutedChatFrames = {}

-- quest and explore are the XP that came from those sources; the rest of xp is kills and other.
local function NewCounter()
    return { xp = 0, seconds = 0, bonus = 0, quest = 0, explore = 0 }
end
ns.NewCounter = NewCounter

-- A tracker holds the counters behind the four modes. The character's saved
-- data is one, and each hunter pet has its own.
function ns.NewTracker()
    return { session = NewCounter(), currentLevel = NewCounter(), allTime = NewCounter(), hour = {} }
end

-- Versions before bonusFixed recorded the full pool drop as bonus, twice the
-- true amount, which could leave a normal pace of zero.
local function FixDoubledBonus()
    if db.bonusFixed then return end
    local function halve(counter)
        counter.bonus = (counter.bonus or 0) / 2
    end
    halve(db.session)
    halve(db.currentLevel)
    halve(db.allTime)
    for _, bucket in pairs(db.hour) do
        halve(bucket)
    end
    db.restedSample.bonus = db.restedSample.bonus / 2
    db.restedSample.base = db.restedSample.base + db.restedSample.bonus
    db.bonusFixed = true
end

local function InitDB()
    RulZLevelUpTrackerCharDB = RulZLevelUpTrackerCharDB or {}
    db = RulZLevelUpTrackerCharDB
    if db.shown == nil then db.shown = true end
    db.mode = db.mode or "session"
    db.minimapAngle = db.minimapAngle or 215
    db.scale = db.scale or 1
    db.session = db.session or NewCounter()
    db.currentLevel = db.currentLevel or NewCounter()
    db.allTime = db.allTime or NewCounter()
    db.hour = db.hour or {}
    db.restedSample = db.restedSample or { base = 0, bonus = 0 }
    db.history = db.history or {}
    db.pets = db.pets or {}
    db.levelMax = db.levelMax or {} -- XP needed per level, learned as each level is seen
    FixDoubledBonus()
    ns.db = db
end

-- Values are checked in case the client marks them as secret; arithmetic or a
-- boolean test on a secret value raises an error.
local function IsSecret(value)
    return issecretvalue and issecretvalue(value)
end
ns.IsSecret = IsSecret

local function ReadXP()
    local cur, max = UnitXP("player"), UnitXPMax("player")
    if IsSecret(cur) or IsSecret(max) then
        return nil
    end
    return cur, max
end

local function ReadRested()
    local rested = GetXPExhaustion()
    if not rested or IsSecret(rested) then
        return 0
    end
    return rested
end

local function IsAFK()
    local afk = UnitIsAFK("player")
    return not IsSecret(afk) and afk == true
end

local function MaxLevel()
    return GetMaxPlayerLevel and GetMaxPlayerLevel() or FALLBACK_MAX_LEVEL
end

local function IsAtMaxLevel()
    return UnitLevel("player") >= MaxLevel()
end

local function SameLevelKillXP(level)
    return level * 5 + 45
end

local function SameLevelQuestXP(level)
    return QUEST_XP[math.min(level, #QUEST_XP)]
end

local function HourBucket(tracker)
    local key = math.floor(time() / 60)
    local bucket = tracker.hour[key]
    if not bucket then
        bucket = NewCounter()
        tracker.hour[key] = bucket
        for k in pairs(tracker.hour) do
            if k <= key - HOUR_BUCKETS then
                tracker.hour[k] = nil
            end
        end
    end
    return bucket
end

local function ForEachCounter(tracker, apply)
    apply(tracker.session)
    apply(tracker.currentLevel)
    apply(tracker.allTime)
    apply(HourBucket(tracker))
end

function ns.AddTrackerXP(tracker, amount, bonus)
    bonus = bonus or 0
    ForEachCounter(tracker, function(counter)
        counter.xp = counter.xp + amount
        counter.bonus = (counter.bonus or 0) + bonus
    end)
end

function ns.AddTrackerSeconds(tracker, amount)
    ForEachCounter(tracker, function(counter)
        counter.seconds = counter.seconds + amount
    end)
end

-- The game only reports the XP needed for the current level, so each one is
-- remembered when seen, for levels a big reward later skips over.
local function LearnLevelMax(max)
    local level = UnitLevel("player")
    if type(level) == "number" and not IsSecret(level) and max > 0 then
        db.levelMax[level] = max
    end
end

local function SyncBaseline()
    local cur, max = ReadXP()
    if cur then
        db.lastXP, db.lastMax = cur, max
        LearnLevelMax(max)
    end
    db.lastRested = ReadRested()
end

-- Rested doubles kill XP, and the pool shrinks by the whole doubled amount, so
-- half of the drop across an XP gain is bonus. The same gain also shows how
-- much of the XP you earn qualifies for rested (kills do, quests don't).
local function TakeRestedBonus(gained)
    local before = db.lastRested or 0
    local after = ReadRested()
    db.lastRested = after
    local bonus = math.min(math.max(before - after, 0), gained) / 2
    if before > 0 and gained > 0 then
        db.restedSample.base = db.restedSample.base + gained - bonus
        db.restedSample.bonus = db.restedSample.bonus + bonus
    end
    return bonus
end

local function RestedShare()
    local sample = db.restedSample
    if sample.base <= 0 then
        return 1
    end
    return math.min(sample.bonus / sample.base, 1)
end

-- /played backfill -----------------------------------------------------------

local function LevelMissingHistory()
    local cur = ReadXP()
    return cur and cur > db.currentLevel.xp
        and not db.currentLevel.noBackfill
        and not IsAtMaxLevel()
end

local function RestoreChatFrames()
    for index, chatFrame in ipairs(mutedChatFrames) do
        chatFrame:RegisterEvent("TIME_PLAYED_MSG")
        mutedChatFrames[index] = nil
    end
end

local function RequestPlayedQuietly()
    for index = 1, NUM_CHAT_WINDOWS or 10 do
        local chatFrame = _G["ChatFrame" .. index]
        if chatFrame and chatFrame:IsEventRegistered("TIME_PLAYED_MSG") then
            chatFrame:UnregisterEvent("TIME_PLAYED_MSG")
            mutedChatFrames[#mutedChatFrames + 1] = chatFrame
        end
    end
    C_Timer.After(PLAYED_REPLY_TIMEOUT, RestoreChatFrames)
    RequestTimePlayed()
end

local function OnTimePlayed(secondsThisLevel)
    -- Wait a frame so the chat frames don't receive this same reply.
    C_Timer.After(0, RestoreChatFrames)
    if LevelMissingHistory() then
        db.currentLevel.xp = ReadXP()
        db.currentLevel.seconds = secondsThisLevel
        ns.Refresh()
    end
end

-- Events ---------------------------------------------------------------------

local function OnEnteringWorld(isLogin, isReload)
    if isLogin or isReload then
        if isLogin then
            db.session = NewCounter()
            ns.StartPetSession()
        end
        local level = UnitLevel("player")
        if db.currentLevel.level ~= level then
            db.currentLevel = NewCounter()
            db.currentLevel.level = level
        end
        ready = true
    end
    SyncBaseline()
    if (isLogin or isReload) and LevelMissingHistory() then
        C_Timer.After(PLAYED_REQUEST_DELAY, RequestPlayedQuietly)
    end
    ns.Refresh()
end

-- XP needed to clear `level` when a reward jumped over it: the value seen
-- earlier if there is one, else a steady growth between the requirements of the
-- levels before and after the jump.
local function SkippedLevelMax(level, fromLevel, fromMax, toLevel, toMax)
    local known = db.levelMax[level]
    if known then return known end
    local share = (level - fromLevel) / (toLevel - fromLevel)
    return math.floor(fromMax * (toMax / fromMax) ^ share)
end

local function FinishLevel(counter, required, overflow)
    local xp = counter.xp - overflow
    local entry = {
        level = counter.level,
        seconds = counter.seconds,
        xp = xp,
        partial = xp < required * COMPLETE_LEVEL_SHARE or counter.seconds <= 0,
        finishedAt = time(),
    }
    db.history[#db.history + 1] = entry
    ns.AnnounceLevel(entry)
end

local function OnXPUpdate()
    local cur, max = ReadXP()
    if not cur or not db.lastXP then
        SyncBaseline()
        return
    end

    -- Levelling up restarts the XP count, and overflow from a large reward can
    -- leave it above the old value, so a changed requirement also counts.
    local required = db.lastMax
    local wrapped = pendingLevel or cur < db.lastXP or max ~= required
    local gained = wrapped and (required - db.lastXP + cur) or (cur - db.lastXP)
    db.lastXP, db.lastMax = cur, max

    -- A reward can pass several levels at once. The levels in between were
    -- never seen, so their XP is added to the gain and they are logged as
    -- partly tracked.
    local finished = db.currentLevel
    local newLevel, skipped = nil, {}
    if wrapped then
        local playerLevel = UnitLevel("player")
        if IsSecret(playerLevel) or type(playerLevel) ~= "number" then playerLevel = 0 end
        newLevel = math.max(pendingLevel or 0, playerLevel, (finished.level or 0) + 1)
        local fromLevel = finished.level
        if not fromLevel or newLevel - fromLevel > MAX_SKIPPED_LEVELS + 1 then fromLevel = newLevel - 1 end
        for level = fromLevel + 1, newLevel - 1 do
            local needed = SkippedLevelMax(level, fromLevel, required, newLevel, max)
            skipped[#skipped + 1] = { level = level, xp = needed }
            gained = gained + needed
        end
    end
    LearnLevelMax(max)

    local bonus = TakeRestedBonus(gained)
    if gained > 0 then
        ns.AddTrackerXP(db, gained, bonus)
    end
    if wrapped then
        local skippedXP = 0
        for _, entry in ipairs(skipped) do skippedXP = skippedXP + entry.xp end
        FinishLevel(finished, required, cur + skippedXP)
        for _, entry in ipairs(skipped) do
            local logged = { level = entry.level, seconds = 0, xp = entry.xp, partial = true, finishedAt = time() }
            db.history[#db.history + 1] = logged
            ns.AnnounceLevel(logged)
        end
        db.currentLevel = NewCounter()
        db.currentLevel.level = newLevel
        db.currentLevel.xp = cur
        pendingLevel = nil
    end
    ns.Refresh()
end

local function OnLevelUp(newLevel)
    if (db.currentLevel.level or 0) < newLevel then
        pendingLevel = newLevel
        -- The last XP update can be skipped, such as on reaching the level cap.
        C_Timer.After(LEVEL_UP_XP_WAIT, function()
            if pendingLevel then OnXPUpdate() end
        end)
    end
    ns.Refresh()
end

-- The pool only grows on its own (resting). Drops are left for the next XP
-- update so that they can be matched to the gain that caused them.
local function OnExhaustionUpdate()
    db.lastRested = math.max(db.lastRested or 0, ReadRested())
    ns.Refresh()
end

-- Public API -----------------------------------------------------------------

-- Adds up the counters behind a mode.
local function SumCounters(mode, tracker)
    local xp, seconds, bonus, quest, explore = 0, 0, 0, 0, 0
    if mode == "hour" then
        local oldest = math.floor(time() / 60) - HOUR_BUCKETS
        for key, bucket in pairs(tracker.hour) do
            if key > oldest then
                xp = xp + bucket.xp
                seconds = seconds + bucket.seconds
                bonus = bonus + (bucket.bonus or 0)
                quest = quest + (bucket.quest or 0)
                explore = explore + (bucket.explore or 0)
            end
        end
    else
        local counter = (mode == "session" and tracker.session)
            or (mode == "level" and tracker.currentLevel)
            or tracker.allTime
        xp, seconds, bonus = counter.xp, counter.seconds, counter.bonus or 0
        quest, explore = counter.quest or 0, counter.explore or 0
    end
    return xp, seconds, bonus, quest, explore
end

-- Reads the character's counters unless given another tracker.
function ns.GetStats(mode, tracker)
    local xp, seconds, bonus = SumCounters(mode, tracker or db)
    local perSecond
    if xp > 0 and seconds >= MIN_SAMPLE_SECONDS then
        perSecond = xp / seconds
    end
    return xp, seconds, perSecond, bonus
end

-- Seconds to earn `remaining` XP, or nil without enough data. Your underlying
-- pace excludes past rested bonus; the rested pool you still have then covers
-- part of the remaining XP. Unrested, this is remaining / pace.
function ns.GetEstimate(mode, remaining)
    local xp, seconds, perSecond, bonus = ns.GetStats(mode)
    if not perSecond then
        return nil
    end
    local toEarn = math.max(remaining / (1 + RestedShare()), remaining - ReadRested() / 2)
    return toEarn / ((xp - bonus) / seconds)
end

-- Same-level kills left, and quests left, if all of `remaining` came from one
-- of them. Each kill pays double while the rested pool lasts; quests never do.
function ns.GetKillsAndQuestsLeft(remaining, level)
    local killXP = SameLevelKillXP(level)
    local rested = math.min(ReadRested(), remaining)
    local kills = rested / (2 * killXP) + (remaining - rested) / killXP
    return math.ceil(kills), math.ceil(remaining / SameLevelQuestXP(level))
end

-- Pace ------------------------------------------------------------------------

-- XP per second with rested bonus left out, or nil without enough data.
local function UnderlyingPace(mode)
    local xp, seconds, perSecond, bonus = ns.GetStats(mode)
    if not perSecond then
        return nil
    end
    return (xp - bonus) / seconds
end

-- XP needed to clear `level`: the figure seen in the game, else the table, else
-- growth from the level below for a cap above 60.
local function XPForLevel(level)
    local known = db.levelMax[level]
    if known then return known end
    if XP_TABLE[level] then return XP_TABLE[level] end
    if level <= 1 then return XP_TABLE[1] end
    return XPForLevel(level - 1) * BEYOND_TABLE_GROWTH
end

-- Play time to reach the level cap, or nil without enough data. The rest of this level comes from
-- GetEstimate. Each later level needs its XP, and the pace is scaled by how much more a same-level
-- kill pays there, so later levels are not assumed to be earned at today's rate. A rough figure:
-- it assumes the same way of playing and no rested bonus.
function ns.GetMaxLevelEstimate(mode)
    if IsAtMaxLevel() then return nil end
    local cur, max, level = ns.GetProgress()
    local current = ns.GetEstimate(mode, max - cur)
    local pace = UnderlyingPace(mode)
    if not current or not pace then
        return nil
    end
    local total = current
    local baseKill = SameLevelKillXP(level)
    for next = level + 1, MaxLevel() - 1 do
        total = total + XPForLevel(next) * baseKill / (pace * SameLevelKillXP(next))
    end
    return total
end

-- How the pace in a mode compares with the last finished levels, as a fraction (0.1 is 10% faster),
-- and how many levels it was compared with. Each rate is divided by what a same-level kill pays at
-- that level, so the usual rise in XP per hour as you level is not counted as getting faster.
-- Levels that were only partly tracked are left out.
function ns.GetPaceComparison(mode)
    local xp, seconds, perSecond = ns.GetStats(mode)
    if not perSecond then return nil end
    local sum, count = 0, 0
    for index = #db.history, 1, -1 do
        local entry = db.history[index]
        if not entry.partial and entry.seconds > 0 then
            sum = sum + entry.xp / entry.seconds / SameLevelKillXP(entry.level)
            count = count + 1
            if count == COMPARE_LEVELS then break end
        end
    end
    if count < MIN_COMPARE_LEVELS or sum <= 0 then return nil end
    local nowRate = xp / seconds / SameLevelKillXP(UnitLevel("player"))
    return nowRate / (sum / count) - 1, count
end

-- XP by source -----------------------------------------------------------------

-- The game's own message templates ("Discovered %s: %d experience gained"), turned into patterns so
-- they match in any language.
local function PatternFromTemplate(template)
    if type(template) ~= "string" or template == "" then return nil end
    -- Placeholders first, so that the escaping below doesn't touch the format codes.
    local pattern = template:gsub("%%%%", "\3")
    pattern = pattern:gsub("%%%d%$s", "\1"):gsub("%%%d%$d", "\2"):gsub("%%s", "\1"):gsub("%%d", "\2")
    pattern = pattern:gsub("([%^%$%(%)%.%[%]%*%+%-%?%%])", "%%%1")
    pattern = pattern:gsub("\1", "(.+)"):gsub("\2", "(%%d+)"):gsub("\3", "%%%%")
    return "^" .. pattern .. "$"
end

local sourcePatterns

local function SourcePatterns()
    if not sourcePatterns then
        sourcePatterns = {
            { kind = "quest", pattern = PatternFromTemplate(_G.ERR_QUEST_REWARD_EXP_I) },
            { kind = "explore", pattern = PatternFromTemplate(_G.ERR_ZONE_EXPLORED_XP) },
        }
    end
    return sourcePatterns
end

-- The number in a message: the last capture that is all digits.
local function AmountIn(...)
    for index = select("#", ...), 1, -1 do
        local capture = select(index, ...)
        if type(capture) == "string" and capture:find("^%d+$") then
            return tonumber(capture)
        end
    end
end

-- Quest rewards and exploration say how much XP they gave. Kills and anything else are what is left of
-- the total, so the order of the message and the XP update doesn't matter.
local function OnSystemMessage(text)
    if type(text) ~= "string" or IsSecret(text) then return end
    for _, source in ipairs(SourcePatterns()) do
        if source.pattern then
            local amount = AmountIn(text:match(source.pattern))
            if amount then
                ForEachCounter(db, function(counter)
                    counter[source.kind] = (counter[source.kind] or 0) + amount
                end)
                return
            end
        end
    end
end

-- XP from kills and other sources, quests and exploration in a mode, and the time tracked.
function ns.GetSourceStats(mode)
    local xp, seconds, _, quest, explore = SumCounters(mode, db)
    return math.max(xp - quest - explore, 0), quest, explore, seconds
end

function ns.GetProgress()
    local cur, max = ReadXP()
    local level = UnitLevel("player")
    return cur or db.lastXP or 0, max or db.lastMax or 0, level, IsAtMaxLevel()
end

ns.GetRested = ReadRested
ns.IsPaused = IsAFK

function ns.SetMode(mode)
    db.mode = mode
    ns.Refresh()
end

function ns.ResetTracker(tracker, mode)
    if mode == "hour" then
        tracker.hour = {}
    elseif mode == "session" then
        tracker.session = NewCounter()
    elseif mode == "level" then
        local level = tracker.currentLevel.level
        tracker.currentLevel = NewCounter()
        tracker.currentLevel.level = level
        tracker.currentLevel.noBackfill = true
    elseif mode == "alltime" then
        tracker.allTime = NewCounter()
    end
end

function ns.Reset(mode)
    ns.ResetTracker(db, mode)
    ns.ResetPets(mode)
    ns.Refresh()
end

local engine = CreateFrame("Frame")
engine:RegisterEvent("ADDON_LOADED")
engine:SetScript("OnEvent", function(self, event, ...)
    if event == "ADDON_LOADED" then
        if ... == ADDON_NAME then
            self:UnregisterEvent("ADDON_LOADED")
            InitDB()
            ns.CreateUI()
            self:RegisterEvent("PLAYER_ENTERING_WORLD")
            self:RegisterEvent("PLAYER_XP_UPDATE")
            self:RegisterEvent("PLAYER_LEVEL_UP")
            self:RegisterEvent("UPDATE_EXHAUSTION")
            self:RegisterEvent("TIME_PLAYED_MSG")
            self:RegisterEvent("CHAT_MSG_SYSTEM")
            ns.CreateOptions() -- last, so a settings error can't stop tracking
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        OnEnteringWorld(...)
    elseif not ready then
        return
    elseif event == "PLAYER_XP_UPDATE" then
        if ... == "player" then OnXPUpdate() end
    elseif event == "PLAYER_LEVEL_UP" then
        OnLevelUp((...))
    elseif event == "UPDATE_EXHAUSTION" then
        OnExhaustionUpdate()
    elseif event == "CHAT_MSG_SYSTEM" then
        OnSystemMessage((...))
    elseif event == "TIME_PLAYED_MSG" then
        OnTimePlayed(select(2, ...))
    end
end)

engine:SetScript("OnUpdate", function(_, elapsed)
    if not ready then return end
    tickElapsed = tickElapsed + elapsed
    if tickElapsed >= 1 then
        local seconds = math.min(tickElapsed, MAX_TICK_SECONDS)
        if not IsAtMaxLevel() and not IsAFK() then
            ns.AddTrackerSeconds(db, seconds)
        end
        ns.UpdatePet(seconds)
        tickElapsed = 0
        ns.Refresh()
    end
end)
