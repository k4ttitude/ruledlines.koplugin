local Blitbuffer = require("ffi/blitbuffer")
local Dispatcher = require("dispatcher")
local InfoMessage = require("ui/widget/infomessage")
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local logger = require("logger")
local T = require("ffi/util").template
local _ = require("gettext")

local Lines = require("lines")

local SETTINGS_KEY = "ruledlines"
local DEFAULTS = { enabled = true, style = "dotted", thickness = 1, offset = 0 }
local STYLES = { "dotted", "dashed", "solid" }
local STYLE_NAMES = { dotted = _("Dotted"), dashed = _("Dashed"), solid = _("Solid") }
local RANGES = { thickness = { 1, 4 }, offset = { -10, 10 } }

local RuledLines = WidgetContainer:extend{
    name = "ruledlines",
    is_doc_only = true,
}

-- Fills gaps and clamps bad values in a saved settings table.
local function normalize(saved)
    local s = {}
    for k, v in pairs(DEFAULTS) do s[k] = v end
    if type(saved) ~= "table" then return s end
    if type(saved.enabled) == "boolean" then s.enabled = saved.enabled end
    if STYLE_NAMES[saved.style] then s.style = saved.style end
    for field, range in pairs(RANGES) do
        local v = tonumber(saved[field])
        if v then s[field] = math.max(range[1], math.min(range[2], math.floor(v))) end
    end
    return s
end

function RuledLines:init()
    -- Fixed-layout documents (PDF, CBZ) have no reflowed text lines.
    if not self.ui.rolling then return end
    self:loadSettings()
    self:onDispatcherRegisterActions()
    self.ui.menu:registerToMainMenu(self)
    self.ui.view:registerViewModule("ruledlines", self)
end

-- This book's settings if it has any, else the defaults for new books (the
-- same key in G_reader_settings), else the built-in defaults.
function RuledLines:loadSettings()
    local book = self.ui.doc_settings:readSetting(SETTINGS_KEY)
    self.has_book_settings = type(book) == "table"
    self.settings = normalize(book or G_reader_settings:readSetting(SETTINGS_KEY))
end

function RuledLines:redraw()
    UIManager:setDirty(self.ui.view.dialog, "partial")
end

-- Every change, from the menu or a gesture, belongs to this book only.
function RuledLines:set(field, value)
    self.settings[field] = value
    self.ui.doc_settings:saveSetting(SETTINGS_KEY, self.settings)
    self.has_book_settings = true
    self:redraw()
end

function RuledLines:saveAsDefault()
    G_reader_settings:saveSetting(SETTINGS_KEY, normalize(self.settings))
    UIManager:show(InfoMessage:new{ text = _("New books will use these settings."), timeout = 2 })
end

function RuledLines:resetBook()
    self.ui.doc_settings:delSetting(SETTINGS_KEY)
    self:loadSettings()
    self:redraw()
end

function RuledLines:onDispatcherRegisterActions()
    Dispatcher:registerAction("ruledlines_toggle", {
        category = "none",
        event = "ToggleRuledLines",
        title = _("Toggle ruled lines"),
        rolling = true,
    })
end

function RuledLines:onToggleRuledLines()
    if not self.settings then return end -- PDF or CBZ: plugin not active
    self:set("enabled", not self.settings.enabled)
    return true
end

-- Text columns on screen: one, or two in two-page mode.
function RuledLines:getAreas()
    local doc, view = self.ui.document, self.ui.view
    local w, h = view.dimen.w, view.dimen.h
    local m = doc:getPageMargins()
    local top, bottom = 0, h
    if view.view_mode == "page" then
        top = m.top + doc:getHeaderHeight()
        bottom = h - m.bottom
    end
    -- Text runs under the status bar unless it reclaims its height. Rules
    -- must stay off the bar, since view modules paint after it.
    if view.footer_visible and view.footer and not view.footer.settings.reclaim_height then
        bottom = math.min(bottom, h - view.footer:getHeight())
    end
    if view.view_mode == "page" and doc:getVisiblePageCount() > 1 then
        local page2_x = doc:getPageOffsetX(doc:getCurrentPage(true) + 1)
        if type(page2_x) ~= "number" or page2_x <= 0 or page2_x >= w then
            page2_x = math.floor(w / 2)
        end
        return {
            -- Same left-page edge as ReaderView's note marks.
            { left = m.left, right = w - m.right - page2_x, top = top, bottom = bottom },
            { left = page2_x + m.left, right = w - m.right, top = top, bottom = bottom },
        }, page2_x
    end
    return { { left = m.left, right = w - m.right, top = top, bottom = bottom } }
end

-- Line segments of all text on screen. Uses the range from this screen's first
-- page to the next screen's first page: getScreenBoxesFromPositions keeps only
-- segments on screen and, unlike getTextFromPositions, leaves crengine's
-- selection alone (search hits, footnote target highlight).
function RuledLines:getScreenBoxes(areas)
    local doc = self.ui.document
    -- In scroll mode the screen can show the end of one page and the start of
    -- the next, so the range must reach two pages on.
    local next_page = doc:getCurrentPage() + (self.ui.view.view_mode == "page" and 1 or 2)
    if next_page <= doc:getPageCount() then
        return doc:getScreenBoxesFromPositions(doc:getXPointer(),
            doc:getPageXPointer(next_page), true) or {}
    end
    -- shortcut: the last screen has no next page to end the range, so fall
    -- back to a screen selection, which clears crengine's selection here only.
    -- End it in the first column: in two-page mode the right page may be empty,
    -- and a point there makes crengine return nothing.
    local area = areas[1]
    local result = doc:getTextFromPositions({ x = area.left, y = area.top },
        { x = area.right - 1, y = area.bottom - 1 }, true)
    local boxes = result and result.sboxes or {}
    if #areas > 1 and doc:getCurrentPage(true) + 1 <= doc:getPageCount(true) then
        result = doc:getTextFromPositions({ x = areas[2].left, y = areas[2].top },
            { x = areas[2].right - 1, y = areas[2].bottom - 1 }, true)
        for _, b in ipairs(result and result.sboxes or {}) do boxes[#boxes + 1] = b end
    end
    return boxes
end

-- Returns areas, each with a `lines` list. Cached until the page, the
-- rendering or the screen size changes.
function RuledLines:getGeometry()
    local doc, view = self.ui.document, self.ui.view
    local key = table.concat({ doc:getCurrentPos(), self.ui.rolling.rendering_hash,
        doc:getPartialRerenderingsCount(), view.view_mode, view.dimen.w, view.dimen.h,
        doc:getVisiblePageCount() }, "|")
    if key == self.cache_key then return self.cache end

    local areas, page2_x = self:getAreas()
    local boxes = self:getScreenBoxes(areas)
    -- Boxes are assigned to a column by their centre, so the columns used for
    -- grouping run up to the page split, not to the margins.
    local columns = page2_x
        and { { left = 0, right = page2_x }, { left = page2_x, right = view.dimen.w } }
        or { { left = 0, right = view.dimen.w } }
    local grouped = Lines.group(boxes, columns)
    for i, area in ipairs(areas) do area.lines = grouped[i] end

    self.cache_key, self.cache = key, areas
    return areas
end

local function drawRule(bb, style, x0, x1, y, t)
    if style == "solid" then
        bb:paintRect(x0, y, x1 - x0, t, Blitbuffer.COLOR_BLACK)
        return
    end
    local mark, gap
    if style == "dotted" then mark, gap = t, 2 * t else mark, gap = 6 * t, 4 * t end
    for x = x0, x1 - mark, mark + gap do
        bb:paintRect(x, y, mark, t, Blitbuffer.COLOR_BLACK)
    end
end

function RuledLines:paintTo(bb, x, y)
    if not self.settings.enabled then return end
    local ok, err = pcall(function()
        local s = self.settings
        for _, area in ipairs(self:getGeometry()) do
            for _, line in ipairs(area.lines) do
                local line_y = math.floor(line.bottom) - s.thickness + s.offset
                if line_y >= area.top and line_y + s.thickness <= area.bottom then
                    drawRule(bb, s.style, x + area.left, x + area.right, y + line_y, s.thickness)
                end
            end
        end
    end)
    if not ok then logger.warn("ruledlines: paint failed:", err) end
end

-- A "-  value  +" submenu for one numeric setting.
function RuledLines:stepper(field, label)
    local lo, hi = RANGES[field][1], RANGES[field][2]
    local function step(delta)
        return {
            text = delta < 0 and "−" or "+",
            keep_menu_open = true,
            enabled_func = function()
                local v = self.settings[field] + delta
                return v >= lo and v <= hi
            end,
            callback = function(menu)
                self:set(field, self.settings[field] + delta)
                menu:updateItems()
            end,
        }
    end
    return {
        text_func = function() return T(label, self.settings[field]) end,
        sub_item_table = {
            step(-1),
            { text_func = function() return tostring(self.settings[field]) end, enabled = false },
            step(1),
        },
    }
end

function RuledLines:addToMainMenu(menu_items)
    local styles = {}
    for _, style in ipairs(STYLES) do
        styles[#styles + 1] = {
            text = STYLE_NAMES[style],
            radio = true,
            checked_func = function() return self.settings.style == style end,
            callback = function() self:set("style", style) end,
        }
    end
    local offset = self:stepper("offset", _("Vertical offset: %1 px"))
    offset.separator = true
    menu_items.ruledlines = {
        text = _("Ruled lines"),
        sorting_hint = "typeset",
        sub_item_table = {
            {
                text = _("Show ruled lines"),
                checked_func = function() return self.settings.enabled end,
                callback = function() self:onToggleRuledLines() end,
            },
            { text = _("Style"), sub_item_table = styles },
            self:stepper("thickness", _("Thickness: %1 px")),
            offset,
            {
                text = _("Use these settings for new books"),
                keep_menu_open = true,
                callback = function() self:saveAsDefault() end,
            },
            {
                text = _("Reset this book to the default"),
                keep_menu_open = true,
                enabled_func = function() return self.has_book_settings end,
                callback = function(menu)
                    self:resetBook()
                    menu:updateItems()
                end,
            },
        },
    }
end

return RuledLines
