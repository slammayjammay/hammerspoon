-- Help View Module
-- Renders the help/controls view

local M = {}

local TITLE_COLOR = { red = 0.502, green = 0.906, blue = 0.988, alpha = 1 }
local ACCENT_COLOR = { red = 0.992, green = 0.220, blue = 0.827, alpha = 1 }
local BACKGROUND_COLOR = { red = 0.102, green = 0.102, blue = 0.102, alpha = 0.95 }

-- Layout constants - adjust these to fit content
local OVERLAY_WIDTH = 650
local KEY_COLUMN_WIDTH = 240
local DESC_COLUMN_WIDTH = 300
local LINE_HEIGHT = 26

-- Help content structure
local HELP_SECTIONS = {
    {
        title = "App Mode:",
        items = {
            {"Command+Tab", "Open switcher"},
            {"Tab", "Next app"},
            {"Shift", "Previous app"},
            {"`", "Show windows for app"},
            {"Command+Q", "Force quit app"},
            {"Command+D", "Toggle disable app"},
            {"Command+W", "Close window"}
        }
    },
    {
        title = "Window Mode:",
        items = {
            {"`", "Next window"},
            {"Shift", "Previous window"},
            {"Tab", "Back to apps"}
        }
    },
    {
        title = "General:",
        items = {
            {"1-9", "Jump to app"},
            {"Hover", "Select with mouse"},
            {"Command+H", "Toggle this help"},
            {"Release Command", "Activate selection"}
        }
    },
    {
        title = "Quick Switching:",
        items = {
            {"Command+M, letter", "Mark app with letter"},
            {"Command+M (if marked)", "Unmark current app"},
            {"Command+Shift+Tab+letter", "Switch to marked app"}
        }
    }
}

-- Calculate height based on content
local function calculateHeight()
    local height = 60  -- Initial top padding
    for _, section in ipairs(HELP_SECTIONS) do
        height = height + LINE_HEIGHT  -- Section title
        height = height + (#section.items * LINE_HEIGHT)  -- Items
        height = height + 10  -- Section spacing
    end
    height = height + 20  -- Bottom padding
    return height
end

function M.getDimensions()
    return OVERLAY_WIDTH, calculateHeight()
end

function M.render()
    local elements = {}
    local overlayWidth, overlayHeight = M.getDimensions()

    -- Background
    elements[#elements + 1] = {
        type = "rectangle",
        fillColor = BACKGROUND_COLOR,
        strokeColor = { red = 0.3, green = 0.3, blue = 0.3, alpha = 1 },
        strokeWidth = 2,
        roundedRectRadii = { xRadius = 10, yRadius = 10 },
        frame = { x = 0, y = 0, w = overlayWidth, h = overlayHeight }
    }

    -- Title
    elements[#elements + 1] = {
        type = "text",
        text = "Controls",
        textFont = "Helvetica-Bold",
        textSize = 18,
        textColor = TITLE_COLOR,
        textAlignment = "center",
        frame = { x = 0, y = 20, w = overlayWidth, h = 30 }
    }

    local function addRow(keyText, descText, x, y, keyWidth, descWidth)
        elements[#elements + 1] = {
            type = "text",
            text = keyText,
            textFont = "Helvetica-Bold",
            textSize = 16,
            textColor = ACCENT_COLOR,
            textAlignment = "left",
            frame = { x = x, y = y, w = keyWidth, h = 20 }
        }

        elements[#elements + 1] = {
            type = "text",
            text = descText,
            textFont = "Helvetica",
            textSize = 16,
            textColor = { red = 1, green = 1, blue = 1, alpha = 0.9 },
            textAlignment = "right",
            frame = { x = x + keyWidth + 10, y = y, w = descWidth, h = 20 }
        }

        elements[#elements + 1] = {
            type = "rectangle",
            fillColor = { red = 0.3, green = 0.3, blue = 0.3, alpha = 0.2 },
            strokeColor = { red = 0.3, green = 0.3, blue = 0.3, alpha = 0.2 },
            strokeWidth = 1,
            frame = { x = x, y = y + 22, w = keyWidth + 10 + descWidth, h = 1 }
        }
    end

    local function addText(text, x, y, w, bold)
        elements[#elements + 1] = {
            type = "text",
            text = text,
            textFont = bold and "Helvetica-Bold" or "Helvetica",
            textSize = bold and 18 or 16,
            textColor = { red = 1, green = 1, blue = 1, alpha = bold and 1 or 0.9 },
            textAlignment = "left",
            frame = { x = x, y = y, w = w, h = 20 }
        }
    end

    local yPos = 60
    local tableWidth = KEY_COLUMN_WIDTH + 10 + DESC_COLUMN_WIDTH
    local leftMargin = (overlayWidth - tableWidth) / 2

    -- Render all sections
    for _, section in ipairs(HELP_SECTIONS) do
        addText(section.title, leftMargin, yPos, tableWidth, true)
        yPos = yPos + LINE_HEIGHT

        for _, item in ipairs(section.items) do
            addRow(item[1], item[2], leftMargin, yPos, KEY_COLUMN_WIDTH, DESC_COLUMN_WIDTH)
            yPos = yPos + LINE_HEIGHT
        end

        yPos = yPos + 10  -- Section spacing
    end

    return elements, overlayWidth, overlayHeight
end

return M
