-- A tiny test runner and WoW environment for the addons' logic. It needs only
-- Lua 5.1 (the version the game runs), so nothing has to be installed.
local H = {}

local passed, failed, current = 0, 0, ""
local failures = {}

function H.describe(name, fn)
    current = name
    fn()
end

function H.it(name, fn)
    local ok, err = xpcall(fn, debug.traceback)
    if ok then
        passed = passed + 1
    else
        failed = failed + 1
        failures[#failures + 1] = current .. " > " .. name .. "\n" .. tostring(err)
    end
end

function H.eq(actual, expected, message)
    if actual ~= expected then
        error((message or "values differ") .. ": expected " .. tostring(expected)
            .. ", got " .. tostring(actual), 2)
    end
end

function H.near(actual, expected, tolerance, message)
    if type(actual) ~= "number" or math.abs(actual - expected) > (tolerance or 1e-6) then
        error((message or "values differ") .. ": expected about " .. tostring(expected)
            .. ", got " .. tostring(actual), 2)
    end
end

function H.truthy(value, message)
    if not value then error(message or "expected a true value", 2) end
end

function H.finish()
    for _, text in ipairs(failures) do print("FAIL " .. text) end
    print(string.format("%d passed, %d failed", passed, failed))
    os.exit(failed == 0 and 0 or 1)
end

-- A frame that accepts every call and remembers its scripts and events.
-- With `deep`, any other method returns another such frame (as CreateFontString does in the
-- game), and SetText is remembered, so the UI files can run.
local function NewFrame(deep, registry)
    local frame = { scripts = {}, events = {} }
    if registry then registry[#registry + 1] = frame end
    return setmetatable(frame, {
        __index = function(self, key)
            if key == "SetScript" then
                return function(_, name, fn) self.scripts[name] = fn end
            elseif key == "RegisterEvent" then
                return function(_, event) self.events[event] = true end
            elseif key == "NumLines" then
                return function() return 0 end
            elseif deep and key == "SetShown" then
                return function(_, shown) self.shown = shown and true or false end
            elseif deep and key == "Show" then
                return function() self.shown = true end
            elseif deep and key == "Hide" then
                return function() self.shown = false end
            elseif deep and key == "IsShown" then
                return function() return self.shown == true end
            elseif deep and key == "SetText" then
                return function(_, text) self.text = text end
            elseif deep and key == "GetText" then
                return function() return self.text end
            elseif deep and (key:find("^Is") or key:find("^Get%a*Num")) then
                return function() return false end
            elseif deep and (key:find("Level$") or key:find("Scale$") or key == "GetWidth" or key == "GetHeight") then
                return function() return 1 end
            elseif deep then
                return function() return NewFrame(true, registry) end
            elseif key == "UnregisterEvent" then
                return function(_, event) self.events[event] = nil end
            end
            return function() end
        end,
    })
end

-- Loads addon files into one shared environment, the way the game gives every
-- file of an addon the same name and namespace table.
function H.NewAddon(folder, files, extra, deep)
    local env
    env = {
        time = os.time, date = os.date, print = function() end,
        CreateFrame = function()
            local frame = NewFrame(deep, env.allFrames)
            env.frames[#env.frames + 1] = frame
            return frame
        end,
        allFrames = {}, -- with `deep`, also every frame and font string made through one
        frames = {},
    }
    for k, v in pairs(_G) do
        if env[k] == nil then env[k] = v end
    end
    for k, v in pairs(extra or {}) do env[k] = v end
    env._G = env
    local ns = {}
    local name = folder:match("[^/]+$")
    for _, file in ipairs(files) do
        local chunk = assert(loadfile("addons/" .. folder .. "/" .. file))
        setfenv(chunk, env)
        chunk(name, ns)
    end
    return ns, env
end

return H
