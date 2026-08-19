-- ============================================
-- НАСТРОЙКИ С СОХРАНЕНИЕМ
-- ============================================
-- Создаем таблицу для сохранения
if not ChatHunterDB then
    ChatHunterDB = {}
end

-- Загружаем сохраненные настройки или используем значения по умолчанию
local PATTERN = ChatHunterDB.pattern or "FARM;FOC"
local EXCLUDE_PATTERN = ChatHunterDB.excludePattern or "WTS;WTB;BOOST"
local MAX_MESSAGES = ChatHunterDB.maxMessages or 100
local SOUND_INDEX = ChatHunterDB.soundIndex or 1

-- ============================================
-- НАСТРОЙКИ ДЛЯ ЗАЩИТЫ ОТ ДУБЛЕЙ
-- ============================================
local DEDUPLICATION_TIME = 30 -- Время в секундах, в течение которого сообщение считается дублем
local DEDUPLICATION_ENABLED = true -- Включить/отключить защиту от дублей

-- ============================================
-- ЗВУКИ (безопасные ID для WotLK 3.3.5)
-- ============================================
local SOUNDS = {
    {name = "Дзинь", sound = 856},
    {name = "Громкий", sound = 798},
    {name = "Снятие", sound = 857},
    {name = "Миникарта", sound = 821},
    {name = "Пригласить", sound = 880},
    {name = "Рейд!", sound = 8959},
    {name = "Ping", sound = 3175},
    {name = "Тишина", sound = 0}
}

local currentSoundIndex = SOUND_INDEX
local foundMessages = {}
local isAddonEnabled = true

-- ============================================
-- ФУНКЦИЯ СОХРАНЕНИЯ НАСТРОЕК
-- ============================================
function ChatHunter_SaveSettings()
    ChatHunterDB.pattern = PATTERN
    ChatHunterDB.excludePattern = EXCLUDE_PATTERN
    ChatHunterDB.maxMessages = MAX_MESSAGES
    ChatHunterDB.soundIndex = currentSoundIndex
end

-- ============================================
-- ФУНКЦИЯ ПРОВЕРКИ НА ДУБЛЬ
-- ============================================
local messageHistory = {} -- Хранит историю сообщений для проверки дублей

function ChatHunter_IsDuplicate(sender, message, channel)
    if not DEDUPLICATION_ENABLED then
        return false
    end

    if not sender or not message then
        return false
    end

    local currentTime = time()
    local key = string.lower(sender .. ":" .. message .. ":" .. channel)

    -- Проверяем, есть ли такое сообщение в истории
    if messageHistory[key] then
        local lastSeen = messageHistory[key]
        if currentTime - lastSeen <= DEDUPLICATION_TIME then
            return true -- Это дубль
        end
    end

    -- Обновляем историю
    messageHistory[key] = currentTime

    -- Очищаем старые записи (старше DEDUPLICATION_TIME * 2)
    local cleanupTime = currentTime - (DEDUPLICATION_TIME * 2)
    for k, v in pairs(messageHistory) do
        if v < cleanupTime then
            messageHistory[k] = nil
        end
    end

    return false
end

-- ============================================
-- БЕЗОПАСНАЯ ФУНКЦИЯ ДЛЯ ВОСПРОИЗВЕДЕНИЯ ЗВУКА
-- ============================================
function ChatHunter_PlayCurrentSound()
    local soundId = SOUNDS[currentSoundIndex].sound
    if soundId == 0 then return end
    pcall(function()
        PlaySound(soundId)
    end)
end

-- ============================================
-- БЕЗОПАСНАЯ ФУНКЦИЯ ДЛЯ ПРОВЕРКИ ПАТТЕРНА
-- ============================================
function ChatHunter_MatchesPattern(message, includePattern, excludePattern)
    if not message or type(message) ~= "string" then
        return false
    end

    if not includePattern or includePattern == "" then
        return false
    end

    local lowerMessage = string.lower(message)

    if excludePattern and excludePattern ~= "" then
        for word in string.gmatch(excludePattern, "[^;]+") do
            if word and word ~= "" then
                local lowerWord = string.lower(word)
                local found = false
                pcall(function()
                    found = string.find(lowerMessage, lowerWord, 1, true)
                end)
                if found then
                    return false
                end
            end
        end
    end

    for word in string.gmatch(includePattern, "[^;]+") do
        if word and word ~= "" then
            local lowerWord = string.lower(word)
            local found = false
            pcall(function()
                found = string.find(lowerMessage, lowerWord, 1, true)
            end)
            if found then
                return true
            end
        end
    end

    return false
end

-- ============================================
-- ФУНКЦИЯ ДЛЯ ПОКАЗА УВЕДОМЛЕНИЯ
-- ============================================
local notificationFrame = nil
local notificationQueue = {}
local isNotificationShowing = false
local notificationTimer = nil

function ChatHunter_ShowNotification(sender, message, channel)
    if not sender or not message then return end

    table.insert(notificationQueue, {sender = sender, message = message, channel = channel or "Чат"})
    if isNotificationShowing then
        return
    end
    ChatHunter_ShowNextNotification()
end

function ChatHunter_ShowNextNotification()
    if #notificationQueue == 0 then
        isNotificationShowing = false
        return
    end

    isNotificationShowing = true
    local data = table.remove(notificationQueue, 1)
    if not data then
        isNotificationShowing = false
        return
    end

    local sender = data.sender or "Неизвестный"
    local message = data.message or ""
    local channel = data.channel or "Чат"

    if notificationFrame then
        pcall(function()
            notificationFrame:Hide()
            notificationFrame:SetParent(nil)
            notificationFrame = nil
        end)
    end

    if notificationTimer then
        pcall(function()
            notificationTimer:SetScript("OnUpdate", nil)
            notificationTimer = nil
        end)
    end

    pcall(function()
        local displayMessage = message
        if string.len(message) > 40 then
            displayMessage = string.sub(message, 1, 37) .. "..."
        end

        notificationFrame = CreateFrame("Frame", nil, UIParent)
        if not notificationFrame then return end

        notificationFrame:SetSize(320, 60)
        notificationFrame:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -20, -100)
        notificationFrame:SetFrameStrata("TOOLTIP")
        notificationFrame:SetBackdrop({
            bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true,
            tileSize = 16,
            edgeSize = 16,
            insets = { left = 6, right = 6, top = 6, bottom = 6 }
        })
        notificationFrame:SetBackdropColor(0.0, 0.0, 0.08, 0.75)
        notificationFrame:SetBackdropBorderColor(0.2, 0.5, 0.9, 0.5)

        local bar = notificationFrame:CreateTexture(nil, "OVERLAY")
        if bar then
            bar:SetPoint("TOPLEFT", notificationFrame, "TOPLEFT", 2, -2)
            bar:SetPoint("BOTTOMLEFT", notificationFrame, "BOTTOMLEFT", 2, 2)
            bar:SetWidth(4)
            bar:SetTexture(0.2, 0.7, 1, 0.8)
        end

        local channelText = notificationFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        if channelText then
            channelText:SetPoint("TOPLEFT", 14, -5)
            channelText:SetText("[" .. tostring(channel) .. "]")
            channelText:SetTextColor(0.4, 0.8, 0.4)
        end

        local senderText = notificationFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        if senderText then
            senderText:SetPoint("TOPLEFT", channelText, "BOTTOMLEFT", 0, -1)
            senderText:SetText(tostring(sender) .. ":")
            senderText:SetTextColor(0.3, 0.9, 1)
        end

        local msgText = notificationFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        if msgText then
            msgText:SetPoint("TOPLEFT", senderText, "TOPRIGHT", 4, 0)
            msgText:SetPoint("RIGHT", -10, 0)
            msgText:SetText(displayMessage)
            msgText:SetTextColor(1, 1, 1)
            msgText:SetJustifyH("LEFT")
        end

        local closeBtn = CreateFrame("Button", nil, notificationFrame)
        if closeBtn then
            closeBtn:SetSize(16, 16)
            closeBtn:SetPoint("TOPRIGHT", -4, -4)
            closeBtn:SetText("X")
            closeBtn:SetNormalFontObject("GameFontNormalSmall")
            closeBtn:SetScript("OnClick", function()
                if notificationFrame then
                    pcall(function()
                        notificationFrame:Hide()
                        notificationFrame:SetParent(nil)
                        notificationFrame = nil
                    end)
                end
                isNotificationShowing = false
                ChatHunter_ShowNextNotification()
            end)
        end

        notificationFrame:SetScript("OnMouseDown", function()
            if mainFrame then
                pcall(function()
                    if mainFrame:IsShown() then
                        mainFrame:Hide()
                    else
                        mainFrame:Show()
                        UpdateDisplay()
                    end
                end)
            end
            if notificationFrame then
                pcall(function()
                    notificationFrame:Hide()
                    notificationFrame:SetParent(nil)
                    notificationFrame = nil
                end)
            end
            isNotificationShowing = false
            ChatHunter_ShowNextNotification()
        end)

        notificationFrame:Show()
        notificationFrame:SetAlpha(0)

        local fadeInFrame = CreateFrame("Frame")
        if fadeInFrame then
            fadeInFrame.elapsed = 0
            fadeInFrame:SetScript("OnUpdate", function(self, elapsed)
                self.elapsed = self.elapsed + elapsed
                if notificationFrame and self.elapsed < 0.1 then
                    pcall(function()
                        notificationFrame:SetAlpha(self.elapsed / 0.1)
                    end)
                else
                    if notificationFrame then
                        pcall(function()
                            notificationFrame:SetAlpha(1)
                        end)
                    end
                    self:SetScript("OnUpdate", nil)
                end
            end)
        end

        notificationTimer = CreateFrame("Frame")
        if notificationTimer then
            notificationTimer.elapsed = 0
            notificationTimer.showTime = 3.5
            notificationTimer.fadeTime = 0.5
            notificationTimer:SetScript("OnUpdate", function(self, elapsed)
                self.elapsed = self.elapsed + elapsed
                if not notificationFrame then
                    self:SetScript("OnUpdate", nil)
                    return
                end
                if self.elapsed < self.showTime then
                elseif self.elapsed < self.showTime + self.fadeTime then
                    local fadeProgress = (self.elapsed - self.showTime) / self.fadeTime
                    pcall(function()
                        notificationFrame:SetAlpha(1 - fadeProgress)
                    end)
                else
                    if notificationFrame then
                        pcall(function()
                            notificationFrame:Hide()
                            notificationFrame:SetParent(nil)
                            notificationFrame = nil
                        end)
                    end
                    self:SetScript("OnUpdate", nil)
                    isNotificationShowing = false
                    ChatHunter_ShowNextNotification()
                end
            end)
        end
    end)
end

function ChatHunter_NextSound()
    currentSoundIndex = currentSoundIndex + 1
    if currentSoundIndex > #SOUNDS then
        currentSoundIndex = 1
    end

    ChatHunter_SaveSettings()

    pcall(function()
        local soundBtn = ChatHunterFrameSoundButton
        if soundBtn then
            soundBtn:SetText("🔊 " .. SOUNDS[currentSoundIndex].name)
        end
    end)

    ChatHunter_PlayCurrentSound()
end

function ChatHunter_StartWhisper(sender)
    if sender and sender ~= "" then
        pcall(function()
            ChatFrame_OpenChat("/w " .. sender .. " ", ChatFrame1)
        end)
    end
end

function ChatHunter_OpenChatMenu(sender, message, channel)
    if not sender then return end

    pcall(function()
        local menu = CreateFrame("Frame", "ChatHunterContextMenu", UIParent, "UIDropDownMenuTemplate")
        if not menu then return end

        menu:SetPoint("CENTER", UIParent, "CENTER")

        local info = {}

        info = {}
        info.text = "/w " .. sender
        info.func = function()
            ChatHunter_StartWhisper(sender)
        end
        UIDropDownMenu_AddButton(info)

        if channel and (channel:find("Канал") or channel == "Общий" or channel == "Торговля" or channel == "LFG") then
            info = {}
            info.text = "Ответить в " .. channel
            info.func = function()
                local channelId = 1
                if channel == "Торговля" then channelId = 2
                elseif channel == "LFG" then channelId = 3
                elseif channel == "Канал 4" then channelId = 4
                elseif channel:find("Канал ") then
                    local num = string.match(channel, "Канал (%d+)")
                    if num then channelId = tonumber(num) end
                end
                pcall(function()
                    ChatFrame_OpenChat("/" .. channelId .. " ", ChatFrame1)
                end)
            end
            UIDropDownMenu_AddButton(info)
        end

        info = {}
        info.text = "Добавить в друзья"
        info.func = function()
            pcall(function()
                AddFriend(sender)
            end)
        end
        UIDropDownMenu_AddButton(info)

        info = {}
        info.text = "Пригласить в группу"
        info.func = function()
            pcall(function()
                InviteUnit(sender)
            end)
        end
        UIDropDownMenu_AddButton(info)

        info = {}
        info.text = "Игнорировать"
        info.func = function()
            pcall(function()
                AddIgnore(sender)
            end)
        end
        UIDropDownMenu_AddButton(info)

        info = {}
        info.text = "Копировать сообщение"
        info.func = function()
            if message then
                pcall(function()
                    local editBox = CreateFrame("EditBox", nil, UIParent)
                    if editBox then
                        editBox:Hide()
                        editBox:SetText(message)
                        editBox:HighlightText()
                        editBox:Copy()
                        editBox:SetParent(nil)
                    end
                end)
            end
        end
        UIDropDownMenu_AddButton(info)

        UIDropDownMenu_SetWidth(menu, 200)
        UIDropDownMenu_JustifyText(menu, "LEFT")
        ToggleDropDownMenu(1, nil, menu, "cursor", 0, 0)
    end)
end

-- ============================================
-- СОЗДАНИЕ ОКНА
-- ============================================
local mainFrame = nil
local scrollFrame = nil
local scrollChild = nil

local function CreateMainWindow()
    pcall(function()
        if mainFrame and mainFrame:IsShown() then
            return
        end

        local frame = CreateFrame("Frame", "ChatHunterFrame", UIParent)
        if not frame then return end

        frame:SetSize(650, 470)
        frame:SetPoint("CENTER")
        frame:SetBackdrop({
            bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
            edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
            tile = true,
            tileSize = 32,
            edgeSize = 32,
            insets = { left = 11, right = 12, top = 12, bottom = 11 }
        })
        frame:SetMovable(true)
        frame:EnableMouse(true)
        frame:RegisterForDrag("LeftButton")
        frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
        frame:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
        frame:Hide()

        local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        if title then
            title:SetPoint("TOP", 0, -10)
            title:SetText("ChatHunter")
            title:SetTextColor(1, 0.8, 0)
        end

        local closeBtn = CreateFrame("Button", nil, frame)
        if closeBtn then
            closeBtn:SetSize(24, 24)
            closeBtn:SetPoint("TOPRIGHT", -6, -6)
            closeBtn:SetText("X")
            closeBtn:SetNormalFontObject("GameFontNormal")
            closeBtn:SetScript("OnClick", function() frame:Hide() end)
        end

        local labelInclude = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        if labelInclude then
            labelInclude:SetPoint("TOPLEFT", 15, -35)
            labelInclude:SetText("Искать:")
            labelInclude:SetTextColor(0.5, 0.8, 0.5)
        end

        local labelExclude = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        if labelExclude then
            labelExclude:SetPoint("LEFT", labelInclude, "RIGHT", 185, 0)
            labelExclude:SetText("Игнор:")
            labelExclude:SetTextColor(0.8, 0.4, 0.4)
        end

        local input = CreateFrame("EditBox", "ChatHunterInput", frame)
        if input then
            input:SetSize(170, 25)
            input:SetPoint("TOPLEFT", 15, -55)
            input:SetText(PATTERN)
            input:SetFontObject("GameFontNormal")
            input:SetTextInsets(5, 0, 0, 0)
            input:SetBackdrop({
                bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
                edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                tile = true,
                tileSize = 16,
                edgeSize = 16,
                insets = { left = 3, right = 3, top = 3, bottom = 3 }
            })
            input:SetBackdropColor(0.1, 0.1, 0.1, 0.9)
            input:SetBackdropBorderColor(0.3, 0.3, 0.5, 1)
        end

        local excludeInput = CreateFrame("EditBox", "ChatHunterExcludeInput", frame)
        if excludeInput then
            excludeInput:SetSize(130, 25)
            excludeInput:SetPoint("LEFT", input, "RIGHT", 15, 0)
            excludeInput:SetText(EXCLUDE_PATTERN)
            excludeInput:SetFontObject("GameFontNormal")
            excludeInput:SetTextInsets(5, 0, 0, 0)
            excludeInput:SetBackdrop({
                bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
                edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                tile = true,
                tileSize = 16,
                edgeSize = 16,
                insets = { left = 3, right = 3, top = 3, bottom = 3 }
            })
            excludeInput:SetBackdropColor(0.1, 0.1, 0.1, 0.9)
            excludeInput:SetBackdropBorderColor(0.5, 0.3, 0.3, 1)
        end

        local applyBtn = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        if applyBtn then
            applyBtn:SetSize(100, 25)
            applyBtn:SetPoint("LEFT", excludeInput, "RIGHT", 10, 0)
            applyBtn:SetText("Применить")
            applyBtn:SetScript("OnClick", function()
                local text = input:GetText()
                local exText = excludeInput:GetText()
                if text and text ~= "" then
                    PATTERN = text
                    EXCLUDE_PATTERN = exText or ""
                    foundMessages = {}

                    ChatHunter_SaveSettings()

                    UpdateDisplay()
                    UpdateCounter()
                    print("|cff00ff00[ChatHunter]|r Искать: " .. PATTERN)
                    print("|cff00ff00[ChatHunter]|r Игнор: " .. EXCLUDE_PATTERN)
                    print("|cff00ff00[ChatHunter]|r Настройки сохранены!")
                end
            end)
        end

        local clearBtn = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        if clearBtn then
            clearBtn:SetSize(80, 25)
            clearBtn:SetPoint("LEFT", applyBtn, "RIGHT", 5, 0)
            clearBtn:SetText("Очистить")
            clearBtn:SetScript("OnClick", function()
                foundMessages = {}
                messageHistory = {} -- Очищаем историю дублей
                UpdateDisplay()
                UpdateCounter()
                print("|cff00ff00[ChatHunter]|r Очищено")
            end)
        end

        local soundBtn = CreateFrame("Button", "ChatHunterFrameSoundButton", frame, "UIPanelButtonTemplate")
        if soundBtn then
            soundBtn:SetSize(110, 25)
            soundBtn:SetPoint("LEFT", clearBtn, "RIGHT", 5, 0)
            soundBtn:SetText("🔊 " .. SOUNDS[currentSoundIndex].name)
            soundBtn:SetScript("OnClick", function()
                ChatHunter_NextSound()
                soundBtn:SetText("🔊 " .. SOUNDS[currentSoundIndex].name)
            end)
        end

        local resetBtn = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        if resetBtn then
            resetBtn:SetSize(80, 25)
            resetBtn:SetPoint("LEFT", soundBtn, "RIGHT", 5, 0)
            resetBtn:SetText("Сброс")
            resetBtn:SetScript("OnClick", function()
                PATTERN = "FARM;FOC"
                EXCLUDE_PATTERN = "WTS;WTB;BOOST"
                currentSoundIndex = 1
                foundMessages = {}
                messageHistory = {}

                ChatHunter_SaveSettings()

                if input then input:SetText(PATTERN) end
                if excludeInput then excludeInput:SetText(EXCLUDE_PATTERN) end
                if soundBtn then soundBtn:SetText("🔊 " .. SOUNDS[currentSoundIndex].name) end

                UpdateDisplay()
                UpdateCounter()
                print("|cff00ff00[ChatHunter]|r Настройки сброшены до стандартных")
            end)
        end

        -- Информация о защите от дублей
        local dedupInfo = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        if dedupInfo then
            dedupInfo:SetPoint("TOPLEFT", 15, -88)
            dedupInfo:SetText("Защита от дублей: " .. DEDUPLICATION_TIME .. " сек")
            dedupInfo:SetTextColor(0.7, 0.7, 0.3)
        end

        scrollFrame = CreateFrame("ScrollFrame", nil, frame)
        if scrollFrame then
            scrollFrame:SetSize(620, 310)
            scrollFrame:SetPoint("TOPLEFT", 15, -105)
            scrollFrame:SetPoint("BOTTOMRIGHT", -15, 15)
        end

        scrollChild = CreateFrame("Frame", nil, scrollFrame)
        if scrollChild then
            scrollChild:SetSize(600, 310)
            scrollFrame:SetScrollChild(scrollChild)
        end

        local counter = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        if counter then
            counter:SetPoint("BOTTOMRIGHT", -15, 5)
            counter:SetText("Сообщений: 0")
            counter:SetTextColor(0.5, 0.8, 0.5)
        end

        local status = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        if status then
            status:SetPoint("BOTTOMLEFT", 15, 5)
            status:SetText("ЛКМ - /w | ПКМ - меню")
            status:SetTextColor(0.5, 0.5, 0.5)
        end

        function UpdateCounter()
            if counter then
                counter:SetText("Сообщений: " .. #foundMessages)
            end
        end

        function UpdateDisplay()
            pcall(function()
                if not scrollFrame or not scrollChild then return end

                if scrollChild then
                    scrollChild:Hide()
                    scrollChild:SetParent(nil)
                    scrollChild = nil
                end

                scrollChild = CreateFrame("Frame", nil, scrollFrame)
                if not scrollChild then return end

                scrollChild:SetSize(600, 310)
                scrollFrame:SetScrollChild(scrollChild)

                if #foundMessages == 0 then
                    local emptyText = scrollChild:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                    if emptyText then
                        emptyText:SetPoint("TOP", scrollChild, "TOP", 0, -10)
                        emptyText:SetText("Нет найденных сообщений\n\nИскать: " .. PATTERN .. "\nИгнор: " .. EXCLUDE_PATTERN)
                        emptyText:SetJustifyH("CENTER")
                        emptyText:SetTextColor(0.8, 0.8, 0.8)
                    end
                    UpdateCounter()
                    return
                end

                local yOffset = -5
                local lineHeight = 24
                local startIndex = math.max(1, #foundMessages - 29)

                for i = startIndex, #foundMessages do
                    local data = foundMessages[i]
                    if data then
                        local line = CreateFrame("Button", nil, scrollChild)
                        if not line then break end

                        line:SetSize(590, lineHeight)
                        line:SetPoint("TOPLEFT", 5, yOffset)
                        line:SetBackdrop(nil)

                        line:SetScript("OnEnter", function(self)
                            self:SetBackdrop({
                                bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
                                edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                                tile = true,
                                tileSize = 16,
                                edgeSize = 16,
                                insets = { left = 3, right = 3, top = 3, bottom = 3 }
                            })
                            self:SetBackdropColor(0.2, 0.2, 0.4, 0.4)
                            self:SetBackdropBorderColor(0.3, 0.3, 0.8, 0.5)
                        end)

                        line:SetScript("OnLeave", function(self)
                            self:SetBackdrop(nil)
                        end)

                        line:SetScript("OnClick", function()
                            ChatHunter_StartWhisper(data.sender)
                        end)

                        line:SetScript("OnMouseDown", function(self, button)
                            if button == "RightButton" then
                                ChatHunter_OpenChatMenu(data.sender, data.message, data.channel)
                            end
                        end)

                        local timeText = line:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                        if timeText then
                            timeText:SetPoint("LEFT", 5, 0)
                            timeText:SetText("[" .. (data.time or "00:00:00") .. "]")
                            timeText:SetTextColor(0.5, 0.5, 0.5)
                        end

                        local senderText = line:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                        if senderText then
                            senderText:SetPoint("LEFT", timeText, "RIGHT", 5, 0)
                            senderText:SetText((data.sender or "Unknown") .. ":")
                            senderText:SetTextColor(0, 1, 1)
                        end

                        local msgText = line:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                        if msgText then
                            msgText:SetPoint("LEFT", senderText, "RIGHT", 5, 0)
                            msgText:SetPoint("RIGHT", -85, 0)
                            msgText:SetText(data.message or "")
                            msgText:SetTextColor(1, 1, 1)
                            msgText:SetJustifyH("LEFT")
                        end

                        local channelText = line:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                        if channelText then
                            channelText:SetPoint("RIGHT", -5, 0)
                            channelText:SetText("[" .. (data.channel or "?") .. "]")
                            channelText:SetTextColor(0.5, 0.8, 0.5)
                        end

                        yOffset = yOffset - lineHeight
                    end
                end

                scrollChild:SetHeight(math.abs(yOffset) + 10)
                UpdateCounter()
            end)
        end

        mainFrame = frame
    end)
end

CreateMainWindow()

-- ============================================
-- КНОПКА НА МИНИКАРТЕ
-- ============================================
local minimapPos = 220
local minimapRadius = 80

local function CreateMinimapButton()
    pcall(function()
        local button = CreateFrame("Button", "ChatHunterMinimapButton", Minimap)
        if not button then return end

        button:SetSize(31, 31)
        button:SetFrameStrata("MEDIUM")
        button:SetFrameLevel(8)
        button:RegisterForDrag("LeftButton")
        button:EnableMouse(true)

        local border = button:CreateTexture(nil, "OVERLAY")
        if border then
            border:SetSize(53, 53)
            border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
            border:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
        end

        local icon = button:CreateTexture(nil, "BACKGROUND")
        if icon then
            icon:SetSize(20, 20)
            icon:SetTexture("Interface\\Icons\\INV_Misc_Spyglass_03")
            icon:SetTexCoord(0.05, 0.95, 0.05, 0.95)
            icon:SetPoint("TOPLEFT", button, "TOPLEFT", 7, -5)
        end

        local function UpdatePosition()
            local rad = math.rad(minimapPos)
            local x = math.cos(rad) * minimapRadius
            local y = math.sin(rad) * minimapRadius
            button:ClearAllPoints()
            button:SetPoint("CENTER", Minimap, "CENTER", x, y)
        end

        UpdatePosition()

        button:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText("ChatHunter", 0.3, 0.8, 1)
            GameTooltip:AddLine("Нажмите для открытия окна", 0.7, 0.7, 0.7)
            GameTooltip:Show()
        end)

        button:SetScript("OnLeave", function()
            GameTooltip:Hide()
        end)

        button:SetScript("OnClick", function()
            if mainFrame then
                pcall(function()
                    if mainFrame:IsShown() then
                        mainFrame:Hide()
                    else
                        mainFrame:Show()
                        UpdateDisplay()
                    end
                end)
            end
        end)

        button:SetScript("OnDragStart", function(self)
            self:SetScript("OnUpdate", function()
                local mx, my = Minimap:GetCenter()
                local px, py = GetCursorPosition()
                local scale = Minimap:GetEffectiveScale()
                px, py = px / scale, py / scale
                minimapPos = math.deg(math.atan2(py - my, px - mx))
                UpdatePosition()
            end)
        end)

        button:SetScript("OnDragStop", function(self)
            self:SetScript("OnUpdate", nil)
        end)
    end)
end

CreateMinimapButton()

-- ============================================
-- ОБРАБОТЧИК ЧАТА С ЗАЩИТОЙ ОТ ДУБЛЕЙ
-- ============================================
local eventFrame = CreateFrame("Frame")

function eventFrame:OnEvent(event, arg1, arg2, arg3, arg4, arg5, arg6, arg7, arg8, arg9)
    if not isAddonEnabled then return end

    pcall(function()
        if not arg1 or arg1 == "" then return end

        local message = tostring(arg1)
        local sender = arg2 and tostring(arg2) or "Неизвестный"

        local channelName = "?"
        local channelId = nil

        if event == "CHAT_MSG_CHANNEL" then
            channelId = arg8
            if type(channelId) == "number" then
                if channelId == 1 then
                    channelName = "Общий"
                elseif channelId == 2 then
                    channelName = "Торговля"
                elseif channelId == 3 then
                    channelName = "LFG"
                else
                    channelName = "Канал " .. channelId
                end
            else
                channelName = "Канал"
            end
        elseif event == "CHAT_MSG_SAY" then
            channelName = "Say"
        elseif event == "CHAT_MSG_YELL" then
            channelName = "Yell"
        elseif event == "CHAT_MSG_GUILD" then
            channelName = "Гильдия"
        elseif event == "CHAT_MSG_OFFICER" then
            channelName = "Офицеры"
        elseif event == "CHAT_MSG_PARTY" then
            channelName = "Группа"
        elseif event == "CHAT_MSG_RAID" then
            channelName = "Рейд"
        elseif event == "CHAT_MSG_WHISPER" then
            channelName = "Шёпот"
        else
            channelName = event
        end

        if ChatHunter_MatchesPattern(message, PATTERN, EXCLUDE_PATTERN) then
            -- Проверяем на дубль
            if not ChatHunter_IsDuplicate(sender, message, channelName) then
                table.insert(foundMessages, {
                    sender = sender,
                    message = message,
                    channel = channelName,
                    time = date("%H:%M:%S")
                })

                if #foundMessages > MAX_MESSAGES then
                    table.remove(foundMessages, 1)
                end

                ChatHunter_PlayCurrentSound()
                ChatHunter_ShowNotification(sender, message, channelName)
                UpdateDisplay()
            else
                -- Дубль, просто игнорируем
                -- Можно раскомментировать для отладки:
                -- print("|cffff8800[ChatHunter]|r Дубль игнорирован: " .. message)
            end
        end
    end)
end

local events = {
    "CHAT_MSG_SAY",
    "CHAT_MSG_YELL",
    "CHAT_MSG_WHISPER",
    "CHAT_MSG_RAID",
    "CHAT_MSG_RAID_LEADER",
    "CHAT_MSG_GUILD",
    "CHAT_MSG_OFFICER",
    "CHAT_MSG_PARTY",
    "CHAT_MSG_PARTY_LEADER",
    "CHAT_MSG_CHANNEL",
    "CHAT_MSG_AFK",
    "CHAT_MSG_DND",
    "CHAT_MSG_EMOTE"
}

for _, event in pairs(events) do
    pcall(function()
        eventFrame:RegisterEvent(event)
    end)
end

eventFrame:SetScript("OnEvent", eventFrame.OnEvent)

-- ============================================
-- КОМАНДЫ
-- ============================================
SLASH_CHATHUNTER1 = "/ch"
SLASH_CHATHUNTER2 = "/chathunter"

function SlashCmdHandler(msg)
    if not msg then return end

    pcall(function()
        if msg == "show" then
            if mainFrame then
                mainFrame:Show()
                UpdateDisplay()
            end
        elseif msg == "hide" then
            if mainFrame then
                mainFrame:Hide()
            end
        elseif msg == "clear" then
            foundMessages = {}
            messageHistory = {}
            UpdateDisplay()
            print("|cff00ff00[ChatHunter]|r Очищено")
        elseif msg == "sound" then
            ChatHunter_NextSound()
            local soundBtn = ChatHunterFrameSoundButton
            if soundBtn then
                soundBtn:SetText("🔊 " .. SOUNDS[currentSoundIndex].name)
            end
        elseif msg == "reset" then
            PATTERN = "FARM;FOC"
            EXCLUDE_PATTERN = "WTS;WTB;BOOST"
            currentSoundIndex = 1
            foundMessages = {}
            messageHistory = {}

            ChatHunter_SaveSettings()

            local input = ChatHunterInput
            local excludeInput = ChatHunterExcludeInput
            local soundBtn = ChatHunterFrameSoundButton

            if input then input:SetText(PATTERN) end
            if excludeInput then excludeInput:SetText(EXCLUDE_PATTERN) end
            if soundBtn then soundBtn:SetText("🔊 " .. SOUNDS[currentSoundIndex].name) end

            UpdateDisplay()
            print("|cff00ff00[ChatHunter]|r Настройки сброшены до стандартных")
        elseif msg == "dedup" then
            -- Переключаем защиту от дублей
            DEDUPLICATION_ENABLED = not DEDUPLICATION_ENABLED
            print("|cff00ff00[ChatHunter]|r Защита от дублей: " .. (DEDUPLICATION_ENABLED and "ВКЛЮЧЕНА" or "ОТКЛЮЧЕНА"))
        elseif msg == "help" then
            print("|cff00ff00[ChatHunter]|r Команды:")
            print("/ch show - показать окно")
            print("/ch hide - скрыть окно")
            print("/ch clear - очистить историю")
            print("/ch sound - переключить звук")
            print("/ch reset - сбросить настройки")
            print("/ch dedup - включить/отключить защиту от дублей")
            print("/ch help - эта справка")
            print("")
            print("|cffffffffПаттерны (через ;):|r")
            print("Искать: " .. PATTERN)
            print("Игнор: " .. EXCLUDE_PATTERN)
            print("Звук: " .. SOUNDS[currentSoundIndex].name)
            print("Защита от дублей: " .. (DEDUPLICATION_ENABLED and "ВКЛ" or "ВЫКЛ") .. " (" .. DEDUPLICATION_TIME .. " сек)")
        else
            if msg and msg ~= "" then
                PATTERN = msg
                foundMessages = {}
                messageHistory = {}

                ChatHunter_SaveSettings()

                UpdateDisplay()
                print("|cff00ff00[ChatHunter]|r Искать: " .. PATTERN)
                print("|cff00ff00[ChatHunter]|r Настройки сохранены!")
            else
                print("|cff00ff00[ChatHunter]|r Используйте /ch help")
            end
        end
    end)
end

-- ============================================
-- ИНИЦИАЛИЗАЦИЯ
-- ============================================
print("|cff00ff00══════════════════════════════════════╗|r")
print("|cff00ff00║     ChatHunter v2.6 (No Duplicates) ║|r")
print("|cff00ff00║  Искать: " .. PATTERN .. string.rep(" ", 22 - string.len(PATTERN)) .. "║|r")
print("|cff00ff00║  Игнор: " .. EXCLUDE_PATTERN .. string.rep(" ", 22 - string.len(EXCLUDE_PATTERN)) .. "║|r")
print("|cff00ff00║  Звук: " .. SOUNDS[currentSoundIndex].name .. string.rep(" ", 22 - string.len(SOUNDS[currentSoundIndex].name)) .. "║|r")
print("|cff00ff00║  Защита от дублей: ВКЛ (" .. DEDUPLICATION_TIME .. " сек)║|r")
print("|cff00ff00║  /ch dedup - вкл/выкл защиту       ║|r")
print("|cff00ff00║  ЛКМ - /w | ПКМ - меню              ║|r")
print("|cff00ff00║  Используйте /ch help для справки    ║|r")
print("|cff00ff00╚══════════════════════════════════════╝|r")