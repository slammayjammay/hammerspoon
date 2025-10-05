-- Overlay Module
-- Manages the visual overlay and handles submit/cancel logic

local listView = require("modules.app-switcher.list-view")
local helpView = require("modules.app-switcher.help-view")

local M = {}

function M.new(onSubmit, onCancel)
    local self = {
        canvas = nil,
        mode = "list", -- "list" or "help"
        onSubmit = onSubmit,
        onCancel = onCancel
    }

    function self:show(items, currentIndex, title, markedApps, markModeState, flashRed)
        if self.canvas then
            self.canvas:delete()
        end

        local elements, width, height

        if self.mode == "help" then
            elements, width, height = helpView.render()
        else
            elements, width, height = listView.render(items, currentIndex, title or "App Switcher", markedApps, markModeState, flashRed)
        end

        local screen = hs.screen.mainScreen()
        local screenFrame = screen:frame()
        local overlayFrame = {
            x = screenFrame.x + (screenFrame.w - width) / 2,
            y = screenFrame.y + (screenFrame.h - height) / 2,
            w = width,
            h = height
        }

        self.canvas = hs.canvas.new(overlayFrame)
        self.canvas:level(hs.canvas.windowLevels.overlay)
        self.canvas:behavior(hs.canvas.windowBehaviors.canJoinAllSpaces)
        self.canvas:replaceElements(elements)
        self.canvas:show()
    end

    function self:update(items, currentIndex, title, markedApps, markModeState, flashRed)
        if not self.canvas then return end

        local elements, width, height
        if self.mode == "help" then
            elements, width, height = helpView.render()
        else
            elements, width, height = listView.render(items, currentIndex, title or "App Switcher", markedApps, markModeState, flashRed)
        end

        -- Recreate canvas if dimensions changed (e.g., switching to/from help)
        local currentFrame = self.canvas:frame()
        if currentFrame.w ~= width or currentFrame.h ~= height then
            self:show(items, currentIndex, title, markedApps, markModeState, flashRed)
        else
            self.canvas:replaceElements(elements)
            self.canvas:orderAbove()
        end
    end

    function self:hide()
        if self.canvas then
            self.canvas:delete()
            self.canvas = nil
        end
    end

    function self:getFrame()
        if self.canvas then
            return self.canvas:frame()
        end
        return nil
    end

    function self:toggleHelp()
        if self.mode == "help" then
            self.mode = "list"
        else
            self.mode = "help"
        end
    end

    function self:isHelpMode()
        return self.mode == "help"
    end

    function self:submit()
        if self.onSubmit then
            self.onSubmit()
        end
    end

    function self:cancel()
        if self.onCancel then
            self.onCancel()
        end
    end

    function self:getHoveredIconIndex(mouseX, mouseY, itemCount)
        if self.mode == "help" then
            return nil
        end
        return listView.getHoveredIconIndex(mouseX, mouseY, self:getFrame(), itemCount)
    end

    return self
end

return M