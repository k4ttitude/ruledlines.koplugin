-- Groups crengine text segments into visual lines. Pure Lua, no KOReader
-- imports, so test/lines_test.lua can run it with plain luajit.
--
-- crengine returns full line boxes: every segment on one visual line has the
-- same top and bottom, whatever its font size. So a line is the set of
-- segments sharing a top and bottom.

local Lines = {}

local TOLERANCE = 1 -- px, rounding slack between segments of one line

local function close(a, b) return math.abs(a - b) <= TOLERANCE end

local function areaIndex(areas, center_x)
    for i, area in ipairs(areas) do
        if center_x >= area.left and center_x < area.right then return i end
    end
end

local function groupColumn(boxes)
    table.sort(boxes, function(a, b)
        if a.y ~= b.y then return a.y < b.y end
        return a.h < b.h
    end)
    local lines = {}
    for _, box in ipairs(boxes) do
        local bottom = box.y + box.h
        local line = lines[#lines]
        if not (line and close(line.top, box.y) and close(line.bottom, bottom)) then
            lines[#lines + 1] = { top = box.y, bottom = bottom }
        end
    end

    -- Line boxes stack without overlapping. A box with another line starting
    -- inside it is a float (a drop cap, a floated image), not a text line.
    local kept = {}
    for _, line in ipairs(lines) do
        local is_float = false
        for _, other in ipairs(lines) do
            if other.top > line.top + TOLERANCE and other.top < line.bottom - TOLERANCE then
                is_float = true
                break
            end
        end
        if not is_float then kept[#kept + 1] = line end
    end
    return kept
end

-- boxes: { {x, y, w, h}, ... } in screen pixels.
-- areas: { {left, right}, ... }, one per text column.
-- Returns one list of { top, bottom } per area, sorted top to bottom.
function Lines.group(boxes, areas)
    local columns = {}
    for i = 1, #areas do columns[i] = {} end
    for _, b in ipairs(boxes) do
        if type(b.x) == "number" and type(b.y) == "number"
            and type(b.w) == "number" and type(b.h) == "number"
            and b.w > 0 and b.h > 0 then
            local i = areaIndex(areas, b.x + b.w / 2)
            if i then table.insert(columns[i], b) end
        end
    end
    local result = {}
    for i = 1, #areas do result[i] = groupColumn(columns[i]) end
    return result
end

return Lines
