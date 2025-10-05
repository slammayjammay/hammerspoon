-- Marking System Module
-- Handles window marking and quick switching

local M = {}

local function getLetterFromKeyCode(keyCode)
    local keyMap = {
        [0] = "a", [11] = "b", [8] = "c", [2] = "d", [14] = "e", [3] = "f",
        [5] = "g", [4] = "h", [34] = "i", [38] = "j", [40] = "k", [37] = "l",
        [46] = "m", [45] = "n", [31] = "o", [35] = "p", [12] = "q", [15] = "r",
        [1] = "s", [17] = "t", [32] = "u", [9] = "v", [13] = "w", [7] = "x",
        [16] = "y", [6] = "z"
    }
    return keyMap[keyCode]
end

function M.new(state, updateOverlayCallback)
    local instance = {
        state = state,
        updateOverlay = updateOverlayCallback
    }

    function instance.exitMarkMode()
        instance.state.markMode = false
        instance.state.markModeKey = nil
        instance.state.markModeWindowIndex = nil
        if instance.state.markTimer then
            instance.state.markTimer:stop()
            instance.state.markTimer = nil
        end
        if instance.state.isActive then
            instance.updateOverlay()
        end
    end

    function instance.enterMarkMode()
        -- Check if current window is already marked, if so just unmark it
        local focusedWindow = hs.window.focusedWindow()
        if focusedWindow then
            local windowID = focusedWindow:id()

            -- Find if this window is already marked with any letter
            for letter, markedWindowID in pairs(instance.state.markedWindows) do
                if markedWindowID == windowID then
                    -- Unmark it
                    instance.state.markedWindows[letter] = nil
                    if instance.state.isActive then
                        instance.updateOverlay()
                    end
                    return
                end
            end

            -- Not marked, enter mark mode
            instance.state.markMode = true
            instance.state.markModeKey = nil

            -- Find which window index corresponds to the focused window
            if instance.state.isActive then
                local itemList = instance.state.switcherMode == "apps" and instance.state.windows or instance.state.appWindows
                for i, windowInfo in ipairs(itemList) do
                    if windowInfo.window:id() == windowID then
                        instance.state.markModeWindowIndex = i
                        break
                    end
                end
                instance.updateOverlay()
            end

            -- Auto-exit mark mode after 3 seconds
            if instance.state.markTimer then
                instance.state.markTimer:stop()
            end
            instance.state.markTimer = hs.timer.doAfter(3, function()
                if instance.state.markMode then
                    instance.exitMarkMode()
                end
            end)
        end
    end

    function instance.markCurrentWindow(letter)
        local focusedWindow = hs.window.focusedWindow()
        if not focusedWindow then
            instance.exitMarkMode()
            return
        end

        local windowID = focusedWindow:id()

        -- Check if this letter is already marked
        if instance.state.markedWindows[letter] then
            if instance.state.markedWindows[letter] == windowID then
                -- Unmark this window
                instance.state.markedWindows[letter] = nil
            else
                -- Replace with new window
                instance.state.markedWindows[letter] = windowID
            end
        else
            -- Mark new window
            instance.state.markedWindows[letter] = windowID
        end

        -- Show the key in green for 0.8 seconds
        instance.state.markModeKey = letter
        if instance.state.isActive then
            instance.updateOverlay()
        end

        hs.timer.doAfter(0.8, function()
            instance.exitMarkMode()
        end)
    end

    function instance.switchToMarkedWindow(letter)
        local windowID = instance.state.markedWindows[letter]
        if not windowID then
            return
        end

        -- Find the window by ID across all apps
        local allApps = hs.application.runningApplications()
        for _, app in ipairs(allApps) do
            local windows = app:allWindows()
            for _, window in ipairs(windows) do
                if window:id() == windowID then
                    -- Check if the app is already frontmost
                    if app:isFrontmost() then
                        -- Hide the app if it's already in foreground
                        app:hide()
                    else
                        -- Activate the app and window if it's not in foreground
                        app:activate(true)

                        hs.timer.doAfter(0.1, function()
                            window:focus()
                        end)
                    end
                    return
                end
            end
        end
    end

    function instance.handleMarkModeKeyPress(keyCode)
        local letter = getLetterFromKeyCode(keyCode)
        if letter then
            instance.markCurrentWindow(letter)
            return true
        else
            instance.exitMarkMode()
            return true
        end
    end

    function instance.handleMarkToggle(keyCode, flags)
        local commandPressed = flags.cmd or flags.lcmd or flags.rcmd
        if commandPressed and keyCode == 46 then -- M key
            instance.enterMarkMode()
            return true
        end
        return false
    end

    function instance.handleQuickSwitch(keyCode, flags)
        local shiftPressed = flags.shift or flags.lshift or flags.rshift
        local commandPressed = flags.cmd or flags.lcmd or flags.rcmd

        -- Check for Command+Shift+Tab to enter quick-open mode
        if commandPressed and shiftPressed and keyCode == 48 then -- Tab key
            instance.state.tabHeldForQuickOpen = true
            return true
        end

        -- If Tab is held for quick-open, listen for letter keys
        if instance.state.tabHeldForQuickOpen then
            local letter = getLetterFromKeyCode(keyCode)
            if letter then
                -- Don't exit quick-open mode, just switch to the window
                instance.switchToMarkedWindow(letter)
                return true
            end
        end

        return false
    end

    return instance
end

return M