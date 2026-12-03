-- Run from the repo root: luajit test/settings_test.lua
-- Loads main.lua with KOReader's modules stubbed, to test which settings win.
package.path = "./?.lua;" .. package.path

local function noop() end
local stubs = {
    ["ffi/blitbuffer"] = { COLOR_BLACK = 0 },
    ["dispatcher"] = { registerAction = noop },
    ["ui/uimanager"] = { setDirty = noop, show = noop },
    ["ui/widget/infomessage"] = { new = function(_, t) return t end },
    ["ui/widget/container/widgetcontainer"] = { extend = function(_, t) return t end },
    ["logger"] = { warn = noop },
    ["ffi/util"] = { template = function(s, v) return (s:gsub("%%1", tostring(v))) end },
    ["gettext"] = function(s) return s end,
}
for name, stub in pairs(stubs) do package.preload[name] = function() return stub end end

local function store(initial)
    local data = initial or {}
    return {
        data = data,
        readSetting = function(_, k) return data[k] end,
        saveSetting = function(_, k, v) data[k] = v end,
        delSetting = function(_, k) data[k] = nil end,
    }
end

local RuledLines = require("main")

-- Opens a "book" with the given saved settings.
local function open(global, book)
    G_reader_settings = store({ ruledlines = global })
    local doc_settings = store({ ruledlines = book })
    local plugin = setmetatable({
        ui = {
            rolling = {},
            doc_settings = doc_settings,
            menu = { registerToMainMenu = noop },
            view = { registerViewModule = noop, dialog = {} },
        },
    }, { __index = RuledLines })
    plugin:init()
    return plugin, doc_settings
end

local tests = {}

tests["a new book with no saved defaults uses the built-in ones"] = function()
    local p = open(nil, nil)
    assert(p.settings.style == "dotted" and p.settings.thickness == 1 and p.settings.enabled)
    assert(not p.has_book_settings)
end

tests["a new book uses the defaults for new books"] = function()
    local p = open({ style = "solid", offset = 3 }, nil)
    assert(p.settings.style == "solid" and p.settings.offset == 3)
end

tests["a book's own settings beat the defaults"] = function()
    local p = open({ style = "solid" }, { style = "dashed" })
    assert(p.settings.style == "dashed" and p.has_book_settings)
end

tests["a change is saved to the book and not to the defaults"] = function()
    local p, book = open({ style = "solid" }, nil)
    p:set("thickness", 3)
    assert(book.data.ruledlines.thickness == 3)
    assert(G_reader_settings.data.ruledlines.thickness == nil)
    assert(p.has_book_settings)
end

tests["the gesture toggle is saved to the book"] = function()
    local p, book = open(nil, nil)
    p:onToggleRuledLines()
    assert(book.data.ruledlines.enabled == false)
end

tests["use as default copies this book's settings"] = function()
    local p = open(nil, { style = "dashed", offset = -2 })
    p:saveAsDefault()
    local g = G_reader_settings.data.ruledlines
    assert(g.style == "dashed" and g.offset == -2)
    p:set("offset", 5)
    assert(g.offset == -2, "defaults must be a copy, not the live table")
end

tests["reset drops the book's settings and returns to the defaults"] = function()
    local p, book = open({ style = "solid" }, { style = "dashed" })
    p:resetBook()
    assert(book.data.ruledlines == nil)
    assert(p.settings.style == "solid" and not p.has_book_settings)
end

tests["bad saved values are clamped or ignored"] = function()
    local p = open(nil, { style = "wavy", thickness = 99, offset = "-50", enabled = "yes" })
    local s = p.settings
    assert(s.style == "dotted" and s.thickness == 4 and s.offset == -10 and s.enabled == true)
end

tests["the menu builds and reset is enabled only for a book with settings"] = function()
    local p = open(nil, nil)
    local items = {}
    p:addToMainMenu(items)
    local menu = items.ruledlines.sub_item_table
    assert(#menu == 6, #menu)
    assert(menu[3].text_func() == "Thickness: 1 px")
    assert(menu[4].separator == true)
    local reset = menu[6]
    assert(not reset.enabled_func())
    menu[3].sub_item_table[3].callback({ updateItems = noop })
    assert(p.settings.thickness == 2 and reset.enabled_func())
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
