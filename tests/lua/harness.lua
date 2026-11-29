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
local function NewFrame()
    local frame = { scripts = {}, events = {} }
    return setmetatable(frame, {
        __index = function(self, key)
            if key == "SetScript" then
                return function(_, name, fn) self.scripts[name] = fn end
            elseif key == "RegisterEvent" then
                return function(_, event) self.events[event] = true end
            elseif key == "NumLines" then
                return function() return 0 end
            elseif key == "UnregisterEvent" then
                return function(_, event) self.events[event] = nil end
            end
            return function() end
        end,
    })
end

-- Loads addon files into one shared environment, the way the game gives every
-- file of an addon the same name and namespace table.
function H.NewAddon(folder, files, extra)
    local env
    env = {
        time = os.time, date = os.date, print = function() end,
        CreateFrame = function()
            local frame = NewFrame()
            env.frames[#env.frames + 1] = frame
            return frame
        end,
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
