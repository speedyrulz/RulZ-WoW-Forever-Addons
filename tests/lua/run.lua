-- Runs every test file. From the repository root: lua5.1 tests/lua/run.lua
local files = { "auction", "auction-ui", "levelup", "levelup-ui", "equipment", "equipment-ui", "toc" }
local failed = false
for _, name in ipairs(files) do
    print("== " .. name)
    local ok = os.execute("lua5.1 tests/lua/" .. name .. ".lua")
    if ok ~= 0 and ok ~= true then failed = true end
end
os.exit(failed and 1 or 0)
