-- Swipe Down 3 Module for Hammerspoon
-- Detects 3-finger swipe down gesture and sends Command+W

local M = {}

M.gestureTap = nil
M.touchStartPositions = {}
M.touchCurrentPositions = {}
M.touchCount = 0
M.gestureInProgress = false
M.minSwipeDistance = 100 -- Minimum vertical distance in pixels for swipe
M.maxAngleDeviation = 10 -- Maximum angle deviation from straight down (degrees)
M.lastActionTime = 0
M.debounceDelay = 0.3 -- 300ms debounce

-- Setup function to initialize the three-finger swipe detection
function M.setup()
    if M.gestureTap then
        M.gestureTap:stop()
        M.gestureTap = nil
    end

    -- Create event tap for gesture detection
    M.gestureTap = hs.eventtap.new({hs.eventtap.event.types.gesture}, function(event)
        local touches = event:getTouches()
        local touchCount = touches and #touches or 0
        local currentTime = hs.timer.secondsSinceEpoch()
        local screenHeight = hs.screen.mainScreen():fullFrame().h
        local screenWidth = hs.screen.mainScreen():fullFrame().w

        -- Track 3-finger touches
        if touchCount == 3 then
            -- Store initial positions if this is a new gesture
            if not M.gestureInProgress then
                M.touchStartPositions = {}
                M.touchCurrentPositions = {}
                for i, touch in ipairs(touches) do
                    M.touchStartPositions[i] = {
                        x = touch.normalizedPosition.x,
                        y = touch.normalizedPosition.y
                    }
                    M.touchCurrentPositions[i] = {
                        x = touch.normalizedPosition.x,
                        y = touch.normalizedPosition.y
                    }
                end
                M.gestureInProgress = true
                M.touchCount = 3
            else
                -- Update current positions during gesture
                for i, touch in ipairs(touches) do
                    M.touchCurrentPositions[i] = {
                        x = touch.normalizedPosition.x,
                        y = touch.normalizedPosition.y
                    }
                end
            end
        elseif M.gestureInProgress and touchCount < 3 then
            -- Fingers lifted, analyze the swipe
            if currentTime - M.lastActionTime >= M.debounceDelay then
                local totalDeltaY = 0
                local totalDeltaX = 0
                local validSwipe = true

                for i = 1, 3 do
                    if M.touchStartPositions[i] and M.touchCurrentPositions[i] then
                        local deltaY = (M.touchCurrentPositions[i].y - M.touchStartPositions[i].y) * screenHeight
                        local deltaX = (M.touchCurrentPositions[i].x - M.touchStartPositions[i].x) * screenWidth
                        totalDeltaY = totalDeltaY + deltaY
                        totalDeltaX = totalDeltaX + deltaX
                    else
                        validSwipe = false
                        break
                    end
                end

                if validSwipe then
                    local avgDeltaY = totalDeltaY / 3
                    local avgDeltaX = totalDeltaX / 3

                    -- Calculate magnitude and angle
                    local magnitude = math.sqrt(avgDeltaX * avgDeltaX + avgDeltaY * avgDeltaY)
                    local angle = math.atan2(avgDeltaX, -avgDeltaY) * 180 / math.pi

                    -- Check if all criteria are met
                    if magnitude >= M.minSwipeDistance and avgDeltaY < 0 and math.abs(angle) <= M.maxAngleDeviation then
                        M.lastActionTime = currentTime

                        -- Send Command+W
                        hs.eventtap.keyStroke({"cmd"}, "w")
                        print("3-finger swipe down detected - sent Command+W")
                    end
                end
            end

            -- Reset tracking
            M.touchStartPositions = {}
            M.touchCurrentPositions = {}
            M.gestureInProgress = false
            M.touchCount = touchCount
        end

        return false
    end)

    M.gestureTap:start()
    print("Swipe Down 3 module loaded")
end

return M