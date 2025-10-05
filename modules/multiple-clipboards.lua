local M = {}

-- Configuration
local ENTRIES_DIR = "/Users/scottmckenzie/Desktop/not-junk/multiple-clipboards/entries"
local OVERLAY_WIDTH = 600
local OVERLAY_HEIGHT = 600

-- State
local webview = nil
local entries = {}
local mouseEventTap = nil
local showingBackups = false
local savedSearchText = ""
local lastFocusedApp = nil

-- Utility: Load all entries from disk
local function loadEntries()
    entries = {}
    local handle = io.popen('ls -1 "' .. ENTRIES_DIR .. '" 2>/dev/null')
    if handle then
        for filename in handle:lines() do
            local filepath = ENTRIES_DIR .. "/" .. filename
            local file = io.open(filepath, "r")
            if file then
                local content = file:read("*all")
                file:close()
                table.insert(entries, {
                    id = filename,
                    content = content
                })
            end
        end
        handle:close()
    end
end

-- Utility: Load backup directories
local function loadBackups()
    entries = {}
    local parentDir = ENTRIES_DIR:match("(.*/)[^/]+/?$")
    local handle = io.popen('ls -1d "' .. parentDir .. 'entries-"* 2>/dev/null')
    if handle then
        for dirpath in handle:lines() do
            local dirname = dirpath:match("([^/]+)$")
            table.insert(entries, {
                id = dirname,
                content = ""
            })
        end
        handle:close()
    end
end

-- Utility: Escape HTML special characters
local function escapeHtml(text)
    return text:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"):gsub('"', "&quot;"):gsub("'", "&#39;")
end

-- Utility: Escape JavaScript strings
local function escapeJs(text)
    return text:gsub("\\", "\\\\")
               :gsub('"', '\\"')
               :gsub("\n", "\\n")
               :gsub("\r", "\\r")
               :gsub("\t", "\\t")
               :gsub("'", "\\'")
               :gsub("<", "\\x3C")
               :gsub(">", "\\x3E")
end

-- Generate HTML for the overlay
local function generateHTML(state, data)
    local html = [[
<!DOCTYPE html>
<html>
<head>
    <meta charset="utf-8">
    <style>
        :root {
            --accent-pink: #fd38d3;
            --header-purple: #80e7fc;
        }
        * { margin: 0; padding: 0; box-sizing: border-box; }
        body {
            font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Helvetica, Arial, sans-serif;
            background: rgba(26, 26, 26, 0.95);
            color: white;
            width: 100%;
            height: 100%;
            overflow: hidden;
            display: flex;
            flex-direction: column;
            padding: 20px;
        }
        input {
            width: 100%;
            padding: 10px;
            font-size: 16px;
            background: #333;
            border: none;
            border-radius: 5px;
            color: white;
            outline: none;
        }
        input:focus {
            background: #444;
        }
        input::placeholder {
            color: #888;
        }
        .search-container {
            margin-bottom: 20px;
            flex-shrink: 0;
        }
        .header {
            text-align: center;
            margin-bottom: 20px;
            flex-shrink: 0;
        }
        .header h1 {
            font-size: 24px;
            font-weight: 600;
            color: var(--header-purple);
        }
        .entries {
            height: 450px;
            overflow-y: auto;
            flex-shrink: 0;
        }
        .entry {
            height: 50px;
            padding: 8px 15px;
            border-radius: 5px;
            cursor: pointer;
            display: flex;
            align-items: center;
            box-sizing: border-box;
        }
        .entry:hover {
            background: rgba(255, 255, 255, 0.05);
        }
        .entry.selected {
            background: rgba(70, 100, 150, 0.5);
        }
        .trigger {
            color: var(--accent-pink);
            margin-right: 15px;
            min-width: 15px;
            font-size: 14px;
        }
        .entry-content {
            flex: 1;
        }
        .entry-id {
            font-size: 14px;
            font-weight: 500;
            margin-bottom: 3px;
            overflow: hidden;
            text-overflow: ellipsis;
            white-space: nowrap;
        }
        .entry-text {
            font-size: 12px;
            color: #aaa;
            overflow: hidden;
            text-overflow: ellipsis;
            white-space: nowrap;
        }
        .delete-indicator {
            color: #ff4444;
            font-size: 14px;
            font-weight: bold;
            margin-left: 10px;
        }
        .no-results {
            text-align: center;
            color: #888;
            padding: 40px 20px;
        }
        .form-row {
            margin-bottom: 15px;
        }
        .form-row label {
            display: block;
            margin-bottom: 5px;
            font-size: 14px;
        }
        .flash-container {
            display: flex;
            flex-direction: column;
            align-items: center;
            justify-content: center;
            height: 100%;
            text-align: center;
            padding: 40px;
        }
        .flash-icon {
            font-size: 80px;
            margin-bottom: 30px;
        }
        .flash-icon.success {
            color: #4ade80;
        }
        .flash-icon.error {
            color: #ff4444;
        }
        .flash-icon.info {
            color: var(--header-purple);
        }
        .flash-message {
            font-size: 16px;
            line-height: 1.6;
            color: #ccc;
            max-width: 500px;
        }
        .flash-hint {
            margin-top: 30px;
            font-size: 13px;
            color: #888;
        }
        .flash-path {
            margin-top: 20px;
            display: flex;
            align-items: center;
            gap: 10px;
        }
        .flash-path code {
            background: #333;
            padding: 8px 12px;
            border-radius: 4px;
            font-family: monospace;
            font-size: 13px;
            color: #4ade80;
            flex: 1;
            text-align: left;
            word-break: break-all;
        }
        .copy-button {
            background: var(--accent-pink);
            color: white;
            border: none;
            padding: 8px 16px;
            border-radius: 4px;
            cursor: pointer;
            font-size: 13px;
            font-weight: 500;
            white-space: nowrap;
        }
        .copy-button:hover {
            opacity: 0.8;
        }
        .copy-button:active {
            opacity: 0.6;
        }
    </style>
</head>
<body>
]]

    if state == "default" then
        -- Insert JSON data safely
        html = html .. [[
    <div class="header">
        <h1>Multiple Clipboards</h1>
    </div>
    <div class="search-container">
        <input type="text" id="searchInput" placeholder="(command+i for info)" autofocus>
    </div>
    <div class="entries" id="entriesList"></div>
    <script>
]]
        html = html .. "        const entries = " .. data .. ";\n"
        html = html .. "        const showingBackups = " .. (showingBackups and "true" or "false") .. ";\n"
        html = html .. "        const savedSearch = \"" .. escapeJs(savedSearchText) .. "\";\n"
        html = html .. [[
        let selectedIndex = 0;

        // Restore saved search text
        if (savedSearch) {
            document.getElementById('searchInput').value = savedSearch;
        }

        function getTriggerChar(index) {
            return (index + 1).toString(); // 1, 2, 3, ...
        }

        function escapeHtml(text) {
            const div = document.createElement('div');
            div.textContent = text;
            return div.innerHTML;
        }

        function fuzzyMatchScore(str, pattern) {
            if (!pattern) return { matches: true, score: 0 };

            pattern = pattern.toLowerCase();
            str = str.toLowerCase();

            // Check for exact substring match (highest priority)
            const exactIndex = str.indexOf(pattern);
            if (exactIndex !== -1) {
                // Boost score for matches at start of string
                const positionBonus = exactIndex === 0 ? 10000 : 5000;
                return { matches: true, score: positionBonus - exactIndex };
            }

            // Fuzzy match with scoring
            let patternIdx = 0;
            let strIdx = 0;
            let score = 0;
            let consecutiveMatches = 0;
            let lastMatchIdx = -1;

            while (strIdx < str.length && patternIdx < pattern.length) {
                if (str[strIdx] === pattern[patternIdx]) {
                    // Bonus for consecutive matches
                    if (strIdx === lastMatchIdx + 1) {
                        consecutiveMatches++;
                        score += 100 * consecutiveMatches; // Exponential bonus for consecutive
                    } else {
                        consecutiveMatches = 1;
                        score += 10;
                    }

                    // Bonus for early matches
                    score += (str.length - strIdx);

                    // Penalty for gaps
                    if (lastMatchIdx !== -1) {
                        const gap = strIdx - lastMatchIdx - 1;
                        score -= gap * 5;
                    }

                    lastMatchIdx = strIdx;
                    patternIdx++;
                }
                strIdx++;
            }

            if (patternIdx === pattern.length) {
                return { matches: true, score: score };
            }

            return { matches: false, score: 0 };
        }

        function getFilteredEntries() {
            const searchText = document.getElementById('searchInput').value;
            if (!searchText) return entries;

            // Calculate scores for both id and content
            const scored = entries.map(e => {
                const idMatch = fuzzyMatchScore(e.id, searchText);
                const contentMatch = fuzzyMatchScore(e.content, searchText);

                // Use the better of the two scores
                const bestScore = Math.max(idMatch.score, contentMatch.score);
                const matches = idMatch.matches || contentMatch.matches;

                return {
                    entry: e,
                    score: bestScore,
                    matches: matches
                };
            }).filter(item => item.matches);

            // Sort by score descending (higher score = better match)
            scored.sort((a, b) => b.score - a.score);

            return scored.map(item => item.entry);
        }

        function renderEntries() {
            const filtered = getFilteredEntries();
            const container = document.getElementById('entriesList');

            if (filtered.length === 0) {
                container.innerHTML = '<div class="no-results">No results</div>';
                return;
            }

            container.innerHTML = filtered.map((entry, i) => {
                const selectedClass = i === selectedIndex ? 'selected' : '';

                if (showingBackups) {
                    // Show only directory name for backups
                    return `
                        <div class="entry ${selectedClass}" data-index="${i}" data-entry-id="${escapeHtml(entry.id)}">
                            <span class="trigger" data-trigger-index="${i}"></span>
                            <div class="entry-content">
                                <div class="entry-id">${escapeHtml(entry.id)}</div>
                            </div>
                            <span class="delete-indicator">x</span>
                        </div>
                    `;
                } else {
                    // Show id and content for entries
                    const truncated = entry.content.substring(0, 40) + (entry.content.length > 40 ? '...' : '');
                    return `
                        <div class="entry ${selectedClass}" data-index="${i}" data-entry-id="${escapeHtml(entry.id)}">
                            <span class="trigger" data-trigger-index="${i}"></span>
                            <div class="entry-content">
                                <div class="entry-id">${escapeHtml(entry.id)}</div>
                                <div class="entry-text">${escapeHtml(truncated)}</div>
                            </div>
                            <span class="delete-indicator">x</span>
                        </div>
                    `;
                }
            }).join('');

            updateVisibleTriggers();

            // Scroll to selected within the entries container
            const selectedEl = container.querySelector('.entry.selected');
            if (selectedEl) {
                const containerRect = container.getBoundingClientRect();
                const selectedRect = selectedEl.getBoundingClientRect();

                // Check if selected element is outside viewport
                if (selectedRect.top < containerRect.top) {
                    // Scroll up to show element
                    container.scrollTop -= (containerRect.top - selectedRect.top);
                } else if (selectedRect.bottom > containerRect.bottom) {
                    // Scroll down to show element
                    container.scrollTop += (selectedRect.bottom - containerRect.bottom);
                }
            }
        }

        function updateVisibleTriggers() {
            const container = document.getElementById('entriesList');
            const entries = container.querySelectorAll('.entry');
            const containerRect = container.getBoundingClientRect();
            let visibleIndex = 0;

            entries.forEach((entry) => {
                const rect = entry.getBoundingClientRect();
                const trigger = entry.querySelector('.trigger');
                const index = parseInt(entry.dataset.index);

                // Check if entry is visible in viewport
                const isVisible = rect.top >= containerRect.top && rect.bottom <= containerRect.bottom;

                if (isVisible && visibleIndex < 9) {
                    trigger.textContent = getTriggerChar(visibleIndex);
                    trigger.dataset.visibleIndex = visibleIndex;
                    visibleIndex++;
                } else {
                    trigger.textContent = '';
                    delete trigger.dataset.visibleIndex;
                }
            });
        }

        function selectEntry(index) {
            const filtered = getFilteredEntries();
            if (index >= 0 && index < filtered.length) {
                if (showingBackups) {
                    // In backup mode, selecting deletes the backup directory
                    window.webkit.messageHandlers.clipboardManager.postMessage({
                        action: "deleteBackup",
                        id: filtered[index].id
                    });
                } else {
                    // In normal mode, selecting copies content to clipboard
                    window.webkit.messageHandlers.clipboardManager.postMessage({
                        action: "selectEntry",
                        content: filtered[index].content
                    });
                }
            }
        }

        document.getElementById('searchInput').addEventListener('input', () => {
            selectedIndex = 0;
            renderEntries();
        });

        // Prevent Command+X from cutting text in search input
        document.getElementById('searchInput').addEventListener('keydown', (e) => {
            if (e.metaKey && e.key.toLowerCase() === 'x') {
                e.preventDefault();
            }
        });

        document.addEventListener('keydown', (e) => {
            if (e.key === 'Escape') {
                // Check if focused element is an input with non-empty value
                const activeElement = document.activeElement;
                if (activeElement && activeElement.tagName === 'INPUT' && activeElement.value.trim() !== '') {
                    // Clear the input
                    activeElement.value = '';
                    selectedIndex = 0;
                    renderEntries();
                    e.preventDefault();
                    return;
                }

                // If input is empty or no input focused, close overlay
                window.webkit.messageHandlers.clipboardManager.postMessage({
                    action: "closeOverlay"
                });
                e.preventDefault();
            } else if (e.key === 'ArrowDown' || (e.metaKey && e.key.toLowerCase() === 'j')) {
                const filtered = getFilteredEntries();
                if (selectedIndex < filtered.length - 1) {
                    selectedIndex++;
                    renderEntries();
                }
                e.preventDefault();
            } else if (e.key === 'ArrowUp' || (e.metaKey && e.key.toLowerCase() === 'k')) {
                if (selectedIndex > 0) {
                    selectedIndex--;
                    renderEntries();
                }
                e.preventDefault();
            } else if (e.key === 'Enter') {
                selectEntry(selectedIndex);
                e.preventDefault();
            } else if (e.metaKey && !e.shiftKey && e.key.toLowerCase() === 'c') {
                window.webkit.messageHandlers.clipboardManager.postMessage({
                    action: "switchToCreate"
                });
                e.preventDefault();
            } else if (e.metaKey && e.key.toLowerCase() === 'i') {
                window.webkit.messageHandlers.clipboardManager.postMessage({
                    action: "switchToInfo"
                });
                e.preventDefault();
            } else if (e.metaKey && e.key >= '1' && e.key <= '9') {
                const container = document.getElementById('entriesList');
                const entries = container.querySelectorAll('.entry');

                // Find entry with matching visible trigger character
                for (let entry of entries) {
                    const trigger = entry.querySelector('.trigger');
                    if (trigger.dataset.visibleIndex !== undefined) {
                        const triggerChar = getTriggerChar(parseInt(trigger.dataset.visibleIndex));
                        if (triggerChar === e.key) {
                            const index = parseInt(entry.dataset.index);
                            selectEntry(index);
                            break;
                        }
                    }
                }
                e.preventDefault();
            } else if (e.metaKey && e.key.toLowerCase() === 'x') {
                // Delete selected entry or backup
                e.preventDefault();
                const filtered = getFilteredEntries();
                if (filtered.length > 0 && selectedIndex < filtered.length) {
                    const itemToDelete = filtered[selectedIndex];
                    const searchText = document.getElementById('searchInput').value;
                    if (showingBackups) {
                        window.webkit.messageHandlers.clipboardManager.postMessage({
                            action: "deleteBackup",
                            id: itemToDelete.id,
                            searchText: searchText
                        });
                    } else {
                        window.webkit.messageHandlers.clipboardManager.postMessage({
                            action: "deleteEntry",
                            id: itemToDelete.id,
                            searchText: searchText
                        });
                    }
                }
            } else if (e.metaKey && e.key.toLowerCase() === 'b') {
                // Backup all entries (without shift) or toggle backup view (with shift)
                if (e.shiftKey) {
                    window.webkit.messageHandlers.clipboardManager.postMessage({
                        action: "toggleBackupView"
                    });
                } else {
                    window.webkit.messageHandlers.clipboardManager.postMessage({
                        action: "backupEntries"
                    });
                }
                e.preventDefault();
            }
        });

        // Update triggers on scroll
        document.getElementById('entriesList').addEventListener('scroll', () => {
            updateVisibleTriggers();
        });

        // Click handler for entries
        document.getElementById('entriesList').addEventListener('click', (e) => {
            const entry = e.target.closest('.entry');
            if (entry) {
                const index = parseInt(entry.dataset.index);
                selectEntry(index);
            }
        });

        renderEntries();

        // Ensure search input is focused
        setTimeout(() => {
            document.getElementById('searchInput').focus();
        }, 0);
    </script>
]]
    elseif state == "create" then
        html = html .. [[
    <div class="header">
        <h1>Create entry</h1>
    </div>
    <div class="form-row">
        <input type="text" id="idInput" placeholder="ID" autofocus>
    </div>
    <div class="form-row">
        <input type="text" id="contentInput" placeholder="Content">
    </div>
    <script>
        document.addEventListener('keydown', (e) => {
            if (e.key === 'Escape') {
                // Check if focused element is an input with non-empty value
                const activeElement = document.activeElement;
                if (activeElement && activeElement.tagName === 'INPUT' && activeElement.value.trim() !== '') {
                    // Clear the input instead of canceling
                    activeElement.value = '';
                    e.preventDefault();
                    return;
                }

                // If input is empty or no input focused, cancel create
                window.webkit.messageHandlers.clipboardManager.postMessage({
                    action: "cancelCreate"
                });
                e.preventDefault();
            } else if (e.key === 'Enter') {
                const id = document.getElementById('idInput').value;
                const content = document.getElementById('contentInput').value;
                window.webkit.messageHandlers.clipboardManager.postMessage({
                    action: "createEntry",
                    id: id,
                    content: content
                });
                e.preventDefault();
            } else if (e.metaKey && e.key.toLowerCase() === 'i') {
                window.webkit.messageHandlers.clipboardManager.postMessage({
                    action: "switchToInfo"
                });
                e.preventDefault();
            }
        });

        // Tab navigation
        document.getElementById('idInput').addEventListener('keydown', (e) => {
            if (e.key === 'Tab') {
                e.preventDefault();
                document.getElementById('contentInput').focus();
            }
        });

        document.getElementById('contentInput').addEventListener('keydown', (e) => {
            if (e.key === 'Tab') {
                e.preventDefault();
                document.getElementById('idInput').focus();
            }
        });

        // Ensure ID input is focused
        setTimeout(() => {
            document.getElementById('idInput').focus();
        }, 0);
    </script>
]]
    elseif state == "info" then
        html = html .. [[
    <div style="text-align: center; margin-bottom: 30px;">
        <h1 style="font-size: 24px; font-weight: 600; color: var(--header-purple);">Info</h1>
    </div>
    <div style="font-size: 14px; line-height: 1.8;">
        <h2 style="font-size: 16px; font-weight: 600; margin-bottom: 15px; color: #aaa;">Available Actions</h2>
        <div style="margin-bottom: 12px;">
            <strong style="color: var(--accent-pink);">Control+Command+Z</strong> - Toggle clipboard manager overlay
        </div>
        <div style="margin-bottom: 12px;">
            <strong style="color: var(--accent-pink);">Up/Down</strong> or <strong style="color: var(--accent-pink);">Command+K/J</strong> - Navigate between entries
        </div>
        <div style="margin-bottom: 12px;">
            <strong style="color: var(--accent-pink);">Command+1-9</strong> - Quick select visible entry by number
        </div>
        <div style="margin-bottom: 12px;">
            <strong style="color: var(--accent-pink);">Enter</strong> - Select highlighted entry
        </div>
        <div style="margin-bottom: 12px;">
            <strong style="color: var(--accent-pink);">Command+C</strong> - Create new entry
        </div>
        <div style="margin-bottom: 12px;">
            <strong style="color: var(--accent-pink);">Command+X</strong> - Delete selected entry
        </div>
        <div style="margin-bottom: 12px;">
            <strong style="color: var(--accent-pink);">Command+B</strong> - Backup all entries
        </div>
        <div style="margin-bottom: 12px;">
            <strong style="color: var(--accent-pink);">Command+Shift+B</strong> - Toggle backup directory view
        </div>
        <div style="margin-bottom: 12px;">
            <strong style="color: var(--accent-pink);">Command+I</strong> - Show/hide this info screen
        </div>
        <div style="margin-bottom: 12px;">
            <strong style="color: var(--accent-pink);">Escape</strong> - Clear search / Cancel / Close
        </div>
        <div style="margin-bottom: 12px;">
            <strong style="color: var(--accent-pink);">Tab</strong> - Switch between form fields (in create mode)
        </div>
        <div style="margin-top: 30px; color: #888; font-size: 13px;">
            <strong style="color: var(--accent-pink);">Escape</strong> or <strong style="color: var(--accent-pink);">Command+I</strong> to return
        </div>
    </div>
    <script>
        document.addEventListener('keydown', (e) => {
            if (e.key === 'Escape' || (e.metaKey && e.key.toLowerCase() === 'i')) {
                window.webkit.messageHandlers.clipboardManager.postMessage({
                    action: "returnToDefault"
                });
                e.preventDefault();
            } else if (e.metaKey && !e.shiftKey && e.key.toLowerCase() === 'c') {
                window.webkit.messageHandlers.clipboardManager.postMessage({
                    action: "switchToCreate"
                });
                e.preventDefault();
            }
        });
    </script>
]]
    elseif state == "flash" then
        -- data should be a table with icon, message, and nextState
        local messageText = data.message
        local pathText = ""

        -- Extract path from message if it contains one
        local pathStart = messageText:find(": /")
        if pathStart then
            pathText = messageText:sub(pathStart + 2) -- +2 to skip ": "
            messageText = messageText:sub(1, pathStart - 1)
        end

        html = html .. [[
    <div class="flash-container">
        <div class="flash-icon ]] .. data.iconClass .. [[">]] .. data.icon .. [[</div>
        <div class="flash-message">]] .. escapeHtml(messageText) .. [[</div>]]

        if pathText ~= "" then
            html = html .. [[
        <div class="flash-path">
            <code id="flashPath">]] .. escapeHtml(pathText) .. [[</code>
            <button class="copy-button" onclick="copyPath()">Copy</button>
        </div>]]
        end

        html = html .. [[
        <div class="flash-hint"><strong style="color: var(--accent-pink);">Enter</strong> or <strong style="color: var(--accent-pink);">Escape</strong> to continue</div>
    </div>
    <script>
        function copyPath() {
            const path = document.getElementById('flashPath').textContent;
            window.webkit.messageHandlers.clipboardManager.postMessage({
                action: "copyToClipboard",
                text: path
            });
        }

        document.addEventListener('keydown', (e) => {
            if (e.key === 'Enter' || e.key === 'Escape') {
                window.webkit.messageHandlers.clipboardManager.postMessage({
                    action: "flashNext",
                    nextState: "]] .. data.nextState .. [["
                });
                e.preventDefault();
            }
        });
    </script>
]]
    end

    html = html .. [[
</body>
</html>
]]

    return html
end

-- Generate JSON for entries
local function entriesToJson()
    local parts = {}
    for _, entry in ipairs(entries) do
        local json = string.format('{"id":"%s","content":"%s"}',
            escapeJs(entry.id),
            escapeJs(entry.content))
        table.insert(parts, json)
    end
    return "[" .. table.concat(parts, ",") .. "]"
end

-- Show default state
local function showDefaultState()
    if showingBackups then
        loadBackups()
    else
        loadEntries()
    end
    local json = entriesToJson()
    local html = generateHTML("default", json)
    webview:html(html)
end

-- Show create state
local function showCreateState()
    local html = generateHTML("create", "{}")
    webview:html(html)
end

-- Show info state
local function showInfoState()
    local html = generateHTML("info", "{}")
    webview:html(html)
end

-- Show flash state
local function showFlashState(iconType, message, nextState)
    local icons = {
        success = "✓",
        error = "✗",
        info = "ℹ"
    }

    local data = {
        icon = icons[iconType] or icons.info,
        iconClass = iconType,
        message = message,
        nextState = nextState
    }

    local html = generateHTML("flash", data)
    webview:html(html)
end

-- Show the overlay
function M.showOverlay()
    -- Save the currently focused app
    lastFocusedApp = hs.application.frontmostApplication()

    local screen = hs.screen.mainScreen()
    local screenFrame = screen:frame()
    local x = (screenFrame.w - OVERLAY_WIDTH) / 2
    local y = (screenFrame.h - OVERLAY_HEIGHT) / 2

    -- Reset to showing entries when opening overlay
    showingBackups = false
    savedSearchText = ""

    if not webview then
        -- Set up user content controller with message handlers
        local userContent = hs.webview.usercontent.new("clipboardManager")

        userContent:setCallback(function(message)
            if message.body.action == "selectEntry" then
                hs.pasteboard.setContents(message.body.content)
                savedSearchText = ""
                M.hideOverlay()
            elseif message.body.action == "closeOverlay" then
                savedSearchText = ""
                M.hideOverlay()
            elseif message.body.action == "switchToCreate" then
                showCreateState()
            elseif message.body.action == "cancelCreate" then
                savedSearchText = ""
                showDefaultState()
            elseif message.body.action == "createEntry" then
                -- Validate inputs
                if not message.body.id or message.body.id:match("^%s*$") or
                   not message.body.content or message.body.content:match("^%s*$") then
                    showFlashState("error", "Both ID and Content are required", "create")
                    return
                end

                local filepath = ENTRIES_DIR .. "/" .. message.body.id
                local file = io.open(filepath, "w")
                if file then
                    file:write(message.body.content)
                    file:close()
                    showFlashState("success", "Entry created: " .. filepath, "default")
                else
                    showFlashState("error", "Failed to create entry", "create")
                end
            elseif message.body.action == "switchToInfo" then
                showInfoState()
            elseif message.body.action == "returnToDefault" then
                savedSearchText = ""
                showDefaultState()
            elseif message.body.action == "deleteEntry" then
                -- Delete the entry file
                local filepath = ENTRIES_DIR .. "/" .. message.body.id
                os.remove(filepath)
                -- Save search text and reload
                savedSearchText = message.body.searchText or ""
                showDefaultState()
            elseif message.body.action == "deleteBackup" then
                -- Delete the backup directory and its contents
                -- Safety checks to prevent accidental deletion
                local parentDir = ENTRIES_DIR:match("(.*/)[^/]+/?$")
                local backupDir = parentDir .. message.body.id

                -- Validate:
                -- 1. Backup dir name matches expected pattern
                -- 2. Full path is within the expected parent directory
                -- 3. Not trying to delete the main entries directory
                if message.body.id:match("^entries%-[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]%-[0-9][0-9][0-9][0-9][0-9][0-9]$") and
                   backupDir:sub(1, #parentDir) == parentDir and
                   backupDir ~= ENTRIES_DIR then
                    os.execute('rm -rf "' .. backupDir .. '"')
                    savedSearchText = message.body.searchText or ""
                    showDefaultState()
                else
                    showFlashState("error", "Invalid backup directory name", "default")
                end
            elseif message.body.action == "backupEntries" then
                -- Create backup with timestamp
                local timestamp = os.date("%Y%m%d-%H%M%S")
                local parentDir = ENTRIES_DIR:match("(.*/)[^/]+/?$")
                local backupDir = parentDir .. "entries-" .. timestamp
                os.execute('mkdir -p "' .. backupDir .. '"')
                os.execute('cp "' .. ENTRIES_DIR .. '"/* "' .. backupDir .. '/" 2>/dev/null')
                showFlashState("success", "Backup created: " .. backupDir, "default")
            elseif message.body.action == "flashNext" then
                -- Transition from flash to next state
                if message.body.nextState == "default" then
                    savedSearchText = ""
                    showDefaultState()
                elseif message.body.nextState == "create" then
                    showCreateState()
                elseif message.body.nextState == "info" then
                    showInfoState()
                end
            elseif message.body.action == "copyToClipboard" then
                hs.pasteboard.setContents(message.body.text)
            elseif message.body.action == "toggleBackupView" then
                showingBackups = not showingBackups
                savedSearchText = ""
                showDefaultState()
            end
        end)

        local rect = { x = x, y = y, w = OVERLAY_WIDTH, h = OVERLAY_HEIGHT }
        webview = hs.webview.new(rect, {}, userContent)
            :windowStyle({"utility", "HUD", "closable"})
            :allowTextEntry(true)
            :level(hs.drawing.windowLevels.floating)
            :behavior(hs.drawing.windowBehaviors.canJoinAllSpaces)
            :closeOnEscape(false)
    end

    showDefaultState()
    webview:show()

    -- Set up mouse event tap to detect clicks outside overlay
    if not mouseEventTap then
        mouseEventTap = hs.eventtap.new({hs.eventtap.event.types.leftMouseDown}, function(event)
            if webview and webview:hswindow() then
                local clickPoint = hs.mouse.absolutePosition()
                local windowFrame = webview:hswindow():frame()

                -- Check if click is outside the webview window
                if clickPoint.x < windowFrame.x or clickPoint.x > windowFrame.x + windowFrame.w or
                   clickPoint.y < windowFrame.y or clickPoint.y > windowFrame.y + windowFrame.h then
                    M.hideOverlay()
                    return true -- Consume the click
                end
            end
            return false
        end)
    end
    mouseEventTap:start()

    -- Force window focus
    hs.timer.doAfter(0.05, function()
        if webview and webview:hswindow() then
            webview:hswindow():focus()
        end
    end)
end

-- Hide the overlay
function M.hideOverlay()
    if webview then
        webview:hide()
    end
    if mouseEventTap then
        mouseEventTap:stop()
    end

    -- Restore focus to the last used app
    if lastFocusedApp and lastFocusedApp:isRunning() then
        lastFocusedApp:activate()
    end
end

-- Toggle the overlay
function M.toggle()
    if webview and webview:isVisible() then
        M.hideOverlay()
    else
        M.showOverlay()
    end
end

-- Bind hotkey
function M.bindHotkey()
    hs.hotkey.bind({"ctrl", "cmd"}, "z", function()
        M.toggle()
    end)
end

return M
