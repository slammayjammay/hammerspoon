-- List View Module
-- Handles rendering the app/window list with icons

local M = {}

-- Configuration
local ICON_SIZE = 128
local ICON_PADDING = 16
local HORIZONTAL_PADDING = 20
local NUMBER_HEIGHT = 20
local TITLE_HEIGHT = 28
local TITLE_TOP_PADDING = 12
local ICON_TOP_MARGIN = 10
local INSTRUCTIONS_HEIGHT = 24
local INSTRUCTIONS_BOTTOM_PADDING = 12
local KEYLINE_SPACING = 20

-- Colors
local BACKGROUND_COLOR = { red = 0.102, green = 0.102, blue = 0.102, alpha = 0.95 }
local TITLE_COLOR = { red = 0.502, green = 0.906, blue = 0.988, alpha = 1 }
local ACCENT_COLOR = { red = 0.992, green = 0.220, blue = 0.827, alpha = 1 }

function M.calculateDimensions(itemCount)
    local width = HORIZONTAL_PADDING * 2 + (itemCount * (ICON_SIZE + ICON_PADDING)) - ICON_PADDING
    local height = TITLE_TOP_PADDING + TITLE_HEIGHT + ICON_TOP_MARGIN + ICON_SIZE + NUMBER_HEIGHT +
                   KEYLINE_SPACING + 1 + KEYLINE_SPACING + INSTRUCTIONS_HEIGHT + INSTRUCTIONS_BOTTOM_PADDING
    return width, height
end

function M.render(items, currentIndex, title, markedApps, markModeState, flashRed)
    local elements = {}
    local itemCount = #items
    local overlayWidth, overlayHeight = M.calculateDimensions(itemCount)

    markedApps = markedApps or {}
    markModeState = markModeState or { active = false, key = nil, appIndex = nil }
    flashRed = flashRed or false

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
        text = title,
        textFont = "Helvetica-Bold",
        textSize = 19,
        textColor = TITLE_COLOR,
        textAlignment = "center",
        frame = { x = 0, y = TITLE_TOP_PADDING, w = overlayWidth, h = TITLE_HEIGHT }
    }

    -- Icons
    local startX = HORIZONTAL_PADDING
    local iconY = TITLE_TOP_PADDING + TITLE_HEIGHT + ICON_TOP_MARGIN

    for i, windowInfo in ipairs(items) do
        local isSelected = (i == currentIndex)
        local xPos = startX + (i - 1) * (ICON_SIZE + ICON_PADDING)

        -- Selection background
        if isSelected then
            local highlightColor = flashRed and { red = 1, green = 0, blue = 0, alpha = 1 } or ACCENT_COLOR
            local backgroundColor = flashRed and { red = 1, green = 0, blue = 0, alpha = 0.3 } or { red = ACCENT_COLOR.red, green = ACCENT_COLOR.green, blue = ACCENT_COLOR.blue, alpha = 0.3 }

            elements[#elements + 1] = {
                type = "rectangle",
                fillColor = backgroundColor,
                roundedRectRadii = { xRadius = 12, yRadius = 12 },
                strokeColor = highlightColor,
                strokeWidth = 3,
                frame = { x = xPos - 3, y = iconY - 3, w = ICON_SIZE + 6, h = ICON_SIZE + NUMBER_HEIGHT + 6 }
            }
        end

        -- App icon
        local appIcon = nil
        local bundleID = windowInfo.app:bundleID()
        if bundleID then
            appIcon = hs.image.imageFromAppBundle(bundleID)
        end

        if not appIcon then
            appIcon = hs.image.imageFromName(windowInfo.title)
        end

        if appIcon then
            elements[#elements + 1] = {
                type = "image",
                image = appIcon,
                frame = { x = xPos, y = iconY, w = ICON_SIZE, h = ICON_SIZE }
            }
        else
            -- Fallback rectangle
            elements[#elements + 1] = {
                type = "rectangle",
                fillColor = { red = 0.4, green = 0.4, blue = 0.4, alpha = 0.8 },
                roundedRectRadii = { xRadius = 8, yRadius = 8 },
                frame = { x = xPos, y = iconY, w = ICON_SIZE, h = ICON_SIZE }
            }

            elements[#elements + 1] = {
                type = "text",
                text = string.sub(windowInfo.title, 1, 4),
                textFont = "Helvetica-Bold",
                textSize = 18,
                textColor = { red = 1, green = 1, blue = 1, alpha = 1 },
                textAlignment = "center",
                frame = { x = xPos, y = iconY + ICON_SIZE/2 - 12, w = ICON_SIZE, h = 24 }
            }
        end

        -- Disabled overlay
        if windowInfo.isDisabled then
            elements[#elements + 1] = {
                type = "rectangle",
                fillColor = { red = 0.5, green = 0.5, blue = 0.5, alpha = 0.5 },
                roundedRectRadii = { xRadius = 8, yRadius = 8 },
                frame = { x = xPos, y = iconY, w = ICON_SIZE, h = ICON_SIZE }
            }
        end

        -- Mark mode overlay
        if markModeState.active and markModeState.appIndex == i then
            elements[#elements + 1] = {
                type = "rectangle",
                fillColor = { red = 1, green = 1, blue = 1, alpha = 0.95 },
                roundedRectRadii = { xRadius = 8, yRadius = 8 },
                frame = { x = xPos, y = iconY, w = ICON_SIZE, h = ICON_SIZE }
            }

            local keyText = markModeState.key and string.upper(markModeState.key) or "?"
            local textColor = markModeState.key and { red = 0, green = 0.8, blue = 0, alpha = 1 } or { red = 0, green = 0, blue = 0, alpha = 1 }

            elements[#elements + 1] = {
                type = "text",
                text = "Key=" .. keyText,
                textFont = "Helvetica-Bold",
                textSize = 24,
                textColor = textColor,
                textAlignment = "center",
                frame = { x = xPos, y = iconY + ICON_SIZE/2 - 16, w = ICON_SIZE, h = 32 }
            }
        end

        -- Notification badge
        if windowInfo.notificationCount and windowInfo.notificationCount > 0 then
            local badgeSize = 49
            local badgeX = xPos + ICON_SIZE - badgeSize * 0.9
            local badgeY = iconY - badgeSize * 0.1

            elements[#elements + 1] = {
                type = "circle",
                fillColor = { red = 1, green = 0.2, blue = 0.2, alpha = 1 },
                strokeColor = { red = 1, green = 0.2, blue = 0.2, alpha = 1 },
                strokeWidth = 0,
                center = { x = badgeX + badgeSize/2, y = badgeY + badgeSize/2 },
                radius = badgeSize/2
            }

            local badgeText = windowInfo.notificationCount > 99 and "99+" or tostring(windowInfo.notificationCount)
            elements[#elements + 1] = {
                type = "text",
                text = badgeText,
                textFont = "Helvetica-Bold",
                textSize = 25,
                textColor = { red = 1, green = 1, blue = 1, alpha = 1 },
                textAlignment = "center",
                frame = { x = badgeX, y = badgeY + badgeSize/2 - 13.5, w = badgeSize, h = 27 }
            }
        end

        -- Quick-select number and marked letter
        if i <= 9 then
            -- Find if this window is marked
            local markedLetter = nil
            local windowID = windowInfo.window:id()
            for letter, markedWindowID in pairs(markedApps) do
                if markedWindowID == windowID then
                    markedLetter = letter
                    break
                end
            end

            -- Show number
            local numberText = tostring(i)
            if markedLetter then
                numberText = numberText .. " "
            end

            elements[#elements + 1] = {
                type = "text",
                text = numberText,
                textFont = "Helvetica-Bold",
                textSize = 16,
                textColor = { red = 1, green = 1, blue = 1, alpha = 1 },
                textAlignment = markedLetter and "right" or "center",
                frame = { x = xPos, y = iconY + ICON_SIZE - 2, w = markedLetter and ICON_SIZE/2 - 2 or ICON_SIZE, h = NUMBER_HEIGHT }
            }

            -- Show marked letter
            if markedLetter then
                elements[#elements + 1] = {
                    type = "text",
                    text = string.upper(markedLetter),
                    textFont = "Helvetica-Bold",
                    textSize = 16,
                    textColor = { red = 0, green = 0.8, blue = 0, alpha = 1 },
                    textAlignment = "left",
                    frame = { x = xPos + ICON_SIZE/2 + 2, y = iconY + ICON_SIZE - 2, w = ICON_SIZE/2 - 2, h = NUMBER_HEIGHT }
                }
            end
        end
    end

    -- Keyline separator
    local instructionsY = overlayHeight - INSTRUCTIONS_HEIGHT - INSTRUCTIONS_BOTTOM_PADDING
    elements[#elements + 1] = {
        type = "rectangle",
        fillColor = { red = ACCENT_COLOR.red, green = ACCENT_COLOR.green, blue = ACCENT_COLOR.blue, alpha = 0.5 },
        strokeColor = { red = ACCENT_COLOR.red, green = ACCENT_COLOR.green, blue = ACCENT_COLOR.blue, alpha = 0.5 },
        strokeWidth = 1,
        frame = { x = 20, y = instructionsY - KEYLINE_SPACING, w = overlayWidth - 40, h = 1 }
    }

    -- Instructions
    elements[#elements + 1] = {
        type = "text",
        text = "Command+H for help",
        textFont = "Helvetica",
        textSize = 16,
        textColor = { red = 0.9, green = 0.9, blue = 0.9, alpha = 1 },
        textAlignment = "center",
        frame = { x = 0, y = instructionsY, w = overlayWidth, h = INSTRUCTIONS_HEIGHT }
    }

    return elements, overlayWidth, overlayHeight
end

function M.getHoveredIconIndex(mouseX, mouseY, overlayFrame, itemCount)
    if not overlayFrame then return nil end

    if mouseX < overlayFrame.x or mouseX > overlayFrame.x + overlayFrame.w or
       mouseY < overlayFrame.y or mouseY > overlayFrame.y + overlayFrame.h then
        return nil
    end

    local startX = overlayFrame.x + HORIZONTAL_PADDING
    local iconY = overlayFrame.y + TITLE_TOP_PADDING + TITLE_HEIGHT + ICON_TOP_MARGIN

    for i = 1, itemCount do
        local iconX = startX + (i - 1) * (ICON_SIZE + ICON_PADDING)

        if mouseX >= iconX and mouseX <= iconX + ICON_SIZE and
           mouseY >= iconY and mouseY <= iconY + ICON_SIZE then
            return i
        end
    end

    return nil
end

return M
