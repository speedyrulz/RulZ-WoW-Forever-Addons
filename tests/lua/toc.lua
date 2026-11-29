-- Every file a .toc lists must exist, every .lua file must be listed, and the
-- catalog must name the same addons as the addons folder.
package.path = "tests/lua/?.lua;" .. package.path
local H = require("harness")

local function Lines(command)
    local out = {}
    local pipe = assert(io.popen(command))
    for line in pipe:lines() do out[#out + 1] = line end
    pipe:close()
    return out
end

local function Exists(path)
    local file = io.open(path, "r")
    if file then file:close() end
    return file ~= nil
end

local folders = Lines("ls addons")

H.describe("addon folders", function()
    for _, folder in ipairs(folders) do
        H.it(folder .. " lists exactly its Lua files", function()
            local tocPath = "addons/" .. folder .. "/" .. folder .. ".toc"
            H.truthy(Exists(tocPath), "missing " .. tocPath)
            local listed = {}
            for line in io.lines(tocPath) do
                line = line:gsub("%s+$", "")
                if line ~= "" and not line:find("^#") then
                    listed[line] = true
                    H.truthy(Exists("addons/" .. folder .. "/" .. line), "listed but missing: " .. line)
                end
            end
            for _, file in ipairs(Lines("ls addons/" .. folder .. " | grep '\\.lua$'")) do
                H.truthy(listed[file], file .. " is not listed in the .toc")
            end
        end)
        H.it(folder .. " has a version and a catalog entry with an icon", function()
            local toc = assert(io.open("addons/" .. folder .. "/" .. folder .. ".toc")):read("*a")
            H.truthy(toc:find("## Version:%s*%d+%.%d+%.%d+"), "no ## Version line")
            local catalog = assert(io.open("catalog/addons.json")):read("*a")
            H.truthy(catalog:find('"id": "' .. folder .. '"', 1, true), "not in catalog/addons.json")
            H.truthy(Exists("catalog/icons/" .. folder .. ".png"), "missing catalog icon")
        end)
    end
end)

H.finish()
