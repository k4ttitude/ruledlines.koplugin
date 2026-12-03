-- Run from the repo root: luajit test/lines_test.lua
package.path = "./?.lua;" .. package.path
local Lines = require("lines")

local ONE_COLUMN = { { left = 0, right = 600 } }

-- crengine returns full line boxes: every segment of a line has the line's
-- top and height. `segments` pieces of one line, starting at x0.
local function line(y, h, segments, x0)
    local boxes = {}
    for i = 1, segments or 3 do
        boxes[#boxes + 1] = { x = (x0 or 10) + (i - 1) * 90, y = y, w = 80, h = h }
    end
    return boxes
end

local function concat(...)
    local out = {}
    for _, list in ipairs({ ... }) do
        for _, v in ipairs(list) do out[#out + 1] = v end
    end
    return out
end

local function bottoms(lines)
    local out = {}
    for i, l in ipairs(lines) do out[i] = l.bottom end
    return table.concat(out, ",")
end

local function check(boxes, want, areas)
    local got = Lines.group(boxes, areas or ONE_COLUMN)[1]
    assert(bottoms(got) == want, "got " .. bottoms(got) .. ", want " .. want)
end

local tests = {}

tests["paragraph of three lines gives three bottoms"] = function()
    check(concat(line(100, 34), line(134, 34), line(168, 34, 1)), "134,168,202")
end

tests["heading taller than body keeps its rule"] = function()
    check(concat(line(40, 60, 2), line(100, 30), line(130, 30)), "100,130,160")
end

tests["line holding an inline image keeps its rule"] = function()
    check(concat(line(100, 30), line(130, 51), line(181, 30)), "130,181,211")
end

tests["drop cap float spanning three lines is ignored"] = function()
    local cap = { { x = 10, y = 100, w = 55, h = 102 } }
    check(concat(line(100, 34, 3, 70), line(134, 34, 3, 70), line(168, 34, 3, 70), cap),
        "134,168,202")
end

tests["raised cap one and a half lines tall does not add a rule"] = function()
    local cap = { { x = 10, y = 100, w = 40, h = 51 } }
    check(concat(line(100, 34, 3, 60), line(134, 34, 3, 60), cap), "134,168")
end

tests["segments one pixel apart are one line"] = function()
    check({ { x = 10, y = 100, w = 50, h = 30 }, { x = 70, y = 101, w = 50, h = 30 } }, "130")
end

tests["two columns are grouped separately"] = function()
    local areas = { { left = 0, right = 300 }, { left = 300, right = 600 } }
    local got = Lines.group(concat(line(100, 34, 2), line(134, 34, 2), line(117, 34, 2, 320)), areas)
    assert(bottoms(got[1]) == "134,168", bottoms(got[1]))
    assert(bottoms(got[2]) == "151", bottoms(got[2]))
end

tests["empty and broken boxes give no lines"] = function()
    check({ { x = 1, y = 1, w = 0, h = 10 }, { x = 1 } }, "")
    check({}, "")
end

local names = {}
for name in pairs(tests) do names[#names + 1] = name end
table.sort(names)
local failed = 0
for _, name in ipairs(names) do
    local ok, err = pcall(tests[name])
    print((ok and "ok   " or "FAIL ") .. name .. (ok and "" or ": " .. tostring(err)))
    if not ok then failed = failed + 1 end
end
os.exit(failed == 0 and 0 or 1)
