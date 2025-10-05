-- Window Manager Module
-- Handles fetching and organizing windows/apps

local M = {}

-- Get dock badge for an application
local function getDockBadge(app)
    local appName = app:name()
    if not appName then return nil end

    local output, status = hs.execute(string.format('/usr/bin/lsappinfo info -only StatusLabel -app "%s" 2>/dev/null', appName))

    if status and output then
        local badge = output:match('"label"%s*=%s*"([^"]+)"')
        if badge then return badge end
    end

    return nil
end

-- Get all visible windows in the current space (ordered by most recently used)
function M.getVisibleWindowsInCurrentSpace(disabledApps, appOrder)
    local visibleWindows = {}
    local currentSpaceId = hs.spaces.focusedSpace()
    local seenApps = {}
    local orderedWindows = hs.window.orderedWindows()

    for _, window in ipairs(orderedWindows) do
        if window:isVisible() and not window:isMinimized() then
            local app = window:application()
            if app then
                local appName = app:name()
                if not seenApps[appName] then
                    local windowSpaces = hs.spaces.windowSpaces(window)
                    if windowSpaces then
                        for _, spaceId in ipairs(windowSpaces) do
                            if spaceId == currentSpaceId then
                                seenApps[appName] = true

                                -- Get notification count from dock badge
                                local badgeText = getDockBadge(app)
                                local notificationCount = 0
                                if badgeText then
                                    local num = tonumber(badgeText)
                                    if num then
                                        notificationCount = num
                                    elseif badgeText ~= "" then
                                        notificationCount = 1
                                    end
                                end

                                -- Check if app is disabled
                                local bundleID = app:bundleID() or appName
                                local isDisabled = disabledApps[bundleID] or false

                                -- Get custom order index if available
                                local orderIndex = 9999
                                if appOrder then
                                    for i, id in ipairs(appOrder) do
                                        if id == bundleID then
                                            orderIndex = i
                                            break
                                        end
                                    end
                                end

                                table.insert(visibleWindows, {
                                    window = window,
                                    app = app,
                                    title = appName,
                                    notificationCount = notificationCount,
                                    isDisabled = isDisabled,
                                    orderIndex = orderIndex
                                })
                                break
                            end
                        end
                    end
                end
            end
        end
    end

    -- Sort: enabled apps first (in custom order), then disabled apps (in custom order)
    table.sort(visibleWindows, function(a, b)
        if a.isDisabled ~= b.isDisabled then
            return not a.isDisabled
        end
        return a.orderIndex < b.orderIndex
    end)

    return visibleWindows
end

-- Get all windows for a specific app in the current space
function M.getWindowsForApp(app)
    local appWindows = {}
    local currentSpaceId = hs.spaces.focusedSpace()
    local appName = app:name()
    local orderedWindows = hs.window.orderedWindows()

    for _, window in ipairs(orderedWindows) do
        if window:isVisible() and not window:isMinimized() then
            local windowApp = window:application()
            if windowApp and windowApp:name() == appName then
                local windowSpaces = hs.spaces.windowSpaces(window)
                if windowSpaces then
                    for _, spaceId in ipairs(windowSpaces) do
                        if spaceId == currentSpaceId then
                            table.insert(appWindows, {
                                window = window,
                                app = app,
                                title = window:title() or appName,
                                notificationCount = 0
                            })
                            break
                        end
                    end
                end
            end
        end
    end

    return appWindows
end

return M