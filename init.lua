-- Hammerspoon Configuration
-- Main entry point that loads modular functionality

-- Enable IPC for command line control
hs.ipc.cliInstall()

-- Load modules
local appSwitcher = require('modules.app-switcher.index')
local fourFingerTap = require('modules.four-finger-tap')
local swipeDown3 = require('modules.swipe-down-3')
local clipboards = require('modules.multiple-clipboards')

-- Initialize modules
appSwitcher.setup()
fourFingerTap.setup(appSwitcher)
swipeDown3.setup()
clipboards.bindHotkey()

-- Check accessibility permissions and alert if needed
if not hs.accessibilityState() then
    hs.alert.show("Hammerspoon needs accessibility permissions. Check System Preferences > Security & Privacy > Privacy > Accessibility")
end
