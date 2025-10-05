-- Four-Finger Tap Gesture Module for Hammerspoon
-- Opens the app switcher when four fingers tap the trackpad

local M = {}

M.gestureTap = nil
M.keyTap = nil
M.mouseTap = nil
M.appSwitcher = nil
M.fourFingerDownTime = nil
M.maxTapDuration = 0.5 -- Maximum duration for a tap (500ms)
M.lastActionTime = 0
M.debounceDelay = 0.3 -- 300ms debounce

-- Helper function to check if click is inside overlay
local function isClickInsideOverlay(mouseX, mouseY, overlayFrame)
    return mouseX >= overlayFrame.x and
           mouseX <= overlayFrame.x + overlayFrame.w and
           mouseY >= overlayFrame.y and
           mouseY <= overlayFrame.y + overlayFrame.h
end

-- Setup function to initialize the four-finger tap gesture
function M.setup(appSwitcher)
    M.appSwitcher = appSwitcher

    if M.gestureTap then
        M.gestureTap:stop()
        M.gestureTap = nil
    end

    if M.keyTap then
        M.keyTap:stop()
        M.keyTap = nil
    end

    if M.mouseTap then
        M.mouseTap:stop()
        M.mouseTap = nil
    end

    -- Create event tap for gesture detection
    M.gestureTap = hs.eventtap.new({hs.eventtap.event.types.gesture}, function(event)
        local touches = event:getTouches()
        local touchCount = touches and #touches or 0
        local currentTime = hs.timer.secondsSinceEpoch()

        -- Four fingers touched down
        if touchCount == 4 and not M.fourFingerDownTime then
            M.fourFingerDownTime = currentTime
        end

        -- Four fingers released (went from 4 to less than 4)
        if touchCount < 4 and M.fourFingerDownTime then
            local holdDuration = currentTime - M.fourFingerDownTime
            M.fourFingerDownTime = nil

            -- Check if this was a tap (short duration) not a hold
            if holdDuration <= M.maxTapDuration then
                -- Check debounce
                if currentTime - M.lastActionTime < M.debounceDelay then
                    return false
                end
                M.lastActionTime = currentTime

                -- Toggle the app switcher
                if appSwitcher.isActive() then
                    appSwitcher.focusSelected()
                else
                    appSwitcher.start(true)  -- Pass true to indicate external control
                end
                return true
            end
        end

        return false
    end)

    -- Create event tap for Escape key to close without focusing
    M.keyTap = hs.eventtap.new({hs.eventtap.event.types.keyDown}, function(event)
        local keyCode = event:getKeyCode()

        -- Escape key (53) closes the switcher without focusing
        if keyCode == 53 and appSwitcher.isActive() then
            appSwitcher.close()
            return true -- Consume the event
        end

        return false
    end)

    -- Create event tap for mouse clicks outside overlay to close
    M.mouseTap = hs.eventtap.new({hs.eventtap.event.types.leftMouseDown}, function(event)
        if not appSwitcher.isActive() then
            return false -- Don't interfere if switcher isn't active
        end

        local mouseLocation = hs.mouse.absolutePosition()
        local overlayFrame = appSwitcher.getOverlayFrame()

        -- Check if click is outside the overlay
        if overlayFrame and not isClickInsideOverlay(mouseLocation.x, mouseLocation.y, overlayFrame) then
            appSwitcher.close()
            return true -- Consume the event to prevent the click from doing anything else
        end

        return false -- Let app-switcher handle clicks inside the overlay
    end)

    M.gestureTap:start()
    M.keyTap:start()
    M.mouseTap:start()
end

return M