-- App Switcher Module
-- Space-Aware App Switcher for Hammerspoon

local windowManager = require("modules.app-switcher.window-manager")
local Overlay = require("modules.app-switcher.overlay")
local MarkingSystem = require("modules.app-switcher.marking-system")

local M = {}

local state = {
    currentIndex = 1,
    windows = {},
    appWindows = {},
    isActive = false,
    commandHeld = false,
    checkTimer = nil,
    externalControl = false,
    switcherMode = "apps", -- "apps" or "windows"
    selectedAppForWindows = nil,
    initialWindow = nil,
    shouldCancel = false,
    disabledApps = {},
    overlay = nil,
    keyTap = nil,
    appOrder = {}, -- Track our own MRU order
    appWatcher = nil,
    markedWindows = {}, -- Map of letter (a-z) -> window ID
    markMode = false, -- Whether we're waiting for letter input
    markTimer = nil, -- Timer to exit mark mode
    markModeKey = nil, -- Current key being entered in mark mode
    markModeWindowIndex = nil, -- Which window index is being marked
    tabHeldForQuickOpen = false, -- Whether Tab is held after Command+Shift+Tab for quick-open
    flashRed = false -- Whether to flash red border for protected apps
}

local markingSystem = nil

local function getBundleID(app)
    return app:bundleID() or app:name()
end

local function updateAppOrder(bundleID)
    -- Remove bundleID from current position if it exists
    for i, id in ipairs(state.appOrder) do
        if id == bundleID then
            table.remove(state.appOrder, i)
            break
        end
    end
    -- Add to front (most recent)
    table.insert(state.appOrder, 1, bundleID)
end

local function handleAppActivation(appName, eventType, app)
    -- Only update on activation events
    if eventType == hs.application.watcher.activated then
        -- Don't interfere while switcher is active (to preserve preview behavior)
        if not state.isActive then
            local bundleID = getBundleID(app)
            updateAppOrder(bundleID)
        end
    end
end

local function getAppOrderIndex(bundleID)
    for i, id in ipairs(state.appOrder) do
        if id == bundleID then
            return i
        end
    end
    return 9999 -- Not in order list, put at end
end

local function previewSelectedWindow()
    local itemList = state.switcherMode == "apps" and state.windows or state.appWindows
    if itemList[state.currentIndex] then
        local windowInfo = itemList[state.currentIndex]
        windowInfo.window:raise()
        windowInfo.window:application():activate()
    end
end

local function focusSelectedWindow()
    local itemList = state.switcherMode == "apps" and state.windows or state.appWindows
    if itemList[state.currentIndex] then
        itemList[state.currentIndex].window:focus()
    end
end

local function selectNext()
    local itemList = state.switcherMode == "apps" and state.windows or state.appWindows
    if #itemList > 0 then
        local startIndex = state.currentIndex
        repeat
            state.currentIndex = state.currentIndex + 1
            if state.currentIndex > #itemList then
                state.currentIndex = 1
            end
            if state.switcherMode == "windows" or not itemList[state.currentIndex].isDisabled then
                break
            end
            if state.currentIndex == startIndex then
                break
            end
        until false
        updateOverlay()
        previewSelectedWindow()
    end
end

local function selectPrevious()
    local itemList = state.switcherMode == "apps" and state.windows or state.appWindows
    if #itemList > 0 then
        local startIndex = state.currentIndex
        repeat
            state.currentIndex = state.currentIndex - 1
            if state.currentIndex < 1 then
                state.currentIndex = #itemList
            end
            if state.switcherMode == "windows" or not itemList[state.currentIndex].isDisabled then
                break
            end
            if state.currentIndex == startIndex then
                break
            end
        until false
        updateOverlay()
        previewSelectedWindow()
    end
end

local function toggleDisabledApp()
    if state.windows[state.currentIndex] then
        local windowInfo = state.windows[state.currentIndex]
        local app = windowInfo.app
        local bundleID = app:bundleID() or app:name()

        if state.disabledApps[bundleID] then
            state.disabledApps[bundleID] = nil
        else
            state.disabledApps[bundleID] = true
        end

        state.windows = windowManager.getVisibleWindowsInCurrentSpace(state.disabledApps, state.appOrder)

        for i, winInfo in ipairs(state.windows) do
            local winBundleID = winInfo.app:bundleID() or winInfo.app:name()
            if winBundleID == bundleID then
                state.currentIndex = i
                break
            end
        end

        updateOverlay()
    end
end

local function forceQuitSelectedApp()
    if state.windows[state.currentIndex] then
        local windowInfo = state.windows[state.currentIndex]
        local app = windowInfo.app
        local appName = app:name()
        local bundleID = app:bundleID()

        -- Don't allow force quitting system apps
        local protectedApps = {
            "com.apple.finder",
            "com.apple.dock",
            "com.apple.systemuiserver",
            "com.apple.WindowManager"
        }

        for _, protected in ipairs(protectedApps) do
            if bundleID == protected then
                -- Flash red to indicate cannot force quit
                state.flashRed = true
                updateOverlay()
                hs.timer.doAfter(0.3, function()
                    state.flashRed = false
                    updateOverlay()
                end)
                return
            end
        end

        app:kill9()
        table.remove(state.windows, state.currentIndex)

        if state.currentIndex > #state.windows then
            state.currentIndex = #state.windows
        end

        if #state.windows == 0 then
            stop()
            hs.alert.show("Force quit " .. appName .. " (no apps remaining)")
            return
        end

        updateOverlay()
    end
end

local function closeSelectedWindow()
    local itemList = state.switcherMode == "apps" and state.windows or state.appWindows
    if itemList[state.currentIndex] then
        local windowInfo = itemList[state.currentIndex]
        local window = windowInfo.window

        -- Close the window
        if window:close() then
            -- Remove from list
            table.remove(itemList, state.currentIndex)

            -- Adjust index if needed
            if state.currentIndex > #itemList then
                state.currentIndex = #itemList
            end

            -- If no windows left, exit
            if #itemList == 0 then
                cleanup()
                return
            end

            -- Update the overlay
            updateOverlay()
            previewSelectedWindow()
        end
    end
end

local function toggleMode()
    if state.switcherMode == "apps" then
        if state.windows[state.currentIndex] then
            local selectedApp = state.windows[state.currentIndex].app
            state.selectedAppForWindows = selectedApp
            state.appWindows = windowManager.getWindowsForApp(selectedApp)

            if #state.appWindows > 0 then
                state.switcherMode = "windows"
                state.currentIndex = #state.appWindows >= 2 and 2 or 1
                updateOverlay()
                previewSelectedWindow()
            else
                hs.alert.show("No windows for this app")
            end
        end
    else
        local appToFind = state.selectedAppForWindows
        state.switcherMode = "apps"
        state.selectedAppForWindows = nil
        state.appWindows = {}

        if appToFind then
            for i, windowInfo in ipairs(state.windows) do
                if windowInfo.app:name() == appToFind:name() then
                    state.currentIndex = i
                    break
                end
            end
        end
        updateOverlay()
        previewSelectedWindow()
    end
end

function updateOverlay()
    if not state.overlay then return end

    local itemList = state.switcherMode == "apps" and state.windows or state.appWindows
    local title = "App Switcher"
    if state.switcherMode == "windows" and state.selectedAppForWindows then
        title = "Windows: " .. state.selectedAppForWindows:name()
    end

    local markModeState = {
        active = state.markMode,
        key = state.markModeKey,
        appIndex = state.markModeWindowIndex
    }

    state.overlay:update(itemList, state.currentIndex, title, state.markedWindows, markModeState, state.flashRed)
end

local function submit()
    if not state.isActive then return end
    if not state.overlay:isHelpMode() then
        local itemList = state.switcherMode == "apps" and state.windows or state.appWindows
        if itemList[state.currentIndex] then
            -- Update our internal app order when user selects an app
            local bundleID = getBundleID(itemList[state.currentIndex].app)
            updateAppOrder(bundleID)
        end
        focusSelectedWindow()
    end
    cleanup()
end

local function cancel()
    if not state.isActive then return end
    cleanup(true) -- Pass true to indicate this is a cancel operation
end

function cleanup(isCancel)
    if state.overlay then
        state.overlay:hide()
        state.overlay = nil
    end

    -- Save reference to initial window before clearing state
    local windowToRestore = state.initialWindow

    -- Restore focus to initial window AFTER overlay is hidden, only on cancel
    if isCancel and windowToRestore then
        hs.timer.doAfter(0.05, function()
            local windowStillExists = false
            for _, win in ipairs(hs.window.allWindows()) do
                if win:id() == windowToRestore:id() then
                    windowStillExists = true
                    break
                end
            end

            if windowStillExists then
                windowToRestore:raise()
                windowToRestore:application():activate()
                windowToRestore:focus()
            end
        end)
    end

    state.isActive = false
    state.commandHeld = false
    state.externalControl = false
    state.switcherMode = "apps"
    state.selectedAppForWindows = nil
    state.appWindows = {}
    state.initialWindow = nil
    state.shouldCancel = false

    if state.checkTimer then
        state.checkTimer:stop()
        state.checkTimer = nil
    end

    if state.keyTap and not state.keyTap:isEnabled() then
        startEventTap()
    end
end

local function startCommandKeyCheck()
    if state.checkTimer then
        state.checkTimer:stop()
    end

    state.checkTimer = hs.timer.doEvery(0.1, function()
        if state.isActive then
            local flags = hs.eventtap.checkKeyboardModifiers()
            local commandCurrentlyPressed = flags.cmd or flags.lcmd or flags.rcmd

            if not commandCurrentlyPressed then
                if state.shouldCancel then
                    cancel()
                else
                    submit()
                end
            end
        else
            if state.checkTimer then
                state.checkTimer:stop()
                state.checkTimer = nil
            end
        end

        if state.keyTap and not state.keyTap:isEnabled() then
            startEventTap()
        end
    end)
end

local function handleMouseClick(event)
    if state.isActive and not state.overlay:isHelpMode() then
        local mouseLocation = hs.mouse.absolutePosition()
        local itemList = state.switcherMode == "apps" and state.windows or state.appWindows
        local clickedIndex = state.overlay:getHoveredIconIndex(mouseLocation.x, mouseLocation.y, #itemList)

        if clickedIndex then
            state.currentIndex = clickedIndex
            submit()
            return true
        else
            state.shouldCancel = true
            return true
        end
    end
    return false
end

local function handleMouseMovement()
    if state.isActive and not state.overlay:isHelpMode() then
        local mouseLocation = hs.mouse.absolutePosition()
        local itemList = state.switcherMode == "apps" and state.windows or state.appWindows
        local hoveredIndex = state.overlay:getHoveredIconIndex(mouseLocation.x, mouseLocation.y, #itemList)

        if hoveredIndex and hoveredIndex ~= state.currentIndex then
            state.currentIndex = hoveredIndex
            updateOverlay()
            previewSelectedWindow()
        end
    end
    return false
end

local function handleNumberKeys(keyCode)
    -- Number keys 1-9 (Mac keycodes are non-sequential)
    local keyMap = {
        [18] = 1, [19] = 2, [20] = 3, [21] = 4, [23] = 5,
        [22] = 6, [26] = 7, [28] = 8, [25] = 9
    }

    local numKey = keyMap[keyCode]
    if numKey then
        local itemList = state.switcherMode == "apps" and state.windows or state.appWindows
        if numKey <= #itemList then
            state.currentIndex = numKey
            updateOverlay()
            previewSelectedWindow()
            return true
        end
    end
    return false
end

local function handleTabKey(keyCode, flags)
    if keyCode == 48 then
        if state.switcherMode == "apps" then
            local shiftPressed = flags.shift or flags.lshift or flags.rshift
            if not shiftPressed then
                selectNext()
            end
        else
            toggleMode()
        end
        return true
    end
    return false
end

local function handleBacktickKey(keyCode, flags)
    if keyCode == 50 then
        if state.switcherMode == "windows" then
            local shiftPressed = flags.shift or flags.lshift or flags.rshift
            if not shiftPressed then
                selectNext()
            end
        else
            toggleMode()
        end
        return true
    end
    return false
end

local function handleForceQuit(keyCode)
    if keyCode == 12 then
        if state.switcherMode == "apps" then
            forceQuitSelectedApp()
        end
        return true
    end
    return false
end

local function handleToggleDisable(keyCode)
    if keyCode == 2 then
        if state.switcherMode == "apps" then
            toggleDisabledApp()
        end
        return true
    end
    return false
end

local function handleCloseWindow(keyCode)
    if keyCode == 13 then -- W key
        closeSelectedWindow()
        return true
    end
    return false
end

local function handleKeyEvent(event)
    local flags = event:getFlags()
    local keyCode = event:getKeyCode()
    local eventType = event:getType()
    local commandCurrentlyPressed = flags.cmd or flags.lcmd or flags.rcmd

    -- Handle mouse clicks
    if eventType == hs.eventtap.event.types.leftMouseDown then
        return handleMouseClick(event)
    end

    -- Handle mouse movement
    if eventType == hs.eventtap.event.types.mouseMoved then
        return handleMouseMovement()
    end

    -- Handle key releases
    if eventType == hs.eventtap.event.types.keyUp then
        -- Tab key released - exit quick-open mode
        if keyCode == 48 and state.tabHeldForQuickOpen then
            state.tabHeldForQuickOpen = false
            return true
        end
        return false
    end

    -- Handle key presses
    if eventType == hs.eventtap.event.types.keyDown then
        -- Check for Command+Shift+Tab+letter quick-open FIRST (before Command+Tab)
        if markingSystem.handleQuickSwitch(keyCode, flags) then
            return true
        end

        -- Check Command + Tab SECOND
        if keyCode == 48 and commandCurrentlyPressed then
            local optionPressed = flags.alt or flags.lalt or flags.ralt
            local shiftPressed = flags.shift or flags.lshift or flags.rshift

            -- If switcher is not active and shift/option are NOT pressed, start it
            if not state.isActive and not optionPressed and not shiftPressed then
                M.start()
                return true
            end

            -- If shift or option is pressed and switcher is not active, intercept but don't start
            if not state.isActive and (shiftPressed or optionPressed) then
                return true  -- Block the event so macOS doesn't handle it
            end
        end

        -- Handle mark mode letter input
        if state.markMode then
            return markingSystem.handleMarkModeKeyPress(keyCode)
        end

        if state.isActive then
            -- Command+M to enter mark mode (only when overlay is open)
            if markingSystem.handleMarkToggle(keyCode, flags) then
                return true
            end
            -- Escape key
            if keyCode == 53 then
                state.shouldCancel = true
                return true
            end

            -- H key - toggle help
            if keyCode == 4 then
                state.overlay:toggleHelp()
                updateOverlay()
                return true
            end

            if state.overlay:isHelpMode() then
                return true
            end

            -- Number keys 1-9
            if handleNumberKeys(keyCode) then
                return true
            end

            -- Tab key
            if handleTabKey(keyCode, flags) then
                return true
            end

            -- Backtick key
            if handleBacktickKey(keyCode, flags) then
                return true
            end

            -- Q key - force quit
            if handleForceQuit(keyCode) then
                return true
            end

            -- D key - toggle disable
            if handleToggleDisable(keyCode) then
                return true
            end

            -- W key - close window
            if handleCloseWindow(keyCode) then
                return true
            end

            return true
        end
    end

    -- Handle Shift key
    if eventType == hs.eventtap.event.types.flagsChanged then
        if state.isActive and commandCurrentlyPressed and not state.overlay:isHelpMode() then
            local shiftPressed = flags.shift or flags.lshift or flags.rshift
            if shiftPressed then
                if keyCode == 56 or keyCode == 60 then
                    selectPrevious()
                    return true
                end
            end
        end
    end

    return false
end

function startEventTap()
    if state.keyTap then
        state.keyTap:stop()
        state.keyTap = nil
    end

    state.keyTap = hs.eventtap.new({
        hs.eventtap.event.types.keyDown,
        hs.eventtap.event.types.keyUp,
        hs.eventtap.event.types.flagsChanged,
        hs.eventtap.event.types.mouseMoved,
        hs.eventtap.event.types.leftMouseDown
    }, handleKeyEvent)

    if state.keyTap then
        state.keyTap:start()
    end
end

function M.start(external)
    if state.isActive then return end

    -- Capture initial window FIRST before any other operations
    state.initialWindow = hs.window.focusedWindow()

    state.windows = windowManager.getVisibleWindowsInCurrentSpace(state.disabledApps, state.appOrder)

    if #state.windows == 0 then
        hs.alert.show("No applications in current space")
        state.initialWindow = nil
        return
    end

    -- Initialize appOrder if empty (first time use)
    if #state.appOrder == 0 then
        for _, winInfo in ipairs(state.windows) do
            local bundleID = getBundleID(winInfo.app)
            table.insert(state.appOrder, bundleID)
        end
    end

    state.currentIndex = #state.windows >= 2 and 2 or 1

    if state.windows[state.currentIndex] and state.windows[state.currentIndex].isDisabled then
        for i = 1, #state.windows do
            if not state.windows[i].isDisabled then
                state.currentIndex = i
                break
            end
        end
    end

    state.isActive = true
    state.commandHeld = not external
    state.externalControl = external or false
    state.switcherMode = "apps"
    state.selectedAppForWindows = nil
    state.appWindows = {}
    state.shouldCancel = false

    local markModeState = {
        active = state.markMode,
        key = state.markModeKey,
        appIndex = state.markModeWindowIndex
    }

    state.overlay = Overlay.new(submit, cancel)
    state.overlay:show(state.windows, state.currentIndex, "App Switcher", state.markedWindows, markModeState, state.flashRed)

    -- Preview AFTER capturing initial window
    previewSelectedWindow()

    if not state.externalControl then
        startCommandKeyCheck()
    end
end

function M.setup()
    -- Initialize marking system
    markingSystem = MarkingSystem.new(state, updateOverlay)

    startEventTap()

    -- Create and start application watcher to track MRU order
    state.appWatcher = hs.application.watcher.new(handleAppActivation)
    state.appWatcher:start()

    hs.hotkey.bind({"cmd", "alt", "ctrl"}, "r", function()
        if state.checkTimer then
            state.checkTimer:stop()
            state.checkTimer = nil
        end
        if state.keyTap then
            state.keyTap:stop()
            state.keyTap = nil
        end
        hs.reload()
    end)
end

function M.isActive()
    return state.isActive
end

function M.close()
    cancel()
end

function M.selectNext()
    if state.isActive then
        selectNext()
    end
end

function M.selectPrevious()
    if state.isActive then
        selectPrevious()
    end
end

function M.focusSelected()
    if state.isActive then
        submit()
    end
end

function M.getOverlayFrame()
    if state.overlay then
        return state.overlay:getFrame()
    end
    return nil
end

return M